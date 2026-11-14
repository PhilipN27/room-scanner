import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-025 and VAL-CORE-026: a public route's width is the minimum valid transversal crosscut of the
/// continuous route polyline. These controls cover the staggered-column witness, a 50 degree leg across a
/// true corridor, exact diagonal bands, rejected same-side and third-obstruction connectors, and continuous
/// blocking on any leg.
final class RoomClearanceCrosscutTests: XCTestCase {
    typealias Support = RoomClearanceTestSupport

    private func routeID() throws -> RoomArchitecturalIdentifier {
        try Support.identifier("route.main")
    }

    private func evaluate(_ scene: RoomArchitecturalScene, _ waypoints: [RoomArchitecturalPlanPoint]) throws -> RoomClearanceResult {
        RoomClearanceValidator.evaluatePublicRoute(id: try routeID(), waypoints: waypoints, in: scene)
    }

    private func measurement(_ result: RoomClearanceResult, file: StaticString = #filePath, line: UInt = #line) throws -> RoomClearanceMeasurement {
        try XCTUnwrap(result.measurement, "Expected an evaluated result, got \(result.outcome)", file: file, line: line)
    }

    /// Two columns offset across a horizontal route at z = 60 inches. `column.a` spans x 60 to 112 and z 3 to
    /// 44. `column.b` spans x 116 to 172 and z 76 to 117. Their nearest corners, (112, 44) and (116, 76),
    /// give a crosscut of sqrt(1040) inches that crosses the route at x = 114. Every perpendicular chord is longer.
    private func staggeredColumns() throws -> [RoomArchitecturalColumn] {
        [
            try Support.rectangularColumn("column.a", centerX: 86, centerZ: 23.5, widthInches: 52, depthInches: 41),
            try Support.rectangularColumn("column.b", centerX: 144, centerZ: 96.5, widthInches: 56, depthInches: 41)
        ]
    }

    private func staggeredRoute() throws -> [RoomArchitecturalPlanPoint] {
        [try Support.point(12, 60), try Support.point(228, 60)]
    }

    /// The decoy columns sit 3 to 30 inches from the north wall, so a crossing station at x 12 would measure
    /// the corner crosscut from column.a to the west wall (67 inches). Endpoints at x 72 and 168 keep every
    /// terminal crossing at 87 inches or more, so the column face to the south wall is the minimum.
    private func decoyRoute() throws -> [RoomArchitecturalPlanPoint] {
        [try Support.point(72, 60), try Support.point(168, 60)]
    }

    // MARK: Staggered columns

    func testStaggeredColumnsMeasureTheCornerCrosscutAndNameBothColumns() throws {
        let scene = try Support.room(columns: try staggeredColumns())
        let result = try evaluate(scene, try staggeredRoute())

        let found = try measurement(result)
        XCTAssertEqual(found.color, .red)
        XCTAssertEqual(found.label, .minimumFailure)
        try Support.assertMeters(found.measuredMeters, inches: 1040.0.squareRoot())
        XCTAssertEqual(found.obstructionIDs, [
            try Support.obstruction(.column, "column.a"),
            try Support.obstruction(.column, "column.b")
        ])
        XCTAssertEqual(found.segments.count, 1)
        let segment = try XCTUnwrap(found.segments.first)
        try assertPoint(segment.start, xInches: 112, zInches: 44)
        try assertPoint(segment.end, xInches: 116, zInches: 76)
    }

    func testStaggeredColumnResultIsInvariantUnderSceneOrder() throws {
        let columns = try staggeredColumns()
        let forward = try evaluate(try Support.room(columns: columns), try staggeredRoute())
        let reversed = try evaluate(try Support.room(columns: columns.reversed()), try staggeredRoute())
        XCTAssertEqual(forward, reversed)
    }

    /// A third column sits on the diagonal between the two staggered corners, so that connector is rejected.
    /// It spans x 112.5 to 114 and z 46 to 58, above the route at z 60, so it blocks the diagonal without
    /// blocking the route. The next valid crosscut runs from its south-east corner (114, 58) to the north-west
    /// corner of `column.b` (116, 76), which is sqrt(328) inches.
    func testThirdObstructionOnTheDiagonalRejectsTheCornerCrosscut() throws {
        let blocker = try Support.rectangularColumn("column.c", centerX: 113.25, centerZ: 52, widthInches: 1.5, depthInches: 12)
        let scene = try Support.room(columns: try staggeredColumns() + [blocker])
        let found = try measurement(try evaluate(scene, try staggeredRoute()))

        try Support.assertMeters(found.measuredMeters, inches: 328.0.squareRoot())
        XCTAssertEqual(found.obstructionIDs, [
            try Support.obstruction(.column, "column.b"),
            try Support.obstruction(.column, "column.c")
        ])
    }

    // MARK: Angled leg across a true corridor

    /// The corridor is 40 inches between `hole.a` (north) and `hole.b` (south). The 50 degree leg crosses it
    /// inside the corridor. The minimum is the 40 inch chord perpendicular to the corridor walls, not the
    /// longer chord perpendicular to the leg.
    func testFortyInchCorridorCrossedAtFiftyDegreesMeasuresFortyInches() throws {
        let northFace = try Support.inches(50)
        let scene = try corridorScene(northFace: northFace, southFace: northFace + Support.inches(40))
        let span = try Support.inches(36) / tan(Support.radians(50))
        let route = [
            RoomArchitecturalPlanPoint(x: try Support.inches(40), z: try Support.inches(52)),
            RoomArchitecturalPlanPoint(x: try Support.inches(40) + span, z: try Support.inches(88))
        ]
        let found = try measurement(try evaluate(scene, route))

        XCTAssertEqual(found.color, .amber)
        XCTAssertEqual(found.label, .minimumCompliant)
        try Support.assertMeters(found.measuredMeters, inches: 40)
        XCTAssertEqual(found.obstructionIDs, [
            try Support.obstruction(.floorHole, "hole.a"),
            try Support.obstruction(.floorHole, "hole.b")
        ])
    }

    /// The same corridor with the leg set well inside it, 50 units from both corridor ends. No corridor
    /// vertex projects onto the leg, so the 40 inch chord through the leg's interior must come from the
    /// through-anchor optimum between the two parallel walls.
    func testInteriorFiftyDegreeLegInCorridorMeasuresTheFortyInchChord() throws {
        let northFace = try Support.inches(50)
        let scene = try corridorScene(northFace: northFace, southFace: northFace + Support.inches(40))
        let span = try Support.inches(36) / tan(Support.radians(50))
        let route = [
            RoomArchitecturalPlanPoint(x: try Support.inches(90), z: try Support.inches(52)),
            RoomArchitecturalPlanPoint(x: try Support.inches(90) + span, z: try Support.inches(88))
        ]
        let found = try measurement(try evaluate(scene, route))

        try Support.assertMeters(found.measuredMeters, inches: 40)
        XCTAssertEqual(found.obstructionIDs, [
            try Support.obstruction(.floorHole, "hole.a"),
            try Support.obstruction(.floorHole, "hole.b")
        ])
    }

    /// Exact, nextDown, and nextUp controls at each band boundary, across a 50 degree leg. The corridor faces
    /// are canonical-meter doubles whose difference is the threshold double, so the measured width is that
    /// double. Each case falls in the band its position names, with no tolerance.
    func testDiagonalCorridorBandsAreExactAtEachThresholdAndItsNeighbours() throws {
        let cases: [(name: String, width: Double, color: RoomClearanceColor, label: RoomClearanceLabel)] = [
            ("36 nextDown", RoomClearanceThresholds.publicRouteMinimumMeters.nextDown, .red, .minimumFailure),
            ("36 exact", RoomClearanceThresholds.publicRouteMinimumMeters, .amber, .minimumCompliant),
            ("36 nextUp", RoomClearanceThresholds.publicRouteMinimumMeters.nextUp, .amber, .minimumCompliant),
            ("42 nextDown", RoomClearanceThresholds.publicRouteWarningMeters.nextDown, .amber, .minimumCompliant),
            ("42 exact", RoomClearanceThresholds.publicRouteWarningMeters, .amber, .warning),
            ("42 nextUp", RoomClearanceThresholds.publicRouteWarningMeters.nextUp, .amber, .warning),
            ("48 nextDown", RoomClearanceThresholds.publicRouteOptimalMeters.nextDown, .amber, .warning),
            ("48 exact", RoomClearanceThresholds.publicRouteOptimalMeters, .green, .optimal),
            ("48 nextUp", RoomClearanceThresholds.publicRouteOptimalMeters.nextUp, .green, .optimal)
        ]
        for testCase in cases {
            let (scene, route) = try diagonalCorridor(width: testCase.width)
            let found = try measurement(try evaluate(scene, route))
            XCTAssertEqual(found.measuredMeters, testCase.width, "\(testCase.name) must measure the exact double")
            XCTAssertEqual(found.color, testCase.color, testCase.name)
            XCTAssertEqual(found.label, testCase.label, testCase.name)
        }
    }

    // MARK: Same-side and decoy connectors

    /// Two columns on the north side of the route, at x 60 to 100 and x 104 to 140, leave a 4 inch closest
    /// pair. Both lie north of the route at z = 60, so that pair never crosses it. The width comes from a
    /// column's south face to the south wall, and the tie unions both columns.
    func testSameSideColumnsAreRejectedAndTheClosestPairDecoyNeverMeasures() throws {
        let left = try Support.rectangularColumn("column.a", centerX: 80, centerZ: 16.5, widthInches: 40, depthInches: 27)
        let right = try Support.rectangularColumn("column.b", centerX: 122, centerZ: 16.5, widthInches: 36, depthInches: 27)
        let scene = try Support.room(columns: [left, right])
        let found = try measurement(try evaluate(scene, try decoyRoute()))

        XCTAssertEqual(found.color, .green)
        XCTAssertEqual(found.label, .optimal)
        try Support.assertMeters(found.measuredMeters, inches: 87)
        XCTAssertEqual(found.obstructionIDs, [
            try Support.obstruction(.column, "column.a"),
            try Support.obstruction(.column, "column.b"),
            try Support.obstruction(.wall, "wall.south")
        ])
    }

    // MARK: Continuous blocking and repeated legs

    func testRepeatedRouteLegMeasuresTheSameResultAsOneLeg() throws {
        let gap = try Support.exactSouthGap(gapMeters: try Support.inches(42))
        let there = RoomArchitecturalPlanPoint(x: try Support.inches(12), z: gap.routeZ)
        let across = RoomArchitecturalPlanPoint(x: try Support.inches(228), z: gap.routeZ)

        let single = try evaluate(gap.scene, [there, across])
        let repeated = try evaluate(gap.scene, [there, across, there, across])
        XCTAssertEqual(single, repeated)
    }

    /// The route is clear on its first two legs. Its third leg runs along z = 90 through `column.block`,
    /// which spans z 63 to 117. The same route without that column is evaluated, so the block is the cause.
    func testBlockedLaterLegMakesTheWholeRouteNotEvaluated() throws {
        let route = [
            try Support.point(12, 30),
            try Support.point(120, 30),
            try Support.point(120, 90),
            try Support.point(228, 90)
        ]
        let block = try Support.rectangularColumn("column.block", centerX: 180, centerZ: 90, widthInches: 12, depthInches: 54)
        Support.assertNotEvaluated(try evaluate(try Support.room(columns: [block]), route), .noClearance)
        XCTAssertNotNil(try evaluate(try Support.room(), route).measurement)
    }

    // MARK: Helpers

    private func assertPoint(_ point: RoomArchitecturalPlanPoint, xInches: Double, zInches: Double) throws {
        XCTAssertEqual(point.x, try Support.inches(xInches), accuracy: 1e-12)
        XCTAssertEqual(point.z, try Support.inches(zInches), accuracy: 1e-12)
    }

    /// A 240 by 120 inch room with `hole.a` on the north side of the corridor and `hole.b` on the south side.
    /// The corridor runs from `northFace` to `southFace` in canonical meters and is open at both ends.
    private func corridorScene(northFace: Double, southFace: Double) throws -> RoomArchitecturalScene {
        let holeA = RoomArchitecturalFootprintHole(
            id: try Support.identifier("hole.a"),
            kind: .obstruction,
            polygonCorners: [
                try Support.point(20, 10),
                try Support.point(220, 10),
                RoomArchitecturalPlanPoint(x: try Support.inches(220), z: northFace),
                RoomArchitecturalPlanPoint(x: try Support.inches(20), z: northFace)
            ]
        )
        let holeB = RoomArchitecturalFootprintHole(
            id: try Support.identifier("hole.b"),
            kind: .obstruction,
            polygonCorners: [
                RoomArchitecturalPlanPoint(x: try Support.inches(20), z: southFace),
                RoomArchitecturalPlanPoint(x: try Support.inches(220), z: southFace),
                try Support.point(220, 110),
                try Support.point(20, 110)
            ]
        )
        return try Support.room(floorHoles: [holeA, holeB])
    }

    /// A corridor whose faces differ by exactly `width` in canonical meters, with a 50 degree leg across it.
    /// Both faces are searched over whole ulps around a base value. The integer oracle decides the difference, so
    /// the south face minus the north face is the target double exactly. A rounded `$0 - northFace == width` test
    /// is not proof. The first pair found is used.
    private func diagonalCorridor(width: Double) throws -> (RoomArchitecturalScene, [RoomArchitecturalPlanPoint]) {
        func neighbours(of value: Double, steps: Int) -> [Double] {
            var values = [value]
            var up = value
            var down = value
            for _ in 0..<steps {
                up = up.nextUp
                down = down.nextDown
                values += [up, down]
            }
            return values
        }
        guard let target = RoomClearanceExactOracle.units(width) else {
            throw Support.SetupError.missingFace
        }
        for northBase in [0.5, 0.25, 0.75, 1.0, 0.125, 0.375, 0.625] {
            for northFace in neighbours(of: northBase, steps: 16) {
                guard let southFace = neighbours(of: northFace + width, steps: 4).first(where: {
                    RoomClearanceExactOracle.difference($0, minus: northFace) == target
                }) else {
                    continue
                }
                let scene = try corridorScene(northFace: northFace, southFace: southFace)
                let span = try Support.inches(36) / tan(Support.radians(50))
                let route = [
                    RoomArchitecturalPlanPoint(x: try Support.inches(40), z: northFace + width * 0.1),
                    RoomArchitecturalPlanPoint(x: try Support.inches(40) + span, z: northFace + width * 0.9)
                ]
                return (scene, route)
            }
        }
        throw Support.SetupError.missingFace
    }
}
