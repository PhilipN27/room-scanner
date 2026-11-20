import Foundation

/// Typed failures for binding ACT tee grids to a scene material. Each names the identifier that failed.
public enum RoomCeilingGridMaterialError: Error, Equatable, Sendable {
    /// The binding names no material.
    case nilBinding
    /// The binding names an identifier the scene does not declare, or one that cannot name a material.
    case unknownMaterial(materialID: String)
}

/// The scene material that every ACT main and cross tee draws.
///
/// The canonical record is brushed aluminum on the bundled metal frame resource. It is declared apart from the ACT
/// tile records, so a tee never shares a tile's finish. A nil or undeclared identifier fails typed.
public struct RoomCeilingGridMaterialBinding: Equatable, Sendable {
    /// The identifier of the canonical brushed-aluminum grid record.
    public static let canonicalIdentifier = "mat.ceiling.grid"

    /// The canonical table. Factory scenes and the compatibility path declare the record it names.
    public static let canonical = RoomCeilingGridMaterialBinding(identifier: canonicalIdentifier)

    /// The material ID of the tees. Nil names no material.
    public let identifier: String?

    public init(identifier: String?) {
        self.identifier = identifier
    }

    /// The declared brushed-aluminum grid record.
    public static func canonicalMaterial() throws -> RoomPBRMaterial {
        let resource = "builtin.metal.frame"
        return RoomPBRMaterial.opaque(
            id: try RoomArchitecturalIdentifier(validating: canonicalIdentifier),
            displayName: "Brushed aluminum grid",
            albedoResourceID: try RoomArchitecturalIdentifier(validating: resource),
            uvScale: try RoomArchitecturalResourceRepeat.uvScale(forAlbedo: resource)
        )
    }

    /// The canonical identifier as a validated value. The literal is a stable identifier, so validation cannot fail.
    static func canonicalMaterialID() throws -> RoomArchitecturalIdentifier {
        try RoomArchitecturalIdentifier(validating: canonicalIdentifier)
    }

    /// The validated material ID that the tees bind to. The ID must be declared in `declared`.
    func materialID(declared: Set<RoomArchitecturalIdentifier>) throws -> RoomArchitecturalIdentifier {
        guard let raw = identifier else {
            throw RoomCeilingGridMaterialError.nilBinding
        }
        guard let id = try? RoomArchitecturalIdentifier(validating: raw), declared.contains(id) else {
            throw RoomCeilingGridMaterialError.unknownMaterial(materialID: raw)
        }
        return id
    }
}
