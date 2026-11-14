import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-027: 60 inch wheelchair turning spaces with exact tangency and positive-area intrusion controls.
final class RoomClearanceTurningSpaceTests: XCTestCase {
    typealias Support = RoomClearanceTestSupport

    private func turningID() throws -> RoomArchitecturalIdentifier {
        try Support.identifier("turning.space")
    }

    private func evaluate(_ scene: RoomArchitecturalScene, x: Double, z: Double) throws -> RoomClearanceResult {
        RoomClearanceValidator.evaluateTurningSpace(id: try turningID(), center: try Support.point(x, z), in: scene)
    }

    private func assertDiameter(_ measurement: RoomClearanceMeasurement?, file: StaticString = #filePath, line: UInt = #line) throws {
        XCTAssertEqual(measurement?.measuredMeters ?? -1, try Support.inches(60), accuracy: 1e-12, file: file, line: line)
        XCTAssertEqual(measurement?.requiredMeters ?? -1, RoomClearanceThresholds.turningSpaceDiameterMeters, accuracy: 1e-12, file: file, line: line)
        XCTAssertEqual(measurement?.polygons.count, 1, file: file, line: line)
    }

    // MARK: Pass and tangency

    func testFullyClearSixtyInchCircleInConsultationRoomPasses() throws {
        let consultation = try Support.fixture(.rxConsultation, name: "fixture.consult", x: 60, z: 60)
        let scene = try Support.room(fixtures: [consultation])

        let result = try evaluate(scene, x: 170, z: 60)
        guard let measurement = Support.assertEvaluated(result, color: .green, label: .pass) else {
            return
        }
        try assertDiameter(measurement)
        XCTAssertEqual(measurement.obstructionIDs, [])
        XCTAssertEqual(measurement.intrusions, [])
    }

    func testSixtyInchCircleInRestroomPassesUntilADoorSwingEntersIt() throws {
        // A 96 by 96 inch restroom. The circle centered at (48, 48) keeps 18 inches from each wall face.
        let clearRestroom = try Support.room(lengthInches: 96, depthInches: 96)
        guard let clear = Support.assertEvaluated(
            try evaluate(clearRestroom, x: 48, z: 48),
            color: .green,
            label: .pass
        ) else {
            return
        }
        try assertDiameter(clear)

        // A 36 inch south door swings into the restroom. Its leaf sweeps over the circle.
        let door = try Support.door("opening.restroom", host: "wall.south", offsetInches: 30)
        let blockedRestroom = try Support.room(lengthInches: 96, depthInches: 96, openings: [door])
        guard let blocked = Support.assertEvaluated(
            try evaluate(blockedRestroom, x: 48, z: 48),
            color: .red,
            label: .fail
        ) else {
            return
        }
        XCTAssertEqual(blocked.obstructionIDs, [try Support.obstruction(.swing, "opening.restroom")])
    }

    func testTangentCirclesWithZeroPositiveAreaPassOnEveryWall() throws {
        let scene = try Support.room()
        // Each center sits exactly 30 inches (the radius) from one interior wall face.
        let tangentCenters: [(x: Double, z: Double)] = [(33, 60), (120, 33), (120, 87), (207, 60)]
        for center in tangentCenters {
            let result = try evaluate(scene, x: center.x, z: center.z)
            guard let measurement = Support.assertEvaluated(result, color: .green, label: .pass) else {
                continue
            }
            XCTAssertEqual(measurement.intrusions, [], "tangent at \(center)")
            try assertDiameter(measurement)
        }
    }

    func testIntrusionAreaMatchesClosedFormsForStripsTangentEdgesAndLenses() throws {
        // Each expected value is a closed form for a unit disk at the origin, independent of the implementation.
        let unitDisk = RoomArchitecturalPlanPoint(x: 0, z: 0)
        let strip = [
            RoomArchitecturalPlanPoint(x: -2, z: -0.5),
            RoomArchitecturalPlanPoint(x: 2, z: -0.5),
            RoomArchitecturalPlanPoint(x: 2, z: 0.5),
            RoomArchitecturalPlanPoint(x: -2, z: 0.5)
        ]
        // |y| <= a through a unit disk has area 2(a sqrt(1 - a^2) + asin a). At a = 0.5 that is 1.9132230.
        let stripArea = 2 * (0.5 * (1 - 0.25).squareRoot() + asin(0.5))
        XCTAssertEqual(RoomClearanceGeometry.intrusionArea(of: strip, centeredAt: unitDisk, radius: 1), stripArea, accuracy: 1e-9)

        // A rectangle whose near edge is exactly tangent to the disk at (1, 0) has zero positive-area intrusion.
        let tangentRectangle = [
            RoomArchitecturalPlanPoint(x: 1, z: -0.5),
            RoomArchitecturalPlanPoint(x: 2, z: -0.5),
            RoomArchitecturalPlanPoint(x: 2, z: 0.5),
            RoomArchitecturalPlanPoint(x: 1, z: 0.5)
        ]
        XCTAssertEqual(RoomClearanceGeometry.intrusionArea(of: tangentRectangle, centeredAt: unitDisk, radius: 1), 0, accuracy: 1e-12)

        // A square that lies inside the disk is entirely intruded. A square that contains the disk gives pi.
        let insideSquare = [
            RoomArchitecturalPlanPoint(x: -0.5, z: -0.5),
            RoomArchitecturalPlanPoint(x: 0.5, z: -0.5),
            RoomArchitecturalPlanPoint(x: 0.5, z: 0.5),
            RoomArchitecturalPlanPoint(x: -0.5, z: 0.5)
        ]
        XCTAssertEqual(RoomClearanceGeometry.intrusionArea(of: insideSquare, centeredAt: unitDisk, radius: 1), 1, accuracy: 1e-12)
        let enclosingSquare = [
            RoomArchitecturalPlanPoint(x: -2, z: -2),
            RoomArchitecturalPlanPoint(x: 2, z: -2),
            RoomArchitecturalPlanPoint(x: 2, z: 2),
            RoomArchitecturalPlanPoint(x: -2, z: 2)
        ]
        XCTAssertEqual(RoomClearanceGeometry.intrusionArea(of: enclosingSquare, centeredAt: unitDisk, radius: 1), Double.pi, accuracy: 1e-9)

        // Two unit disks one radius apart overlap in 2 acos(1/2) - sqrt(3)/2.
        let lens = 2 * acos(0.5) - (3.0).squareRoot() / 2
        XCTAssertEqual(
            RoomClearanceGeometry.diskOverlapArea(unitDisk, 1, RoomArchitecturalPlanPoint(x: 1, z: 0), 1),
            lens,
            accuracy: 1e-9
        )
    }

    // MARK: Positive-area intrusion

    func testEpsilonIntrusionIntoWallFailsWithWallIdentity() throws {
        let scene = try Support.room()
        let result = try evaluate(scene, x: 32.999, z: 60)

        guard let measurement = Support.assertEvaluated(result, color: .red, label: .fail) else {
            return
        }
        let wall = try Support.obstruction(.wall, "wall.west")
        XCTAssertEqual(measurement.obstructionIDs, [wall])
        XCTAssertEqual(measurement.intrusions.map(\.obstructionID), [wall])
        XCTAssertGreaterThan(measurement.intrusions.first?.areaSquareMeters ?? 0, 0)
    }

    func testRectangularColumnTangencyPassesAndEpsilonIntrusionFails() throws {
        let tangent = try Support.rectangularColumn("column.tangent", centerX: 156, centerZ: 60, widthInches: 12, depthInches: 12)
        let tangentScene = try Support.room(columns: [tangent])
        let passed = try evaluate(tangentScene, x: 120, z: 60)
        XCTAssertNotNil(Support.assertEvaluated(passed, color: .green, label: .pass))

        let intruding = try Support.rectangularColumn("column.tangent", centerX: 155.999, centerZ: 60, widthInches: 12, depthInches: 12)
        let intrudingScene = try Support.room(columns: [intruding])
        let failed = try evaluate(intrudingScene, x: 120, z: 60)
        guard let measurement = Support.assertEvaluated(failed, color: .red, label: .fail) else {
            return
        }
        XCTAssertEqual(measurement.obstructionIDs, [try Support.obstruction(.column, "column.tangent")])
    }

    func testRoundColumnTangencyPassesAndIntrusionFails() throws {
        let tangent = try Support.roundColumn("column.round", centerX: 156, centerZ: 60, diameterInches: 12)
        XCTAssertNotNil(Support.assertEvaluated(
            try evaluate(try Support.room(columns: [tangent]), x: 120, z: 60),
            color: .green,
            label: .pass
        ))

        let intruding = try Support.roundColumn("column.round", centerX: 155, centerZ: 60, diameterInches: 12)
        let failed = try evaluate(try Support.room(columns: [intruding]), x: 120, z: 60)
        guard let measurement = Support.assertEvaluated(failed, color: .red, label: .fail) else {
            return
        }
        XCTAssertEqual(measurement.obstructionIDs, [try Support.obstruction(.column, "column.round")])
    }

    func testFixtureIntrusionFailsWithFixtureIdentity() throws {
        let consultation = try Support.fixture(.rxConsultation, name: "fixture.consult", x: 150, z: 60)
        let scene = try Support.room(fixtures: [consultation])

        let result = try evaluate(scene, x: 120, z: 60)
        guard let measurement = Support.assertEvaluated(result, color: .red, label: .fail) else {
            return
        }
        XCTAssertEqual(measurement.obstructionIDs, [try Support.obstruction(.fixture, "fixture.consult")])
    }

    func testDoorSwingIntrusionFailsWithSwingIdentity() throws {
        // A 36 inch south door centered at x = 120. Its leaf sweeps north into the room over the circle.
        let door = try Support.door("opening.south", host: "wall.south", offsetInches: 102)
        let scene = try Support.room(openings: [door])

        let result = try evaluate(scene, x: 120, z: 60)
        guard let measurement = Support.assertEvaluated(result, color: .red, label: .fail) else {
            return
        }
        XCTAssertEqual(measurement.obstructionIDs, [try Support.obstruction(.swing, "opening.south")])
    }

    func testLShapedCounterReturnLegIntrudesWhileStraightCounterDoesNot() throws {
        // The L-shaped return leg reaches x = 144 to 168 inches and z = 37 to 85 inches. The circle reaches
        // x = 150 inches and z = 45 inches, so only the return leg intrudes.
        let lShaped = try Support.fixture(
            .rxCounter,
            name: "fixture.counter.l",
            x: 120,
            z: 25,
            variant: try Support.rxCounterVariant(shape: .lShaped, returnInches: 48)
        )
        let lScene = try Support.room(fixtures: [lShaped])
        let intruded = try evaluate(lScene, x: 120, z: 75)
        guard let measurement = Support.assertEvaluated(intruded, color: .red, label: .fail) else {
            return
        }
        XCTAssertEqual(measurement.obstructionIDs, [try Support.obstruction(.fixture, "fixture.counter.l")])

        let straight = try Support.fixture(.rxCounter, name: "fixture.counter.l", x: 120, z: 25)
        let straightScene = try Support.room(fixtures: [straight])
        XCTAssertNotNil(Support.assertEvaluated(
            try evaluate(straightScene, x: 120, z: 75),
            color: .green,
            label: .pass
        ))
    }

    // MARK: Incomplete geometry

    func testCircleOutsideTheRoomOrPartlyOutsideIsNotEvaluated() throws {
        let scene = try Support.room()
        Support.assertNotEvaluated(try evaluate(scene, x: -20, z: 60), .circleOutsideRoomBoundary)

        let floorOnly = try Support.room(includeWalls: false)
        Support.assertNotEvaluated(try evaluate(floorOnly, x: 20, z: 60), .circleOutsideRoomBoundary)
    }

    func testIncompleteTurningInputsAreNotEvaluated() throws {
        let noFloor = try Support.room(includeFloor: false)
        Support.assertNotEvaluated(try evaluate(noFloor, x: 120, z: 60), .missingRoomBoundary)

        let scene = try Support.room()
        let nan = RoomClearanceValidator.evaluateTurningSpace(
            id: try turningID(),
            center: RoomArchitecturalPlanPoint(x: .nan, z: 0),
            in: scene
        )
        Support.assertNotEvaluated(nan, .degenerateRoute)
    }

    // MARK: Accessible Rx counter

    func testAccessibleCounterCircleIsCenteredOnSectionAndTangentToCustomerFace() throws {
        // The counter at (120, 90) inches has its customer face at z = 78 inches. The section center is
        // at (90, 48) inches, so the circle is tangent to that face.
        let counter = try Support.fixture(.rxCounter, name: "fixture.counter", x: 120, z: 90)
        let scene = try Support.room(fixtures: [counter])

        let result = RoomClearanceValidator.evaluateAccessibleCounterTurningSpace(
            fixtureID: try Support.identifier("fixture.counter"),
            in: scene
        )
        guard let measurement = Support.assertEvaluated(result, color: .green, label: .pass) else {
            return
        }
        try assertDiameter(measurement)
        let polygon = measurement.polygons.first ?? []
        let centroidX = polygon.reduce(0.0) { $0 + $1.x } / Double(polygon.count)
        let centroidZ = polygon.reduce(0.0) { $0 + $1.z } / Double(polygon.count)
        XCTAssertEqual(centroidX, try Support.inches(90), accuracy: 1e-9)
        XCTAssertEqual(centroidZ, try Support.inches(48), accuracy: 1e-9)
    }

    func testFixtureInTheCounterApproachFailsWithFixtureIdentity() throws {
        let counter = try Support.fixture(.rxCounter, name: "fixture.counter", x: 120, z: 90)
        let seating = try Support.fixture(.waitingSeating, name: "fixture.seating", x: 90, z: 48)
        let scene = try Support.room(fixtures: [counter, seating])

        let result = RoomClearanceValidator.evaluateAccessibleCounterTurningSpace(
            fixtureID: try Support.identifier("fixture.counter"),
            in: scene
        )
        guard let measurement = Support.assertEvaluated(result, color: .red, label: .fail) else {
            return
        }
        XCTAssertTrue(measurement.obstructionIDs.contains(try Support.obstruction(.fixture, "fixture.seating")))
    }

    func testAccessibleCounterCheckRejectsOtherFixtures() throws {
        let seating = try Support.fixture(.waitingSeating, name: "fixture.seating", x: 90, z: 48)
        let scene = try Support.room(fixtures: [seating])

        let result = RoomClearanceValidator.evaluateAccessibleCounterTurningSpace(
            fixtureID: try Support.identifier("fixture.seating"),
            in: scene
        )
        Support.assertNotEvaluated(result, .unsupportedSubject)
    }

    // MARK: Door sweep caps

    func testTurningCircleOverSagittaCapOfDoorSweepFailsWithSwingIdentity() throws {
        // The 60 inch circle reaches the 1 m leaf only in the cap between the chord and the true arc.
        let door = try Support.door("opening.south", host: "wall.south", offsetInches: 90, widthInches: Support.inchesFromMeters(1))
        let scene = try Support.room(openings: [door])
        let leaf = try Support.firstLeaf(scene, opening: "opening.south")
        let cap = Support.ChordMidpoint(leaf: leaf)
        let radius = RoomClearanceThresholds.turningSpaceDiameterMeters / 2
        let center = cap.point(from: leaf.hinge, at: cap.capFaceDepthMeters + radius)

        let result = RoomClearanceValidator.evaluateTurningSpace(
            id: try turningID(),
            center: try Support.point(Support.inchesFromMeters(center.x), Support.inchesFromMeters(center.z)),
            in: scene
        )
        guard let measurement = Support.assertEvaluated(result, color: .red, label: .fail) else {
            return
        }
        XCTAssertEqual(measurement.obstructionIDs, [try Support.obstruction(.swing, "opening.south")])
        XCTAssertEqual(
            measurement.intrusions.first?.areaSquareMeters ?? -1,
            RoomClearanceGeometry.diskOverlapArea(leaf.hinge, leaf.radius, center, radius),
            accuracy: 1e-12
        )
    }

    func testTurningCircleTangentToDoorSweepPassesWithZeroArea() throws {
        // The circle touches the 1 m arc at one point. Its exact positive-area intrusion is zero.
        let door = try Support.door("opening.south", host: "wall.south", offsetInches: 90, widthInches: Support.inchesFromMeters(1))
        let scene = try Support.room(openings: [door])
        let leaf = try Support.firstLeaf(scene, opening: "opening.south")
        let cap = Support.ChordMidpoint(leaf: leaf)
        let radius = RoomClearanceThresholds.turningSpaceDiameterMeters / 2
        let center = cap.point(from: leaf.hinge, at: leaf.radius + radius)

        let result = RoomClearanceValidator.evaluateTurningSpace(
            id: try turningID(),
            center: try Support.point(Support.inchesFromMeters(center.x), Support.inchesFromMeters(center.z)),
            in: scene
        )
        guard let measurement = Support.assertEvaluated(result, color: .green, label: .pass) else {
            return
        }
        XCTAssertEqual(measurement.intrusions, [])
    }
}
