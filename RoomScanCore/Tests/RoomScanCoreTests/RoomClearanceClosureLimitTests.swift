import Foundation
import XCTest
@testable import RoomScanCore

/// Closure-limit crosscuts: a public-route width is the infimum of valid crosscuts, and that infimum can be a
/// collinear segment on a leg's supporting line that valid crosscuts approach. These tests check the engine's
/// limit witnesses, their owners and band, and the independent limit oracle. Whole-route comparisons against the
/// station and angle brute force live in `RoomClearanceRouteDifferentialTests`.
final class RoomClearanceClosureLimitTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint

    private func p(_ x: Double, _ z: Double) -> Point {
        RouteSceneSupport.point(x, z)
    }

    private func alignedColumns(first: String, second: String) throws -> [RoomArchitecturalColumn] {
        let left = try RouteSceneSupport.roundColumn("column.left", center: p(-1, 0), diameterMeters: 0.8)
        let right = try RouteSceneSupport.roundColumn("column.right", center: p(1, 0), diameterMeters: 0.8)
        let byName = ["column.left": left, "column.right": right]
        return [try XCTUnwrap(byName[first]), try XCTUnwrap(byName[second])]
    }

    private func engineResult(
        _ scene: RoomArchitecturalScene,
        _ waypoints: [Point]
    ) throws -> RoomClearanceCrosscut.Result? {
        let obstacles = RoomClearanceObstacles(scene: scene)
        let legs = zip(waypoints, waypoints.dropFirst()).map { RoomClearanceCrosscut.Leg(from: $0.0, to: $0.1) }
        return RoomClearanceCrosscut.minimum(legs: legs, shapes: obstacles.shapes, isInRoom: obstacles.isInRoom)
    }

    // MARK: Aligned round columns

    func testAlignedColumnsReturnTheInfimumAsAmberWarningWithLimitWitness() throws {
        let scene = try RouteSceneSupport.scene(columns: alignedColumns(first: "column.left", second: "column.right"))
        let result = try RouteSceneSupport.evaluate(scene, [p(-0.5, 0), p(0.5, 0)])
        let measurement = try XCTUnwrap(result.measurement)

        XCTAssertEqual(measurement.measuredMeters, 1.2, accuracy: 1e-9)
        XCTAssertEqual(measurement.color, .amber)
        XCTAssertEqual(measurement.label, .warning)
        XCTAssertEqual(measurement.obstructionIDs.map(\.identifier.rawValue), ["column.left", "column.right"])
        let segment = try XCTUnwrap(measurement.segments.first)
        XCTAssertEqual(segment.start.x, -0.6, accuracy: 1e-9)
        XCTAssertEqual(segment.end.x, 0.6, accuracy: 1e-9)
        XCTAssertEqual(segment.start.z, 0, accuracy: 1e-12)
        XCTAssertEqual(segment.end.z, 0, accuracy: 1e-12)
        XCTAssertLessThan(segment.start.x, segment.end.x, "The witness is normalized in (x, z) order.")
    }

    func testAlignedColumnsEngineReportsItsWitnessAsALimitWithAnEnclosure() throws {
        let scene = try RouteSceneSupport.scene(columns: alignedColumns(first: "column.left", second: "column.right"))
        let result = try XCTUnwrap(engineResult(scene, [p(-0.5, 0), p(0.5, 0)]))

        XCTAssertTrue(result.isLimitWitness)
        XCTAssertEqual(result.lengthMeters, 1.2, accuracy: 1e-9)
        XCTAssertLessThanOrEqual(result.lowerBoundMeters, result.lengthMeters)
        XCTAssertLessThanOrEqual(result.lengthMeters, result.upperBoundMeters)
        XCTAssertGreaterThan(abs(result.lengthMeters - 1.2232174907), 1e-3, "The former 1.2232 m false green must be gone.")
    }

    func testAlignedColumnsResultDoesNotDependOnColumnOrder() throws {
        let forward = try RouteSceneSupport.scene(columns: alignedColumns(first: "column.left", second: "column.right"))
        let reversed = try RouteSceneSupport.scene(columns: alignedColumns(first: "column.right", second: "column.left"))
        let waypoints = [p(-0.5, 0), p(0.5, 0)]

        XCTAssertEqual(try RouteSceneSupport.evaluate(forward, waypoints), try RouteSceneSupport.evaluate(reversed, waypoints))
    }

    func testAlignedColumnsLimitHoldsForAMicrometerShiftedColumn() throws {
        let left = try RouteSceneSupport.roundColumn("column.left", center: p(-1, 1e-6), diameterMeters: 0.8)
        let right = try RouteSceneSupport.roundColumn("column.right", center: p(1, 0), diameterMeters: 0.8)
        let scene = try RouteSceneSupport.scene(columns: [left, right])
        let measurement = try XCTUnwrap(RouteSceneSupport.evaluate(scene, [p(-0.5, 0), p(0.5, 0)]).measurement)

        // Shifting one center by 1 micrometer moves the limit by far less than the 1 mm band margin and never raises it.
        XCTAssertLessThanOrEqual(measurement.measuredMeters, 1.2 + 1e-9)
        XCTAssertGreaterThan(measurement.measuredMeters, 1.2 - 1e-5)
    }

    // MARK: Limit oracle

    func testLimitOracleAcceptsTheAlignedInfimumAndRejectsOffLineOrUnsupportedSegments() throws {
        let scene = try RouteSceneSupport.scene(columns: alignedColumns(first: "column.left", second: "column.right"))
        let obstacles = RoomClearanceObstacles(scene: scene)
        let waypoints = [p(-0.5, 0), p(0.5, 0)]

        func witness(_ first: Point, _ second: Point) -> Bool {
            RoomClearanceRouteBruteForce.isLimitWitness(
                first,
                second,
                waypoints: waypoints,
                shapes: obstacles.shapes,
                isInRoom: obstacles.isInRoom
            )
        }

        XCTAssertTrue(witness(p(-0.6, 0), p(0.6, 0)), "The tangent-point segment is the infimum.")
        XCTAssertFalse(witness(p(-0.6, 0.01), p(0.6, 0.01)), "A segment off the route line is not a limit of this leg.")
        XCTAssertFalse(witness(p(-0.6, 0), p(0.3, 0)), "An endpoint in free space is not a boundary limit.")
        XCTAssertFalse(witness(p(-0.9, 0), p(0.6, 0)), "A segment that runs inside a column is not free.")
    }

    // MARK: Diagonal limits share the uncertainty pipeline

    func testDiagonalAlignedColumnsKeepTheRootUncertaintyEnclosure() throws {
        let cosine = 3.0.squareRoot() / 2
        let left = try RouteSceneSupport.roundColumn("column.left", center: p(-cosine, -0.5), diameterMeters: 0.8)
        let right = try RouteSceneSupport.roundColumn("column.right", center: p(cosine, 0.5), diameterMeters: 0.8)
        let scene = try RouteSceneSupport.scene(columns: [left, right])
        let result = try XCTUnwrap(engineResult(scene, [p(-0.5 * cosine, -0.25), p(0.5 * cosine, 0.25)]))

        XCTAssertTrue(result.isLimitWitness)
        XCTAssertEqual(result.lengthMeters, 1.2, accuracy: 1e-9)
        XCTAssertLessThan(result.lowerBoundMeters, result.upperBoundMeters, "A circle endpoint off the axes keeps its rounding bound.")
        XCTAssertLessThanOrEqual(result.lowerBoundMeters, 1.2 + 1e-9)
        XCTAssertGreaterThanOrEqual(result.upperBoundMeters, 1.2 - 1e-9)
    }

    func testDiagonalLimitStraddlingAThresholdFailsClosed() throws {
        // A limit of 48 inches, within rounding, must not decide the green band, exactly as an ordinary width.
        let thresholdMeters = RoomClearanceThresholds.publicRouteOptimalMeters
        let half = (thresholdMeters + 0.8) / 2
        let cosine = 3.0.squareRoot() / 2
        let left = try RouteSceneSupport.roundColumn("column.left", center: p(-half * cosine, -half / 2), diameterMeters: 0.8)
        let right = try RouteSceneSupport.roundColumn("column.right", center: p(half * cosine, half / 2), diameterMeters: 0.8)
        let scene = try RouteSceneSupport.scene(columns: [left, right])
        let result = try RouteSceneSupport.evaluate(scene, [p(-0.5 * cosine, -0.25), p(0.5 * cosine, 0.25)])

        XCTAssertNil(result.measurement)
        XCTAssertEqual(result.diagnostics.map(\.reason), [.uncertainWidth])
    }

    // MARK: Ordinary crosscuts stay ordinary

    func testOrdinaryTurnBackWidthIsNotReportedAsALimit() throws {
        let triangle: (name: String, corners: [Point]) = ("hole.triangle", [p(-3, 1.1), p(3, 1.1), p(0, 2.2)])
        let column = try RouteSceneSupport.roundColumn("column.center", center: p(0, 0), diameterMeters: 0.6)
        let scene = try RouteSceneSupport.scene(holes: [triangle], columns: [column])
        let result = try XCTUnwrap(engineResult(scene, [p(-2, -1), p(0, 0.65), p(-2, -0.9)]))

        XCTAssertFalse(result.isLimitWitness)
        XCTAssertEqual(result.lengthMeters, 0.8, accuracy: 1e-9)
    }

    // MARK: Two-sided facing obstructions and one-sided approaches

    func testFacingEdgesOnTheRouteLineFormALimitOfTheirGap() throws {
        let left: (name: String, corners: [Point]) = ("hole.left", RouteSceneSupport.rectangle(minX: -3, minZ: -1, maxX: -1, maxZ: 1))
        let right: (name: String, corners: [Point]) = ("hole.right", RouteSceneSupport.rectangle(minX: 1, minZ: -1, maxX: 3, maxZ: 1))
        let scene = try RouteSceneSupport.scene(holes: [left, right])
        let result = try RouteSceneSupport.evaluate(scene, [p(-0.5, 0), p(0.5, 0)])
        let measurement = try XCTUnwrap(result.measurement)

        XCTAssertEqual(measurement.measuredMeters, 2, accuracy: 1e-9)
        XCTAssertEqual(measurement.color, .green)
        XCTAssertEqual(measurement.obstructionIDs.map(\.identifier.rawValue), ["hole.left", "hole.right"])
    }

    func testFacingFlushEdgesOnOneSideOnlyHaveNoLimit() throws {
        // Both faces stand above the route line, so no valid crosscut crosses the route. The gap must not turn green.
        let left: (name: String, corners: [Point]) = ("hole.left", RouteSceneSupport.rectangle(minX: -3, minZ: 0, maxX: -1, maxZ: 1))
        let right: (name: String, corners: [Point]) = ("hole.right", RouteSceneSupport.rectangle(minX: 1, minZ: 0, maxX: 3, maxZ: 1))
        let scene = try RouteSceneSupport.scene(holes: [left, right])
        let result = try RouteSceneSupport.evaluate(scene, [p(-0.5, 0), p(0.5, 0)])

        XCTAssertNil(result.measurement, "A one-sided approach is not a limit, so the route has no measured width.")
        XCTAssertFalse(result.diagnostics.isEmpty)
    }

    func testCircleAndWallFaceLimitIsAGreenWidthBetweenThem() throws {
        let column = try RouteSceneSupport.roundColumn("column.left", center: p(-1, 0), diameterMeters: 0.8)
        let wall: (name: String, corners: [Point]) = ("hole.wall", RouteSceneSupport.rectangle(minX: 1, minZ: -1, maxX: 2, maxZ: 1))
        let scene = try RouteSceneSupport.scene(holes: [wall], columns: [column])
        let measurement = try XCTUnwrap(RouteSceneSupport.evaluate(scene, [p(-0.5, 0), p(0.5, 0)]).measurement)

        XCTAssertEqual(measurement.measuredMeters, 1.6, accuracy: 1e-9)
        XCTAssertEqual(measurement.color, .green)
        XCTAssertEqual(measurement.obstructionIDs.map(\.identifier.rawValue), ["column.left", "hole.wall"])
    }

    // MARK: Intervening obstructions and collinear edges

    func testInterveningColumnLimitRunsBetweenTheNearestTangentPoints() throws {
        let left = try RouteSceneSupport.roundColumn("column.left", center: p(-1, 0), diameterMeters: 0.8)
        let small = try RouteSceneSupport.roundColumn("column.small", center: p(0.4, 0), diameterMeters: 0.2)
        let right = try RouteSceneSupport.roundColumn("column.right", center: p(1, 0), diameterMeters: 0.8)
        let scene = try RouteSceneSupport.scene(columns: [left, small, right])
        let result = try XCTUnwrap(engineResult(scene, [p(-0.5, 0), p(-0.2, 0)]))

        XCTAssertTrue(result.isLimitWitness)
        XCTAssertEqual(result.lengthMeters, 0.9, accuracy: 1e-9)
        XCTAssertEqual(result.owners.map(\.identifier.rawValue), ["column.left", "column.small"])

        let measurement = try XCTUnwrap(RouteSceneSupport.evaluate(scene, [p(-0.5, 0), p(-0.2, 0)]).measurement)
        XCTAssertEqual(measurement.measuredMeters, 0.9, accuracy: 1e-9)
        XCTAssertEqual(measurement.color, .red, "0.9 m is 35.4 inches, below the 36 inch minimum")
    }

    /// The left wall's top edge and the right wall's bottom edge lie on the route line, one on each side of the gap.
    /// The gap is a limit from both sides, so it measures 2 m green rather than being skipped as collinear.
    func testStaggeredCollinearEdgesFormALimitOfTheirGap() throws {
        let left: (name: String, corners: [Point]) = ("hole.left", RouteSceneSupport.rectangle(minX: -3, minZ: -1, maxX: -1, maxZ: 0))
        let right: (name: String, corners: [Point]) = ("hole.right", RouteSceneSupport.rectangle(minX: 1, minZ: 0, maxX: 3, maxZ: 1))
        let scene = try RouteSceneSupport.scene(holes: [left, right])
        let measurement = try XCTUnwrap(RouteSceneSupport.evaluate(scene, [p(-0.5, 0), p(0.5, 0)]).measurement)

        XCTAssertEqual(measurement.measuredMeters, 2, accuracy: 1e-9)
        XCTAssertEqual(measurement.color, .green)
        XCTAssertEqual(measurement.obstructionIDs.map(\.identifier.rawValue), ["hole.left", "hole.right"])
    }

    /// A collinear interior waypoint splits the aligned gap across two legs, and both legs reach the same limit. The
    /// tie must report one limit with the same owners, not two.
    func testAlignedLimitAcrossAnInteriorCollinearWaypointHasOneSortedOwnerSet() throws {
        let scene = try RouteSceneSupport.scene(columns: alignedColumns(first: "column.right", second: "column.left"))
        let result = try XCTUnwrap(engineResult(scene, [p(-0.5, 0), p(0, 0), p(0.5, 0)]))

        XCTAssertTrue(result.isLimitWitness)
        XCTAssertEqual(result.lengthMeters, 1.2, accuracy: 1e-9)
        XCTAssertEqual(result.owners.map(\.identifier.rawValue), ["column.left", "column.right"])
    }

    /// Lengths just above and below the 48 inch optimal threshold, one nanometer away, are decided rather than
    /// uncertain, because the rounding bound on a circle endpoint is 1e-12 m.
    func testDiagonalLimitOutsideTheRoundingBandIsDecidedOnBothSides() throws {
        let thresholdMeters = RoomClearanceThresholds.publicRouteOptimalMeters
        let cosine = 3.0.squareRoot() / 2
        let route = [p(-0.5 * cosine, -0.25), p(0.5 * cosine, 0.25)]

        func diagonalColumns(limitMeters: Double) throws -> RoomArchitecturalScene {
            let half = (limitMeters + 0.8) / 2
            let left = try RouteSceneSupport.roundColumn("column.left", center: p(-half * cosine, -half / 2), diameterMeters: 0.8)
            let right = try RouteSceneSupport.roundColumn("column.right", center: p(half * cosine, half / 2), diameterMeters: 0.8)
            return try RouteSceneSupport.scene(columns: [left, right])
        }

        let above = try RouteSceneSupport.evaluate(try diagonalColumns(limitMeters: thresholdMeters + 1e-9), route)
        XCTAssertEqual(above.measurement?.color, .green)
        let below = try RouteSceneSupport.evaluate(try diagonalColumns(limitMeters: thresholdMeters - 1e-9), route)
        XCTAssertEqual(below.measurement?.color, .amber)
    }
}
