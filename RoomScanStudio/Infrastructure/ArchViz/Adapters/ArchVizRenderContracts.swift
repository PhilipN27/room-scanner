import Foundation
import simd
import RoomScanCore

/// App-owned UV1 chart generation and packing options.
struct ArchVizUVParameterizationOptions: Equatable, Sendable {
    static let defaultParameterizerID = "xatlas-f700c7790aaa030e794b52ba7791a05c085faf0c-v1"

    let resolution: UInt32
    let padding: UInt32
    let texelsPerUnit: Float
    let maxChartSize: UInt32
    let maxIterations: UInt32
    let maxCost: Float
    let normalDeviationWeight: Float
    let normalSeamWeight: Float
    let bilinear: Bool
    let blockAlign: Bool
    let bruteForce: Bool
    let rotateChartsToAxis: Bool
    let rotateCharts: Bool

    init(
        resolution: UInt32 = 512,
        padding: UInt32 = 2,
        texelsPerUnit: Float = 0,
        maxChartSize: UInt32 = 0,
        maxIterations: UInt32 = 1,
        maxCost: Float = 2.0,
        normalDeviationWeight: Float = 2.0,
        normalSeamWeight: Float = 4.0,
        bilinear: Bool = true,
        blockAlign: Bool = false,
        bruteForce: Bool = false,
        rotateChartsToAxis: Bool = true,
        rotateCharts: Bool = true
    ) {
        self.resolution = resolution
        self.padding = padding
        self.texelsPerUnit = texelsPerUnit
        self.maxChartSize = maxChartSize
        self.maxIterations = maxIterations
        self.maxCost = maxCost
        self.normalDeviationWeight = normalDeviationWeight
        self.normalSeamWeight = normalSeamWeight
        self.bilinear = bilinear
        self.blockAlign = blockAlign
        self.bruteForce = bruteForce
        self.rotateChartsToAxis = rotateChartsToAxis
        self.rotateCharts = rotateCharts
    }

    func canonicalChartSettings(parameterizerID: String = Self.defaultParameterizerID) throws -> RoomUVChartSettings {
        try RoomUVChartSettings(
            parameterizerID: parameterizerID,
            resolution: resolution,
            padding: padding,
            texelsPerUnit: texelsPerUnit,
            maxChartSize: maxChartSize,
            maxIterations: maxIterations,
            maxCost: maxCost,
            normalDeviationWeight: normalDeviationWeight,
            normalSeamWeight: normalSeamWeight,
            bilinear: bilinear,
            blockAlign: blockAlign,
            bruteForce: bruteForce,
            rotateChartsToAxis: rotateChartsToAxis,
            rotateCharts: rotateCharts
        )
    }
}

/// App-owned raw mesh input for UV1 parameterization. Accepts both validated neutral meshes and
/// untrusted/malformed attribute arrays so pre-parameterization guards can reject every invalid case.
struct ArchVizUVMeshInput: Equatable, Sendable {
    let name: String
    let positions: [SIMD3<Double>]
    let normals: [SIMD3<Double>]
    let tangents: [SIMD4<Double>]
    let uv0: [SIMD2<Double>]
    let indices: [UInt32]
    let submeshes: [RoomNeutralSubmesh]

    var triangleCount: Int { indices.count / 3 }

    init(
        name: String,
        positions: [SIMD3<Double>],
        normals: [SIMD3<Double>],
        tangents: [SIMD4<Double>],
        uv0: [SIMD2<Double>],
        indices: [UInt32],
        submeshes: [RoomNeutralSubmesh]
    ) {
        self.name = name
        self.positions = positions
        self.normals = normals
        self.tangents = tangents
        self.uv0 = uv0
        self.indices = indices
        self.submeshes = submeshes
    }

    init(_ mesh: RoomNeutralMesh) {
        self.name = mesh.name
        self.positions = mesh.positions
        self.normals = mesh.normals
        self.tangents = mesh.tangents
        self.uv0 = mesh.uv0
        self.indices = mesh.indices
        self.submeshes = mesh.submeshes
    }
}

/// App-owned immutable result of UV1 parameterization. Source geometry attributes (positions, normals,
/// tangents, UV0) are remapped and preserved in owned Swift storage after vendor state is released,
/// and canonical input/settings/cache/artifact digests are attached.
struct ArchVizUVParameterizedMesh: Equatable, Sendable {
    let meshName: String
    let sourceMeshDigest: String
    let atlasWidth: Int
    let atlasHeight: Int
    let atlasCount: Int
    let chartCount: Int
    let texelsPerUnit: Double
    let sourceVertexIndices: [UInt32]
    let positions: [SIMD3<Double>]
    let normals: [SIMD3<Double>]
    let tangents: [SIMD4<Double>]
    let uv0: [SIMD2<Double>]
    let uv1: [SIMD2<Double>]
    let chartIndices: [Int32]
    let indices: [UInt32]
    let submeshes: [RoomNeutralSubmesh]
    let inputDigest: String
    let settingsDigest: String
    let uvCacheKey: String
    let artifactDigest: String

    var vertexCount: Int { positions.count }
    var triangleCount: Int { indices.count / 3 }
}

/// App-owned UV parameterization boundary.
protocol ArchVizUVParameterizing: Sendable {
    func parameterize(
        _ mesh: RoomNeutralMesh,
        options: ArchVizUVParameterizationOptions
    ) throws -> ArchVizUVParameterizedMesh

    func parameterize(
        _ input: ArchVizUVMeshInput,
        options: ArchVizUVParameterizationOptions
    ) throws -> ArchVizUVParameterizedMesh
}

extension ArchVizUVParameterizing {
    func parameterize(
        _ mesh: RoomNeutralMesh,
        options: ArchVizUVParameterizationOptions
    ) throws -> ArchVizUVParameterizedMesh {
        try parameterize(ArchVizUVMeshInput(mesh), options: options)
    }
}

/// App-owned summary of the active rendering backend without exposing vendor types.
struct ArchVizRenderBackendDescriptor: Equatable, Sendable {
    let backendIdentifier: String
    let pinnedRevision: String
    let metalDeviceName: String
    let sampleCount: Int
    let colorPixelFormatRawValue: UInt
    let depthPixelFormatRawValue: UInt
}

/// App-owned summary of a mesh uploaded to the renderer adapter.
struct ArchVizPreparedGeometrySummary: Equatable, Sendable {
    let meshName: String
    let sourceMeshDigest: String
    let vertexCount: Int
    let indexCount: Int
    let triangleCount: Int
    let submeshCount: Int
    let boundsMin: SIMD3<Float>
    let boundsMax: SIMD3<Float>
}

/// App-owned summary of a PBR material translated through the renderer adapter.
struct ArchVizPreparedMaterialSummary: Equatable, Sendable {
    let finishID: String
    let baseColor: SIMD4<Float>
    let metallic: Float
    let roughness: Float
    let transmission: Float
    let indexOfRefraction: Float
    let emissiveColor: SIMD4<Float>
}

/// App-owned summary of an entire composed scene prepared through the Satin adapter.
struct ArchVizPreparedSceneSummary: Equatable, Sendable {
    let backend: ArchVizRenderBackendDescriptor
    let geometries: [ArchVizPreparedGeometrySummary]
    let materials: [RoomArchitecturalIdentifier: ArchVizPreparedMaterialSummary]
    let sceneBoundsMin: SIMD3<Float>
    let sceneBoundsMax: SIMD3<Float>
}

/// App-owned scene rendering adapter boundary.
protocol ArchVizSceneRenderAdapting {
    func describeBackend() throws -> ArchVizRenderBackendDescriptor
    func prepareGeometry(from mesh: RoomNeutralMesh) throws -> ArchVizPreparedGeometrySummary
    func prepareMaterial(from material: RoomPBRMaterial, finishID: String) throws -> ArchVizPreparedMaterialSummary
    func prepareScene(
        meshes: [RoomNeutralSceneMesh],
        materialsByID: [RoomArchitecturalIdentifier: RoomPBRMaterial]
    ) throws -> ArchVizPreparedSceneSummary
}
