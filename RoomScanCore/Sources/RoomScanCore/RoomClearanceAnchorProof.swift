import Foundation

/// Exact proofs that a route anchor lies on its connector's closed chord (m1-route-anchor-chord-membership-fix).
///
/// A connector's anchor is a leg endpoint that the connector's exact chord passes through by construction. The stored
/// doubles of the chord can miss that point by rounding, so an anchor is trusted only with one of these proofs. Each proof
/// is an exact statement over exact numbers. No distance, perpendicular, projection, or ulp allowance establishes membership.
enum RoomClearanceAnchorProof: Equatable {
    /// The anchor is exactly on the closed stored-double chord that the connector reports.
    case reported
    /// The anchor is exactly on the closed chord of these exact rational points, which are the original construction points.
    case rational(first: RoomClearanceRationalPoint, second: RoomClearanceRationalPoint)
    /// The original endpoints lie on an exact construction line through the anchor, and the anchor lies between them.
    case constructedLine(RoomClearanceLineCertificate)
}

/// An exact construction direction, as two expansions over one common scale.
struct RoomClearanceExactDirection: Equatable {
    typealias Expansion = RoomClearanceExactArithmetic.Expansion

    let x: Expansion
    let z: Expansion

    /// True when the direction is not the zero vector.
    var isNonzero: Bool {
        RoomClearanceExactArithmetic.sign(x) != 0 || RoomClearanceExactArithmetic.sign(z) != 0
    }
}

/// An exact construction line through an anchor, with the exact side of each original chord endpoint along it.
///
/// `direction` is the unnormalised direction that the producing family used. Each side is the exact sign of the endpoint's
/// parameter along `direction` from the anchor: -1 before the anchor, 0 at it, and 1 after it. The anchor lies on the closed
/// chord exactly when the sides are opposite or zero and the endpoints are not both at the anchor. `isWithinClosedInterval`
/// is the closed-interval certificate: every endpoint that a family built from an edge parameter has that exact parameter in
/// [0, 1], so it is a point of its closed edge. A circle root is on its circle by its exact sign formula, so it needs no
/// parameter.
struct RoomClearanceLineCertificate: Equatable {
    let direction: RoomClearanceExactDirection
    let firstSide: Int
    let secondSide: Int
    let isWithinClosedInterval: Bool

    /// True when the anchor lies between two distinct original endpoints of a nondegenerate chord inside its closed interval.
    var placesAnchorOnChord: Bool {
        guard isWithinClosedInterval, direction.isNonzero else {
            return false
        }
        return firstSide * secondSide <= 0 && (firstSide != 0 || secondSide != 0)
    }
}

/// The endpoint records of the connector chord that a proof certifies. A proof is bound to these records, so it cannot be
/// reused for another chord, for example after an endpoint is replaced. Each record keeps its point and provenance.
struct RoomClearanceCertifiedChord: Equatable {
    let first: RoomClearanceEndpoint
    let second: RoomClearanceEndpoint

    /// True when `(a, b)` is this chord in either order, with identical endpoint records.
    func matches(_ a: RoomClearanceEndpoint, _ b: RoomClearanceEndpoint) -> Bool {
        (first == a && second == b) || (first == b && second == a)
    }

    /// True when the reported points of `(a, b)` are this chord's reported points, in either order.
    func matchesPoints(_ a: RoomArchitecturalPlanPoint, _ b: RoomArchitecturalPlanPoint) -> Bool {
        (first.point == a && second.point == b) || (first.point == b && second.point == a)
    }
}

/// A route anchor together with the proof that its chord passes through it. Only a certified anchor may establish that a
/// crossing or an approach passes through the anchor.
struct RoomClearanceCertifiedAnchor: Equatable {
    let point: RoomArchitecturalPlanPoint
    let proof: RoomClearanceAnchorProof
    /// The chord that a `.rational` or `.constructedLine` proof certifies. A reported proof has no chord of its own, so it is nil.
    let chord: RoomClearanceCertifiedChord?

    init(point: RoomArchitecturalPlanPoint, proof: RoomClearanceAnchorProof, chord: RoomClearanceCertifiedChord? = nil) {
        self.point = point
        self.proof = proof
        self.chord = chord
    }

    /// A raw point with stored-double membership. Raw-point compatibility wrappers use this proof.
    static func reported(_ point: RoomArchitecturalPlanPoint) -> RoomClearanceCertifiedAnchor {
        RoomClearanceCertifiedAnchor(point: point, proof: .reported)
    }

    /// True when the proof places the anchor on the closed chord of the stored points `first` and `second`. A reported proof is
    /// tested exactly on those stored doubles. Another proof applies only to the chord it certifies, matched by reported points.
    func isOnStoredChord(_ first: RoomArchitecturalPlanPoint, _ second: RoomArchitecturalPlanPoint) -> Bool {
        if proof == .reported {
            return Self.isOnClosedChord(
                RoomClearanceRationalPoint(point),
                RoomClearanceRationalPoint.stored(first),
                RoomClearanceRationalPoint.stored(second)
            )
        }
        guard let chord, chord.matchesPoints(first, second) else {
            return false
        }
        return isProvenOnOwnChord
    }

    /// True when the proof places the anchor on the exact closed chord of the endpoints `first` and `second`. A reported proof
    /// is tested exactly against that chord. A rational or constructed-line proof keeps its own original chord, so it stays
    /// valid even when the rounded reported endpoints miss the anchor. It applies only when `first` and `second` are the
    /// endpoint records it certified, so a replaced endpoint withdraws it.
    func isOnExactChord(_ first: RoomClearanceEndpoint, _ second: RoomClearanceEndpoint) -> Bool {
        if proof == .reported {
            return Self.isOnClosedChord(RoomClearanceRationalPoint(point), first.exactPoint, second.exactPoint)
        }
        guard let chord, chord.matches(first, second) else {
            return false
        }
        return isProvenOnOwnChord
    }

    private var isProvenOnOwnChord: Bool {
        switch proof {
        case .reported:
            return false
        case let .rational(first, second):
            return Self.isOnClosedChord(RoomClearanceRationalPoint(point), first, second)
        case let .constructedLine(certificate):
            return certificate.placesAnchorOnChord
        }
    }

    private static func isOnClosedChord(
        _ anchor: RoomClearanceRationalPoint,
        _ first: RoomClearanceRationalPoint,
        _ second: RoomClearanceRationalPoint
    ) -> Bool {
        !RoomClearanceRationalPoint.coincides(first, second) && RoomClearanceRationalPoint.isOnClosedSegment(anchor, first, second)
    }
}

/// Exact sides of points along an anchored construction line. Each side is the exact sign of a parameter, so no rounded
/// coordinate decides it.
enum RoomClearanceAnchorLine {
    typealias Arithmetic = RoomClearanceExactArithmetic

    /// The exact side of a rational point along `direction` from `origin`, or nil when the point is off that line.
    static func side(
        of point: RoomClearanceRationalPoint,
        origin: RoomArchitecturalPlanPoint,
        direction: RoomClearanceExactDirection
    ) -> Int? {
        guard direction.isNonzero else {
            return nil
        }
        // The offset from the origin is `(x - origin.x d, z - origin.z d)` over the positive or negative denominator `d`.
        let offsetX = Arithmetic.difference(point.x, Arithmetic.product(Arithmetic.expansion(origin.x), point.d))
        let offsetZ = Arithmetic.difference(point.z, Arithmetic.product(Arithmetic.expansion(origin.z), point.d))
        let cross = Arithmetic.difference(
            Arithmetic.product(offsetX, direction.z),
            Arithmetic.product(offsetZ, direction.x)
        )
        guard Arithmetic.sign(cross) == 0 else {
            return nil
        }
        let dot = Arithmetic.sum(Arithmetic.product(offsetX, direction.x), Arithmetic.product(offsetZ, direction.z))
        return Arithmetic.sign(dot) * Arithmetic.sign(point.d)
    }

    /// The exact side, along `direction` from `origin`, of the far or near root of a circle on that line. The far root has the
    /// larger parameter. The roots are `(along ± sqrt(discriminant)) / |direction|^2`, which the sign formulas below decide
    /// without forming a square root. Nil when the direction is zero or the line misses the circle exactly.
    static func side(
        onCircleOf center: RoomArchitecturalPlanPoint,
        radius: Double,
        origin: RoomArchitecturalPlanPoint,
        direction: RoomClearanceExactDirection,
        isFar: Bool
    ) -> Int? {
        let directionSquared = Arithmetic.sum(
            Arithmetic.product(direction.x, direction.x),
            Arithmetic.product(direction.z, direction.z)
        )
        guard Arithmetic.sign(directionSquared) > 0 else {
            return nil
        }
        let offsetX = Arithmetic.difference(Arithmetic.expansion(center.x), Arithmetic.expansion(origin.x))
        let offsetZ = Arithmetic.difference(Arithmetic.expansion(center.z), Arithmetic.expansion(origin.z))
        let along = Arithmetic.sum(Arithmetic.product(offsetX, direction.x), Arithmetic.product(offsetZ, direction.z))
        let radiusSquared = Arithmetic.product(Arithmetic.expansion(radius), Arithmetic.expansion(radius))
        let kappa = Arithmetic.difference(
            Arithmetic.sum(Arithmetic.product(offsetX, offsetX), Arithmetic.product(offsetZ, offsetZ)),
            radiusSquared
        )
        let discriminant = Arithmetic.difference(
            Arithmetic.product(along, along),
            Arithmetic.product(directionSquared, kappa)
        )
        guard Arithmetic.sign(discriminant) >= 0 else {
            return nil
        }
        let alongSign = Arithmetic.sign(along)
        let kappaSign = Arithmetic.sign(kappa)
        if isFar {
            // The sign of `along + sqrt(discriminant)`.
            if alongSign > 0 {
                return 1
            }
            if alongSign == 0 {
                return kappaSign == 0 ? 0 : 1
            }
            return -kappaSign
        }
        // The sign of `along - sqrt(discriminant)`.
        if alongSign < 0 {
            return -1
        }
        return kappaSign
    }

    /// The exact edge point `start + parameter (end - start)` at a double parameter, over the denominator one. The parameter is
    /// exact, so this is the exact point that a family's rounded endpoint approximates.
    static func edgePoint(
        from start: RoomArchitecturalPlanPoint,
        to end: RoomArchitecturalPlanPoint,
        parameter: Double
    ) -> RoomClearanceRationalPoint {
        let scale = Arithmetic.expansion(parameter)
        let x = Arithmetic.sum(
            Arithmetic.expansion(start.x),
            Arithmetic.product(scale, Arithmetic.difference(Arithmetic.expansion(end.x), Arithmetic.expansion(start.x)))
        )
        let z = Arithmetic.sum(
            Arithmetic.expansion(start.z),
            Arithmetic.product(scale, Arithmetic.difference(Arithmetic.expansion(end.z), Arithmetic.expansion(start.z)))
        )
        return RoomClearanceRationalPoint(x: x, z: z, d: Arithmetic.expansion(1))
    }

    /// The exact direction from `origin` toward `point`, scaled by a positive factor. Its sign convention is the one that
    /// `side(of:origin:direction:)` and `side(onCircleOf:...)` read, so the direction keeps the point's orientation.
    static func direction(from origin: RoomArchitecturalPlanPoint, to point: RoomClearanceRationalPoint) -> RoomClearanceExactDirection {
        let offsetX = Arithmetic.difference(point.x, Arithmetic.product(Arithmetic.expansion(origin.x), point.d))
        let offsetZ = Arithmetic.difference(point.z, Arithmetic.product(Arithmetic.expansion(origin.z), point.d))
        if Arithmetic.sign(point.d) < 0 {
            return RoomClearanceExactDirection(x: Arithmetic.negated(offsetX), z: Arithmetic.negated(offsetZ))
        }
        return RoomClearanceExactDirection(x: offsetX, z: offsetZ)
    }

    /// The exact side along `direction` from `origin` of the partner where the line meets the closed edge `start`-`end`, with
    /// whether that meeting point lies in the closed edge. The partner is `origin + lambda direction` on the edge line, so its
    /// side is the sign of `lambda`, and its edge parameter is `v`. Nil when the line is parallel to the edge.
    static func partnerSide(
        origin: RoomArchitecturalPlanPoint,
        direction: RoomClearanceExactDirection,
        edgeStart start: RoomArchitecturalPlanPoint,
        edgeEnd end: RoomArchitecturalPlanPoint
    ) -> (side: Int, isWithinEdge: Bool)? {
        let edgeX = Arithmetic.difference(Arithmetic.expansion(end.x), Arithmetic.expansion(start.x))
        let edgeZ = Arithmetic.difference(Arithmetic.expansion(end.z), Arithmetic.expansion(start.z))
        // Solving origin + lambda direction = start + v edge gives lambda = cross(w, edge) / den and v = cross(w, direction) / den.
        let wX = Arithmetic.difference(Arithmetic.expansion(start.x), Arithmetic.expansion(origin.x))
        let wZ = Arithmetic.difference(Arithmetic.expansion(start.z), Arithmetic.expansion(origin.z))
        let den = Arithmetic.difference(
            Arithmetic.product(direction.x, edgeZ),
            Arithmetic.product(direction.z, edgeX)
        )
        let denSign = Arithmetic.sign(den)
        guard denSign != 0 else {
            return nil
        }
        let lambdaNumerator = Arithmetic.difference(
            Arithmetic.product(wX, edgeZ),
            Arithmetic.product(wZ, edgeX)
        )
        let vNumerator = Arithmetic.difference(
            Arithmetic.product(wX, direction.z),
            Arithmetic.product(wZ, direction.x)
        )
        // v lies in [0, 1] exactly when vNumerator and den - vNumerator both have the sign of den or are zero.
        let isWithinEdge = Arithmetic.sign(vNumerator) * denSign >= 0
            && Arithmetic.sign(Arithmetic.difference(den, vNumerator)) * denSign >= 0
        return (side: Arithmetic.sign(lambdaNumerator) * denSign, isWithinEdge: isWithinEdge)
    }
}
