import Foundation
import XCTest
@testable import RoomScanCore

/// Route regressions whose constrained minimum is a circle chord through a route station.
///
/// Each scenario has one interior minimum that is not a radial or center-line chord. The shorter chord, the
/// perpendicular from the column (scenario A) or the center-line chord between columns (scenario B), crosses the
/// route line outside the leg's extent, so it is not a valid crosscut. The expected lengths and witness points
/// are 60-digit values from `oracle/regression_witnesses.py`. That script scans every chord through the station
/// directly, and a double-precision scan of every valid chord over the leg found nothing shorter.
final class RoomClearanceCircleRouteTests: XCTestCase {
    typealias Support = RoomClearanceTestSupport

    private func floorHole(_ name: String, _ corners: [(Double, Double)]) throws -> RoomArchitecturalFootprintHole {
        RoomArchitecturalFootprintHole(
            id: try Support.identifier(name),
            kind: .obstruction,
            polygonCorners: try corners.map { try Support.point($0.0, $0.1) }
        )
    }

    /// The route station X at (100, 60) inches, then the leg to (200, 60) inches.
    private func route(_ waypoints: [(Double, Double)]) throws -> [RoomArchitecturalPlanPoint] {
        try waypoints.map { try Support.point($0.0, $0.1) }
    }

    /// Scenario A: a floor-hole edge at z 70 from x 80 to x 130 inches, and a 9-inch radius column at (92, 46).
    /// The minimum is the chord from the edge point at s 0.461238704 through the station to the column.
    /// Its length is 0.4550914429436487421699494 m, the witness on the edge is (2.617773153720763659100712, 1.778),
    /// and the witness on the column is (2.484533117406283824796513, 1.342850239384820129456253).
    private func scenarioA() throws -> RoomArchitecturalScene {
        try Support.room(
            floorHoles: [try floorHole("hole.edge", [(80, 70), (130, 70), (130, 72), (80, 72)])],
            columns: [try Support.roundColumn("column.round", centerX: 92, centerZ: 46, diameterInches: 18)]
        )
    }

    private let scenarioALength = 0.4550914429436487
    private let scenarioAEdgeWitness = (x: 2.617773153720763659100712, z: 1.778000000000000024868996)
    private let scenarioAColumnWitness = (x: 2.484533117406283824796513, z: 1.342850239384820129456253)

    /// Scenario B: two columns, the first at (90, 72) with radius 4 and the second at (106, 44) with radius 5 inches.
    /// The minimum is the chord from the first column through the station to the second column. Its length is
    /// 0.6377188403806670574060321 m, with witnesses (2.38078138766559498694445, 1.792206987659059747306263) and
    /// (2.706317297394838623316245, 1.243835133117621386400633).
    private func scenarioB() throws -> RoomArchitecturalScene {
        try Support.room(columns: [
            try Support.roundColumn("column.first", centerX: 90, centerZ: 72, diameterInches: 8),
            try Support.roundColumn("column.second", centerX: 106, centerZ: 44, diameterInches: 10)
        ])
    }

    private let scenarioBLength = 0.6377188403806670
    private let scenarioBFirstWitness = (x: 2.38078138766559498694445, z: 1.792206987659059747306263)
    private let scenarioBSecondWitness = (x: 2.706317297394838623316245, z: 1.243835133117621386400633)

    private func assertWitness(
        _ segment: RoomClearanceSegment,
        contains expected: (x: Double, z: Double),
        label: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let point = RoomArchitecturalPlanPoint(x: expected.x, z: expected.z)
        let distance = min(
            RoomClearanceGeometry.distance(segment.start, point),
            RoomClearanceGeometry.distance(segment.end, point)
        )
        XCTAssertLessThan(distance, 1e-12, "\(label) witness is not an endpoint of the reported crosscut", file: file, line: line)
    }

    // MARK: Interior circle-edge minimum through a station

    func testInteriorCircleEdgeMinimumThroughStationIsNotRadial() throws {
        let result = RoomClearanceValidator.evaluatePublicRoute(
            id: try Support.identifier("route.main"),
            waypoints: try route([(100, 60), (200, 60)]),
            in: try scenarioA()
        )
        let measurement = try XCTUnwrap(result.measurement, "Expected an evaluated result, got \(result.outcome)")

        XCTAssertEqual(measurement.measuredMeters, scenarioALength, accuracy: 1e-12)
        XCTAssertEqual(measurement.color, .red)
        XCTAssertEqual(measurement.obstructionIDs, [
            try Support.obstruction(.column, "column.round"),
            try Support.obstruction(.floorHole, "hole.edge")
        ].sorted())
        let segment = try XCTUnwrap(measurement.segments.first)
        assertWitness(segment, contains: scenarioAEdgeWitness, label: "edge")
        assertWitness(segment, contains: scenarioAColumnWitness, label: "column")
    }

    /// The same crosscut is the minimum when the route runs the other way, so the station is the terminal one.
    func testReversedRouteGivesTheSameInteriorCircleEdgeMinimum() throws {
        let forward = RoomClearanceValidator.evaluatePublicRoute(
            id: try Support.identifier("route.main"),
            waypoints: try route([(100, 60), (200, 60)]),
            in: try scenarioA()
        )
        let reversed = RoomClearanceValidator.evaluatePublicRoute(
            id: try Support.identifier("route.main"),
            waypoints: try route([(200, 60), (100, 60)]),
            in: try scenarioA()
        )
        let expected = try XCTUnwrap(forward.measurement)
        let found = try XCTUnwrap(reversed.measurement, "Expected an evaluated result, got \(reversed.outcome)")

        XCTAssertEqual(found.measuredMeters, expected.measuredMeters, accuracy: 1e-12)
        XCTAssertEqual(found.obstructionIDs, expected.obstructionIDs)
        let segment = try XCTUnwrap(found.segments.first)
        assertWitness(segment, contains: scenarioAEdgeWitness, label: "reversed edge")
        assertWitness(segment, contains: scenarioAColumnWitness, label: "reversed column")
    }

    /// A third floor hole, a 1-inch square on the scenario A chord, blocks that chord. The blocked chord is no longer a
    /// candidate. A new obstruction can also add a shorter boundary-to-boundary chord, so the minimum is not monotone
    /// in the obstructions. Here the minimum is the chord from the square's bottom edge through the terminal station
    /// (100, 60) to the column. Its length 0.207841326913080158668 m and its witnesses are the 60-digit values of
    /// `oracle/family_oracle.py` (`edge_min`, anchor X, the column, and the square's bottom edge). The reported chord
    /// must avoid the square's interior.
    func testThirdObstructionRejectsTheBlockedChordAndFindsTheStationChord() throws {
        let scene = try Support.room(
            floorHoles: [
                try floorHole("hole.edge", [(80, 70), (130, 70), (130, 72), (80, 72)]),
                try floorHole("hole.block", [(99.94, 60.93), (100.94, 60.93), (100.94, 61.93), (99.94, 61.93)])
            ],
            columns: [try Support.roundColumn("column.round", centerX: 92, centerZ: 46, diameterInches: 18)]
        )
        let result = RoomClearanceValidator.evaluatePublicRoute(
            id: try Support.identifier("route.main"),
            waypoints: try route([(100, 60), (200, 60)]),
            in: scene
        )
        let measurement = try XCTUnwrap(result.measurement, "Expected an evaluated result, got \(result.outcome)")
        let segment = try XCTUnwrap(measurement.segments.first)

        XCTAssertEqual(measurement.measuredMeters, blockedStationLength, accuracy: 1e-12)
        XCTAssertGreaterThan(abs(measurement.measuredMeters - scenarioALength), 1e-6, "the blocked chord must not be the minimum")
        XCTAssertEqual(measurement.color, .red)
        XCTAssertEqual(measurement.obstructionIDs, [
            try Support.obstruction(.column, "column.round"),
            try Support.obstruction(.floorHole, "hole.block")
        ].sorted())
        assertWitness(segment, contains: blockedEdgeWitness, label: "square edge")
        assertWitness(segment, contains: blockedColumnWitness, label: "column")
        try assertCrosscut(segment, avoidsSquareFrom: (99.94, 60.93), to: (100.94, 61.93))
    }

    private let blockedStationLength = 0.207841326913080158668134552462372180098241278149135895295497
    private let blockedEdgeWitness = (x: 2.55220626896084224037706997216654670643898594602600513610516, z: 1.547622)
    private let blockedColumnWitness = (x: 2.45679325234404353336311419454581737310071764525352164277659, z: 1.36297538228639996966314054679884767075990401042549464228883)

    /// Samples the reported crosscut and checks that no sample lies strictly inside the square.
    private func assertCrosscut(
        _ segment: RoomClearanceSegment,
        avoidsSquareFrom low: (Double, Double),
        to high: (Double, Double),
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let minX = try Support.inches(low.0)
        let minZ = try Support.inches(low.1)
        let maxX = try Support.inches(high.0)
        let maxZ = try Support.inches(high.1)
        let samples = (0...2000).map { step -> RoomArchitecturalPlanPoint in
            let t = Double(step) / 2000
            return RoomArchitecturalPlanPoint(
                x: segment.start.x + (segment.end.x - segment.start.x) * t,
                z: segment.start.z + (segment.end.z - segment.start.z) * t
            )
        }
        let inside = samples.contains { $0.x > minX && $0.x < maxX && $0.z > minZ && $0.z < maxZ }
        XCTAssertFalse(inside, "the reported crosscut passes through the third obstruction", file: file, line: line)
    }

    // MARK: Band thresholds through a circle station

    /// Band fixtures are canonical-meter geometry with no inch conversion. The column radius is 0.25 m, so
    /// `centerZ + radius` is exact, and the top stays in [0.5, 1) m. There the ulp grid is fine enough for a center
    /// search to reach each edge with `edge - top == width` exactly. The vertical chord through the station X at
    /// (100, 60) inches runs from the column top at 0.85 m up to the edge, and it crosses the route at 1.524 m.
    /// It is symmetric about x 100, so it is stationary.
    private let bandRadius = 0.25
    private let bandCenterNear = 0.6

    private func bandScene(
        centerZ: Double,
        edgeZ: Double,
        nearbyColumns: [RoomArchitecturalColumn] = []
    ) throws -> RoomArchitecturalScene {
        let thickness = try Support.inches(2)
        let hole = RoomArchitecturalFootprintHole(
            id: try Support.identifier("hole.edge"),
            kind: .obstruction,
            polygonCorners: [
                RoomArchitecturalPlanPoint(x: try Support.inches(80), z: edgeZ),
                RoomArchitecturalPlanPoint(x: try Support.inches(120), z: edgeZ),
                RoomArchitecturalPlanPoint(x: try Support.inches(120), z: edgeZ + thickness),
                RoomArchitecturalPlanPoint(x: try Support.inches(80), z: edgeZ + thickness)
            ]
        )
        let center = RoomArchitecturalPlanPoint(x: try Support.inches(100), z: centerZ)
        return try Support.room(
            floorHoles: [hole],
            columns: [try Support.roundColumn("column.round", centerMeters: center, diameterMeters: 2 * bandRadius)]
                + nearbyColumns
        )
    }

    /// The edge for a chord whose stored width is exactly `width`. Centers are searched by whole ulps from
    /// `bandCenterNear`. The first center is used whose top `centerZ + radius` and whose edge `top + width` are both exact
    /// stored doubles, so the stored width is `width` itself. The integer oracle decides exactness. A rounded
    /// `edge - top == width` comparison is not proof, because it accepts widths that are off by a sub-ulp residual.
    private func bandEdge(width: Double) -> (centerZ: Double, edgeZ: Double)? {
        var candidates = [bandCenterNear]
        var up = bandCenterNear
        var down = bandCenterNear
        for _ in 0..<400 {
            up = up.nextUp
            down = down.nextDown
            candidates += [up, down]
        }
        for centerZ in candidates {
            let top = centerZ + bandRadius
            let edgeZ = top + width
            guard let centerUnits = RoomClearanceExactOracle.units(centerZ),
                  let radiusUnits = RoomClearanceExactOracle.units(bandRadius),
                  let topUnits = RoomClearanceExactOracle.units(top),
                  let edgeUnits = RoomClearanceExactOracle.units(edgeZ),
                  let widthUnits = RoomClearanceExactOracle.units(width)
            else {
                continue
            }
            if centerUnits + radiusUnits == topUnits, edgeUnits - topUnits == widthUnits {
                return (centerZ, edgeZ)
            }
        }
        return nil
    }

    private func bandCrosscut(_ scene: RoomArchitecturalScene, route stationRoute: [RoomArchitecturalPlanPoint]) throws -> RoomClearanceCrosscut.Result {
        let obstacles = RoomClearanceObstacles(scene: scene)
        let legs = zip(stationRoute, stationRoute.dropFirst()).map { RoomClearanceCrosscut.Leg(from: $0.0, to: $0.1) }
        return try XCTUnwrap(RoomClearanceCrosscut.minimum(legs: legs, shapes: obstacles.shapes, isInRoom: obstacles.isInRoom))
    }

    /// Checks the stored width and its enclosure before the band. The enclosure must be the single exact width, so a
    /// rounding bound on the fixture would fail here before any band comparison.
    private func assertExactBand(
        width: Double,
        color: RoomClearanceColor,
        label: RoomClearanceLabel,
        _ name: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let fixture = try XCTUnwrap(bandEdge(width: width), "\(name): no exact edge exists", file: file, line: line)
        let scene = try bandScene(centerZ: fixture.centerZ, edgeZ: fixture.edgeZ)
        let stationRoute = try route([(100, 60), (200, 60)])
        let crosscut = try bandCrosscut(scene, route: stationRoute)

        XCTAssertEqual(crosscut.lengthMeters, width, "\(name): stored width", file: file, line: line)
        XCTAssertEqual(crosscut.lowerBoundMeters, width, "\(name): lower enclosure", file: file, line: line)
        XCTAssertEqual(crosscut.upperBoundMeters, width, "\(name): upper enclosure", file: file, line: line)

        let result = RoomClearanceValidator.evaluatePublicRoute(
            id: try Support.identifier("route.main"),
            waypoints: stationRoute,
            in: scene
        )
        let measurement = try XCTUnwrap(result.measurement, "\(name): expected an evaluated result, got \(result.outcome)", file: file, line: line)
        XCTAssertEqual(measurement.measuredMeters, width, "\(name): measured width", file: file, line: line)
        XCTAssertEqual(measurement.color, color, name, file: file, line: line)
        XCTAssertEqual(measurement.label, label, name, file: file, line: line)
    }

    /// A tilted edge makes the minimum the perpendicular from the column center to the edge. Its endpoint on the
    /// column comes from a square root and is not axis-aligned, so the crosscut carries a rounding enclosure of
    /// `rootUncertainty` around its computed width. Each tilted edge sits at `radius + width` from the center.
    private let tiltNormal = (x: 0.28, z: 0.96)
    private let tiltDirection = (x: 0.96, z: -0.28)
    private let tiltHalfSpan = 0.2
    private let tiltThickness = 0.02

    private func tiltedScene(width: Double) throws -> RoomArchitecturalScene {
        let cx = try Support.inches(100)
        let cz = bandCenterNear
        let distance = bandRadius + width
        let px = cx + distance * tiltNormal.x
        let pz = cz + distance * tiltNormal.z
        func corner(along: Double, across: Double) -> RoomArchitecturalPlanPoint {
            RoomArchitecturalPlanPoint(
                x: px + along * tiltDirection.x + across * tiltNormal.x,
                z: pz + along * tiltDirection.z + across * tiltNormal.z
            )
        }
        let hole = RoomArchitecturalFootprintHole(
            id: try Support.identifier("hole.edge"),
            kind: .obstruction,
            polygonCorners: [
                corner(along: -tiltHalfSpan, across: 0),
                corner(along: tiltHalfSpan, across: 0),
                corner(along: tiltHalfSpan, across: tiltThickness),
                corner(along: -tiltHalfSpan, across: tiltThickness)
            ]
        )
        return try Support.room(
            floorHoles: [hole],
            columns: [try Support.roundColumn(
                "column.round",
                centerMeters: RoomArchitecturalPlanPoint(x: cx, z: cz),
                diameterMeters: 2 * bandRadius
            )]
        )
    }

    private func evaluateStation(_ scene: RoomArchitecturalScene) throws -> RoomClearanceResult {
        RoomClearanceValidator.evaluatePublicRoute(
            id: try Support.identifier("route.main"),
            waypoints: try route([(100, 60), (200, 60)]),
            in: scene
        )
    }

    /// 36 inches is 0.9144 m. Its next binary value below is a true shortfall and is red. The exact value and its next
    /// binary value above form the first compliant band. The former inch-built column (center 30 inches, diameter 40
    /// inches) measured 0.9144000000000001, so it could not test the exact threshold.
    func testThirtySixInchBandIsExactAtTheThresholdAndItsNeighbours() throws {
        try assertExactBand(width: 0.9144.nextDown, color: .red, label: .minimumFailure, "36 inches, next binary value below")
        try assertExactBand(width: 0.9144, color: .amber, label: .minimumCompliant, "36 inches exactly")
        try assertExactBand(width: 0.9144.nextUp, color: .amber, label: .minimumCompliant, "36 inches, next binary value above")
    }

    /// 42 inches is 1.0668 m, the warning threshold. Its next binary value below is still compliant.
    func testFortyTwoInchBandIsExactAtTheThresholdAndItsNeighbours() throws {
        try assertExactBand(width: 1.0668.nextDown, color: .amber, label: .minimumCompliant, "42 inches, next binary value below")
        try assertExactBand(width: 1.0668, color: .amber, label: .warning, "42 inches exactly")
        try assertExactBand(width: 1.0668.nextUp, color: .amber, label: .warning, "42 inches, next binary value above")
    }

    /// 48 inches is 1.2192 m, the optimal threshold. Its next binary value below is still warning.
    func testFortyEightInchBandIsExactAtTheThresholdAndItsNeighbours() throws {
        try assertExactBand(width: 1.2192.nextDown, color: .amber, label: .warning, "48 inches, next binary value below")
        try assertExactBand(width: 1.2192, color: .green, label: .optimal, "48 inches exactly")
        try assertExactBand(width: 1.2192.nextUp, color: .green, label: .optimal, "48 inches, next binary value above")
    }

    /// Genuine straddle. The computed width of the tilted perpendicular lies within rounding of 36 inches, so its
    /// enclosure contains the threshold for all three neighbors. The route must fail closed with `uncertainWidth`.
    func testTiltedRootChordAtThirtySixInchesStaysUncertain() throws {
        let stationRoute = try route([(100, 60), (200, 60)])
        let cases: [(name: String, width: Double)] = [
            ("36 inches", 0.9144),
            ("36 inches, next binary value below", 0.9144.nextDown),
            ("36 inches, next binary value above", 0.9144.nextUp)
        ]
        for testCase in cases {
            let scene = try tiltedScene(width: testCase.width)
            let crosscut = try bandCrosscut(scene, route: stationRoute)
            XCTAssertLessThan(crosscut.lowerBoundMeters, crosscut.upperBoundMeters, testCase.name)
            XCTAssertLessThanOrEqual(crosscut.lowerBoundMeters, 0.9144, testCase.name)
            XCTAssertGreaterThanOrEqual(crosscut.upperBoundMeters, 0.9144, testCase.name)
            Support.assertNotEvaluated(try evaluateStation(scene), .uncertainWidth)
        }
    }

    /// A true shortfall of 1e-10 m lies outside the tilted enclosure, so the width decides the band: red. The same
    /// excess above the threshold is compliant. The enclosure check does not hide either decision.
    func testTiltedRootChordOutsideTheEnclosureDecidesItsBand() throws {
        let stationRoute = try route([(100, 60), (200, 60)])
        let shortfall = 0.9144 - 1e-10
        let excess = 0.9144 + 1e-10
        let cases: [(name: String, width: Double, color: RoomClearanceColor, label: RoomClearanceLabel)] = [
            ("36 inches minus 1e-10 m", shortfall, .red, .minimumFailure),
            ("36 inches plus 1e-10 m", excess, .amber, .minimumCompliant)
        ]
        for testCase in cases {
            let scene = try tiltedScene(width: testCase.width)
            let crosscut = try bandCrosscut(scene, route: stationRoute)
            XCTAssertEqual(crosscut.lengthMeters, testCase.width, accuracy: 1e-12, testCase.name)
            XCTAssertLessThan(crosscut.lowerBoundMeters, crosscut.upperBoundMeters, testCase.name)
            XCTAssertTrue(crosscut.upperBoundMeters < 0.9144 || crosscut.lowerBoundMeters > 0.9144, testCase.name)

            let measurement = try XCTUnwrap(
                try evaluateStation(scene).measurement,
                "\(testCase.name): expected an evaluated result"
            )
            XCTAssertEqual(measurement.measuredMeters, testCase.width, accuracy: 1e-12, testCase.name)
            XCTAssertEqual(measurement.color, testCase.color, testCase.name)
            XCTAssertEqual(measurement.label, testCase.label, testCase.name)
        }
    }

    /// Conflict control. Edge B sits at `1.7643999999999997`, one ulp below the bottom `1.7644` of circle C, and C
    /// shares the station's x line. The exact chord from A's top to B is 0.9143999999999998 m, a true shortfall. C's
    /// bottom meets B within rounding but differs from it exactly, so B keeps its polygon coordinate without exact
    /// provenance. Rebinding B to C's bottom would give a 0.9144 m chord that is amber, and that chord is blocked by B.
    /// The enclosure spans B's point and C's directed extent, so it contains the shortfall and the threshold. The route
    /// must fail closed with `uncertainWidth`, with the polygon endpoint kept.
    func testNearbyCircleCannotRebindSubThresholdEdgeEndpoint() throws {
        let width = 0.9143999999999998
        let fixture = try XCTUnwrap(bandEdge(width: width), "no exact edge exists for the shortfall")
        let edgeZ = fixture.edgeZ
        XCTAssertEqual(edgeZ, 1.7643999999999997)
        let bottom = edgeZ.nextUp
        XCTAssertEqual(bottom, 1.7644)

        let nearbyRadius = 0.05
        let nearby = try Support.roundColumn(
            "column.nearby",
            centerMeters: RoomArchitecturalPlanPoint(x: try Support.inches(100), z: bottom + nearbyRadius),
            diameterMeters: 2 * nearbyRadius
        )
        XCTAssertEqual(nearby.center.z - nearbyRadius, bottom)

        let scene = try bandScene(centerZ: fixture.centerZ, edgeZ: edgeZ, nearbyColumns: [nearby])
        let stationRoute = try route([(100, 60), (200, 60)])
        let crosscut = try bandCrosscut(scene, route: stationRoute)

        XCTAssertEqual(crosscut.lengthMeters, width, "stored width")
        XCTAssertLessThan(crosscut.lowerBoundMeters, crosscut.upperBoundMeters, "the conflict widens the enclosure")
        XCTAssertLessThanOrEqual(crosscut.lowerBoundMeters, width, "lower enclosure contains the exact width")
        XCTAssertGreaterThanOrEqual(crosscut.upperBoundMeters, width, "upper enclosure contains the exact width")
        XCTAssertLessThan(crosscut.lowerBoundMeters, 0.9144, "the enclosure reaches below the threshold")
        XCTAssertGreaterThanOrEqual(crosscut.upperBoundMeters, 0.9144, "the enclosure reaches the threshold")
        XCTAssertTrue(
            crosscut.segment.start.z == edgeZ || crosscut.segment.end.z == edgeZ,
            "the crosscut must keep the polygon edge endpoint at z \(edgeZ)"
        )

        let result = RoomClearanceValidator.evaluatePublicRoute(
            id: try Support.identifier("route.main"),
            waypoints: stationRoute,
            in: scene
        )
        Support.assertNotEvaluated(result, .uncertainWidth)
    }

    // MARK: Circle-circle minimum through a station

    func testCircleCircleMinimumThroughStationIsNotCenterLine() throws {
        let result = RoomClearanceValidator.evaluatePublicRoute(
            id: try Support.identifier("route.main"),
            waypoints: try route([(100, 60), (200, 60)]),
            in: try scenarioB()
        )
        let measurement = try XCTUnwrap(result.measurement, "Expected an evaluated result, got \(result.outcome)")

        XCTAssertEqual(measurement.measuredMeters, scenarioBLength, accuracy: 1e-12)
        XCTAssertEqual(measurement.color, .red)
        XCTAssertEqual(measurement.obstructionIDs, [
            try Support.obstruction(.column, "column.first"),
            try Support.obstruction(.column, "column.second")
        ].sorted())
        let segment = try XCTUnwrap(measurement.segments.first)
        assertWitness(segment, contains: scenarioBFirstWitness, label: "first column")
        assertWitness(segment, contains: scenarioBSecondWitness, label: "second column")
    }
}
