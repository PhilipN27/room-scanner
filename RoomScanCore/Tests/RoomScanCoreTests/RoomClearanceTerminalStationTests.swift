import Foundation
import XCTest
@testable import RoomScanCore

/// Route width through terminal stations and the scaled two-edge counterexample.
///
/// The first and last waypoints are crossing stations on their incident legs. A crosscut through the first
/// waypoint crosses the first leg there, and a crosscut through the last waypoint crosses the last leg there.
/// Crossings behind the route start or past its end do not count.
final class RoomClearanceTerminalStationTests: XCTestCase {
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

    /// A square floor hole with the given corners in inches.
    private func hole(_ name: String, corners: [(Double, Double)]) throws -> RoomArchitecturalFootprintHole {
        RoomArchitecturalFootprintHole(
            id: try Support.identifier(name),
            kind: .obstruction,
            polygonCorners: try corners.map { try Support.point($0.0, $0.1) }
        )
    }

    // MARK: Terminal stations on the square diagonal

    /// hole.a has its south-east corner at (7, 65) and hole.b its north-west corner at (17, 55). The diagonal
    /// between them is sqrt(200) inches and crosses the route exactly at its first waypoint (12, 60). Every other
    /// crosscut crossing the route at x 12 or beyond is longer.
    private func terminalDiagonalScene() throws -> RoomArchitecturalScene {
        try Support.room(floorHoles: [
            try hole("hole.a", corners: [(3, 65), (7, 65), (7, 69), (3, 69)]),
            try hole("hole.b", corners: [(17, 55), (21, 55), (21, 51), (17, 51)])
        ])
    }

    func testCrosscutThroughTheFirstWaypointIsAValidTerminalCrossing() throws {
        let scene = try terminalDiagonalScene()
        let found = try measurement(try evaluate(scene, [try Support.point(12, 60), try Support.point(228, 60)]))

        XCTAssertEqual(found.color, .red)
        XCTAssertEqual(found.label, .minimumFailure)
        try Support.assertMeters(found.measuredMeters, inches: 200.0.squareRoot())
        XCTAssertEqual(found.obstructionIDs, [
            try Support.obstruction(.floorHole, "hole.a"),
            try Support.obstruction(.floorHole, "hole.b")
        ])
        XCTAssertEqual(found.segments.count, 1)
        let segment = try XCTUnwrap(found.segments.first)
        XCTAssertEqual(segment.start.x, try Support.inches(7), accuracy: 1e-12)
        XCTAssertEqual(segment.start.z, try Support.inches(65), accuracy: 1e-12)
        XCTAssertEqual(segment.end.x, try Support.inches(17), accuracy: 1e-12)
        XCTAssertEqual(segment.end.z, try Support.inches(55), accuracy: 1e-12)
    }

    /// The same diagonal crosses the route at its last waypoint when the route runs the other way.
    func testCrosscutThroughTheLastWaypointIsAValidTerminalCrossing() throws {
        let scene = try terminalDiagonalScene()
        let forward = try evaluate(scene, [try Support.point(12, 60), try Support.point(228, 60)])
        let reversed = try evaluate(scene, [try Support.point(228, 60), try Support.point(12, 60)])
        let found = try measurement(reversed)

        XCTAssertEqual(found.color, .red)
        XCTAssertEqual(found.label, .minimumFailure)
        try Support.assertMeters(found.measuredMeters, inches: 200.0.squareRoot())
        XCTAssertEqual(found.obstructionIDs, try measurement(forward).obstructionIDs)
    }

    /// The diagonal from (5, 65) to (15, 55) crosses z = 60 at x = 10, behind the route start at x = 12. It is
    /// free and short (sqrt(200) inches), but it does not cross the route. The minimum through the start station
    /// is not a corner-to-corner chord. It runs from (5, z1) on hole.a's east face to (x2, 55) on hole.b's top
    /// face, with z1 = 60 + 7k and x2 = 12 + 5/k, where k is the root of 49k^4 + 35k^3 - 35k - 25 near 0.894.
    /// Its length, 16.891483360074871 inches, comes from a 50-digit mpmath root of that quartic. A ray-cast
    /// brute force over route samples and directions gives the same value.
    func testCrosscutBehindTheRouteStartDoesNotCount() throws {
        let scene = try Support.room(floorHoles: [
            try hole("hole.a", corners: [(1, 65), (5, 65), (5, 69), (1, 69)]),
            try hole("hole.b", corners: [(15, 55), (19, 55), (19, 51), (15, 51)])
        ])
        let found = try measurement(try evaluate(scene, [try Support.point(12, 60), try Support.point(228, 60)]))

        try Support.assertMeters(found.measuredMeters, inches: 16.891483360074871)
        XCTAssertGreaterThan(found.measuredMeters, try Support.inches(200.0.squareRoot()), "the behind-start chord must not count")
        XCTAssertEqual(found.segments.count, 1)
        let segment = try XCTUnwrap(found.segments.first)
        XCTAssertEqual(segment.start.x, try Support.inches(5), accuracy: 1e-12)
        XCTAssertEqual(segment.start.z, try Support.inches(66.257324745675973559), accuracy: 1e-9)
        XCTAssertEqual(segment.end.x, try Support.inches(17.593444710406983883), accuracy: 1e-9)
        XCTAssertEqual(segment.end.z, try Support.inches(55), accuracy: 1e-12)
    }

    /// Repeated waypoints collapse to the same legs as one waypoint, so a crosscut through a repeated terminal
    /// station measures the same as one leg, whichever end is repeated.
    func testRepeatedTerminalWaypointsMeasureTheSameAsOneLeg() throws {
        let scene = try terminalDiagonalScene()
        let single = try evaluate(scene, [try Support.point(12, 60), try Support.point(228, 60)])
        let repeatedStart = try evaluate(scene, [try Support.point(12, 60), try Support.point(12, 60), try Support.point(228, 60)])
        let repeatedEnd = try evaluate(scene, [try Support.point(12, 60), try Support.point(228, 60), try Support.point(228, 60)])

        XCTAssertEqual(repeatedStart, single)
        XCTAssertEqual(repeatedEnd, single)
    }

    // MARK: Scaled two-edge counterexample

    /// Counterexample edges AB and CD in unit coordinates, with the anchor at the origin. Scaled by 13 inches
    /// and placed at (120, 60) inches, the route is a 0.013 inch leg that ends at the anchor. The leg does not
    /// cross edge AB, which crosses z = 0 at x = -0.00187 in unit coordinates, so it is clear.
    ///
    /// The through-anchor minimum is the exact stationary point of the sympy oracle, length 13 times
    /// 2.186503911720120199568114 inches. The unit coordinates of the minimum are P = (-0.00101082634656,
    /// -0.00058112585480) on AB and Q = (1.89456365520, 1.08918799689) on CD.
    ///
    /// Each obstacle is its edge extruded 0.5 unit away from the crosscut, so the crosscut is free. The
    /// disclosed value 31.611382765 inches (u = 0.2771064059618184) is not the minimum; the oracle shows dL/du
    /// is about -4377 there, so that point is not stationary.
    private let scaledScale = 13.0
    private let scaledAnchor = (x: 120.0, z: 60.0)
    private let unitA = (x: 0.8885640441239406, z: -0.6038369379024378)
    private let unitB = (x: -2.3201407856873190, z: 1.5721123857392811)
    private let unitC = (x: 3.7171730936087943, z: -2.0830161492803416)
    private let unitD = (x: 0.26385479992352145, z: 3.9273941879011220)

    private func scaled(_ x: Double, _ z: Double) throws -> RoomArchitecturalPlanPoint {
        try Support.point(scaledAnchor.x + scaledScale * x, scaledAnchor.z + scaledScale * z)
    }

    private func counterexampleScene(reversedCorners: Bool = false) throws -> RoomArchitecturalScene {
        var holeA = [
            try scaled(unitA.x, unitA.z),
            try scaled(unitB.x, unitB.z),
            try scaled(-2.6007690810665399, 1.1582914584862569),
            try scaled(0.60793574874471968, -1.017657865155462)
        ]
        var holeB = [
            try scaled(unitC.x, unitC.z),
            try scaled(unitD.x, unitD.z),
            try scaled(0.69739107735196016, 4.1764851274262116),
            try scaled(4.150709371037233, -1.833925209755252)
        ]
        if reversedCorners {
            holeA.reverse()
            holeB.reverse()
        }
        return try Support.room(floorHoles: [
            RoomArchitecturalFootprintHole(id: try Support.identifier("hole.a"), kind: .obstruction, polygonCorners: holeA),
            RoomArchitecturalFootprintHole(id: try Support.identifier("hole.b"), kind: .obstruction, polygonCorners: holeB)
        ])
    }

    private var counterexampleRoute: [(Double, Double)] { [(-0.001, 0), (0, 0)] }

    private func counterexampleWaypoints(reversed: Bool = false) throws -> [RoomArchitecturalPlanPoint] {
        let points = try counterexampleRoute.map { try scaled($0.0, $0.1) }
        return reversed ? Array(points.reversed()) : points
    }

    /// Red minimumFailure at 13 times the oracle length, owned by both edges, with the oracle witnesses.
    func testScaledCounterexampleMeasuresTheTerminalStationMinimum() throws {
        let scene = try counterexampleScene()
        let found = try measurement(try evaluate(scene, try counterexampleWaypoints()))

        XCTAssertEqual(found.color, .red)
        XCTAssertEqual(found.label, .minimumFailure)
        try Support.assertMeters(found.measuredMeters, inches: 13 * 2.186503911720120199568114)
        XCTAssertEqual(found.obstructionIDs, [
            try Support.obstruction(.floorHole, "hole.a"),
            try Support.obstruction(.floorHole, "hole.b")
        ])
        XCTAssertEqual(found.segments.count, 1)
        let segment = try XCTUnwrap(found.segments.first)
        let witnessP = try scaled(-0.001010826346559819554796791034669905664110, -0.0005811258548042911192086128843863597308986)
        let witnessQ = try scaled(1.894563655199459501832477825815427481294, 1.089187996885846331597795500964786049190)
        assertPoint(segment.start, witnessP)
        assertPoint(segment.end, witnessQ)
    }

    /// A short leg centered on the anchor, from 0.0065 inch west to 0.0065 inch east, is clear of both holes. Its
    /// east end is a terminal station whose crosscut is shorter than the anchor's: 28.422972478912664 inches against
    /// 28.424550852361563. The west end measures 28.426129088306248. The 50-digit oracle gives these lengths and the
    /// east-station witnesses, which lie on AB and CD in room inches.
    func testCenteredShortLegMeasuresTheEastStationOptimum() throws {
        let scene = try counterexampleScene()
        let found = try measurement(try evaluate(scene, [try Support.point(120 - 0.0065, 60), try Support.point(120 + 0.0065, 60)]))

        XCTAssertEqual(found.color, .red)
        XCTAssertEqual(found.label, .minimumFailure)
        try Support.assertMeters(found.measuredMeters, inches: 28.422972478912664042)
        XCTAssertEqual(found.obstructionIDs, [
            try Support.obstruction(.floorHole, "hole.a"),
            try Support.obstruction(.floorHole, "hole.b")
        ])
        XCTAssertEqual(found.segments.count, 1)
        let segment = try XCTUnwrap(found.segments.first)
        assertPoint(segment.start, try Support.point(119.989842721055816483684, 59.9904221595536465524971))
        assertPoint(segment.end, try Support.point(144.629957406231728505, 74.158347654784240699))
    }

    /// Reversing the route runs the leg from the anchor outward, so the anchor is the first waypoint.
    func testReversedRouteDirectionMeasuresTheSameCrosscut() throws {
        let scene = try counterexampleScene()
        let forward = try measurement(try evaluate(scene, try counterexampleWaypoints()))
        let reversed = try measurement(try evaluate(scene, try counterexampleWaypoints(reversed: true)))

        XCTAssertEqual(reversed.label, forward.label)
        XCTAssertEqual(reversed.color, forward.color)
        XCTAssertEqual(reversed.measuredMeters, forward.measuredMeters, accuracy: 1e-12)
        XCTAssertEqual(reversed.obstructionIDs, forward.obstructionIDs)
        XCTAssertEqual(reversed.segments.count, forward.segments.count)
    }

    /// Reversing each obstacle's corner order changes the edge parametrisation, not the obstacle.
    func testReversedObstacleCornerOrderMeasuresTheSameCrosscut() throws {
        let forward = try measurement(try evaluate(try counterexampleScene(), try counterexampleWaypoints()))
        let reversed = try measurement(try evaluate(try counterexampleScene(reversedCorners: true), try counterexampleWaypoints()))

        XCTAssertEqual(reversed.label, forward.label)
        XCTAssertEqual(reversed.measuredMeters, forward.measuredMeters, accuracy: 1e-12)
        XCTAssertEqual(reversed.obstructionIDs, forward.obstructionIDs)
    }

    /// The counterexample route with its end waypoint repeated measures the same as one leg.
    func testRepeatedCounterexampleEndWaypointMeasuresTheSameAsOneLeg() throws {
        let scene = try counterexampleScene()
        let single = try evaluate(scene, try counterexampleWaypoints())
        let repeated = try evaluate(scene, try counterexampleWaypoints() + [try scaled(0, 0)])

        XCTAssertEqual(repeated, single)
    }

    private func assertPoint(
        _ actual: RoomArchitecturalPlanPoint,
        _ expected: RoomArchitecturalPlanPoint,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(actual.x, expected.x, accuracy: 1e-9, file: file, line: line)
        XCTAssertEqual(actual.z, expected.z, accuracy: 1e-9, file: file, line: line)
    }
}
