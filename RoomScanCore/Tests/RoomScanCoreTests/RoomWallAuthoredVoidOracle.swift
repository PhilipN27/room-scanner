import Foundation
@testable import RoomScanCore

/// Test-owned containment for wall openings and wall strips, decided exactly in world space.
///
/// The oracle reads only scene inputs: node coordinates, base elevation, thickness, and opening parameters. It rebuilds
/// each wall frame from its two nodes and maps a world point into that frame by Cramer's rule, which is the exact inverse
/// of the frame matrix `[along left]`. It never calls `RoomWallPlacement`, the miter code, or a transpose of the frame,
/// so an error in the production map cannot cancel against the oracle. Every sign is exact on the stored doubles.
enum RoomWallAuthoredVoidOracle {
    typealias Exact = RoomClearanceExactArithmetic
    typealias Expansion = Exact.Expansion

    /// A wall frame built from its two nodes. `along` and `left` are the unit axes of the centerline as stored doubles.
    struct Frame {
        let origin: SIMD3<Double>
        let alongX: Double
        let alongZ: Double
        let leftX: Double
        let leftZ: Double
        let length: Double

        init(start: RoomArchitecturalPlanPoint, end: RoomArchitecturalPlanPoint, baseElevation: Double) {
            let dx = end.x - start.x
            let dz = end.z - start.z
            length = (dx * dx + dz * dz).squareRoot()
            origin = SIMD3(start.x, baseElevation, start.z)
            alongX = dx / length
            alongZ = dz / length
            leftX = -dz / length
            leftZ = dx / length
        }

        /// The exact determinant of the frame matrix `[along left]`.
        private var determinant: Expansion {
            Exact.difference(Exact.product(exact(alongX), exact(leftZ)), Exact.product(exact(leftX), exact(alongZ)))
        }

        /// The exact sign of `coordinate - s`, where `coordinate = numerator / determinant`.
        private func sign(_ numerator: Expansion, minus s: Expansion) -> Int {
            let det = determinant
            return Exact.sign(Exact.difference(numerator, Exact.product(s, det))) * Exact.sign(det)
        }

        /// The exact sign of `u - s`, where `u` is the along coordinate of the world point `q`.
        func signAlong(_ q: SIMD3<Double>, minus s: Expansion) -> Int {
            let dx = Exact.difference(exact(q.x), exact(origin.x))
            let dz = Exact.difference(exact(q.z), exact(origin.z))
            // Cramer's rule: u * det = dx * left.z - left.x * dz.
            let numerator = Exact.difference(Exact.product(dx, exact(leftZ)), Exact.product(exact(leftX), dz))
            return sign(numerator, minus: s)
        }

        /// The exact sign of `v - s`, where `v` is the across coordinate of the world point `q`.
        func signAcross(_ q: SIMD3<Double>, minus s: Expansion) -> Int {
            let dx = Exact.difference(exact(q.x), exact(origin.x))
            let dz = Exact.difference(exact(q.z), exact(origin.z))
            // Cramer's rule: v * det = along.x * dz - along.z * dx.
            let numerator = Exact.difference(Exact.product(exact(alongX), dz), Exact.product(exact(alongZ), dx))
            return sign(numerator, minus: s)
        }

        /// The exact sign of `h - s`, where `h` is the height of `q` above the base.
        func signHeight(_ q: SIMD3<Double>, minus s: Expansion) -> Int {
            Exact.sign(Exact.difference(Exact.difference(exact(q.y), exact(origin.y)), s))
        }

        func signAlong(_ q: SIMD3<Double>, minus s: Double) -> Int {
            signAlong(q, minus: exact(s))
        }

        func signAcross(_ q: SIMD3<Double>, minus s: Double) -> Int {
            signAcross(q, minus: exact(s))
        }

        func signHeight(_ q: SIMD3<Double>, minus s: Double) -> Int {
            signHeight(q, minus: exact(s))
        }
    }

    /// True when `q` lies strictly inside the authored aperture of `opening`, in the wall from `start` to `end`. The
    /// aperture spans the full wall thickness between its offset and its offset plus its width, and between sill and head.
    static func strictlyInsideOpening(
        _ q: SIMD3<Double>,
        opening: RoomWallOpening,
        start: RoomArchitecturalPlanPoint,
        end: RoomArchitecturalPlanPoint,
        baseElevation: Double,
        thickness: Double
    ) -> Bool {
        let frame = Frame(start: start, end: end, baseElevation: baseElevation)
        let near = exact(opening.startOffsetMeters)
        let far = Exact.sum(near, exact(opening.widthMeters))
        let half = thickness / 2
        return frame.signAlong(q, minus: near) > 0
            && frame.signAlong(q, minus: far) < 0
            && frame.signAcross(q, minus: -half) > 0
            && frame.signAcross(q, minus: half) < 0
            && frame.signHeight(q, minus: opening.sillHeightMeters) > 0
            && frame.signHeight(q, minus: opening.headHeightMeters) < 0
    }

    /// True when `q` lies strictly inside the uncut solid of a wall with square ends: along strictly between its nodes,
    /// across strictly between its faces, and height strictly between base and top.
    static func strictlyInsideWall(
        _ q: SIMD3<Double>,
        start: RoomArchitecturalPlanPoint,
        end: RoomArchitecturalPlanPoint,
        baseElevation: Double,
        height: Double,
        thickness: Double
    ) -> Bool {
        let frame = Frame(start: start, end: end, baseElevation: baseElevation)
        let half = thickness / 2
        return frame.signAlong(q, minus: 0) > 0
            && frame.signAlong(q, minus: frame.length) < 0
            && frame.signAcross(q, minus: -half) > 0
            && frame.signAcross(q, minus: half) < 0
            && frame.signHeight(q, minus: 0) > 0
            && frame.signHeight(q, minus: height) < 0
    }
}

extension RoomWallAuthoredVoidOracle {
    /// The along and across coordinates of a world point in the frame with stored `origin`, `along`, and `left`. Each is the
    /// exact Cramer quotient rounded once. The frame arrives as plain inputs, so no production placement or transpose is used.
    static func roundedPlanCoordinates(
        _ q: SIMD3<Double>,
        origin: SIMD3<Double>,
        along: SIMD3<Double>,
        left: SIMD3<Double>
    ) -> SIMD2<Double> {
        let dx = Exact.difference(exact(q.x), exact(origin.x))
        let dz = Exact.difference(exact(q.z), exact(origin.z))
        let determinant = Exact.difference(Exact.product(exact(along.x), exact(left.z)), Exact.product(exact(left.x), exact(along.z)))
        // Cramer's rule: u * det = dx * left.z - left.x * dz and v * det = along.x * dz - along.z * dx.
        let uNumerator = Exact.difference(Exact.product(dx, exact(left.z)), Exact.product(exact(left.x), dz))
        let vNumerator = Exact.difference(Exact.product(exact(along.x), dz), Exact.product(exact(along.z), dx))
        return SIMD2(
            RoomWallExactSign.roundedQuotient(uNumerator, determinant),
            RoomWallExactSign.roundedQuotient(vNumerator, determinant)
        )
    }
}

/// The exact expansion of one stored double.
private func exact(_ value: Double) -> RoomClearanceExactArithmetic.Expansion {
    RoomClearanceExactArithmetic.expansion(value)
}
