import Foundation
import simd
import RoomScanCore

/// Narrow app-owned adapter wrapping the vendored C++ xatlas bridge behind app-owned contracts.
/// Validates all input attributes and triangle areas before invoking C++, copies C-owned output into
/// immutable Swift storage, frees the C buffer immediately, and attaches canonical digests.
struct RoomXAtlasUVAdapter: ArchVizUVParameterizing {
    enum InjectedFault: Equatable, Sendable {
        case none
        case atlasCreateNull
        case addMeshFailure
        case outputAllocationFailure
        case emptyOutput
        case nonFiniteOutput
        case cancelled
        case cppException

        fileprivate var cValue: RoomXAtlasFaultInjection {
            switch self {
            case .none:
                return RoomXAtlasFaultNone
            case .atlasCreateNull:
                return RoomXAtlasFaultAtlasCreateNull
            case .addMeshFailure:
                return RoomXAtlasFaultAddMeshFailure
            case .outputAllocationFailure:
                return RoomXAtlasFaultOutputAllocationFailure
            case .emptyOutput:
                return RoomXAtlasFaultEmptyOutput
            case .nonFiniteOutput:
                return RoomXAtlasFaultNonFiniteOutput
            case .cancelled:
                return RoomXAtlasFaultCancelled
            case .cppException:
                return RoomXAtlasFaultThrowCppException
            }
        }
    }

    private let faultInjection: InjectedFault

    init(faultInjection: InjectedFault = .none) {
        self.faultInjection = faultInjection
    }

    func parameterize(
        _ mesh: RoomNeutralMesh,
        options: ArchVizUVParameterizationOptions = ArchVizUVParameterizationOptions()
    ) throws -> ArchVizUVParameterizedMesh {
        try parameterize(ArchVizUVMeshInput(mesh), options: options)
    }

    func parameterize(
        _ input: ArchVizUVMeshInput,
        options: ArchVizUVParameterizationOptions = ArchVizUVParameterizationOptions()
    ) throws -> ArchVizUVParameterizedMesh {
        let validated = try Self.validateInput(input, options: options)

        var cOptions = RoomXAtlasOptions(
            resolution: options.resolution,
            padding: options.padding,
            texelsPerUnit: options.texelsPerUnit,
            maxChartSize: options.maxChartSize,
            maxIterations: options.maxIterations,
            maxCost: options.maxCost,
            normalDeviationWeight: options.normalDeviationWeight,
            normalSeamWeight: options.normalSeamWeight,
            bilinear: options.bilinear,
            blockAlign: options.blockAlign,
            bruteForce: options.bruteForce,
            rotateChartsToAxis: options.rotateChartsToAxis,
            rotateCharts: options.rotateCharts
        )

        var rawOutput = RoomXAtlasOwnedOutput()
        defer {
            room_xatlas_free_output(&rawOutput)
        }

        let status: RoomXAtlasStatus = validated.positionsXYZ.withUnsafeBufferPointer { posBuf in
            validated.normalsXYZ.withUnsafeBufferPointer { normBuf in
                input.indices.withUnsafeBufferPointer { idxBuf in
                    room_xatlas_parameterize(
                        posBuf.baseAddress,
                        normBuf.baseAddress,
                        UInt32(input.positions.count),
                        idxBuf.baseAddress,
                        UInt32(input.indices.count),
                        &cOptions,
                        faultInjection.cValue,
                        &rawOutput
                    )
                }
            }
        }

        if status != RoomXAtlasStatusSuccess {
            throw translateStatus(status, meshName: input.name)
        }

        let outVertexCount = Int(rawOutput.vertexCount)
        let outIndexCount = Int(rawOutput.indexCount)
        guard outVertexCount > 0,
              outIndexCount > 0,
              outIndexCount % 3 == 0,
              rawOutput.atlasWidth > 0,
              rawOutput.atlasHeight > 0,
              let srcPtr = rawOutput.sourceVertexIndices,
              let uvPtr = rawOutput.uvCoordinates,
              let chartPtr = rawOutput.chartIndices,
              let idxPtr = rawOutput.indices else {
            throw ArchVizRenderFault.uvOutputValidationFailed(
                meshName: input.name,
                reason: "xatlas bridge returned empty or null output buffers"
            )
        }

        let atlasCount = Int(rawOutput.atlasCount)
        guard atlasCount == 1 else {
            throw ArchVizRenderFault.uvOutputValidationFailed(
                meshName: input.name,
                reason: "xatlas produced \(atlasCount) sub-atlases; single non-overlapping atlas required"
            )
        }

        let sourceVertexIndices = Array(UnsafeBufferPointer(start: srcPtr, count: outVertexCount))
        let chartIndices = Array(UnsafeBufferPointer(start: chartPtr, count: outVertexCount))
        let outIndices = Array(UnsafeBufferPointer(start: idxPtr, count: outIndexCount))

        var positions: [SIMD3<Double>] = []
        var normals: [SIMD3<Double>] = []
        var tangents: [SIMD4<Double>] = []
        var uv0: [SIMD2<Double>] = []
        var uv1: [SIMD2<Double>] = []
        positions.reserveCapacity(outVertexCount)
        normals.reserveCapacity(outVertexCount)
        tangents.reserveCapacity(outVertexCount)
        uv0.reserveCapacity(outVertexCount)
        uv1.reserveCapacity(outVertexCount)

        for i in 0..<outVertexCount {
            let xref = Int(sourceVertexIndices[i])
            guard xref >= 0 && xref < input.positions.count else {
                throw ArchVizRenderFault.uvOutputValidationFailed(
                    meshName: input.name,
                    reason: "source vertex xref \(xref) out of bounds"
                )
            }
            guard chartIndices[i] >= 0 else {
                throw ArchVizRenderFault.uvOutputValidationFailed(
                    meshName: input.name,
                    reason: "vertex \(i) has unmapped chart index \(chartIndices[i])"
                )
            }
            let u = Double(uvPtr[i * 2])
            let v = Double(uvPtr[i * 2 + 1])
            guard u.isFinite, v.isFinite else {
                throw ArchVizRenderFault.uvOutputValidationFailed(
                    meshName: input.name,
                    reason: "non-finite UV1 coordinate"
                )
            }
            positions.append(input.positions[xref])
            normals.append(input.normals[xref])
            tangents.append(input.tangents[xref])
            uv0.append(input.uv0[xref])
            uv1.append(SIMD2<Double>(u, v))
        }

        for idx in outIndices {
            guard Int(idx) < outVertexCount else {
                throw ArchVizRenderFault.uvOutputValidationFailed(
                    meshName: input.name,
                    reason: "output index \(idx) out of bounds"
                )
            }
        }

        guard outIndexCount == input.indices.count else {
            throw ArchVizRenderFault.uvOutputValidationFailed(
                meshName: input.name,
                reason: "output triangle index count \(outIndexCount) differs from source \(input.indices.count)"
            )
        }

        let texelsPerUnit = Double(rawOutput.texelsPerUnit)
        let artifactDigest: String
        do {
            artifactDigest = try RoomBakeCacheIdentity.canonicalUV1ArtifactDigest(
                atlasWidth: Int(rawOutput.atlasWidth),
                atlasHeight: Int(rawOutput.atlasHeight),
                chartCount: Int(rawOutput.chartCount),
                texelsPerUnit: texelsPerUnit,
                sourceVertexIndices: sourceVertexIndices,
                positions: positions,
                normals: normals,
                tangents: tangents,
                uv0: uv0,
                uv1: uv1,
                chartIndices: chartIndices,
                indices: outIndices,
                submeshes: input.submeshes
            )
        } catch {
            throw ArchVizRenderFault.uvOutputValidationFailed(
                meshName: input.name,
                reason: "failed to compute canonical UV1 artifact digest: \(error)"
            )
        }

        return ArchVizUVParameterizedMesh(
            meshName: input.name,
            sourceMeshDigest: validated.sourceMeshDigest,
            atlasWidth: Int(rawOutput.atlasWidth),
            atlasHeight: Int(rawOutput.atlasHeight),
            atlasCount: atlasCount,
            chartCount: Int(rawOutput.chartCount),
            texelsPerUnit: texelsPerUnit,
            sourceVertexIndices: sourceVertexIndices,
            positions: positions,
            normals: normals,
            tangents: tangents,
            uv0: uv0,
            uv1: uv1,
            chartIndices: chartIndices,
            indices: outIndices,
            submeshes: input.submeshes,
            inputDigest: validated.identity.inputDigest,
            settingsDigest: validated.identity.settingsDigest,
            uvCacheKey: validated.identity.cacheKey,
            artifactDigest: artifactDigest
        )
    }

    struct ValidatedInput {
        let positionsXYZ: [Float]
        let normalsXYZ: [Float]
        let sourceMeshDigest: String
        let identity: RoomUVCacheIdentity
    }

    static func validateInput(
        _ input: ArchVizUVMeshInput,
        options: ArchVizUVParameterizationOptions
    ) throws -> ValidatedInput {
        guard !input.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ArchVizRenderFault.invalidMeshInput(
                meshName: input.name,
                reason: "mesh name must not be empty"
            )
        }
        guard !input.positions.isEmpty, !input.indices.isEmpty else {
            throw ArchVizRenderFault.invalidMeshInput(
                meshName: input.name,
                reason: "mesh has no vertices or triangle indices"
            )
        }
        let vertexCount = input.positions.count
        guard input.normals.count == vertexCount,
              input.tangents.count == vertexCount,
              input.uv0.count == vertexCount else {
            throw ArchVizRenderFault.invalidMeshInput(
                meshName: input.name,
                reason: "inconsistent vertex attribute counts (positions=\(vertexCount), normals=\(input.normals.count), tangents=\(input.tangents.count), uv0=\(input.uv0.count))"
            )
        }
        guard input.indices.count % 3 == 0 else {
            throw ArchVizRenderFault.invalidMeshInput(
                meshName: input.name,
                reason: "mesh index count is not divisible by 3"
            )
        }
        guard vertexCount <= Int(UInt32.max), input.indices.count <= Int(UInt32.max) else {
            throw ArchVizRenderFault.invalidMeshInput(
                meshName: input.name,
                reason: "mesh exceeds 32-bit index limit"
            )
        }

        let chartSettings: RoomUVChartSettings
        do {
            chartSettings = try options.canonicalChartSettings()
        } catch {
            throw ArchVizRenderFault.invalidMeshInput(
                meshName: input.name,
                reason: "invalid mesh input or options"
            )
        }

        var positionsXYZ: [Float] = []
        positionsXYZ.reserveCapacity(vertexCount * 3)
        for p in input.positions {
            guard p.x.isFinite, p.y.isFinite, p.z.isFinite else {
                throw ArchVizRenderFault.invalidMeshInput(
                    meshName: input.name,
                    reason: "vertex position is not finite"
                )
            }
            let x = Float(p.x)
            let y = Float(p.y)
            let z = Float(p.z)
            guard x.isFinite, y.isFinite, z.isFinite else {
                throw ArchVizRenderFault.invalidMeshInput(
                    meshName: input.name,
                    reason: "vertex position is not finite in Float32"
                )
            }
            positionsXYZ.append(x)
            positionsXYZ.append(y)
            positionsXYZ.append(z)
        }

        var normalsXYZ: [Float] = []
        normalsXYZ.reserveCapacity(vertexCount * 3)
        for n in input.normals {
            guard n.x.isFinite, n.y.isFinite, n.z.isFinite else {
                throw ArchVizRenderFault.invalidMeshInput(
                    meshName: input.name,
                    reason: "vertex normal is not finite"
                )
            }
            let x = Float(n.x)
            let y = Float(n.y)
            let z = Float(n.z)
            guard x.isFinite, y.isFinite, z.isFinite else {
                throw ArchVizRenderFault.invalidMeshInput(
                    meshName: input.name,
                    reason: "vertex normal is not finite in Float32"
                )
            }
            normalsXYZ.append(x)
            normalsXYZ.append(y)
            normalsXYZ.append(z)
        }

        for t in input.tangents {
            guard t.x.isFinite, t.y.isFinite, t.z.isFinite, t.w.isFinite else {
                throw ArchVizRenderFault.invalidMeshInput(
                    meshName: input.name,
                    reason: "vertex tangent is not finite"
                )
            }
        }

        for uv in input.uv0 {
            guard uv.x.isFinite, uv.y.isFinite else {
                throw ArchVizRenderFault.invalidMeshInput(
                    meshName: input.name,
                    reason: "vertex UV0 coordinate is not finite"
                )
            }
        }

        for idx in input.indices {
            guard Int(idx) < vertexCount else {
                throw ArchVizRenderFault.invalidMeshInput(
                    meshName: input.name,
                    reason: "mesh index \(idx) out of range for \(vertexCount) vertices"
                )
            }
        }

        // Validate submesh partition covers the index buffer cleanly on triangle boundaries.
        try validateSubmeshes(input.submeshes, indexCount: input.indices.count, meshName: input.name)

        // Reject degenerate or zero-area triangles before passing geometry to xatlas.
        let triangleCount = input.indices.count / 3
        for t in 0..<triangleCount {
            let i0 = Int(input.indices[t * 3])
            let i1 = Int(input.indices[t * 3 + 1])
            let i2 = Int(input.indices[t * 3 + 2])
            if i0 == i1 || i1 == i2 || i2 == i0 {
                throw ArchVizRenderFault.invalidMeshInput(
                    meshName: input.name,
                    reason: "triangle \(t) repeats vertex indices and has zero area"
                )
            }
            let p0 = input.positions[i0]
            let p1 = input.positions[i1]
            let p2 = input.positions[i2]
            let crossD = simd_cross(p1 - p0, p2 - p0)
            let areaSqD = simd_length_squared(crossD)
            guard areaSqD.isFinite, areaSqD > 0.0 else {
                throw ArchVizRenderFault.invalidMeshInput(
                    meshName: input.name,
                    reason: "triangle \(t) is degenerate with zero 3D area"
                )
            }

            let fp0 = SIMD3<Float>(positionsXYZ[i0 * 3], positionsXYZ[i0 * 3 + 1], positionsXYZ[i0 * 3 + 2])
            let fp1 = SIMD3<Float>(positionsXYZ[i1 * 3], positionsXYZ[i1 * 3 + 1], positionsXYZ[i1 * 3 + 2])
            let fp2 = SIMD3<Float>(positionsXYZ[i2 * 3], positionsXYZ[i2 * 3 + 1], positionsXYZ[i2 * 3 + 2])
            let crossF = simd_cross(fp1 - fp0, fp2 - fp0)
            let areaSqF = simd_length_squared(crossF)
            guard areaSqF.isFinite, areaSqF > 0.0 else {
                throw ArchVizRenderFault.invalidMeshInput(
                    meshName: input.name,
                    reason: "triangle \(t) collapses to zero area in Float32"
                )
            }
        }

        let neutralMesh: RoomNeutralMesh
        do {
            neutralMesh = try RoomNeutralMesh(
                name: input.name,
                positions: input.positions,
                normals: input.normals,
                tangents: input.tangents,
                uv0: input.uv0,
                indices: input.indices,
                submeshes: input.submeshes
            )
        } catch {
            throw ArchVizRenderFault.invalidMeshInput(
                meshName: input.name,
                reason: "mesh failed neutral mesh contract: \(error)"
            )
        }

        let identity: RoomUVCacheIdentity
        do {
            identity = try RoomUVCacheIdentity(mesh: neutralMesh, settings: chartSettings)
        } catch {
            throw ArchVizRenderFault.invalidMeshInput(
                meshName: input.name,
                reason: "failed to construct canonical UV cache identity: \(error)"
            )
        }

        return ValidatedInput(
            positionsXYZ: positionsXYZ,
            normalsXYZ: normalsXYZ,
            sourceMeshDigest: neutralMesh.digest,
            identity: identity
        )
    }

    private static func validateSubmeshes(
        _ submeshes: [RoomNeutralSubmesh],
        indexCount: Int,
        meshName: String
    ) throws {
        for sm in submeshes {
            guard sm.indexStart >= 0,
                  sm.indexCount >= 0,
                  sm.indexCount <= indexCount,
                  sm.indexStart <= indexCount - sm.indexCount,
                  sm.indexStart % 3 == 0,
                  sm.indexCount % 3 == 0 else {
                throw ArchVizRenderFault.invalidMeshInput(
                    meshName: meshName,
                    reason: "submesh index range is out of bounds or not triangle-aligned"
                )
            }
        }
        var cursor = 0
        for sm in submeshes.filter({ $0.indexCount > 0 }).sorted(by: { $0.indexStart < $1.indexStart }) {
            if sm.indexStart != cursor {
                throw ArchVizRenderFault.invalidMeshInput(
                    meshName: meshName,
                    reason: "submeshes do not cleanly partition index buffer"
                )
            }
            cursor += sm.indexCount
        }
        guard cursor == indexCount else {
            throw ArchVizRenderFault.invalidMeshInput(
                meshName: meshName,
                reason: "submeshes do not cover all triangle indices"
            )
        }
    }

    private func translateStatus(_ status: RoomXAtlasStatus, meshName: String) -> ArchVizRenderFault {
        switch status {
        case RoomXAtlasStatusInvalidInput:
            return .invalidMeshInput(meshName: meshName, reason: "invalid mesh input or options")
        case RoomXAtlasStatusIndexOutOfRange:
            return .invalidMeshInput(meshName: meshName, reason: "mesh index out of range")
        case RoomXAtlasStatusInvalidIndexCount:
            return .invalidMeshInput(meshName: meshName, reason: "mesh index count not divisible by three")
        case RoomXAtlasStatusInvalidFaceVertexCount:
            return .invalidMeshInput(meshName: meshName, reason: "invalid face vertex count")
        case RoomXAtlasStatusAtlasCreateFailed:
            return .uvAllocationFailed(meshName: meshName)
        case RoomXAtlasStatusAllocationFailed:
            return .uvAllocationFailed(meshName: meshName)
        case RoomXAtlasStatusAddMeshFailed:
            return .uvParameterizationFailed(meshName: meshName, reason: "xatlas AddMesh failed")
        case RoomXAtlasStatusEmptyOutput:
            return .uvOutputValidationFailed(meshName: meshName, reason: "xatlas produced empty output")
        case RoomXAtlasStatusNonFiniteOutput:
            return .uvOutputValidationFailed(meshName: meshName, reason: "xatlas produced non-finite UV coordinates")
        case RoomXAtlasStatusCancelled:
            return .uvParameterizationCancelled(meshName: meshName)
        case RoomXAtlasStatusInternalError:
            return .uvParameterizationFailed(meshName: meshName, reason: "xatlas internal C++ wrapper failure")
        default:
            return .uvParameterizationFailed(meshName: meshName, reason: "unknown xatlas status \(status.rawValue)")
        }
    }
}
