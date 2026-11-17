import Foundation

/// Complete route-anchored crosscut candidates through one anchor and one pair of polygon edges.
///
/// The anchor X is a route station: a terminal waypoint or a leg midpoint. Relative to X, the first edge
/// is P(u) = a + uU and the second edge is Q(v) = c + vV, with u and v in [0, 1]. A crosscut through X
/// has Q = mu P with mu < 0, so X lies strictly between its endpoints. Then
///
///     M(u) = cross(P(u), V),  alpha = cross(c, V),  mu(u) = alpha / M(u),  v(u) = -cross(P(u), c) / M(u),
///     L(u) = |P(u)| (1 - mu(u)).
///
/// With q(u) = |P(u)|^2, K = alpha cross(U, V), and H(u) = M(u) - alpha, the sign of L'(u) equals the sign of
///
///     T(u) = q'(u) H(u) M(u) + 2 K q(u),
///
/// a polynomial of degree at most three. Every stationary point of L on a valid interval is a root of T.
/// The candidates are the domain breakpoints (u = 0, u = 1, v = 0, v = 1, and zeros of M) and every real root
/// of T in [0, 1]. Each candidate is rebuilt from the original geometry and kept only when v is in [0, 1], the
/// partner lies on the opposite ray from X, and every value is finite. The set does not depend on which edge
/// is named first, because it contains exactly the stationary points and breakpoints of the same family.
///
/// Parallel edges make M constant, so T reduces to the derivative of q, and the stationary point is the
/// clamped quadratic projection of X onto the first edge. Collinear or degenerate pairs produce no candidate.
enum RoomClearanceThroughAnchor {
    typealias Point = RoomArchitecturalPlanPoint
    typealias Geometry = RoomClearanceGeometry

    private static let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance
    /// Rounding slack on the edge parameters. It admits a breakpoint that is a few ulps outside [0, 1].
    private static let parameterSlack = 1e-12

    /// Every valid segment through `anchor` that joins the two edges, sorted by the first edge's parameter.
    /// Each returned pair is (point on `first`, point on `second`), and `anchor` lies strictly between them.
    static func candidates(anchor: Point, first: (Point, Point), second: (Point, Point)) -> [(Point, Point)] {
        provenancedCandidates(anchor: anchor, first: first, second: second).map { ($0.first.point, $0.second.point) }
    }

    /// One candidate chord with each endpoint's provenance and the clamped edge parameter that built each endpoint. An endpoint
    /// is a stored polygon vertex exactly when its parameter is 0 or 1, and every other endpoint is computed.
    struct Candidate {
        let first: RoomClearanceEndpoint
        let second: RoomClearanceEndpoint
        /// The double parameter on the first edge, in [0, 1], that built `first`.
        let firstParameter: Double
        /// The clamped double parameter on the second edge, in [0, 1], that built `second`.
        let secondParameter: Double
    }

    /// The candidates of `candidates`, with each endpoint's provenance and edge parameters.
    static func provenancedCandidates(
        anchor: Point,
        first: (Point, Point),
        second: (Point, Point)
    ) -> [Candidate] {
        let span = Geometry.subtract(first.1, first.0)
        let direction = Geometry.subtract(second.1, second.0)
        guard Geometry.length(span) > tolerance, Geometry.length(direction) > tolerance else {
            return []
        }
        // An anchor on either closed edge admits no crosscut that has it strictly inside.
        guard Geometry.distance(anchor, Geometry.closestPointOnSegment(anchor, first.0, first.1)) > tolerance,
              Geometry.distance(anchor, Geometry.closestPointOnSegment(anchor, second.0, second.1)) > tolerance
        else {
            return []
        }
        let offsetA = Geometry.subtract(first.0, anchor)
        let offsetC = Geometry.subtract(second.0, anchor)
        let coefficients = Coefficients(offsetA: offsetA, span: span, offsetC: offsetC, direction: direction)

        var parameters: Set<Double> = [0, 1]
        for root in roots(coefficients.partnerOffset) + roots(coefficients.partnerSum) + roots(coefficients.denominator) {
            parameters.insert(root)
        }
        for root in roots(coefficients.stationary) {
            parameters.insert(root)
        }

        var result: [Candidate] = []
        for parameter in parameters.sorted() where parameter >= 0 && parameter <= 1 {
            if let candidate = partner(
                anchor: anchor,
                first: first,
                second: second,
                offsetC: offsetC,
                direction: direction,
                parameter: parameter
            ) {
                result.append(candidate)
            }
        }
        return result
    }

    /// Coefficients in ascending powers of u for every polynomial the enumeration uses.
    private struct Coefficients {
        /// N(u) = cross(P(u), c); its roots are the breakpoints where v = 0.
        let partnerOffset: [Double]
        /// N(u) + M(u); its roots are the breakpoints where v = 1.
        let partnerSum: [Double]
        /// M(u) = cross(P(u), V); its roots are denominator zeros.
        let denominator: [Double]
        /// T(u) = q'(u) H(u) M(u) + 2 K q(u).
        let stationary: [Double]

        init(offsetA a: Point, span U: Point, offsetC c: Point, direction V: Point) {
            let m0 = Geometry.cross(a, V)
            let m1 = Geometry.cross(U, V)
            let n0 = Geometry.cross(a, c)
            let n1 = Geometry.cross(U, c)
            let alpha = Geometry.cross(c, V)
            let k = alpha * m1
            let qa = Geometry.dot(a, a)
            let qb = 2 * Geometry.dot(a, U)
            let qc = Geometry.dot(U, U)

            partnerOffset = [n0, n1]
            partnerSum = [n0 + m0, n1 + m1]
            denominator = [m0, m1]
            let h: [Double] = [m0 - alpha, m1]
            let derivative: [Double] = [qb, 2 * qc]
            let product = Coefficients.multiply(Coefficients.multiply(derivative, h), [m0, m1])
            let quadratic: [Double] = [2 * k * qa, 2 * k * qb, 2 * k * qc]
            stationary = Coefficients.add(product, quadratic)
        }

        private static func multiply(_ p: [Double], _ q: [Double]) -> [Double] {
            var result = [Double](repeating: 0, count: p.count + q.count - 1)
            for (i, a) in p.enumerated() {
                for (j, b) in q.enumerated() {
                    result[i + j] += a * b
                }
            }
            return result
        }

        private static func add(_ p: [Double], _ q: [Double]) -> [Double] {
            var result = [Double](repeating: 0, count: max(p.count, q.count))
            for (i, a) in p.enumerated() {
                result[i] += a
            }
            for (i, b) in q.enumerated() {
                result[i] += b
            }
            return result
        }
    }

    /// The point on the first edge at `parameter`, its partner on the second edge through the anchor, or nil.
    ///
    /// The partner is exact only when the first endpoint is a stored breakpoint. Then the exact line through the anchor and
    /// that stored point meets the second edge at an exact rational point, which gets `.exact` provenance. A stored second
    /// end on that line gets `.stored`. Every other partner is `.computed`, including a rounded or clamped `v`, so a
    /// rounded parameter never grants exact provenance.
    private static func partner(
        anchor: Point,
        first: (Point, Point),
        second: (Point, Point),
        offsetC: Point,
        direction: Point,
        parameter: Double
    ) -> Candidate? {
        let start = endpointOn(first, parameter)
        let offset = Geometry.subtract(start.point, anchor)
        // M(u) = cross(P, V). A zero denominator means the line through X is parallel to the second edge.
        let denominator = Geometry.cross(offset, direction)
        guard denominator.isFinite, denominator != 0 else {
            return nil
        }
        // v solves cross(P, c + vV) = 0 on the line through X and P.
        let v = -Geometry.cross(offset, offsetC) / denominator
        guard v.isFinite, v >= -parameterSlack, v <= 1 + parameterSlack else {
            return nil
        }
        let interpolated = endpointOn(second, min(max(v, 0), 1))
        let outward = Geometry.subtract(interpolated.point, anchor)
        // The partner must lie on the opposite ray from X, which is the strict t < 0 condition.
        guard Geometry.dot(offset, outward) < 0 else {
            return nil
        }
        var end = RoomClearanceEndpoint.computed(interpolated.point)
        if start.provenance.isAuthoritative,
           let exact = RoomClearanceRationalPoint.oppositeRayEndpoint(
               origin: anchor,
               direction: RoomClearanceRationalPoint.exactVector(from: anchor, to: start.point),
               start: second.0,
               end: second.1
           ) {
            end = exact
        }
        let length = Geometry.distance(start.point, end.point)
        guard length.isFinite, length > tolerance else {
            return nil
        }
        let scale = Geometry.length(offset) * Geometry.length(Geometry.subtract(end.point, anchor))
        guard abs(Geometry.cross(offset, Geometry.subtract(end.point, anchor))) <= 1e-9 * scale else {
            return nil
        }
        return Candidate(
            first: start,
            second: end,
            firstParameter: parameter,
            secondParameter: min(max(v, 0), 1)
        )
    }

    /// The edge point at `parameter`, with its provenance. Parameter 0 and 1 return the stored edge ends exactly, so those
    /// endpoints are stored vertices. Any other parameter is a rounded interpolation, which is computed.
    private static func endpointOn(_ edge: (Point, Point), _ parameter: Double) -> RoomClearanceEndpoint {
        if parameter == 0 {
            return .stored(edge.0)
        }
        if parameter == 1 {
            return .stored(edge.1)
        }
        return .computed(Geometry.add(edge.0, Geometry.scale(Geometry.subtract(edge.1, edge.0), parameter)))
    }

    // MARK: Polynomial roots

    /// Roots in [0, 1] of a polynomial with ascending coefficients: exact zeros and sign changes only.
    /// The critical points, which are roots of the derivative, split [0, 1] into monotone pieces. A monotone
    /// piece holds at most one root, so each sign change marks exactly one root, refined by deterministic
    /// bisection. Critical points that are not roots are not returned, because they are not stationary points
    /// of the length function and so are never minima.
    static func roots(_ coefficients: [Double]) -> [Double] {
        let polynomial = trimmed(coefficients)
        guard polynomial.count > 1 else {
            return []
        }
        let critical = roots(derivative(polynomial)).filter { $0 > 0 && $0 < 1 }
        let knots = [0] + critical.sorted() + [1]
        var found: [Double] = []
        for (low, high) in zip(knots, knots.dropFirst()) {
            let lowValue = evaluate(polynomial, low)
            if lowValue == 0 {
                found.append(low)
            } else if lowValue * evaluate(polynomial, high) < 0 {
                found.append(bisect(polynomial, low: low, high: high))
            }
        }
        if evaluate(polynomial, 1) == 0 {
            found.append(1)
        }
        return found
    }

    private static func trimmed(_ coefficients: [Double]) -> [Double] {
        var result = coefficients
        while result.count > 1, result.last == 0 {
            result.removeLast()
        }
        return result
    }

    private static func derivative(_ polynomial: [Double]) -> [Double] {
        guard polynomial.count > 1 else {
            return [0]
        }
        return (1..<polynomial.count).map { Double($0) * polynomial[$0] }
    }

    private static func evaluate(_ polynomial: [Double], _ x: Double) -> Double {
        polynomial.reversed().reduce(0) { $0 * x + $1 }
    }

    /// Bisection on a bracket with a sign change. It stops when the midpoint equals an endpoint, so the result is
    /// the adjacent double pair that brackets the root.
    private static func bisect(_ polynomial: [Double], low: Double, high: Double) -> Double {
        var a = low
        var b = high
        let aNegative = evaluate(polynomial, a) < 0
        for _ in 0..<4096 {
            let mid = a + (b - a) / 2
            if mid <= a || mid >= b {
                break
            }
            let value = evaluate(polynomial, mid)
            if value == 0 {
                return mid
            }
            if (value < 0) == aNegative {
                a = mid
            } else {
                b = mid
            }
        }
        return a + (b - a) / 2
    }
}
