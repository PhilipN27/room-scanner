import Foundation
@testable import RoomScanCore

/// A fixed-seed integer generator. Its sequence is identical on every platform and in every run.
struct RoomClearanceRouteRandom {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }

    /// A value in [0, 1) built from 53 random bits.
    mutating func unit() -> Double {
        Double(next() >> 11) * 0x1p-53
    }

    mutating func uniform(_ low: Double, _ high: Double) -> Double {
        low + (high - low) * unit()
    }

    mutating func index(below count: Int) -> Int {
        Int(next() % UInt64(count))
    }

    mutating func chance(_ probability: Double) -> Bool {
        unit() < probability
    }
}

/// Fixed-seed route scenes for the randomized whole-route differential.
///
/// One seed draws every scene. Each scene is a bounded route of 2 to 4 waypoints over a walled rectangular or
/// L-shaped room with 1 to 4 obstacles: convex floor holes (triangles and rotated rectangles), round columns, and
/// rectangular columns. Two in five scenes start with an aligned pair of round columns on a line parallel to an axis,
/// and a route leg runs across their gap. That leg is collinear with the tangent chord, which is the closure-limit
/// configuration. Half the scenes place every coordinate on a 1/8-inch grid, which makes exact alignments and
/// tangencies that a continuous draw almost never produces. Each scene is built through the production scene model
/// and must pass its validation.
///
/// `Spec.reproduction` prints Swift that rebuilds the scene and route from full-precision literals. A failure report
/// includes it, so a failing scene can be pasted into a permanent regression test unchanged.
enum RoomClearanceRouteSeededScenes {
    typealias Point = RoomArchitecturalPlanPoint
    typealias Geometry = RoomClearanceGeometry

    /// Generation gives up after this many candidate draws, so the generator always terminates.
    private static let maximumAttempts = 4000
    /// Each room wall is 6 inches thick and stands on the outline, so its inner face is half a wall inside it.
    private static let wallHalfThicknessMeters = 3 * RoomArchitecturalUnits.metersPerInch
    /// A waypoint, a leg, and an obstacle keep this far from the outline. That clears the wall faces by 4 cm.
    private static let roomMarginMeters = wallHalfThicknessMeters + 0.04
    private static let obstacleMarginMeters = 0.02
    /// Bounding circles of two obstacles keep this gap, so generated obstacles do not overlap.
    private static let separationMeters = 0.03
    /// Points sampled along each leg. A leg may graze an obstacle boundary but must not enter an obstacle. Between two
    /// samples a leg moves at most half a step from them, and the distance to the outline changes by no more than that.
    /// With the samples at least `roomMarginMeters` clear of the outline, the whole leg stays clear of the wall faces.
    private static let legSamples = 400

    struct Hole: Equatable {
        let name: String
        let corners: [Point]
    }

    enum Column: Equatable {
        case round(name: String, center: Point, diameterMeters: Double)
        case rectangular(name: String, center: Point, widthMeters: Double, depthMeters: Double)

        func make() throws -> RoomArchitecturalColumn {
            switch self {
            case let .round(name, center, diameter):
                return try RouteSceneSupport.roundColumn(name, center: center, diameterMeters: diameter)
            case let .rectangular(name, center, width, depth):
                return try RouteSceneSupport.rectangularColumn(name, center: center, widthMeters: width, depthMeters: depth)
            }
        }
    }

    struct Spec: Equatable {
        let seed: UInt64
        let index: Int
        let outline: [Point]
        let holes: [Hole]
        let columns: [Column]
        let waypoints: [Point]

        func scene() throws -> RoomArchitecturalScene {
            try RouteSceneSupport.walledScene(
                outline: outline,
                holes: holes.map { (name: $0.name, corners: $0.corners) },
                columns: try columns.map { try $0.make() }
            )
        }

        /// Swift that rebuilds this scene and route. It assumes a test class with a `p(x, z)` point helper.
        var reproduction: String {
            func literal(_ point: Point) -> String {
                "p(\(point.x), \(point.z))"
            }
            func list(_ points: [Point]) -> String {
                "[" + points.map(literal).joined(separator: ", ") + "]"
            }
            var lines = [
                "// seed \(seed), scene \(index)",
                "let waypoints = \(list(waypoints))",
                "let scene = try RouteSceneSupport.walledScene(",
                "    outline: \(list(outline)),",
                "    holes: [" + holes.map { "(name: \"\($0.name)\", corners: \(list($0.corners)))" }.joined(separator: ", ") + "],",
                "    columns: ["
            ]
            for column in columns {
                switch column {
                case let .round(name, center, diameter):
                    lines.append("        try RouteSceneSupport.roundColumn(\"\(name)\", center: \(literal(center)), diameterMeters: \(diameter)),")
                case let .rectangular(name, center, width, depth):
                    lines.append("        try RouteSceneSupport.rectangularColumn(\"\(name)\", center: \(literal(center)), widthMeters: \(width), depthMeters: \(depth)),")
                }
            }
            lines += ["    ]", ")"]
            return lines.joined(separator: "\n")
        }
    }

    enum GenerationError: Error, Equatable {
        case exhausted(seed: UInt64, count: Int)
    }

    /// The first `count` valid scenes of the stream for `seed`. The same arguments always return the same scenes.
    static func generate(seed: UInt64, count: Int) throws -> [Spec] {
        var random = RoomClearanceRouteRandom(seed: seed)
        var specs: [Spec] = []
        var attempts = 0
        while specs.count < count {
            attempts += 1
            guard attempts <= maximumAttempts else {
                throw GenerationError.exhausted(seed: seed, count: count)
            }
            if let spec = candidate(&random, seed: seed, index: specs.count) {
                specs.append(spec)
            }
        }
        return specs
    }

    // MARK: Candidate scenes

    private struct Box {
        let minX: Double
        let maxX: Double
        let minZ: Double
        let maxZ: Double
    }

    /// An obstacle before it is named. Holes are polygons, and columns are rectangles or circles.
    private enum Draft {
        case hole([Point])
        case round(center: Point, diameter: Double)
        case rectangular(center: Point, width: Double, depth: Double)

        var center: Point {
            switch self {
            case let .hole(corners):
                let sum = corners.reduce(Point(x: 0, z: 0)) { Point(x: $0.x + $1.x, z: $0.z + $1.z) }
                return Point(x: sum.x / Double(corners.count), z: sum.z / Double(corners.count))
            case let .round(center, _), let .rectangular(center, _, _):
                return center
            }
        }

        /// A bound on the distance from `center` to every boundary point.
        var radius: Double {
            switch self {
            case let .hole(corners):
                return corners.map { Geometry.distance($0, center) }.max() ?? 0
            case let .round(_, diameter):
                return diameter / 2
            case let .rectangular(_, width, depth):
                return (width * width + depth * depth).squareRoot() / 2
            }
        }

        /// The counterclockwise corners of a hole or rectangular column, or nil for a round column.
        var polygon: [Point]? {
            switch self {
            case let .hole(corners):
                return corners
            case .round:
                return nil
            case let .rectangular(center, width, depth):
                let halfWidth = width / 2
                let halfDepth = depth / 2
                return [
                    Point(x: center.x - halfWidth, z: center.z - halfDepth),
                    Point(x: center.x + halfWidth, z: center.z - halfDepth),
                    Point(x: center.x + halfWidth, z: center.z + halfDepth),
                    Point(x: center.x - halfWidth, z: center.z + halfDepth)
                ]
            }
        }

        /// True when the point lies strictly inside the obstacle.
        func contains(_ point: Point) -> Bool {
            if let corners = polygon {
                return Geometry.edges(of: corners).allSatisfy { edge in
                    Geometry.cross(Geometry.subtract(edge.1, edge.0), Geometry.subtract(point, edge.0)) > 0
                }
            }
            guard case let .round(center, diameter) = self else {
                return false
            }
            return Geometry.distance(point, center) < diameter / 2
        }

        /// The distance from the point to the obstacle, which is zero inside it.
        func distance(to point: Point) -> Double {
            if let corners = polygon {
                if contains(point) {
                    return 0
                }
                return Geometry.edges(of: corners)
                    .map { edge in Geometry.distance(point, Geometry.closestPointOnSegment(point, edge.0, edge.1)) }
                    .min() ?? 0
            }
            guard case let .round(center, diameter) = self else {
                return 0
            }
            return max(0, Geometry.distance(point, center) - diameter / 2)
        }
    }

    private static func candidate(_ random: inout RoomClearanceRouteRandom, seed: UInt64, index: Int) -> Spec? {
        let snap = random.chance(0.5)
        let outline = makeOutline(&random, snap: snap)
        let box = boundingBox(outline)

        var drafts: [Draft] = []
        var gap: (Point, Point)?
        if random.chance(0.4) {
            guard let pair = alignedPair(&random, snap: snap, outline: outline, box: box) else {
                return nil
            }
            drafts = pair.drafts
            gap = pair.gap
        }
        // An aligned pair already has two obstacles, so it takes up to two more. Other scenes take one to four.
        let extraCount = gap == nil ? 1 + random.index(below: 4) : random.index(below: 3)
        for _ in 0..<extraCount {
            guard let draft = placeDraft(&random, snap: snap, outline: outline, box: box, placed: drafts) else {
                return nil
            }
            drafts.append(draft)
        }
        var holes: [Hole] = []
        var columns: [Column] = []
        for draft in drafts {
            switch draft {
            case let .hole(corners):
                holes.append(Hole(name: "hole.\(holes.count)", corners: corners))
            case let .round(center, diameter):
                columns.append(.round(name: "column.\(columns.count)", center: center, diameterMeters: diameter))
            case let .rectangular(center, width, depth):
                columns.append(.rectangular(name: "column.\(columns.count)", center: center, widthMeters: width, depthMeters: depth))
            }
        }
        guard let waypoints = route(&random, snap: snap, outline: outline, box: box, drafts: drafts, gap: gap) else {
            return nil
        }
        let spec = Spec(seed: seed, index: index, outline: outline, holes: holes, columns: columns, waypoints: waypoints)
        // A scene the production model rejects is not a scene the engine must measure.
        guard (try? spec.scene()) != nil else {
            return nil
        }
        return spec
    }

    /// A rectangle, or an L-shaped room with one corner notch. Both are counterclockwise.
    private static func makeOutline(_ random: inout RoomClearanceRouteRandom, snap: Bool) -> [Point] {
        let originX = random.uniform(-2, 2)
        let originZ = random.uniform(-2, 2)
        let width = random.uniform(5, 9)
        let depth = random.uniform(4, 7)
        var corners = [
            Point(x: originX, z: originZ),
            Point(x: originX + width, z: originZ),
            Point(x: originX + width, z: originZ + depth),
            Point(x: originX, z: originZ + depth)
        ]
        if random.chance(0.35) {
            let notchX = random.uniform(1.5, 3)
            let notchZ = random.uniform(1.5, 2.5)
            corners = [
                Point(x: originX, z: originZ),
                Point(x: originX + width, z: originZ),
                Point(x: originX + width, z: originZ + depth - notchZ),
                Point(x: originX + width - notchX, z: originZ + depth - notchZ),
                Point(x: originX + width - notchX, z: originZ + depth),
                Point(x: originX, z: originZ + depth)
            ]
        }
        return corners.map { snapped($0, snap) }
    }

    private static func boundingBox(_ outline: [Point]) -> Box {
        Box(
            minX: outline.map(\.x).min() ?? 0,
            maxX: outline.map(\.x).max() ?? 0,
            minZ: outline.map(\.z).min() ?? 0,
            maxZ: outline.map(\.z).max() ?? 0
        )
    }

    private static func placeDraft(
        _ random: inout RoomClearanceRouteRandom,
        snap: Bool,
        outline: [Point],
        box: Box,
        placed: [Draft]
    ) -> Draft? {
        for _ in 0..<60 {
            let center = snapped(
                Point(x: random.uniform(box.minX, box.maxX), z: random.uniform(box.minZ, box.maxZ)),
                snap
            )
            let draft = randomDraft(&random, center: center, snap: snap)
            guard isPlaceable(draft, outline: outline, placed: placed) else {
                continue
            }
            return draft
        }
        return nil
    }

    /// True when the draft lies in the room with the wall clearance and keeps its separation from the placed drafts.
    /// The bounding circle of the draft must lie inside the room margin, so every point of the draft does.
    private static func isPlaceable(_ draft: Draft, outline: [Point], placed: [Draft]) -> Bool {
        RoomClearanceObstacles.isInsideOrOn(draft.center, ring: outline)
            && distanceToBoundary(draft.center, outline) >= draft.radius + roomMarginMeters
            && placed.allSatisfy { Geometry.distance(draft.center, $0.center) >= draft.radius + $0.radius + separationMeters }
    }

    /// Two round columns whose centers lie on one line parallel to an axis, with a free gap between their facing
    /// tangent points. A leg laid across the gap is collinear with the tangent chord, the closure-limit configuration.
    /// Returns the two columns and the gap endpoints, or nil when no pair fits this outline.
    private static func alignedPair(
        _ random: inout RoomClearanceRouteRandom,
        snap: Bool,
        outline: [Point],
        box: Box
    ) -> (drafts: [Draft], gap: (Point, Point))? {
        for _ in 0..<60 {
            let horizontal = random.chance(0.5)
            let alongRange = horizontal ? (box.minX, box.maxX) : (box.minZ, box.maxZ)
            let acrossRange = horizontal ? (box.minZ, box.maxZ) : (box.minX, box.maxX)
            func point(along: Double, across: Double) -> Point {
                horizontal ? Point(x: along, z: across) : Point(x: across, z: along)
            }
            let line = snapMeters(random.uniform(acrossRange.0, acrossRange.1), snap)
            let start = snapMeters(random.uniform(alongRange.0, alongRange.1), snap)
            let diameterA = snapMeters(random.uniform(0.3, 0.9), snap)
            let diameterB = snapMeters(random.uniform(0.3, 0.9), snap)
            let gapMeters = snapMeters(random.uniform(0.3, 1.2), snap)
            let first = Draft.round(center: point(along: start, across: line), diameter: diameterA)
            let second = Draft.round(
                center: point(along: start + diameterA / 2 + gapMeters + diameterB / 2, across: line),
                diameter: diameterB
            )
            guard isPlaceable(first, outline: outline, placed: []),
                  isPlaceable(second, outline: outline, placed: [first])
            else {
                continue
            }
            let gapStart = point(along: start + diameterA / 2, across: line)
            let gapEnd = point(along: start + diameterA / 2 + gapMeters, across: line)
            return ([first, second], (gapStart, gapEnd))
        }
        return nil
    }

    private static func randomDraft(_ random: inout RoomClearanceRouteRandom, center: Point, snap: Bool) -> Draft {
        switch random.index(below: 4) {
        case 0:
            return .hole(triangleCorners(&random, center: center, snap: snap))
        case 1:
            return .hole(rectangleCorners(&random, center: center, snap: snap))
        case 2:
            return .round(center: center, diameter: snapMeters(random.uniform(0.25, 0.9), snap))
        default:
            return .rectangular(
                center: center,
                width: snapMeters(random.uniform(0.3, 0.8), snap),
                depth: snapMeters(random.uniform(0.3, 0.8), snap)
            )
        }
    }

    private static func triangleCorners(_ random: inout RoomClearanceRouteRandom, center: Point, snap: Bool) -> [Point] {
        let radius = random.uniform(0.2, 0.7)
        var angles: [Double] = []
        for _ in 0..<3 {
            angles.append(random.uniform(0, 2 * Double.pi))
        }
        angles.sort()
        var corners: [Point] = []
        for angle in angles {
            let reach = radius * random.uniform(0.5, 1)
            corners.append(snapped(
                Point(x: center.x + reach * cos(angle), z: center.z + reach * sin(angle)),
                snap
            ))
        }
        return counterclockwise(corners)
    }

    private static func rectangleCorners(_ random: inout RoomClearanceRouteRandom, center: Point, snap: Bool) -> [Point] {
        let theta = random.uniform(0, Double.pi)
        let halfWidth = random.uniform(0.08, 0.35)
        let halfDepth = random.uniform(0.08, 0.35)
        let local = [
            Point(x: -halfWidth, z: -halfDepth),
            Point(x: halfWidth, z: -halfDepth),
            Point(x: halfWidth, z: halfDepth),
            Point(x: -halfWidth, z: halfDepth)
        ]
        return local.map { offset -> Point in
            snapped(
                Point(
                    x: center.x + offset.x * cos(theta) - offset.z * sin(theta),
                    z: center.z + offset.x * sin(theta) + offset.z * cos(theta)
                ),
                snap
            )
        }
    }

    /// Reverses the corners when their shoelace area is negative, so the polygon is counterclockwise.
    private static func counterclockwise(_ corners: [Point]) -> [Point] {
        let doubleArea = Geometry.edges(of: corners).reduce(0) { total, edge in
            total + Geometry.cross(edge.0, edge.1)
        }
        return doubleArea >= 0 ? corners : Array(corners.reversed())
    }

    // MARK: Routes

    private static func route(
        _ random: inout RoomClearanceRouteRandom,
        snap: Bool,
        outline: [Point],
        box: Box,
        drafts: [Draft],
        gap: (Point, Point)?
    ) -> [Point]? {
        let waypointCount = 2 + random.index(below: 3)
        for _ in 0..<200 {
            var points: [Point] = []
            // A leg across the aligned pair's gap is collinear with the tangent chord, the closure-limit configuration.
            if let gap, random.chance(0.8) {
                let first = pointOnGap(gap, random.uniform(0.2, 0.8))
                let second = pointOnGap(gap, random.uniform(0.2, 0.8))
                guard isFreeWaypoint(first, outline: outline, drafts: drafts),
                      isFreeWaypoint(second, outline: outline, drafts: drafts),
                      Geometry.distance(first, second) > 0.01
                else {
                    continue
                }
                points = [first, second]
            }
            while points.count < waypointCount {
                let proposal = proposeWaypoint(&random, snap: snap, box: box, previous: points)
                guard isFreeWaypoint(proposal, outline: outline, drafts: drafts),
                      points.last.map({ Geometry.distance($0, proposal) > 0.01 }) ?? true
                else {
                    break
                }
                points.append(proposal)
            }
            if points.count == waypointCount,
               zip(points, points.dropFirst()).allSatisfy({ isFreeLeg($0.0, $0.1, outline: outline, drafts: drafts) }) {
                return points
            }
        }
        return nil
    }

    /// Either a random point in the room's box, or a point continuing or reversing the previous leg. The second kind
    /// creates collinear legs, the configuration behind aligned obstructions and closure limits.
    private static func proposeWaypoint(
        _ random: inout RoomClearanceRouteRandom,
        snap: Bool,
        box: Box,
        previous: [Point]
    ) -> Point {
        if previous.count >= 2, random.chance(0.15) {
            let last = previous[previous.count - 1]
            let direction = Geometry.subtract(last, previous[previous.count - 2])
            let factor = random.chance(0.5) ? random.uniform(0.3, 1.2) : random.uniform(-1.2, -0.3)
            return snapped(Geometry.add(last, Geometry.scale(direction, factor)), snap)
        }
        return snapped(Point(x: random.uniform(box.minX, box.maxX), z: random.uniform(box.minZ, box.maxZ)), snap)
    }

    /// The point the given fraction of the way from the first gap endpoint to the second.
    private static func pointOnGap(_ gap: (Point, Point), _ fraction: Double) -> Point {
        Geometry.add(gap.0, Geometry.scale(Geometry.subtract(gap.1, gap.0), fraction))
    }

    private static func isFreeWaypoint(_ point: Point, outline: [Point], drafts: [Draft]) -> Bool {
        guard RoomClearanceObstacles.isInsideOrOn(point, ring: outline),
              distanceToBoundary(point, outline) >= roomMarginMeters
        else {
            return false
        }
        return drafts.allSatisfy { !$0.contains(point) && $0.distance(to: point) >= obstacleMarginMeters }
    }

    private static func isFreeLeg(_ start: Point, _ end: Point, outline: [Point], drafts: [Draft]) -> Bool {
        let span = Geometry.subtract(end, start)
        return (1...legSamples).allSatisfy { sample in
            let fraction = Double(sample) / Double(legSamples + 1)
            let point = Geometry.add(start, Geometry.scale(span, fraction))
            return RoomClearanceObstacles.isInsideOrOn(point, ring: outline)
                && distanceToBoundary(point, outline) >= roomMarginMeters
                && !drafts.contains { $0.contains(point) }
        }
    }

    private static func distanceToBoundary(_ point: Point, _ ring: [Point]) -> Double {
        Geometry.edges(of: ring)
            .map { edge in Geometry.distance(point, Geometry.closestPointOnSegment(point, edge.0, edge.1)) }
            .min() ?? 0
    }

    // MARK: Units

    /// Rounds a meter value to the nearest 1/8 inch when `snap` is set, then converts it back through the exact
    /// canonical factor. Otherwise the value is unchanged.
    private static func snapMeters(_ meters: Double, _ snap: Bool) -> Double {
        guard snap else {
            return meters
        }
        let inches = (meters / RoomArchitecturalUnits.metersPerInch * 8).rounded() / 8
        return (try? RoomArchitecturalUnits.meters(fromInches: inches)) ?? meters
    }

    private static func snapped(_ point: Point, _ snap: Bool) -> Point {
        Point(x: snapMeters(point.x, snap), z: snapMeters(point.z, snap))
    }
}
