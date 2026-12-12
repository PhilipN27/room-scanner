import Foundation
import Metal
import simd
import RoomScanCore
import Satin

/// Narrow app-owned adapter isolating the archived Hi-Rez/Satin package behind app-owned contracts.
/// No Satin type or error may escape this file's interface.
final class RoomSatinRendererAdapter: ArchVizSceneRenderAdapting {
    static let backendIdentifier = "app.archviz.satin-adapter"
    static let pinnedRevision = "a91c469f517cef1946d5ed4dd9771df4843a30ef"

    enum InjectedFault: Equatable, Sendable {
        case none
        case metalDeviceUnavailable
        case contextCreationFailed(String)
        case geometryConversionFailed(String)
        case materialCreationFailed(String)
        case vendorRuntimeError(stage: String, message: String)
    }

    /// Heap-owned UInt32 index backing kept alive by Satin.ElementBuffer.source so its raw pointer never dangles.
    private final class RetainedUInt32Storage {
        let buffer: UnsafeMutableBufferPointer<UInt32>

        init(_ values: [UInt32]) {
            self.buffer = UnsafeMutableBufferPointer<UInt32>.allocate(capacity: values.count)
            _ = self.buffer.initialize(from: values)
        }

        deinit {
            buffer.deallocate()
        }
    }

    private struct SyntheticVendorError: Error, LocalizedError {
        let detail: String
        var errorDescription: String? { detail }
    }

    private let deviceProvider: () -> MTLDevice?
    private let sampleCount: Int
    private let colorPixelFormat: MTLPixelFormat
    private let depthPixelFormat: MTLPixelFormat
    private let faultInjection: InjectedFault

    init(
        deviceProvider: @escaping () -> MTLDevice? = { MTLCreateSystemDefaultDevice() },
        sampleCount: Int = 1,
        colorPixelFormat: MTLPixelFormat = .bgra8Unorm_srgb,
        depthPixelFormat: MTLPixelFormat = .depth32Float,
        faultInjection: InjectedFault = .none
    ) {
        self.deviceProvider = deviceProvider
        self.sampleCount = sampleCount
        self.colorPixelFormat = colorPixelFormat
        self.depthPixelFormat = depthPixelFormat
        self.faultInjection = faultInjection
    }

    func describeBackend() throws -> ArchVizRenderBackendDescriptor {
        let context = try makeSatinContext()
        return ArchVizRenderBackendDescriptor(
            backendIdentifier: Self.backendIdentifier,
            pinnedRevision: Self.pinnedRevision,
            metalDeviceName: context.device.name,
            sampleCount: context.sampleCount,
            colorPixelFormatRawValue: context.colorPixelFormat.rawValue,
            depthPixelFormatRawValue: context.depthPixelFormat.rawValue
        )
    }

    func prepareGeometry(from mesh: RoomNeutralMesh) throws -> ArchVizPreparedGeometrySummary {
        let context = try makeSatinContext()
        return try prepareGeometry(from: mesh, context: context)
    }

    func prepareMaterial(from material: RoomPBRMaterial, finishID: String) throws -> ArchVizPreparedMaterialSummary {
        guard !finishID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ArchVizRenderFault.satinMaterialCreationFailed(finishID: finishID, reason: "blank finish identifier")
        }
        if case .materialCreationFailed(let reason) = faultInjection {
            throw ArchVizRenderFault.satinMaterialCreationFailed(finishID: finishID, reason: reason)
        }
        if case .vendorRuntimeError(let stage, let message) = faultInjection {
            return try translateVendorFailure(stage: stage) {
                throw SyntheticVendorError(detail: message)
            }
        }

        let values = [
            material.baseColorTint.red, material.baseColorTint.green, material.baseColorTint.blue,
            material.metallic.factor, material.roughness.factor, material.opacity,
            material.transmission.amount, material.transmission.indexOfRefraction, material.transmission.roughness,
            material.emission.color.red, material.emission.color.green, material.emission.color.blue,
            material.emission.intensityNits
        ]
        guard values.allSatisfy(\.isFinite) else {
            throw ArchVizRenderFault.satinMaterialCreationFailed(finishID: finishID, reason: "non-finite PBR parameter")
        }

        let satinMaterial = try translateVendorFailure(stage: "material-preparation") { () -> Satin.PhysicalMaterial in
            let base = simd_float4(
                Float(material.baseColorTint.red),
                Float(material.baseColorTint.green),
                Float(material.baseColorTint.blue),
                Float(material.opacity)
            )
            let emissiveScale = Float(min(max(material.emission.intensityNits, 0.0), RoomPBRMaterialLimits.maximumIntensityNits))
            let emissive = simd_float4(
                Float(material.emission.color.red) * emissiveScale,
                Float(material.emission.color.green) * emissiveScale,
                Float(material.emission.color.blue) * emissiveScale,
                1.0
            )
            return Satin.PhysicalMaterial(
                baseColor: base,
                metallic: Float(material.metallic.factor),
                roughness: Float(material.roughness.factor),
                emissiveColor: emissive,
                transmission: Float(material.transmission.amount),
                ior: Float(material.transmission.indexOfRefraction)
            )
        }

        return ArchVizPreparedMaterialSummary(
            finishID: finishID,
            baseColor: satinMaterial.baseColor,
            metallic: satinMaterial.metallic,
            roughness: satinMaterial.roughness,
            transmission: satinMaterial.transmission,
            indexOfRefraction: satinMaterial.ior,
            emissiveColor: satinMaterial.emissiveColor
        )
    }

    func prepareScene(
        meshes: [RoomNeutralSceneMesh],
        materialsByID: [RoomArchitecturalIdentifier: RoomPBRMaterial]
    ) throws -> ArchVizPreparedSceneSummary {
        guard !meshes.isEmpty else {
            throw ArchVizRenderFault.invalidMeshInput(
                meshName: "scene",
                reason: "composed scene has no renderable meshes"
            )
        }
        let context = try makeSatinContext()
        let backend = ArchVizRenderBackendDescriptor(
            backendIdentifier: Self.backendIdentifier,
            pinnedRevision: Self.pinnedRevision,
            metalDeviceName: context.device.name,
            sampleCount: context.sampleCount,
            colorPixelFormatRawValue: context.colorPixelFormat.rawValue,
            depthPixelFormatRawValue: context.depthPixelFormat.rawValue
        )

        var preparedMaterials: [RoomArchitecturalIdentifier: ArchVizPreparedMaterialSummary] = [:]
        for materialID in materialsByID.keys.sorted() {
            if let material = materialsByID[materialID] {
                preparedMaterials[materialID] = try prepareMaterial(from: material, finishID: materialID.rawValue)
            }
        }

        var geometries: [ArchVizPreparedGeometrySummary] = []
        geometries.reserveCapacity(meshes.count)
        var sceneMin = SIMD3<Float>(repeating: .greatestFiniteMagnitude)
        var sceneMax = SIMD3<Float>(repeating: -.greatestFiniteMagnitude)

        for entry in meshes {
            let summary = try prepareGeometry(from: entry.mesh, context: context)
            geometries.append(summary)
            sceneMin = simd_min(sceneMin, summary.boundsMin)
            sceneMax = simd_max(sceneMax, summary.boundsMax)
        }

        guard sceneMin.x.isFinite, sceneMin.y.isFinite, sceneMin.z.isFinite,
              sceneMax.x.isFinite, sceneMax.y.isFinite, sceneMax.z.isFinite else {
            throw ArchVizRenderFault.satinGeometryConversionFailed(
                meshName: "scene",
                reason: "scene bounds are non-finite"
            )
        }

        return ArchVizPreparedSceneSummary(
            backend: backend,
            geometries: geometries,
            materials: preparedMaterials,
            sceneBoundsMin: sceneMin,
            sceneBoundsMax: sceneMax
        )
    }

    private func prepareGeometry(from mesh: RoomNeutralMesh, context: Satin.Context) throws -> ArchVizPreparedGeometrySummary {
        guard !mesh.positions.isEmpty, !mesh.indices.isEmpty, mesh.indices.count % 3 == 0 else {
            throw ArchVizRenderFault.invalidMeshInput(
                meshName: mesh.name,
                reason: "mesh must contain non-empty triangle geometry"
            )
        }
        if case .geometryConversionFailed(let reason) = faultInjection {
            throw ArchVizRenderFault.satinGeometryConversionFailed(meshName: mesh.name, reason: reason)
        }
        if case .vendorRuntimeError(let stage, let message) = faultInjection {
            return try translateVendorFailure(stage: stage) {
                throw SyntheticVendorError(detail: message)
            }
        }

        let geometry = try translateVendorFailure(stage: "geometry-preparation") {
            try buildSatinGeometry(from: mesh, context: context)
        }

        let bounds = geometry.bounds
        guard bounds.min.x.isFinite, bounds.min.y.isFinite, bounds.min.z.isFinite,
              bounds.max.x.isFinite, bounds.max.y.isFinite, bounds.max.z.isFinite else {
            throw ArchVizRenderFault.satinGeometryConversionFailed(
                meshName: mesh.name,
                reason: "computed Satin bounds are non-finite"
            )
        }

        return ArchVizPreparedGeometrySummary(
            meshName: mesh.name,
            sourceMeshDigest: mesh.digest,
            vertexCount: geometry.vertexCount,
            indexCount: geometry.indexCount,
            triangleCount: geometry.indexCount / 3,
            submeshCount: mesh.submeshes.count,
            boundsMin: bounds.min,
            boundsMax: bounds.max
        )
    }

    private func makeSatinContext() throws -> Satin.Context {
        switch faultInjection {
        case .metalDeviceUnavailable:
            throw ArchVizRenderFault.metalDeviceUnavailable
        case .contextCreationFailed(let reason):
            throw ArchVizRenderFault.satinContextCreationFailed(reason: reason)
        case .vendorRuntimeError(let stage, let message):
            return try translateVendorFailure(stage: stage) {
                throw SyntheticVendorError(detail: message)
            }
        case .none, .geometryConversionFailed, .materialCreationFailed:
            break
        }

        guard sampleCount > 0 else {
            throw ArchVizRenderFault.satinContextCreationFailed(reason: "sample count must be positive")
        }
        guard let device = deviceProvider() else {
            throw ArchVizRenderFault.metalDeviceUnavailable
        }
        return Satin.Context(
            device: device,
            sampleCount: sampleCount,
            colorPixelFormat: colorPixelFormat,
            depthPixelFormat: depthPixelFormat
        )
    }

    private func buildSatinGeometry(from mesh: RoomNeutralMesh, context: Satin.Context) throws -> Satin.Geometry {
        let positions = mesh.positions.map { simd_float3(Float($0.x), Float($0.y), Float($0.z)) }
        let normals = mesh.normals.map { simd_float3(Float($0.x), Float($0.y), Float($0.z)) }
        let texcoords = mesh.uv0.map { simd_float2(Float($0.x), Float($0.y)) }

        guard positions.allSatisfy({ $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }),
              normals.allSatisfy({ $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }),
              texcoords.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else {
            throw ArchVizRenderFault.satinGeometryConversionFailed(
                meshName: mesh.name,
                reason: "float32 vertex conversion produced non-finite values"
            )
        }

        let geometry = Satin.Geometry(primitiveType: .triangle, windingOrder: .counterClockwise)
        geometry.addAttribute(Float3BufferAttribute(defaultValue: .zero, data: positions), for: .Position)
        geometry.addAttribute(Float3BufferAttribute(defaultValue: simd_float3(0, 1, 0), data: normals), for: .Normal)
        geometry.addAttribute(Float2BufferAttribute(defaultValue: .zero, data: texcoords), for: .Texcoord)

        let retainedIndices = RetainedUInt32Storage(mesh.indices)
        geometry.setElements(
            ElementBuffer(
                type: .uint32,
                data: UnsafeMutableRawPointer(retainedIndices.buffer.baseAddress),
                count: retainedIndices.buffer.count,
                source: retainedIndices
            )
        )
        geometry.context = context
        geometry.update()

        guard !geometry.vertexBuffers.isEmpty, geometry.indexBuffer != nil else {
            throw ArchVizRenderFault.satinGeometryConversionFailed(
                meshName: mesh.name,
                reason: "Metal buffer creation returned nil"
            )
        }
        return geometry
    }

    private func translateVendorFailure<T>(stage: String, _ work: () throws -> T) throws -> T {
        do {
            return try work()
        } catch let fault as ArchVizRenderFault {
            throw fault
        } catch {
            throw ArchVizRenderFault.satinRenderBackendFailed(
                stage: stage,
                reason: error.localizedDescription
            )
        }
    }
}
