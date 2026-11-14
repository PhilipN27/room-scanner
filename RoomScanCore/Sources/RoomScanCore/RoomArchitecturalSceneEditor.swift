import Foundation

/// Wall thickness presets. Each preset resolves to canonical meters through the exact inch factor.
public enum RoomArchitecturalWallThickness: Sendable, Equatable {
    /// Standard 4.75 inch interior partition, stored as 0.12065 m.
    case interior
    /// Exterior wall thickness in inches, accepted from 6 through 8 inclusive.
    case exterior(inches: Double)

    public static let interiorInches: Double = 4.75
    public static let exteriorInchRange: ClosedRange<Double> = 6...8

    /// The canonical thickness in meters. Out-of-range or non-finite inches fail explicitly.
    public func meters() throws -> Double {
        switch self {
        case .interior:
            return try RoomArchitecturalUnits.meters(fromInches: Self.interiorInches)
        case let .exterior(inches):
            guard inches.isFinite else {
                throw RoomArchitecturalSceneError.invalid(path: "thickness", reason: .nonFiniteValue)
            }
            guard Self.exteriorInchRange.contains(inches) else {
                throw RoomArchitecturalSceneError.invalid(path: "thickness", reason: .outOfRange)
            }
            return try RoomArchitecturalUnits.meters(fromInches: inches)
        }
    }
}

/// A wall endpoint: either a node the wall creates or an existing node it connects to.
public enum RoomArchitecturalNodeReference: Sendable, Equatable {
    case new(RoomArchitecturalFloorNode)
    case existing(RoomArchitecturalIdentifier)
}

/// Everything needed to add one wall. Lengths are meters; thickness is a preset.
public struct RoomArchitecturalWallSpecification: Sendable, Equatable {
    public let id: RoomArchitecturalIdentifier
    public let start: RoomArchitecturalNodeReference
    public let end: RoomArchitecturalNodeReference
    public let heightMeters: Double
    public let thickness: RoomArchitecturalWallThickness
    public let leftFaceMaterialID: RoomArchitecturalIdentifier
    public let rightFaceMaterialID: RoomArchitecturalIdentifier
    public let coveBase: RoomArchitecturalCoveBase?

    public init(
        id: RoomArchitecturalIdentifier,
        start: RoomArchitecturalNodeReference,
        end: RoomArchitecturalNodeReference,
        heightMeters: Double,
        thickness: RoomArchitecturalWallThickness = .interior,
        leftFaceMaterialID: RoomArchitecturalIdentifier,
        rightFaceMaterialID: RoomArchitecturalIdentifier,
        coveBase: RoomArchitecturalCoveBase? = nil
    ) {
        self.id = id
        self.start = start
        self.end = end
        self.heightMeters = heightMeters
        self.thickness = thickness
        self.leftFaceMaterialID = leftFaceMaterialID
        self.rightFaceMaterialID = rightFaceMaterialID
        self.coveBase = coveBase
    }
}

/// Pure scene edits. Every operation returns a fully validated replacement scene or throws, and
/// never changes its input, so a rejected edit cannot leave a partial scene behind.
///
/// Walls reference nodes by identifier, so moving a node recomputes every connected wall. Openings
/// reference walls by identifier and keep their offsets. Each edit that would break a rule fails
/// with the same validation reason a freshly decoded scene would report.
public enum RoomArchitecturalSceneEditor {
    // MARK: Walls

    public static func addWall(
        _ specification: RoomArchitecturalWallSpecification,
        to scene: RoomArchitecturalScene
    ) throws -> RoomArchitecturalScene {
        var nodes = scene.floorNodes
        let startNodeID = try resolveNode(specification.start, in: &nodes)
        let endNodeID = try resolveNode(specification.end, in: &nodes)
        let wall = RoomArchitecturalWall(
            id: specification.id,
            startNodeID: startNodeID,
            endNodeID: endNodeID,
            baseElevationMeters: 0,
            heightMeters: specification.heightMeters,
            thicknessMeters: try specification.thickness.meters(),
            startJoin: .miter,
            endJoin: .miter,
            leftFaceMaterialID: specification.leftFaceMaterialID,
            rightFaceMaterialID: specification.rightFaceMaterialID,
            coveBase: specification.coveBase
        )
        return try rebuild(scene, floorNodes: nodes, walls: scene.walls + [wall])
    }

    /// Splits a wall at `fraction` of its length (strictly between 0 and 1). The original identifier
    /// keeps the start half. The new wall takes the end half and inherits finishes, cove, height,
    /// thickness, and the end join. Openings move to whichever half holds them. An opening that
    /// crosses the cut fails the split.
    public static func splitWall(
        id: RoomArchitecturalIdentifier,
        atFraction fraction: Double,
        newNodeID: RoomArchitecturalIdentifier,
        newWallID: RoomArchitecturalIdentifier,
        in scene: RoomArchitecturalScene
    ) throws -> RoomArchitecturalScene {
        try RoomArchitecturalSceneValidation.requireFinite(fraction, "split.fraction")
        guard fraction > 0, fraction < 1 else {
            throw RoomArchitecturalSceneError.invalid(path: "split.fraction", reason: .outOfRange)
        }
        guard let index = scene.walls.firstIndex(where: { $0.id == id }) else {
            throw RoomArchitecturalSceneError.danglingReference(path: "walls", identifier: id.rawValue)
        }
        let original = scene.walls[index]
        let start = try position(of: original.startNodeID, in: scene)
        let end = try position(of: original.endNodeID, in: scene)
        let mid = RoomArchitecturalPlanPoint(
            x: start.x + fraction * (end.x - start.x),
            z: start.z + fraction * (end.z - start.z)
        )
        let cut = fraction * RoomArchitecturalPlanGeometry.distance(start, end)
        let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance

        var westOpenings: [RoomWallOpening] = []
        var eastOpenings: [RoomWallOpening] = []
        for opening in scene.wallOpenings where opening.hostWallID == id {
            let offset = opening.startOffsetMeters
            let openingEnd = offset + opening.widthMeters
            if openingEnd <= cut + tolerance {
                westOpenings.append(opening)
            } else if offset >= cut - tolerance {
                eastOpenings.append(
                    rehosted(opening, to: newWallID, offset: max(0, offset - cut))
                )
            } else {
                throw RoomArchitecturalSceneError.invalid(
                    path: "wallOpenings[\(opening.id.rawValue)]",
                    reason: .openingStraddlesSplit
                )
            }
        }

        let west = RoomArchitecturalWall(
            id: original.id,
            startNodeID: original.startNodeID,
            endNodeID: newNodeID,
            baseElevationMeters: original.baseElevationMeters,
            heightMeters: original.heightMeters,
            thicknessMeters: original.thicknessMeters,
            startJoin: original.startJoin,
            endJoin: .miter,
            leftFaceMaterialID: original.leftFaceMaterialID,
            rightFaceMaterialID: original.rightFaceMaterialID,
            coveBase: original.coveBase
        )
        let east = RoomArchitecturalWall(
            id: newWallID,
            startNodeID: newNodeID,
            endNodeID: original.endNodeID,
            baseElevationMeters: original.baseElevationMeters,
            heightMeters: original.heightMeters,
            thicknessMeters: original.thicknessMeters,
            startJoin: .miter,
            endJoin: original.endJoin,
            leftFaceMaterialID: original.leftFaceMaterialID,
            rightFaceMaterialID: original.rightFaceMaterialID,
            coveBase: original.coveBase
        )

        var walls = scene.walls
        walls[index] = west
        walls.append(east)
        let newNode = RoomArchitecturalFloorNode(id: newNodeID, position: mid)
        let openings = scene.wallOpenings.filter { $0.hostWallID != id } + westOpenings + eastOpenings
        return try rebuild(
            scene,
            floorNodes: scene.floorNodes + [newNode],
            walls: walls,
            wallOpenings: openings
        )
    }

    /// Moves one floor node. Walls that use the node follow it, and their lengths come from the
    /// new position. A move that would collapse a wall, stack two nodes, or shorten a wall past
    /// one of its openings fails.
    public static func moveFloorNode(
        id: RoomArchitecturalIdentifier,
        to position: RoomArchitecturalPlanPoint,
        in scene: RoomArchitecturalScene
    ) throws -> RoomArchitecturalScene {
        guard let index = scene.floorNodes.firstIndex(where: { $0.id == id }) else {
            throw RoomArchitecturalSceneError.danglingReference(path: "floorNodes", identifier: id.rawValue)
        }
        // Report the coincident target itself. Otherwise validation reports the wall that the move
        // would collapse, which hides the cause of the failed edit.
        if scene.floorNodes.contains(where: { other in
            other.id != id && RoomArchitecturalPlanGeometry.samePoint(other.position, position)
        }) {
            throw RoomArchitecturalSceneError.invalid(
                path: "floorNodes[\(id.rawValue)].position",
                reason: .coincidentFloorNodes
            )
        }
        var nodes = scene.floorNodes
        nodes[index] = RoomArchitecturalFloorNode(id: id, position: position)
        return try rebuild(scene, floorNodes: nodes)
    }

    /// Changes height and thickness. Hosted openings must still fit under the new height.
    public static func resizeWall(
        id: RoomArchitecturalIdentifier,
        heightMeters: Double,
        thickness: RoomArchitecturalWallThickness,
        in scene: RoomArchitecturalScene
    ) throws -> RoomArchitecturalScene {
        let thicknessMeters = try thickness.meters()
        return try replaceWall(id: id, in: scene) { wall in
            RoomArchitecturalWall(
                id: wall.id,
                startNodeID: wall.startNodeID,
                endNodeID: wall.endNodeID,
                baseElevationMeters: wall.baseElevationMeters,
                heightMeters: heightMeters,
                thicknessMeters: thicknessMeters,
                startJoin: wall.startJoin,
                endJoin: wall.endJoin,
                leftFaceMaterialID: wall.leftFaceMaterialID,
                rightFaceMaterialID: wall.rightFaceMaterialID,
                coveBase: wall.coveBase
            )
        }
    }

    /// Changes face materials and the cove base without touching geometry.
    public static func setWallFinishes(
        id: RoomArchitecturalIdentifier,
        leftFaceMaterialID: RoomArchitecturalIdentifier,
        rightFaceMaterialID: RoomArchitecturalIdentifier,
        coveBase: RoomArchitecturalCoveBase?,
        in scene: RoomArchitecturalScene
    ) throws -> RoomArchitecturalScene {
        try replaceWall(id: id, in: scene) { wall in
            RoomArchitecturalWall(
                id: wall.id,
                startNodeID: wall.startNodeID,
                endNodeID: wall.endNodeID,
                baseElevationMeters: wall.baseElevationMeters,
                heightMeters: wall.heightMeters,
                thicknessMeters: wall.thicknessMeters,
                startJoin: wall.startJoin,
                endJoin: wall.endJoin,
                leftFaceMaterialID: leftFaceMaterialID,
                rightFaceMaterialID: rightFaceMaterialID,
                coveBase: coveBase
            )
        }
    }

    /// Removes a wall, every opening hosted on it, and each endpoint no remaining wall uses.
    public static func deleteWall(
        id: RoomArchitecturalIdentifier,
        in scene: RoomArchitecturalScene
    ) throws -> RoomArchitecturalScene {
        guard let wall = scene.walls.first(where: { $0.id == id }) else {
            throw RoomArchitecturalSceneError.danglingReference(path: "walls", identifier: id.rawValue)
        }
        let walls = scene.walls.filter { $0.id != id }
        let stillUsed = Set(walls.flatMap { [$0.startNodeID, $0.endNodeID] })
        let orphaned = Set([wall.startNodeID, wall.endNodeID]).subtracting(stillUsed)
        return try rebuild(
            scene,
            floorNodes: scene.floorNodes.filter { !orphaned.contains($0.id) },
            walls: walls,
            wallOpenings: scene.wallOpenings.filter { $0.hostWallID != id }
        )
    }

    // MARK: Openings

    /// Adds an opening, or replaces the opening with the same identifier.
    public static func setOpening(
        _ opening: RoomWallOpening,
        in scene: RoomArchitecturalScene
    ) throws -> RoomArchitecturalScene {
        var openings = scene.wallOpenings
        if let index = openings.firstIndex(where: { $0.id == opening.id }) {
            openings[index] = opening
        } else {
            openings.append(opening)
        }
        return try rebuild(scene, wallOpenings: openings)
    }

    public static func removeOpening(
        id: RoomArchitecturalIdentifier,
        in scene: RoomArchitecturalScene
    ) throws -> RoomArchitecturalScene {
        guard scene.wallOpenings.contains(where: { $0.id == id }) else {
            throw RoomArchitecturalSceneError.danglingReference(path: "wallOpenings", identifier: id.rawValue)
        }
        return try rebuild(scene, wallOpenings: scene.wallOpenings.filter { $0.id != id })
    }

    // MARK: Ceilings and soffits

    /// Adds a ceiling, or replaces the ceiling with the same identifier.
    public static func setCeiling(
        _ ceiling: RoomArchitecturalCeiling,
        in scene: RoomArchitecturalScene
    ) throws -> RoomArchitecturalScene {
        var ceilings = scene.ceilings
        if let index = ceilings.firstIndex(where: { $0.id == ceiling.id }) {
            ceilings[index] = ceiling
        } else {
            ceilings.append(ceiling)
        }
        return try rebuild(scene, ceilings: ceilings)
    }

    public static func removeCeiling(
        id: RoomArchitecturalIdentifier,
        in scene: RoomArchitecturalScene
    ) throws -> RoomArchitecturalScene {
        guard scene.ceilings.contains(where: { $0.id == id }) else {
            throw RoomArchitecturalSceneError.danglingReference(path: "ceilings", identifier: id.rawValue)
        }
        return try rebuild(scene, ceilings: scene.ceilings.filter { $0.id != id })
    }

    /// Adds a soffit, or replaces the soffit with the same identifier.
    public static func setSoffit(
        _ soffit: RoomArchitecturalSoffit,
        in scene: RoomArchitecturalScene
    ) throws -> RoomArchitecturalScene {
        var soffits = scene.soffits
        if let index = soffits.firstIndex(where: { $0.id == soffit.id }) {
            soffits[index] = soffit
        } else {
            soffits.append(soffit)
        }
        return try rebuild(scene, soffits: soffits)
    }

    public static func removeSoffit(
        id: RoomArchitecturalIdentifier,
        in scene: RoomArchitecturalScene
    ) throws -> RoomArchitecturalScene {
        guard scene.soffits.contains(where: { $0.id == id }) else {
            throw RoomArchitecturalSceneError.danglingReference(path: "soffits", identifier: id.rawValue)
        }
        return try rebuild(scene, soffits: scene.soffits.filter { $0.id != id })
    }

    // MARK: Underlays

    /// Adds an underlay, or replaces the underlay with the same identifier. Recalibrating an
    /// underlay changes only this record, not the walls or openings it traced.
    public static func setUnderlay(
        _ underlay: RoomArchitecturalUnderlay,
        in scene: RoomArchitecturalScene
    ) throws -> RoomArchitecturalScene {
        var underlays = scene.underlays
        if let index = underlays.firstIndex(where: { $0.id == underlay.id }) {
            underlays[index] = underlay
        } else {
            underlays.append(underlay)
        }
        return try rebuild(scene, underlays: underlays)
    }

    public static func removeUnderlay(
        id: RoomArchitecturalIdentifier,
        in scene: RoomArchitecturalScene
    ) throws -> RoomArchitecturalScene {
        guard scene.underlays.contains(where: { $0.id == id }) else {
            throw RoomArchitecturalSceneError.danglingReference(path: "underlays", identifier: id.rawValue)
        }
        return try rebuild(scene, underlays: scene.underlays.filter { $0.id != id })
    }

    // MARK: Helpers

    /// Resolves an endpoint to a node identifier, appending a new node when the reference carries one.
    private static func resolveNode(
        _ reference: RoomArchitecturalNodeReference,
        in nodes: inout [RoomArchitecturalFloorNode]
    ) throws -> RoomArchitecturalIdentifier {
        switch reference {
        case let .new(node):
            nodes.append(node)
            return node.id
        case let .existing(identifier):
            guard nodes.contains(where: { $0.id == identifier }) else {
                throw RoomArchitecturalSceneError.danglingReference(path: "floorNodes", identifier: identifier.rawValue)
            }
            return identifier
        }
    }

    private static func position(
        of identifier: RoomArchitecturalIdentifier,
        in scene: RoomArchitecturalScene
    ) throws -> RoomArchitecturalPlanPoint {
        guard let node = scene.floorNodes.first(where: { $0.id == identifier }) else {
            throw RoomArchitecturalSceneError.danglingReference(path: "floorNodes", identifier: identifier.rawValue)
        }
        return node.position
    }

    private static func rehosted(
        _ opening: RoomWallOpening,
        to wallID: RoomArchitecturalIdentifier,
        offset: Double
    ) -> RoomWallOpening {
        RoomWallOpening(
            id: opening.id,
            hostWallID: wallID,
            startOffsetMeters: offset,
            widthMeters: opening.widthMeters,
            sillHeightMeters: opening.sillHeightMeters,
            headHeightMeters: opening.headHeightMeters,
            ledgeDepthMeters: opening.ledgeDepthMeters,
            kind: opening.kind
        )
    }

    private static func replaceWall(
        id: RoomArchitecturalIdentifier,
        in scene: RoomArchitecturalScene,
        _ transform: (RoomArchitecturalWall) -> RoomArchitecturalWall
    ) throws -> RoomArchitecturalScene {
        guard let index = scene.walls.firstIndex(where: { $0.id == id }) else {
            throw RoomArchitecturalSceneError.danglingReference(path: "walls", identifier: id.rawValue)
        }
        var walls = scene.walls
        walls[index] = transform(walls[index])
        return try rebuild(scene, walls: walls)
    }

    /// Builds a replacement scene from the given collections and validates it.
    private static func rebuild(
        _ scene: RoomArchitecturalScene,
        floorNodes: [RoomArchitecturalFloorNode]? = nil,
        walls: [RoomArchitecturalWall]? = nil,
        wallOpenings: [RoomWallOpening]? = nil,
        ceilings: [RoomArchitecturalCeiling]? = nil,
        soffits: [RoomArchitecturalSoffit]? = nil,
        underlays: [RoomArchitecturalUnderlay]? = nil
    ) throws -> RoomArchitecturalScene {
        try RoomArchitecturalScene(
            sceneID: scene.sceneID,
            planning: scene.planning,
            materials: scene.materials,
            floorNodes: floorNodes ?? scene.floorNodes,
            walls: walls ?? scene.walls,
            wallOpenings: wallOpenings ?? scene.wallOpenings,
            slabs: scene.slabs,
            ceilings: ceilings ?? scene.ceilings,
            soffits: soffits ?? scene.soffits,
            columns: scene.columns,
            chases: scene.chases,
            underlays: underlays ?? scene.underlays,
            fixtures: scene.fixtures,
            lightingRig: scene.lightingRig,
            savedCameras: scene.savedCameras
        )
    }
}

/// Snaps freehand plan points to a whole-inch grid so drafted walls land on exact canonical values.
public enum RoomArchitecturalGridSnap {
    /// Default freehand pitch: three inches.
    public static let freehandPitchInches: Double = 3

    /// Rounds a plan point to the nearest multiple of `pitchInches` and returns canonical meters.
    public static func snap(
        _ point: RoomArchitecturalPlanPoint,
        pitchInches: Double = RoomArchitecturalGridSnap.freehandPitchInches
    ) throws -> RoomArchitecturalPlanPoint {
        try RoomArchitecturalSceneValidation.requireBounded(point.x, "snap.x")
        try RoomArchitecturalSceneValidation.requireBounded(point.z, "snap.z")
        try RoomArchitecturalSceneValidation.requirePositive(pitchInches, "snap.pitchInches")
        return RoomArchitecturalPlanPoint(
            x: try snappedMeters(point.x, pitchInches: pitchInches),
            z: try snappedMeters(point.z, pitchInches: pitchInches)
        )
    }

    private static func snappedMeters(_ meters: Double, pitchInches: Double) throws -> Double {
        let steps = (meters / RoomArchitecturalUnits.metersPerInch / pitchInches).rounded()
        // Adding zero turns a negative zero into a positive zero, keeping encoded bytes stable.
        return try RoomArchitecturalUnits.meters(fromInches: steps * pitchInches + 0)
    }
}
