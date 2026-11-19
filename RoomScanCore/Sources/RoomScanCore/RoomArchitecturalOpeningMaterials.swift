import Foundation

/// Typed failures for binding opening components to scene materials. Each names the slot it failed for.
public enum RoomOpeningMaterialError: Error, Equatable, Sendable {
    /// The binding table has no entry for the slot, so the slot is unbound.
    case missingBinding(slot: RoomOpeningMaterialSlot)
    /// The binding table has an entry for the slot that names no material.
    case nilBinding(slot: RoomOpeningMaterialSlot)
    /// The slot names a material the scene does not declare, or an identifier that cannot name a material.
    case unknownMaterial(slot: RoomOpeningMaterialSlot, materialID: String)
    /// An opening submesh reached output without a scene material.
    case unboundSubmesh(mesh: String)
}

/// The scene material that each opening material slot draws.
///
/// Frame, sill, and header members all draw the frame slot, so they share the frame material. Glazing keeps
/// its own glass material, so frame and glass semantics never merge. The table is a value, so generation can
/// take a different table, and every way that table can fail is typed.
public struct RoomOpeningMaterialBindings: Equatable, Sendable {
    /// The canonical table. Factory scenes and fixtures declare the materials it names.
    public static let canonical = RoomOpeningMaterialBindings(identifiers: [
        .frame: "mat.opening.frame",
        .leaf: "mat.opening.leaf",
        .casing: "mat.opening.casing",
        .glazing: "mat.opening.glass",
        .ledge: "mat.opening.ledge"
    ])

    /// The material ID of each slot. An absent key leaves the slot unbound. A nil value names no material.
    public let identifiers: [RoomOpeningMaterialSlot: String?]

    public init(identifiers: [RoomOpeningMaterialSlot: String?]) {
        self.identifiers = identifiers
    }

    /// The declared materials for the canonical table, in slot order.
    public static func canonicalMaterials() throws -> [RoomPBRMaterial] {
        try [
            opaque("mat.opening.frame", "Opening frame", resource: "builtin.metal.frame"),
            opaque("mat.opening.leaf", "Door leaf", resource: "builtin.wood.door"),
            opaque("mat.opening.casing", "Casing trim", resource: "builtin.wood.trim"),
            glass("mat.opening.glass", "Glazing", resource: "builtin.glass.clear"),
            opaque("mat.opening.ledge", "Counter ledge", resource: "builtin.laminate.counter"),
        ]
    }

    /// The validated material ID that `slot` binds to. The ID must be declared in `declared`.
    func materialID(
        for slot: RoomOpeningMaterialSlot,
        declared: Set<RoomArchitecturalIdentifier>
    ) throws -> RoomArchitecturalIdentifier {
        guard let entry = identifiers[slot] else {
            throw RoomOpeningMaterialError.missingBinding(slot: slot)
        }
        guard let raw = entry else {
            throw RoomOpeningMaterialError.nilBinding(slot: slot)
        }
        guard let id = try? RoomArchitecturalIdentifier(validating: raw), declared.contains(id) else {
            throw RoomOpeningMaterialError.unknownMaterial(slot: slot, materialID: raw)
        }
        return id
    }

    private static func opaque(_ id: String, _ name: String, resource: String) throws -> RoomPBRMaterial {
        RoomPBRMaterial.opaque(
            id: try RoomArchitecturalIdentifier(validating: id),
            displayName: name,
            albedoResourceID: try RoomArchitecturalIdentifier(validating: resource),
            uvScale: RoomArchitecturalUVScale(widthMeters: 0.6096, heightMeters: 0.6096)
        )
    }

    /// Clear glass: fully transmissive and smooth, with the index of refraction of soda-lime glass.
    private static func glass(_ id: String, _ name: String, resource: String) throws -> RoomPBRMaterial {
        RoomPBRMaterial(
            id: try RoomArchitecturalIdentifier(validating: id),
            displayName: name,
            uvScale: RoomArchitecturalUVScale(widthMeters: 0.6096, heightMeters: 0.6096),
            albedoResourceID: try RoomArchitecturalIdentifier(validating: resource),
            baseColorTint: RoomPBRColor(red: 1, green: 1, blue: 1),
            normal: RoomPBRNormalChannel(strength: 1, mapResourceID: nil),
            roughness: RoomPBRScalarChannel(factor: 0, mapResourceID: nil),
            metallic: RoomPBRScalarChannel(factor: 0, mapResourceID: nil),
            opacity: 1,
            transmission: RoomPBRTransmission(indexOfRefraction: 1.52, amount: 1, roughness: 0),
            emission: RoomPBREmission(color: RoomPBRColor(red: 0, green: 0, blue: 0), intensityNits: 0, mapResourceID: nil)
        )
    }
}
