import Foundation

/// Complete route-anchored crosscut candidates through one anchor and one circle.
///
/// The anchor X is a route station. A crosscut through X joins a boundary point P on one obstacle to a
/// boundary point Q on another, with X strictly between them. Its length is the sum of the two distances
/// from X, so the minimum over the family sits at a stationary point of that sum, at a breakpoint where a
/// chord becomes tangent to a circle, or at an edge endpoint.
///
/// Circle and edge. Q(s) = A + s(B - A) with s in [0, 1]. Let q = Q - X, v = center - X, and
/// kappa = |v|^2 - r^2. The chord reaches the circle at distance t = (-q.v - sigma sqrt(Delta)) / |q|, with
/// Delta = (q.v)^2 - kappa |q|^2, and sigma = +1 is the near root. With a = q.(B - A), c = q x v, k0 = q x (B - A),
/// and Q2 = |q|^2, the stationary condition of L = |q| + t is
///
///     sqrt(Delta) (a Q2 - c k0) = sigma c k0 (q.v),
///
/// so every stationary point is a root of the degree-eight polynomial
///
///     T(s) = Delta (a Q2 - c k0)^2 - k0^2 c^2 (q.v)^2.
///
/// Circle and circle. Let d(u) = (1 - u^2, 2u) / (1 + u^2) and n = rot90(d). With a_i = v_i.d, m_i = v_i.n and
/// W_i = sqrt(r_i^2 - m_i^2), the unsquared stationary condition is (m2 - m1) W1 W2 = s1 m1 a1 W2 + s2 m2 a2 W1.
/// Squaring twice gives a polynomial E(u) of degree 24 in the numerators. Each root, and each reciprocal
/// root for the chart at infinity, names a direction. Tangent directions, where W_i = 0, are breakpoints.
///
/// Admission is deterministic. Every root contributes both directions and every branch pair. Each candidate
/// is rebuilt from the original circle and edge equations, and it is kept only when the anchor lies strictly
/// between its endpoints. The squared polynomial may also produce spurious roots, and those become extra
/// candidates that the free-space rule rejects or that measure as valid chords, so they never move a minimum.
/// Coefficients and root evaluation use double-double arithmetic, so near-degenerate pairs of stationary
/// points keep their order and their roots stay within rounding of the exact values.
enum RoomClearanceCircleAnchor {
    typealias Point = RoomArchitecturalPlanPoint
    typealias Geometry = RoomClearanceGeometry
    typealias Number = RoomClearanceDoubleDouble
    typealias Polynomial = RoomClearancePolynomialRoots.Polynomial
    typealias Circle = (center: Point, radius: Double)

    private static let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance
    /// Relative slack for a discriminant that rounds slightly below zero at a tangent breakpoint.
    private static let discriminantSlack = 1e-12

    // MARK: Circle and edge

    /// Every chord through `anchor` from `circle` to `edge`, from the stationary points and breakpoints of the family.
    static func edgeCandidates(anchor: Point, circle: Circle, edge: (Point, Point)) -> [(Point, Point)] {
        edgeRoots(anchor: anchor, circle: circle, edge: edge).map { ($0.circle, $0.edge) }
    }

    /// `edgeCandidates` with the root that each chord uses. `isFar` is true when the circle point is the far root along the
    /// chord's direction from the anchor, so an exact certificate can decide its side. `parameter` is the edge parameter of
    /// `edge`, so the exact edge point is `edge.0 + parameter (edge.1 - edge.0)` and the chord's direction is exact.
    static func edgeRoots(
        anchor: Point,
        circle: Circle,
        edge: (Point, Point)
    ) -> [(circle: Point, edge: Point, isFar: Bool, parameter: Double)] {
        let span = Geometry.subtract(edge.1, edge.0)
        guard Geometry.length(span) > tolerance, isOffBoundary(anchor, circle) else {
            return []
        }
        let v = Vector(circle.center, minus: anchor)
        let w = Vector(edge.0, minus: anchor)
        let beta = Vector(edge.1, minus: edge.0)
        let qx: Polynomial = [w.x, beta.x]
        let qz: Polynomial = [w.z, beta.z]
        let kappa = v.x * v.x + v.z * v.z - Number(circle.radius) * Number(circle.radius)
        let q2 = RoomClearancePolynomialRoots.add(
            RoomClearancePolynomialRoots.multiply(qx, qx),
            RoomClearancePolynomialRoots.multiply(qz, qz)
        )
        let e = RoomClearancePolynomialRoots.add(scale(qx, v.x), scale(qz, v.z))
        let a = RoomClearancePolynomialRoots.add(scale(qx, beta.x), scale(qz, beta.z))
        let c = RoomClearancePolynomialRoots.add(scale(qx, v.z), scale(qz, -v.x))
        let k0 = w.x * beta.z - w.z * beta.x
        let delta = RoomClearancePolynomialRoots.add(
            RoomClearancePolynomialRoots.multiply(e, e),
            RoomClearancePolynomialRoots.scale(q2, -kappa)
        )
        let inner = RoomClearancePolynomialRoots.add(
            RoomClearancePolynomialRoots.multiply(a, q2),
            RoomClearancePolynomialRoots.scale(c, -k0)
        )
        let squared = RoomClearancePolynomialRoots.multiply(
            RoomClearancePolynomialRoots.multiply(c, c),
            RoomClearancePolynomialRoots.multiply(e, e)
        )
        let stationary = RoomClearancePolynomialRoots.add(
            RoomClearancePolynomialRoots.multiply(delta, RoomClearancePolynomialRoots.multiply(inner, inner)),
            RoomClearancePolynomialRoots.scale(squared, -(k0 * k0))
        )

        var parameters: Set<Double> = [0, 1]
        for polynomial in [delta, e, q2, stationary] {
            for root in RoomClearancePolynomialRoots.candidateRoots(polynomial) {
                parameters.insert(root)
            }
        }
        var result: [(circle: Point, edge: Point, isFar: Bool, parameter: Double)] = []
        for parameter in parameters.sorted() where parameter >= 0 && parameter <= 1 {
            let end = pointOn(edge, parameter)
            result += edgeChords(anchor: anchor, circle: circle, end: end, parameter: parameter)
        }
        return result
    }

    /// The chords from `anchor` to the circle on the far side, with the edge endpoint `end` on the other side. The near root
    /// is `sigma = -1` and the far root is `sigma = +1`, as in the stationary condition above.
    private static func edgeChords(
        anchor: Point,
        circle: Circle,
        end: Point,
        parameter: Double
    ) -> [(circle: Point, edge: Point, isFar: Bool, parameter: Double)] {
        let q = Geometry.subtract(end, anchor)
        let distance = Geometry.length(q)
        guard distance > tolerance, distance.isFinite else {
            return []
        }
        let direction = Geometry.scale(q, 1 / distance)
        let v = Geometry.subtract(circle.center, anchor)
        let along = Geometry.dot(q, v)
        let kappa = Geometry.dot(v, v) - circle.radius * circle.radius
        let magnitude = along * along + abs(kappa) * distance * distance
        guard let discriminant = clamped(along * along - kappa * distance * distance, magnitude: magnitude) else {
            return []
        }
        var result: [(circle: Point, edge: Point, isFar: Bool, parameter: Double)] = []
        for sigma in [1.0, -1.0] {
            let t = (-along - sigma * discriminant.squareRoot()) / distance
            if t.isFinite, t > 0 {
                result.append((
                    circle: Geometry.subtract(anchor, Geometry.scale(direction, t)),
                    edge: end,
                    isFar: sigma > 0,
                    parameter: parameter
                ))
            }
        }
        return result
    }

    // MARK: Circle and circle

    /// Every chord through `anchor` from `first` to `second`, from the stationary directions and tangent breakpoints.
    static func circleCandidates(anchor: Point, first: Circle, second: Circle) -> [(Point, Point)] {
        guard isOffBoundary(anchor, first), isOffBoundary(anchor, second), first.radius > 0, second.radius > 0 else {
            return []
        }
        let polynomials = circlePolynomials(anchor: anchor, first: first, second: second)
        var directions: [Point] = []
        for polynomial in [polynomials.stationary, polynomials.firstTangency, polynomials.secondTangency] {
            for u in parameters(of: polynomial) {
                directions.append(direction(halfAngleParameter: u))
            }
        }
        directions.append(Point(x: 1, z: 0))
        directions.append(Point(x: -1, z: 0))

        var result: [(Point, Point)] = []
        for chart in directions {
            result += chords(anchor: anchor, direction: chart, first: first, second: second)
        }
        return result
    }

    private struct CirclePolynomials {
        let stationary: Polynomial
        let firstTangency: Polynomial
        let secondTangency: Polynomial
    }

    private static func circlePolynomials(anchor: Point, first: Circle, second: Circle) -> CirclePolynomials {
        let v1 = Vector(first.center, minus: anchor)
        let v2 = Vector(second.center, minus: anchor)
        let r1 = Number(first.radius) * Number(first.radius)
        let r2 = Number(second.radius) * Number(second.radius)
        // d(u) = (dx, dz) / den and n(u) = (nx, nz) / den, with den = 1 + u^2.
        let dx: Polynomial = [Number(1), Number(0), Number(-1)]
        let dz: Polynomial = [Number(0), Number(2), Number(0)]
        let nx: Polynomial = [Number(0), Number(-2), Number(0)]
        let nz: Polynomial = [Number(1), Number(0), Number(-1)]
        let den: Polynomial = [Number(1), Number(0), Number(1)]
        let den2 = RoomClearancePolynomialRoots.multiply(den, den)

        let m1 = numerator(v1, dx, dz)
        let m2 = numerator(v2, dx, dz)
        let n1 = numerator(v1, nx, nz)
        let n2 = numerator(v2, nx, nz)
        // R_i = r_i^2 den^2 - n_i^2 is W_i^2 den^2, so its roots are the tangent directions.
        let R1 = RoomClearancePolynomialRoots.add(
            RoomClearancePolynomialRoots.scale(den2, r1),
            RoomClearancePolynomialRoots.scale(RoomClearancePolynomialRoots.multiply(n1, n1), Number(-1))
        )
        let R2 = RoomClearancePolynomialRoots.add(
            RoomClearancePolynomialRoots.scale(den2, r2),
            RoomClearancePolynomialRoots.scale(RoomClearancePolynomialRoots.multiply(n2, n2), Number(-1))
        )
        // (n2 - n1) sqrt(R1 R2) = n1 m1 sqrt(R2) + n2 m2 sqrt(R1), squared twice.
        let s = RoomClearancePolynomialRoots.add(n2, RoomClearancePolynomialRoots.scale(n1, Number(-1)))
        let p = RoomClearancePolynomialRoots.multiply(n1, m1)
        let q = RoomClearancePolynomialRoots.multiply(n2, m2)
        let r12 = RoomClearancePolynomialRoots.multiply(R1, R2)
        let difference = RoomClearancePolynomialRoots.add(
            RoomClearancePolynomialRoots.multiply(RoomClearancePolynomialRoots.multiply(s, s), r12),
            RoomClearancePolynomialRoots.scale(
                RoomClearancePolynomialRoots.add(
                    RoomClearancePolynomialRoots.multiply(RoomClearancePolynomialRoots.multiply(p, p), R2),
                    RoomClearancePolynomialRoots.multiply(RoomClearancePolynomialRoots.multiply(q, q), R1)
                ),
                Number(-1)
            )
        )
        // The squared cross term is 2 p q sqrt(R1 R2), so its square is 4 p^2 q^2 R1 R2.
        let crossTerm = RoomClearancePolynomialRoots.scale(
            RoomClearancePolynomialRoots.multiply(
                RoomClearancePolynomialRoots.multiply(
                    RoomClearancePolynomialRoots.multiply(p, p),
                    RoomClearancePolynomialRoots.multiply(q, q)
                ),
                r12
            ),
            Number(-4)
        )
        let stationary = RoomClearancePolynomialRoots.add(
            RoomClearancePolynomialRoots.multiply(difference, difference),
            crossTerm
        )
        return CirclePolynomials(stationary: stationary, firstTangency: R1, secondTangency: R2)
    }

    /// The two-sided chords through `anchor` along `direction` (and its reverse), with both root branches on each circle.
    private static func chords(anchor: Point, direction: Point, first: Circle, second: Circle) -> [(Point, Point)] {
        var result: [(Point, Point)] = []
        for ray in [direction, Geometry.scale(direction, -1)] {
            for sigma2 in [1.0, -1.0] {
                guard let t2 = entry(anchor: anchor, circle: second, direction: ray, sigma: sigma2) else {
                    continue
                }
                let reverse = Geometry.scale(ray, -1)
                for sigma1 in [1.0, -1.0] {
                    guard let t1 = entry(anchor: anchor, circle: first, direction: reverse, sigma: sigma1) else {
                        continue
                    }
                    result.append((
                        Geometry.subtract(anchor, Geometry.scale(ray, t1)),
                        Geometry.add(anchor, Geometry.scale(ray, t2))
                    ))
                }
            }
        }
        return result
    }

    /// The distance from `anchor` along the unit `direction` to the circle, on the branch `sigma`, or nil when it is not positive.
    private static func entry(anchor: Point, circle: Circle, direction: Point, sigma: Double) -> Double? {
        let v = Geometry.subtract(circle.center, anchor)
        let along = Geometry.dot(direction, v)
        let kappa = Geometry.dot(v, v) - circle.radius * circle.radius
        guard let discriminant = clamped(
            along * along - kappa,
            magnitude: along * along + abs(kappa)
        ) else {
            return nil
        }
        let t = along - sigma * discriminant.squareRoot()
        return t.isFinite && t > 0 ? t : nil
    }

    // MARK: Helpers

    /// The tangent-half-angle direction for parameter `u`, which runs over every direction except (-1, 0).
    private static func direction(halfAngleParameter u: Double) -> Point {
        let scale = 1 / (1 + u * u)
        return Point(x: (1 - u * u) * scale, z: 2 * u * scale)
    }

    /// Roots in `-1...1` of the polynomial and of its reversal, as parameters u of the chart.
    /// The chart at infinity, where u is infinite, is the direction (-1, 0), added by the caller.
    private static func parameters(of polynomial: Polynomial) -> [Double] {
        var result = RoomClearancePolynomialRoots.candidateRoots(polynomial, in: -1, 1)
        for reciprocal in RoomClearancePolynomialRoots.candidateRoots(RoomClearancePolynomialRoots.reversed(polynomial), in: -1, 1)
            where reciprocal != 0 {
            result.append(1 / reciprocal)
        }
        return result
    }

    private static func numerator(_ v: Vector, _ ex: Polynomial, _ ez: Polynomial) -> Polynomial {
        RoomClearancePolynomialRoots.add(scale(ex, v.x), scale(ez, v.z))
    }

    private static func scale(_ polynomial: Polynomial, _ factor: Number) -> Polynomial {
        RoomClearancePolynomialRoots.scale(polynomial, factor)
    }

    private static func isOffBoundary(_ point: Point, _ circle: Circle) -> Bool {
        abs(Geometry.distance(point, circle.center) - circle.radius) > tolerance
    }

    /// A discriminant that rounds slightly negative at a tangent breakpoint is zero. Clearly negative
    /// values have no real root.
    private static func clamped(_ value: Double, magnitude: Double) -> Double? {
        guard value.isFinite else {
            return nil
        }
        if value >= 0 {
            return value
        }
        return -value <= discriminantSlack * magnitude ? 0 : nil
    }

    /// The edge point at `parameter`. The endpoints are returned exactly, so vertices stay exact.
    private static func pointOn(_ edge: (Point, Point), _ parameter: Double) -> Point {
        if parameter == 0 {
            return edge.0
        }
        if parameter == 1 {
            return edge.1
        }
        return Geometry.add(edge.0, Geometry.scale(Geometry.subtract(edge.1, edge.0), parameter))
    }

    /// A planar vector in double-double components, so differences of nearby coordinates are exact.
    private struct Vector {
        let x: Number
        let z: Number

        init(_ a: Point, minus b: Point) {
            x = Number(a.x) - Number(b.x)
            z = Number(a.z) - Number(b.z)
        }
    }
}
