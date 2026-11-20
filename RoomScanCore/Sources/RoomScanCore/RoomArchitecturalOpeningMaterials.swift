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
/// Each slot names one authored finish. Storefront and service-window frames draw their own record, which reuses the
/// metal frame albedo. Each glazing finish keeps its own glass record, so no two finishes merge. The table is a value,
/// so generation can take a different table, and every way that table can fail is typed.
public struct RoomOpeningMaterialBindings: Equatable, Sendable {
    /// The canonical table. Factory scenes and the compatibility path declare the materials it names.
    public static let canonical = RoomOpeningMaterialBindings(identifiers: [
        .frame: "mat.opening.frame",
        .storefrontFrame: "mat.opening.frame.storefront",
        .woodFrame: "mat.opening.frame.wood",
        .leaf: "mat.opening.leaf",
        .metalLeaf: "mat.opening.leaf.metal",
        .casing: "mat.opening.casing",
        .glazing: "mat.opening.glass",
        .frostedGlazing: "mat.opening.glass.frosted",
        .securityGlazing: "mat.opening.glass.security",
        .ledge: "mat.opening.ledge"
    ])

    /// The material ID of each slot. An absent key leaves the slot unbound. A nil value names no material.
    public let identifiers: [RoomOpeningMaterialSlot: String?]

    public init(identifiers: [RoomOpeningMaterialSlot: String?]) {
        self.identifiers = identifiers
    }

    /// The declared opening materials for the canonical table, one record per opening material ID.
    ///
    /// Security laminate has no bundled resource of its own, so its record reuses the clear glass albedo and
    /// declares the laminate tint and transmission itself.
    public static func canonicalMaterials() throws -> [RoomPBRMaterial] {
        try [
            opaque("mat.opening.frame", "Opening frame", resource: "builtin.metal.frame"),
            opaque("mat.opening.frame.storefront", "Storefront frame", resource: "builtin.metal.frame"),
            opaque("mat.opening.frame.wood", "Wood frame", resource: "builtin.wood.trim"),
            opaque("mat.opening.leaf", "Door leaf", resource: "builtin.wood.door"),
            opaque("mat.opening.leaf.metal", "Hollow-metal door leaf", resource: "builtin.metal.frame"),
            opaque("mat.opening.casing", "Casing trim", resource: "builtin.wood.trim"),
            glass("mat.opening.glass", "Glazing", resource: "builtin.glass.clear"),
            glass("mat.opening.glass.frosted", "Frosted glazing", resource: "builtin.glass.frosted", roughness: 0.4),
            glass(
                "mat.opening.glass.security",
                "Security laminate glazing",
                resource: "builtin.glass.clear",
                tint: RoomPBRColor(red: 0.92, green: 0.96, blue: 0.94),
                transmission: 0.9
            ),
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

    /// Glass with the index of refraction of soda-lime glass. Clear glass is fully transmissive and smooth.
    /// Frosted glass scatters, so its roughness is raised. A laminate tint or partial transmission sets its own values.
    private static func glass(
        _ id: String,
        _ name: String,
        resource: String,
        tint: RoomPBRColor = RoomPBRColor(red: 1, green: 1, blue: 1),
        transmission: Double = 1,
        roughness: Double = 0
    ) throws -> RoomPBRMaterial {
        RoomPBRMaterial(
            id: try RoomArchitecturalIdentifier(validating: id),
            displayName: name,
            uvScale: RoomArchitecturalUVScale(widthMeters: 0.6096, heightMeters: 0.6096),
            albedoResourceID: try RoomArchitecturalIdentifier(validating: resource),
            baseColorTint: tint,
            normal: RoomPBRNormalChannel(strength: 1, mapResourceID: nil),
            roughness: RoomPBRScalarChannel(factor: roughness, mapResourceID: nil),
            metallic: RoomPBRScalarChannel(factor: 0, mapResourceID: nil),
            opacity: 1,
            transmission: RoomPBRTransmission(indexOfRefraction: 1.52, amount: transmission, roughness: roughness),
            emission: RoomPBREmission(color: RoomPBRColor(red: 0, green: 0, blue: 0), intensityNits: 0, mapResourceID: nil)
        )
    }
}
