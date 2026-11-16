import Foundation

/// Free-space topology for constructive chords, decided on exact rational points.
///
/// A chord is free when its open interior meets no obstruction boundary, enters no obstruction, and stays in the room.
/// Each endpoint is an exact rational point, so a stored vertex is the point over denominator one and an exact crossing
/// keeps its own numerators. Polygon edges are decided by certified orientation signs, so a witness that sits exactly on
/// its edge keeps its true side however shallow the edge is. An endpoint on a polygon edge or vertex is allowed only when
/// the chord departs outward there. Inward departure, interior entry or tangency, contact at a non-endpoint, positive-length
/// collinear overlap, and crossings elsewhere are all rejected.
///
/// Circles use the exact quadratic for the squared distance along the chord. An endpoint within the length tolerance
/// of a circle counts as on it, and must then depart outward. Interior tangency and entry are exact sign tests.
///
/// Nothing here moves a coordinate. Rounded reported points are never ulp-nudged to obtain an answer.
enum RoomClearanceConstructiveTopology {
    typealias Point = RoomArchitecturalPlanPoint
    typealias Exact = RoomClearanceRationalPoint
    typealias Predicates = RoomClearanceRationalPoint
    typealias Arithmetic = RoomClearanceExactArithmetic
    typealias Expansion = RoomClearanceExactArithmetic.Expansion
    typealias Geometry = RoomClearanceGeometry

    private static let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance

    /// True when the exact chord between two exact-coordinate points is a free crosscut of the room. The points are the
    /// stored doubles over denominator one, so no rounding enters the exact chord.
    static func isFreeChord(
        _ first: RoomClearanceExactPoint,
        _ second: RoomClearanceExactPoint,
        shapes: [RoomClearanceShape],
        isInRoom: (Point) -> Bool
    ) -> Bool {
        isFreeChord(
            Exact(x: first.x, z: first.z, d: Arithmetic.expansion(1)),
            Exact(x: second.x, z: second.z, d: Arithmetic.expansion(1)),
            shapes: shapes,
            isInRoom: isInRoom
        )
    }

    /// True when the exact chord `first`-`second` is a free crosscut of the room. Each endpoint may lie on a boundary,
    /// and then it must depart outward. `isInRoom` tests the rounded midpoint, as the room boundary has no exact form.
    static func isFreeChord(
        _ first: Exact,
        _ second: Exact,
        shapes: [RoomClearanceShape],
        isInRoom: (Point) -> Bool
    ) -> Bool {
        if Predicates.coincides(first, second) {
            return false
        }
        let midpoint = Exact.midpoint(first, second)
        guard isInRoom(midpoint.rounded) else {
            return false
        }
        for shape in shapes {
            let allowed: Bool
            switch shape {
            case let .polygon(corners, _, _):
                allowed = polygonAllowsChord(first, second, midpoint: midpoint, corners: corners)
            case let .circle(center, radius, _):
                allowed = circleAllowsChord(first, second, center: center, radius: radius)
            }
            guard allowed else {
                return false
            }
        }
        return true
    }

    /// The orientation of a simple polygon, +1 for counterclockwise and -1 for clockwise, or nil when its area is zero.
    /// The shoelace sum is accumulated exactly, so its sign is certified for any stored coordinates.
    static func polygonOrientation(_ corners: [Point]) -> Int? {
        var twiceArea: Expansion = []
        for (start, end) in Geometry.edges(of: corners) {
            let s = Exact(start)
            let t = Exact(end)
            let term = Arithmetic.difference(Arithmetic.product(s.x, t.z), Arithmetic.product(t.x, s.z))
            twiceArea = Arithmetic.sum(twiceArea, term)
        }
        let sign = Arithmetic.sign(twiceArea)
        return sign == 0 ? nil : sign
    }

    // MARK: Polygons

    private static func polygonAllowsChord(_ first: Exact, _ second: Exact, midpoint: Exact, corners: [Point]) -> Bool {
        guard let sigma = polygonOrientation(corners) else {
            return false
        }
        let edges = Geometry.edges(of: corners)
            .map { (Exact($0.0), Exact($0.1)) }
            .filter { !Predicates.coincides($0.0, $0.1) }
        // The open chord must not touch the boundary, so once its midpoint is known to lie outside, all of it does.
        guard !onBoundary(midpoint, edges), !isStrictlyInside(midpoint, edges) else {
            return false
        }
        for (endpoint, other) in [(first, second), (second, first)] {
            guard !isStrictlyInside(endpoint, edges),
                  departsOutward(from: endpoint, toward: other, corners: corners, edges: edges, sigma: sigma)
            else {
                return false
            }
        }
        for (start, end) in edges {
            let o1 = Predicates.orientation(first, second, start)
            let o2 = Predicates.orientation(first, second, end)
            if o1 == 0, o2 == 0 {
                if overlapsOpenChord(first, second, start, end) {
                    return false
                }
                continue
            }
            let o3 = Predicates.orientation(start, end, first)
            let o4 = Predicates.orientation(start, end, second)
            if o1 * o2 < 0, o3 * o4 < 0 {
                return false
            }
            if Predicates.isStrictlyBetween(start, first, second) || Predicates.isStrictlyBetween(end, first, second) {
                return false
            }
        }
        return true
    }

    /// True when an endpoint on the boundary leaves it outward. At a vertex the vertex rule decides, and on an edge
    /// interior the chord must go strictly to the exterior side of that edge. An endpoint off the boundary returns true.
    private static func departsOutward(
        from endpoint: Exact,
        toward other: Exact,
        corners: [Point],
        edges: [(Exact, Exact)],
        sigma: Int
    ) -> Bool {
        if let index = corners.firstIndex(where: { Predicates.coincides(endpoint, Exact($0)) }) {
            guard let (before, after) = distinctNeighbours(of: index, in: corners) else {
                return false
            }
            return departsOutward(vertex: corners[index], before: before, after: after, toward: other, sigma: sigma)
        }
        for (start, end) in edges where Predicates.isOnClosedSegment(endpoint, start, end) {
            return sigma * Predicates.orientation(start, end, other) < 0
        }
        return true
    }

    /// True when the chord leaves the polygon at a vertex it starts or ends on, and does not overlap either incident edge.
    /// `sigma` is the polygon orientation. At a convex vertex the interior is the intersection of the two incident
    /// half-planes, and at a reflex vertex it is their union. A straight vertex's interior is its one half-plane.
    private static func departsOutward(
        vertex: Point,
        before: Point,
        after: Point,
        toward other: Exact,
        sigma: Int
    ) -> Bool {
        let v = Exact(vertex)
        let u = Exact(before)
        let w = Exact(after)
        if Predicates.orientation(u, v, other) == 0, Predicates.dotSign(v, other, v, u) > 0 {
            return false
        }
        if Predicates.orientation(v, w, other) == 0, Predicates.dotSign(v, other, v, w) > 0 {
            return false
        }
        let turn = sigma * Predicates.orientation(u, v, w)
        let alongIncoming = sigma * Predicates.orientation(u, v, other)
        let alongOutgoing = sigma * Predicates.orientation(v, w, other)
        let interior: Bool
        if turn > 0 {
            interior = alongIncoming > 0 && alongOutgoing > 0
        } else if turn < 0 {
            interior = alongIncoming > 0 || alongOutgoing > 0
        } else {
            interior = alongIncoming > 0
        }
        return !interior
    }

    /// True when the open chord and the closed segment `start`-`end` share a positive-length piece on their common line.
    /// Both must be collinear. Projections onto the chord give `t` values, and the open chord is `(0, L)`. The closed
    /// segment reaches the open chord exactly when it starts before the chord's end and ends after its start.
    private static func overlapsOpenChord(_ first: Exact, _ second: Exact, _ start: Exact, _ end: Exact) -> Bool {
        let startAfterFirst = Predicates.dotSign(first, start, first, second) > 0
        let endAfterFirst = Predicates.dotSign(first, end, first, second) > 0
        let startBeforeSecond = Predicates.dotSign(second, start, first, second) < 0
        let endBeforeSecond = Predicates.dotSign(second, end, first, second) < 0
        return (startAfterFirst || endAfterFirst) && (startBeforeSecond || endBeforeSecond)
    }

    /// True when the exact point lies on a polygon edge or vertex.
    private static func onBoundary(_ point: Exact, _ edges: [(Exact, Exact)]) -> Bool {
        edges.contains { Predicates.isOnClosedSegment(point, $0.0, $0.1) }
    }

    /// True when the exact point is inside the polygon and off its boundary. The ray toward +x crosses an edge that
    /// straddles the point's height. An upward edge counts when the point is left of it, and a downward edge when right.
    private static func isStrictlyInside(_ point: Exact, _ edges: [(Exact, Exact)]) -> Bool {
        if onBoundary(point, edges) {
            return false
        }
        var inside = false
        for (start, end) in edges {
            let startAbove = Predicates.zDifferenceSign(start, point) > 0
            let endAbove = Predicates.zDifferenceSign(end, point) > 0
            guard startAbove != endAbove else {
                continue
            }
            let side = Predicates.orientation(start, end, point)
            if endAbove ? side > 0 : side < 0 {
                inside.toggle()
            }
        }
        return inside
    }

    /// The nearest distinct corners before and after `index`, cyclically, or nil when the polygon has no such pair.
    private static func distinctNeighbours(of index: Int, in corners: [Point]) -> (Point, Point)? {
        let vertex = corners[index]
        var before: Point?
        var after: Point?
        for step in 1..<corners.count {
            let previous = corners[(index - step + corners.count) % corners.count]
            if before == nil, previous != vertex {
                before = previous
            }
            let next = corners[(index + step) % corners.count]
            if after == nil, next != vertex {
                after = next
            }
        }
        guard let before, let after else {
            return nil
        }
        return (before, after)
    }

    // MARK: Circles

    /// Along the chord `P + t (Q - P)`, the squared distance to the center minus the radius squared is
    /// `f(t) = a t^2 + 2 b t + c`, with `a = |Q - P|^2`, `b = (P - C) . (Q - P)`, and `c = |P - C|^2 - r^2`.
    ///
    /// An endpoint within the length tolerance of the circle is on it, so `c` is zero there. It must not depart inward,
    /// which means `b >= 0` at `P` and `(Q - C) . (P - Q) >= 0` at `Q`. A tangent departure has `b = 0`, and it leaves the
    /// disk at second order. The minimum test below decides that case exactly. An endpoint farther inside than the
    /// tolerance is rejected. Otherwise the open chord meets the open disk exactly when the minimum of `f` on `(0, 1)` is
    /// not positive. The minimum sits at `t = -b / a`, which lies in `(0, 1)` when `-a < b < 0`, and its value has the sign
    /// of `a c - b^2`.
    ///
    /// With rational endpoints the same quantities are taken over common positive denominators. Let `P` and `Q` be the
    /// endpoints with denominators `p` and `q`, both positive after normalization. Then `P - C = U / p` with
    /// `U = P_num - C p`, and `Q - P = V / (p q)` with `V = Q_num p - P_num q`. The quantities `a`, `b`, and `a c - b²`
    /// have the signs of `|V|² + q (U . V)`, `U . V`, and `|V|² (|U|² - r² p²) - (U . V)²`, which are all expansions.
    private static func circleAllowsChord(_ first: Exact, _ second: Exact, center: Point, radius: Double) -> Bool {
        let c = Exact(center)
        for (endpoint, other) in [(first, second), (second, first)] {
            let distance = Geometry.distance(endpoint.rounded, center)
            if distance < radius - tolerance {
                return false
            }
            if abs(distance - radius) <= tolerance, Predicates.dotSign(c, endpoint, endpoint, other) < 0 {
                return false
            }
        }
        let p = first.normalized
        let q = second.normalized
        let fromCenter = (
            x: Arithmetic.difference(p.x, Arithmetic.product(Arithmetic.expansion(center.x), p.d)),
            z: Arithmetic.difference(p.z, Arithmetic.product(Arithmetic.expansion(center.z), p.d))
        )
        let chord = (
            x: Arithmetic.difference(Arithmetic.product(q.x, p.d), Arithmetic.product(p.x, q.d)),
            z: Arithmetic.difference(Arithmetic.product(q.z, p.d), Arithmetic.product(p.z, q.d))
        )
        let chordSquared = dot(chord, chord)
        let fromCenterChord = dot(fromCenter, chord)
        let firstOnCircle = abs(Geometry.distance(first.rounded, center) - radius) <= tolerance
        let radiusSquared = Arithmetic.product(
            Arithmetic.product(Arithmetic.expansion(radius), Arithmetic.expansion(radius)),
            Arithmetic.product(p.d, p.d)
        )
        let constant = firstOnCircle ? [] : Arithmetic.difference(dot(fromCenter, fromCenter), radiusSquared)
        let minimumInside = Arithmetic.sign(fromCenterChord) < 0
            && Arithmetic.sign(Arithmetic.sum(chordSquared, Arithmetic.product(q.d, fromCenterChord))) > 0
            && Arithmetic.sign(
                Arithmetic.difference(Arithmetic.product(chordSquared, constant), Arithmetic.product(fromCenterChord, fromCenterChord))
            ) <= 0
        return !minimumInside
    }

    private static func dot(_ u: (x: Expansion, z: Expansion), _ v: (x: Expansion, z: Expansion)) -> Expansion {
        Arithmetic.sum(Arithmetic.product(u.x, v.x), Arithmetic.product(u.z, v.z))
    }
}
