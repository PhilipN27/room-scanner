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
    }

    // MARK: Minimum crosscut

    /// The minimum valid crosscut across all route legs, or nil when no valid crosscut exists.
    static func minimum(legs: [Leg], shapes: [RoomClearanceShape], isInRoom: (Point) -> Bool) -> Result? {
        var candidates: [Candidate] = []
        for (first, second) in connectors(shapes, legs: legs) {
            let length = Geometry.distance(first, second)
            guard length > tolerance, let leg = crossedLeg(first, second, legs: legs) else {
                continue
            }
            candidates.append(Candidate(first: first, second: second, length: length, leg: leg))
        }
        candidates.sort(by: Candidate.isOrderedBefore)

        var minimumLength: Double?
        var ties: [Tie] = []
        for candidate in candidates {
            if let minimumLength, candidate.length > minimumLength + tieTolerance {
                break
            }
            guard isFreeCrosscut(candidate.first, candidate.second, shapes: shapes, isInRoom: isInRoom) else {
                continue
            }
            minimumLength = minimumLength ?? candidate.length
            ties.append(Tie(candidate: candidate, owners: ownersOfCrosscut(candidate, shapes: shapes)))
        }
        guard let minimumLength, let chosen = ties.min(by: Tie.isOrderedBefore) else {
            return nil
        }
        let owners = Array(Set(ties.flatMap(\.owners))).sorted()
        return Result(lengthMeters: minimumLength, owners: owners, segment: chosen.candidate.normalizedSegment)
    }

    /// The index of the leg that the crosscut crosses, or nil. Two kinds of crossing count.
    ///
    /// A leg crossing lies strictly inside the leg, and the crosscut's endpoints lie strictly on opposite sides
    /// of the leg's line. A crossing at a waypoint never counts through the leg it ends on, because the route
    /// only starts or ends there.
    ///
    /// A waypoint crossing needs an interior waypoint on the crosscut, and the waypoints on either side of it
    /// must lie strictly on opposite sides of the crosscut's line. A route that turns back at that waypoint
    /// touches the crosscut without crossing it, so it does not count.
    static func crossedLeg(_ first: Point, _ second: Point, legs: [Leg]) -> Int? {
        for (index, leg) in legs.enumerated() {
            let firstSide = side(of: first, leg: leg)
            let secondSide = side(of: second, leg: leg)
            guard (firstSide > tolerance && secondSide < -tolerance) || (firstSide < -tolerance && secondSide > tolerance) else {
                continue
            }
            let fraction = firstSide / (firstSide - secondSide)
            let crossing = Geometry.add(first, Geometry.scale(Geometry.subtract(second, first), fraction))
            let along = Geometry.dot(Geometry.subtract(crossing, leg.origin), leg.direction)
            if along > tolerance, along < leg.length - tolerance {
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
            let before = legs[index - 1].origin
            let after = Geometry.add(legs[index].origin, Geometry.scale(legs[index].direction, legs[index].length))
            let beforeSide = crossingSide(before, first, second)
            let afterSide = crossingSide(after, first, second)
            if beforeSide * afterSide < 0 {
                return index - 1
            }
        }
        return nil
    }

    /// The sign of a point's offset from the line through `first` and `second`, or 0 inside the tolerance band.
    private static func crossingSide(_ point: Point, _ first: Point, _ second: Point) -> Int {
        let offset = Geometry.cross(Geometry.subtract(second, first), Geometry.subtract(point, first))
        let length = Geometry.distance(first, second)
        guard length > tolerance, abs(offset) > tolerance * length else {
            return 0
        }
        return offset > 0 ? 1 : -1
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
    /// connectors pass through a leg endpoint or the leg's midpoint, because the minimum over crosscuts
    /// that cross a leg can sit at that leg's constraint boundary rather than at a vertex. They are
    /// perpendicular crosscuts through the anchor, lines from vertices through the anchor, and the optimum
    /// through the anchor between each two edges. The midpoint anchor supplies an interior crossing
    /// for flat families of parallel crosscuts, whose ends are both outside the leg.
    static func connectors(_ shapes: [RoomClearanceShape], legs: [Leg]) -> [(Point, Point)] {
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
        for leg in legs {
            let end = Geometry.add(leg.origin, Geometry.scale(leg.direction, leg.length))
            let middle = Geometry.add(leg.origin, Geometry.scale(leg.direction, leg.length / 2))
            for anchor in [leg.origin, end, middle] {
                pairs += anchoredConnectors(anchor: anchor, leg: leg, vertices: vertices, edges: edges, shapes: shapes)
            }
        }
        return pairs
    }

    /// Route-constrained connectors through one leg endpoint.
    private static func anchoredConnectors(
        anchor: Point,
        leg: Leg,
        vertices: [Point],
        edges: [(Point, Point)],
        shapes: [RoomClearanceShape]
    ) -> [(Point, Point)] {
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
        // The optimum through the endpoint between each two edges. For parallel edges this is the chord
        // perpendicular to both through the endpoint, so no separate perpendicular-to-edge family is needed.
        for (index, first) in edges.enumerated() {
            for second in edges[(index + 1)...] {
                if let pair = throughAnchorOptimum(anchor: anchor, first: first, second: second) {
                    pairs.append(pair)
                }
            }
        }
        return pairs
    }

    /// Every boundary hit of the line `origin + t * direction` with a polygon edge or circle, sorted by `t`.
    private static func lineHits(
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

    /// The shortest segment through `anchor` that joins `first` to `second`, found by sampling the point on
    /// `first` and refining the best sample. Parallel edges are included. Returns nil when no sample joins the
    /// two edges through the anchor.
    private static func throughAnchorOptimum(
        anchor: Point,
        first: (Point, Point),
        second: (Point, Point)
    ) -> (Point, Point)? {
        let samples = 32
        func point(on edge: (Point, Point), at fraction: Double) -> Point {
            Geometry.add(edge.0, Geometry.scale(Geometry.subtract(edge.1, edge.0), fraction))
        }
        /// The second point of the segment through the anchor, or nil when the line misses the second edge
        /// on the far side of the anchor.
        func partner(_ fraction: Double) -> (Point, Point, Double)? {
            let start = point(on: first, at: fraction)
            let direction = Geometry.subtract(start, anchor)
            let hit = intersection(origin: anchor, direction: direction, start: second.0, end: second.1)
            guard let hit, hit.parameter < -tolerance, hit.alongEdge >= -tolerance,
                  hit.alongEdge <= Geometry.distance(second.0, second.1) + tolerance
            else {
                return nil
            }
            let end = point(on: second, at: hit.fraction)
            return (start, end, Geometry.distance(start, end))
        }
        var lengths: [Double] = []
        for index in 0...samples {
            lengths.append(partner(Double(index) / Double(samples))?.2 ?? .infinity)
        }
        guard let best = lengths.indices.min(by: { lengths[$0] < lengths[$1] }), lengths[best].isFinite else {
            return nil
        }
        var low = Double(max(best - 1, 0)) / Double(samples)
        var high = Double(min(best + 1, samples)) / Double(samples)
        func length(_ fraction: Double) -> Double {
            partner(fraction)?.2 ?? .infinity
        }
        for _ in 0..<60 {
            let first = low + (high - low) / 3
            let second = high - (high - low) / 3
            if length(first) < length(second) {
                high = second
            } else {
                low = first
            }
        }
        let refined = (low + high) / 2
        let candidates = [Double(best) / Double(samples), refined].compactMap { fraction -> (Point, Point, Double)? in
            partner(fraction)
        }
        guard let chosen = candidates.min(by: { $0.2 < $1.2 }) else {
            return nil
        }
        return (chosen.0, chosen.1)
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
