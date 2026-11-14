import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-025 and VAL-CORE-026: public route bands, obstruction identities, and not-evaluated states.
final class RoomClearanceRouteTests: XCTestCase {
    typealias Support = RoomClearanceTestSupport

    private func routeID() throws -> RoomArchitecturalIdentifier {
        try Support.identifier("route.main")
    }

    /// A 240 by 120 inch room with a north column that leaves exactly `gapMeters` between its south
    /// face and the south wall, measured in canonical meters. The route runs east to west through that gap.
    /// Its endpoints are crossing stations, and a crosscut through an endpoint 9 inches from a wall face
    /// measures about 41.25 inches in the corner. The endpoints sit 57 inches from the side walls, so the
    /// column gap is the minimum for every gap in these bands.
    private func gapRoom(meters gapMeters: Double) throws -> (RoomArchitecturalScene, [RoomArchitecturalPlanPoint]) {
        let gap = try Support.exactSouthGap(gapMeters: gapMeters)
        let route = [
            RoomArchitecturalPlanPoint(x: try Support.inches(60), z: gap.routeZ),
            RoomArchitecturalPlanPoint(x: try Support.inches(180), z: gap.routeZ)
        ]
        return (gap.scene, route)
    }

    private func gapRoom(clearInches: Double) throws -> (RoomArchitecturalScene, [RoomArchitecturalPlanPoint]) {
        try gapRoom(meters: Support.inches(clearInches))
    }

    private func evaluate(_ scene: RoomArchitecturalScene, _ waypoints: [RoomArchitecturalPlanPoint]) throws -> RoomClearanceResult {
        RoomClearanceValidator.evaluatePublicRoute(id: try routeID(), waypoints: waypoints, in: scene)
    }

    // MARK: Threshold bands (VAL-CORE-025)

    func testPublicRouteBandsUseExactBoundariesInCanonicalMeters() throws {
        let cases: [(clear: Double, color: RoomClearanceColor, label: RoomClearanceLabel)] = [
            (35.999, .red, .minimumFailure),
            (36, .amber, .minimumCompliant),
            (36.001, .amber, .minimumCompliant),
            (41.999, .amber, .minimumCompliant),
            (42, .amber, .warning),
            (42.001, .amber, .warning),
            (47.999, .amber, .warning),
            (48, .green, .optimal),
            (48.001, .green, .optimal)
        ]
        for testCase in cases {
            let (scene, route) = try gapRoom(clearInches: testCase.clear)
            let result = try evaluate(scene, route)
            guard let measurement = Support.assertEvaluated(result, color: testCase.color, label: testCase.label) else {
                continue
            }
            try Support.assertMeters(measurement.measuredMeters, inches: testCase.clear)
            XCTAssertEqual(measurement.requiredMeters ?? -1, RoomClearanceThresholds.publicRouteMinimumMeters, accuracy: 1e-12)
            XCTAssertEqual(measurement.warningMeters ?? -1, RoomClearanceThresholds.publicRouteWarningMeters, accuracy: 1e-12)
            XCTAssertEqual(
                measurement.obstructionIDs,
                [try Support.obstruction(.column, "column.gap"), try Support.obstruction(.wall, "wall.south")],
                "clear \(testCase.clear)"
            )
            XCTAssertEqual(measurement.segments.count, 1)
        }
    }

    func testThresholdConstantsAreExactInchConversions() throws {
        XCTAssertEqual(RoomClearanceThresholds.publicRouteMinimumMeters, try Support.inches(36), accuracy: 1e-15)
        XCTAssertEqual(RoomClearanceThresholds.publicRouteWarningMeters, try Support.inches(42), accuracy: 1e-15)
        XCTAssertEqual(RoomClearanceThresholds.publicRouteOptimalMeters, try Support.inches(48), accuracy: 1e-15)
        XCTAssertEqual(RoomClearanceThresholds.publicRouteMinimumMeters, 0.9144, accuracy: 1e-15)
        XCTAssertEqual(RoomClearanceThresholds.turningSpaceDiameterMeters, 1.524, accuracy: 1e-15)
    }

    func testMinimumWarningAndOptimalLabelsAreDistinct() throws {
        let labels = Set([RoomClearanceLabel.minimumFailure, .minimumCompliant, .warning, .optimal].map(\.rawValue))
        XCTAssertEqual(labels.count, 4)
    }

    func testWidthIsContinuousRatherThanDisplayRounded() throws {
        // 41.6 inches displays as 42 when rounded, but it is still below the warning band.
        let (scene, route) = try gapRoom(clearInches: 41.6)
        let measurement = Support.assertEvaluated(try evaluate(scene, route), color: .amber, label: .minimumCompliant)
        try Support.assertMeters(measurement?.measuredMeters ?? -1, inches: 41.6)

        let (wideScene, wideRoute) = try gapRoom(clearInches: 47.6)
        let wide = Support.assertEvaluated(try evaluate(wideScene, wideRoute), color: .amber, label: .warning)
        try Support.assertMeters(wide?.measuredMeters ?? -1, inches: 47.6)
    }

    func testGeometricGapOneTenthNanometerBelowEachBoundaryFailsItsBand() throws {
        // Canonical meters: 36, 42, and 48 inches are 0.9144, 1.0668, and 1.2192 m. Each gap is built
        // 1e-10 m below its boundary, which no length tolerance may approve.
        let cases: [(boundary: Double, color: RoomClearanceColor, label: RoomClearanceLabel)] = [
            (0.9144, .red, .minimumFailure),
            (1.0668, .amber, .minimumCompliant),
            (1.2192, .amber, .warning)
        ]
        for testCase in cases {
            let (scene, route) = try gapRoom(meters: testCase.boundary - 1e-10)
            let result = try evaluate(scene, route)
            guard let measurement = Support.assertEvaluated(result, color: testCase.color, label: testCase.label) else {
                continue
            }
            XCTAssertEqual(measurement.measuredMeters, testCase.boundary - 1e-10, accuracy: 1e-12, "boundary \(testCase.boundary)")
        }
    }

    func testGeometricGapOneTenthNanometerAboveEachBoundaryEntersTheHigherBand() throws {
        let cases: [(boundary: Double, color: RoomClearanceColor, label: RoomClearanceLabel)] = [
            (0.9144, .amber, .minimumCompliant),
            (1.0668, .amber, .warning),
            (1.2192, .green, .optimal)
        ]
        for testCase in cases {
            let (scene, route) = try gapRoom(meters: testCase.boundary + 1e-10)
            let result = try evaluate(scene, route)
            guard let measurement = Support.assertEvaluated(result, color: testCase.color, label: testCase.label) else {
                continue
            }
            XCTAssertEqual(measurement.measuredMeters, testCase.boundary + 1e-10, accuracy: 1e-12, "boundary \(testCase.boundary)")
        }
    }

    // MARK: Angled and concave obstructions (VAL-CORE-025, VAL-CORE-026)

    func testRotatedColumnLimitsWidthAtItsNearestCorner() throws {
        // A 24 by 12 inch column turned 30 degrees. Its south-most corner lies at z = 80 inches, so the
        // measured gap to the south wall face (z = 117 inches) is exactly 37 inches.
        let halfWidth = 12.0
        let halfDepth = 6.0
        let cornerReach = halfWidth * sin(Support.radians(30)) + halfDepth * cos(Support.radians(30))
        let column = try Support.rectangularColumn(
            "column.angled",
            centerX: 120,
            centerZ: 80 - cornerReach,
            widthInches: 24,
            depthInches: 12,
            rotationDegrees: 30
        )
        let scene = try Support.room(columns: [column])
        let route = [try Support.point(12, 98.5), try Support.point(228, 98.5)]

        let result = try evaluate(scene, route)
        guard let measurement = Support.assertEvaluated(result, color: .amber, label: .minimumCompliant) else {
            return
        }
        try Support.assertMeters(measurement.measuredMeters, inches: 37)
        XCTAssertEqual(
            measurement.obstructionIDs,
            [try Support.obstruction(.column, "column.angled"), try Support.obstruction(.wall, "wall.south")]
        )
    }

    func testRouteInsideAConcaveNotchMeasuresTheNotchAndNorthWall() throws {
        // An L-shaped obstruction hole with a notch at x 120 to 160 and z 20 to 50 inches, open to the
        // north. A route at z = 35 inside the notch is bounded above by the north wall face (z = 3) and
        // below by the notch floor edge at z = 50, so its clear width is exactly 47 inches. The route starts
        // at x 140: a crossing station 5 inches from the notch's west face would measure about 27 inches.
        let notch = RoomArchitecturalFootprintHole(
            id: try Support.identifier("hole.notch"),
            kind: .obstruction,
            polygonCorners: [
                try Support.point(60, 20),
                try Support.point(120, 20),
                try Support.point(120, 50),
                try Support.point(160, 50),
                try Support.point(160, 90),
                try Support.point(60, 90)
            ]
        )
        let scene = try Support.room(floorHoles: [notch])
        let route = [try Support.point(140, 35), try Support.point(155, 35)]

        let result = try evaluate(scene, route)
        guard let measurement = Support.assertEvaluated(result, color: .amber, label: .warning) else {
            return
        }
        try Support.assertMeters(measurement.measuredMeters, inches: 47)
        XCTAssertEqual(measurement.obstructionIDs, [
            try Support.obstruction(.floorHole, "hole.notch"),
            try Support.obstruction(.wall, "wall.north")
        ])
    }

    func testRouteThroughDoorGapReportsTheOpeningAsNearestObstruction() throws {
        // A partition at z = 60 inches with a 36 inch doorway centered at x = 120 inches.
        let doorway = try Support.door("opening.partition", host: "wall.partition", offsetInches: 102)
        let scene = try Support.room(partitionZInches: 60, openings: [doorway])
        let route = [try Support.point(120, 30), try Support.point(120, 90)]

        let result = try evaluate(scene, route)
        guard let measurement = Support.assertEvaluated(result, color: .amber, label: .minimumCompliant) else {
            return
        }
        try Support.assertMeters(measurement.measuredMeters, inches: 36)
        XCTAssertEqual(measurement.obstructionIDs, [try Support.obstruction(.opening, "opening.partition")])
    }

    // MARK: Deterministic obstruction identities (VAL-CORE-026)

    func testCoincidentObstructionsSortByIdentityRegardlessOfSceneOrder() throws {
        let alpha = try Support.rectangularColumn("column.alpha", centerX: 120, centerZ: 42, widthInches: 12, depthInches: 78)
        let zeta = try Support.rectangularColumn("column.zeta", centerX: 120, centerZ: 42, widthInches: 12, depthInches: 78)
        let route = [try Support.point(12, 99), try Support.point(228, 99)]

        let forward = try evaluate(try Support.room(columns: [alpha, zeta]), route)
        let reversed = try evaluate(try Support.room(columns: [zeta, alpha]), route)
        XCTAssertEqual(forward, reversed)
        let repeated = try evaluate(try Support.room(columns: [alpha, zeta]), route)
        XCTAssertEqual(forward, repeated)

        let measurement = Support.assertEvaluated(forward, color: .amber, label: .minimumCompliant)
        XCTAssertEqual(
            measurement?.obstructionIDs,
            [
                try Support.obstruction(.column, "column.alpha"),
                try Support.obstruction(.column, "column.zeta"),
                try Support.obstruction(.wall, "wall.south")
            ]
        )
    }

    // MARK: Not evaluated, never green (VAL-CORE-026)

    func testRouteBlockedByAFullDepthColumnHasNoClearance() throws {
        let column = try Support.rectangularColumn("column.full", centerX: 120, centerZ: 60, widthInches: 12, depthInches: 114)
        let scene = try Support.room(columns: [column])
        let result = try evaluate(scene, [try Support.point(12, 60), try Support.point(228, 60)])

        Support.assertNotEvaluated(result, .noClearance)
        XCTAssertNotEqual(result.color, .green)
    }

    func testZeroWidthSeamIsNeverApproved() throws {
        // A column touching the south wall leaves no width along the seam at z = 117 inches.
        let column = try Support.rectangularColumn("column.seam", centerX: 120, centerZ: 88.5, widthInches: 12, depthInches: 57)
        let scene = try Support.room(columns: [column])
        let result = try evaluate(scene, [try Support.point(12, 117), try Support.point(228, 117)])

        Support.assertNotEvaluated(result, .noClearance)
    }

    func testDegenerateRoutesReturnExplicitDiagnostics() throws {
        let scene = try Support.room()

        Support.assertNotEvaluated(try evaluate(scene, [try Support.point(12, 60)]), .degenerateRoute)
        Support.assertNotEvaluated(try evaluate(scene, [try Support.point(60, 60), try Support.point(60, 60)]), .degenerateRoute)
        let nan = RoomArchitecturalPlanPoint(x: .nan, z: 0)
        Support.assertNotEvaluated(try evaluate(scene, [nan, try Support.point(60, 60)]), .degenerateRoute)
        Support.assertNotEvaluated(try evaluate(scene, []), .degenerateRoute)
    }

    func testWaypointOutsideTheRoomIsAnOpenBoundary() throws {
        let scene = try Support.room()
        let result = try evaluate(scene, [try Support.point(-50, 60), try Support.point(120, 60)])

        Support.assertNotEvaluated(result, .openBoundary)
    }

    func testRouteWithoutObstructionsHasOpenBoundary() throws {
        let scene = try Support.room(includeWalls: false)
        let result = try evaluate(scene, [try Support.point(12, 60), try Support.point(228, 60)])

        Support.assertNotEvaluated(result, .openBoundary)
    }

    func testSceneWithoutFloorHasNoRoomBoundary() throws {
        let scene = try Support.room(includeFloor: false)
        let result = try evaluate(scene, [try Support.point(12, 60), try Support.point(228, 60)])

        Support.assertNotEvaluated(result, .missingRoomBoundary)
    }
}
