#include "RoomXAtlasBridge.h"
#include "../Vendor/xatlas/xatlas.h"

#include <cmath>
#include <cstdlib>
#include <cstring>
#include <limits>
#include <memory>
#include <mutex>
#include <new>
#include <stdexcept>

namespace {

struct AtlasDeleter {
    void operator()(xatlas::Atlas *atlas) const noexcept {
        if (atlas != nullptr) {
            xatlas::Destroy(atlas);
        }
    }
};

struct FreeDeleter {
    void operator()(void *ptr) const noexcept {
        std::free(ptr);
    }
};

template <typename T>
std::unique_ptr<T, FreeDeleter> allocateOwnedArray(size_t count) noexcept {
    if (count == 0 || count > (std::numeric_limits<size_t>::max() / sizeof(T))) {
        return nullptr;
    }
    void *raw = std::calloc(count, sizeof(T));
    return std::unique_ptr<T, FreeDeleter>(static_cast<T *>(raw));
}

int quietPrint(const char *, ...) {
    return 0;
}

void ensureQuietLogging() noexcept {
    static std::once_flag once;
    std::call_once(once, []() {
        xatlas::SetPrint(&quietPrint, false);
    });
}

bool cancelProgressCallback(xatlas::ProgressCategory, int, void *userData) {
    auto *shouldCancel = static_cast<bool *>(userData);
    return !(shouldCancel != nullptr && *shouldCancel);
}

RoomXAtlasStatus mapAddMeshError(xatlas::AddMeshError error) noexcept {
    switch (error) {
        case xatlas::AddMeshError::Success:
            return RoomXAtlasStatusSuccess;
        case xatlas::AddMeshError::IndexOutOfRange:
            return RoomXAtlasStatusIndexOutOfRange;
        case xatlas::AddMeshError::InvalidFaceVertexCount:
            return RoomXAtlasStatusInvalidFaceVertexCount;
        case xatlas::AddMeshError::InvalidIndexCount:
            return RoomXAtlasStatusInvalidIndexCount;
        case xatlas::AddMeshError::Error:
        default:
            return RoomXAtlasStatusAddMeshFailed;
    }
}

bool hasValidOptions(const RoomXAtlasOptions &opts) noexcept {
    if (!std::isfinite(opts.texelsPerUnit) || opts.texelsPerUnit < 0.0f) {
        return false;
    }
    if (!std::isfinite(opts.maxCost) || opts.maxCost <= 0.0f) {
        return false;
    }
    if (!std::isfinite(opts.normalDeviationWeight) || opts.normalDeviationWeight < 0.0f) {
        return false;
    }
    if (!std::isfinite(opts.normalSeamWeight) || opts.normalSeamWeight < 0.0f) {
        return false;
    }
    if (opts.resolution > 16384u || opts.padding > 256u) {
        return false;
    }
    return true;
}

} // namespace

void room_xatlas_free_output(RoomXAtlasOwnedOutput *output) {
    if (output == nullptr) {
        return;
    }
    std::free(output->sourceVertexIndices);
    std::free(output->uvCoordinates);
    std::free(output->chartIndices);
    std::free(output->indices);
    std::memset(output, 0, sizeof(RoomXAtlasOwnedOutput));
}

RoomXAtlasStatus room_xatlas_parameterize(
    const float *positionsXYZ,
    const float *normalsXYZ,
    uint32_t vertexCount,
    const uint32_t *indices,
    uint32_t indexCount,
    const RoomXAtlasOptions *options,
    RoomXAtlasFaultInjection faultInjection,
    RoomXAtlasOwnedOutput *outResult
) {
    if (outResult == nullptr) {
        return RoomXAtlasStatusInvalidInput;
    }
    // Always zero-initialize output before any early exit so callers never see partial state.
    std::memset(outResult, 0, sizeof(RoomXAtlasOwnedOutput));

    if (positionsXYZ == nullptr || indices == nullptr || options == nullptr) {
        return RoomXAtlasStatusInvalidInput;
    }
    if (vertexCount == 0 || indexCount == 0) {
        return RoomXAtlasStatusInvalidInput;
    }
    if ((indexCount % 3u) != 0u) {
        return RoomXAtlasStatusInvalidIndexCount;
    }
    if (!hasValidOptions(*options)) {
        return RoomXAtlasStatusInvalidInput;
    }

    const size_t posFloatCount = static_cast<size_t>(vertexCount) * 3u;
    for (size_t i = 0; i < posFloatCount; ++i) {
        if (!std::isfinite(positionsXYZ[i])) {
            return RoomXAtlasStatusInvalidInput;
        }
    }
    if (normalsXYZ != nullptr) {
        for (size_t i = 0; i < posFloatCount; ++i) {
            if (!std::isfinite(normalsXYZ[i])) {
                return RoomXAtlasStatusInvalidInput;
            }
        }
    }
    for (uint32_t i = 0; i < indexCount; ++i) {
        if (indices[i] >= vertexCount) {
            return RoomXAtlasStatusIndexOutOfRange;
        }
    }

    ensureQuietLogging();

    try {
        if (faultInjection == RoomXAtlasFaultThrowCppException) {
            throw std::runtime_error("injected xatlas C++ exception");
        }

        std::unique_ptr<xatlas::Atlas, AtlasDeleter> atlas(
            faultInjection == RoomXAtlasFaultAtlasCreateNull ? nullptr : xatlas::Create()
        );
        if (!atlas) {
            return RoomXAtlasStatusAtlasCreateFailed;
        }

        bool cancelRequested = (faultInjection == RoomXAtlasFaultCancelled);
        if (cancelRequested) {
            xatlas::SetProgressCallback(atlas.get(), &cancelProgressCallback, &cancelRequested);
        }

        xatlas::MeshDecl decl{};
        decl.vertexCount = vertexCount;
        decl.vertexPositionData = positionsXYZ;
        decl.vertexPositionStride = sizeof(float) * 3u;
        if (normalsXYZ != nullptr) {
            decl.vertexNormalData = normalsXYZ;
            decl.vertexNormalStride = sizeof(float) * 3u;
        }
        decl.indexCount = indexCount;
        decl.indexData = indices;
        decl.indexFormat = xatlas::IndexFormat::UInt32;

        const xatlas::AddMeshError addError =
            (faultInjection == RoomXAtlasFaultAddMeshFailure)
                ? xatlas::AddMeshError::Error
                : xatlas::AddMesh(atlas.get(), decl, 1);
        if (addError != xatlas::AddMeshError::Success) {
            return mapAddMeshError(addError);
        }

        xatlas::ChartOptions chartOptions{};
        chartOptions.maxIterations = options->maxIterations > 0u ? options->maxIterations : 1u;
        chartOptions.maxCost = options->maxCost;
        chartOptions.normalDeviationWeight = options->normalDeviationWeight;
        chartOptions.normalSeamWeight = options->normalSeamWeight;

        xatlas::PackOptions packOptions{};
        packOptions.resolution = options->resolution;
        packOptions.padding = options->padding;
        packOptions.texelsPerUnit = options->texelsPerUnit;
        packOptions.maxChartSize = options->maxChartSize;
        packOptions.bilinear = options->bilinear;
        packOptions.blockAlign = options->blockAlign;
        packOptions.bruteForce = options->bruteForce;
        packOptions.rotateChartsToAxis = options->rotateChartsToAxis;
        packOptions.rotateCharts = options->rotateCharts;
        packOptions.createImage = false;

        xatlas::Generate(atlas.get(), chartOptions, packOptions);

        if (cancelRequested) {
            return RoomXAtlasStatusCancelled;
        }

        if (faultInjection == RoomXAtlasFaultEmptyOutput) {
            return RoomXAtlasStatusEmptyOutput;
        }

        if (atlas->meshCount != 1u || atlas->meshes == nullptr || atlas->width == 0u || atlas->height == 0u) {
            return RoomXAtlasStatusEmptyOutput;
        }

        const xatlas::Mesh &outMesh = atlas->meshes[0];
        if (outMesh.vertexCount == 0u || outMesh.indexCount == 0u || (outMesh.indexCount % 3u) != 0u) {
            return RoomXAtlasStatusEmptyOutput;
        }
        if (outMesh.vertexArray == nullptr || outMesh.indexArray == nullptr) {
            return RoomXAtlasStatusEmptyOutput;
        }
        if (!std::isfinite(atlas->texelsPerUnit)) {
            return RoomXAtlasStatusNonFiniteOutput;
        }

        const size_t outVCount = static_cast<size_t>(outMesh.vertexCount);
        const size_t outICount = static_cast<size_t>(outMesh.indexCount);
        if (outVCount > (std::numeric_limits<size_t>::max() / 2u)) {
            return RoomXAtlasStatusAllocationFailed;
        }

        auto ownedSourceIndices = allocateOwnedArray<uint32_t>(outVCount);
        if (!ownedSourceIndices) {
            return RoomXAtlasStatusAllocationFailed;
        }

        // Injected allocation failure triggers mid-allocation so ASan/LSan verifies RAII cleanup of ownedSourceIndices.
        if (faultInjection == RoomXAtlasFaultOutputAllocationFailure) {
            return RoomXAtlasStatusAllocationFailed;
        }

        auto ownedUVs = allocateOwnedArray<float>(outVCount * 2u);
        auto ownedChartIndices = allocateOwnedArray<int32_t>(outVCount);
        auto ownedIndices = allocateOwnedArray<uint32_t>(outICount);
        if (!ownedUVs || !ownedChartIndices || !ownedIndices) {
            return RoomXAtlasStatusAllocationFailed;
        }

        const float invWidth = 1.0f / static_cast<float>(atlas->width);
        const float invHeight = 1.0f / static_cast<float>(atlas->height);

        for (size_t i = 0; i < outVCount; ++i) {
            const xatlas::Vertex &v = outMesh.vertexArray[i];
            if (v.xref >= vertexCount) {
                return RoomXAtlasStatusInternalError;
            }
            float u = v.uv[0] * invWidth;
            float vCoord = v.uv[1] * invHeight;
            if (faultInjection == RoomXAtlasFaultNonFiniteOutput && i == 0) {
                u = std::numeric_limits<float>::quiet_NaN();
            }
            if (!std::isfinite(u) || !std::isfinite(vCoord)) {
                return RoomXAtlasStatusNonFiniteOutput;
            }
            ownedSourceIndices.get()[i] = v.xref;
            ownedUVs.get()[i * 2u] = u;
            ownedUVs.get()[i * 2u + 1u] = vCoord;
            ownedChartIndices.get()[i] = v.chartIndex;
        }

        for (size_t i = 0; i < outICount; ++i) {
            const uint32_t idx = outMesh.indexArray[i];
            if (idx >= outMesh.vertexCount) {
                return RoomXAtlasStatusInternalError;
            }
            ownedIndices.get()[i] = idx;
        }

        const uint32_t atlasWidth = atlas->width;
        const uint32_t atlasHeight = atlas->height;
        const uint32_t atlasCount = atlas->atlasCount;
        const uint32_t chartCount = outMesh.chartCount;
        const uint32_t outVertexCount = outMesh.vertexCount;
        const uint32_t outIndexCount = outMesh.indexCount;
        const float texelsPerUnit = atlas->texelsPerUnit;

        // Release all vendor xatlas memory before exposing owned storage to the caller.
        atlas.reset();

        outResult->atlasWidth = atlasWidth;
        outResult->atlasHeight = atlasHeight;
        outResult->atlasCount = atlasCount;
        outResult->chartCount = chartCount;
        outResult->vertexCount = outVertexCount;
        outResult->indexCount = outIndexCount;
        outResult->texelsPerUnit = texelsPerUnit;
        outResult->sourceVertexIndices = ownedSourceIndices.release();
        outResult->uvCoordinates = ownedUVs.release();
        outResult->chartIndices = ownedChartIndices.release();
        outResult->indices = ownedIndices.release();
        return RoomXAtlasStatusSuccess;
    } catch (const std::bad_alloc &) {
        return RoomXAtlasStatusAllocationFailed;
    } catch (...) {
        return RoomXAtlasStatusInternalError;
    }
}
