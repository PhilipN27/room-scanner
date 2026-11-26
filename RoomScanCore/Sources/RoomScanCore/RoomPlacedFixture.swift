import Foundation

/// Where a placed fixture stands. The center is a plan point in canonical meters, the elevation
/// is the height of its base above the floor, and the rotation turns it about the vertical axis.
public struct RoomPlacedFixturePlacement: Codable, Sendable, Equatable {
    public let center: RoomArchitecturalPlanPoint
    public let elevationMeters: Double
    public let rotationRadians: Double

    public init(center: RoomArchitecturalPlanPoint, elevationMeters: Double, rotationRadians: Double) {
        self.center = center
        self.elevationMeters = elevationMeters
        self.rotationRadians = rotationRadians
    }

    private enum CodingKeys: String, CodingKey {
        case center, elevationMeters, rotationRadians
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            center: try container.decode(RoomArchitecturalPlanPoint.self, forKey: .center),
            elevationMeters: try container.decode(Double.self, forKey: .elevationMeters),
            rotationRadians: try container.decode(Double.self, forKey: .rotationRadians)
        )
    }
}

/// One catalog material slot bound to a scene material.
public struct RoomPharmacyMaterialAssignment: Codable, Sendable, Equatable {
    public let slot: RoomPharmacyMaterialSlot
    public let materialID: RoomArchitecturalIdentifier

    public init(slot: RoomPharmacyMaterialSlot, materialID: RoomArchitecturalIdentifier) {
        self.slot = slot
        self.materialID = materialID
    }

    private enum CodingKeys: String, CodingKey {
        case slot, materialID
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            slot: try container.decode(RoomPharmacyMaterialSlot.self, forKey: .slot),
            materialID: try container.decode(RoomArchitecturalIdentifier.self, forKey: .materialID)
        )
    }
}

/// A pharmacy fixture placed in a scene: its identity, placement, validated variant, and one
/// material assignment for every slot its catalog entry declares.
///
/// Construction validates the complete fixture, so a value of this type is always valid. Material
/// assignments are stored in slot order, and decoding rejects any other order.
///
/// `swing` declares how a door-bearing family (safe, refrigerator, freezer, or cooler) opens. It is
/// nil for every other fixture and is omitted from the encoded document, so existing bytes do not
/// change. Clearance validation reports unsupported or missing declarations as not evaluated.
public struct RoomPlacedFixture: Codable, Sendable, Equatable {
    public let id: RoomArchitecturalIdentifier
    public let fixtureID: RoomPharmacyFixtureID
    public let placement: RoomPlacedFixturePlacement
    public let variant: RoomPharmacyFixtureVariant
    public let materialAssignments: [RoomPharmacyMaterialAssignment]
    public let swing: RoomDoorSwing?

    public init(
        id: RoomArchitecturalIdentifier,
        fixtureID: RoomPharmacyFixtureID,
        placement: RoomPlacedFixturePlacement,
        variant: RoomPharmacyFixtureVariant,
        materialAssignments: [RoomPharmacyMaterialAssignment],
        swing: RoomDoorSwing? = nil
    ) throws {
        try self.init(
            id: id,
            fixtureID: fixtureID,
            placement: placement,
            variant: variant,
            materialAssignments: materialAssignments,
            swing: swing,
            allowedMissingMaterialSlots: []
        )
    }

    /// Decoding uses the documented historical omissions; public construction passes an empty set and stays strict.
    private init(
        id: RoomArchitecturalIdentifier,
        fixtureID: RoomPharmacyFixtureID,
        placement: RoomPlacedFixturePlacement,
        variant: RoomPharmacyFixtureVariant,
        materialAssignments: [RoomPharmacyMaterialAssignment],
        swing: RoomDoorSwing?,
        allowedMissingMaterialSlots: Set<RoomPharmacyMaterialSlot>
    ) throws {
        let sortedAssignments = materialAssignments.sorted { $0.slot.rawValue < $1.slot.rawValue }
        try RoomPharmacyFixtureValidation.validate(
            fixtureID: fixtureID,
            placement: placement,
            variant: variant,
            materialAssignments: sortedAssignments,
            allowedMissingMaterialSlots: allowedMissingMaterialSlots
        )
        if let swing {
            try RoomArchitecturalSceneValidation.requireFinite(swing.arcDegrees, "swing.arcDegrees")
        }
        self.id = id
        self.fixtureID = fixtureID
        self.placement = placement
        self.variant = variant
        self.materialAssignments = sortedAssignments
        self.swing = swing
    }

    private enum CodingKeys: String, CodingKey {
        case id, fixtureID, placement, variant, materialAssignments, swing
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let fixtureID = try container.decode(RoomPharmacyFixtureID.self, forKey: .fixtureID)
        let assignments = try container.decode([RoomPharmacyMaterialAssignment].self, forKey: .materialAssignments)
        // Duplicate slots are left to validation, which reports them as a slot mismatch.
        for (previous, next) in zip(assignments, assignments.dropFirst())
        where next.slot.rawValue < previous.slot.rawValue {
            throw RoomArchitecturalSceneError.unsortedCollection(path: "materialAssignments")
        }
        try self.init(
            id: container.decode(RoomArchitecturalIdentifier.self, forKey: .id),
            fixtureID: fixtureID,
            placement: container.decode(RoomPlacedFixturePlacement.self, forKey: .placement),
            variant: container.decode(RoomPharmacyFixtureVariant.self, forKey: .variant),
            materialAssignments: Self.migratedAssignments(assignments, for: fixtureID),
            swing: container.decodeIfPresent(RoomDoorSwing.self, forKey: .swing),
            allowedMissingMaterialSlots: RoomPharmacyFixtureValidation.historicalMissingMaterialSlots(for: fixtureID)
        )
    }

    /// Slots that documents written before they existed do not carry. Each takes the material of the slot that
    /// painted that surface before, so a saved fixture keeps its look. Only a missing slot is filled. A family
    /// without a predecessor still rejects a missing slot.
    private static func migratedAssignments(
        _ assignments: [RoomPharmacyMaterialAssignment],
        for fixtureID: RoomPharmacyFixtureID
    ) -> [RoomPharmacyMaterialAssignment] {
        let predecessors: [(slot: RoomPharmacyMaterialSlot, previous: RoomPharmacyMaterialSlot)]
        switch fixtureID {
        case .rxRefrigerator: predecessors = [(.ledGlow, .interior)]
        case .rxCompounding: predecessors = [(.taskLight, .hood)]
        default: return assignments
        }
        var migrated = assignments
        for (slot, previous) in predecessors where !migrated.contains(where: { $0.slot == slot }) {
            guard let source = migrated.first(where: { $0.slot == previous }) else { continue }
            migrated.append(RoomPharmacyMaterialAssignment(slot: slot, materialID: source.materialID))
        }
        return migrated
    }
}
