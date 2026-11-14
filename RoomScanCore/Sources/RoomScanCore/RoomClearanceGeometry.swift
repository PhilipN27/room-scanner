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

    /// Vertices of the inscribed presentation polygon for a swept quarter turn. Swing decisions do not use
    /// these vertices. They use the exact arc, because the polygon's sagitta is about 5 micrometers for a 1 m leaf.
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

    // MARK: Swept sectors

    /// One convex bound of a swept region, in canonical plan meters.
    ///
    /// A disk keeps the points inside its circle. A half-plane keeps the points where
    /// `dot(point - origin, normal)` is nonnegative. Its `normal` is a unit vector.
    enum ConvexBound: Equatable {
        case disk(center: Point, radius: Double)
        case halfPlane(origin: Point, normal: Point)
    }

    /// The exact 90 degree swept region of one leaf: the disk of `radius` about `hinge`, clipped to the
    /// quarter where both `closed` and `open` are nonnegative. Every swing decision tests this region,
    /// so its arc is the true circle. The inscribed polygon from `quarterSector` is presentation only.
    struct SweptSector: Equatable {
        let hinge: Point
        /// Unit direction of the closed leaf.
        let closed: Point
        /// Unit direction of the open leaf, perpendicular to `closed`.
        let open: Point
        let radius: Double

        var bounds: [ConvexBound] {
            [
                .disk(center: hinge, radius: radius),
                .halfPlane(origin: hinge, normal: closed),
                .halfPlane(origin: hinge, normal: open)
            ]
        }
    }

    /// Positive-area overlap of a polygon with a swept sector, in square meters. The polygon is clipped to
    /// the quarter plane first, which keeps every polygon edge exact. The disk part is then the exact
    /// decomposition about the hinge.
    static func intrusionArea(of corners: [Point], in sector: SweptSector) -> Double {
        let quarter = clipHalfPlane(
            clipHalfPlane(corners, origin: sector.hinge, normal: sector.closed),
            origin: sector.hinge,
            normal: sector.open
        )
        return intrusionArea(of: quarter, centeredAt: sector.hinge, radius: sector.radius)
    }

    /// Positive-area overlap of a swept sector with a disk, in square meters.
    static func intrusionArea(of sector: SweptSector, centeredAt center: Point, radius: Double) -> Double {
        convexIntersectionArea(sector.bounds + [.disk(center: center, radius: radius)])
    }

    /// Positive-area overlap of two swept sectors, in square meters.
    static func overlapArea(_ first: SweptSector, _ second: SweptSector) -> Double {
        convexIntersectionArea(first.bounds + second.bounds)
    }

    /// Exact area of the intersection of convex bounds.
    ///
    /// Each boundary is split at every contact with the other bounds. A crossing and a tangent point are both
    /// breakpoints, and duplicate breakpoints collapse to one. A piece counts when its midpoint lies in the
    /// closed region of every other bound. Because every tangent point is a breakpoint, no piece midpoint sits
    /// on another bound's boundary unless the two bounds coincide, and coincident bounds are merged first.
    /// Green's theorem then sums the counted pieces, traversed counterclockwise, with no polygon approximation.
    /// Two coincident half-planes that face opposite ways leave a line, which has zero area.
    static func convexIntersectionArea(_ input: [ConvexBound]) -> Double {
        var bounds: [ConvexBound] = []
        for bound in input {
            var duplicate = false
            for existing in bounds {
                switch coincidence(bound, existing) {
                case .distinct:
                    continue
                case .sameRegion:
                    duplicate = true
                case .emptyLine:
                    return 0
                }
            }
            if !duplicate {
                bounds.append(bound)
            }
        }

        var total = 0.0
        for index in bounds.indices {
            let others = bounds.indices.filter { $0 != index }.map { bounds[$0] }
            switch bounds[index] {
            case let .disk(center, radius):
                total += diskBoundaryArea(center: center, radius: radius, others: others)
            case let .halfPlane(origin, normal):
                total += lineBoundaryArea(origin: origin, normal: normal, others: others)
            }
        }
        return max(0, total)
    }

    private enum Coincidence {
        case distinct
        case sameRegion
        case emptyLine
    }

    /// Angles between unit normals below this value count as parallel. This absorbs only the rounding of
    /// normals that were built to be perpendicular or opposite.
    private static let parallelTolerance = 1e-12

    private static func coincidence(_ first: ConvexBound, _ second: ConvexBound) -> Coincidence {
        switch (first, second) {
        case let (.disk(firstCenter, firstRadius), .disk(secondCenter, secondRadius)):
            let sameCenter = distance(firstCenter, secondCenter) <= lengthTolerance
            let sameRadius = abs(firstRadius - secondRadius) <= lengthTolerance
            return sameCenter && sameRadius ? .sameRegion : .distinct
        case let (.halfPlane(firstOrigin, firstNormal), .halfPlane(secondOrigin, secondNormal)):
            guard abs(cross(firstNormal, secondNormal)) <= parallelTolerance,
                  abs(dot(subtract(firstOrigin, secondOrigin), secondNormal)) <= lengthTolerance
            else {
                return .distinct
            }
            return dot(firstNormal, secondNormal) > 0 ? .sameRegion : .emptyLine
        default:
            return .distinct
        }
    }

    /// Whether a point lies in the closed region of a bound. A point within `lengthTolerance` of the boundary
    /// counts as on it. Pieces are classified by midpoint after every tangent contact became a breakpoint, so a
    /// midpoint lies on another bound only where the two bounds coincide, and those are merged first.
    private static func containsClosed(_ point: Point, _ bound: ConvexBound) -> Bool {
        switch bound {
        case let .disk(center, radius):
            return distance(point, center) <= radius + lengthTolerance
        case let .halfPlane(origin, normal):
            return dot(subtract(point, origin), normal) >= -lengthTolerance
        }
    }

    /// Green's contribution of the counterclockwise arcs of a disk that lie inside every other bound.
    private static func diskBoundaryArea(center: Point, radius: Double, others: [ConvexBound]) -> Double {
        let turn = 2 * Double.pi
        let crossings = others.flatMap { boundaryIntersections(.disk(center: center, radius: radius), $0) }
        let angles = crossings.map { normalizedAngle(atan2($0.z - center.z, $0.x - center.x)) }.sorted()
        let starts = deduplicatedAngles(angles, tolerance: lengthTolerance / max(radius, lengthTolerance))
        let breakpoints = starts.isEmpty ? [0] : starts
        var area = 0.0
        for index in breakpoints.indices {
            let start = breakpoints[index]
            let end = index + 1 < breakpoints.count ? breakpoints[index + 1] : breakpoints[0] + turn
            guard end > start else {
                continue
            }
            let middle = (start + end) / 2
            let midpoint = add(center, Point(x: radius * cos(middle), z: radius * sin(middle)))
            guard others.allSatisfy({ containsClosed(midpoint, $0) }) else {
                continue
            }
            let startPoint = add(center, Point(x: radius * cos(start), z: radius * sin(start)))
            let endPoint = add(center, Point(x: radius * cos(end), z: radius * sin(end)))
            area += (radius * radius * (end - start) + cross(center, subtract(endPoint, startPoint))) / 2
        }
        return area
    }

    /// Green's contribution of the counterclockwise pieces of a half-plane boundary that lie inside every
    /// other bound. The boundary runs with the inside on its left.
    private static func lineBoundaryArea(origin: Point, normal: Point, others: [ConvexBound]) -> Double {
        let direction = Point(x: normal.z, z: -normal.x)
        let line = ConvexBound.halfPlane(origin: origin, normal: normal)
        let parameters = deduplicatedBreakpoints(
            others
                .flatMap { boundaryIntersections(line, $0) }
                .map { dot(subtract($0, origin), direction) }
                .sorted(),
            tolerance: lengthTolerance
        )
        var area = 0.0
        for index in 0..<max(0, parameters.count - 1) {
            let start = parameters[index]
            let end = parameters[index + 1]
            guard end > start else {
                continue
            }
            let middle = add(origin, scale(direction, (start + end) / 2))
            guard others.allSatisfy({ containsClosed(middle, $0) }) else {
                continue
            }
            let startPoint = add(origin, scale(direction, start))
            let endPoint = add(origin, scale(direction, end))
            area += cross(startPoint, endPoint) / 2
        }
        return area
    }

    /// Points where two bound boundaries meet. A tangent contact contributes its single point, so that
    /// the boundary is split there and the midpoint of each piece stays off the other bound.
    private static func boundaryIntersections(_ first: ConvexBound, _ second: ConvexBound) -> [Point] {
        switch (first, second) {
        case let (.disk(firstCenter, firstRadius), .disk(secondCenter, secondRadius)):
            return circleIntersections(firstCenter, firstRadius, secondCenter, secondRadius)
        case let (.disk(center, radius), .halfPlane(origin, normal)):
            return lineCircleIntersections(origin: origin, normal: normal, center: center, radius: radius)
        case let (.halfPlane(origin, normal), .disk(center, radius)):
            return lineCircleIntersections(origin: origin, normal: normal, center: center, radius: radius)
        case let (.halfPlane(firstOrigin, firstNormal), .halfPlane(secondOrigin, secondNormal)):
            return lineIntersections(firstOrigin, firstNormal, secondOrigin, secondNormal)
        }
    }

    /// Circles that touch externally or internally, within `lengthTolerance`, meet at one point. Both
    /// tangent cases return that point once. Crossing circles return their two points.
    private static func circleIntersections(_ firstCenter: Point, _ firstRadius: Double, _ secondCenter: Point, _ secondRadius: Double) -> [Point] {
        let delta = subtract(secondCenter, firstCenter)
        let separation = length(delta)
        guard separation > lengthTolerance else {
            return []
        }
        let along = (firstRadius * firstRadius - secondRadius * secondRadius + separation * separation) / (2 * separation)
        let unit = scale(delta, 1 / separation)
        let base = add(firstCenter, scale(unit, along))
        let externalGap = abs(separation - (firstRadius + secondRadius))
        let internalGap = abs(separation - abs(firstRadius - secondRadius))
        if min(externalGap, internalGap) <= lengthTolerance {
            return [base]
        }
        guard separation < firstRadius + secondRadius, separation > abs(firstRadius - secondRadius) else {
            return []
        }
        let squaredHeight = firstRadius * firstRadius - along * along
        guard squaredHeight > 0 else {
            return []
        }
        let height = squaredHeight.squareRoot()
        let normal = Point(x: -unit.z, z: unit.x)
        return [add(base, scale(normal, height)), subtract(base, scale(normal, height))]
    }

    /// A line that stays `lengthTolerance` from tangent to a circle meets it at the foot of the center, once.
    /// A line that crosses the circle returns its two points.
    private static func lineCircleIntersections(origin: Point, normal: Point, center: Point, radius: Double) -> [Point] {
        let direction = Point(x: normal.z, z: -normal.x)
        let offset = subtract(origin, center)
        let linear = dot(offset, direction)
        if abs(abs(dot(offset, normal)) - radius) <= lengthTolerance {
            return [add(origin, scale(direction, -linear))]
        }
        let constant = dot(offset, offset) - radius * radius
        let discriminant = linear * linear - constant
        guard discriminant > 0 else {
            return []
        }
        let root = discriminant.squareRoot()
        return [add(origin, scale(direction, -linear + root)), add(origin, scale(direction, -linear - root))]
    }

    /// Sorted breakpoints with duplicates removed. A value within `tolerance` of the previous kept value is the
    /// same contact.
    private static func deduplicatedBreakpoints(_ sorted: [Double], tolerance: Double) -> [Double] {
        var kept: [Double] = []
        for value in sorted {
            if let last = kept.last, value - last <= tolerance {
                continue
            }
            kept.append(value)
        }
        return kept
    }

    /// Sorted angles on a circle with duplicates removed. Angles that meet across the 0 and 2 pi seam are one
    /// contact too.
    private static func deduplicatedAngles(_ sorted: [Double], tolerance: Double) -> [Double] {
        var kept = deduplicatedBreakpoints(sorted, tolerance: tolerance)
        if kept.count > 1, kept[0] + 2 * Double.pi - kept[kept.count - 1] <= tolerance {
            kept.removeLast()
        }
        return kept
    }

    private static func lineIntersections(_ firstOrigin: Point, _ firstNormal: Point, _ secondOrigin: Point, _ secondNormal: Point) -> [Point] {
        let direction = Point(x: firstNormal.z, z: -firstNormal.x)
        let denominator = dot(direction, secondNormal)
        guard abs(denominator) > parallelTolerance else {
            return []
        }
        let parameter = dot(subtract(secondOrigin, firstOrigin), secondNormal) / denominator
        return [add(firstOrigin, scale(direction, parameter))]
    }

    /// An angle in `[0, 2 pi)`.
    private static func normalizedAngle(_ angle: Double) -> Double {
        let turn = 2 * Double.pi
        let wrapped = angle.truncatingRemainder(dividingBy: turn)
        return wrapped < 0 ? wrapped + turn : wrapped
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
