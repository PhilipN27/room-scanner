import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-004 at the scene boundary: wall topology, joins, independent finishes, cove bases,
/// and exact imperial thicknesses. Add, split, and move editing belong to later features; these
/// tests prove that every wall graph the schema accepts is valid and every invalid one fails closed.
final class RoomArchitecturalWallGraphTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures

    private let tileMaterial = "mat.test.tile"

    // MARK: - Exact thickness defaults

    func testInteriorAndExteriorThicknessesStoreAsExactCanonicalMeters() throws {
        XCTAssertEqual(try Fixtures.inches(4.75), 0.12065)
        XCTAssertEqual(try Fixtures.inches(6), 0.1524)
        XCTAssertEqual(try Fixtures.inches(8), 0.2032)

        let scene = try Fixtures.makeScene(
            floorNodes: rectangleNodes(),
            walls: rectangleWalls(ab: 8, bc: 4.75, cd: 6, da: 4.75)
        )
        let decoded = try RoomArchitecturalSceneCodec.decode(RoomArchitecturalSceneCodec.encode(scene))
        let thickness = Dictionary(uniqueKeysWithValues: decoded.walls.map { ($0.id.rawValue, $0.thicknessMeters) })

        XCTAssertEqual(thickness["wall.ab"], 0.2032)
        XCTAssertEqual(thickness["wall.bc"], 0.12065)
        XCTAssertEqual(thickness["wall.cd"], 0.1524)
        XCTAssertEqual(thickness["wall.da"], 0.12065)
    }

    // MARK: - Connected and angled graphs

    func testAngledConnectedWallsKeepJoinsCoveBasesAndIndependentFacesThroughRoundTrip() throws {
        let materials = try Fixtures.standardMaterials() + [Fixtures.material(tileMaterial, resource: "cc0.test.tile")]
        let nodes = try [
            Fixtures.node("node.a", 0, 0),
            Fixtures.node("node.b", 144, 0),
            Fixtures.node("node.c", 192, 72),
            Fixtures.node("node.d", 48, 96)
        ]
        let walls = try [
            Fixtures.wall(
                "wall.ab",
                from: "node.a",
                to: "node.b",
                left: Fixtures.finishMaterial,
                right: tileMaterial,
                coveBase: Fixtures.coveBase()
            ),
            Fixtures.wall("wall.bc", from: "node.b", to: "node.c", left: tileMaterial, right: Fixtures.finishMaterial),
            RoomArchitecturalWall(
                id: try Fixtures.identifier("wall.cd"),
                startNodeID: try Fixtures.identifier("node.c"),
                endNodeID: try Fixtures.identifier("node.d"),
                baseElevationMeters: 0,
                heightMeters: 2.4384,
                thicknessMeters: try Fixtures.inches(4.75),
                startJoin: .butt,
                endJoin: .miter,
                leftFaceMaterialID: try Fixtures.identifier(Fixtures.metalMaterial),
                rightFaceMaterialID: try Fixtures.identifier(tileMaterial),
                coveBase: nil
            ),
            Fixtures.wall("wall.da", from: "node.d", to: "node.a", thicknessInches: 4.75)
        ]

        let scene = try Fixtures.makeScene(materials: materials, floorNodes: nodes, walls: walls)
        let decoded = try RoomArchitecturalSceneCodec.decode(RoomArchitecturalSceneCodec.encode(scene))

        XCTAssertEqual(decoded, scene)
        let byID = Dictionary(uniqueKeysWithValues: decoded.walls.map { ($0.id.rawValue, $0) })
        XCTAssertEqual(byID["wall.cd"]?.startJoin, .butt)
        XCTAssertEqual(byID["wall.cd"]?.endJoin, .miter)
        XCTAssertEqual(byID["wall.ab"]?.coveBase?.kind, .vinyl)
        XCTAssertEqual(byID["wall.ab"]?.coveBase?.heightMeters, 0.1016)
        XCTAssertEqual(byID["wall.ab"]?.leftFaceMaterialID.rawValue, Fixtures.finishMaterial)
        XCTAssertEqual(byID["wall.ab"]?.rightFaceMaterialID.rawValue, tileMaterial)
        XCTAssertEqual(byID["wall.bc"]?.leftFaceMaterialID.rawValue, tileMaterial)
        XCTAssertEqual(byID["wall.bc"]?.rightFaceMaterialID.rawValue, Fixtures.finishMaterial)
        XCTAssertEqual(byID["wall.cd"]?.leftFaceMaterialID.rawValue, Fixtures.metalMaterial)
        XCTAssertEqual(byID["wall.cd"]?.rightFaceMaterialID.rawValue, tileMaterial)
    }

    func testLShapedWallGraphKeepsEverySegmentAndNodeInsteadOfCollapsingToABox() throws {
        let nodes = try [
            Fixtures.node("node.a", 0, 0),
            Fixtures.node("node.b", 144, 0),
            Fixtures.node("node.c", 144, 48),
            Fixtures.node("node.d", 96, 48),
            Fixtures.node("node.e", 96, 120),
            Fixtures.node("node.f", 0, 120)
        ]
        let walls = try [
            Fixtures.wall("wall.ab", from: "node.a", to: "node.b"),
            Fixtures.wall("wall.bc", from: "node.b", to: "node.c"),
            Fixtures.wall("wall.cd", from: "node.c", to: "node.d"),
            Fixtures.wall("wall.de", from: "node.d", to: "node.e"),
            Fixtures.wall("wall.ef", from: "node.e", to: "node.f"),
            Fixtures.wall("wall.fa", from: "node.f", to: "node.a")
        ]

        let scene = try Fixtures.makeScene(floorNodes: nodes, walls: walls)
        let decoded = try RoomArchitecturalSceneCodec.decode(RoomArchitecturalSceneCodec.encode(scene))

        XCTAssertEqual(decoded, scene)
        XCTAssertEqual(decoded.walls.count, 6)
        XCTAssertEqual(decoded.floorNodes.count, 6)
        // The notch corner at (96, 48) survives; a bounding box would have lost it.
        XCTAssertEqual(decoded.floorNodes[3].position, try Fixtures.point(96, 48))
        XCTAssertEqual(decoded.walls.filter { $0.id.rawValue == "wall.cd" }.count, 1)
    }

    func testWallsMayMeetOnlyAtSharedNodesOrContinueStraight() throws {
        XCTAssertNoThrow(try Fixtures.makeScene(floorNodes: rectangleNodes(), walls: rectangleWalls()))

        let straight = try Fixtures.makeScene(
            floorNodes: [
                Fixtures.node("node.a", 0, 0),
                Fixtures.node("node.b", 72, 0),
                Fixtures.node("node.c", 144, 0)
            ],
            walls: [
                Fixtures.wall("wall.ab", from: "node.a", to: "node.b"),
                Fixtures.wall("wall.bc", from: "node.b", to: "node.c")
            ]
        )
        XCTAssertEqual(straight.walls.count, 2)
    }

    // MARK: - Cove base

    func testCoveBaseIsExactlyFourInchesAndStaysBelowItsWall() throws {
        XCTAssertNoThrow(try singleWallScene(wall: wall(cove: Fixtures.coveBase())))
        XCTAssertNoThrow(try singleWallScene(wall: wall(cove: woodCove())))

        expectInvalid("walls[wall.ab].coveBase.heightMeters", .coveBaseInvalid) {
            try singleWallScene(wall: wall(cove: Fixtures.coveBase(heightInches: 3.9)))
        }
        expectInvalid("walls[wall.ab].coveBase.heightMeters", .coveBaseInvalid) {
            try singleWallScene(wall: wall(cove: Fixtures.coveBase(heightInches: 4.1)))
        }
        expectInvalid("walls[wall.ab].coveBase.heightMeters", .coveBaseInvalid) {
            try singleWallScene(
                wall: wall(
                    cove: RoomArchitecturalCoveBase(
                        kind: .vinyl,
                        heightMeters: 0,
                        materialID: try Fixtures.identifier(Fixtures.coveMaterial)
                    )
                )
            )
        }
        expectInvalid("walls[wall.ab].coveBase.heightMeters", .coveBaseInvalid) {
            try singleWallScene(wall: wall(cove: Fixtures.coveBase(), heightInches: 4))
        }
        expectSceneError(
            .danglingReference(path: "walls[wall.ab].coveBase.materialID", identifier: "mat.missing")
        ) {
            try singleWallScene(wall: wall(cove: Fixtures.coveBase("mat.missing")))
        }
    }

    // MARK: - Invalid walls

    func testZeroNegativeAndNonFiniteWallDimensionsFailClosed() throws {
        let nodes = try [Fixtures.node("node.a", 0, 0), Fixtures.node("node.b", 144, 0)]

        expectInvalid("walls[wall.loop].endNodeID", .zeroLengthWall) {
            try Fixtures.makeScene(
                floorNodes: nodes,
                walls: [Fixtures.wall("wall.loop", from: "node.a", to: "node.a")]
            )
        }
        expectInvalid("walls[wall.ab].endNodeID", .zeroLengthWall) {
            try Fixtures.makeScene(
                floorNodes: [nodes[0], Fixtures.node("node.a2", 0, 0)],
                walls: [Fixtures.wall("wall.ab", from: "node.a", to: "node.a2")]
            )
        }
        expectInvalid("walls[wall.ab].heightMeters", .nonPositiveValue) {
            try singleWallScene(wall: Fixtures.wall("wall.ab", from: "node.a", to: "node.b", heightInches: 0))
        }
        expectInvalid("walls[wall.ab].heightMeters", .nonPositiveValue) {
            try singleWallScene(wall: Fixtures.wall("wall.ab", from: "node.a", to: "node.b", heightInches: -96))
        }
        expectInvalid("walls[wall.ab].thicknessMeters", .nonPositiveValue) {
            try singleWallScene(wall: Fixtures.wall("wall.ab", from: "node.a", to: "node.b", thicknessInches: 0))
        }
        expectInvalid("walls[wall.ab].thicknessMeters", .nonPositiveValue) {
            try singleWallScene(wall: Fixtures.wall("wall.ab", from: "node.a", to: "node.b", thicknessInches: -6))
        }
        expectInvalid("walls[wall.ab].baseElevationMeters", .negativeValue) {
            try singleWallScene(wall: directWall(baseElevationMeters: -0.0254))
        }
        expectInvalid("walls[wall.ab].heightMeters", .nonFiniteValue) {
            try singleWallScene(wall: directWall(heightMeters: .nan))
        }
        expectInvalid("walls[wall.ab].thicknessMeters", .nonFiniteValue) {
            try singleWallScene(wall: directWall(thicknessMeters: .infinity))
        }
    }

    func testCrossingTJunctionsAndOverlappingWallsFailClosed() throws {
        // An X crossing between walls that share no node.
        expectReason(.selfIntersectingWall) {
            try Fixtures.makeScene(
                floorNodes: [
                    Fixtures.node("node.a", 0, 0),
                    Fixtures.node("node.b", 144, 0),
                    Fixtures.node("node.c", 72, -48),
                    Fixtures.node("node.d", 72, 48)
                ],
                walls: [
                    Fixtures.wall("wall.ab", from: "node.a", to: "node.b"),
                    Fixtures.wall("wall.cd", from: "node.c", to: "node.d")
                ]
            )
        }

        // A T junction: node c sits on the interior of wall ab without being its endpoint.
        expectReason(.selfIntersectingWall) {
            try Fixtures.makeScene(
                floorNodes: [
                    Fixtures.node("node.a", 0, 0),
                    Fixtures.node("node.b", 144, 0),
                    Fixtures.node("node.c", 72, 0),
                    Fixtures.node("node.d", 72, 48)
                ],
                walls: [
                    Fixtures.wall("wall.ab", from: "node.a", to: "node.b"),
                    Fixtures.wall("wall.cd", from: "node.c", to: "node.d")
                ]
            )
        }

        // Two walls between the same pair of nodes overlap completely.
        expectReason(.selfIntersectingWall) {
            try Fixtures.makeScene(
                floorNodes: [Fixtures.node("node.a", 0, 0), Fixtures.node("node.b", 144, 0)],
                walls: [
                    Fixtures.wall("wall.ab", from: "node.a", to: "node.b"),
                    Fixtures.wall("wall.ba", from: "node.b", to: "node.a")
                ]
            )
        }

        // A wall that doubles back over its neighbour through a shared node overlaps it.
        expectReason(.selfIntersectingWall) {
            try Fixtures.makeScene(
                floorNodes: [
                    Fixtures.node("node.a", 0, 0),
                    Fixtures.node("node.b", 144, 0),
                    Fixtures.node("node.c", 72, 0)
                ],
                walls: [
                    Fixtures.wall("wall.ab", from: "node.a", to: "node.b"),
                    Fixtures.wall("wall.bc", from: "node.b", to: "node.c")
                ]
            )
        }
    }

    func testMovingACornerOntoAnotherNodeCollapsesAWallAndFailsClosed() throws {
        XCTAssertNoThrow(try Fixtures.makeScene(floorNodes: rectangleNodes(), walls: rectangleWalls()))

        // Moving node c onto node b turns wall bc into a zero-length wall.
        let collapsed = try [
            Fixtures.node("node.a", 0, 0),
            Fixtures.node("node.b", 144, 0),
            Fixtures.node("node.c", 144, 0),
            Fixtures.node("node.d", 0, 120)
        ]
        expectInvalid("walls[wall.bc].endNodeID", .zeroLengthWall) {
            try Fixtures.makeScene(floorNodes: collapsed, walls: rectangleWalls())
        }

        // Moving node c outward keeps the rectangle a valid, connected graph.
        let moved = try [
            Fixtures.node("node.a", 0, 0),
            Fixtures.node("node.b", 144, 0),
            Fixtures.node("node.c", 192, 120),
            Fixtures.node("node.d", 0, 120)
        ]
        XCTAssertNoThrow(try Fixtures.makeScene(floorNodes: moved, walls: rectangleWalls()))
    }

    // MARK: - Helpers

    /// Four corners of a 12 ft by 10 ft bay, in identifier order.
    private func rectangleNodes() throws -> [RoomArchitecturalFloorNode] {
        try [
            Fixtures.node("node.a", 0, 0),
            Fixtures.node("node.b", 144, 0),
            Fixtures.node("node.c", 144, 120),
            Fixtures.node("node.d", 0, 120)
        ]
    }

    private func rectangleWalls(
        ab: Double = 6,
        bc: Double = 6,
        cd: Double = 6,
        da: Double = 6
    ) throws -> [RoomArchitecturalWall] {
        try [
            Fixtures.wall("wall.ab", from: "node.a", to: "node.b", thicknessInches: ab),
            Fixtures.wall("wall.bc", from: "node.b", to: "node.c", thicknessInches: bc),
            Fixtures.wall("wall.cd", from: "node.c", to: "node.d", thicknessInches: cd),
            Fixtures.wall("wall.da", from: "node.d", to: "node.a", thicknessInches: da)
        ]
    }

    private func wall(
        cove: RoomArchitecturalCoveBase,
        heightInches: Double = 96
    ) throws -> RoomArchitecturalWall {
        try Fixtures.wall(
            "wall.ab",
            from: "node.a",
            to: "node.b",
            heightInches: heightInches,
            coveBase: cove
        )
    }

    private func woodCove() throws -> RoomArchitecturalCoveBase {
        RoomArchitecturalCoveBase(
            kind: .wood,
            heightMeters: try Fixtures.inches(4),
            materialID: try Fixtures.identifier(Fixtures.coveMaterial)
        )
    }

    private func directWall(
        baseElevationMeters: Double = 0,
        heightMeters: Double = 2.4384,
        thicknessMeters: Double = 0.1524
    ) throws -> RoomArchitecturalWall {
        RoomArchitecturalWall(
            id: try Fixtures.identifier("wall.ab"),
            startNodeID: try Fixtures.identifier("node.a"),
            endNodeID: try Fixtures.identifier("node.b"),
            baseElevationMeters: baseElevationMeters,
            heightMeters: heightMeters,
            thicknessMeters: thicknessMeters,
            startJoin: .miter,
            endJoin: .miter,
            leftFaceMaterialID: try Fixtures.identifier(Fixtures.finishMaterial),
            rightFaceMaterialID: try Fixtures.identifier(Fixtures.finishMaterial),
            coveBase: nil
        )
    }

    /// A scene with two nodes and one wall, so each wall-level rule is tested in isolation.
    private func singleWallScene(wall: RoomArchitecturalWall) throws -> RoomArchitecturalScene {
        try Fixtures.makeScene(
            floorNodes: [Fixtures.node("node.a", 0, 0), Fixtures.node("node.b", 144, 0)],
            walls: [wall]
        )
    }
}
