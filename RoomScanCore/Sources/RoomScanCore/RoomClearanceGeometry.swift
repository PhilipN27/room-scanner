import Foundation

/// A plan obstruction shape on the scene's X/Z floor, in canonical meters.
///
/// A polygon keeps one owner per edge, so a ray that strikes a door jamb reports the opening
/// while a ray that strikes the wall face reports the wall. `owner` identifies the whole shape for
/// area and workflow checks.
enum RoomClearanceShape: Sendable, Equatable {
    /// `edgeOwners[index]` owns the edge from `corners[index]` to the next corner.
    case polygon(corners: [RoomArchitecturalPlanPoint], edgeOwners: [RoomClearanceObstructionID], owner: RoomClearanceObstructionID)
    case circle(center: RoomArchitecturalPlanPoint, radius: Double, owner: RoomClearanceObstructionID)

    var owner: RoomClearanceObstructionID {
        switch self {
        case let .polygon(_, _, owner), let .circle(_, _, owner):
            return owner
        }
    }
}

/// Exact plane geometry for clearance checks.
///
/// Distances, ray hits, and intrusion areas come from polygon edges and circles directly. The
/// tolerances only absorb binary rounding, as they do in `RoomArchitecturalPlanGeometry`.
enum RoomClearanceGeometry {
    typealias Point = RoomArchitecturalPlanPoint

    static let lengthTolerance = RoomArchitecturalPlanGeometry.lengthTolerance
    static let areaTolerance = RoomArchitecturalPlanGeometry.areaTolerance

    /// Vertices used for a swept quarter turn. The inscribed polygon's sagitta is below 5 micrometers
    /// for a 1 m leaf, which is the only approximation in the swing sweep.
    static let arcSegments = 256

    // MARK: Vectors

    static func add(_ a: Point, _ b: Point) -> Point {
        Point(x: a.x + b.x, z: a.z + b.z)
    }

    static func subtract(_ a: Point, _ b: Point) -> Point {
        Point(x: a.x - b.x, z: a.z - b.z)
    }

    static func scale(_ a: Point, _ factor: Double) -> Point {
        Point(x: a.x * factor, z: a.z * factor)
    }

    static func dot(_ a: Point, _ b: Point) -> Double {
        a.x * b.x + a.z * b.z
    }

    static func cross(_ a: Point, _ b: Point) -> Double {
        a.x * b.z - a.z * b.x
    }

    static func length(_ a: Point) -> Double {
        hypot(a.x, a.z)
    }

    static func distance(_ a: Point, _ b: Point) -> Double {
        length(subtract(a, b))
    }

    /// The unit vector along `a`, or nil when `a` is shorter than the length tolerance.
    static func unit(_ a: Point) -> Point? {
        let magnitude = length(a)
        guard magnitude > lengthTolerance else {
            return nil
        }
        return scale(a, 1 / magnitude)
    }

    /// A +90 degree turn in the X/Z plane. For a direction in plan this is its left-hand normal.
    static func leftNormal(_ direction: Point) -> Point {
        Point(x: -direction.z, z: direction.x)
    }

    /// Maps a local offset into the plan. Local X maps to (cos, -sin) and local Z maps to (sin, cos),
    /// the same right-handed rotation about +Y that the semantic projection uses.
    static func rotate(_ local: Point, rotation: Double) -> Point {
        let cosine = cos(rotation)
        let sine = sin(rotation)
        return Point(x: local.x * cosine + local.z * sine, z: -local.x * sine + local.z * cosine)
    }

    /// Corners of a rectangle centered at `center`, in counterclockwise local order.
    static func rectangle(center: Point, widthMeters: Double, depthMeters: Double, rotation: Double) -> [Point] {
        let halfWidth = widthMeters / 2
        let halfDepth = depthMeters / 2
        let locals = [
            Point(x: -halfWidth, z: -halfDepth),
            Point(x: halfWidth, z: -halfDepth),
            Point(x: halfWidth, z: halfDepth),
            Point(x: -halfWidth, z: halfDepth)
        ]
        return locals.map { add(center, rotate($0, rotation: rotation)) }
    }

    static func edges(of ring: [Point]) -> [(Point, Point)] {
        RoomArchitecturalPlanGeometry.edges(of: ring)
    }

    static func area(of ring: [Point]) -> Double {
        abs(RoomArchitecturalPlanGeometry.doubledSignedArea(ring)) / 2
    }

    // MARK: Distance

    static func closestPointOnSegment(_ point: Point, _ a: Point, _ b: Point) -> Point {
        let ab = subtract(b, a)
        let lengthSquared = dot(ab, ab)
        guard lengthSquared > 0 else {
            return a
        }
        let fraction = min(1, max(0, dot(subtract(point, a), ab) / lengthSquared))
        return add(a, scale(ab, fraction))
    }

    /// True when `point` lies strictly inside the shape. Boundary points are not inside.
    static func contains(_ point: Point, in shape: RoomClearanceShape) -> Bool {
        switch shape {
        case let .polygon(corners, _, _):
            return RoomArchitecturalPlanGeometry.containsStrictly(point, in: corners)
        case let .circle(center, radius, _):
            return distance(point, center) < radius - lengthTolerance
        }
    }

    /// The distance from `point` to a closed ring, or zero when the point is inside it.
    static func distance(from point: Point, toRing ring: [Point]) -> Double {
        if RoomArchitecturalPlanGeometry.containsStrictly(point, in: ring) {
            return 0
        }
        return edges(of: ring).reduce(Double.infinity) { best, edge in
            min(best, distance(point, closestPointOnSegment(point, edge.0, edge.1)))
        }
    }

    struct ClosestPair: Sendable, Equatable {
        let distance: Double
        let first: Point
        let second: Point
    }

    /// The minimum separation between two simple polygons, with the closest point on each.
    ///
    /// The closest pair of non-crossing polygons always has an endpoint on one of them, so every
    /// vertex is tested against every edge of the other polygon. Touching or overlapping polygons
    /// report zero separation and a witness at a vertex.
    static func closestPair(_ first: [Point], _ second: [Point]) -> ClosestPair {
        if RoomArchitecturalPlanGeometry.anyEdgesTouch(first, second) {
            return ClosestPair(distance: 0, first: first[0], second: first[0])
        }
        if RoomArchitecturalPlanGeometry.containsStrictly(first[0], in: second) {
            return ClosestPair(distance: 0, first: first[0], second: first[0])
        }
        if RoomArchitecturalPlanGeometry.containsStrictly(second[0], in: first) {
            return ClosestPair(distance: 0, first: second[0], second: second[0])
        }
        var best = ClosestPair(distance: .infinity, first: first[0], second: second[0])
        for vertex in first {
            for edge in edges(of: second) {
                let candidate = closestPointOnSegment(vertex, edge.0, edge.1)
                let candidateDistance = distance(vertex, candidate)
                if candidateDistance < best.distance {
                    best = ClosestPair(distance: candidateDistance, first: vertex, second: candidate)
                }
            }
        }
        for vertex in second {
            for edge in edges(of: first) {
                let candidate = closestPointOnSegment(vertex, edge.0, edge.1)
                let candidateDistance = distance(vertex, candidate)
                if candidateDistance < best.distance {
                    best = ClosestPair(distance: candidateDistance, first: candidate, second: vertex)
                }
            }
        }
        return best
    }

    // MARK: Ray casting

    /// The nearest hit along a ray, with every owner tied at that distance in sorted order.
    struct RayHit: Sendable, Equatable {
        let distance: Double
        let owners: [RoomClearanceObstructionID]
        /// True when a round obstacle is among the nearest hits. Its hit distance is not linear in
        /// the station, so the route search refines that interval numerically.
        let involvesCircle: Bool
    }

    /// The nearest hit of a unit-direction ray from `origin`. Returns nil when the ray misses everything.
    static func rayHit(from origin: Point, direction: Point, shapes: [RoomClearanceShape]) -> RayHit? {
        var candidates: [(distance: Double, owner: RoomClearanceObstructionID, isCircle: Bool)] = []
        for shape in shapes {
            switch shape {
            case let .polygon(corners, edgeOwners, _):
                for index in corners.indices {
                    let next = (index + 1) % corners.count
                    if let distance = raySegmentDistance(origin, direction, corners[index], corners[next]) {
                        candidates.append((distance, edgeOwners[index], false))
                    }
                }
            case let .circle(center, radius, owner):
                if let distance = rayCircleDistance(origin, direction, center, radius) {
                    candidates.append((distance, owner, true))
                }
            }
        }
        guard let nearest = candidates.map(\.distance).min() else {
            return nil
        }
        let tied = candidates.filter { $0.distance <= nearest + lengthTolerance }
        let owners = Set(tied.map(\.owner)).sorted()
        return RayHit(distance: nearest, owners: owners, involvesCircle: tied.contains { $0.isCircle })
    }

    private static func raySegmentDistance(_ origin: Point, _ direction: Point, _ a: Point, _ b: Point) -> Double? {
        let edge = subtract(b, a)
        let denominator = cross(direction, edge)
        guard abs(denominator) > 1e-12 * max(length(edge), lengthTolerance) else {
            return nil
        }
        let offset = subtract(a, origin)
        let distance = cross(offset, edge) / denominator
        let fraction = cross(offset, direction) / denominator
        guard distance >= -lengthTolerance, fraction >= -1e-12, fraction <= 1 + 1e-12 else {
            return nil
        }
        return max(distance, 0)
    }

    private static func rayCircleDistance(_ origin: Point, _ direction: Point, _ center: Point, _ radius: Double) -> Double? {
        let offset = subtract(origin, center)
        let constant = dot(offset, offset) - radius * radius
        if constant <= 0 {
            return 0
        }
        let linear = dot(offset, direction)
        let discriminant = linear * linear - constant
        guard discriminant >= 0 else {
            return nil
        }
        let distance = -linear - sqrt(discriminant)
        return distance >= -lengthTolerance ? max(distance, 0) : nil
    }

    // MARK: Areas

    /// Signed area of the intersection between the disk at the origin and triangle (0, a, b).
    ///
    /// The segment is split where its supporting line crosses the circle. The piece between the two
    /// crossings lies inside the disk and contributes a triangle. Every other piece contributes a
    /// circular sector. A segment that only touches the circle has no inside piece, so tangency
    /// gives a zero term. Pieces are classified by their line parameter, not by a distance test on
    /// their midpoint, because a tangent midpoint lies exactly on the circle.
    static func signedDiskTriangleArea(_ a: Point, _ b: Point, radius: Double) -> Double {
        let delta = subtract(b, a)
        let quadraticCoefficient = dot(delta, delta)
        guard quadraticCoefficient > 0 else {
            return 0
        }
        let linearCoefficient = dot(a, delta)
        let constant = dot(a, a) - radius * radius
        let discriminant = linearCoefficient * linearCoefficient - quadraticCoefficient * constant
        var insideStart = 1.0
        var insideEnd = 0.0
        if discriminant > 0 {
            let root = sqrt(discriminant)
            let lower = (-linearCoefficient - root) / quadraticCoefficient
            let upper = (-linearCoefficient + root) / quadraticCoefficient
            insideStart = max(0, lower)
            insideEnd = min(1, upper)
        }
        var breaks: [Double] = [0]
        if insideStart < insideEnd {
            if insideStart > 0 {
                breaks.append(insideStart)
            }
            if insideEnd < 1 {
                breaks.append(insideEnd)
            }
        }
        breaks.append(1)

        var area = 0.0
        for index in 0..<(breaks.count - 1) {
            let start = add(a, scale(delta, breaks[index]))
            let end = add(a, scale(delta, breaks[index + 1]))
            let middleParameter = (breaks[index] + breaks[index + 1]) / 2
            if middleParameter > insideStart && middleParameter < insideEnd {
                area += cross(start, end) / 2
            } else {
                let sweep = atan2(cross(start, end), dot(start, end))
                area += radius * radius * sweep / 2
            }
        }
        return area
    }

    /// Area of a simple polygon inside the disk, computed from its edges.
    static func intrusionArea(of corners: [Point], centeredAt center: Point, radius: Double) -> Double {
        var signed = 0.0
        for index in corners.indices {
            let next = (index + 1) % corners.count
            signed += signedDiskTriangleArea(
                subtract(corners[index], center),
                subtract(corners[next], center),
                radius: radius
            )
        }
        return abs(signed)
    }

    /// Area shared by two disks.
    static func diskOverlapArea(_ firstCenter: Point, _ firstRadius: Double, _ secondCenter: Point, _ secondRadius: Double) -> Double {
        let separation = distance(firstCenter, secondCenter)
        if separation >= firstRadius + secondRadius {
            return 0
        }
        if separation <= abs(firstRadius - secondRadius) {
            let smaller = min(firstRadius, secondRadius)
            return Double.pi * smaller * smaller
        }
        let firstAngle = acos(clamp((separation * separation + firstRadius * firstRadius - secondRadius * secondRadius) / (2 * separation * firstRadius)))
        let secondAngle = acos(clamp((separation * separation + secondRadius * secondRadius - firstRadius * firstRadius) / (2 * separation * secondRadius)))
        let kite = (-separation + firstRadius + secondRadius)
            * (separation + firstRadius - secondRadius)
            * (separation - firstRadius + secondRadius)
            * (separation + firstRadius + secondRadius)
        return firstRadius * firstRadius * firstAngle + secondRadius * secondRadius * secondAngle - 0.5 * sqrt(max(kite, 0))
    }

    /// Positive-area intrusion of a disk into a shape, in square meters.
    static func intrusionArea(of shape: RoomClearanceShape, centeredAt center: Point, radius: Double) -> Double {
        switch shape {
        case let .polygon(corners, _, _):
            return intrusionArea(of: corners, centeredAt: center, radius: radius)
        case let .circle(otherCenter, otherRadius, _):
            return diskOverlapArea(center, radius, otherCenter, otherRadius)
        }
    }

    private static func clamp(_ value: Double) -> Double {
        min(1, max(-1, value))
    }

    // MARK: Clipping

    /// Sutherland-Hodgman clipping of a polygon, keeping the part where `value` is nonnegative.
    /// The subject may be concave. The clipped result keeps the correct area.
    static func clip(_ polygon: [Point], keepingWhere value: (Point) -> Double) -> [Point] {
        guard !polygon.isEmpty else {
            return []
        }
        var output: [Point] = []
        for index in polygon.indices {
            let current = polygon[index]
            let next = polygon[(index + 1) % polygon.count]
            let currentValue = value(current)
            let nextValue = value(next)
            if currentValue >= 0 {
                output.append(current)
            }
            if (currentValue >= 0) != (nextValue >= 0) {
                let fraction = currentValue / (currentValue - nextValue)
                output.append(add(current, scale(subtract(next, current), fraction)))
            }
        }
        return output
    }

    /// Clips a polygon to the half-plane where `dot(point - origin, normal)` is nonnegative.
    static func clipHalfPlane(_ polygon: [Point], origin: Point, normal: Point) -> [Point] {
        clip(polygon) { dot(subtract($0, origin), normal) }
    }

    /// Clips a polygon to a convex polygon. The clip ring is normalized to counterclockwise order.
    static func clip(_ polygon: [Point], toConvex convex: [Point]) -> [Point] {
        let ring = RoomArchitecturalPlanGeometry.doubledSignedArea(convex) >= 0 ? convex : Array(convex.reversed())
        var output = polygon
        for (start, end) in edges(of: ring) {
            let direction = subtract(end, start)
            output = clip(output) { cross(direction, subtract($0, start)) }
            if output.isEmpty {
                break
            }
        }
        return output
    }

    /// An inscribed convex polygon for a circle, used only as reported geometry. Intrusion areas use the
    /// exact circle, so this approximation never changes a pass, warning, or failure result.
    static func inscribedPolygon(centeredAt center: Point, radius: Double, segments: Int = arcSegments) -> [Point] {
        (0..<segments).map { index in
            let angle = 2 * Double.pi * Double(index) / Double(segments)
            return add(center, Point(x: radius * cos(angle), z: radius * sin(angle)))
        }
    }

    /// A 90 degree swept region with its hinge at `hinge`. The closed leaf lies along `closed`, and the
    /// open leaf lies along `open`. Both directions are unit vectors and perpendicular to each other.
    static func quarterSector(hinge: Point, closed: Point, open: Point, radius: Double) -> [Point] {
        var corners = [hinge]
        for index in 0...arcSegments {
            let angle = (Double.pi / 2) * Double(index) / Double(arcSegments)
            let direction = add(scale(closed, cos(angle)), scale(open, sin(angle)))
            corners.append(add(hinge, scale(direction, radius)))
        }
        return corners
    }
}
