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

    /// The vertical chord through the station X at (100, 60) inches runs from the edge at z `edgeZ` to the column top at
    /// z 50 inches. Its length is `edgeZ - 50` inches, and the chord is symmetric about x 100, so it is stationary.
    private func thresholdScene(edgeZ: Double) throws -> RoomArchitecturalScene {
        try Support.room(
            floorHoles: [try floorHole("hole.edge", [(80, edgeZ), (120, edgeZ), (120, edgeZ + 2), (80, edgeZ + 2)])],
            columns: [try Support.roundColumn("column.round", centerX: 100, centerZ: 30, diameterInches: 40)]
        )
    }

    /// The width is exactly the 36-inch minimum threshold. The certified enclosure of a root-isolated width
    /// contains the threshold, so no band is certified: the route fails closed and is not green.
    func testWidthOnTheMinimumThresholdFailsClosedThroughCircleStation() throws {
        let result = RoomClearanceValidator.evaluatePublicRoute(
            id: try Support.identifier("route.main"),
            waypoints: try route([(100, 60), (200, 60)]),
            in: try thresholdScene(edgeZ: 86)
        )

        Support.assertNotEvaluated(result, .uncertainWidth)
    }

    /// One millionth of an inch above the threshold is far outside the enclosure, so the band is exact: compliant.
    func testWidthJustAboveTheMinimumThresholdIsExactlyCompliant() throws {
        let result = RoomClearanceValidator.evaluatePublicRoute(
            id: try Support.identifier("route.main"),
            waypoints: try route([(100, 60), (200, 60)]),
            in: try thresholdScene(edgeZ: 86.000001)
        )

        let measurement = try XCTUnwrap(result.measurement, "Expected an evaluated result, got \(result.outcome)")
        try Support.assertMeters(measurement.measuredMeters, inches: 36.000001)
        XCTAssertEqual(measurement.color, .amber)
        XCTAssertEqual(measurement.label, .minimumCompliant)
    }

    /// One millionth of an inch below the threshold is a failure, and no tolerance moves it into the compliant band.
    func testWidthJustBelowTheMinimumThresholdIsExactlyAFailure() throws {
        let result = RoomClearanceValidator.evaluatePublicRoute(
            id: try Support.identifier("route.main"),
            waypoints: try route([(100, 60), (200, 60)]),
            in: try thresholdScene(edgeZ: 85.999999)
        )

        let measurement = try XCTUnwrap(result.measurement, "Expected an evaluated result, got \(result.outcome)")
        try Support.assertMeters(measurement.measuredMeters, inches: 35.999999)
        XCTAssertEqual(measurement.color, .red)
        XCTAssertEqual(measurement.label, .minimumFailure)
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
