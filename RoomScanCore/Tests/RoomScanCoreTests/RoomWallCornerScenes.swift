import Foundation
@testable import RoomScanCore

/// Scene builders for the wall-corner witnesses. Every scene is built from public inputs, so the public generators see
/// exactly what a caller would declare.
enum RoomWallCornerScenes {
    typealias Fixtures = RoomArchitecturalSceneFixtures

    /// A plan node at a position in meters.
    static func node(_ name: String, _ x: Double, _ z: Double) throws -> RoomArchitecturalFloorNode {
        RoomArchitecturalFloorNode(id: try Fixtures.identifier(name), position: RoomArchitecturalPlanPoint(x: x, z: z))
    }

    /// A wall of 3 m height on the given base, unless a caller changes it through the scene. Miter joins are the default at both ends.
    static func wall(
        _ name: String,
        from start: String,
        to end: String,
        thickness: Double,
        baseElevation: Double = 0,
        startJoin: RoomArchitecturalWallJoin = .miter,
        endJoin: RoomArchitecturalWallJoin = .miter
    ) throws -> RoomArchitecturalWall {
        RoomArchitecturalWall(
            id: try Fixtures.identifier(name),
            startNodeID: try Fixtures.identifier(start),
            endNodeID: try Fixtures.identifier(end),
            baseElevationMeters: baseElevation,
            heightMeters: 3,
            thicknessMeters: thickness,
            startJoin: startJoin,
            endJoin: endJoin,
            leftFaceMaterialID: try Fixtures.identifier(Fixtures.finishMaterial),
            rightFaceMaterialID: try Fixtures.identifier(Fixtures.finishMaterial),
            coveBase: nil
        )
    }

    /// A portal with no casing, so its opening is only its void. It is 1 m wide, and by default 2 m high from the floor.
    static func portal(_ name: String, host: String, offset: Double, sill: Double = 0, head: Double = 2) throws -> RoomWallOpening {
        RoomWallOpening(
            id: try Fixtures.identifier(name),
            hostWallID: try Fixtures.identifier(host),
            startOffsetMeters: offset,
            widthMeters: 1,
            sillHeightMeters: sill,
            headHeightMeters: head,
            ledgeDepthMeters: 0,
            kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: 0))
        )
    }

    /// A scene that declares the standard and canonical opening materials, so the neutral generator accepts any opening.
    static func scene(
        nodes: [RoomArchitecturalFloorNode],
        walls: [RoomArchitecturalWall],
        openings: [RoomWallOpening] = []
    ) throws -> RoomArchitecturalScene {
        try Fixtures.makeScene(
            materials: try Fixtures.standardMaterials() + RoomOpeningMaterialBindings.canonicalMaterials(),
            floorNodes: nodes,
            walls: walls,
            wallOpenings: openings
        )
    }
}
