import Foundation

/// Certified predicates over exact rational points, for constructive free-chord topology.
///
/// A rational point `(x / d, z / d)` keeps its numerators over one nonzero denominator. A difference of two such points has
/// numerators over the product of their denominators, so every sign below is the sign of an exact expansion times the signs
/// of the denominators involved. A stored vertex is the point over denominator one, so the stored and crossing cases share
/// one set of predicates.
extension RoomClearanceRationalPoint {
    typealias Arithmetic = RoomClearanceExactArithmetic

    /// The stored plan point over denominator one. Its numerators are the stored doubles, so no rounding enters.
    init(_ point: Point) {
        self.init(x: Arithmetic.expansion(point.x), z: Arithmetic.expansion(point.z), d: Arithmetic.expansion(1))
    }

    /// The same point with a positive denominator. Negating all three numerators leaves the point unchanged.
    var normalized: RoomClearanceRationalPoint {
        guard Arithmetic.sign(d) < 0 else {
            return self
        }
        return RoomClearanceRationalPoint(x: Arithmetic.negated(x), z: Arithmetic.negated(z), d: Arithmetic.negated(d))
    }

    /// The exact sign of `(a1 - a0) . (b1 - b0)`.
    static func dotSign(_ a0: RoomClearanceRationalPoint, _ a1: RoomClearanceRationalPoint, _ b0: RoomClearanceRationalPoint, _ b1: RoomClearanceRationalPoint) -> Int {
        let a = difference(a1, a0)
        let b = difference(b1, b0)
        let numerator = Arithmetic.sum(Arithmetic.product(a.x, b.x), Arithmetic.product(a.z, b.z))
        return Arithmetic.sign(numerator) * denominatorSign(a0, a1) * denominatorSign(b0, b1)
    }

    /// True when two rational points are equal as real points.
    static func coincides(_ a: RoomClearanceRationalPoint, _ b: RoomClearanceRationalPoint) -> Bool {
        let delta = difference(a, b)
        return Arithmetic.sign(delta.x) == 0 && Arithmetic.sign(delta.z) == 0
    }

    /// The exact sign of `a.z - b.z`, which is the exact order of the two heights.
    static func zDifferenceSign(_ a: RoomClearanceRationalPoint, _ b: RoomClearanceRationalPoint) -> Int {
        let numerator = Arithmetic.difference(Arithmetic.product(a.z, b.d), Arithmetic.product(b.z, a.d))
        return Arithmetic.sign(numerator) * denominatorSign(a, b)
    }

    /// True when `point` lies strictly between `start` and `end` on their common segment, with `start != end`.
    static func isStrictlyBetween(
        _ point: RoomClearanceRationalPoint,
        _ start: RoomClearanceRationalPoint,
        _ end: RoomClearanceRationalPoint
    ) -> Bool {
        orientation(start, end, point) == 0 && dotSign(point, start, point, end) < 0
    }

    /// True when `point` lies on the closed segment `start`-`end`, endpoints included, with `start != end`.
    static func isOnClosedSegment(
        _ point: RoomClearanceRationalPoint,
        _ start: RoomClearanceRationalPoint,
        _ end: RoomClearanceRationalPoint
    ) -> Bool {
        orientation(start, end, point) == 0 && dotSign(point, start, point, end) <= 0
    }

    /// True when the stored `point` lies on the closed segment `start`-`end`, exactly or to within rounding. The exact test
    /// decides first. Otherwise the point's perpendicular distance from the rounded chord, and the overshoot of its projection
    /// past either end, must each be at most `16` units in the last place of the largest coordinate. That bound is far below
    /// a genuine miss, such as the `1e-13` offset of a disclosed apex. A tie that is exact in the scene's own coordinates but
    /// misses its rounded chord by a few units in the last place is still on the chord. Requires `start != end`.
    static func isOnClosedSegmentWithinRounding(
        _ point: Point,
        _ start: RoomClearanceRationalPoint,
        _ end: RoomClearanceRationalPoint
    ) -> Bool {
        if isOnClosedSegment(RoomClearanceRationalPoint(point), start, end) {
            return true
        }
        let s = start.rounded
        let e = end.rounded
        let direction = RoomClearanceGeometry.subtract(e, s)
        let length = RoomClearanceGeometry.length(direction)
        guard length > 0 else {
            return false
        }
        let scale = max(1, abs(point.x), abs(point.z), abs(s.x), abs(s.z), abs(e.x), abs(e.z))
        let bound = 16 * Double.ulpOfOne * scale
        let offset = RoomClearanceGeometry.subtract(point, s)
        let perpendicular = abs(RoomClearanceGeometry.cross(direction, offset)) / length
        let along = RoomClearanceGeometry.dot(direction, offset) / length
        return perpendicular <= bound && along >= -bound && along <= length + bound
    }

    /// The exact midpoint, `(a / a.d + b / b.d) / 2`, over the denominator `2 a.d b.d`.
    static func midpoint(_ a: RoomClearanceRationalPoint, _ b: RoomClearanceRationalPoint) -> RoomClearanceRationalPoint {
        RoomClearanceRationalPoint(
            x: Arithmetic.sum(Arithmetic.product(a.x, b.d), Arithmetic.product(b.x, a.d)),
            z: Arithmetic.sum(Arithmetic.product(a.z, b.d), Arithmetic.product(b.z, a.d)),
            d: Arithmetic.product(Arithmetic.expansion(2), Arithmetic.product(a.d, b.d))
        )
    }

    /// The numerators of `a - b`, over the denominator `a.d b.d`.
    private static func difference(
        _ a: RoomClearanceRationalPoint,
        _ b: RoomClearanceRationalPoint
    ) -> (x: Arithmetic.Expansion, z: Arithmetic.Expansion) {
        (
            x: Arithmetic.difference(Arithmetic.product(a.x, b.d), Arithmetic.product(b.x, a.d)),
            z: Arithmetic.difference(Arithmetic.product(a.z, b.d), Arithmetic.product(b.z, a.d))
        )
    }

    /// The sign of `a.d * b.d`, which is the sign of the denominator of `a - b`.
    private static func denominatorSign(_ a: RoomClearanceRationalPoint, _ b: RoomClearanceRationalPoint) -> Int {
        Arithmetic.sign(a.d) * Arithmetic.sign(b.d)
    }
}
