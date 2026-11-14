import Foundation
import XCTest
@testable import RoomScanCore

/// Scheduled scene families for the seeded differential, drawn from the same seed as the random sweep.
///
/// Three families extend `RoomClearanceRouteSeededDifferentialTests.seed` (20261114). Each one draws its parameters
/// from a `RoomClearanceRouteRandom` built on that seed, and it adds a fixed schedule on top, so the families are
/// deterministic. They are kept apart from the random sweep, so the scenes that sweep draws do not change.
///
/// - Short overlap: an aligned pair of round columns, with a short route leg inside the gap at a random station. The
///   leg's projection overlaps the gap's limit, so the width is the 1.2 m limit between the columns.
/// - Logarithmic shallow edge: a shallow wedge with half-height 10^-u beside a route, for u on a fixed schedule that
///   includes 1e-8 and 1e-9, and for one seeded draw. The width is the 0.83 m rectangle or 0.91 m round infimum.
/// - Ten-offset near alignment: an aligned pair whose second column is offset in z by each of ten offsets. The width
///   stays the 1.2 m limit, because the change is of second order in the offset.
///
/// Each scene carries an independently derived expected width and owners. The sparse oracle may certify a scene, or
/// report it `oracleInconclusive`. Agreement and inconclusive counts are kept apart, and the analytic value is checked
/// in both cases.
final class RoomClearanceRouteFamilyDifferentialTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint
    private typealias Harness = RoomClearanceRouteDifferentialHarness

    private static let seed = RoomClearanceRouteSeededDifferentialTests.seed
    private static let nearAlignmentOffsets = [0.0, 1e-12, 5e-10, 1e-9, 1.5e-9, 2e-9, 1e-8, 1e-7, 1e-6, 2e-6]
    private static let shallowExponents: [Double] = [2, 4, 6, 8, 9]
    private static let randomShallowExponentCount = 1

    private enum Family: String, CaseIterable {
        case shortOverlap
        case logarithmicShallowEdge
        case tenOffsetNearAlignment
    }

    private struct FamilyScene {
        let family: Family
        let label: String
        let scene: RoomArchitecturalScene
        let waypoints: [Point]
        let expectedMeters: Double
        let accuracy: Double
        /// True for a red minimum failure below the threshold, and false for an amber warning at 1.2 m.
        let isRed: Bool
        let expectedOwners: [String]
    }

    private struct Tally {
        var agreed = 0
        var inconclusive = 0
        var noCrosscut = 0
        var failed = 0
        /// Wall time of the engine and oracle runs and their comparison, for the family.
        var seconds = 0.0

        mutating func record(_ verdict: Harness.Verdict, seconds elapsed: Double) {
            seconds += elapsed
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

        var total: Int {
            agreed + inconclusive + noCrosscut + failed
        }

        var summary: String {
            "scenes=\(total) agreed=\(agreed) oracleInconclusive=\(inconclusive) noCrosscut=\(noCrosscut) failed=\(failed) seconds=\(Int(seconds))"
        }
    }

    private func p(_ x: Double, _ z: Double) -> Point {
        RouteSceneSupport.point(x, z)
    }

    // MARK: Families

    func testScheduledFamiliesMatchTheirAnalyticWidthsAndOwners() throws {
        let specs = try Self.scenes()
        for spec in specs {
            let measurement = try XCTUnwrap(
                RouteSceneSupport.evaluate(spec.scene, spec.waypoints).measurement,
                spec.label
            )
            XCTAssertEqual(measurement.measuredMeters, spec.expectedMeters, accuracy: spec.accuracy, spec.label)
            if spec.isRed {
                XCTAssertEqual(measurement.color, .red, spec.label)
                XCTAssertEqual(measurement.label, .minimumFailure, spec.label)
            } else {
                XCTAssertEqual(measurement.color, .amber, spec.label)
                XCTAssertEqual(measurement.label, .warning, spec.label)
            }
            XCTAssertEqual(measurement.obstructionIDs.map(\.identifier.rawValue), spec.expectedOwners, spec.label)
        }

        // Each scene's engine and oracle comparison is independent and reads no shared state, so the scenes run in
        // parallel. Results are assertion-checked below, on the test thread.
        var verdicts = [Harness.Verdict?](repeating: nil, count: specs.count)
        var seconds = [Double](repeating: 0, count: specs.count)
        let lock = NSLock()
        let wallStart = Date()
        DispatchQueue.concurrentPerform(iterations: specs.count) { index in
            let spec = specs[index]
            let started = Date()
            let obstacles = RoomClearanceObstacles(scene: spec.scene)
            let engine = Harness.engineMinimum(waypoints: spec.waypoints, obstacles: obstacles)
            let verdict = Self.familyVerdict(engine: engine, spec: spec, obstacles: obstacles)
            let elapsed = Date().timeIntervalSince(started)
            lock.lock()
            verdicts[index] = verdict
            seconds[index] = elapsed
            lock.unlock()
        }
        let wallSeconds = Date().timeIntervalSince(wallStart)

        var tallies: [Family: Tally] = [:]
        for (index, spec) in specs.enumerated() {
            let verdict = try XCTUnwrap(verdicts[index], spec.label)
            tallies[spec.family, default: Tally()].record(verdict, seconds: seconds[index])
            if case let .failed(reasons) = verdict {
                XCTFail("\(spec.label): \(reasons.joined(separator: "; "))")
            }
        }

        for family in Family.allCases {
            let tally = tallies[family, default: Tally()]
            print("route-family-differential \(family.rawValue) seed=\(Self.seed) \(tally.summary)")
            XCTAssertGreaterThan(tally.total, 0, "family \(family.rawValue) has no scenes")
        }
        print("route-family-differential wall seconds=\(Int(wallSeconds)) scenes=\(specs.count)")
    }

    /// The harness verdict, with one family rule. A closure-limit witness that the sparse oracle cannot validate is
    /// `oracleInconclusive`, not a failure. The oracle's limit check accepts a sample only when it lies more than 1e-9 m
    /// from every boundary, and these scenes have features that small: shallow edges of 1e-8 m and 1e-9 m, and offsets
    /// of 5e-10 m to 1e-7 m between aligned columns. The analytic width and owners still decide each such scene. The
    /// engine witness is checked once, and the same result feeds the comparison.
    private static func familyVerdict(
        engine: Harness.Engine?,
        spec: FamilyScene,
        obstacles: RoomClearanceObstacles
    ) -> Harness.Verdict {
        let witnessIsValid = engine.map { Harness.isWitnessValid($0, waypoints: spec.waypoints, obstacles: obstacles) }
        if let engine, engine.isLimitWitness, witnessIsValid == false {
            return .oracleInconclusive(engineMeters: engine.lengthMeters)
        }
        let oracle = Harness.oracleMinimum(waypoints: spec.waypoints, obstacles: obstacles)
        return Harness.verdict(
            engine: engine,
            oracle: oracle,
            waypoints: spec.waypoints,
            obstacles: obstacles,
            witnessIsValid: witnessIsValid
        )
    }

    /// Scenes for every family, in family order. Each family uses its own draw from the seed.
    private static func scenes() throws -> [FamilyScene] {
        var result: [FamilyScene] = []

        var overlap = RoomClearanceRouteRandom(seed: seed)
        for index in 0..<6 {
            let length = pow(10, overlap.uniform(-4, -2))
            let start = overlap.uniform(-0.59, 0.59 - length)
            let z = overlap.uniform(-0.5, 0.5)
            result.append(FamilyScene(
                family: .shortOverlap,
                label: "short overlap \(index) length=\(length) start=\(start)",
                scene: try alignedScene(z: z, rightOffset: 0),
                waypoints: [point(start, z), point(start + length, z)],
                expectedMeters: 1.2,
                accuracy: 1e-9,
                isRed: false,
                expectedOwners: ["column.left", "column.right"]
            ))
        }

        var shallow = RoomClearanceRouteRandom(seed: seed &+ 1)
        let exponents = shallowExponents + (0..<randomShallowExponentCount).map { _ in shallow.uniform(2, 9) }
        for exponent in exponents {
            let halfHeight = pow(10, -exponent)
            let rect = try RouteSceneSupport.rectangularColumn(
                "column.rect",
                center: point(2.625, 2.875),
                widthMeters: 0.21,
                depthMeters: 0.49
            )
            let round = try RouteSceneSupport.roundColumn("column.round", center: point(2.9, 2.63), diameterMeters: 0.6)
            let route = [point(1.9, 2.63), point(2.3, 2.63)]
            result.append(FamilyScene(
                family: .logarithmicShallowEdge,
                label: "shallow rectangle exponent=\(exponent)",
                scene: try wedgeScene(halfHeight: halfHeight, column: rect),
                waypoints: route,
                expectedMeters: 0.83,
                accuracy: 1e-9,
                isRed: true,
                expectedOwners: ["column.rect", "hole.wedge"]
            ))
            result.append(FamilyScene(
                family: .logarithmicShallowEdge,
                label: "shallow round exponent=\(exponent)",
                scene: try wedgeScene(halfHeight: halfHeight, column: round),
                waypoints: route,
                expectedMeters: 0.91,
                accuracy: 1e-9,
                isRed: true,
                expectedOwners: ["column.round", "hole.wedge"]
            ))
        }

        for offset in nearAlignmentOffsets {
            result.append(FamilyScene(
                family: .tenOffsetNearAlignment,
                label: "near alignment offset=\(offset)",
                scene: try alignedScene(z: 0, rightOffset: offset),
                waypoints: [point(-0.59, 0), point(-0.58, 0)],
                expectedMeters: 1.2,
                accuracy: 1e-9,
                isRed: false,
                expectedOwners: ["column.left", "column.right"]
            ))
        }
        return result
    }

    private static func point(_ x: Double, _ z: Double) -> Point {
        RouteSceneSupport.point(x, z)
    }

    /// A pair of 0.8 m round columns centered 2 m apart on the line `z`, so the gap is 1.2 m. The right column is
    /// offset in z by `rightOffset`.
    private static func alignedScene(z: Double, rightOffset: Double) throws -> RoomArchitecturalScene {
        let left = try RouteSceneSupport.roundColumn("column.left", center: point(-1, z), diameterMeters: 0.8)
        let right = try RouteSceneSupport.roundColumn("column.right", center: point(1, z + rightOffset), diameterMeters: 0.8)
        return try RouteSceneSupport.scene(columns: [left, right])
    }

    /// A shallow wedge with apex (1.69, 2.63) and base at x = 1.28 spanning z = 2.63 +/- `halfHeight`, in a walled room.
    private static func wedgeScene(halfHeight: Double, column: RoomArchitecturalColumn) throws -> RoomArchitecturalScene {
        let wedge = [point(1.69, 2.63), point(1.28, 2.63 - halfHeight), point(1.28, 2.63 + halfHeight)]
        return try RouteSceneSupport.walledScene(
            outline: RouteSceneSupport.rectangle(minX: 0, minZ: 0, maxX: 6, maxZ: 4),
            holes: [(name: "hole.wedge", corners: wedge)],
            columns: [column]
        )
    }
}
