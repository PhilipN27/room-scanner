import Foundation
import XCTest
@testable import RoomScanCore

/// A fixed-seed, fixed-count randomized whole-route differential, and controls for the harness itself.
///
/// The seed and count are constants, so the run is the same every time. Each scene is compared through
/// `RoomClearanceRouteDifferentialHarness`. A failure names the seed, the scene index, the discrepancies, and a
/// reproduction that rebuilds the scene exactly. A failing scene is then promoted to a permanent deterministic
/// regression in `RoomClearanceRouteDifferentialTests` rather than left to the random draw.
final class RoomClearanceRouteSeededDifferentialTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint
    private typealias Harness = RoomClearanceRouteDifferentialHarness

    static let seed: UInt64 = 20_261_114
    /// Each scene costs a few seconds of exhaustive oracle search, so the checked-in sweep stays modest.
    static let sceneCount = 16

    private func p(_ x: Double, _ z: Double) -> Point {
        RouteSceneSupport.point(x, z)
    }

    // MARK: Fixed-seed sweep

    func testSeededRouteDifferentialAgreesWithIndependentOracle() throws {
        let specs = try RoomClearanceRouteSeededScenes.generate(seed: Self.seed, count: Self.sceneCount)
        XCTAssertEqual(specs.count, Self.sceneCount)

        var tally = Tally()
        var failures: [String] = []
        for spec in specs {
            let obstacles = RoomClearanceObstacles(scene: try spec.scene())
            let engine = Harness.engineMinimum(waypoints: spec.waypoints, obstacles: obstacles)
            let oracle = Harness.oracleMinimum(waypoints: spec.waypoints, obstacles: obstacles)
            let verdict = Harness.verdict(engine: engine, oracle: oracle, waypoints: spec.waypoints, obstacles: obstacles)
            tally.record(verdict, closureLimit: engine?.isLimitWitness ?? false)
            if case let .failed(reasons) = verdict {
                failures.append(report(spec, reasons: reasons, engine: engine, oracle: oracle))
            }
        }

        print("route-seeded-differential seed=\(Self.seed) scenes=\(specs.count) \(tally.summary)")
        XCTAssertTrue(failures.isEmpty, failures.joined(separator: "\n\n"))
        // The sweep must compare real crosscuts, not only report inconclusive oracles.
        XCTAssertGreaterThanOrEqual(tally.agreed, Self.sceneCount / 2, tally.summary)
        // Closure-limit witnesses go through the limit dispatch and must be reached by the fixed seed.
        XCTAssertGreaterThanOrEqual(tally.closureLimit, 1, tally.summary)
    }

    func testGeneratorIsDeterministicAndBounded() throws {
        let first = try RoomClearanceRouteSeededScenes.generate(seed: Self.seed, count: Self.sceneCount)
        let second = try RoomClearanceRouteSeededScenes.generate(seed: Self.seed, count: Self.sceneCount)
        XCTAssertEqual(first, second)
        let otherSeed = try RoomClearanceRouteSeededScenes.generate(seed: Self.seed + 1, count: 4)
        XCTAssertNotEqual(Array(first.prefix(4)), otherSeed, "a different seed must draw different scenes")

        for spec in first {
            XCTAssertTrue((2...4).contains(spec.waypoints.count), "scene \(spec.index) has \(spec.waypoints.count) waypoints")
            XCTAssertTrue((1...4).contains(spec.holes.count + spec.columns.count), "scene \(spec.index) obstacle count")
            XCTAssertNoThrow(try spec.scene(), "scene \(spec.index) must pass the production scene model")
        }
    }

    // MARK: Harness controls

    /// The witness is checked before any comparison, so an invalid ordinary witness fails even with no oracle result.
    func testInvalidOrdinaryWitnessFailsBeforeAnyComparison() throws {
        let obstacles = RoomClearanceObstacles(scene: try turnBackScene())
        let waypoints = [p(-2, -1), p(0, 0.65), p(-2, -0.9)]
        let bogus = RoomClearanceCrosscut.Result(
            lengthMeters: 1,
            owners: [],
            segment: RoomClearanceSegment(start: p(-3, 0), end: p(-2, 0)),
            lowerBoundMeters: 1,
            upperBoundMeters: 1,
            isLimitWitness: false
        )

        let verdict = Harness.verdict(engine: bogus, oracle: nil, waypoints: waypoints, obstacles: obstacles)

        guard case let .failed(reasons) = verdict else {
            return XCTFail("an invalid ordinary witness must fail, got \(verdict)")
        }
        XCTAssertTrue(reasons.joined().contains("witness"), reasons.joined(separator: "\n"))
    }

    /// The same segment is a valid closure limit only when it is checked as one. Dispatch follows `isLimitWitness`.
    func testClosureLimitWitnessIsDispatchedToTheLimitOracle() throws {
        let obstacles = RoomClearanceObstacles(scene: try alignedColumnsScene())
        let waypoints = [p(-0.5, 0), p(0.5, 0)]
        let segment = RoomClearanceSegment(start: p(-0.6, 0), end: p(0.6, 0))

        let limit = RoomClearanceCrosscut.Result(
            lengthMeters: 1.2,
            owners: [],
            segment: segment,
            lowerBoundMeters: 1.2,
            upperBoundMeters: 1.2,
            isLimitWitness: true
        )
        XCTAssertEqual(
            Harness.verdict(engine: limit, oracle: nil, waypoints: waypoints, obstacles: obstacles),
            .oracleInconclusive(engineMeters: 1.2)
        )

        let ordinary = RoomClearanceCrosscut.Result(
            lengthMeters: 1.2,
            owners: [],
            segment: segment,
            lowerBoundMeters: 1.2,
            upperBoundMeters: 1.2,
            isLimitWitness: false
        )
        guard case .failed = Harness.verdict(engine: ordinary, oracle: nil, waypoints: waypoints, obstacles: obstacles) else {
            return XCTFail("a collinear segment is not an ordinary crosscut and must fail the ordinary check")
        }
    }

    /// With the witness valid and no oracle crosscut, the comparison is inconclusive, not a failure.
    func testValidWitnessWithNoOracleCrosscutIsInconclusive() throws {
        let obstacles = RoomClearanceObstacles(scene: try twoHoleScene())
        let waypoints = [p(-2, 0), p(2, 0)]
        let engine = try XCTUnwrap(Harness.engineMinimum(waypoints: waypoints, obstacles: obstacles))

        XCTAssertEqual(engine.lengthMeters, 1, accuracy: 1e-9)
        XCTAssertEqual(
            Harness.verdict(engine: engine, oracle: nil, waypoints: waypoints, obstacles: obstacles),
            .oracleInconclusive(engineMeters: engine.lengthMeters)
        )
    }

    /// An engine that finds nothing is a failure when the oracle finds a valid crosscut.
    func testEngineMissingAValidOracleCrosscutFails() throws {
        let obstacles = RoomClearanceObstacles(scene: try twoHoleScene())
        let waypoints = [p(-2, 0), p(2, 0)]
        let oracle = try XCTUnwrap(Harness.oracleMinimum(waypoints: waypoints, obstacles: obstacles))

        guard case let .failed(reasons) = Harness.verdict(engine: nil, oracle: oracle, waypoints: waypoints, obstacles: obstacles) else {
            return XCTFail("an engine that misses a valid oracle crosscut must fail")
        }
        XCTAssertTrue(reasons.joined().contains("found no crosscut"), reasons.joined(separator: "\n"))
    }

    /// A longer valid engine witness loses to the oracle's shorter valid crosscut in both comparison directions.
    func testOracleShorterValidCrosscutFailsALongerEngineWitness() throws {
        let obstacles = RoomClearanceObstacles(scene: try twoHoleScene())
        let waypoints = [p(-2, 0), p(2, 0)]
        let oracle = try XCTUnwrap(Harness.oracleMinimum(waypoints: waypoints, obstacles: obstacles))
        let diagonal = RoomClearanceCrosscut.Result(
            lengthMeters: 2.0.squareRoot(),
            owners: [],
            segment: RoomClearanceSegment(start: p(-1, 0.5), end: p(0, -0.5)),
            lowerBoundMeters: 2.0.squareRoot(),
            upperBoundMeters: 2.0.squareRoot(),
            isLimitWitness: false
        )

        guard case let .failed(reasons) = Harness.verdict(engine: diagonal, oracle: oracle, waypoints: waypoints, obstacles: obstacles) else {
            return XCTFail("a longer valid engine witness must fail against a shorter valid oracle crosscut")
        }
        XCTAssertTrue(reasons.joined().contains("shorter valid crosscut"), reasons.joined(separator: "\n"))
        XCTAssertTrue(reasons.joined().contains("above the oracle minimum"), reasons.joined(separator: "\n"))
    }

    /// An oracle chord that fails the ordinary validity check cannot be compared, so the result is inconclusive. It is
    /// not an engine defect, and it is not an agreement either.
    func testOracleChordFailingItsOwnCheckIsInconclusive() throws {
        let obstacles = RoomClearanceObstacles(scene: try turnBackScene())
        let waypoints = [p(-2, -1), p(0, 0.65), p(-2, -0.9)]
        let engine = try XCTUnwrap(Harness.engineMinimum(waypoints: waypoints, obstacles: obstacles))
        let bogus = RoomClearanceRouteBruteForce.Outcome(
            lengthMeters: 0.5,
            station: p(0, 0),
            direction: p(1, 0),
            first: p(0, 0),
            second: p(0.5, 0)
        )

        XCTAssertEqual(
            Harness.verdict(engine: engine, oracle: bogus, waypoints: waypoints, obstacles: obstacles),
            .oracleInconclusive(engineMeters: engine.lengthMeters)
        )
    }

    /// The engine's reported length must equal its witness's length, so a witness cannot carry a different width.
    func testEngineLengthMismatchingItsWitnessFails() throws {
        let obstacles = RoomClearanceObstacles(scene: try turnBackScene())
        let waypoints = [p(-2, -1), p(0, 0.65), p(-2, -0.9)]
        let engine = try XCTUnwrap(Harness.engineMinimum(waypoints: waypoints, obstacles: obstacles))
        let inflated = RoomClearanceCrosscut.Result(
            lengthMeters: engine.lengthMeters + 1e-3,
            owners: engine.owners,
            segment: engine.segment,
            lowerBoundMeters: engine.lowerBoundMeters,
            upperBoundMeters: engine.upperBoundMeters,
            isLimitWitness: engine.isLimitWitness
        )

        guard case let .failed(reasons) = Harness.verdict(engine: inflated, oracle: nil, waypoints: waypoints, obstacles: obstacles) else {
            return XCTFail("a reported length that differs from the witness must fail")
        }
        XCTAssertTrue(reasons.joined().contains("measures"), reasons.joined(separator: "\n"))
    }

    // MARK: Scenes

    /// The 8 by 6 meter default room with the triangular obstruction and the 0.6 m center column of the turn-back scene.
    private func turnBackScene() throws -> RoomArchitecturalScene {
        let triangle: (name: String, corners: [Point]) = ("hole.triangle", [p(-3, 1.1), p(3, 1.1), p(0, 2.2)])
        let column = try RouteSceneSupport.roundColumn("column.center", center: p(0, 0), diameterMeters: 0.6)
        return try RouteSceneSupport.scene(holes: [triangle], columns: [column])
    }

    /// Two round columns, centers at (-1, 0) and (1, 0), diameter 0.8 m. Their axis chord is the closure limit 1.2 m.
    private func alignedColumnsScene() throws -> RoomArchitecturalScene {
        let left = try RouteSceneSupport.roundColumn("column.left", center: p(-1, 0), diameterMeters: 0.8)
        let right = try RouteSceneSupport.roundColumn("column.right", center: p(1, 0), diameterMeters: 0.8)
        return try RouteSceneSupport.scene(columns: [left, right])
    }

    /// Two square holes, one above and one below the route line z = 0, with a 1 m corridor between their facing edges.
    private func twoHoleScene() throws -> RoomArchitecturalScene {
        let upper: (name: String, corners: [Point]) = ("hole.a", RouteSceneSupport.rectangle(minX: -1, minZ: 0.5, maxX: 0, maxZ: 1))
        let lower: (name: String, corners: [Point]) = ("hole.b", RouteSceneSupport.rectangle(minX: -1, minZ: -1, maxX: 0, maxZ: -0.5))
        return try RouteSceneSupport.scene(holes: [upper, lower])
    }

    // MARK: Reporting

    private struct Tally {
        var agreed = 0
        var inconclusive = 0
        var noCrosscut = 0
        var failed = 0
        /// Scenes whose engine witness is a closure-limit segment rather than an ordinary crosscut.
        var closureLimit = 0

        mutating func record(_ verdict: RoomClearanceRouteDifferentialHarness.Verdict, closureLimit isLimit: Bool) {
            if isLimit {
                closureLimit += 1
            }
            switch verdict {
            case .agreed:
                agreed += 1
            case .oracleInconclusive:
                inconclusive += 1
            case .noCrosscut:
                noCrosscut += 1
            case .failed:
                failed += 1
            }
        }

        var summary: String {
            "agreed=\(agreed) oracleInconclusive=\(inconclusive) noCrosscut=\(noCrosscut) failed=\(failed) closureLimitWitnesses=\(closureLimit)"
        }
    }

    private func report(
        _ spec: RoomClearanceRouteSeededScenes.Spec,
        reasons: [String],
        engine: RoomClearanceCrosscut.Result?,
        oracle: RoomClearanceRouteBruteForce.Outcome?
    ) -> String {
        var lines = ["seed \(spec.seed), scene \(spec.index) failed:"]
        lines += reasons.map { "  - \($0)" }
        if let engine {
            lines.append("  engine: \(engine.lengthMeters) m, isLimitWitness=\(engine.isLimitWitness), owners=\(engine.owners)")
        } else {
            lines.append("  engine: nil")
        }
        if let oracle {
            lines.append("  oracle: \(oracle.lengthMeters) m")
        } else {
            lines.append("  oracle: nil")
        }
        lines.append("  reproduction:")
        lines += spec.reproduction.split(separator: "\n").map { "    \($0)" }
        return lines.joined(separator: "\n")
    }
}
