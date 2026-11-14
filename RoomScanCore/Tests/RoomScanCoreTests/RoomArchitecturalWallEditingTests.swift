import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-004: wall graph editing keeps topology, stable identifiers, joins, finishes, and
/// exact imperial thickness presets. Invalid geometry never produces a scene.
final class RoomArchitecturalWallEditingTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures
    private typealias Editor = RoomArchitecturalSceneEditor

    private func id(_ value: String) throws -> RoomArchitecturalIdentifier {
        try Fixtures.identifier(value)
    }

    private func spec(
        _ name: String,
        start: RoomArchitecturalNodeReference,
        end: RoomArchitecturalNodeReference,
        heightInches: Double = 96,
        thickness: RoomArchitecturalWallThickness = .interior,
        left: String = Fixtures.finishMaterial,
        right: String = Fixtures.metalMaterial,
        coveBase: RoomArchitecturalCoveBase? = nil
    ) throws -> RoomArchitecturalWallSpecification {
        RoomArchitecturalWallSpecification(
            id: try id(name),
            start: start,
            end: end,
            heightMeters: try Fixtures.inches(heightInches),
            thickness: thickness,
            leftFaceMaterialID: try id(left),
            rightFaceMaterialID: try id(right),
            coveBase: coveBase
        )
    }

    /// One 12 ft south wall with a finish on each face and a 4-inch cove base.
    private func southWallScene(openings: [RoomWallOpening] = []) throws -> RoomArchitecturalScene {
        try Fixtures.makeScene(
            floorNodes: [Fixtures.node("node.sw", 0, 0), Fixtures.node("node.se", 144, 0)],
            walls: [
                Fixtures.wall(
                    "wall.south",
                    from: "node.sw",
                    to: "node.se",
                    heightInches: 96,
                    thicknessInches: 4.75,
                    left: Fixtures.finishMaterial,
                    right: Fixtures.metalMaterial,
                    coveBase: Fixtures.coveBase()
                ),
            ],
            wallOpenings: openings
        )
    }

    private func casedPortal(_ name: String, host: String, offset: Double, width: Double) throws -> RoomWallOpening {
        try Fixtures.opening(
            name,
            host: host,
            offsetInches: offset,
            widthInches: width,
            sillInches: 0,
            headInches: 84,
            kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: try Fixtures.inches(4)))
        )
    }

    private func singleDoor(_ name: String, host: String, offset: Double, width: Double) throws -> RoomWallOpening {
        try Fixtures.opening(
            name,
            host: host,
            offsetInches: offset,
            widthInches: width,
            sillInches: 0,
            headInches: 84,
            kind: .singleSwingDoor(
                RoomDoorSpecification(
                    frame: .hollowMetal,
                    swing: RoomDoorSwing(side: .leftHand, direction: .intoRoom, arcDegrees: 90)
                )
            )
        )
    }

    // MARK: Thickness presets

    func testThicknessPresetsStoreExactCanonicalMetersInsteadOfRoundedDisplayValues() throws {
        XCTAssertEqual(try RoomArchitecturalWallThickness.interior.meters(), 0.12065)
        XCTAssertNotEqual(try RoomArchitecturalWallThickness.interior.meters(), 0.121, "0.121 is display rounding only.")
        XCTAssertEqual(try RoomArchitecturalWallThickness.exterior(inches: 6).meters(), 0.1524)
        XCTAssertEqual(try RoomArchitecturalWallThickness.exterior(inches: 8).meters(), 0.2032)
        XCTAssertEqual(try RoomArchitecturalWallThickness.exterior(inches: 7).meters(), 0.1778)
        XCTAssertEqual(try RoomArchitecturalWallThickness.exterior(inches: 6.5).meters(), try Fixtures.inches(6.5))

        expectReason(.outOfRange) { try RoomArchitecturalWallThickness.exterior(inches: 5.99).meters() }
        expectReason(.outOfRange) { try RoomArchitecturalWallThickness.exterior(inches: 8.01).meters() }
        expectReason(.outOfRange) { try RoomArchitecturalWallThickness.exterior(inches: 0).meters() }
        expectReason(.nonFiniteValue) { try RoomArchitecturalWallThickness.exterior(inches: .nan).meters() }
    }

    // MARK: Rectangular and angled graphs

    func testRectangularTemplateStoresFourConnectedWallsWithExactDimensions() throws {
        let scene = try RoomArchitecturalRoomFactory.scene(
            for: .rectangular(widthInches: 144, depthInches: 120, ceilingHeightInches: 96),
            sceneID: "scene.rectangle"
        )
        XCTAssertEqual(scene.floorNodes.count, 4)
        XCTAssertEqual(scene.walls.count, 4)
        for wall in scene.walls {
            XCTAssertNotEqual(wall.startNodeID, wall.endNodeID)
            XCTAssertEqual(wall.heightMeters, try Fixtures.inches(96))
            XCTAssertEqual(wall.thicknessMeters, try RoomArchitecturalWallThickness.interior.meters())
        }
        let lengths = try scene.walls.map { wall -> Double in
            let start = try XCTUnwrap(scene.floorNodes.first { $0.id == wall.startNodeID }).position
            let end = try XCTUnwrap(scene.floorNodes.first { $0.id == wall.endNodeID }).position
            return hypot(end.x - start.x, end.z - start.z)
        }
        print("RECTANGLE walls=\(scene.walls.map(\.id.rawValue)) lengths=\(lengths)")
        // Walls are stored in identifier order, so assert the multiset: two 12 ft and two 10 ft walls.
        let width = try Fixtures.inches(144)
        let depth = try Fixtures.inches(120)
        XCTAssertEqual(lengths.filter { abs($0 - width) < 1e-12 }.count, 2)
        XCTAssertEqual(lengths.filter { abs($0 - depth) < 1e-12 }.count, 2)
    }

    func testAddingWallsKeepsStableIdentifiersAndIndependentFinishesAndCoveBase() throws {
        // The factory's empty scene carries its own palette, so finishes use palette identifiers.
        let paint = RoomArchitecturalRoomFactory.Palette.paintMaterialID
        let metal = RoomArchitecturalRoomFactory.Palette.metalMaterialID
        let cove = try Fixtures.coveBase(RoomArchitecturalRoomFactory.Palette.coveMaterialID)
        let empty = try RoomArchitecturalRoomFactory.emptyScene(sceneID: "scene.build")
        let first = try Editor.addWall(
            spec(
                "wall.a",
                start: .new(try Fixtures.node("node.a", 0, 0)),
                end: .new(try Fixtures.node("node.b", 144, 0)),
                left: paint,
                right: metal,
                coveBase: cove
            ),
            to: empty
        )
        let second = try Editor.addWall(
            spec(
                "wall.b",
                start: .existing(try id("node.b")),
                end: .new(try Fixtures.node("node.c", 144, 120)),
                left: metal,
                right: paint
            ),
            to: first
        )

        XCTAssertEqual(second.walls.map(\.id.rawValue), ["wall.a", "wall.b"])
        XCTAssertEqual(second.floorNodes.map(\.id.rawValue), ["node.a", "node.b", "node.c"])
        let wallA = try XCTUnwrap(second.walls.first { $0.id.rawValue == "wall.a" })
        XCTAssertEqual(wallA.leftFaceMaterialID.rawValue, paint)
        XCTAssertEqual(wallA.rightFaceMaterialID.rawValue, metal)
        XCTAssertEqual(wallA.coveBase, cove)
        let wallB = try XCTUnwrap(second.walls.first { $0.id.rawValue == "wall.b" })
        XCTAssertEqual(wallB.leftFaceMaterialID.rawValue, metal)
        XCTAssertEqual(wallB.rightFaceMaterialID.rawValue, paint)
        XCTAssertNil(wallB.coveBase)
        XCTAssertEqual(wallB.startNodeID.rawValue, "node.b", "The connected join reuses the existing node.")
    }

    func testAngledConnectedWallsKeepExactEndpointsAfterEdits() throws {
        let scene = try Fixtures.makeScene(
            floorNodes: [
                Fixtures.node("node.a", 0, 0),
                Fixtures.node("node.b", 120, 0),
                Fixtures.node("node.c", 168, 72),
            ],
            walls: [
                Fixtures.wall("wall.ab", from: "node.a", to: "node.b"),
                Fixtures.wall("wall.bc", from: "node.b", to: "node.c"),
            ]
        )
        let moved = try Editor.moveFloorNode(
            id: id("node.c"),
            to: Fixtures.point(168, 96),
            in: scene
        )
        let bc = try XCTUnwrap(moved.walls.first { $0.id.rawValue == "wall.bc" })
        XCTAssertEqual(bc.startNodeID.rawValue, "node.b")
        XCTAssertEqual(bc.endNodeID.rawValue, "node.c")
        let c = try XCTUnwrap(moved.floorNodes.first { $0.id.rawValue == "node.c" })
        XCTAssertEqual(c.position.x, try Fixtures.inches(168), accuracy: 1e-12)
        XCTAssertEqual(c.position.z, try Fixtures.inches(96), accuracy: 1e-12)
        XCTAssertEqual(moved.walls.map(\.id.rawValue), ["wall.ab", "wall.bc"])
    }

    // MARK: Split

    func testSplittingAWallKeepsOriginalIdentityFinishesCoveAndRehostsOpenings() throws {
        let door = try singleDoor("door.main", host: "wall.south", offset: 12, width: 36)
        let portal = try casedPortal("portal.east", host: "wall.south", offset: 84, width: 24)
        let scene = try southWallScene(openings: [door, portal])
        let original = try XCTUnwrap(scene.walls.first)

        let split = try Editor.splitWall(
            id: id("wall.south"),
            atFraction: 0.5,
            newNodeID: id("node.mid"),
            newWallID: id("wall.south.east"),
            in: scene
        )

        XCTAssertEqual(split.walls.map(\.id.rawValue), ["wall.south", "wall.south.east"])
        let west = try XCTUnwrap(split.walls.first { $0.id.rawValue == "wall.south" })
        let east = try XCTUnwrap(split.walls.first { $0.id.rawValue == "wall.south.east" })
        XCTAssertEqual(west.startNodeID.rawValue, "node.sw")
        XCTAssertEqual(west.endNodeID.rawValue, "node.mid")
        XCTAssertEqual(east.startNodeID.rawValue, "node.mid")
        XCTAssertEqual(east.endNodeID.rawValue, "node.se")
        for half in [west, east] {
            XCTAssertEqual(half.leftFaceMaterialID, original.leftFaceMaterialID)
            XCTAssertEqual(half.rightFaceMaterialID, original.rightFaceMaterialID)
            XCTAssertEqual(half.coveBase, original.coveBase)
            XCTAssertEqual(half.thicknessMeters, original.thicknessMeters)
            XCTAssertEqual(half.heightMeters, original.heightMeters)
            XCTAssertEqual(half.baseElevationMeters, original.baseElevationMeters)
        }
        XCTAssertEqual(west.startJoin, original.startJoin)
        XCTAssertEqual(east.endJoin, original.endJoin)
        XCTAssertEqual(west.endJoin, .miter)
        XCTAssertEqual(east.startJoin, .miter)

        let mid = try XCTUnwrap(split.floorNodes.first { $0.id.rawValue == "node.mid" })
        XCTAssertEqual(mid.position.x, try Fixtures.inches(72), accuracy: 1e-12)
        XCTAssertEqual(mid.position.z, 0, accuracy: 1e-12)

        let rehostedDoor = try XCTUnwrap(split.wallOpenings.first { $0.id.rawValue == "door.main" })
        XCTAssertEqual(rehostedDoor.hostWallID.rawValue, "wall.south")
        XCTAssertEqual(rehostedDoor.startOffsetMeters, try Fixtures.inches(12))
        let rehostedPortal = try XCTUnwrap(split.wallOpenings.first { $0.id.rawValue == "portal.east" })
        XCTAssertEqual(rehostedPortal.hostWallID.rawValue, "wall.south.east")
        XCTAssertEqual(rehostedPortal.startOffsetMeters, try Fixtures.inches(12), accuracy: 1e-12)
        XCTAssertEqual(rehostedPortal.widthMeters, try Fixtures.inches(24))
        print(
            "SPLIT walls=\(split.walls.map(\.id.rawValue)) nodes=\(split.floorNodes.map(\.id.rawValue)) "
                + "doorHost=\(rehostedDoor.hostWallID.rawValue) portalHost=\(rehostedPortal.hostWallID.rawValue) "
                + "portalOffset=\(rehostedPortal.startOffsetMeters)"
        )
    }

    func testSplitRejectsOpeningsThatStraddleTheCutAndAcceptsOpeningsEndingAtIt() throws {
        let straddling = try singleDoor("door.straddle", host: "wall.south", offset: 60, width: 36)
        expectReason(.openingStraddlesSplit) {
            try Editor.splitWall(
                id: id("wall.south"),
                atFraction: 0.5,
                newNodeID: id("node.mid"),
                newWallID: id("wall.south.east"),
                in: try southWallScene(openings: [straddling])
            )
        }

        let touching = try singleDoor("door.touching", host: "wall.south", offset: 36, width: 36)
        let split = try Editor.splitWall(
            id: id("wall.south"),
            atFraction: 0.5,
            newNodeID: id("node.mid"),
            newWallID: id("wall.south.east"),
            in: try southWallScene(openings: [touching])
        )
        XCTAssertEqual(split.wallOpenings.first?.hostWallID.rawValue, "wall.south")
    }

    func testSplitRejectsFractionsThatDoNotCreateTwoPositiveHalves() throws {
        let scene = try southWallScene()
        for fraction in [0.0, 1.0, -0.25, 1.5, Double.nan, Double.infinity] {
            XCTAssertThrowsError(
                try Editor.splitWall(
                    id: id("wall.south"),
                    atFraction: fraction,
                    newNodeID: id("node.mid"),
                    newWallID: id("wall.south.east"),
                    in: scene
                ),
                "fraction \(fraction)"
            )
        }
        expectSceneError(.danglingReference(path: "walls", identifier: "wall.missing")) {
            try Editor.splitWall(
                id: id("wall.missing"),
                atFraction: 0.5,
                newNodeID: id("node.mid"),
                newWallID: id("wall.south.east"),
                in: scene
            )
        }
    }

    // MARK: Move

    func testMovingACornerRecomputesConnectedWallsAndKeepsEveryIdentifier() throws {
        let scene = try lShapedScene()
        let moved = try Editor.moveFloorNode(id: id("node.n4"), to: Fixtures.point(96, 96), in: scene)

        XCTAssertEqual(moved.walls.map(\.id.rawValue), scene.walls.map(\.id.rawValue))
        XCTAssertEqual(moved.floorNodes.map(\.id.rawValue), scene.floorNodes.map(\.id.rawValue))
        XCTAssertEqual(moved.walls.map(\.startJoin), scene.walls.map(\.startJoin))
        XCTAssertEqual(moved.walls.map(\.endJoin), scene.walls.map(\.endJoin))
        let short = try XCTUnwrap(moved.walls.first { $0.id.rawValue == "wall.n3.n4" })
        XCTAssertEqual(short.endNodeID.rawValue, "node.n4")
        let n3 = try XCTUnwrap(moved.floorNodes.first { $0.id.rawValue == "node.n3" }).position
        let n4 = try XCTUnwrap(moved.floorNodes.first { $0.id.rawValue == "node.n4" }).position
        XCTAssertEqual(n4.z, try Fixtures.inches(96), accuracy: 1e-12)
        // The connected wall's length is recomputed from the moved node: 36 inches, not 60.
        XCTAssertEqual(hypot(n4.x - n3.x, n4.z - n3.z), try Fixtures.inches(36), accuracy: 1e-12)
        XCTAssertEqual(moved.walls.count, 6, "No wall collapses or disappears during a corner move.")
    }

    func testMovingAFloorNodeOntoAnotherNodeIsRejectedBeforeAWallCollapses() throws {
        let scene = try lShapedScene()
        // Moving onto n2 or n3 would make a wall join two coincident nodes, so the edit fails
        // before any wall can collapse to zero length.
        expectReason(.coincidentFloorNodes) {
            try Editor.moveFloorNode(id: id("node.n4"), to: Fixtures.point(144, 60), in: scene)
        }
        expectReason(.coincidentFloorNodes) {
            try Editor.moveFloorNode(id: id("node.n4"), to: Fixtures.point(96, 60), in: scene)
        }
    }

    func testFreeFloorNodeCannotSharePlanPositionWithAnotherNode() throws {
        // The free node has no wall yet, but a later wall could join it to the node it coincides with.
        XCTAssertThrowsError(
            try Fixtures.makeScene(
                floorNodes: [
                    Fixtures.node("node.a", 0, 0),
                    Fixtures.node("node.b", 144, 0),
                    Fixtures.node("node.free", 0, 0)
                ],
                walls: [Fixtures.wall("wall.ab", from: "node.a", to: "node.b")]
            )
        ) { error in
            guard case let .invalid(path, reason)? = error as? RoomArchitecturalSceneError else {
                return XCTFail("Expected an invalid-value error, got \(error)")
            }
            print("COINCIDENT_FREE_NODE path=\(path) reason=\(reason)")
            XCTAssertEqual(path, "floorNodes[node.free].position")
            XCTAssertEqual(reason, .coincidentFloorNodes)
        }
    }

    func testMovingAFloorNodeThatShortensAHostedOpeningIsRejected() throws {
        let door = try singleDoor("door.main", host: "wall.south", offset: 60, width: 36)
        let scene = try southWallScene(openings: [door])
        let shortened = try Editor.moveFloorNode(id: id("node.se"), to: Fixtures.point(96, 0), in: scene)
        XCTAssertEqual(shortened.wallOpenings.count, 1, "An opening that still fits follows its wall.")

        expectReason(.openingOutsideHost) {
            try Editor.moveFloorNode(id: id("node.se"), to: Fixtures.point(90, 0), in: scene)
        }
    }

    // MARK: Resize and finishes

    func testResizingAWallChangesDimensionsAndKeepsFinishesAndCove() throws {
        let scene = try southWallScene()
        let original = try XCTUnwrap(scene.walls.first)
        let resized = try Editor.resizeWall(
            id: id("wall.south"),
            heightMeters: Fixtures.inches(120),
            thickness: .exterior(inches: 8),
            in: scene
        )
        let wall = try XCTUnwrap(resized.walls.first)
        XCTAssertEqual(wall.heightMeters, try Fixtures.inches(120))
        XCTAssertEqual(wall.thicknessMeters, 0.2032)
        XCTAssertEqual(wall.leftFaceMaterialID, original.leftFaceMaterialID)
        XCTAssertEqual(wall.rightFaceMaterialID, original.rightFaceMaterialID)
        XCTAssertEqual(wall.coveBase, original.coveBase)
        XCTAssertEqual(wall.startNodeID, original.startNodeID)
        XCTAssertEqual(wall.endNodeID, original.endNodeID)
    }

    func testResizingBelowAnOpeningHeadIsRejected() throws {
        let door = try singleDoor("door.main", host: "wall.south", offset: 12, width: 36)
        let scene = try southWallScene(openings: [door])
        expectReason(.openingHeadInvalid) {
            try Editor.resizeWall(
                id: id("wall.south"),
                heightMeters: Fixtures.inches(60),
                thickness: .interior,
                in: scene
            )
        }
    }

    func testFinishesCanBeChangedIndependentlyOfGeometry() throws {
        let scene = try southWallScene()
        let finished = try Editor.setWallFinishes(
            id: id("wall.south"),
            leftFaceMaterialID: id(Fixtures.metalMaterial),
            rightFaceMaterialID: id(Fixtures.finishMaterial),
            coveBase: nil,
            in: scene
        )
        let wall = try XCTUnwrap(finished.walls.first)
        XCTAssertEqual(wall.leftFaceMaterialID.rawValue, Fixtures.metalMaterial)
        XCTAssertEqual(wall.rightFaceMaterialID.rawValue, Fixtures.finishMaterial)
        XCTAssertNil(wall.coveBase)
        XCTAssertEqual(wall.heightMeters, try Fixtures.inches(96))
        XCTAssertEqual(wall.thicknessMeters, try RoomArchitecturalWallThickness.interior.meters())
    }

    // MARK: Delete

    func testDeletingAWallRemovesItsHostedOpeningsAndOnlyItsOrphanedNodes() throws {
        let door = try singleDoor("door.main", host: "wall.ab", offset: 12, width: 36)
        let scene = try Fixtures.makeScene(
            floorNodes: [
                Fixtures.node("node.a", 0, 0),
                Fixtures.node("node.b", 144, 0),
                Fixtures.node("node.c", 144, 120),
            ],
            walls: [
                Fixtures.wall("wall.ab", from: "node.a", to: "node.b"),
                Fixtures.wall("wall.bc", from: "node.b", to: "node.c"),
            ],
            wallOpenings: [door]
        )
        let deleted = try Editor.deleteWall(id: id("wall.ab"), in: scene)
        XCTAssertEqual(deleted.walls.map(\.id.rawValue), ["wall.bc"])
        XCTAssertEqual(deleted.wallOpenings, [], "The hosted door cannot outlive its wall.")
        XCTAssertEqual(deleted.floorNodes.map(\.id.rawValue), ["node.b", "node.c"])

        XCTAssertThrowsError(try Editor.deleteWall(id: id("wall.missing"), in: scene))
    }

    // MARK: Invalid geometry

    func testZeroNegativeAndSelfIntersectingWallEditsFailClosed() throws {
        let scene = try southWallScene()

        expectReason(.zeroLengthWall) {
            try Editor.addWall(
                spec("wall.zero", start: .existing(try id("node.sw")), end: .existing(try id("node.sw"))),
                to: scene
            )
        }
        expectReason(.nonPositiveValue) {
            try Editor.addWall(
                spec("wall.negative", start: .existing(try id("node.sw")), end: .new(try Fixtures.node("node.up", 0, 96)), heightInches: -96),
                to: scene
            )
        }
        expectReason(.nonPositiveValue) {
            try Editor.addWall(
                spec("wall.flat", start: .existing(try id("node.sw")), end: .new(try Fixtures.node("node.up", 0, 96)), heightInches: 0),
                to: scene
            )
        }
        expectReason(.outOfRange) {
            try Editor.addWall(
                spec(
                    "wall.thin",
                    start: .existing(try id("node.sw")),
                    end: .new(try Fixtures.node("node.up", 0, 96)),
                    thickness: .exterior(inches: 0)
                ),
                to: scene
            )
        }
        // The new wall crosses the south wall at its midpoint without sharing a node.
        expectReason(.selfIntersectingWall) {
            try Editor.addWall(
                spec(
                    "wall.cross",
                    start: .new(try Fixtures.node("node.north", 72, -12)),
                    end: .new(try Fixtures.node("node.south", 72, 12))
                ),
                to: scene
            )
        }
    }

    // MARK: Determinism

    func testIdenticalEditSequencesEncodeToIdenticalBytes() throws {
        func run() throws -> Data {
            let door = try singleDoor("door.main", host: "wall.south", offset: 12, width: 36)
            let scene = try southWallScene(openings: [door])
            let split = try Editor.splitWall(
                id: id("wall.south"),
                atFraction: 0.5,
                newNodeID: id("node.mid"),
                newWallID: id("wall.south.east"),
                in: scene
            )
            let moved = try Editor.moveFloorNode(id: id("node.se"), to: Fixtures.point(150, 0), in: split)
            return try RoomArchitecturalSceneCodec.encode(moved)
        }
        XCTAssertEqual(try run(), try run())
    }

    func testEditsNeverCollapseThePlanToABoundingBox() throws {
        let scene = try lShapedScene()
        let split = try Editor.splitWall(
            id: id("wall.n4.n5"),
            atFraction: 0.5,
            newNodeID: id("node.mid"),
            newWallID: id("wall.n4.n5.b"),
            in: scene
        )
        XCTAssertEqual(split.walls.count, 7)
        XCTAssertEqual(split.floorNodes.count, 7)
        XCTAssertGreaterThan(split.walls.count, 4, "A bounding box would reduce the plan to four walls.")
        let distinctPositions = Set(split.floorNodes.map { "\($0.position.x),\($0.position.z)" })
        XCTAssertEqual(distinctPositions.count, split.floorNodes.count, "Every node keeps a distinct plan position.")
    }

    /// Twelve-foot by ten-foot L-shaped plan with a notch in the north-east corner.
    private func lShapedScene() throws -> RoomArchitecturalScene {
        try Fixtures.makeScene(
            floorNodes: [
                Fixtures.node("node.n0", 0, 0),
                Fixtures.node("node.n1", 144, 0),
                Fixtures.node("node.n2", 144, 60),
                Fixtures.node("node.n3", 96, 60),
                Fixtures.node("node.n4", 96, 120),
                Fixtures.node("node.n5", 0, 120),
            ],
            walls: [
                Fixtures.wall("wall.n0.n1", from: "node.n0", to: "node.n1"),
                Fixtures.wall("wall.n1.n2", from: "node.n1", to: "node.n2"),
                Fixtures.wall("wall.n2.n3", from: "node.n2", to: "node.n3"),
                Fixtures.wall("wall.n3.n4", from: "node.n3", to: "node.n4"),
                Fixtures.wall("wall.n4.n5", from: "node.n4", to: "node.n5"),
                Fixtures.wall("wall.n5.n0", from: "node.n5", to: "node.n0"),
            ]
        )
    }
}
