import Foundation

/// An opening hosted by one wall. `startOffsetMeters` measures from the wall's start node along its
/// length. Heights are measured from the finished floor, so the opening follows its wall when the
/// wall moves, and it fails validation when the wall no longer contains it.
public struct RoomWallOpening: Codable, Sendable, Equatable {
    public let id: RoomArchitecturalIdentifier
    public let hostWallID: RoomArchitecturalIdentifier
    public let startOffsetMeters: Double
    public let widthMeters: Double
    public let sillHeightMeters: Double
    public let headHeightMeters: Double
    public let ledgeDepthMeters: Double
    public let kind: RoomWallOpeningKind

    public init(
        id: RoomArchitecturalIdentifier,
        hostWallID: RoomArchitecturalIdentifier,
        startOffsetMeters: Double,
        widthMeters: Double,
        sillHeightMeters: Double,
        headHeightMeters: Double,
        ledgeDepthMeters: Double,
        kind: RoomWallOpeningKind
    ) {
        self.id = id
        self.hostWallID = hostWallID
        self.startOffsetMeters = startOffsetMeters
        self.widthMeters = widthMeters
        self.sillHeightMeters = sillHeightMeters
        self.headHeightMeters = headHeightMeters
        self.ledgeDepthMeters = ledgeDepthMeters
        self.kind = kind
    }

    private enum CodingKeys: String, CodingKey {
        case id, hostWallID, startOffsetMeters, widthMeters, sillHeightMeters, headHeightMeters
        case ledgeDepthMeters, kind
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(RoomArchitecturalIdentifier.self, forKey: .id),
            hostWallID: try container.decode(RoomArchitecturalIdentifier.self, forKey: .hostWallID),
            startOffsetMeters: try container.decode(Double.self, forKey: .startOffsetMeters),
            widthMeters: try container.decode(Double.self, forKey: .widthMeters),
            sillHeightMeters: try container.decode(Double.self, forKey: .sillHeightMeters),
            headHeightMeters: try container.decode(Double.self, forKey: .headHeightMeters),
            ledgeDepthMeters: try container.decode(Double.self, forKey: .ledgeDepthMeters),
            kind: try container.decode(RoomWallOpeningKind.self, forKey: .kind)
        )
    }
}

/// The closed set of opening kinds. Each case carries only its own parameters.
public enum RoomWallOpeningKind: Sendable, Equatable {
    case singleSwingDoor(RoomDoorSpecification)
    case doubleSwingDoor(RoomDoorSpecification)
    case storefront(RoomStorefrontSpecification)
    case rxPassThrough(RoomRxPassThroughSpecification)
    case driveThruWindow(RoomDriveThruWindowSpecification)
    case casedPortal(RoomCasedPortalSpecification)
}

extension RoomWallOpeningKind: Codable {
    /// Encoded as `{"type": ..., "parameters": {...}}`. Any other `type` fails closed.
    private enum CodingKeys: String, CodingKey {
        case type, parameters
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)
        switch type {
        case "singleSwingDoor":
            self = .singleSwingDoor(try container.decode(RoomDoorSpecification.self, forKey: .parameters))
        case "doubleSwingDoor":
            self = .doubleSwingDoor(try container.decode(RoomDoorSpecification.self, forKey: .parameters))
        case "storefront":
            self = .storefront(try container.decode(RoomStorefrontSpecification.self, forKey: .parameters))
        case "rxPassThrough":
            self = .rxPassThrough(try container.decode(RoomRxPassThroughSpecification.self, forKey: .parameters))
        case "driveThruWindow":
            self = .driveThruWindow(try container.decode(RoomDriveThruWindowSpecification.self, forKey: .parameters))
        case "casedPortal":
            self = .casedPortal(try container.decode(RoomCasedPortalSpecification.self, forKey: .parameters))
        default:
            throw RoomArchitecturalSceneError.unsupportedDiscriminator(path: decoder.discriminatorPath)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .singleSwingDoor(parameters):
            try container.encode("singleSwingDoor", forKey: .type)
            try container.encode(parameters, forKey: .parameters)
        case let .doubleSwingDoor(parameters):
            try container.encode("doubleSwingDoor", forKey: .type)
            try container.encode(parameters, forKey: .parameters)
        case let .storefront(parameters):
            try container.encode("storefront", forKey: .type)
            try container.encode(parameters, forKey: .parameters)
        case let .rxPassThrough(parameters):
            try container.encode("rxPassThrough", forKey: .type)
            try container.encode(parameters, forKey: .parameters)
        case let .driveThruWindow(parameters):
            try container.encode("driveThruWindow", forKey: .type)
            try container.encode(parameters, forKey: .parameters)
        case let .casedPortal(parameters):
            try container.encode("casedPortal", forKey: .type)
            try container.encode(parameters, forKey: .parameters)
        }
    }
}

/// Frame material of a door or storefront.
public enum RoomOpeningFrame: String, Codable, Sendable, Equatable {
    case hollowMetal
    case wood
    case glass
    case aluminumStorefront
}

/// Glazing type where an opening has glass.
public enum RoomOpeningGlazing: String, Codable, Sendable, Equatable {
    case clear
    case frosted
    case security
}

/// Which leaf or leaves of a door swing.
public enum RoomDoorSwingSide: String, Codable, Sendable, Equatable {
    case leftHand
    case rightHand
    case doubleLeaf
}

/// Which side of the wall the door swings toward.
public enum RoomDoorSwingDirection: String, Codable, Sendable, Equatable {
    case intoRoom
    case outOfRoom
}

/// Door swing. The arc is exact degrees and must be 90 in v1.
public struct RoomDoorSwing: Codable, Sendable, Equatable {
    public let side: RoomDoorSwingSide
    public let direction: RoomDoorSwingDirection
    public let arcDegrees: Double

    /// The only arc v1 supports. Scene validation and standalone opening assemblies both compare against it.
    static let supportedArcDegrees: Double = 90

    public init(side: RoomDoorSwingSide, direction: RoomDoorSwingDirection, arcDegrees: Double) {
        self.side = side
        self.direction = direction
        self.arcDegrees = arcDegrees
    }

    private enum CodingKeys: String, CodingKey {
        case side, direction, arcDegrees
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            side: try container.decode(RoomDoorSwingSide.self, forKey: .side),
            direction: try container.decode(RoomDoorSwingDirection.self, forKey: .direction),
            arcDegrees: try container.decode(Double.self, forKey: .arcDegrees)
        )
    }
}

/// A single or double swing door.
public struct RoomDoorSpecification: Codable, Sendable, Equatable {
    public let frame: RoomOpeningFrame
    public let swing: RoomDoorSwing

    public init(frame: RoomOpeningFrame, swing: RoomDoorSwing) {
        self.frame = frame
        self.swing = swing
    }

    private enum CodingKeys: String, CodingKey {
        case frame, swing
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            frame: try container.decode(RoomOpeningFrame.self, forKey: .frame),
            swing: try container.decode(RoomDoorSwing.self, forKey: .swing)
        )
    }
}

/// Storefront glazing with mullion spacing and an optional transom.
public struct RoomStorefrontSpecification: Codable, Sendable, Equatable {
    public let frame: RoomOpeningFrame
    public let glazing: RoomOpeningGlazing
    public let mullionSpacingMeters: Double
    public let transomHeightMeters: Double?

    public init(
        frame: RoomOpeningFrame,
        glazing: RoomOpeningGlazing,
        mullionSpacingMeters: Double,
        transomHeightMeters: Double?
    ) {
        self.frame = frame
        self.glazing = glazing
        self.mullionSpacingMeters = mullionSpacingMeters
        self.transomHeightMeters = transomHeightMeters
    }

    private enum CodingKeys: String, CodingKey {
        case frame, glazing, mullionSpacingMeters, transomHeightMeters
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            frame: try container.decode(RoomOpeningFrame.self, forKey: .frame),
            glazing: try container.decode(RoomOpeningGlazing.self, forKey: .glazing),
            mullionSpacingMeters: try container.decode(Double.self, forKey: .mullionSpacingMeters),
            transomHeightMeters: try container.decodeIfPresent(Double.self, forKey: .transomHeightMeters)
        )
    }
}

/// Role of a pharmacy pass-through window.
public enum RoomRxPassThroughRole: String, Codable, Sendable, Equatable {
    case pickUp
    case dropOff
    case counseling
}

/// Rx drop-off, pick-up, or counseling pass-through.
public struct RoomRxPassThroughSpecification: Codable, Sendable, Equatable {
    public let role: RoomRxPassThroughRole
    public let glazing: RoomOpeningGlazing

    public init(role: RoomRxPassThroughRole, glazing: RoomOpeningGlazing) {
        self.role = role
        self.glazing = glazing
    }

    private enum CodingKeys: String, CodingKey {
        case role, glazing
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            role: try container.decode(RoomRxPassThroughRole.self, forKey: .role),
            glazing: try container.decode(RoomOpeningGlazing.self, forKey: .glazing)
        )
    }
}

/// Drive-thru window glazing.
public struct RoomDriveThruWindowSpecification: Codable, Sendable, Equatable {
    public let glazing: RoomOpeningGlazing

    public init(glazing: RoomOpeningGlazing) {
        self.glazing = glazing
    }

    private enum CodingKeys: String, CodingKey {
        case glazing
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(glazing: try container.decode(RoomOpeningGlazing.self, forKey: .glazing))
    }
}

/// Cased portal. The casing width is the trim projecting beyond the opening.
public struct RoomCasedPortalSpecification: Codable, Sendable, Equatable {
    public let casingWidthMeters: Double

    public init(casingWidthMeters: Double) {
        self.casingWidthMeters = casingWidthMeters
    }

    private enum CodingKeys: String, CodingKey {
        case casingWidthMeters
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(casingWidthMeters: try container.decode(Double.self, forKey: .casingWidthMeters))
    }
}
