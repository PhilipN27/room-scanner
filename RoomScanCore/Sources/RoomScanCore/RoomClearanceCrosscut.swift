import Foundation

/// The clear width of a public route, measured as the minimum valid transversal crosscut.
///
/// A crosscut is a nonzero segment that:
/// - starts and ends on obstruction boundaries, which are atomic polygon edges or circles;
/// - has an entirely free interior: it meets no obstruction boundary except at its endpoints and
///   lies outside every obstruction;
/// - lies inside the room outline;
/// - crosses a route leg within that leg's extent, with its endpoints strictly on opposite sides.
///
/// Perpendicular chords are candidates, not the definition. Connectors come from route-independent
/// atomic features: vertex/vertex, vertex/projection, edge-pair closest points, and analytic circle
/// connectors. The route constraint filters them before the free-space check, so same-side connectors
/// are rejected, and so are connectors that cross a third obstruction. Opposite boundaries of one
/// concave shape can still form valid crosscuts.
///
/// Selection is deterministic. The width is the shortest valid length. Every valid crosscut within
/// `tieTolerance` of it is tied. The reported owners are the sorted union of the tied owners, and the
/// witness is the tie with the smallest length, sorted owners, leg index, and normalized endpoints.
enum RoomClearanceCrosscut {
    typealias Point = RoomArchitecturalPlanPoint
    typealias Geometry = RoomClearanceGeometry

    /// Crosscuts whose lengths differ by no more than this are tied. It is far below every threshold
    /// step, so it decides only which owners are unioned and never moves a band.
    static let tieTolerance = 1e-12

    private static let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance
    /// Unit directions whose cross product is below this are parallel.
    private static let parallelTolerance = 1e-9

    /// One straight route leg, with a unit direction and a length in meters.
    struct Leg: Equatable {
        let origin: Point
        let direction: Point
        let length: Double
        /// The exact stored far endpoint. `origin + length * direction` only approximates it, so membership uses this.
        let end: Point

        init(from start: Point, to end: Point) {
            let span = Geometry.subtract(end, start)
            let spanLength = Geometry.length(span)
            origin = start
            direction = Geometry.scale(span, 1 / spanLength)
            length = spanLength
            self.end = end
        }
    }

    struct Result: Equatable {
        let lengthMeters: Double
        let owners: [RoomClearanceObstructionID]
        let segment: RoomClearanceSegment
        /// A closed interval that contains the exact minimum width. It is a single point when every valid
        /// candidate is exact. It widens by rounding: one unit in the last place for an axis chord whose stored-double
        /// subtraction is not exact, and `rootUncertainty` for every other candidate that is not proven exact, angled
        /// chords included. A chord with a conflicting circle also spans the directed extent of every circle that it meets radially.
        let lowerBoundMeters: Double
        let upperBoundMeters: Double
        /// True when the witness is a closure-limit segment. It is either collinear with a leg's supporting line or a
        /// free boundary connector that ordinary crossing rejects. Either way it is the infimum of valid crosscuts
        /// that approach it, and it is not itself an ordinary valid crosscut.
        let isLimitWitness: Bool
    }

    /// A candidate segment and a bound, in meters, on how far its computed length can differ from the exact length.
    ///
    /// `anchor` is a leg endpoint that the chord passes through by construction, or nil. It is trusted only with its proof,
    /// as in `RoomClearanceCertifiedAnchor`. A proof that the anchor is on the chord lets the anchor decide the terminal
    /// crossing of the leg through it. Membership never comes from a distance or a rounding allowance. See
    /// `RoomClearanceClosureLimits.approachLeg`.
    ///
    /// `firstProvenance` and `secondProvenance` say how each endpoint's exact coordinates are known, by construction. A
    /// family that builds an exact point attaches it. Every other endpoint is `computed`, which is the default.
    struct Connector: Equatable {
        let first: Point
        let second: Point
        let uncertainty: Double
        let anchor: RoomClearanceCertifiedAnchor?
        let firstProvenance: RoomClearanceEndpointProvenance
        let secondProvenance: RoomClearanceEndpointProvenance

        init(
            first: Point,
            second: Point,
            uncertainty: Double = 0,
            anchor: RoomClearanceCertifiedAnchor? = nil,
            firstProvenance: RoomClearanceEndpointProvenance = .computed,
            secondProvenance: RoomClearanceEndpointProvenance = .computed
        ) {
            self.first = first
            self.second = second
            self.uncertainty = uncertainty
            self.anchor = anchor
            self.firstProvenance = firstProvenance
            self.secondProvenance = secondProvenance
        }
    }

    /// The rounding bound for every candidate that is not proven exact. Double-double roots and double-precision lengths
    /// are far inside it. That includes the rounded `hypot` of an angled chord, whose equality with a threshold is not
    /// proof of its exact length. It is also the only width that such a candidate can move, so it never decides a band
    /// unless a threshold lies within it.
    static let rootUncertainty = 1e-12

    /// The rounding bound of a candidate. Only a chord that `resolvedAxisChord` proves exact carries none. Every other
    /// candidate carries `rootUncertainty`, or the larger bound its connector declares, because a computed length is not
    /// proof of the exact length. This holds for polygon-only chords, mixed chords, and angled chords alike.
    private static func uncertainty(of connector: Connector, resolution: AxisResolution) -> Double {
        resolution.isExact ? 0 : max(connector.uncertainty, rootUncertainty)
    }

    /// The enclosure of a candidate's exact length, as lower and upper bounds in meters.
    ///
    /// - An exact axis chord has a point enclosure, and so does a conflicted polygon-polygon chord that passes the
    ///   independent polygon certificate. The raw resolution keeps its conflict either way.
    /// - A chord with exact provenance, no conflicting circle, and a common fixed coordinate has exact length
    ///   `|later - earlier|` on its free coordinate, even when that subtraction is not exact. Compensated arithmetic
    ///   encloses it to one unit in the last place, so the rounding is not a symmetric bound.
    /// - Any other candidate keeps its computed length, widened by its rounding bound. Its lower bound is raised to the
    ///   separation of its endpoints along one coordinate when each endpoint has a known interval there. Each such
    ///   separation is a lower bound on the exact length, so the enclosure stays certified.
    private static func enclosure(
        of connector: Connector,
        resolution: AxisResolution,
        length: Double,
        shapes: [RoomClearanceShape]
    ) -> (lower: Double, upper: Double) {
        if resolution.isExact || hasIndependentPolygonCertificate(resolution, shapes: shapes) {
            return (length, length)
        }
        // A candidate is longer than `tolerance`, so the free axis is the one that carries the length. For an axis
        // chord the fixed coordinate agrees within `rootUncertainty`.
        let free: PlanAxis = abs(resolution.second.x - resolution.first.x) > abs(resolution.second.z - resolution.first.z) ? .x : .z
        if resolution.hasExactProvenance,
           !resolution.hasConflictingCircle,
           resolution.first.coordinate(free.other) == resolution.second.coordinate(free.other) {
            let later = max(resolution.first.coordinate(free), resolution.second.coordinate(free))
            let earlier = min(resolution.first.coordinate(free), resolution.second.coordinate(free))
            return RoomClearanceDoubleDouble.sumEnclosure(later, -earlier)
        }
        let bound = uncertainty(of: connector, resolution: resolution)
        var lower = length - bound
        for axis in [PlanAxis.x, PlanAxis.z] {
            let proven = resolution.hasExactProvenance && axis == free
            guard let first = coordinateInterval(
                    of: resolution.first,
                    axis: axis,
                    proven: proven,
                    conflicting: resolution.hasConflictingCircle,
                    shapes: shapes
                  ),
                  let second = coordinateInterval(
                    of: resolution.second,
                    axis: axis,
                    proven: proven,
                    conflicting: resolution.hasConflictingCircle,
                    shapes: shapes
                  )
            else {
                continue
            }
            lower = max(lower, separation(first, second))
        }
        return (min(lower, length + bound), length + bound)
    }

    /// The enclosure of a candidate after the exact threshold certificate. A candidate whose exact length is certifiably
    /// above a threshold has its lower bound raised to that threshold's next double, so the threshold stays outside the
    /// enclosure. A chord whose endpoints are both authoritative certifies over its rational endpoints, so a crossing with
    /// exact provenance is certified without its rounding bound. Every other candidate certifies over its stored
    /// endpoints with its margin. A conflicting circle or an exact candidate never takes this path.
    ///
    /// The certified bound must not exceed the rounded reported length, so the public band and the certificate agree.
    static func certifiedEnclosure(
        of connector: Connector,
        resolution: AxisResolution,
        length: Double,
        shapes: [RoomClearanceShape],
        thresholds: [Double]
    ) -> (lower: Double, upper: Double) {
        var bounds = enclosure(of: connector, resolution: resolution, length: length, shapes: shapes)
        guard !resolution.isExact, !resolution.hasConflictingCircle else {
            return bounds
        }
        let margin = certificateMargin(of: connector, resolution: resolution)
        if margin == 0,
           let first = connector.firstProvenance.rationalPoint(at: connector.first),
           let second = connector.secondProvenance.rationalPoint(at: connector.second) {
            // Exact endpoints certify both sides, so a sub-threshold chord is no longer widened over the threshold.
            if let certified = RoomClearanceRationalPoint.certifiedLowerBound(first, second, thresholds: thresholds),
               certified <= length {
                bounds.lower = min(max(bounds.lower, certified), bounds.upper)
            }
            if let certified = RoomClearanceRationalPoint.certifiedUpperBound(first, second, thresholds: thresholds),
               certified >= length {
                bounds.upper = min(bounds.upper, certified)
            }
            return bounds
        }
        guard let certified = certifiedLowerBound(resolution.first, resolution.second, thresholds: thresholds, margin: margin),
              certified <= length
        else {
            return bounds
        }
        bounds.lower = min(max(bounds.lower, certified), bounds.upper)
        return bounds
    }

    /// The margin that a candidate's exact length must clear before the threshold certificate applies.
    ///
    /// Zero margin needs all of these: zero declared uncertainty, unreplaced endpoints, and explicit authoritative
    /// provenance on both endpoints. It also needs either an anchor, as for stored anchored corners, or two exact
    /// rational crossings. Authoritative means a stored polygon vertex or an exact rational point, assigned by the
    /// family that built the chord. Both are exact points, so the chord's exact length is the rational distance, and
    /// the certificate needs no rounding bound. Coordinates never establish provenance. A computed endpoint that rounds
    /// onto a stored corner keeps `computed`, so it keeps its bound. Every other candidate keeps its rounding bound.
    static func certificateMargin(of connector: Connector, resolution: AxisResolution) -> Double {
        guard connector.uncertainty == 0,
              resolution.first == connector.first,
              resolution.second == connector.second,
              connector.firstProvenance.isAuthoritative,
              connector.secondProvenance.isAuthoritative,
              connector.anchor != nil || (isExactRational(connector.firstProvenance) && isExactRational(connector.secondProvenance))
        else {
            return uncertainty(of: connector, resolution: resolution)
        }
        return 0
    }

    /// The endpoint of a connector that a resolution reports as `point`. A point that the resolution kept is the connector's
    /// own endpoint, so it keeps that endpoint's provenance. A point that the resolution replaced is computed.
    private static func endpoint(_ point: Point, of connector: Connector, isFirst: Bool) -> RoomClearanceEndpoint {
        if isFirst {
            return RoomClearanceEndpoint(
                point: point,
                provenance: point == connector.first ? connector.firstProvenance : .computed
            )
        }
        return RoomClearanceEndpoint(
            point: point,
            provenance: point == connector.second ? connector.secondProvenance : .computed
        )
    }

    private static func isExactRational(_ provenance: RoomClearanceEndpointProvenance) -> Bool {
        if case .exact = provenance {
            return true
        }
        return false
    }

    /// The one-sided lower bound that the exact squared length certifies for a stored chord, or nil.
    ///
    /// A candidate's exact length lies within `margin` of its stored chord, so the exact length exceeds a threshold `t`
    /// when the stored chord's exact squared length exceeds `(t + margin)²`. The check uses the next double above
    /// `t + margin`, so rounding the sum cannot understate it. The largest certified threshold gives the bound `t.nextUp`,
    /// which keeps every certified threshold outside the enclosure. A chord within the margin of a threshold certifies
    /// nothing, because its exact length can fall on either side. With no margin, a chord longer than `t` certifies `t`.
    static func certifiedLowerBound(_ first: Point, _ second: Point, thresholds: [Double], margin: Double = 0) -> Double? {
        thresholds
            .filter { threshold in
                let limit = margin > 0 ? (threshold + margin).nextUp : threshold
                return RoomClearanceExactPredicates.squaredLengthSign(first, second, threshold: limit) > 0
            }
            .max()?
            .nextUp
    }

    /// A closed interval that contains an endpoint's exact coordinate along `axis`, or nil when none is known. The
    /// coordinate is exact when `proven` says so, or when the endpoint is a polygon vertex or an edge point whose
    /// constant coordinate is `axis`. An exact coordinate stands alone only when no conflicting circle meets the endpoint.
    /// Otherwise the interval is the hull of the exact point, when there is one, and the directed `center ± radius`
    /// extent of every circle that the endpoint meets radially within `rootUncertainty`, coaxial or not. Identical circles give
    /// the same extent, and the hull never depends on shape order. A conflicting circle's true boundary can be the
    /// shorter one, so the hull keeps it inside the enclosure.
    private static func coordinateInterval(
        of endpoint: Point,
        axis: PlanAxis,
        proven: Bool,
        conflicting: Bool,
        shapes: [RoomClearanceShape]
    ) -> (lower: Double, upper: Double)? {
        let value = endpoint.coordinate(axis)
        let exact = proven || hasExactFreeCoordinate(endpoint, fixed: axis.other, shapes: shapes)
        if exact, !conflicting {
            return (lower: value, upper: value)
        }
        var interval: (lower: Double, upper: Double)? = exact ? (lower: value, upper: value) : nil
        for shape in shapes {
            guard case let .circle(center, radius, _) = shape,
                  abs(Geometry.distance(endpoint, center) - radius) <= rootUncertainty
            else {
                continue
            }
            let extent = (
                lower: RoomClearanceDoubleDouble.sumEnclosure(center.coordinate(axis), -radius).lower,
                upper: RoomClearanceDoubleDouble.sumEnclosure(center.coordinate(axis), radius).upper
            )
            if let current = interval {
                interval = (min(current.lower, extent.lower), max(current.upper, extent.upper))
            } else {
                interval = extent
            }
        }
        return interval
    }

    /// A lower bound on the separation of two coordinates that lie in the given closed intervals. It is zero when the
    /// intervals overlap, and otherwise the rounded-down gap between the nearer ends.
    private static func separation(
        _ first: (lower: Double, upper: Double),
        _ second: (lower: Double, upper: Double)
    ) -> Double {
        if first.lower > second.upper {
            return RoomClearanceDoubleDouble.sumEnclosure(first.lower, -second.upper).lower
        }
        if second.lower > first.upper {
            return RoomClearanceDoubleDouble.sumEnclosure(second.lower, -first.upper).lower
        }
        return 0
    }

    // MARK: Exact axis chords

    /// A candidate's endpoints after axis reconstruction. `isExact` is true only when the chord is an exact axis chord on
    /// stored doubles, so the measured length carries no rounding bound. `isAxis` is true when the fixed coordinates
    /// agree within `rootUncertainty`, so the axis rule governs the chord even when its exactness is not proven.
    /// `hasExactProvenance` is true when both endpoints are exact points of the geometry, a polygon point or an exact
    /// circle point, so only the transverse or subtraction proof failed. Otherwise the endpoints are unchanged.
    /// `hasConflictingCircle` is true when a polygon endpoint meets a circle radially that is off-axis, or that is coaxial
    /// with an exact `center ± radius` differing from the polygon coordinate or carrying a residual. Such a chord is never
    /// exact, keeps its candidate coordinates, and has no exact-provenance subtraction privilege.
    struct AxisResolution {
        let first: Point
        let second: Point
        let isAxis: Bool
        let hasExactProvenance: Bool
        let isExact: Bool
        let hasConflictingCircle: Bool
    }

    /// Reconstructs an axis-aligned chord from original canonical geometry, so that it can be exact.
    ///
    /// A chord is an axis chord when both endpoints share one coordinate within `rootUncertainty`. It is exact only when
    /// each of these is proven on stored doubles:
    /// - the fixed coordinates are identical, so the chord has no transverse component;
    /// - each endpoint has eligible provenance: a polygon vertex, a point on an axis-aligned polygon edge whose free
    ///   coordinate is that edge's constant, or the boundary point of one unique circle with an exact `center ± radius`;
    /// - every circle that a polygon endpoint meets radially agrees with it exactly: each such circle is exactly coaxial,
    ///   and its exact `center ± radius` equals the polygon coordinate, with no residual;
    /// - the free-coordinate subtraction is exact, by compensated arithmetic. Polygon-only chords get the same proof.
    ///
    /// Polygon provenance is not enough by itself. A polygon endpoint that any circle meets radially, coaxial or not, is
    /// not certified, whatever the shape order. An off-axis circle has no exact `center ± radius` on the candidate axis,
    /// so it always conflicts, even when its on-axis extremum happens to equal the polygon coordinate. The chord keeps its
    /// candidate coordinates, is not exact, has no exact-provenance subtraction privilege, and reports
    /// `hasConflictingCircle`, so its enclosure spans the polygon point and every matching circle's extent. Only an
    /// endpoint without polygon provenance may be replaced by a circle point, and only when exactly one circle matches it
    /// and that circle is exactly coaxial. Several matches decline reconstruction in any order. A chord that fails a
    /// proof keeps its endpoints, is not exact, and keeps a rounding bound.
    static func resolvedAxisChord(_ connector: Connector, shapes: [RoomClearanceShape]) -> AxisResolution {
        let axes = [PlanAxis.x, PlanAxis.z].filter { fixed in
            abs(connector.first.coordinate(fixed) - connector.second.coordinate(fixed)) <= rootUncertainty
        }
        let resolutions = axes.map { exactAxisChord(connector, fixed: $0, shapes: shapes) }
        if let exact = resolutions.first(where: \.isExact) {
            return exact
        }
        return resolutions.first ?? AxisResolution(
            first: connector.first,
            second: connector.second,
            isAxis: false,
            hasExactProvenance: false,
            isExact: false,
            hasConflictingCircle: false
        )
    }

    /// A circle that an endpoint meets radially: the endpoint's distance to the center differs from the radius by at most
    /// `rootUncertainty`. The center may sit off the candidate axis. `exactFree` is the exact `center ± radius` on the
    /// endpoint's side of the center. It is nil unless the circle is exactly coaxial with the endpoint, and nil also
    /// when that sum has a compensated residual. Only an exactly coaxial match can supply an exact free coordinate.
    private struct AxisCircleMatch {
        let center: Point
        let radius: Double
        let exactFree: Double?
    }

    /// The circles that `endpoint` meets radially, in shape order. Every match counts, coaxial or not, exact or not.
    /// A circle outside the radial bound does not participate at all.
    private static func axisCircleMatches(of endpoint: Point, fixed: PlanAxis, shapes: [RoomClearanceShape]) -> [AxisCircleMatch] {
        let free = fixed.other
        var matches: [AxisCircleMatch] = []
        for shape in shapes {
            guard case let .circle(center, radius, _) = shape,
                  abs(Geometry.distance(endpoint, center) - radius) <= rootUncertainty
            else {
                continue
            }
            var exactFree: Double?
            if center.coordinate(fixed) == endpoint.coordinate(fixed) {
                let offset = endpoint.coordinate(free) - center.coordinate(free)
                let signedRadius = offset >= 0 ? radius : -radius
                let centerFree = center.coordinate(free)
                exactFree = RoomClearanceDoubleDouble.isExactSum(centerFree, signedRadius) ? centerFree + signedRadius : nil
            }
            matches.append(AxisCircleMatch(center: center, radius: radius, exactFree: exactFree))
        }
        return matches
    }

    /// The chord resolved along one fixed axis. A polygon endpoint keeps its point only when every circle that it meets
    /// radially agrees with it exactly. An off-axis match never agrees, so it conflicts, and so does a coaxial match whose
    /// exact `center ± radius` differs from the polygon coordinate or has a residual. A conflict keeps the candidate
    /// coordinates. An endpoint without polygon provenance takes the exact point of its one matching circle, when that
    /// circle is exactly coaxial and that point is exact. The chord is exact only when the transverse and subtraction
    /// proofs also hold.
    private static func exactAxisChord(_ connector: Connector, fixed: PlanAxis, shapes: [RoomClearanceShape]) -> AxisResolution {
        let free = fixed.other
        var endpoints: [Point] = []
        var isProven = true
        var hasConflict = false
        for (endpoint, provenance) in [(connector.first, connector.firstProvenance), (connector.second, connector.secondProvenance)] {
            // An exact rational endpoint proves the chord only when its reported double is that exact point. A rounded
            // crossing keeps its exact rational certificate, and its reported subtraction is not a proof.
            if case let .exact(rational) = provenance, !rational.reports(endpoint) {
                isProven = false
            }
            let matches = axisCircleMatches(of: endpoint, fixed: fixed, shapes: shapes)
            if hasExactFreeCoordinate(endpoint, fixed: fixed, shapes: shapes) {
                if matches.contains(where: { $0.exactFree != endpoint.coordinate(free) }) {
                    hasConflict = true
                }
                endpoints.append(endpoint)
            } else if matches.count == 1, let exactFree = matches[0].exactFree {
                endpoints.append(endpoint
                    .replacing(fixed, with: matches[0].center.coordinate(fixed))
                    .replacing(free, with: exactFree))
            } else {
                isProven = false
                endpoints.append(endpoint)
            }
        }
        if hasConflict {
            // A conflict keeps each polygon endpoint where it is. A circle-only endpoint keeps its exact circle point,
            // which is sound on its own. The chord is never exact and has no exact-provenance privileges.
            return AxisResolution(
                first: endpoints[0],
                second: endpoints[1],
                isAxis: true,
                hasExactProvenance: false,
                isExact: false,
                hasConflictingCircle: true
            )
        }
        guard isProven else {
            return AxisResolution(
                first: connector.first,
                second: connector.second,
                isAxis: true,
                hasExactProvenance: false,
                isExact: false,
                hasConflictingCircle: false
            )
        }
        let first = endpoints[0]
        let second = endpoints[1]
        let isExact = first.coordinate(fixed) == second.coordinate(fixed)
            && RoomClearanceDoubleDouble.isExactSum(second.coordinate(free), -first.coordinate(free))
        return AxisResolution(
            first: first,
            second: second,
            isAxis: true,
            hasExactProvenance: true,
            isExact: isExact,
            hasConflictingCircle: false
        )
    }

    /// True when the endpoint's free coordinate is an exact canonical value: it is a polygon vertex, or it lies on a
    /// polygon edge whose free coordinate is the same constant and whose span covers the endpoint's fixed coordinate.
    private static func hasExactFreeCoordinate(_ endpoint: Point, fixed: PlanAxis, shapes: [RoomClearanceShape]) -> Bool {
        let free = fixed.other
        for shape in shapes {
            guard case let .polygon(corners, _, _) = shape else {
                continue
            }
            if corners.contains(endpoint) {
                return true
            }
            for (start, end) in Geometry.edges(of: corners) {
                guard start.coordinate(free) == end.coordinate(free), start.coordinate(free) == endpoint.coordinate(free) else {
                    continue
                }
                let low = min(start.coordinate(fixed), end.coordinate(fixed))
                let high = max(start.coordinate(fixed), end.coordinate(fixed))
                if low <= endpoint.coordinate(fixed), endpoint.coordinate(fixed) <= high {
                    return true
                }
            }
        }
        return false
    }

    /// The independent polygon certificate. It recovers the exact length of a conflicted axis chord whose endpoints are
    /// both polygon points, without changing the raw resolution, rebinding an endpoint, or dropping any other candidate.
    ///
    /// - Both endpoints have exact polygon provenance along the chord, and their fixed coordinates are identical.
    /// - The free subtraction is exact by compensated arithmetic, so the length is the stored polygon difference.
    /// - Every circle that an endpoint meets radially either reconstructs that endpoint exactly, or lies strictly clear
    ///   of it by an exact-sign squared distance. A rounded distance or double-double sign never proves clearance.
    ///
    /// Off-axis circles conflict, so they qualify only through the clearance rule. A strictly inside, boundary, or
    /// unproven match withdraws the certificate.
    private static func hasIndependentPolygonCertificate(_ resolution: AxisResolution, shapes: [RoomClearanceShape]) -> Bool {
        guard resolution.hasConflictingCircle else {
            return false
        }
        for fixed in [PlanAxis.x, PlanAxis.z] where resolution.first.coordinate(fixed) == resolution.second.coordinate(fixed) {
            let free = fixed.other
            guard hasExactFreeCoordinate(resolution.first, fixed: fixed, shapes: shapes),
                  hasExactFreeCoordinate(resolution.second, fixed: fixed, shapes: shapes)
            else {
                return false
            }
            let later = max(resolution.first.coordinate(free), resolution.second.coordinate(free))
            let earlier = min(resolution.first.coordinate(free), resolution.second.coordinate(free))
            guard RoomClearanceDoubleDouble.isExactSum(later, -earlier) else {
                return false
            }
            return [resolution.first, resolution.second].allSatisfy { endpoint in
                axisCircleMatches(of: endpoint, fixed: fixed, shapes: shapes).allSatisfy { match in
                    match.exactFree == endpoint.coordinate(free)
                        || RoomClearanceExactPredicates.squaredDistanceSign(endpoint, center: match.center, radius: match.radius) > 0
                }
            }
        }
        return false
    }

    // MARK: Minimum crosscut

    /// The minimum valid crosscut across all route legs, or nil when no valid crosscut exists.
    ///
    /// Valid candidates are scanned in order of length. The scan stops once a candidate's length, less its
    /// root bound, exceeds the smallest upper bound found so far, because no later candidate can lower the
    /// lower bound. The result carries the enclosure of the exact minimum, from the lower and upper bounds.
    ///
    /// `thresholds` are the band thresholds that the caller must not see inside the enclosure. A candidate whose stored
    /// chord the exact squared length proves longer than one of them keeps the enclosure above it. See `certifiedLowerBound`.
    static func minimum(
        legs: [Leg],
        shapes: [RoomClearanceShape],
        isInRoom: (Point) -> Bool,
        thresholds: [Double] = []
    ) -> Result? {
        var candidates: [Candidate] = []
        for connector in connectors(shapes, legs: legs) {
            let resolution = resolvedAxisChord(connector, shapes: shapes)
            let length = Geometry.distance(resolution.first, resolution.second)
            guard length > tolerance else {
                continue
            }
            // An anchored chord that keeps its endpoints crosses its leg's line at the anchor, so its proof decides terminal
            // membership. A resolution that moved an endpoint no longer carries that exact chord, so it gets no proof.
            let keepsEndpoints = resolution.first == connector.first && resolution.second == connector.second
            let proof = keepsEndpoints ? connector.anchor : nil
            if let leg = crossedLeg(
                resolution.first,
                resolution.second,
                legs: legs,
                certifiedAnchor: proof
            ) {
                let bounds = certifiedEnclosure(
                    of: connector,
                    resolution: resolution,
                    length: length,
                    shapes: shapes,
                    thresholds: thresholds
                )
                candidates.append(candidate(
                    connector: connector,
                    resolution: resolution,
                    length: length,
                    bounds: bounds,
                    leg: leg,
                    isLimit: false
                ))
                continue
            }
            // A free connector that ordinary crossing rejects is offered to the closure-limit path unchanged. Its own
            // endpoints are reported, never projected onto a leg or another boundary, and it is a limit only when its
            // endpoints approach the leg from opposite sides.
            // An endpoint that the resolution kept keeps its provenance, so an exact rational crossing decides its side.
            let firstEndpoint = endpoint(resolution.first, of: connector, isFirst: true)
            let secondEndpoint = endpoint(resolution.second, of: connector, isFirst: false)
            guard isFreeCrosscut(firstEndpoint, secondEndpoint, shapes: shapes, isInRoom: isInRoom),
                  let limitLeg = RoomClearanceClosureLimits.approachLeg(
                      firstEndpoint,
                      secondEndpoint,
                      certifiedAnchor: proof,
                      legs: legs,
                      shapes: shapes,
                      isInRoom: isInRoom
                  )
            else {
                continue
            }
            let bounds = certifiedEnclosure(
                of: connector,
                resolution: resolution,
                length: length,
                shapes: shapes,
                thresholds: thresholds
            )
            candidates.append(candidate(
                connector: connector,
                resolution: resolution,
                length: length,
                bounds: bounds,
                leg: limitLeg,
                isLimit: true
            ))
        }
        // Closure-limit segments on a leg's supporting line measure through the same pipeline. They are infimum
        // witnesses, not crossings, so their leg comes from the enumeration rather than from `crossedLeg`.
        for limit in RoomClearanceClosureLimits.candidates(legs: legs, shapes: shapes, isInRoom: isInRoom) {
            let connector = Connector(
                first: limit.first,
                second: limit.second,
                firstProvenance: limit.firstProvenance,
                secondProvenance: limit.secondProvenance
            )
            let resolution = resolvedAxisChord(connector, shapes: shapes)
            let length = Geometry.distance(resolution.first, resolution.second)
            guard length > tolerance else {
                continue
            }
            let bounds = certifiedEnclosure(
                of: connector,
                resolution: resolution,
                length: length,
                shapes: shapes,
                thresholds: thresholds
            )
            candidates.append(candidate(
                connector: connector,
                resolution: resolution,
                length: length,
                bounds: bounds,
                leg: limit.leg,
                isLimit: true
            ))
        }
        candidates.sort(by: Candidate.isOrderedBefore)
        // The free candidates in length order. An uncertain circle-root chord that the tangent bound proves no shorter than
        // a certified face is left out of selection, so it neither sets the minimum nor the enclosure. Faces never leave.
        let free = candidates.filter {
            isFreeCrosscut($0.firstEndpoint, $0.secondEndpoint, shapes: shapes, isInRoom: isInRoom)
        }
        let faces = free.compactMap(\.face)
        let selected = free.filter { candidate in
            guard let connector = candidate.tangentConnector else {
                return true
            }
            return !faces.contains { RoomClearanceTangentBound.isNoShorter(connector, than: $0) }
        }

        var minimumLength: Double?
        var lowerBound = Double.infinity
        var upperBound = Double.infinity
        var ties: [Tie] = []
        for candidate in selected {
            if upperBound.isFinite, candidate.length - rootUncertainty > upperBound {
                break
            }
            let shortest = minimumLength ?? candidate.length
            minimumLength = shortest
            lowerBound = min(lowerBound, candidate.lowerLength)
            upperBound = min(upperBound, candidate.upperLength)
            if candidate.length <= shortest + tieTolerance {
                ties.append(Tie(candidate: candidate, owners: ownersOfCrosscut(candidate, shapes: shapes)))
            }
        }
        guard let minimumLength, let chosen = ties.min(by: Tie.isOrderedBefore) else {
            return nil
        }
        let owners = Array(Set(ties.flatMap(\.owners))).sorted()
        return Result(
            lengthMeters: minimumLength,
            owners: owners,
            segment: chosen.candidate.normalizedSegment,
            lowerBoundMeters: min(lowerBound, minimumLength),
            upperBoundMeters: max(upperBound, minimumLength),
            isLimitWitness: chosen.candidate.isLimit
        )
    }

    /// A candidate for a resolved chord, with the facts that the global lower-bound proof reads. The tangent connector is set
    /// only for an uncertain chord that keeps its connector's endpoints, so an exact chord and a rebound chord are never
    /// excluded. The face is set only for a point-certified chord. See `RoomClearanceTangentBound`.
    private static func candidate(
        connector: Connector,
        resolution: AxisResolution,
        length: Double,
        bounds: (lower: Double, upper: Double),
        leg: Int,
        isLimit: Bool
    ) -> Candidate {
        let keepsEndpoints = resolution.first == connector.first && resolution.second == connector.second
        return Candidate(
            first: resolution.first,
            second: resolution.second,
            firstEndpoint: endpoint(resolution.first, of: connector, isFirst: true),
            secondEndpoint: endpoint(resolution.second, of: connector, isFirst: false),
            length: length,
            leg: leg,
            isLimit: isLimit,
            lowerLength: bounds.lower,
            upperLength: bounds.upper,
            face: RoomClearanceTangentBound.face(
                first: resolution.first,
                second: resolution.second,
                firstProvenance: connector.firstProvenance,
                secondProvenance: connector.secondProvenance,
                lengths: bounds
            ),
            tangentConnector: resolution.isExact || !keepsEndpoints ? nil : connector
        )
    }

    /// The index of the leg that the crosscut crosses, or nil. Two kinds of crossing count.
    ///
    /// A leg crossing meets the leg's extent, and the crosscut's endpoints lie strictly on opposite sides of the
    /// leg's line. The first and last waypoints are crossing stations: a crosscut through the first waypoint
    /// crosses the first leg there, and a crosscut through the last waypoint crosses the last leg there. Interior
    /// ends of a leg belong to the neighbouring leg, so they are checked by the waypoint rule below.
    ///
    /// A waypoint crossing needs an interior waypoint on the crosscut. The crosscut is valid through that waypoint
    /// when its endpoints lie strictly on opposite sides of the supporting line of at least one incident leg. The
    /// neighbouring waypoints need not straddle the crosscut, so a route that turns back at the waypoint still
    /// limits the width through it. Terminal waypoints keep the per-leg rule above.
    ///
    /// `anchor` is a raw point, which is trusted only as exact stored-double membership on the stored chord. See
    /// `crossedLeg(_:_:legs:certifiedAnchor:)`.
    static func crossedLeg(_ first: Point, _ second: Point, legs: [Leg], anchor: Point? = nil) -> Int? {
        crossedLeg(first, second, legs: legs, certifiedAnchor: anchor.map { .reported($0) })
    }

    /// `certifiedAnchor` is the chord's anchor with its proof, or nil. See `Connector`. A proof that places the anchor on the
    /// chord, and an anchor on a leg's line inside that leg, is the chord's crossing with that leg, so it alone decides the
    /// terminal ends of that leg. An anchor that the proof does not place on the chord is ignored, so the stored chord decides.
    static func crossedLeg(
        _ first: Point,
        _ second: Point,
        legs: [Leg],
        certifiedAnchor anchor: RoomClearanceCertifiedAnchor?
    ) -> Int? {
        for (index, leg) in legs.enumerated() where separates(first, second, leg: leg) {
            let firstSide = side(of: first, leg: leg)
            let fraction = firstSide / (firstSide - side(of: second, leg: leg))
            let crossing = Geometry.add(first, Geometry.scale(Geometry.subtract(second, first), fraction))
            let along = Geometry.dot(Geometry.subtract(crossing, leg.origin), leg.direction)
            // A terminal end is decided exactly, with no tolerance: by the anchor when it lies on the chord and on the line, and
            // otherwise by the stored origin or end. An interior end keeps its margin, because the neighbouring leg owns the waypoint.
            let anchored = anchorMembership(anchor, first, second, leg: leg)
            let startsInLeg = index == 0
                ? anchored ?? crossesTerminalEnd(first, second, leg: leg, atStart: true)
                : along > tolerance
            let endsInLeg = index == legs.count - 1
                ? anchored ?? crossesTerminalEnd(first, second, leg: leg, atStart: false)
                : along < leg.length - tolerance
            if startsInLeg, endsInLeg {
                return index
            }
        }
        guard legs.count > 1 else {
            return nil
        }
        for index in 1..<legs.count {
            let vertex = legs[index].origin
            guard Geometry.distance(vertex, Geometry.closestPointOnSegment(vertex, first, second)) <= tolerance,
                  Geometry.distance(vertex, first) > tolerance,
                  Geometry.distance(vertex, second) > tolerance
            else {
                continue
            }
            // The incident legs are the one that ends at the waypoint and the one that starts there. A chord that misses the
            // waypoint by less than the length tolerance is not through it. Its crossing with the incident leg must still lie
            // in the closed leg, decided exactly, so a near miss beyond that leg's end is not admitted as a crossing.
            for incident in [index - 1, index] where separates(first, second, leg: legs[incident]) {
                let inClosedLeg = anchorMembership(anchor, first, second, leg: legs[incident])
                    ?? RoomClearanceClosureLimits.crossesClosedLeg(first, second, leg: legs[incident])
                if inClosedLeg {
                    return incident
                }
            }
        }
        return nil
    }

    /// True when the exact crossing of `first`-`second` with the leg's line lies at or after the stored origin (`atStart`),
    /// or at or before the stored end. The line runs through the stored origin and end, and the crossing is decided by
    /// exact signs over that line, so the stored end is included exactly and any crossing beyond it is rejected. The chord
    /// must already separate the leg's supporting line beyond the tolerance band, which `separates` guarantees, so the
    /// exact line through the stored endpoints has the same two strict sides.
    private static func crossesTerminalEnd(_ first: Point, _ second: Point, leg: Leg, atStart: Bool) -> Bool {
        let direction = RoomClearanceRationalPoint.exactVector(from: leg.origin, to: leg.end)
        guard let crossing = RoomClearanceRationalPoint.lineEdgeCrossing(
            origin: leg.origin,
            direction: direction,
            start: first,
            end: second
        ) else {
            return false
        }
        if atStart {
            return crossing.stationSign(origin: leg.origin, direction: direction) >= 0
        }
        return crossing.stationSign(origin: leg.end, direction: direction) <= 0
    }

    /// The exact membership of a certified anchor that the proof places on the chord and that lies exactly on the leg's line.
    /// It is true when the anchor is in the closed leg, and false when it is outside it. It is nil when there is no anchor,
    /// the proof does not place the anchor on the chord, or the anchor is off the leg's line, so the stored chord decides.
    private static func anchorMembership(
        _ anchor: RoomClearanceCertifiedAnchor?,
        _ first: Point,
        _ second: Point,
        leg: Leg
    ) -> Bool? {
        guard let anchor, anchor.isOnStoredChord(first, second) else {
            return nil
        }
        let exactAnchor = RoomClearanceExactPoint(anchor.point)
        let origin = RoomClearanceExactPoint(leg.origin)
        let end = RoomClearanceExactPoint(leg.end)
        guard RoomClearanceExactPredicates.orientation(origin, end, exactAnchor) == 0 else {
            return nil
        }
        return RoomClearanceExactPredicates.isOnClosedSegment(exactAnchor, origin, end)
    }

    /// True when the endpoints lie strictly on opposite sides of the leg's supporting line, beyond the tolerance band.
    private static func separates(_ first: Point, _ second: Point, leg: Leg) -> Bool {
        let firstSide = side(of: first, leg: leg)
        let secondSide = side(of: second, leg: leg)
        return (firstSide > tolerance && secondSide < -tolerance) || (firstSide < -tolerance && secondSide > tolerance)
    }

    private static func side(of point: Point, leg: Leg) -> Double {
        Geometry.cross(leg.direction, Geometry.subtract(point, leg.origin))
    }

    // MARK: Free space

    /// The free test for a chord whose endpoints keep their provenance. A chord with an exact rational endpoint is decided
    /// on its exact points by `RoomClearanceConstructiveTopology.isFreeChord`, so the rounded double of a crossing never
    /// decides its side or its interior contact. Any other chord keeps the rounded test on its reported points.
    static func isFreeCrosscut(
        _ first: RoomClearanceEndpoint,
        _ second: RoomClearanceEndpoint,
        shapes: [RoomClearanceShape],
        isInRoom: (Point) -> Bool
    ) -> Bool {
        guard isExactRational(first.provenance) || isExactRational(second.provenance) else {
            return isFreeCrosscut(first.point, second.point, shapes: shapes, isInRoom: isInRoom)
        }
        guard Geometry.distance(first.point, second.point) > tolerance else {
            return false
        }
        return RoomClearanceConstructiveTopology.isFreeChord(
            first.exactPoint,
            second.exactPoint,
            shapes: shapes,
            isInRoom: isInRoom
        )
    }

    /// True when the segment is nonzero, lies inside the room, has no point of its interior on an
    /// obstruction boundary or inside an obstruction, and has endpoints outside every obstruction interior.
    static func isFreeCrosscut(_ first: Point, _ second: Point, shapes: [RoomClearanceShape], isInRoom: (Point) -> Bool) -> Bool {
        let delta = Geometry.subtract(second, first)
        let length = Geometry.length(delta)
        guard length > tolerance else {
            return false
        }
        let midpoint = Geometry.add(first, Geometry.scale(delta, 0.5))
        guard isInRoom(midpoint) else {
            return false
        }
        for shape in shapes {
            if isStrictlyInside(first, shape) || isStrictlyInside(second, shape) || isStrictlyInside(midpoint, shape) {
                return false
            }
            if touchesInterior(first: first, second: second, delta: delta, length: length, shape: shape) {
                return false
            }
        }
        return true
    }

    /// True when the open segment `first + t * delta`, for 0 < t < 1, meets the shape's boundary.
    private static func touchesInterior(
        first: Point,
        second: Point,
        delta: Point,
        length: Double,
        shape: RoomClearanceShape
    ) -> Bool {
        let epsilon = tolerance / length
        switch shape {
        case let .polygon(corners, _, _):
            for (start, end) in Geometry.edges(of: corners) {
                let edgeLength = Geometry.distance(start, end)
                guard edgeLength > tolerance else {
                    continue
                }
                if let parameter = exactCrossingParameter(first: first, second: second, start: start, end: end),
                   parameter > epsilon, parameter < 1 - epsilon {
                    return true
                }
                if overlapsCollinearly(first: first, delta: delta, length: length, start: start, end: end) {
                    return true
                }
            }
            return false
        case let .circle(center, radius, _):
            let fraction = Geometry.dot(Geometry.subtract(center, first), delta) / (length * length)
            guard fraction > epsilon, fraction < 1 - epsilon else {
                return false
            }
            let closest = Geometry.add(first, Geometry.scale(delta, fraction))
            return Geometry.distance(closest, center) < radius + tolerance
        }
    }

    /// The chord parameter of the crossing between the chord `first`–`second` and a closed edge `start`–`end`, or nil when
    /// the two closed segments do not meet. Each side decision is an exact orientation sign, so no tolerance admits an
    /// edge that passes beside an endpoint. A collinear edge has no single crossing and is decided by `overlapsCollinearly`.
    private static func exactCrossingParameter(first: Point, second: Point, start: Point, end: Point) -> Double? {
        let chordStart = RoomClearanceExactPoint(first)
        let chordEnd = RoomClearanceExactPoint(second)
        let edgeStart = RoomClearanceExactPoint(start)
        let edgeEnd = RoomClearanceExactPoint(end)
        let startSide = RoomClearanceExactPredicates.orientation(chordStart, chordEnd, edgeStart)
        let endSide = RoomClearanceExactPredicates.orientation(chordStart, chordEnd, edgeEnd)
        guard startSide * endSide <= 0, !(startSide == 0 && endSide == 0) else {
            return nil
        }
        let firstSide = RoomClearanceExactPredicates.orientation(edgeStart, edgeEnd, chordStart)
        let secondSide = RoomClearanceExactPredicates.orientation(edgeStart, edgeEnd, chordEnd)
        guard firstSide * secondSide <= 0 else {
            return nil
        }
        let edge = Geometry.subtract(end, start)
        let denominator = Geometry.cross(Geometry.subtract(second, first), edge)
        guard denominator != 0 else {
            return nil
        }
        return Geometry.cross(Geometry.subtract(start, first), edge) / denominator
    }

    /// True when an edge lies on the crosscut's line and overlaps its open interior by more than the tolerance.
    private static func overlapsCollinearly(first: Point, delta: Point, length: Double, start: Point, end: Point) -> Bool {
        let direction = Geometry.scale(delta, 1 / length)
        let fromStart = Geometry.subtract(start, first)
        let fromEnd = Geometry.subtract(end, first)
        guard abs(Geometry.cross(direction, fromStart)) <= tolerance,
              abs(Geometry.cross(direction, fromEnd)) <= tolerance
        else {
            return false
        }
        let startFraction = Geometry.dot(fromStart, direction) / length
        let endFraction = Geometry.dot(fromEnd, direction) / length
        let low = max(0, min(startFraction, endFraction))
        let high = min(1, max(startFraction, endFraction))
        return high - low > tolerance / length
    }

    /// The intersection of the line `origin + t * direction` with the segment `start`–`end`, or nil when they are parallel.
    /// `alongEdge` is the distance from `start` along the segment, and `fraction` is the same position as a
    /// share of the segment, so a point on the edge can be built as `start + fraction * (end - start)`. That
    /// keeps axis-aligned edges exact, where `origin + t * direction` would round them.
    static func intersection(
        origin: Point,
        direction: Point,
        start: Point,
        end: Point
    ) -> (parameter: Double, alongEdge: Double, fraction: Double)? {
        let edge = Geometry.subtract(end, start)
        let edgeLength = Geometry.length(edge)
        let denominator = Geometry.cross(direction, edge)
        guard abs(denominator) > 1e-15 * Geometry.length(direction) * edgeLength else {
            return nil
        }
        let offset = Geometry.subtract(start, origin)
        let parameter = Geometry.cross(offset, edge) / denominator
        let fraction = Geometry.cross(offset, direction) / denominator
        return (parameter, fraction * edgeLength, fraction)
    }

    /// True when the point is inside the shape by more than the tolerance. Boundary points are not inside.
    static func isStrictlyInside(_ point: Point, _ shape: RoomClearanceShape) -> Bool {
        switch shape {
        case let .polygon(corners, _, _):
            let boundary = Geometry.edges(of: corners).reduce(Double.infinity) { best, edge in
                min(best, Geometry.distance(point, Geometry.closestPointOnSegment(point, edge.0, edge.1)))
            }
            return boundary > tolerance && RoomArchitecturalPlanGeometry.containsStrictly(point, in: corners)
        case let .circle(center, radius, _):
            return Geometry.distance(point, center) < radius - tolerance
        }
    }

    // MARK: Owners

    /// The sorted owners of the crosscut's two endpoints.
    private static func ownersOfCrosscut(_ candidate: Candidate, shapes: [RoomClearanceShape]) -> [RoomClearanceObstructionID] {
        let direction = Geometry.scale(Geometry.subtract(candidate.second, candidate.first), 1 / candidate.length)
        let owners = owners(at: candidate.first, along: direction, shapes: shapes)
            + owners(at: candidate.second, along: direction, shapes: shapes)
        return Array(Set(owners)).sorted()
    }

    /// The owners of the edges and circles that contain `point`. An edge that runs along the crosscut
    /// does not own its endpoint, because the crosscut only leaves that edge's line. Such edges count
    /// only when no other edge contains the point.
    static func owners(
        at point: Point,
        along direction: Point,
        shapes: [RoomClearanceShape]
    ) -> [RoomClearanceObstructionID] {
        var touching: [RoomClearanceObstructionID] = []
        var departing: [RoomClearanceObstructionID] = []
        for shape in shapes {
            switch shape {
            case let .polygon(corners, edgeOwners, _):
                for (index, edge) in Geometry.edges(of: corners).enumerated() {
                    let edgeLength = Geometry.distance(edge.0, edge.1)
                    guard edgeLength > tolerance,
                          Geometry.distance(point, Geometry.closestPointOnSegment(point, edge.0, edge.1)) <= tolerance
                    else {
                        continue
                    }
                    touching.append(edgeOwners[index])
                    let edgeDirection = Geometry.scale(Geometry.subtract(edge.1, edge.0), 1 / edgeLength)
                    if abs(Geometry.cross(edgeDirection, direction)) > parallelTolerance {
                        departing.append(edgeOwners[index])
                    }
                }
            case let .circle(center, radius, owner):
                if abs(Geometry.distance(point, center) - radius) <= tolerance {
                    touching.append(owner)
                    departing.append(owner)
                }
            }
        }
        return Array(Set(departing.isEmpty ? touching : departing)).sorted()
    }

    // MARK: Blocking

    /// The owner of the shape that a route leg enters, or nil when the leg stays in free space. Touching a
    /// boundary, or running along it, does not block the route.
    static func blockingOwners(of leg: Leg, shapes: [RoomClearanceShape]) -> [RoomClearanceObstructionID]? {
        var parameters: [Double] = [0, leg.length]
        for shape in shapes {
            switch shape {
            case let .polygon(corners, _, _):
                for (start, end) in Geometry.edges(of: corners) {
                    let edgeLength = Geometry.distance(start, end)
                    guard edgeLength > tolerance,
                          let hit = intersection(origin: leg.origin, direction: leg.direction, start: start, end: end),
                          hit.alongEdge >= -tolerance, hit.alongEdge <= edgeLength + tolerance
                    else {
                        continue
                    }
                    parameters.append(hit.parameter)
                }
            case let .circle(center, radius, _):
                let offset = Geometry.subtract(center, leg.origin)
                let along = Geometry.dot(offset, leg.direction)
                let perpendicular = Geometry.cross(leg.direction, offset)
                let discriminant = radius * radius - perpendicular * perpendicular
                if discriminant > 0 {
                    let half = discriminant.squareRoot()
                    parameters += [along - half, along + half]
                }
            }
        }
        let sorted = parameters.filter { $0 >= 0 && $0 <= leg.length }.sorted()
        for index in 0..<max(0, sorted.count - 1) {
            let start = sorted[index]
            let end = sorted[index + 1]
            guard end - start > tolerance else {
                continue
            }
            let midpoint = Geometry.add(leg.origin, Geometry.scale(leg.direction, (start + end) / 2))
            if let shape = shapes.first(where: { isStrictlyInside(midpoint, $0) }) {
                return [shape.owner]
            }
        }
        return nil
    }

    // MARK: Connectors

    /// Candidate segments between atomic obstruction features. Each candidate is checked against the
    /// route and free-space rules before it can be measured.
    ///
    /// Route-independent connectors join vertices, projections, edge pairs, and circles. Route-constrained
    /// connectors pass through a leg endpoint, a terminal waypoint or an interior waypoint, because the minimum
    /// over crosscuts that cross a leg can sit at that leg's constraint boundary rather than at a vertex. They
    /// are perpendicular crosscuts through the anchor, lines from vertices through the anchor, and every
    /// crosscut through the anchor between each two edges, from the complete algebraic enumeration. Every
    /// crosscut through the anchor between a circle and an edge, or between two circles, comes from
    /// `RoomClearanceCircleAnchor`, which isolates the roots of the stationary polynomials.
    /// Flat families of parallel crosscuts along each leg come from `RoomClearanceFlatFamilies`, a cell
    /// decomposition by route, domain, and third-feature stations, not from sampled stations.
    static func connectors(_ shapes: [RoomClearanceShape], legs: [Leg]) -> [Connector] {
        var vertices: [Point] = []
        var edges: [(Point, Point)] = []
        var circles: [(center: Point, radius: Double)] = []
        for shape in shapes {
            switch shape {
            case let .polygon(corners, _, _):
                vertices += corners
                edges += Geometry.edges(of: corners).filter { Geometry.distance($0.0, $0.1) > tolerance }
            case let .circle(center, radius, _):
                circles.append((center, radius))
            }
        }

        var pairs: [(Point, Point)] = []
        for (index, first) in vertices.enumerated() {
            for second in vertices[(index + 1)...] {
                pairs.append((first, second))
            }
        }
        for vertex in vertices {
            for edge in edges {
                pairs.append((vertex, Geometry.closestPointOnSegment(vertex, edge.0, edge.1)))
            }
        }
        for (index, first) in edges.enumerated() {
            for second in edges[(index + 1)...] {
                pairs += edgePairConnectors(first, second)
            }
        }
        for circle in circles {
            for vertex in vertices {
                pairs += circleVertexConnectors(vertex: vertex, circle: circle)
            }
            for edge in edges {
                let foot = Geometry.closestPointOnSegment(circle.center, edge.0, edge.1)
                let distance = Geometry.distance(foot, circle.center)
                if distance > circle.radius + tolerance {
                    pairs.append((foot, radialPoint(from: circle.center, toward: foot, radius: circle.radius)))
                }
            }
        }
        for (index, first) in circles.enumerated() {
            for second in circles[(index + 1)...] {
                let gap = Geometry.distance(first.center, second.center)
                guard gap > first.radius + second.radius + tolerance else {
                    continue
                }
                pairs.append((
                    radialPoint(from: first.center, toward: second.center, radius: first.radius),
                    radialPoint(from: second.center, toward: first.center, radius: second.radius)
                ))
            }
        }
        var result = pairs.map { Connector(first: $0.0, second: $0.1) }
        for leg in legs {
            for anchor in [leg.origin, leg.end] {
                result += anchoredConnectors(
                    anchor: anchor,
                    leg: leg,
                    vertices: vertices,
                    edges: edges,
                    circles: circles,
                    shapes: shapes
                )
            }
        }
        result += RoomClearanceFlatFamilies.connectors(shapes, legs: legs).map { pair in
            Connector(
                first: pair.0.point,
                second: pair.1.point,
                firstProvenance: pair.0.provenance,
                secondProvenance: pair.1.provenance
            )
        }
        return result
    }

    /// Route-constrained connectors through one leg endpoint.
    private static func anchoredConnectors(
        anchor: Point,
        leg: Leg,
        vertices: [Point],
        edges: [(Point, Point)],
        circles: [(center: Point, radius: Double)],
        shapes: [RoomClearanceShape]
    ) -> [Connector] {
        var pairs: [AnchoredPair] = []
        // Perpendicular crosscuts through the endpoint: consecutive boundary hits along the leg normal. The normal is the
        // exact left normal of the unnormalised stored span, so every crossing on this line is exact when it can be. The line
        // runs through the endpoint, so its exact sides are taken from the endpoint itself.
        let normal = exactLeftNormal(of: leg)
        let perpendicular = anchoredHits(
            origin: anchor,
            direction: Geometry.leftNormal(leg.direction),
            exactDirection: normal,
            shapes: shapes
        )
        for index in 0..<max(0, perpendicular.count - 1) {
            pairs.append(AnchoredPair(
                first: perpendicular[index].endpoint,
                second: perpendicular[index + 1].endpoint,
                line: lineCertificate(origin: anchor, direction: normal, perpendicular[index], perpendicular[index + 1])
            ))
        }
        // Lines from each vertex through the endpoint: the far boundary hits along that line. The exact direction is the
        // unnormalised difference of the stored anchor and the stored vertex, so the line passes through the anchor exactly.
        for vertex in vertices {
            let offset = Geometry.subtract(anchor, vertex)
            let distance = Geometry.length(offset)
            guard distance > tolerance else {
                continue
            }
            let direction = Geometry.scale(offset, 1 / distance)
            let ray = exactDirection(from: vertex, to: anchor)
            let hits = anchoredHits(
                origin: vertex,
                direction: direction,
                exactDirection: ray,
                shapes: shapes
            )
            let stored = AnchoredHit(parameter: 0, endpoint: .stored(vertex))
            for hit in hits where hit.parameter > tolerance {
                pairs.append(AnchoredPair(
                    first: .stored(vertex),
                    second: hit.endpoint,
                    line: lineCertificate(origin: anchor, direction: ray, stored, hit)
                ))
            }
        }
        // Every crosscut through the anchor between each two edges, from the complete algebraic enumeration.
        // For parallel edges this includes the chord perpendicular to both through the anchor, or the clamped
        // projection when the chord is limited by an edge endpoint, so no separate family is needed.
        for (index, first) in edges.enumerated() {
            for second in edges[(index + 1)...] {
                for candidate in RoomClearanceThroughAnchor.provenancedCandidates(anchor: anchor, first: first, second: second) {
                    pairs.append(AnchoredPair(
                        first: candidate.first,
                        second: candidate.second,
                        line: throughAnchorLine(anchor: anchor, first: first, second: second, candidate: candidate)
                    ))
                }
            }
        }
        // Every crosscut through the anchor between a circle and an edge, and between two circles. Each family
        // is complete over its stationary points and breakpoints, and its roots are isolated in double-double
        // arithmetic, so its candidates carry the root rounding bound.
        var result = pairs.map { connector(through: anchor, $0) }
        for circle in circles {
            for edge in edges {
                for root in RoomClearanceCircleAnchor.edgeRoots(anchor: anchor, circle: circle, edge: edge) {
                    let circleEndpoint = RoomClearanceEndpoint(
                        point: root.circle,
                        provenance: .circleRoot(center: circle.center, radius: circle.radius)
                    )
                    let edgeEndpoint = RoomClearanceEndpoint(point: root.edge, provenance: edgeProvenance(of: root.edge, edge: edge))
                    result.append(connector(through: anchor, AnchoredPair(
                        first: circleEndpoint,
                        second: edgeEndpoint,
                        uncertainty: rootUncertainty,
                        line: circleEdgeLine(anchor: anchor, circle: circle, edge: edge, root: root)
                    )))
                }
            }
        }
        for (index, first) in circles.enumerated() {
            for second in circles[(index + 1)...] {
                result += RoomClearanceCircleAnchor.circleCandidates(anchor: anchor, first: first, second: second)
                    .map {
                        connector(through: anchor, AnchoredPair(
                            first: .computed($0.0),
                            second: .computed($0.1),
                            uncertainty: rootUncertainty
                        ))
                    }
            }
        }
        return result
    }

    /// A candidate chord through an anchor, with the uncertainty it carries and the exact construction line it was built on.
    /// `line` is nil when the family has no exact direction, as for interior roots and mixed stored and computed chords.
    private struct AnchoredPair {
        let first: RoomClearanceEndpoint
        let second: RoomClearanceEndpoint
        var uncertainty: Double = 0
        var line: RoomClearanceLineCertificate?
    }

    /// The exact side of a boundary hit along `direction` from `origin`, or nil when the hit is not exactly on that line. A
    /// circle root uses its exact root identity, and an edge point uses its exact rational coordinates.
    private static func lineSide(of hit: AnchoredHit, origin: Point, direction: ExactDirection) -> Int? {
        let exact = RoomClearanceExactDirection(x: direction.x, z: direction.z)
        if let circle = hit.circle {
            return RoomClearanceAnchorLine.side(
                onCircleOf: circle.center,
                radius: circle.radius,
                origin: origin,
                direction: exact,
                isFar: circle.isFar
            )
        }
        guard let point = hit.endpoint.provenance.rationalPoint(at: hit.endpoint.point) else {
            return nil
        }
        return RoomClearanceAnchorLine.side(of: point, origin: origin, direction: exact)
    }

    /// The exact construction line through `origin` in `direction`, with the exact sides of two hits along it. Nil when either
    /// side is undefined. Both hits come from closed shapes by construction: an exact edge crossing or stored end lies in its
    /// closed edge, and a circle root lies on its circle. The result proves nothing until
    /// `RoomClearanceLineCertificate.placesAnchorOnChord` holds.
    private static func lineCertificate(
        origin: Point,
        direction: ExactDirection,
        _ first: AnchoredHit,
        _ second: AnchoredHit
    ) -> RoomClearanceLineCertificate? {
        guard let firstSide = lineSide(of: first, origin: origin, direction: direction),
              let secondSide = lineSide(of: second, origin: origin, direction: direction)
        else {
            return nil
        }
        return RoomClearanceLineCertificate(
            direction: RoomClearanceExactDirection(x: direction.x, z: direction.z),
            firstSide: firstSide,
            secondSide: secondSide,
            isWithinClosedInterval: true
        )
    }

    /// The exact construction line of a circle and edge chord from `anchor` to the exact edge point at the root's double
    /// parameter. The edge point is exact at that parameter, which lies in [0, 1], and the circle root is the exact root of
    /// that line on the circle, on the far or near side the root names. The rounded chord endpoints do not enter the proof.
    private static func circleEdgeLine(
        anchor: Point,
        circle: (center: Point, radius: Double),
        edge: (Point, Point),
        root: (circle: Point, edge: Point, isFar: Bool, parameter: Double)
    ) -> RoomClearanceLineCertificate? {
        let exactEdge = RoomClearanceAnchorLine.edgePoint(from: edge.0, to: edge.1, parameter: root.parameter)
        let direction = RoomClearanceAnchorLine.direction(from: anchor, to: exactEdge)
        guard let circleSide = RoomClearanceAnchorLine.side(
            onCircleOf: circle.center,
            radius: circle.radius,
            origin: anchor,
            direction: direction,
            isFar: root.isFar
        ), let edgeSide = RoomClearanceAnchorLine.side(of: exactEdge, origin: anchor, direction: direction)
        else {
            return nil
        }
        return RoomClearanceLineCertificate(
            direction: direction,
            firstSide: circleSide,
            secondSide: edgeSide,
            isWithinClosedInterval: true
        )
    }

    /// The exact construction line of an interior through-anchor chord, or nil. Both endpoints must be interior to their edges.
    /// A chord with a stored endpoint gets no line here. Its partner is a rounded computed point, and this family does not
    /// recover it exactly, so the chord falls back to stored-double membership. The first endpoint is the exact point of the
    /// first edge at its double parameter, and the line runs from the anchor through it. The partner is the exact crossing with
    /// the second edge, and the certificate records its exact side and whether it lies in the closed second edge. Internal so
    /// that the mixed-chord control can call it directly.
    static func throughAnchorLine(
        anchor: Point,
        first: (Point, Point),
        second: (Point, Point),
        candidate: RoomClearanceThroughAnchor.Candidate
    ) -> RoomClearanceLineCertificate? {
        guard isInterior(candidate.firstParameter), isInterior(candidate.secondParameter) else {
            return nil
        }
        let start = RoomClearanceAnchorLine.edgePoint(from: first.0, to: first.1, parameter: candidate.firstParameter)
        let direction = RoomClearanceAnchorLine.direction(from: anchor, to: start)
        guard let startSide = RoomClearanceAnchorLine.side(of: start, origin: anchor, direction: direction),
              let partner = RoomClearanceAnchorLine.partnerSide(
                  origin: anchor,
                  direction: direction,
                  edgeStart: second.0,
                  edgeEnd: second.1
              )
        else {
            return nil
        }
        return RoomClearanceLineCertificate(
            direction: direction,
            firstSide: startSide,
            secondSide: partner.side,
            isWithinClosedInterval: partner.isWithinEdge
        )
    }

    /// True when an edge parameter lies strictly inside its edge, so its point is neither a stored vertex nor a clamped end.
    private static func isInterior(_ parameter: Double) -> Bool {
        parameter > 0 && parameter < 1
    }

    /// A connector for `pair` that carries `anchor` when the chord reaches the anchor. The anchor must project strictly inside
    /// the stored chord, which exact dot signs decide. A candidate that stops short of the anchor, or that has the anchor as an
    /// endpoint, is not tagged, so its membership is decided from its stored endpoints. The endpoints keep the provenance
    /// their family assigned. The tag is a certified anchor, which carries its own exact proof. See `certifiedAnchor`.
    private static func connector(through anchor: Point, _ pair: AnchoredPair) -> Connector {
        let exactAnchor = RoomClearanceExactPoint(anchor)
        let exactFirst = RoomClearanceExactPoint(pair.first.point)
        let exactSecond = RoomClearanceExactPoint(pair.second.point)
        let projectsInside = RoomClearanceExactPredicates.dotSign(exactFirst, exactAnchor, exactFirst, exactSecond) > 0
            && RoomClearanceExactPredicates.dotSign(exactSecond, exactAnchor, exactSecond, exactFirst) > 0
        return Connector(
            first: pair.first.point,
            second: pair.second.point,
            uncertainty: pair.uncertainty,
            anchor: projectsInside ? certifiedAnchor(anchor, pair) : nil,
            firstProvenance: pair.first.provenance,
            secondProvenance: pair.second.provenance
        )
    }

    /// The proof that the chord of `pair` passes through `anchor`, or nil when no exact proof is established. The proofs are
    /// tried in this order. A chord whose endpoints are both exact rational points is proven on that rational chord. Otherwise the
    /// anchor is proven when it lies exactly on the stored chord. Otherwise the family's exact construction line proves it, if
    /// the family supplied one. Rounded coordinates never prove membership by themselves. A rational or constructed-line proof
    /// is bound to the chord's endpoint records, so it applies to that chord only.
    private static func certifiedAnchor(_ anchor: Point, _ pair: AnchoredPair) -> RoomClearanceCertifiedAnchor? {
        let chord = RoomClearanceCertifiedChord(first: pair.first, second: pair.second)
        if let first = pair.first.provenance.rationalPoint(at: pair.first.point),
           let second = pair.second.provenance.rationalPoint(at: pair.second.point),
           !RoomClearanceRationalPoint.coincides(first, second),
           RoomClearanceRationalPoint.isOnClosedSegment(RoomClearanceRationalPoint(anchor), first, second) {
            return RoomClearanceCertifiedAnchor(point: anchor, proof: .rational(first: first, second: second), chord: chord)
        }
        let reported = RoomClearanceCertifiedAnchor.reported(anchor)
        if reported.isOnStoredChord(pair.first.point, pair.second.point) {
            return reported
        }
        guard let line = pair.line, line.placesAnchorOnChord else {
            return nil
        }
        return RoomClearanceCertifiedAnchor(point: anchor, proof: .constructedLine(line), chord: chord)
    }

    /// The provenance of a point on `edge`. A point equal to an endpoint of the edge has the stored doubles exactly. Any
    /// other point keeps the edge's constant coordinate when the edge is axis-aligned, and is computed otherwise.
    static func edgeProvenance(of point: Point, edge: (Point, Point)) -> RoomClearanceEndpointProvenance {
        if point == edge.0 || point == edge.1 {
            return .storedVertex
        }
        return planarProvenance(of: edge) ?? .computed
    }

    /// The provenance of a point on `edge`, when the edge is constant along one axis. Its points keep that coordinate
    /// exactly, because a constant stored coordinate interpolates to itself. Any other edge yields nil.
    static func planarProvenance(of edge: (Point, Point)) -> RoomClearanceEndpointProvenance? {
        if edge.0.z == edge.1.z {
            return .planarEdge(axis: .z, height: edge.0.z)
        }
        if edge.0.x == edge.1.x {
            return .planarEdge(axis: .x, height: edge.0.x)
        }
        return nil
    }

    /// Every boundary hit of the line `origin + t * direction` with a polygon edge or circle, sorted by `t`.
    static func lineHits(
        origin: Point,
        direction: Point,
        shapes: [RoomClearanceShape]
    ) -> [(parameter: Double, point: Point)] {
        var hits: [(parameter: Double, point: Point)] = []
        for shape in shapes {
            switch shape {
            case let .polygon(corners, _, _):
                for (start, end) in Geometry.edges(of: corners) {
                    let edgeLength = Geometry.distance(start, end)
                    guard edgeLength > tolerance,
                          let hit = intersection(origin: origin, direction: direction, start: start, end: end),
                          hit.alongEdge >= -tolerance, hit.alongEdge <= edgeLength + tolerance
                    else {
                        continue
                    }
                    hits.append((hit.parameter, Geometry.add(start, Geometry.scale(Geometry.subtract(end, start), hit.fraction))))
                }
            case let .circle(center, radius, _):
                hits += circleLineHits(origin: origin, direction: direction, center: center, radius: radius)
            }
        }
        return hits.sorted { $0.parameter < $1.parameter }
    }

    /// The roots of the line `origin + t * direction` with a circle, as the smaller and then the larger parameter. A line
    /// that misses the circle has none.
    private static func circleLineHits(
        origin: Point,
        direction: Point,
        center: Point,
        radius: Double
    ) -> [(parameter: Double, point: Point)] {
        let offset = Geometry.subtract(center, origin)
        let along = Geometry.dot(offset, direction)
        let perpendicular = Geometry.cross(direction, offset)
        let discriminant = radius * radius - perpendicular * perpendicular
        guard discriminant >= 0 else {
            return []
        }
        let half = discriminant.squareRoot()
        return [along - half, along + half].map { parameter in
            (parameter: parameter, point: Geometry.add(origin, Geometry.scale(direction, parameter)))
        }
    }

    /// Every boundary hit of the line `origin + t * direction` for the anchored connector families, sorted by `t`.
    ///
    /// A polygon edge is classified by the exact sides of its stored endpoints, as in `exactLineSide`. An edge strictly on
    /// one side of the line contributes nothing, however close its extension passes. An endpoint on the line contributes
    /// its stored coordinates bit for bit. Only an edge with strictly opposite endpoints contributes an exact crossing, and
    /// that crossing lies inside the edge by construction, so no extent tolerance is needed. Circles contribute their roots
    /// as in `lineHits`.
    static func exactAnchoredLineHits(
        origin: Point,
        direction: Point,
        shapes: [RoomClearanceShape]
    ) -> [(parameter: Double, point: Point)] {
        anchoredHits(
            origin: origin,
            direction: direction,
            exactDirection: (x: Exact.expansion(direction.x), z: Exact.expansion(direction.z)),
            shapes: shapes
        ).map { (parameter: $0.parameter, point: $0.endpoint.point) }
    }

    /// An exact direction as two expansions. An anchored line built from one is exact.
    typealias ExactDirection = (x: Exact.Expansion, z: Exact.Expansion)
    typealias Exact = RoomClearanceExactArithmetic

    /// A circle root on an anchored line. `isFar` is true for the root with the larger parameter along the line.
    private typealias CircleRoot = (center: Point, radius: Double, isFar: Bool)

    /// A boundary hit of an anchored line, sorted by its parameter along the rounded direction. `circle` identifies a circle
    /// root exactly, and it is nil for a polygon edge point.
    private struct AnchoredHit {
        let parameter: Double
        let endpoint: RoomClearanceEndpoint
        var circle: CircleRoot? = nil
    }

    /// The exact left normal of a leg's unnormalised stored span, `(-spanZ, spanX)`, which is `leftNormal` of the span.
    private static func exactLeftNormal(of leg: Leg) -> ExactDirection {
        let spanX = Exact.difference(Exact.expansion(leg.end.x), Exact.expansion(leg.origin.x))
        let spanZ = Exact.difference(Exact.expansion(leg.end.z), Exact.expansion(leg.origin.z))
        return (x: Exact.negated(spanZ), z: spanX)
    }

    /// The exact unnormalised direction `target - origin` between two stored points.
    private static func exactDirection(from origin: Point, to target: Point) -> ExactDirection {
        (
            x: Exact.difference(Exact.expansion(target.x), Exact.expansion(origin.x)),
            z: Exact.difference(Exact.expansion(target.z), Exact.expansion(origin.z))
        )
    }

    /// Every boundary hit of the anchored line through `origin`, sorted by parameter. `direction` is the rounded unit
    /// direction. It classifies each edge by exact sign and orders the hits. `exactDirection` describes the same line
    /// exactly. An edge whose stored ends lie strictly on opposite exact sides of it contributes an exact rational crossing.
    /// Its reported point is that crossing rounded, and it carries `.exact` provenance. A stored edge end on the line
    /// carries `.storedVertex`. A circle root carries `.computed`.
    private static func anchoredHits(
        origin: Point,
        direction: Point,
        exactDirection: ExactDirection,
        shapes: [RoomClearanceShape]
    ) -> [AnchoredHit] {
        var hits: [AnchoredHit] = []
        for shape in shapes {
            switch shape {
            case let .polygon(corners, _, _):
                for (start, end) in Geometry.edges(of: corners) where Geometry.distance(start, end) > tolerance {
                    let endpoints = RoomClearanceExactLineHits.edgeEndpoints(
                        start: start,
                        end: end,
                        origin: origin,
                        direction: direction,
                        exactDirection: exactDirection
                    )
                    for endpoint in endpoints {
                        hits.append(AnchoredHit(
                            parameter: RoomClearanceExactLineHits.parameter(of: endpoint.point, origin: origin, direction: direction),
                            endpoint: endpoint
                        ))
                    }
                }
            case let .circle(center, radius, _):
                // `circleLineHits` returns the near root and then the far root.
                for (index, hit) in circleLineHits(origin: origin, direction: direction, center: center, radius: radius).enumerated() {
                    hits.append(AnchoredHit(
                        parameter: hit.parameter,
                        endpoint: .computed(hit.point),
                        circle: (center: center, radius: radius, isFar: index == 1)
                    ))
                }
            }
        }
        return hits.sorted { $0.parameter < $1.parameter }
    }

    /// The side of `point` from the line `origin + t * direction`: -1, 0, or 1. The side is the exact sign of the stored
    /// doubles, so a point that is nonzero by any exact amount keeps its sign, however close it is to the line. Only an
    /// exact zero is on the line.
    static func exactLineSide(of point: Point, origin: Point, direction: Point) -> Int {
        RoomClearanceExactArithmetic.sign(
            RoomClearanceExactPredicates.lineSideExpansion(
                origin: origin,
                direction: direction,
                point: RoomClearanceExactPoint(point)
            )
        )
    }

    /// The closest pair of two non-touching edges. Its endpoints are edge vertices or projections of them.
    private static func edgePairConnectors(_ first: (Point, Point), _ second: (Point, Point)) -> [(Point, Point)] {
        [
            (first.0, Geometry.closestPointOnSegment(first.0, second.0, second.1)),
            (first.1, Geometry.closestPointOnSegment(first.1, second.0, second.1)),
            (Geometry.closestPointOnSegment(second.0, first.0, first.1), second.0),
            (Geometry.closestPointOnSegment(second.1, first.0, first.1), second.1)
        ]
    }

    /// The radial segment to a circle and both tangent segments from an external vertex.
    private static func circleVertexConnectors(
        vertex: Point,
        circle: (center: Point, radius: Double)
    ) -> [(Point, Point)] {
        let offset = Geometry.subtract(vertex, circle.center)
        let distance = Geometry.length(offset)
        guard distance > circle.radius + tolerance else {
            return []
        }
        var result = [(vertex, radialPoint(from: circle.center, toward: vertex, radius: circle.radius))]
        let angle = atan2(offset.z, offset.x)
        let beta = acos(circle.radius / distance)
        for sign in [-1.0, 1.0] {
            let tangent = angle + sign * beta
            let point = Point(
                x: circle.center.x + circle.radius * cos(tangent),
                z: circle.center.z + circle.radius * sin(tangent)
            )
            result.append((vertex, point))
        }
        return result
    }

    /// The point on a circle of `radius` about `center` that faces `target`.
    private static func radialPoint(from center: Point, toward target: Point, radius: Double) -> Point {
        let offset = Geometry.subtract(target, center)
        let distance = Geometry.length(offset)
        guard distance > tolerance else {
            return Point(x: center.x + radius, z: center.z)
        }
        return Geometry.add(center, Geometry.scale(offset, radius / distance))
    }

    // MARK: Candidates and ties

    private struct Candidate {
        let first: Point
        let second: Point
        /// The endpoints with their provenance, which decides the free test. See `isFreeCrosscut(_:_:shapes:isInRoom:)`.
        let firstEndpoint: RoomClearanceEndpoint
        let secondEndpoint: RoomClearanceEndpoint
        let length: Double
        let leg: Int
        /// True for a closure-limit segment, which is measured but was not a leg crossing.
        let isLimit: Bool
        /// Bounds on the candidate's exact length, in meters. They are equal when the length is exact.
        let lowerLength: Double
        let upperLength: Double
        /// The certified face that this candidate is, or nil. See `RoomClearanceTangentBound.face`.
        let face: RoomClearanceTangentBound.Face?
        /// The connector that proposed this candidate, only when the candidate is uncertain and keeps that connector's
        /// endpoints. The tangent bound reads the endpoint facts of this connector, so a rebound candidate has none.
        let tangentConnector: Connector?

        var normalizedSegment: RoomClearanceSegment {
            let (start, end) = Candidate.normalized(first, second)
            return RoomClearanceSegment(start: start, end: end)
        }

        static func normalized(_ a: Point, _ b: Point) -> (Point, Point) {
            isBefore(a, b) ? (a, b) : (b, a)
        }

        /// Lexicographic order on (x, z).
        static func isBefore(_ a: Point, _ b: Point) -> Bool {
            a.x != b.x ? a.x < b.x : a.z < b.z
        }

        static func isOrderedBefore(_ a: Candidate, _ b: Candidate) -> Bool {
            if a.length != b.length {
                return a.length < b.length
            }
            let (aStart, aEnd) = normalized(a.first, a.second)
            let (bStart, bEnd) = normalized(b.first, b.second)
            if aStart != bStart {
                return isBefore(aStart, bStart)
            }
            if aEnd != bEnd {
                return isBefore(aEnd, bEnd)
            }
            return a.leg < b.leg
        }
    }

    private struct Tie {
        let candidate: Candidate
        let owners: [RoomClearanceObstructionID]

        static func isOrderedBefore(_ a: Tie, _ b: Tie) -> Bool {
            if a.candidate.length != b.candidate.length {
                return a.candidate.length < b.candidate.length
            }
            if a.owners != b.owners {
                return a.owners.lexicographicallyPrecedes(b.owners)
            }
            if a.candidate.leg != b.candidate.leg {
                return a.candidate.leg < b.candidate.leg
            }
            return Candidate.isOrderedBefore(a.candidate, b.candidate)
        }
    }
}

/// One of the two canonical coordinates of a plan point, used to reconstruct axis-aligned crosscuts and to name the
/// axis of a tangent-bound endpoint. See `RoomClearanceEndpointProvenance`.
enum PlanAxis {
    case x
    case z

    var other: PlanAxis {
        self == .x ? .z : .x
    }
}

private extension RoomArchitecturalPlanPoint {
    func coordinate(_ axis: PlanAxis) -> Double {
        axis == .x ? x : z
    }

    func replacing(_ axis: PlanAxis, with value: Double) -> RoomArchitecturalPlanPoint {
        axis == .x ? RoomArchitecturalPlanPoint(x: value, z: z) : RoomArchitecturalPlanPoint(x: x, z: value)
    }
}
