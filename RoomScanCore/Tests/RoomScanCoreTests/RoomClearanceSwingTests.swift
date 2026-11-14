import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-029: 90 degree door, safe, and refrigerator sweeps against obstructions and opposing swings.
final class RoomClearanceSwingTests: XCTestCase {
    typealias Support = RoomClearanceTestSupport

    private func southDoorID() throws -> RoomArchitecturalIdentifier {
        try Support.identifier("opening.south")
    }

    // MARK: Wall doors

    func testClearLeftHandDoorSweepPassesWithItsLeafWitness() throws {
        let door = try Support.door("opening.south", host: "wall.south", offsetInches: 102)
        let scene = try Support.room(openings: [door])

        let result = RoomClearanceValidator.evaluateSwing(.wallOpening(try southDoorID()), in: scene)
        guard let measurement = Support.assertEvaluated(result, color: .green, label: .pass) else {
            return
        }
        try Support.assertMeters(measurement.measuredMeters, inches: 36)
        XCTAssertEqual(measurement.segments.count, 1)
        XCTAssertEqual(measurement.polygons.count, 1)
        XCTAssertEqual(measurement.obstructionIDs, [])
        XCTAssertEqual(measurement.intrusions, [])
    }

    func testSwingSideChangeFlipsTheCollisionDeterministically() throws {
        // The door spans x = 12 to 48 inches. Its left-hand hinge is at x = 48 and sweeps over a column at
        // (42, 88) inches. The right-hand hinge at x = 12 sweeps a region that misses the same column.
        let column = try Support.rectangularColumn("column.hinge", centerX: 42, centerZ: 88, widthInches: 4, depthInches: 4)
        let leftHand = try Support.door("opening.south", host: "wall.south", offsetInches: 192, side: .leftHand)
        let rightHand = try Support.door("opening.south", host: "wall.south", offsetInches: 192, side: .rightHand)

        let leftScene = try Support.room(openings: [leftHand], columns: [column])
        let collided = RoomClearanceValidator.evaluateSwing(.wallOpening(try southDoorID()), in: leftScene)
        guard let measurement = Support.assertEvaluated(collided, color: .red, label: .fail) else {
            return
        }
        XCTAssertEqual(measurement.obstructionIDs, [try Support.obstruction(.column, "column.hinge")])
        XCTAssertEqual(measurement.intrusions.map(\.obstructionID), [try Support.obstruction(.column, "column.hinge")])
        XCTAssertEqual(
            collided,
            RoomClearanceValidator.evaluateSwing(.wallOpening(try southDoorID()), in: leftScene),
            "the same scene gives the same result"
        )

        let rightScene = try Support.room(openings: [rightHand], columns: [column])
        XCTAssertNotNil(Support.assertEvaluated(
            RoomClearanceValidator.evaluateSwing(.wallOpening(try southDoorID()), in: rightScene),
            color: .green,
            label: .pass
        ))
    }

    func testSwingIntoFixtureReportsFixtureIdentity() throws {
        let door = try Support.door("opening.south", host: "wall.south", offsetInches: 192)
        let seating = try Support.fixture(.waitingSeating, name: "fixture.seat", x: 30, z: 100)
        let scene = try Support.room(openings: [door], fixtures: [seating])

        let result = RoomClearanceValidator.evaluateSwing(.wallOpening(try southDoorID()), in: scene)
        guard let measurement = Support.assertEvaluated(result, color: .red, label: .fail) else {
            return
        }
        XCTAssertEqual(measurement.obstructionIDs, [try Support.obstruction(.fixture, "fixture.seat")])
    }

    func testDoubleDoorSweepsEachLeafAndReportsTheColumnItHits() throws {
        // A 48 inch double door at x = 96 to 144 inches. Each leaf is 24 inches, and both sweep into the room.
        let door = try Support.doubleDoor("opening.south", host: "wall.south", offsetInches: 96)
        let clear = try Support.room(openings: [door])
        let clearResult = RoomClearanceValidator.evaluateSwing(.wallOpening(try southDoorID()), in: clear)
        guard let measurement = Support.assertEvaluated(clearResult, color: .green, label: .pass) else {
            return
        }
        try Support.assertMeters(measurement.measuredMeters, inches: 24)
        XCTAssertEqual(measurement.segments.count, 2)
        XCTAssertEqual(measurement.polygons.count, 2)

        // The column sits wholly inside the sweep of the leaf hinged at x = 96 inches.
        let column = try Support.rectangularColumn("column.double", centerX: 108, centerZ: 108, widthInches: 4, depthInches: 4)
        let blocked = try Support.room(openings: [door], columns: [column])
        let blockedResult = RoomClearanceValidator.evaluateSwing(.wallOpening(try southDoorID()), in: blocked)
        guard let collision = Support.assertEvaluated(blockedResult, color: .red, label: .fail) else {
            return
        }
        XCTAssertEqual(collision.obstructionIDs, [try Support.obstruction(.column, "column.double")])
    }

    func testOutOfRoomDoorSweepsOutsideTheRoomAndIgnoresInteriorColumns() throws {
        let door = try Support.door("opening.south", host: "wall.south", offsetInches: 102, direction: .outOfRoom)
        let column = try Support.rectangularColumn("column.interior", centerX: 120, centerZ: 90, widthInches: 12, depthInches: 12)
        let scene = try Support.room(openings: [door], columns: [column])

        let result = RoomClearanceValidator.evaluateSwing(.wallOpening(try southDoorID()), in: scene)
        guard let measurement = Support.assertEvaluated(result, color: .green, label: .pass) else {
            return
        }
        // The leaf ends past the south wall centerline, so its open end lies outside the room.
        XCTAssertGreaterThan(measurement.segments.first?.end.z ?? 0, try Support.inches(120))
    }

    func testOpposingDoorsReportEachOtherAsSwingObstructions() throws {
        // The room is 60 inches deep. Both 36 inch doors are at x = 12 to 48 inches and swing into the room,
        // so their quarter discs overlap in the middle of the room.
        let north = try Support.door("opening.north", host: "wall.north", offsetInches: 12)
        let south = try Support.door("opening.south", host: "wall.south", offsetInches: 192)
        let scene = try Support.room(depthInches: 60, openings: [north, south])

        let northResult = RoomClearanceValidator.evaluateSwing(.wallOpening(try Support.identifier("opening.north")), in: scene)
        guard let northMeasurement = Support.assertEvaluated(northResult, color: .red, label: .fail) else {
            return
        }
        XCTAssertTrue(northMeasurement.obstructionIDs.contains(try Support.obstruction(.swing, "opening.south")))

        let southResult = RoomClearanceValidator.evaluateSwing(.wallOpening(try southDoorID()), in: scene)
        guard let southMeasurement = Support.assertEvaluated(southResult, color: .red, label: .fail) else {
            return
        }
        XCTAssertTrue(southMeasurement.obstructionIDs.contains(try Support.obstruction(.swing, "opening.north")))
        XCTAssertGreaterThan(southMeasurement.intrusions.first?.areaSquareMeters ?? 0, 0)
    }

    func testDoorInInteriorPartitionHasNoSingleRoomSide() throws {
        let door = try Support.door("opening.partition", host: "wall.partition", offsetInches: 102)
        let scene = try Support.room(partitionZInches: 60, openings: [door])

        let result = RoomClearanceValidator.evaluateSwing(.wallOpening(try Support.identifier("opening.partition")), in: scene)
        Support.assertNotEvaluated(result, .unknownRoomSide)
    }

    func testNonSwingingOpeningsAreNotEvaluated() throws {
        let glass = try Support.storefront("opening.glass", host: "wall.north", offsetInches: 12)
        let portal = try RoomArchitecturalSceneFixtures.opening(
            "opening.portal",
            host: "wall.north",
            offsetInches: 102,
            widthInches: 36,
            kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: try Support.inches(3.5)))
        )
        let scene = try Support.room(openings: [glass, portal])

        Support.assertNotEvaluated(
            RoomClearanceValidator.evaluateSwing(.wallOpening(try Support.identifier("opening.glass")), in: scene),
            .notSwingingSubject
        )
        Support.assertNotEvaluated(
            RoomClearanceValidator.evaluateSwing(.wallOpening(try Support.identifier("opening.portal")), in: scene),
            .notSwingingSubject
        )
    }

    func testMissingSwingSubjectIsUnsupported() throws {
        let scene = try Support.room()
        Support.assertNotEvaluated(
            RoomClearanceValidator.evaluateSwing(.wallOpening(try Support.identifier("opening.absent")), in: scene),
            .unsupportedSubject
        )
        Support.assertNotEvaluated(
            RoomClearanceValidator.evaluateSwing(.fixture(try Support.identifier("fixture.absent")), in: scene),
            .unsupportedSubject
        )
    }

    func testMismatchedWallDoorParametersAreNotEvaluatedWhenTheScenePreservesThem() throws {
        // A single door with a double-leaf side, a double door with a single-leaf side, and a 45 degree arc.
        let mismatched: [(String, RoomWallOpening)] = [
            ("single with doubleLeaf", try Support.door("opening.bad", host: "wall.south", offsetInches: 102, side: .doubleLeaf)),
            ("double with leftHand", try Support.doubleDoor("opening.bad", host: "wall.south", offsetInches: 96)
                .withSide(.leftHand)),
            ("45 degree arc", try Support.door("opening.bad", host: "wall.south", offsetInches: 102, arcDegrees: 45))
        ]
        let reasons: [RoomClearanceDiagnosticReason] = [.unsupportedSwingParameters, .unsupportedSwingParameters, .unsupportedSwingArc]
        for (index, entry) in mismatched.enumerated() {
            guard let scene = try? Support.room(openings: [entry.1]) else {
                // The scene itself rejects the parameters before evaluation, which is also a typed refusal.
                continue
            }
            let result = RoomClearanceValidator.evaluateSwing(.wallOpening(try Support.identifier("opening.bad")), in: scene)
            Support.assertNotEvaluated(result, reasons[index])
            XCTAssertNil(result.color, entry.0)
        }
    }

    // MARK: Fixture doors

    func testSafeDoorSweepsToItsFrontAndCollidesWithAColumn() throws {
        // The safe is centered at (120, 60) inches with its front at z = 48 inches. A left-hand 24 inch leaf
        // hinges at x = 108 inches and sweeps over the front, which runs from x = 108 to 132 inches.
        let swing = RoomDoorSwing(side: .leftHand, direction: .intoRoom, arcDegrees: 90)
        let safe = try Support.fixture(.rxSafe, name: "fixture.safe", x: 120, z: 60, swing: swing)
        let clear = try Support.room(fixtures: [safe])

        let clearResult = RoomClearanceValidator.evaluateSwing(.fixture(try Support.identifier("fixture.safe")), in: clear)
        guard let measurement = Support.assertEvaluated(clearResult, color: .green, label: .pass) else {
            return
        }
        try Support.assertMeters(measurement.measuredMeters, inches: 24)

        let column = try Support.rectangularColumn("column.safe", centerX: 120, centerZ: 36, widthInches: 4, depthInches: 4)
        let blocked = try Support.room(columns: [column], fixtures: [safe])
        let blockedResult = RoomClearanceValidator.evaluateSwing(.fixture(try Support.identifier("fixture.safe")), in: blocked)
        guard let collision = Support.assertEvaluated(blockedResult, color: .red, label: .fail) else {
            return
        }
        XCTAssertEqual(collision.obstructionIDs, [try Support.obstruction(.column, "column.safe")])
    }

    func testRefrigeratorDoubleDoorSweepsTwoLeavesToItsFront() throws {
        let variant = try RoomPharmacyFixtureTestSupport.variant(.rxRefrigerator, options: ["doorCount": .count(2)])
        let swing = RoomDoorSwing(side: .doubleLeaf, direction: .intoRoom, arcDegrees: 90)
        let refrigerator = try Support.fixture(.rxRefrigerator, name: "fixture.fridge", x: 120, z: 60, variant: variant, swing: swing)
        let scene = try Support.room(fixtures: [refrigerator])

        let result = RoomClearanceValidator.evaluateSwing(.fixture(try Support.identifier("fixture.fridge")), in: scene)
        guard let measurement = Support.assertEvaluated(result, color: .green, label: .pass) else {
            return
        }
        XCTAssertEqual(measurement.segments.count, 2)
        XCTAssertEqual(measurement.polygons.count, 2)
    }

    func testMalformedFixtureSwingsAreNotEvaluated() throws {
        let left = RoomDoorSwing(side: .leftHand, direction: .intoRoom, arcDegrees: 90)

        let missing = try Support.room(fixtures: [try Support.fixture(.rxSafe, name: "fixture.safe", x: 120, z: 60)])
        Support.assertNotEvaluated(
            RoomClearanceValidator.evaluateSwing(.fixture(try Support.identifier("fixture.safe")), in: missing),
            .missingSwingParameters
        )

        let arc = try Support.room(fixtures: [try Support.fixture(
            .rxSafe, name: "fixture.safe", x: 120, z: 60,
            swing: RoomDoorSwing(side: .leftHand, direction: .intoRoom, arcDegrees: 45)
        )])
        Support.assertNotEvaluated(
            RoomClearanceValidator.evaluateSwing(.fixture(try Support.identifier("fixture.safe")), in: arc),
            .unsupportedSwingArc
        )

        let sideMismatch = try Support.room(fixtures: [try Support.fixture(
            .rxSafe, name: "fixture.safe", x: 120, z: 60,
            swing: RoomDoorSwing(side: .doubleLeaf, direction: .intoRoom, arcDegrees: 90)
        )])
        Support.assertNotEvaluated(
            RoomClearanceValidator.evaluateSwing(.fixture(try Support.identifier("fixture.safe")), in: sideMismatch),
            .unsupportedSwingParameters
        )

        let outward = try Support.room(fixtures: [try Support.fixture(
            .rxSafe, name: "fixture.safe", x: 120, z: 60,
            swing: RoomDoorSwing(side: .leftHand, direction: .outOfRoom, arcDegrees: 90)
        )])
        Support.assertNotEvaluated(
            RoomClearanceValidator.evaluateSwing(.fixture(try Support.identifier("fixture.safe")), in: outward),
            .unsupportedSwingDirection
        )

        let twoDoorsOneLeaf = try Support.room(fixtures: [try Support.fixture(
            .rxRefrigerator, name: "fixture.fridge", x: 120, z: 60,
            variant: try RoomPharmacyFixtureTestSupport.variant(.rxRefrigerator, options: ["doorCount": .count(2)]),
            swing: left
        )])
        Support.assertNotEvaluated(
            RoomClearanceValidator.evaluateSwing(.fixture(try Support.identifier("fixture.fridge")), in: twoDoorsOneLeaf),
            .unsupportedSwingParameters
        )

        let counter = try Support.room(fixtures: [try Support.fixture(.counterPOS, name: "fixture.pos", x: 120, z: 60, swing: left)])
        Support.assertNotEvaluated(
            RoomClearanceValidator.evaluateSwing(.fixture(try Support.identifier("fixture.pos")), in: counter),
            .notSwingingSubject
        )
    }

    func testNonFiniteSwingArcIsRejectedAtConstruction() throws {
        let nan = RoomDoorSwing(side: .leftHand, direction: .intoRoom, arcDegrees: .nan)
        XCTAssertThrowsError(try Support.fixture(.rxSafe, name: "fixture.safe", x: 120, z: 60, swing: nan))
    }

    // MARK: Persistence and ordering

    func testFixtureSwingIsOmittedWhenAbsentAndRoundTripsWhenDeclared() throws {
        let plain = try Support.fixture(.rxSafe, name: "fixture.safe", x: 0, z: 0)
        let plainJSON = try JSONSerialization.jsonObject(with: RoomPharmacyFixtureTestSupport.encodeJSON(plain)) as? [String: Any]
        XCTAssertNil(plainJSON?["swing"], "an absent swing is not written, so existing bytes do not change")

        let swing = RoomDoorSwing(side: .rightHand, direction: .intoRoom, arcDegrees: 90)
        let declared = try Support.fixture(.rxSafe, name: "fixture.safe", x: 0, z: 0, swing: swing)
        let data = try RoomPharmacyFixtureTestSupport.encodeJSON(declared)
        let decoded = try JSONDecoder().decode(RoomPlacedFixture.self, from: data)
        XCTAssertEqual(decoded.swing, swing)
        XCTAssertEqual(decoded, declared)
    }

    func testEvaluateSwingsReturnsWallDoorsThenFixturesInIdentityOrder() throws {
        let north = try Support.door("opening.a", host: "wall.north", offsetInches: 12)
        let south = try Support.door("opening.b", host: "wall.south", offsetInches: 192)
        let safe = try Support.fixture(
            .rxSafe,
            name: "fixture.safe",
            x: 200,
            z: 60,
            swing: RoomDoorSwing(side: .leftHand, direction: .intoRoom, arcDegrees: 90)
        )
        let scene = try Support.room(openings: [south, north], fixtures: [safe])

        let results = RoomClearanceValidator.evaluateSwings(in: scene)
        XCTAssertEqual(results.map(\.subject), [
            .swing(.wallOpening(try Support.identifier("opening.a"))),
            .swing(.wallOpening(try Support.identifier("opening.b"))),
            .swing(.fixture(try Support.identifier("fixture.safe")))
        ])
        XCTAssertTrue(results.allSatisfy { $0.color == .green })
    }

    // MARK: Sagitta caps of the swept arc

    /// A 1 m leaf hinged at x = 150 inches on the south wall. Its arc is the true circle, not the chord polygon.
    private func oneMeterSouthDoor() throws -> RoomWallOpening {
        try Support.door("opening.south", host: "wall.south", offsetInches: 90, widthInches: Support.inchesFromMeters(1))
    }

    func testRectangularColumnInSagittaCapFailsWithItsIdentity() throws {
        // The column face lies between the 256-segment chord and the true arc. The inscribed polygon misses the
        // column, so only the exact quarter disc can report it.
        let door = try oneMeterSouthDoor()
        let leaf = try Support.firstLeaf(try Support.room(openings: [door]), opening: "opening.south")
        let cap = Support.ChordMidpoint(leaf: leaf)
        let center = cap.point(from: leaf.hinge, at: cap.capFaceDepthMeters + 0.05)
        let column = try Support.rectangularColumn(
            "column.cap",
            centerX: Support.inchesFromMeters(center.x),
            centerZ: Support.inchesFromMeters(center.z),
            widthInches: Support.inchesFromMeters(0.2),
            depthInches: Support.inchesFromMeters(0.1),
            rotationDegrees: cap.rectangleRotationDegrees
        )
        let scene = try Support.room(openings: [door], columns: [column])

        let result = RoomClearanceValidator.evaluateSwing(.wallOpening(try southDoorID()), in: scene)
        guard let measurement = Support.assertEvaluated(result, color: .red, label: .fail) else {
            return
        }
        let columnID = try Support.obstruction(.column, "column.cap")
        XCTAssertEqual(measurement.obstructionIDs, [columnID])
        XCTAssertEqual(measurement.intrusions.map(\.obstructionID), [columnID])
        // The column covers the whole cap beyond its face, which is the circular segment of the 1 m arc.
        XCTAssertEqual(
            measurement.intrusions.first?.areaSquareMeters ?? -1,
            Support.circularSegmentArea(radius: leaf.radius, depth: cap.capFaceDepthMeters),
            accuracy: 1e-12
        )
    }

    func testRoundColumnInSagittaCapFailsWithItsIdentity() throws {
        // A 0.1 m radius column whose nearest point lies between the chord and the true arc.
        let door = try oneMeterSouthDoor()
        let leaf = try Support.firstLeaf(try Support.room(openings: [door]), opening: "opening.south")
        let cap = Support.ChordMidpoint(leaf: leaf)
        let columnRadius = 0.1
        let center = cap.point(from: leaf.hinge, at: cap.capFaceDepthMeters + columnRadius)
        let column = try Support.roundColumn(
            "column.round",
            centerX: Support.inchesFromMeters(center.x),
            centerZ: Support.inchesFromMeters(center.z),
            diameterInches: Support.inchesFromMeters(2 * columnRadius)
        )
        let scene = try Support.room(openings: [door], columns: [column])

        let result = RoomClearanceValidator.evaluateSwing(.wallOpening(try southDoorID()), in: scene)
        guard let measurement = Support.assertEvaluated(result, color: .red, label: .fail) else {
            return
        }
        let columnID = try Support.obstruction(.column, "column.round")
        XCTAssertEqual(measurement.obstructionIDs, [columnID])
        XCTAssertEqual(measurement.intrusions.map(\.obstructionID), [columnID])
        // The disk lies beyond the chord, so its overlap with the sweep is the lens of the two disks.
        XCTAssertEqual(
            measurement.intrusions.first?.areaSquareMeters ?? -1,
            RoomClearanceGeometry.diskOverlapArea(leaf.hinge, leaf.radius, center, columnRadius),
            accuracy: 1e-12
        )
    }

    func testOpposingSweepInSagittaCapFailsWithBothIdentities() throws {
        // The two 1 m leaves are 2 m minus 1 micrometer apart. Their hinges lie on the midpoint ray of
        // chord 127, so the lens where the discs overlap lies beyond both inscribed chords.
        let delta = 1e-6
        let radius = 1.0
        let step = (Double.pi / 2) / Double(RoomClearanceGeometry.arcSegments)
        let angle = 127.5 * step
        let separation = 2 * radius - delta
        let southHingeInches = 200.0 - 90.0
        let northHingeInches = southHingeInches - Support.inchesFromMeters(separation) * cos(angle)
        let roomDepthInches = Support.inchesFromMeters(separation * sin(angle))
        let widthInches = Support.inchesFromMeters(radius)
        let south = try Support.door("opening.south", host: "wall.south", offsetInches: 90, widthInches: widthInches)
        let north = try Support.door("opening.north", host: "wall.north", offsetInches: northHingeInches, widthInches: widthInches)
        let scene = try Support.room(lengthInches: 200, depthInches: roomDepthInches, openings: [south, north])

        let southLeaf = try Support.firstLeaf(scene, opening: "opening.south")
        let northLeaf = try Support.firstLeaf(scene, opening: "opening.north")
        XCTAssertEqual(RoomClearanceGeometry.distance(southLeaf.hinge, northLeaf.hinge), separation, accuracy: 1e-12)
        let overlap = RoomClearanceGeometry.diskOverlapArea(southLeaf.hinge, radius, northLeaf.hinge, radius)
        XCTAssertGreaterThan(overlap, 1e-9)

        let southResult = RoomClearanceValidator.evaluateSwing(.wallOpening(try southDoorID()), in: scene)
        guard let southMeasurement = Support.assertEvaluated(southResult, color: .red, label: .fail) else {
            return
        }
        XCTAssertEqual(southMeasurement.obstructionIDs, [try Support.obstruction(.swing, "opening.north")])
        XCTAssertEqual(southMeasurement.intrusions.first?.areaSquareMeters ?? -1, overlap, accuracy: 1e-12)

        let northResult = RoomClearanceValidator.evaluateSwing(.wallOpening(try Support.identifier("opening.north")), in: scene)
        guard let northMeasurement = Support.assertEvaluated(northResult, color: .red, label: .fail) else {
            return
        }
        XCTAssertEqual(northMeasurement.obstructionIDs, [try Support.obstruction(.swing, "opening.south")])
        XCTAssertEqual(northMeasurement.intrusions.first?.areaSquareMeters ?? -1, overlap, accuracy: 1e-12)
    }

    func testSweptSectorAreasMatchClosedForms() throws {
        // A unit quarter disc at the origin, closed along +x and open along +z. Each expected value is a closed form.
        let quarter = RoomClearanceGeometry.SweptSector(
            hinge: RoomArchitecturalPlanPoint(x: 0, z: 0),
            closed: RoomArchitecturalPlanPoint(x: 1, z: 0),
            open: RoomArchitecturalPlanPoint(x: 0, z: 1),
            radius: 1
        )
        let quarterArea = Double.pi / 4

        // A disk that contains the whole quarter disc leaves the quarter disc unchanged.
        XCTAssertEqual(
            RoomClearanceGeometry.intrusionArea(of: quarter, centeredAt: RoomArchitecturalPlanPoint(x: 0, z: 0), radius: 2),
            quarterArea,
            accuracy: 1e-12
        )
        // A square that contains the quarter disc, with the hinge at its corner.
        let square = [
            RoomArchitecturalPlanPoint(x: 0, z: 0),
            RoomArchitecturalPlanPoint(x: 2, z: 0),
            RoomArchitecturalPlanPoint(x: 2, z: 2),
            RoomArchitecturalPlanPoint(x: 0, z: 2)
        ]
        XCTAssertEqual(RoomClearanceGeometry.intrusionArea(of: square, in: quarter), quarterArea, accuracy: 1e-12)
        // A sector overlapping itself is itself.
        XCTAssertEqual(RoomClearanceGeometry.overlapArea(quarter, quarter), quarterArea, accuracy: 1e-12)
        // A unit disk centered at (1, 0) meets the quarter in half of its lens, which is pi/3 - sqrt(3)/4.
        XCTAssertEqual(
            RoomClearanceGeometry.intrusionArea(of: quarter, centeredAt: RoomArchitecturalPlanPoint(x: 1, z: 0), radius: 1),
            Double.pi / 3 - 3.0.squareRoot() / 4,
            accuracy: 1e-12
        )
        // A disk wholly outside the sector, on the far side of its arc, has no overlap.
        XCTAssertEqual(
            RoomClearanceGeometry.intrusionArea(of: quarter, centeredAt: RoomArchitecturalPlanPoint(x: -3, z: -3), radius: 1),
            0,
            accuracy: 1e-12
        )
    }

    func testSagittaCapControlsPassWhenTheFaceIsTangentOrOutsideTheArc() throws {
        // A face exactly at the radius touches the arc at one point, so its positive area is zero.
        // A face beyond the radius never enters the sweep.
        let door = try oneMeterSouthDoor()
        let leaf = try Support.firstLeaf(try Support.room(openings: [door]), opening: "opening.south")
        let cap = Support.ChordMidpoint(leaf: leaf)
        for depth in [leaf.radius, leaf.radius + 0.01] {
            let center = cap.point(from: leaf.hinge, at: depth + 0.05)
            let column = try Support.rectangularColumn(
                "column.control",
                centerX: Support.inchesFromMeters(center.x),
                centerZ: Support.inchesFromMeters(center.z),
                widthInches: Support.inchesFromMeters(0.2),
                depthInches: Support.inchesFromMeters(0.1),
                rotationDegrees: cap.rectangleRotationDegrees
            )
            let scene = try Support.room(openings: [door], columns: [column])
            let result = RoomClearanceValidator.evaluateSwing(.wallOpening(try southDoorID()), in: scene)
            guard let measurement = Support.assertEvaluated(result, color: .green, label: .pass) else {
                continue
            }
            XCTAssertEqual(measurement.intrusions, [], "column face at \(depth) meters")
        }
    }
}

private extension RoomWallOpening {
    /// The same opening with its door side replaced. Used to build a double door with a single-leaf side.
    func withSide(_ side: RoomDoorSwingSide) throws -> RoomWallOpening {
        guard case let .doubleSwingDoor(specification) = kind else {
            throw RoomClearanceTestError.notDoubleDoor
        }
        let swing = RoomDoorSwing(side: side, direction: specification.swing.direction, arcDegrees: specification.swing.arcDegrees)
        return RoomWallOpening(
            id: id,
            hostWallID: hostWallID,
            startOffsetMeters: startOffsetMeters,
            widthMeters: widthMeters,
            sillHeightMeters: sillHeightMeters,
            headHeightMeters: headHeightMeters,
            ledgeDepthMeters: ledgeDepthMeters,
            kind: .doubleSwingDoor(RoomDoorSpecification(frame: specification.frame, swing: swing))
        )
    }
}

private enum RoomClearanceTestError: Error {
    case notDoubleDoor
}
