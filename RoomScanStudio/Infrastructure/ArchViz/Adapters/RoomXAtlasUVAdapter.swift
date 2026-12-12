import Foundation
import simd
import RoomScanCore

/// Narrow app-owned adapter wrapping the vendored C++ xatlas bridge behind app-owned contracts.
/// Copies all C-owned output into immutable Swift storage and frees the C buffer immediately.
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
        guard !mesh.positions.isEmpty, !mesh.indices.isEmpty else {
            throw ArchVizRenderFault.invalidMeshInput(
                meshName: mesh.name,
                reason: "mesh has no vertices or triangle indices"
            )
        }
        guard mesh.indices.count % 3 == 0 else {
            throw ArchVizRenderFault.invalidMeshInput(
                meshName: mesh.name,
                reason: "mesh index count is not divisible by 3"
            )
        }
        guard mesh.positions.count <= Int(UInt32.max), mesh.indices.count <= Int(UInt32.max) else {
            throw ArchVizRenderFault.invalidMeshInput(
                meshName: mesh.name,
                reason: "mesh exceeds 32-bit index limit"
            )
        }

        var positionsXYZ: [Float] = []
        positionsXYZ.reserveCapacity(mesh.positions.count * 3)
        for p in mesh.positions {
            let x = Float(p.x)
            let y = Float(p.y)
            let z = Float(p.z)
            guard x.isFinite, y.isFinite, z.isFinite else {
                throw ArchVizRenderFault.invalidMeshInput(
                    meshName: mesh.name,
                    reason: "vertex position is not finite in Float32"
                )
            }
            positionsXYZ.append(x)
            positionsXYZ.append(y)
            positionsXYZ.append(z)
        }

        var normalsXYZ: [Float] = []
        normalsXYZ.reserveCapacity(mesh.normals.count * 3)
        for n in mesh.normals {
            let x = Float(n.x)
            let y = Float(n.y)
            let z = Float(n.z)
            guard x.isFinite, y.isFinite, z.isFinite else {
                throw ArchVizRenderFault.invalidMeshInput(
                    meshName: mesh.name,
                    reason: "vertex normal is not finite in Float32"
                )
            }
            normalsXYZ.append(x)
            normalsXYZ.append(y)
            normalsXYZ.append(z)
        }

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

        let status: RoomXAtlasStatus = positionsXYZ.withUnsafeBufferPointer { posBuf in
            normalsXYZ.withUnsafeBufferPointer { normBuf in
                mesh.indices.withUnsafeBufferPointer { idxBuf in
                    room_xatlas_parameterize(
                        posBuf.baseAddress,
                        normBuf.baseAddress,
                        UInt32(mesh.positions.count),
                        idxBuf.baseAddress,
                        UInt32(mesh.indices.count),
                        &cOptions,
                        faultInjection.cValue,
                        &rawOutput
                    )
                }
            }
        }

        if status != RoomXAtlasStatusSuccess {
            throw translateStatus(status, meshName: mesh.name)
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
                meshName: mesh.name,
                reason: "xatlas bridge returned empty or null output buffers"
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
            guard xref >= 0 && xref < mesh.positions.count else {
                throw ArchVizRenderFault.uvOutputValidationFailed(
                    meshName: mesh.name,
                    reason: "source vertex xref \(xref) out of bounds"
                )
            }
            let u = Double(uvPtr[i * 2])
            let v = Double(uvPtr[i * 2 + 1])
            guard u.isFinite, v.isFinite else {
                throw ArchVizRenderFault.uvOutputValidationFailed(
                    meshName: mesh.name,
                    reason: "non-finite UV1 coordinate"
                )
            }
            positions.append(mesh.positions[xref])
            normals.append(mesh.normals[xref])
            tangents.append(mesh.tangents[xref])
            uv0.append(mesh.uv0[xref])
            uv1.append(SIMD2<Double>(u, v))
        }

        for idx in outIndices {
            guard Int(idx) < outVertexCount else {
                throw ArchVizRenderFault.uvOutputValidationFailed(
                    meshName: mesh.name,
                    reason: "output index \(idx) out of bounds"
                )
            }
        }

        guard outIndexCount == mesh.indices.count else {
            throw ArchVizRenderFault.uvOutputValidationFailed(
                meshName: mesh.name,
                reason: "output triangle index count \(outIndexCount) differs from source \(mesh.indices.count)"
            )
        }

        return ArchVizUVParameterizedMesh(
            meshName: mesh.name,
            sourceMeshDigest: mesh.digest,
            atlasWidth: Int(rawOutput.atlasWidth),
            atlasHeight: Int(rawOutput.atlasHeight),
            chartCount: Int(rawOutput.chartCount),
            texelsPerUnit: Double(rawOutput.texelsPerUnit),
            sourceVertexIndices: sourceVertexIndices,
            positions: positions,
            normals: normals,
            tangents: tangents,
            uv0: uv0,
            uv1: uv1,
            chartIndices: chartIndices,
            indices: outIndices,
            submeshes: mesh.submeshes
        )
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
