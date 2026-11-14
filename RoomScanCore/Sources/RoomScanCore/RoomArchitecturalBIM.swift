import Foundation

/// A plan outline with optional holes.
///
/// `polygonCorners` is the contour in its exact order. The contour is never reduced to bounds, so
/// angled, concave, L-shaped, and multi-bay outlines keep their shape. Holes are separate semantic
/// geometry (voids or obstructions inside the contour) and are stored in identifier order.
public struct RoomArchitecturalFootprint: Codable, Sendable, Equatable {
    public let polygonCorners: [RoomArchitecturalPlanPoint]
    public let holes: [RoomArchitecturalFootprintHole]

    public init(polygonCorners: [RoomArchitecturalPlanPoint], holes: [RoomArchitecturalFootprintHole] = []) {
        self.polygonCorners = polygonCorners
        self.holes = holes.sorted { $0.id < $1.id }
    }

    private enum CodingKeys: String, CodingKey {
        case polygonCorners, holes
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let holes = try container.decode([RoomArchitecturalFootprintHole].self, forKey: .holes)
        try RoomArchitecturalCollectionOrder.requireSorted(holes.map(\.id), path: "footprint.holes")
        self.init(
            polygonCorners: try container.decode([RoomArchitecturalPlanPoint].self, forKey: .polygonCorners),
            holes: holes
        )
    }
}

/// Whether a hole is an open void or a solid obstruction. Both are excluded from the usable area.
public enum RoomArchitecturalFootprintHoleKind: String, Codable, Sendable, Equatable {
    case void
    case obstruction
}

/// A hole or obstruction inside a footprint contour.
public struct RoomArchitecturalFootprintHole: Codable, Sendable, Equatable {
    public let id: RoomArchitecturalIdentifier
    public let kind: RoomArchitecturalFootprintHoleKind
    public let polygonCorners: [RoomArchitecturalPlanPoint]

    public init(
        id: RoomArchitecturalIdentifier,
        kind: RoomArchitecturalFootprintHoleKind,
        polygonCorners: [RoomArchitecturalPlanPoint]
    ) {
        self.id = id
        self.kind = kind
        self.polygonCorners = polygonCorners
    }

    private enum CodingKeys: String, CodingKey {
        case id, kind, polygonCorners
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(RoomArchitecturalIdentifier.self, forKey: .id),
            kind: try container.decode(RoomArchitecturalFootprintHoleKind.self, forKey: .kind),
            polygonCorners: try container.decode([RoomArchitecturalPlanPoint].self, forKey: .polygonCorners)
        )
    }
}

/// A floor or landing slab. Its top surface sits at `elevationMeters`.
public struct RoomArchitecturalSlab: Codable, Sendable, Equatable {
    public let id: RoomArchitecturalIdentifier
    public let footprint: RoomArchitecturalFootprint
    public let elevationMeters: Double
    public let thicknessMeters: Double
    public let materialID: RoomArchitecturalIdentifier

    public init(
        id: RoomArchitecturalIdentifier,
        footprint: RoomArchitecturalFootprint,
        elevationMeters: Double,
        thicknessMeters: Double,
        materialID: RoomArchitecturalIdentifier
    ) {
        self.id = id
        self.footprint = footprint
        self.elevationMeters = elevationMeters
        self.thicknessMeters = thicknessMeters
        self.materialID = materialID
    }

    private enum CodingKeys: String, CodingKey {
        case id, footprint, elevationMeters, thicknessMeters, materialID
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(RoomArchitecturalIdentifier.self, forKey: .id),
            footprint: try container.decode(RoomArchitecturalFootprint.self, forKey: .footprint),
            elevationMeters: try container.decode(Double.self, forKey: .elevationMeters),
            thicknessMeters: try container.decode(Double.self, forKey: .thicknessMeters),
            materialID: try container.decode(RoomArchitecturalIdentifier.self, forKey: .materialID)
        )
    }
}

/// Ceiling finish. ACT variants use an exact suspended grid; the others have no grid.
public enum RoomArchitecturalCeilingVariant: String, Codable, Sendable, Equatable {
    case actTwoByFour
    case actTwoByTwo
    case flatDrywall
    case exposedPlenum
}

/// Exact module size of an ACT grid in meters.
public struct RoomArchitecturalCeilingGridPitch: Codable, Sendable, Equatable {
    /// 2 ft by 4 ft ACT module: exactly 0.6096 m by 1.2192 m.
    public static let twoByFour = RoomArchitecturalCeilingGridPitch(widthMeters: 0.6096, lengthMeters: 1.2192)
    /// 2 ft by 2 ft ACT module: exactly 0.6096 m by 0.6096 m.
    public static let twoByTwo = RoomArchitecturalCeilingGridPitch(widthMeters: 0.6096, lengthMeters: 0.6096)

    public let widthMeters: Double
    public let lengthMeters: Double

    public init(widthMeters: Double, lengthMeters: Double) {
        self.widthMeters = widthMeters
        self.lengthMeters = lengthMeters
    }

    private enum CodingKeys: String, CodingKey {
        case widthMeters, lengthMeters
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            widthMeters: try container.decode(Double.self, forKey: .widthMeters),
            lengthMeters: try container.decode(Double.self, forKey: .lengthMeters)
        )
    }
}

/// A ceiling plane at `elevationMeters`.
public struct RoomArchitecturalCeiling: Codable, Sendable, Equatable {
    public let id: RoomArchitecturalIdentifier
    public let variant: RoomArchitecturalCeilingVariant
    public let footprint: RoomArchitecturalFootprint
    public let elevationMeters: Double
    /// Required and exact for ACT variants; nil for flat drywall and exposed plenum.
    public let gridPitch: RoomArchitecturalCeilingGridPitch?
    public let materialID: RoomArchitecturalIdentifier

    public init(
        id: RoomArchitecturalIdentifier,
        variant: RoomArchitecturalCeilingVariant,
        footprint: RoomArchitecturalFootprint,
        elevationMeters: Double,
        gridPitch: RoomArchitecturalCeilingGridPitch?,
        materialID: RoomArchitecturalIdentifier
    ) {
        self.id = id
        self.variant = variant
        self.footprint = footprint
        self.elevationMeters = elevationMeters
        self.gridPitch = gridPitch
        self.materialID = materialID
    }

    private enum CodingKeys: String, CodingKey {
        case id, variant, footprint, elevationMeters, gridPitch, materialID
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(RoomArchitecturalIdentifier.self, forKey: .id),
            variant: try container.decode(RoomArchitecturalCeilingVariant.self, forKey: .variant),
            footprint: try container.decode(RoomArchitecturalFootprint.self, forKey: .footprint),
            elevationMeters: try container.decode(Double.self, forKey: .elevationMeters),
            gridPitch: try container.decodeIfPresent(RoomArchitecturalCeilingGridPitch.self, forKey: .gridPitch),
            materialID: try container.decode(RoomArchitecturalIdentifier.self, forKey: .materialID)
        )
    }
}

/// The kind of lowered ceiling element.
public enum RoomArchitecturalSoffitKind: String, Codable, Sendable, Equatable {
    case loweredSoffit
    case bulkhead
}

/// A lowered soffit or bulkhead between `bottomElevationMeters` and `topElevationMeters`.
public struct RoomArchitecturalSoffit: Codable, Sendable, Equatable {
    public let id: RoomArchitecturalIdentifier
    public let kind: RoomArchitecturalSoffitKind
    public let footprint: RoomArchitecturalFootprint
    public let bottomElevationMeters: Double
    public let topElevationMeters: Double
    public let materialID: RoomArchitecturalIdentifier

    public init(
        id: RoomArchitecturalIdentifier,
        kind: RoomArchitecturalSoffitKind,
        footprint: RoomArchitecturalFootprint,
        bottomElevationMeters: Double,
        topElevationMeters: Double,
        materialID: RoomArchitecturalIdentifier
    ) {
        self.id = id
        self.kind = kind
        self.footprint = footprint
        self.bottomElevationMeters = bottomElevationMeters
        self.topElevationMeters = topElevationMeters
        self.materialID = materialID
    }

    private enum CodingKeys: String, CodingKey {
        case id, kind, footprint, bottomElevationMeters, topElevationMeters, materialID
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(RoomArchitecturalIdentifier.self, forKey: .id),
            kind: try container.decode(RoomArchitecturalSoffitKind.self, forKey: .kind),
            footprint: try container.decode(RoomArchitecturalFootprint.self, forKey: .footprint),
            bottomElevationMeters: try container.decode(Double.self, forKey: .bottomElevationMeters),
            topElevationMeters: try container.decode(Double.self, forKey: .topElevationMeters),
            materialID: try container.decode(RoomArchitecturalIdentifier.self, forKey: .materialID)
        )
    }
}

/// A rectangular column section. `rotationRadians` turns the section about its vertical axis.
public struct RoomArchitecturalRectangularSection: Codable, Sendable, Equatable {
    public let widthMeters: Double
    public let depthMeters: Double
    public let rotationRadians: Double

    public init(widthMeters: Double, depthMeters: Double, rotationRadians: Double) {
        self.widthMeters = widthMeters
        self.depthMeters = depthMeters
        self.rotationRadians = rotationRadians
    }

    private enum CodingKeys: String, CodingKey {
        case widthMeters, depthMeters, rotationRadians
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            widthMeters: try container.decode(Double.self, forKey: .widthMeters),
            depthMeters: try container.decode(Double.self, forKey: .depthMeters),
            rotationRadians: try container.decode(Double.self, forKey: .rotationRadians)
        )
    }
}

/// A round column section.
public struct RoomArchitecturalRoundSection: Codable, Sendable, Equatable {
    public let diameterMeters: Double

    public init(diameterMeters: Double) {
        self.diameterMeters = diameterMeters
    }

    private enum CodingKeys: String, CodingKey {
        case diameterMeters
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(diameterMeters: try container.decode(Double.self, forKey: .diameterMeters))
    }
}

/// The closed set of column sections. Encoded as `{"type": ..., "parameters": {...}}`.
public enum RoomArchitecturalColumnSection: Sendable, Equatable {
    case rectangular(RoomArchitecturalRectangularSection)
    case round(RoomArchitecturalRoundSection)
}

extension RoomArchitecturalColumnSection: Codable {
    private enum CodingKeys: String, CodingKey {
        case type, parameters
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)
        switch type {
        case "rectangular":
            self = .rectangular(try container.decode(RoomArchitecturalRectangularSection.self, forKey: .parameters))
        case "round":
            self = .round(try container.decode(RoomArchitecturalRoundSection.self, forKey: .parameters))
        default:
            throw RoomArchitecturalSceneError.unsupportedDiscriminator(path: decoder.discriminatorPath)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .rectangular(section):
            try container.encode("rectangular", forKey: .type)
            try container.encode(section, forKey: .parameters)
        case let .round(section):
            try container.encode("round", forKey: .type)
            try container.encode(section, forKey: .parameters)
        }
    }
}

/// A structural column with its base at `baseElevationMeters` and its center on the plan.
public struct RoomArchitecturalColumn: Codable, Sendable, Equatable {
    public let id: RoomArchitecturalIdentifier
    public let section: RoomArchitecturalColumnSection
    public let center: RoomArchitecturalPlanPoint
    public let baseElevationMeters: Double
    public let heightMeters: Double
    public let materialID: RoomArchitecturalIdentifier

    public init(
        id: RoomArchitecturalIdentifier,
        section: RoomArchitecturalColumnSection,
        center: RoomArchitecturalPlanPoint,
        baseElevationMeters: Double,
        heightMeters: Double,
        materialID: RoomArchitecturalIdentifier
    ) {
        self.id = id
        self.section = section
        self.center = center
        self.baseElevationMeters = baseElevationMeters
        self.heightMeters = heightMeters
        self.materialID = materialID
    }

    private enum CodingKeys: String, CodingKey {
        case id, section, center, baseElevationMeters, heightMeters, materialID
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(RoomArchitecturalIdentifier.self, forKey: .id),
            section: try container.decode(RoomArchitecturalColumnSection.self, forKey: .section),
            center: try container.decode(RoomArchitecturalPlanPoint.self, forKey: .center),
            baseElevationMeters: try container.decode(Double.self, forKey: .baseElevationMeters),
            heightMeters: try container.decode(Double.self, forKey: .heightMeters),
            materialID: try container.decode(RoomArchitecturalIdentifier.self, forKey: .materialID)
        )
    }
}

/// The kind of vertical service chase.
public enum RoomArchitecturalChaseKind: String, Codable, Sendable, Equatable {
    case wetWall
    case plumbing
}

/// A vertical chase enclosing wet-wall or plumbing runs.
public struct RoomArchitecturalChase: Codable, Sendable, Equatable {
    public let id: RoomArchitecturalIdentifier
    public let kind: RoomArchitecturalChaseKind
    public let footprint: RoomArchitecturalFootprint
    public let baseElevationMeters: Double
    public let heightMeters: Double
    public let materialID: RoomArchitecturalIdentifier

    public init(
        id: RoomArchitecturalIdentifier,
        kind: RoomArchitecturalChaseKind,
        footprint: RoomArchitecturalFootprint,
        baseElevationMeters: Double,
        heightMeters: Double,
        materialID: RoomArchitecturalIdentifier
    ) {
        self.id = id
        self.kind = kind
        self.footprint = footprint
        self.baseElevationMeters = baseElevationMeters
        self.heightMeters = heightMeters
        self.materialID = materialID
    }

    private enum CodingKeys: String, CodingKey {
        case id, kind, footprint, baseElevationMeters, heightMeters, materialID
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(RoomArchitecturalIdentifier.self, forKey: .id),
            kind: try container.decode(RoomArchitecturalChaseKind.self, forKey: .kind),
            footprint: try container.decode(RoomArchitecturalFootprint.self, forKey: .footprint),
            baseElevationMeters: try container.decode(Double.self, forKey: .baseElevationMeters),
            heightMeters: try container.decode(Double.self, forKey: .heightMeters),
            materialID: try container.decode(RoomArchitecturalIdentifier.self, forKey: .materialID)
        )
    }
}
