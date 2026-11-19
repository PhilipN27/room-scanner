import Foundation

/// Typed failures for neutral scene generation. A failed call returns no nodes, meshes, or digest.
public enum RoomNeutralSceneError: Error, Equatable, Sendable {
    /// Wall solids failed. The underlying error names the wall or opening.
    case wallVolumes(RoomWallVolumeError)
    /// A shell component failed. The underlying error names the element.
    case shell(RoomNeutralMeshError)
    /// An opening assembly failed. The underlying error names the opening.
    case openings(RoomOpeningAssemblyError)
    /// An opening component has no declared scene material. The underlying error names the slot or mesh.
    case openingMaterial(RoomOpeningMaterialError)
    /// A placed pharmacy fixture failed to generate. The underlying error names the fixture part or slot.
    case fixtures(RoomPharmacyAssemblyError)
    /// A generated mesh failed output validation before anything was returned.
    case invalidOutput(name: String, reason: String)
}

/// The generation stages, in the order they run. A fault hook names the stage it interrupts.
public enum RoomNeutralSceneStage: String, CaseIterable, Sendable, Equatable {
    case walls
    case shell
    case openings
    case fixtures
    case validation
}

/// The family that a generated mesh belongs to.
public enum RoomNeutralSceneMeshKind: Equatable, Sendable {
    case wall
    case shell(RoomArchitecturalShellComponentKind)
    case opening(RoomOpeningComponentKind)
    case fixture(RoomArchitecturalIdentifier, RoomPharmacySignatureComponent)
}

/// The placement of one node as a rigid transform. Generated geometry is already in scene meters, so
/// every node in this output uses the identity transform.
public struct RoomNeutralTransform: Equatable, Sendable {
    public let translation: SIMD3<Double>
    /// A unit quaternion as (x, y, z, w).
    public let rotation: SIMD4<Double>

    public static let identity = RoomNeutralTransform(translation: SIMD3(0, 0, 0), rotation: SIMD4(0, 0, 0, 1))

    public init(translation: SIMD3<Double>, rotation: SIMD4<Double>) {
        self.translation = translation
        self.rotation = rotation
    }
}

/// One generated mesh with the schema material of each submesh.
public struct RoomNeutralSceneMesh: Equatable, Sendable {
    public let kind: RoomNeutralSceneMeshKind
    public let mesh: RoomNeutralMesh
    /// The scene material of each submesh, in submesh order. Validation rejects a nil opening submesh.
    public let submeshMaterialIDs: [RoomArchitecturalIdentifier?]
    /// True when the mesh must pass the closed-solid rules. An open surface, such as an exposed plenum, does not.
    public let isClosedSolid: Bool
}

/// A named node that places one mesh.
public struct RoomNeutralSceneNode: Equatable, Sendable {
    public let name: String
    /// The index of the placed mesh in `RoomNeutralSceneOutput.meshes`.
    public let meshIndex: Int
    public let transform: RoomNeutralTransform
}

/// The complete neutral output of one scene. Nodes and meshes are in canonical order.
public struct RoomNeutralSceneOutput: Equatable, Sendable {
    public let nodes: [RoomNeutralSceneNode]
    public let meshes: [RoomNeutralSceneMesh]
    /// SHA-256 over every node name, transform, mesh digest, submesh material, and closed-solid flag, in order.
    public let digest: String
}

/// Generates every supported element of a scene into one neutral output.
///
/// Each stage builds privately. The output is assembled, validated, and digested only after every
/// stage succeeds, so a failed call returns no partial mesh, node, or digest. Output order depends only
/// on element family and identifier, never on input order or dictionary iteration.
public enum RoomNeutralSceneGenerator {
    /// Generates the scene. `openingMaterials` binds each opening slot to a declared scene material, and
    /// defaults to the canonical table. `faults` may return a typed error to stop a stage before it runs,
    /// which lets tests inject failures at each stage.
    public static func generate(
        _ scene: RoomArchitecturalScene,
        openingMaterials: RoomOpeningMaterialBindings = .canonical,
        faults: (RoomNeutralSceneStage) -> RoomNeutralSceneError? = { _ in nil }
    ) throws -> RoomNeutralSceneOutput {
        let parts = try collectParts(scene, openingMaterials: openingMaterials, faults: faults)
        try stage(.validation, faults)
        return try assemble(parts, materialIDs: Set(scene.materials.map(\.id)))
    }

    /// Builds every family's parts for the scene in build order, before ordering and validation.
    static func collectParts(
        _ scene: RoomArchitecturalScene,
        openingMaterials: RoomOpeningMaterialBindings = .canonical,
        faults: (RoomNeutralSceneStage) -> RoomNeutralSceneError?
    ) throws -> [RoomNeutralScenePart] {
        var parts: [RoomNeutralScenePart] = []

        try stage(.walls, faults)
        do {
            for volume in try RoomArchitecturalWallVolumes.volumes(for: scene) {
                parts.append(RoomNeutralScenePart(
                    kind: .wall,
                    mesh: volume.mesh,
                    submeshMaterialIDs: volume.slotMaterialIDs.map { Optional($0) },
                    isClosedSolid: true
                ))
            }
        } catch let error as RoomWallVolumeError {
            throw RoomNeutralSceneError.wallVolumes(error)
        }

        try stage(.shell, faults)
        do {
            for component in try RoomArchitecturalShellMeshes.components(for: scene) {
                parts.append(RoomNeutralScenePart(
                    kind: .shell(component.kind),
                    mesh: component.mesh,
                    submeshMaterialIDs: Array(repeating: component.materialID, count: component.mesh.submeshes.count),
                    isClosedSolid: component.isClosedSolid
                ))
            }
        } catch let error as RoomNeutralMeshError {
            throw RoomNeutralSceneError.shell(error)
        }

        try stage(.openings, faults)
        let declared = Set(scene.materials.map(\.id))
        do {
            for assembly in try RoomOpeningAssemblies.assemblies(for: scene) {
                for component in assembly.components {
                    let materialID = try openingMaterials.materialID(for: component.materialSlot, declared: declared)
                    parts.append(RoomNeutralScenePart(
                        kind: .opening(component.kind),
                        mesh: component.mesh,
                        submeshMaterialIDs: Array(repeating: materialID, count: component.mesh.submeshes.count),
                        isClosedSolid: true
                    ))
                }
            }
        } catch let error as RoomOpeningAssemblyError {
            throw RoomNeutralSceneError.openings(error)
        } catch let error as RoomOpeningMaterialError {
            throw RoomNeutralSceneError.openingMaterial(error)
        }

        try stage(.fixtures, faults)
        do {
            for fixture in scene.fixtures {
                for part in try RoomPharmacyFixtureAssembly.parts(for: fixture) {
                    let materialIDs = try RoomPharmacyFixtureAssembly.submeshMaterialIDs(for: part, fixture: fixture)
                    parts.append(RoomNeutralScenePart(
                        kind: .fixture(fixture.id, part.component),
                        mesh: part.mesh,
                        submeshMaterialIDs: materialIDs.map { Optional($0) },
                        isClosedSolid: true
                    ))
                }
            }
        } catch let error as RoomPharmacyAssemblyError {
            throw RoomNeutralSceneError.fixtures(error)
        }

        return parts
    }

    /// Validates, orders, and digests generated parts. Input order does not affect the result.
    static func assemble(
        _ parts: [RoomNeutralScenePart],
        materialIDs: Set<RoomArchitecturalIdentifier>
    ) throws -> RoomNeutralSceneOutput {
        var entries: [(part: RoomNeutralScenePart, digest: String)] = []
        for part in parts {
            try validate(part, materialIDs: materialIDs)
            entries.append((part, part.mesh.digest))
        }
        entries.sort { lhs, rhs in
            (lhs.part.kind.rank, lhs.part.mesh.name, lhs.digest) < (rhs.part.kind.rank, rhs.part.mesh.name, rhs.digest)
        }

        var seen = Set<String>()
        var nodes: [RoomNeutralSceneNode] = []
        var meshes: [RoomNeutralSceneMesh] = []
        var lines: [String] = []
        for (index, entry) in entries.enumerated() {
            let name = entry.part.mesh.name
            guard seen.insert(name).inserted else {
                throw RoomNeutralSceneError.invalidOutput(name: name, reason: "duplicate node name")
            }
            meshes.append(RoomNeutralSceneMesh(
                kind: entry.part.kind.sceneKind,
                mesh: entry.part.mesh,
                submeshMaterialIDs: entry.part.submeshMaterialIDs,
                isClosedSolid: entry.part.isClosedSolid
            ))
            nodes.append(RoomNeutralSceneNode(name: name, meshIndex: index, transform: .identity))
            let materials = entry.part.submeshMaterialIDs.map { $0?.rawValue ?? "-" }.joined(separator: ",")
            lines.append("\(name)|\(entry.part.kind.rank)|\(entry.digest)|\(materials)|\(entry.part.isClosedSolid)|identity")
        }
        return RoomNeutralSceneOutput(
            nodes: nodes,
            meshes: meshes,
            digest: RoomSHA256.hexDigest(of: Data(lines.joined(separator: "\n").utf8))
        )
    }

    /// Checks one generated mesh against the output rules. Every failure is typed and names the mesh.
    static func validate(_ part: RoomNeutralScenePart, materialIDs: Set<RoomArchitecturalIdentifier>) throws {
        let mesh = part.mesh
        func invalid(_ reason: String) -> RoomNeutralSceneError {
            RoomNeutralSceneError.invalidOutput(name: mesh.name, reason: reason)
        }
        guard !mesh.name.isEmpty else { throw invalid("empty name") }
        // Shape, index, and submesh rules come before any geometry check, because the welding
        // report indexes the arrays directly.
        let vertexCount = mesh.positions.count
        guard mesh.normals.count == vertexCount, mesh.tangents.count == vertexCount, mesh.uv0.count == vertexCount else {
            throw invalid("attribute counts differ")
        }
        guard mesh.indices.count % 3 == 0 else { throw invalid("index count is not a multiple of three") }
        guard mesh.indices.allSatisfy({ Int($0) < vertexCount }) else { throw invalid("index out of range") }
        var covered = 0
        for submesh in mesh.submeshes {
            guard submesh.indexStart >= 0, submesh.indexCount >= 0,
                  submesh.indexStart + submesh.indexCount <= mesh.indices.count
            else {
                throw invalid("submesh range out of bounds")
            }
            covered += submesh.indexCount
        }
        guard covered == mesh.indices.count else { throw invalid("submeshes do not cover all indices") }
        // Finite and bounded before welding, which converts each coordinate to a fixed-point integer.
        let bound = RoomArchitecturalUnits.maximumAbsoluteMeters
        func isBounded(_ value: Double) -> Bool {
            value.isFinite && abs(value) <= bound
        }
        guard mesh.positions.allSatisfy({ isBounded($0.x) && isBounded($0.y) && isBounded($0.z) }) else {
            throw invalid("position is non-finite or out of range")
        }
        guard mesh.normals.allSatisfy({ isBounded($0.x) && isBounded($0.y) && isBounded($0.z) }),
              mesh.tangents.allSatisfy({ isBounded($0.x) && isBounded($0.y) && isBounded($0.z) && $0.w.isFinite }),
              mesh.uv0.allSatisfy({ isBounded($0.x) && isBounded($0.y) })
        else {
            throw invalid("attribute is non-finite or out of range")
        }
        guard part.submeshMaterialIDs.count == mesh.submeshes.count else {
            throw invalid("material count differs from submesh count")
        }
        if case .opening = part.kind, part.submeshMaterialIDs.contains(where: { $0 == nil }) {
            throw RoomNeutralSceneError.openingMaterial(.unboundSubmesh(mesh: mesh.name))
        }
        for id in part.submeshMaterialIDs {
            if let id, !materialIDs.contains(id) {
                throw invalid("material \(id.rawValue) is not in the scene")
            }
        }
        for normal in mesh.normals where abs(length(normal) - 1) > 1e-9 {
            throw invalid("normal is not unit length")
        }
        for tangent in mesh.tangents {
            let direction = SIMD3<Double>(tangent.x, tangent.y, tangent.z)
            guard abs(length(direction) - 1) <= 1e-9, abs(abs(tangent.w) - 1) <= 1e-12 else {
                throw invalid("tangent frame is not a unit basis")
            }
        }
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        guard report.degenerateTriangleCount == 0 else { throw invalid("degenerate triangle") }
        if part.isClosedSolid {
            guard report.boundaryEdgeCount == 0, report.nonManifoldEdgeCount == 0 else {
                throw invalid("open or non-manifold edges")
            }
            guard report.isOutwardOriented, report.signedVolume > 0 else {
                throw invalid("inverted or zero-volume solid")
            }
        }
    }

    private static func stage(
        _ stage: RoomNeutralSceneStage,
        _ faults: (RoomNeutralSceneStage) -> RoomNeutralSceneError?
    ) throws {
        if let error = faults(stage) {
            throw error
        }
    }

    private static func length(_ vector: SIMD3<Double>) -> Double {
        (vector * vector).sum().squareRoot()
    }
}

/// One mesh before ordering, with the family that decides its place in the output.
struct RoomNeutralScenePart {
    enum Kind {
        case wall
        case shell(RoomArchitecturalShellComponentKind)
        case opening(RoomOpeningComponentKind)
        case fixture(RoomArchitecturalIdentifier, RoomPharmacySignatureComponent)

        /// Walls come first, then shell components, then opening components, then placed fixtures.
        var rank: Int {
            switch self {
            case .wall: return 0
            case .shell: return 1
            case .opening: return 2
            case .fixture: return 3
            }
        }

        var sceneKind: RoomNeutralSceneMeshKind {
            switch self {
            case .wall: return .wall
            case let .shell(kind): return .shell(kind)
            case let .opening(kind): return .opening(kind)
            case let .fixture(identifier, component): return .fixture(identifier, component)
            }
        }
    }

    let kind: Kind
    let mesh: RoomNeutralMesh
    let submeshMaterialIDs: [RoomArchitecturalIdentifier?]
    let isClosedSolid: Bool
}
