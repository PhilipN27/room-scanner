import Foundation
import XCTest
@testable import RoomScanCore

/// Permanent deterministic regressions for scenes that the fixed-seed route differential reported. Each scene is the
/// reproduction literal from its report, so the case runs without the random generator.
final class RoomClearanceRouteSeededRegressionTests: XCTestCase {
    private typealias Harness = RoomClearanceRouteDifferentialHarness

    private func p(_ x: Double, _ z: Double) -> RoomArchitecturalPlanPoint {
        RouteSceneSupport.point(x, z)
    }

    /// Scratch sweep, seed 7, scene 1. Two round columns sit on z = 2.6416, with a 1.08585 m gap between their tangent
    /// points. A leg across the gap is collinear with the tangent chord, so the engine's closure-limit witness is that
    /// chord, and its width is 1.08585 m. The limit oracle's grid of endpoints could not reach the narrow window of
    /// crossing positions on the leg, so it rejected the witness. The explicit ordinary chords below approach the
    /// witness from above, so the witness is its infimum and the engine is right.
    func testClosureLimitWitnessAcrossAGapIsApproachedThroughTheOverlap() throws {
        let scene = try RouteSceneSupport.walledScene(
            outline: [p(-0.86995, 0.2286), p(6.556375, 0.2286), p(6.556375, 4.4577), p(-0.86995, 4.4577)],
            holes: [],
            columns: [
                try RouteSceneSupport.roundColumn("column.0", center: p(3.705225, 2.6416), diameterMeters: 0.51435),
                try RouteSceneSupport.roundColumn("column.1", center: p(5.3101875000000005, 2.6416), diameterMeters: 0.523875),
            ]
        )
        let obstacles = RoomClearanceObstacles(scene: scene)
        let waypoints = [p(4.698622299647815, 2.6416), p(4.68636336190611, 2.6416)]
        let engine = try XCTUnwrap(Harness.engineMinimum(waypoints: waypoints, obstacles: obstacles))

        XCTAssertTrue(engine.isLimitWitness)
        XCTAssertEqual(engine.lengthMeters, 1.08585, accuracy: 1e-12)
        XCTAssertTrue(
            Harness.isWitnessValid(engine, waypoints: waypoints, obstacles: obstacles),
            "the limit oracle must approach the engine's closure-limit witness"
        )

        // Independent of the oracle's search: ordinary chords through the gap approach the witness from above.
        let radiusA = 0.51435 / 2
        let radiusB = 0.523875 / 2
        for height in [1e-4, 1e-6, 1e-8] {
            let upper = 2.05 * height
            let lower = height
            let start = p(3.705225 + (radiusA * radiusA - upper * upper).squareRoot(), 2.6416 + upper)
            let end = p(5.3101875000000005 - (radiusB * radiusB - lower * lower).squareRoot(), 2.6416 - lower)
            XCTAssertTrue(
                RoomClearanceRouteBruteForce.isValidCrosscut(
                    start, end, waypoints: waypoints, shapes: obstacles.shapes, isInRoom: obstacles.isInRoom, samples: 400
                ),
                "chord at height \(height) must be a valid crosscut"
            )
            // The chord approaches the witness from above, and the excess shrinks with the height.
            let excess = RoomClearanceGeometry.distance(start, end) - engine.lengthMeters
            XCTAssertGreaterThan(excess, 0)
            XCTAssertLessThan(excess, 1e-2 * height)
        }

        guard case let .agreed(engineMeters, oracleMeters) = Harness.verdict(
            engine: engine,
            oracle: Harness.oracleMinimum(waypoints: waypoints, obstacles: obstacles),
            waypoints: waypoints,
            obstacles: obstacles
        ) else {
            return XCTFail("the closure-limit scene must agree with the sparse oracle")
        }
        XCTAssertEqual(engineMeters, oracleMeters, accuracy: 1e-6)
    }

    /// Seed 20261114, scene 7. The sparse oracle's chord is almost parallel to the leg and crosses it within 1.5e-8 m of
    /// the route's first waypoint. The ordinary check uses a 1e-9 m leg extent, so it rejects that chord by rounding
    /// alone. The engine and the oracle lengths agree. The harness must report the comparison as inconclusive, not as a
    /// failure or an agreement.
    func testNearParallelOracleChordAtTheRouteStartIsInconclusive() throws {
        let scene = try RouteSceneSupport.walledScene(
            outline: [
                p(-0.010868931263143367, 1.1459825407162967), p(8.157152044950884, 1.1459825407162967),
                p(8.157152044950884, 3.797934952989954), p(5.648282681553955, 3.797934952989954),
                p(5.648282681553955, 6.232588840246693), p(-0.010868931263143367, 6.232588840246693),
            ],
            holes: [],
            columns: [
                try RouteSceneSupport.roundColumn("column.0", center: p(3.057982390441818, 4.669627009530996), diameterMeters: 0.48372924327671596),
                try RouteSceneSupport.roundColumn("column.1", center: p(4.297403058925748, 4.669627009530996), diameterMeters: 0.756055515395714),
                try RouteSceneSupport.rectangularColumn(
                    "column.2",
                    center: p(3.577332824561969, 3.2357617091085578),
                    widthMeters: 0.7567665149137179,
                    depthMeters: 0.3830013384462016
                ),
            ]
        )
        let obstacles = RoomClearanceObstacles(scene: scene)
        let waypoints = [p(3.755804869719991, 4.669627009530996), p(3.787993503930815, 4.669627009530996)]
        let engine = try XCTUnwrap(Harness.engineMinimum(waypoints: waypoints, obstacles: obstacles))
        let oracle = try XCTUnwrap(Harness.oracleMinimum(waypoints: waypoints, obstacles: obstacles))

        XCTAssertEqual(engine.lengthMeters, oracle.lengthMeters, accuracy: 1e-12)
        XCTAssertFalse(
            Harness.isOracleChordValid(oracle, waypoints: waypoints, obstacles: obstacles),
            "the oracle chord is rejected by its own check, which is the case this regression pins"
        )
        XCTAssertEqual(
            Harness.verdict(engine: engine, oracle: oracle, waypoints: waypoints, obstacles: obstacles),
            .oracleInconclusive(engineMeters: engine.lengthMeters)
        )
    }
}
