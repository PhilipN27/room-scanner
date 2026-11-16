import Foundation

/// Certified signs of planar orientation and dot products over exact points.
///
/// Each sign is the sign of an exact expansion, so no rounded quotient or tolerance decides it. For stored doubles, a
/// floating-point filter with Shewchuk's error bound returns the sign directly when the determinant clearly exceeds
/// its rounding error. Otherwise the exact expansion decides.
enum RoomClearanceExactPredicates {
    typealias Point = RoomClearanceExactPoint
    typealias Exact = RoomClearanceExactArithmetic

    /// (3 + 16 eps) eps with eps = 2^-53, the error bound of the orientation filter for stored doubles.
    private static let filterErrorBound = 3.3306690738754716e-16

    /// The exact sign of `(a1 - a0) x (b1 - b0)`. It is positive when the direction `b` is counterclockwise from `a`.
    static func crossSign(_ a0: Point, _ a1: Point, _ b0: Point, _ b1: Point) -> Int {
        Exact.sign(crossExpansion(a0, a1, b0, b1))
    }

    /// The sign of `(b - a) x (c - a)`. It is positive when `c` lies left of the directed line from `a` to `b`.
    static func orientation(_ a: Point, _ b: Point, _ c: Point) -> Int {
        if let filtered = filteredOrientation(a, b, c) {
            return filtered
        }
        return crossSign(a, b, a, c)
    }

    /// The exact value of `direction x (point - origin)` for a leg line defined by its stored origin and direction. It is
    /// positive when `point` lies left of the directed line. Its sign is certified, and its rounded value keeps relative
    /// precision, so a point a rounding error away from the line still has the correct side.
    static func lineSideExpansion(
        origin: RoomArchitecturalPlanPoint,
        direction: RoomArchitecturalPlanPoint,
        point: Point
    ) -> Exact.Expansion {
        let o = Point(origin)
        let px = Exact.difference(point.x, o.x)
        let pz = Exact.difference(point.z, o.z)
        return Exact.difference(
            Exact.product(Exact.expansion(direction.x), pz),
            Exact.product(Exact.expansion(direction.z), px)
        )
    }

    /// The exact sign of `|point - center|² - radius²`. It is positive when `point` lies strictly outside the circle, zero
    /// on its boundary, and negative inside. Each coordinate difference, square, and the squared radius is an exact
    /// expansion, so no rounded distance or double-double value decides the sign.
    static func squaredDistanceSign(
        _ point: RoomArchitecturalPlanPoint,
        center: RoomArchitecturalPlanPoint,
        radius: Double
    ) -> Int {
        let dx = Exact.difference(Exact.expansion(point.x), Exact.expansion(center.x))
        let dz = Exact.difference(Exact.expansion(point.z), Exact.expansion(center.z))
        let radiusSquared = Exact.product(Exact.expansion(radius), Exact.expansion(radius))
        return Exact.sign(Exact.difference(Exact.sum(Exact.product(dx, dx), Exact.product(dz, dz)), radiusSquared))
    }

    /// The exact sign of `|first - second|² - threshold²`, the squared length of a stored chord against a threshold. It is
    /// positive when the chord is strictly longer than the threshold, zero when equal, and negative when shorter. No
    /// rounded length or `hypot` decides it, so a chord whose rounded length equals the threshold is still classified by
    /// its exact squared length.
    static func squaredLengthSign(
        _ first: RoomArchitecturalPlanPoint,
        _ second: RoomArchitecturalPlanPoint,
        threshold: Double
    ) -> Int {
        squaredDistanceSign(first, center: second, radius: threshold)
    }

    /// The exact sign of `(a1 - a0) . (b1 - b0)`.
    static func dotSign(_ a0: Point, _ a1: Point, _ b0: Point, _ b1: Point) -> Int {
        let ax = Exact.difference(a1.x, a0.x)
        let az = Exact.difference(a1.z, a0.z)
        let bx = Exact.difference(b1.x, b0.x)
        let bz = Exact.difference(b1.z, b0.z)
        return Exact.sign(Exact.sum(Exact.product(ax, bx), Exact.product(az, bz)))
    }

    /// True when two exact points are equal as real points.
    static func coincides(_ a: Point, _ b: Point) -> Bool {
        Exact.sign(Exact.difference(a.x, b.x)) == 0 && Exact.sign(Exact.difference(a.z, b.z)) == 0
    }

    /// True when `point` lies strictly between `start` and `end` on their common segment, with `start != end`.
    static func isStrictlyBetween(_ point: Point, _ start: Point, _ end: Point) -> Bool {
        orientation(start, end, point) == 0 && dotSign(point, start, point, end) < 0
    }

    /// True when `point` lies on the closed segment `start`-`end`, endpoints included, with `start != end`.
    static func isOnClosedSegment(_ point: Point, _ start: Point, _ end: Point) -> Bool {
        orientation(start, end, point) == 0 && dotSign(point, start, point, end) <= 0
    }

    private static func crossExpansion(_ a0: Point, _ a1: Point, _ b0: Point, _ b1: Point) -> Exact.Expansion {
        let ax = Exact.difference(a1.x, a0.x)
        let az = Exact.difference(a1.z, a0.z)
        let bx = Exact.difference(b1.x, b0.x)
        let bz = Exact.difference(b1.z, b0.z)
        return Exact.difference(Exact.product(ax, bz), Exact.product(az, bx))
    }

    /// Shewchuk's floating-point orientation filter. It returns a sign only when the determinant exceeds its bound, so
    /// the result is certified without the expansion path. Returns nil for any point with more than one component.
    private static func filteredOrientation(_ a: Point, _ b: Point, _ c: Point) -> Int? {
        guard let ax = a.x.single, let az = a.z.single,
              let bx = b.x.single, let bz = b.z.single,
              let cx = c.x.single, let cz = c.z.single
        else {
            return nil
        }
        let detLeft = (ax - cx) * (bz - cz)
        let detRight = (az - cz) * (bx - cx)
        let determinant = detLeft - detRight
        let bound = filterErrorBound * (abs(detLeft) + abs(detRight))
        if determinant > bound {
            return 1
        }
        if -determinant > bound {
            return -1
        }
        return nil
    }
}

private extension RoomClearanceExactArithmetic.Expansion {
    /// The value when the expansion has at most one component, or nil. The empty expansion is zero.
    var single: Double? {
        switch count {
        case 0:
            return 0
        case 1:
            return self[0]
        default:
            return nil
        }
    }
}
