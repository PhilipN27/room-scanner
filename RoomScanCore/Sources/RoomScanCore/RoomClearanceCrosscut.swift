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

        init(from start: Point, to end: Point) {
            let span = Geometry.subtract(end, start)
            let spanLength = Geometry.length(span)
            origin = start
            direction = Geometry.scale(span, 1 / spanLength)
            length = spanLength
        }
    }

    struct Result: Equatable {
        let lengthMeters: Double
        let owners: [RoomClearanceObstructionID]
        let segment: RoomClearanceSegment
        /// A closed interval that contains the exact minimum width. It is a single point when every valid
        /// candidate is exact, and it widens only by the rounding bounds of root-isolated candidates.
        let lowerBoundMeters: Double
        let upperBoundMeters: Double
        /// True when the witness is a closure-limit segment on a leg's supporting line. Such a segment is the
        /// infimum of valid crosscuts that approach it, and it is not itself an ordinary valid crosscut.
        let isLimitWitness: Bool
    }

    /// A candidate segment and a bound, in meters, on how far its computed length can differ from the exact length.
    struct Connector: Equatable {
        let first: Point
        let second: Point
        let uncertainty: Double

        init(first: Point, second: Point, uncertainty: Double = 0) {
            self.first = first
            self.second = second
            self.uncertainty = uncertainty
        }
    }

    /// The rounding bound for a candidate whose endpoint lies on a circle or comes from polynomial root isolation.
    /// Double-double roots and double-precision lengths are far inside it. It is also the only width that such a
    /// candidate can move, so it never decides a band unless a threshold lies within it.
    static let rootUncertainty = 1e-12

    /// The rounding bound of a candidate. An endpoint on a circle boundary comes from square roots, trigonometry,
    /// or root isolation, so the candidate carries `rootUncertainty` even when its family assigned none. Candidates
    /// whose endpoints are all polygon vertices or edge points are exact and carry none.
    private static func uncertainty(of connector: Connector, shapes: [RoomClearanceShape]) -> Double {
        if connector.uncertainty > 0 || touchesCircle(connector.first, shapes) || touchesCircle(connector.second, shapes) {
            return max(connector.uncertainty, rootUncertainty)
        }
        return 0
    }

    private static func touchesCircle(_ point: Point, _ shapes: [RoomClearanceShape]) -> Bool {
        shapes.contains { shape in
            guard case let .circle(center, radius, _) = shape else {
                return false
            }
            return abs(Geometry.distance(point, center) - radius) <= tolerance
        }
    }

    // MARK: Exact axis chords

    /// A candidate's endpoints after axis reconstruction. `isExact` is true only when both endpoints are exact
    /// canonical values, so the measured length carries no rounding bound. Otherwise the endpoints are unchanged.
    private struct AxisResolution {
        let first: Point
        let second: Point
        let isExact: Bool
    }

    /// Reconstructs an axis-aligned chord from original canonical geometry, so that it can be exact.
    ///
    /// A chord is axis-aligned when both endpoints share one coordinate within `rootUncertainty`. Along that line, a
    /// circle whose center shares the coordinate has boundary points exactly at `center ± radius` on the free coordinate. An
    /// endpoint whose free coordinate is proven by polygon provenance keeps its own coordinates. Only an endpoint
    /// without that proof is replaced by the reconstructed circle point, because the rounding of a root or a
    /// trigonometric endpoint is not part of the geometry. A nearby circle therefore cannot rebind an exact polygon
    /// edge. The chord is exact when each endpoint's free coordinate is exact: a polygon vertex, a point on a polygon
    /// edge that is constant along the free coordinate, or a reconstructed circle point. Any other chord is returned
    /// unchanged, so it keeps its rounding bound.
    private static func resolvedAxisChord(_ connector: Connector, shapes: [RoomClearanceShape]) -> AxisResolution {
        for fixed in [PlanAxis.x, PlanAxis.z] {
            guard abs(connector.first.coordinate(fixed) - connector.second.coordinate(fixed)) <= rootUncertainty else {
                continue
            }
            var endpoints: [Point] = []
            var isExact = true
            for endpoint in [connector.first, connector.second] {
                if hasExactFreeCoordinate(endpoint, fixed: fixed, shapes: shapes) {
                    endpoints.append(endpoint)
                } else if let reconstructed = circleAxisPoint(of: endpoint, fixed: fixed, shapes: shapes) {
                    endpoints.append(reconstructed)
                } else {
                    endpoints.append(endpoint)
                    isExact = false
                }
            }
            if isExact {
                return AxisResolution(first: endpoints[0], second: endpoints[1], isExact: true)
            }
        }
        return AxisResolution(first: connector.first, second: connector.second, isExact: false)
    }

    /// The exact boundary point of a circle on the center line through `endpoint`, or nil when no circle's center
    /// line passes through it. An endpoint within `rootUncertainty` of that line and of the boundary is the same
    /// point, so it is replaced by the exact point on the line: the center's coordinate on the fixed axis and
    /// `center ± radius` on the free coordinate.
    private static func circleAxisPoint(of endpoint: Point, fixed: PlanAxis, shapes: [RoomClearanceShape]) -> Point? {
        let free = fixed.other
        for shape in shapes {
            guard case let .circle(center, radius, _) = shape,
                  abs(center.coordinate(fixed) - endpoint.coordinate(fixed)) <= rootUncertainty
            else {
                continue
            }
            let offset = endpoint.coordinate(free) - center.coordinate(free)
            guard abs(abs(offset) - radius) <= rootUncertainty else {
                continue
            }
            let boundary = offset >= 0 ? center.coordinate(free) + radius : center.coordinate(free) - radius
            return endpoint.replacing(fixed, with: center.coordinate(fixed)).replacing(free, with: boundary)
        }
        return nil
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

    // MARK: Minimum crosscut

    /// The minimum valid crosscut across all route legs, or nil when no valid crosscut exists.
    ///
    /// Valid candidates are scanned in order of length. The scan stops once a candidate's length, less its
    /// root bound, exceeds the smallest upper bound found so far, because no later candidate can lower the
    /// lower bound. The result carries the enclosure of the exact minimum, from the lower and upper bounds.
    static func minimum(legs: [Leg], shapes: [RoomClearanceShape], isInRoom: (Point) -> Bool) -> Result? {
        var candidates: [Candidate] = []
        for connector in connectors(shapes, legs: legs) {
            let resolution = resolvedAxisChord(connector, shapes: shapes)
            let length = Geometry.distance(resolution.first, resolution.second)
            guard length > tolerance, let leg = crossedLeg(resolution.first, resolution.second, legs: legs) else {
                continue
            }
            candidates.append(Candidate(
                first: resolution.first,
                second: resolution.second,
                length: length,
                leg: leg,
                isLimit: false,
                uncertainty: resolution.isExact ? 0 : uncertainty(of: connector, shapes: shapes)
            ))
        }
        // Closure-limit segments measure through the same pipeline. They are infimum witnesses, not crossings, so
        // their leg comes from the enumeration rather than from `crossedLeg`.
        for limit in RoomClearanceClosureLimits.candidates(legs: legs, shapes: shapes, isInRoom: isInRoom) {
            let connector = Connector(first: limit.first, second: limit.second)
            let resolution = resolvedAxisChord(connector, shapes: shapes)
            let length = Geometry.distance(resolution.first, resolution.second)
            guard length > tolerance else {
                continue
            }
            candidates.append(Candidate(
                first: resolution.first,
                second: resolution.second,
                length: length,
                leg: limit.leg,
                isLimit: true,
                uncertainty: resolution.isExact ? 0 : uncertainty(of: connector, shapes: shapes)
            ))
        }
        candidates.sort(by: Candidate.isOrderedBefore)

        var minimumLength: Double?
        var lowerBound = Double.infinity
        var upperBound = Double.infinity
        var ties: [Tie] = []
        for candidate in candidates {
            if upperBound.isFinite, candidate.length - rootUncertainty > upperBound {
                break
            }
            guard isFreeCrosscut(candidate.first, candidate.second, shapes: shapes, isInRoom: isInRoom) else {
                continue
            }
            let shortest = minimumLength ?? candidate.length
            minimumLength = shortest
            lowerBound = min(lowerBound, candidate.length - candidate.uncertainty)
            upperBound = min(upperBound, candidate.length + candidate.uncertainty)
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
    static func crossedLeg(_ first: Point, _ second: Point, legs: [Leg]) -> Int? {
        for (index, leg) in legs.enumerated() where separates(first, second, leg: leg) {
            let firstSide = side(of: first, leg: leg)
            let fraction = firstSide / (firstSide - side(of: second, leg: leg))
            let crossing = Geometry.add(first, Geometry.scale(Geometry.subtract(second, first), fraction))
            let along = Geometry.dot(Geometry.subtract(crossing, leg.origin), leg.direction)
            let startsInLeg = index == 0 ? along > -tolerance : along > tolerance
            let endsInLeg = index == legs.count - 1 ? along < leg.length + tolerance : along < leg.length - tolerance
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
            // The incident legs are the one that ends at the waypoint and the one that starts there.
            for incident in [index - 1, index] where separates(first, second, leg: legs[incident]) {
                return incident
            }
        }
        return nil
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
            if touchesInterior(first: first, delta: delta, length: length, shape: shape) {
                return false
            }
        }
        return true
    }

    /// True when the open segment `first + t * delta`, for 0 < t < 1, meets the shape's boundary.
    private static func touchesInterior(first: Point, delta: Point, length: Double, shape: RoomClearanceShape) -> Bool {
        let epsilon = tolerance / length
        switch shape {
        case let .polygon(corners, _, _):
            for (start, end) in Geometry.edges(of: corners) {
                let edgeLength = Geometry.distance(start, end)
                guard edgeLength > tolerance else {
                    continue
                }
                if let hit = intersection(origin: first, direction: delta, start: start, end: end),
                   hit.parameter > epsilon, hit.parameter < 1 - epsilon,
                   hit.alongEdge >= -tolerance, hit.alongEdge <= edgeLength + tolerance {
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
    private static func intersection(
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
            let end = Geometry.add(leg.origin, Geometry.scale(leg.direction, leg.length))
            for anchor in [leg.origin, end] {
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
        result += RoomClearanceFlatFamilies.connectors(shapes, legs: legs).map { Connector(first: $0.0, second: $0.1) }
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
        var pairs: [(Point, Point)] = []
        // Perpendicular crosscuts through the endpoint: consecutive boundary hits along the leg normal.
        let perpendicular = lineHits(origin: anchor, direction: Geometry.leftNormal(leg.direction), shapes: shapes)
        for index in 0..<max(0, perpendicular.count - 1) {
            pairs.append((perpendicular[index].point, perpendicular[index + 1].point))
        }
        // Lines from each vertex through the endpoint: the far boundary hits along that line.
        for vertex in vertices {
            let offset = Geometry.subtract(anchor, vertex)
            let distance = Geometry.length(offset)
            guard distance > tolerance else {
                continue
            }
            let direction = Geometry.scale(offset, 1 / distance)
            for hit in lineHits(origin: vertex, direction: direction, shapes: shapes) where hit.parameter > tolerance {
                pairs.append((vertex, hit.point))
            }
        }
        // Every crosscut through the anchor between each two edges, from the complete algebraic enumeration.
        // For parallel edges this includes the chord perpendicular to both through the anchor, or the clamped
        // projection when the chord is limited by an edge endpoint, so no separate family is needed.
        for (index, first) in edges.enumerated() {
            for second in edges[(index + 1)...] {
                pairs += RoomClearanceThroughAnchor.candidates(anchor: anchor, first: first, second: second)
            }
        }
        // Every crosscut through the anchor between a circle and an edge, and between two circles. Each family
        // is complete over its stationary points and breakpoints, and its roots are isolated in double-double
        // arithmetic, so its candidates carry the root rounding bound.
        var result = pairs.map { Connector(first: $0.0, second: $0.1) }
        for circle in circles {
            for edge in edges {
                result += RoomClearanceCircleAnchor.edgeCandidates(anchor: anchor, circle: circle, edge: edge)
                    .map { Connector(first: $0.0, second: $0.1, uncertainty: rootUncertainty) }
            }
        }
        for (index, first) in circles.enumerated() {
            for second in circles[(index + 1)...] {
                result += RoomClearanceCircleAnchor.circleCandidates(anchor: anchor, first: first, second: second)
                    .map { Connector(first: $0.0, second: $0.1, uncertainty: rootUncertainty) }
            }
        }
        return result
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
                let offset = Geometry.subtract(center, origin)
                let along = Geometry.dot(offset, direction)
                let perpendicular = Geometry.cross(direction, offset)
                let discriminant = radius * radius - perpendicular * perpendicular
                guard discriminant >= 0 else {
                    continue
                }
                let half = discriminant.squareRoot()
                for parameter in [along - half, along + half] {
                    hits.append((parameter, Geometry.add(origin, Geometry.scale(direction, parameter))))
                }
            }
        }
        return hits.sorted { $0.parameter < $1.parameter }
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
        let length: Double
        let leg: Int
        /// True for a closure-limit segment, which is measured but was not a leg crossing.
        let isLimit: Bool
        let uncertainty: Double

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

/// One of the two canonical coordinates of a plan point, used to reconstruct axis-aligned crosscuts.
private enum PlanAxis {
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
