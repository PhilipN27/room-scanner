import Foundation

/// An exact rational plan point `(x / d, z / d)` whose numerators are expansions over one common nonzero denominator.
///
/// A stored polygon vertex has denominator one. A line/edge crossing has numerators built from stored doubles only. For
/// an origin `O` and an exact direction `D`, the sides of the stored edge ends `E0` and `E1` are `s = D x (E0 - O)` and
/// `e = D x (E1 - O)`, with `D x W = Dx Wz - Dz Wx`. When `s` and `e` are strictly opposite, the crossing is
/// `P = (s E1 - e E0) / (s - e)`. It lies exactly on the line and strictly inside the edge. Every quantity is an exact
/// expansion, so no rounded endpoint enters the sign of a chord built from these points.
struct RoomClearanceRationalPoint: Equatable {
    typealias Expansion = RoomClearanceExactArithmetic.Expansion
    typealias Exact = RoomClearanceExactArithmetic
    typealias Point = RoomArchitecturalPlanPoint

    let x: Expansion
    let z: Expansion
    let d: Expansion

    init(x: Expansion, z: Expansion, d: Expansion) {
        self.x = x
        self.z = z
        self.d = d
    }

    /// An exact point over denominator one, such as a witness point at an exact offset along a boundary.
    init(exact point: RoomClearanceExactPoint) {
        self.init(x: point.x, z: point.z, d: Exact.expansion(1))
    }

    /// A stored polygon vertex, whose exact coordinates are the stored doubles over denominator one.
    static func stored(_ point: Point) -> RoomClearanceRationalPoint {
        RoomClearanceRationalPoint(x: Exact.expansion(point.x), z: Exact.expansion(point.z), d: Exact.expansion(1))
    }

    /// The exact crossing of the line through `origin` with exact direction `direction` and the edge `start`-`end`.
    ///
    /// Returns nil unless the stored edge ends lie strictly on opposite sides of the line. A zero side means an edge end
    /// lies on the line, and that end is a stored point, not a crossing. Same-side ends give no crossing. Both cases return
    /// nil, so a caller keeps its rounding bound.
    static func lineEdgeCrossing(
        origin: Point,
        direction: (x: Expansion, z: Expansion),
        start: Point,
        end: Point
    ) -> RoomClearanceRationalPoint? {
        let startSide = side(of: start, origin: origin, direction: direction)
        let endSide = side(of: end, origin: origin, direction: direction)
        guard Exact.sign(startSide) * Exact.sign(endSide) < 0 else {
            return nil
        }
        return RoomClearanceRationalPoint(
            x: Exact.difference(
                Exact.product(startSide, Exact.expansion(end.x)),
                Exact.product(endSide, Exact.expansion(start.x))
            ),
            z: Exact.difference(
                Exact.product(startSide, Exact.expansion(end.z)),
                Exact.product(endSide, Exact.expansion(start.z))
            ),
            d: Exact.difference(startSide, endSide)
        )
    }

    /// The exact endpoint on the edge `start`-`end` of the line `origin + t direction`, when that endpoint lies strictly on
    /// the opposite ray of `direction` from `origin`, so that `origin` is strictly between the two.
    ///
    /// A strict opposite-side crossing carries exact provenance. A stored edge end on the line is a stored vertex. Same-side
    /// ends, same-ray points, and an edge lying on the line give nil, so the caller keeps its computed provenance.
    static func oppositeRayEndpoint(
        origin: Point,
        direction: (x: Expansion, z: Expansion),
        start: Point,
        end: Point
    ) -> RoomClearanceEndpoint? {
        let startSign = Exact.sign(side(of: start, origin: origin, direction: direction))
        let endSign = Exact.sign(side(of: end, origin: origin, direction: direction))
        if startSign * endSign < 0 {
            guard let crossing = lineEdgeCrossing(origin: origin, direction: direction, start: start, end: end),
                  opposesDirection(crossing, origin: origin, direction: direction)
            else {
                return nil
            }
            return RoomClearanceEndpoint(point: crossing.rounded, provenance: .exact(crossing))
        }
        switch (startSign, endSign) {
        case (0, 0):
            return nil
        case (0, _):
            return opposesDirection(.stored(start), origin: origin, direction: direction)
                ? RoomClearanceEndpoint.stored(start)
                : nil
        case (_, 0):
            return opposesDirection(.stored(end), origin: origin, direction: direction)
                ? RoomClearanceEndpoint.stored(end)
                : nil
        default:
            return nil
        }
    }

    /// The exact vector `target - origin` between two stored points, with expansion numerators.
    static func exactVector(from origin: Point, to target: Point) -> (x: Expansion, z: Expansion) {
        (
            x: Exact.difference(Exact.expansion(target.x), Exact.expansion(origin.x)),
            z: Exact.difference(Exact.expansion(target.z), Exact.expansion(origin.z))
        )
    }

    /// True when the exact point lies strictly on the opposite ray of `direction` from `origin`. The dot product of
    /// `direction` with `point - origin` is `(dot numerators) / d`, so its sign is the numerator sign times the sign of `d`.
    private static func opposesDirection(
        _ point: RoomClearanceRationalPoint,
        origin: Point,
        direction: (x: Expansion, z: Expansion)
    ) -> Bool {
        let offsetX = Exact.difference(point.x, Exact.product(Exact.expansion(origin.x), point.d))
        let offsetZ = Exact.difference(point.z, Exact.product(Exact.expansion(origin.z), point.d))
        let dot = Exact.sum(Exact.product(direction.x, offsetX), Exact.product(direction.z, offsetZ))
        return Exact.sign(dot) * Exact.sign(point.d) < 0
    }

    /// The exact `D x (point - origin)`. It is positive when the point lies left of the directed line.
    static func side(of point: Point, origin: Point, direction: (x: Expansion, z: Expansion)) -> Expansion {
        let offsetX = Exact.difference(Exact.expansion(point.x), Exact.expansion(origin.x))
        let offsetZ = Exact.difference(Exact.expansion(point.z), Exact.expansion(origin.z))
        return Exact.difference(Exact.product(direction.x, offsetZ), Exact.product(direction.z, offsetX))
    }

    /// The exact `D x (self - origin)` scaled by the denominator `d`, so it is an expansion over one common denominator.
    /// Its sign is `sideSign` once the sign of `d` is applied. For a stored point `d` is one, and this is `side(of:)`.
    func scaledSide(origin: Point, direction: (x: Expansion, z: Expansion)) -> Expansion {
        let offsetX = Exact.difference(x, Exact.product(Exact.expansion(origin.x), d))
        let offsetZ = Exact.difference(z, Exact.product(Exact.expansion(origin.z), d))
        return Exact.difference(Exact.product(direction.x, offsetZ), Exact.product(direction.z, offsetX))
    }

    /// The exact side of this point from the directed line through `origin` with exact direction `direction`: -1, 0, or
    /// 1. It is positive when the point lies left of the line. The sign is exact for a crossing as well as a stored point.
    func sideSign(origin: Point, direction: (x: Expansion, z: Expansion)) -> Int {
        Exact.sign(scaledSide(origin: origin, direction: direction)) * Exact.sign(d)
    }

    /// The exact side of this point as a rounded double, with the sign of `sideSign`. It places a crossing estimate and is
    /// never a sign decision.
    func sideValue(origin: Point, direction: (x: Expansion, z: Expansion)) -> Double {
        Self.roundedQuotient(scaledSide(origin: origin, direction: direction), d)
    }

    /// The exact sign of the station of this point along the exact direction from `origin`, that is of
    /// `(self - origin) . direction`: -1, 0, or 1. It decides on which side of `origin` a crossing lies, with no tolerance.
    func stationSign(origin: Point, direction: (x: Expansion, z: Expansion)) -> Int {
        let offsetX = Self.Exact.difference(x, Self.Exact.product(Self.Exact.expansion(origin.x), d))
        let offsetZ = Self.Exact.difference(z, Self.Exact.product(Self.Exact.expansion(origin.z), d))
        let dot = Self.Exact.sum(Self.Exact.product(direction.x, offsetX), Self.Exact.product(direction.z, offsetZ))
        return Self.Exact.sign(dot) * Self.Exact.sign(d)
    }

    /// The exact sign of `(b - a) x (c - a)` over three rational points. For stored points it is the orientation of
    /// `RoomClearanceExactPredicates.orientation`. Each point is the row `(x, z, d)` of a homogeneous matrix, and scaling each
    /// row by its nonzero denominator multiplies the determinant by `d_a d_b d_c`, so the sign is the determinant sign times
    /// the signs of the three denominators.
    static func orientation(_ a: RoomClearanceRationalPoint, _ b: RoomClearanceRationalPoint, _ c: RoomClearanceRationalPoint) -> Int {
        // Three stored vertices have denominator one, so the stored-double predicate with its floating-point filter decides.
        let one = Exact.expansion(1)
        if a.d == one, b.d == one, c.d == one {
            return RoomClearanceExactPredicates.orientation(
                RoomClearanceExactPoint(x: a.x, z: a.z),
                RoomClearanceExactPoint(x: b.x, z: b.z),
                RoomClearanceExactPoint(x: c.x, z: c.z)
            )
        }
        let determinant = Exact.sum(
            Exact.difference(
                Exact.product(a.x, Exact.difference(Exact.product(b.z, c.d), Exact.product(b.d, c.z))),
                Exact.product(a.z, Exact.difference(Exact.product(b.x, c.d), Exact.product(b.d, c.x)))
            ),
            Exact.product(a.d, Exact.difference(Exact.product(b.x, c.z), Exact.product(b.z, c.x)))
        )
        return Exact.sign(determinant) * Exact.sign(a.d) * Exact.sign(b.d) * Exact.sign(c.d)
    }

    /// The reported plan point: each numerator divided by the denominator, corrected once by the exact residual. It is
    /// within a rounding step of the exact point, and it is used only for reporting and topology. When the exact point is
    /// a double, the correction returns that double, so `reports(_:)` holds for it.
    var rounded: Point {
        Point(x: Self.roundedQuotient(x, d), z: Self.roundedQuotient(z, d))
    }

    /// True when the exact point is exactly `point`, so each numerator equals the double times the denominator.
    func reports(_ point: Point) -> Bool {
        Exact.sign(Exact.difference(x, Exact.product(Exact.expansion(point.x), d))) == 0
            && Exact.sign(Exact.difference(z, Exact.product(Exact.expansion(point.z), d))) == 0
    }

    /// The rounded coordinate along `axis`, when the exact coordinate is exactly that double, and nil otherwise. A crossing
    /// of an axis-aligned edge or line has such a coordinate on the constant axis.
    func exactCoordinate(along axis: PlanAxis) -> Double? {
        let numerator = axis == .x ? x : z
        let value = axis == .x ? rounded.x : rounded.z
        return Exact.sign(Exact.difference(numerator, Exact.product(Exact.expansion(value), d))) == 0 ? value : nil
    }

    /// `numerator / denominator` rounded to a double, with one correction by the exact residual `numerator - q denominator`.
    private static func roundedQuotient(_ numerator: Expansion, _ denominator: Expansion) -> Double {
        let divisor = Exact.rounded(denominator)
        let quotient = Exact.rounded(numerator) / divisor
        let residual = Exact.difference(numerator, Exact.product(Exact.expansion(quotient), denominator))
        return quotient + Exact.rounded(residual) / divisor
    }

    /// The exact sign of `|p - q|² - t²`, where `p` and `q` are exact rational points and `t` is a double threshold.
    ///
    /// With `deltaX = px qd - qx pd`, `deltaZ = pz qd - qz pd`, and `D = pd qd`, the difference of the points is
    /// `(deltaX, deltaZ) / D`. The sign is then that of `deltaX² + deltaZ² - (t D)²`, because `D² > 0`.
    static func squaredLengthSign(_ p: RoomClearanceRationalPoint, _ q: RoomClearanceRationalPoint, threshold: Double) -> Int {
        let deltaX = Exact.difference(Exact.product(p.x, q.d), Exact.product(q.x, p.d))
        let deltaZ = Exact.difference(Exact.product(p.z, q.d), Exact.product(q.z, p.d))
        let scaled = Exact.product(Exact.expansion(threshold), Exact.product(p.d, q.d))
        let squared = Exact.sum(Exact.product(deltaX, deltaX), Exact.product(deltaZ, deltaZ))
        return Exact.sign(Exact.difference(squared, Exact.product(scaled, scaled)))
    }

    /// The one-sided lower bound certified by the exact chord from `p` to `q`, or nil. The largest threshold that the
    /// exact length strictly exceeds gives `threshold.nextUp`. Equality certifies nothing.
    ///
    /// The caller must also confirm that the rounded reported chord is longer than that bound, so the public band cannot
    /// disagree with the certificate. See `RoomClearanceCrosscut.certifiedEnclosure`.
    static func certifiedLowerBound(_ p: RoomClearanceRationalPoint, _ q: RoomClearanceRationalPoint, thresholds: [Double]) -> Double? {
        thresholds
            .filter { squaredLengthSign(p, q, threshold: $0) > 0 }
            .max()?
            .nextUp
    }

    /// The one-sided upper bound certified by the exact chord from `p` to `q`, or nil. The smallest threshold that the
    /// exact length strictly undercuts gives `threshold.nextDown`, so that threshold stays outside the enclosure. Equality
    /// certifies nothing. The caller applies the same reported-length guard as for the lower bound.
    static func certifiedUpperBound(_ p: RoomClearanceRationalPoint, _ q: RoomClearanceRationalPoint, thresholds: [Double]) -> Double? {
        thresholds
            .filter { squaredLengthSign(p, q, threshold: $0) < 0 }
            .min()?
            .nextDown
    }
}

/// How an endpoint's coordinates were obtained. Provenance is decided by construction in the family that produced the
/// endpoint. It is never inferred from coordinate equality, so a computed point that rounds onto a stored corner keeps
/// `computed`.
enum RoomClearanceEndpointProvenance: Equatable {
    /// A polygon vertex copied from the stored geometry. Its coordinates are the stored doubles exactly.
    case storedVertex
    /// An exact rational point of the stored geometry. Its rounded coordinates are the reported endpoint.
    case exact(RoomClearanceRationalPoint)
    /// A rounded root of one circle. Its exact point lies on that circle, so its exact height is at least the circle's
    /// lowest point along every axis. The circle is the stored center and radius that the family intersected.
    case circleRoot(center: RoomArchitecturalPlanPoint, radius: Double)
    /// A rounded point on a polygon edge that is constant along `axis`. Its exact coordinate along `axis` is `height`.
    case planarEdge(axis: PlanAxis, height: Double)
    /// A rounded computation, such as a rounded interpolation or an unproven crossing.
    case computed

    /// True when the endpoint is an exact point of the stored geometry, so its exact coordinates are known.
    var isAuthoritative: Bool {
        switch self {
        case .storedVertex, .exact:
            return true
        case .circleRoot, .planarEdge, .computed:
            return false
        }
    }

    /// The exact point for an endpoint at `point`, or nil when the endpoint has no exact form.
    func rationalPoint(at point: RoomArchitecturalPlanPoint) -> RoomClearanceRationalPoint? {
        switch self {
        case .storedVertex:
            return .stored(point)
        case let .exact(rational):
            return rational
        case .circleRoot, .planarEdge, .computed:
            return nil
        }
    }
}

/// A chord endpoint with the coordinates a family reported and the provenance that family assigned to them.
struct RoomClearanceEndpoint: Equatable {
    let point: RoomArchitecturalPlanPoint
    let provenance: RoomClearanceEndpointProvenance

    /// A polygon vertex from the stored geometry.
    static func stored(_ point: RoomArchitecturalPlanPoint) -> RoomClearanceEndpoint {
        RoomClearanceEndpoint(point: point, provenance: .storedVertex)
    }

    /// A rounded computation whose exact coordinates are not known.
    static func computed(_ point: RoomArchitecturalPlanPoint) -> RoomClearanceEndpoint {
        RoomClearanceEndpoint(point: point, provenance: .computed)
    }

    /// The exact point that this endpoint's chord uses. An exact rational crossing is its own exact point, and it is not its
    /// rounded `point`. Every other endpoint is its stored double, which the chord uses exactly. Side and orientation
    /// decisions for a chord read this point, so a crossing's exact side is never taken from its rounded double.
    var exactPoint: RoomClearanceRationalPoint {
        if case let .exact(rational) = provenance {
            return rational
        }
        return .stored(point)
    }
}
