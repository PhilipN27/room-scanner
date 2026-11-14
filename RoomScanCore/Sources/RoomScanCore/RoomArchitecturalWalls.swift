import Foundation

/// A floor-plan coordinate in canonical meters on the X/Z plane.
public struct RoomArchitecturalPlanPoint: Codable, Sendable, Equatable {
    public let x: Double
    public let z: Double

    public init(x: Double, z: Double) {
        self.x = x
        self.z = z
    }

    private enum CodingKeys: String, CodingKey {
        case x, z
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            x: try container.decode(Double.self, forKey: .x),
            z: try container.decode(Double.self, forKey: .z)
        )
    }
}

/// A named floor node that wall segments join.
public struct RoomArchitecturalFloorNode: Codable, Sendable, Equatable {
    public let id: RoomArchitecturalIdentifier
    public let position: RoomArchitecturalPlanPoint

    public init(id: RoomArchitecturalIdentifier, position: RoomArchitecturalPlanPoint) {
        self.id = id
        self.position = position
    }

    private enum CodingKeys: String, CodingKey {
        case id, position
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(RoomArchitecturalIdentifier.self, forKey: .id),
            position: try container.decode(RoomArchitecturalPlanPoint.self, forKey: .position)
        )
    }
}

/// How a wall meets its neighbor at one end.
public enum RoomArchitecturalWallJoin: String, Codable, Sendable, Equatable {
    case miter
    case butt
}

/// Base material of a cove base.
public enum RoomArchitecturalCoveKind: String, Codable, Sendable, Equatable {
    case vinyl
    case wood
}

/// The optional 4-inch cove base at the foot of a wall.
public struct RoomArchitecturalCoveBase: Codable, Sendable, Equatable {
    /// Exact 4 inches in meters (4 × 0.0254 m). Only this height is accepted in v1.
    public static let nominalHeightMeters: Double = 0.1016

    public let kind: RoomArchitecturalCoveKind
    public let heightMeters: Double
    public let materialID: RoomArchitecturalIdentifier

    public init(kind: RoomArchitecturalCoveKind, heightMeters: Double, materialID: RoomArchitecturalIdentifier) {
        self.kind = kind
        self.heightMeters = heightMeters
        self.materialID = materialID
    }

    private enum CodingKeys: String, CodingKey {
        case kind, heightMeters, materialID
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            kind: try container.decode(RoomArchitecturalCoveKind.self, forKey: .kind),
            heightMeters: try container.decode(Double.self, forKey: .heightMeters),
            materialID: try container.decode(RoomArchitecturalIdentifier.self, forKey: .materialID)
        )
    }
}

/// A wall segment between two floor nodes.
///
/// Each face has its own material. The wall stores exact meters for height, thickness, and base
/// elevation; validation decides which combinations form a valid plan.
public struct RoomArchitecturalWall: Codable, Sendable, Equatable {
    public let id: RoomArchitecturalIdentifier
    public let startNodeID: RoomArchitecturalIdentifier
    public let endNodeID: RoomArchitecturalIdentifier
    public let baseElevationMeters: Double
    public let heightMeters: Double
    public let thicknessMeters: Double
    public let startJoin: RoomArchitecturalWallJoin
    public let endJoin: RoomArchitecturalWallJoin
    /// Material on the face to the left when walking from start to end.
    public let leftFaceMaterialID: RoomArchitecturalIdentifier
    /// Material on the face to the right when walking from start to end.
    public let rightFaceMaterialID: RoomArchitecturalIdentifier
    public let coveBase: RoomArchitecturalCoveBase?

    public init(
        id: RoomArchitecturalIdentifier,
        startNodeID: RoomArchitecturalIdentifier,
        endNodeID: RoomArchitecturalIdentifier,
        baseElevationMeters: Double,
        heightMeters: Double,
        thicknessMeters: Double,
        startJoin: RoomArchitecturalWallJoin,
        endJoin: RoomArchitecturalWallJoin,
        leftFaceMaterialID: RoomArchitecturalIdentifier,
        rightFaceMaterialID: RoomArchitecturalIdentifier,
        coveBase: RoomArchitecturalCoveBase?
    ) {
        self.id = id
        self.startNodeID = startNodeID
        self.endNodeID = endNodeID
        self.baseElevationMeters = baseElevationMeters
        self.heightMeters = heightMeters
        self.thicknessMeters = thicknessMeters
        self.startJoin = startJoin
        self.endJoin = endJoin
        self.leftFaceMaterialID = leftFaceMaterialID
        self.rightFaceMaterialID = rightFaceMaterialID
        self.coveBase = coveBase
    }

    private enum CodingKeys: String, CodingKey {
        case id, startNodeID, endNodeID, baseElevationMeters, heightMeters, thicknessMeters
        case startJoin, endJoin, leftFaceMaterialID, rightFaceMaterialID, coveBase
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(RoomArchitecturalIdentifier.self, forKey: .id),
            startNodeID: try container.decode(RoomArchitecturalIdentifier.self, forKey: .startNodeID),
            endNodeID: try container.decode(RoomArchitecturalIdentifier.self, forKey: .endNodeID),
            baseElevationMeters: try container.decode(Double.self, forKey: .baseElevationMeters),
            heightMeters: try container.decode(Double.self, forKey: .heightMeters),
            thicknessMeters: try container.decode(Double.self, forKey: .thicknessMeters),
            startJoin: try container.decode(RoomArchitecturalWallJoin.self, forKey: .startJoin),
            endJoin: try container.decode(RoomArchitecturalWallJoin.self, forKey: .endJoin),
            leftFaceMaterialID: try container.decode(RoomArchitecturalIdentifier.self, forKey: .leftFaceMaterialID),
            rightFaceMaterialID: try container.decode(RoomArchitecturalIdentifier.self, forKey: .rightFaceMaterialID),
            coveBase: try container.decodeIfPresent(RoomArchitecturalCoveBase.self, forKey: .coveBase)
        )
    }
}
