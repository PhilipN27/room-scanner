import Foundation
@testable import RoomScanCore

/// The shared engine-versus-oracle comparison for whole-route differential tests.
///
/// The engine's witness is checked first. Its validity check follows `Result.isLimitWitness`: an ordinary witness
/// must pass `RoomClearanceRouteBruteForce.isValidCrosscut`, and a closure-limit witness must pass
/// `isLimitWitness`. The witness must also measure the length the engine reports. A witness that fails is a failure
/// whether or not the oracle finds anything, so an engine-only result is never accepted unchecked.
///
/// The sparse oracle either finds a chord or finds none. A chord that passes the ordinary validity check is compared
/// with the engine's length, using the refinement tolerances. A chord that fails that check is not evidence either way,
/// because a chord nearly parallel to a leg can fail it by rounding alone, so the comparison is `oracleInconclusive`.
/// When the oracle finds no chord, the comparison is also `oracleInconclusive`, which is not a failure. The harness
/// never densifies the grid or reseeds the search to reach agreement.
enum RoomClearanceRouteDifferentialHarness {
    typealias Point = RoomArchitecturalPlanPoint
    typealias Engine = RoomClearanceCrosscut.Result
    typealias Oracle = RoomClearanceRouteBruteForce.Outcome

    /// The engine may exceed the oracle minimum by at most this much. The oracle's compass search stops at 1e-13 in
    /// station and angle, so its value sits within this of the truth.
    static let refinementMeters = 1e-6
    /// The oracle may find a valid crosscut shorter than the engine by at most this much.
    static let shorterOracleMeters = 1e-9
    /// The engine's reported length must equal its witness segment's length to this tolerance.
    static let witnessLengthMeters = 1e-12

    enum Verdict: Equatable {
        /// The engine witness is valid, the oracle found a valid crosscut, and the lengths agree within tolerance.
        case agreed(engineMeters: Double, oracleMeters: Double)
        /// The engine witness is valid, and the sparse oracle found no chord that it could validate to compare with.
        case oracleInconclusive(engineMeters: Double)
        /// Neither the engine nor the sparse oracle found a valid crosscut.
        case noCrosscut
        /// Each reason names one discrepancy in the engine's result: an invalid witness, a witness whose length differs
        /// from the reported length, a shorter valid oracle crosscut, or a crosscut the engine missed.
        case failed([String])
    }

    static func legs(for waypoints: [Point]) -> [RoomClearanceCrosscut.Leg] {
        zip(waypoints, waypoints.dropFirst())
            .filter { RoomClearanceGeometry.distance($0.0, $0.1) > RoomArchitecturalPlanGeometry.lengthTolerance }
            .map { RoomClearanceCrosscut.Leg(from: $0.0, to: $0.1) }
    }

    static func engineMinimum(waypoints: [Point], obstacles: RoomClearanceObstacles) -> Engine? {
        RoomClearanceCrosscut.minimum(
            legs: legs(for: waypoints),
            shapes: obstacles.shapes,
            isInRoom: obstacles.isInRoom
        )
    }

    static func oracleMinimum(waypoints: [Point], obstacles: RoomClearanceObstacles) -> Oracle? {
        RoomClearanceRouteBruteForce.minimum(
            waypoints: waypoints,
            shapes: obstacles.shapes,
            isInRoom: obstacles.isInRoom
        )
    }

    /// True when the engine's witness passes the oracle check that its kind requires.
    static func isWitnessValid(_ engine: Engine, waypoints: [Point], obstacles: RoomClearanceObstacles) -> Bool {
        let segment = engine.segment
        if engine.isLimitWitness {
            return RoomClearanceRouteBruteForce.isLimitWitness(
                segment.start,
                segment.end,
                waypoints: waypoints,
                shapes: obstacles.shapes,
                isInRoom: obstacles.isInRoom
            )
        }
        return RoomClearanceRouteBruteForce.isValidCrosscut(
            segment.start,
            segment.end,
            waypoints: waypoints,
            shapes: obstacles.shapes,
            isInRoom: obstacles.isInRoom
        )
    }

    static func isOracleChordValid(_ oracle: Oracle, waypoints: [Point], obstacles: RoomClearanceObstacles) -> Bool {
        RoomClearanceRouteBruteForce.isValidCrosscut(
            oracle.first,
            oracle.second,
            waypoints: waypoints,
            shapes: obstacles.shapes,
            isInRoom: obstacles.isInRoom
        )
    }

    /// The comparison verdict. A caller that has already checked the engine witness passes `witnessIsValid`, so the
    /// check runs once, and nil means the check runs here.
    static func verdict(
        engine: Engine?,
        oracle: Oracle?,
        waypoints: [Point],
        obstacles: RoomClearanceObstacles,
        witnessIsValid: Bool? = nil
    ) -> Verdict {
        guard let engine else {
            // An oracle chord that fails the ordinary check establishes no crosscut, so the engine is not accused.
            guard let oracle, isOracleChordValid(oracle, waypoints: waypoints, obstacles: obstacles) else {
                return .noCrosscut
            }
            return .failed([
                "the engine found no crosscut, but the oracle found a valid crosscut of \(length(oracle.first, oracle.second)) m"
            ])
        }

        // The witness is checked before any comparison, so a discrepancy in the lengths cannot hide a bad witness.
        let segment = engine.segment
        guard witnessIsValid ?? isWitnessValid(engine, waypoints: waypoints, obstacles: obstacles) else {
            let kind = engine.isLimitWitness ? "closure-limit" : "ordinary"
            return .failed([
                "the engine's \(kind) witness \(describe(segment.start, segment.end)) of \(engine.lengthMeters) m fails the oracle's validity check"
            ])
        }
        guard abs(segment.lengthMeters - engine.lengthMeters) <= witnessLengthMeters else {
            return .failed([
                "the engine reports \(engine.lengthMeters) m, but its witness \(describe(segment.start, segment.end)) measures \(segment.lengthMeters) m"
            ])
        }

        guard let oracle, isOracleChordValid(oracle, waypoints: waypoints, obstacles: obstacles) else {
            return .oracleInconclusive(engineMeters: engine.lengthMeters)
        }

        let oracleMeters = length(oracle.first, oracle.second)
        var reasons: [String] = []
        if oracleMeters < engine.lengthMeters - shorterOracleMeters {
            reasons.append(
                "the oracle found a shorter valid crosscut \(describe(oracle.first, oracle.second)) of \(oracleMeters) m; the engine reports \(engine.lengthMeters) m"
            )
        }
        if engine.lengthMeters - oracleMeters > refinementMeters {
            reasons.append(
                "the engine is above the oracle minimum: engine \(engine.lengthMeters) m, oracle \(oracleMeters) m"
            )
        }
        return reasons.isEmpty
            ? .agreed(engineMeters: engine.lengthMeters, oracleMeters: oracleMeters)
            : .failed(reasons)
    }

    private static func length(_ first: Point, _ second: Point) -> Double {
        RoomClearanceGeometry.distance(first, second)
    }

    static func describe(_ first: Point, _ second: Point) -> String {
        "(\(first.x), \(first.z)) to (\(second.x), \(second.z))"
    }
}
