import Foundation

/// Clips axis-aligned rectangles against a footprint region into closed plan pieces.
///
/// The region arrives triangulated, so each triangle clipped to a rectangle is convex. The exact sign of a clipped
/// intersection's doubled area decides whether it survives, and that sign is read from the clip before any vertex is
/// identified, so a positive intersection keeps its polygon however small it is. Each crossing with a rectangle side
/// is realized by a `RoomArchitecturalACTCrossingTable`. Tiles and tee members each have their own table, and every
/// rectangle of one family shares that table. The table keeps each realized crossing in the exact order of the fixed
/// positions on its line, so a crossing keeps the exact side of every rectangle bound. It coincides with a fixed
/// position only when its edge passes exactly through it, or when one ulp separates its neighbors. Two cells, or two
/// triangles, that reach the same crossing read the same doubles. Vertices merge only when their coordinates are
/// identical, so no tolerance decides a merge.
/// A crossing of a contour edge lies on the footprint's side of that edge, so the chord from it can pass inside the
/// edge and leave representable footprint points uncovered next to the side line. Each such chord is replaced by a
/// chain of representable points. Next to the crossing, the chain passes through the representable point of each
/// column, one double at a time, that lies on the footprint's side nearest the edge. So within that window a
/// representable point is covered exactly when it is inside the footprint. Past the window the chain steps to the
/// nearest representable point outside the edge, so every representable footprint point there stays covered. A
/// chord whose span holds only a few columns is replaced by the exact convex chain of those points. Chain points stay
/// strictly inside the other edges of the clipped polygon, so a piece never reaches into another piece or rectangle.
/// Polygons that share a clipped edge form one piece. Edges shared by two polygons of a piece cancel in pairs, which
/// leaves the boundary of their union. That boundary splits into simple loops at repeated vertices. Counterclockwise
/// loops bound the piece from outside, and clockwise loops are holes.
///
/// A hole that touches the outer loop at a vertex pinches the piece there, and no closed solid can meet itself at a
/// vertex. Such a piece splits along the horizontal line through the pinch vertex, which turns the hole into a notch
/// on each side. Each edge that line crosses is read from its lexicographically smaller endpoint and rounded to the
/// nearest double, so polygons on both sides of the line share the same crossing. The line is not a rectangle side, so
/// these crossings are not realized in a crossing table. Each resulting solid triangulates its polygons, so its caps
/// are exact.
enum RoomArchitecturalACTPlanClip {
    typealias Point = RoomArchitecturalPlanPoint

    /// A plan region inside one rectangle. Its solids and rings index `points`, which the piece owns.
    struct Piece {
        let points: [Point]
        /// Closed, manifold sub-regions that cover the piece exactly, with no overlap between them.
        let solids: [Solid]
        /// The boundary loops of the piece before any split, counterclockwise outer loops and clockwise holes. Tee
        /// runs follow these loops, so a split adds no tee.
        let rings: [[Point]]
    }

    /// One closed sub-region of a piece. `triangles` are counterclockwise and cover the sub-region without overlap.
    struct Solid {
        let triangles: [[Int]]
        let loops: [Loop]
    }

    /// One boundary loop of a solid, as indices into the piece's points. A hole is clockwise.
    struct Loop {
        let indices: [Int]
        let isHole: Bool
    }

    struct Rectangle {
        let minX: Double
        let maxX: Double
        let minZ: Double
        let maxZ: Double
    }

    /// Splits allowed while separating pinched pieces. A pinch that survives this many splits is rejected.
    private static let maximumSplitDepth = 4

    /// Pieces of `rectangle` that lie inside the region described by `triangles`, each a counterclockwise triangle.
    /// Triangles that only touch the rectangle contribute nothing, and neither does a polygon of zero exact area.
    /// `crossings` must come from the same triangles and from a rectangle list that includes `rectangle`.
    static func pieces(
        in rectangle: Rectangle,
        triangles: [[Point]],
        crossings: RoomArchitecturalACTCrossingTable,
        name: String
    ) throws -> [Piece] {
        var vertices = VertexTable()
        var polygons: [[Int]] = []
        for triangle in triangles where overlaps(triangle, rectangle) {
            // The sign comes from the clipped intersection as the clip produced it. Identity follows, and it merges
            // only identical coordinates, so no later step can collapse a positive polygon.
            let clipped = try clip(triangle, to: rectangle, crossings)
            guard exactSign(clipped.map(\.point)) > 0 else {
                continue
            }
            let intersection = covering(clipped, in: rectangle, crossings)
            var ids: [Int] = []
            for point in intersection {
                let id = vertices.index(for: point)
                if ids.last != id {
                    ids.append(id)
                }
            }
            if ids.count > 1, ids.first == ids.last {
                ids.removeLast()
            }
            polygons.append(ids)
        }

        var pieces: [Piece] = []
        for group in groups(of: polygons) {
            let rings = boundaryLoops(of: group, points: vertices.points).map { loop in
                loop.indices.map { vertices.points[$0] }
            }
            let groupSolids = try solids(for: group, name: name, vertices: &vertices, depth: 0)
            pieces.append(Piece(points: vertices.points, solids: groupSolids, rings: rings))
        }
        return pieces
    }

    // MARK: Solids

    /// Solids for a set of polygons. Each edge-connected group becomes one solid unless its boundary pinches, in which
    /// case the set splits at the pinch vertex's height and each half is solved again.
    private static func solids(
        for polygons: [[Int]],
        name: String,
        vertices: inout VertexTable,
        depth: Int
    ) throws -> [Solid] {
        var result: [Solid] = []
        for group in groups(of: polygons) {
            let loops = boundaryLoops(of: group, points: vertices.points)
            guard let pinch = pinchVertex(in: loops) else {
                result.append(try solid(group, loops: loops, name: name, vertices: &vertices))
                continue
            }
            guard depth < maximumSplitDepth else {
                throw RoomNeutralMeshError.invalidMesh(name: name, reason: "clipped region pinches at a vertex that no split separates")
            }
            let height = vertices.points[pinch].z
            let halves = split(group, atHeight: height, vertices: &vertices)
            result += try solids(for: halves.upper, name: name, vertices: &vertices, depth: depth + 1)
            result += try solids(for: halves.lower, name: name, vertices: &vertices, depth: depth + 1)
        }
        return result
    }

    /// A solid whose caps triangulate each polygon with positive exact area. A fan from the polygon's average point
    /// gives every polygon edge one triangle. A polygon too thin to hold that point is cut by ears over its own
    /// vertices, so a positive polygon is not rejected for its shape.
    private static func solid(
        _ polygons: [[Int]],
        loops: [Loop],
        name: String,
        vertices: inout VertexTable
    ) throws -> Solid {
        var triangles: [[Int]] = []
        for ids in polygons {
            if let fan = fanTriangles(ids, vertices: &vertices) {
                triangles += fan
            } else if let ears = earTriangles(ids, points: vertices.points) {
                triangles += ears
            } else {
                throw RoomNeutralMeshError.invalidMesh(name: name, reason: "clipped polygon has no positive triangulation")
            }
        }
        return Solid(triangles: triangles, loops: loops)
    }

    /// Fan triangles from the average of a polygon's corners, one per polygon edge. Returns nil when the average is not
    /// strictly inside every edge's triangle. The average becomes a new point that no other point merges with.
    private static func fanTriangles(_ ids: [Int], vertices: inout VertexTable) -> [[Int]]? {
        let corners = ids.map { vertices.points[$0] }
        let center = average(corners)
        for position in ids.indices {
            let from = corners[position]
            let to = corners[(position + 1) % ids.count]
            guard exactSign([center, from, to]) > 0 else {
                return nil
            }
        }
        let apex = vertices.append(center)
        return ids.indices.map { position in
            [apex, ids[position], ids[(position + 1) % ids.count]]
        }
    }

    /// Ear triangles over a polygon's own vertices, each with positive exact area. Each cut removes one corner, and the
    /// cut triangle covers the two polygon edges at that corner. Returns nil when no corner is an ear.
    private static func earTriangles(_ ids: [Int], points: [Point]) -> [[Int]]? {
        var remaining = ids
        var triangles: [[Int]] = []
        while remaining.count > 3 {
            guard let position = remaining.indices.first(where: { isEar(at: $0, in: remaining, points: points) }) else {
                return nil
            }
            let count = remaining.count
            triangles.append([
                remaining[(position + count - 1) % count],
                remaining[position],
                remaining[(position + 1) % count]
            ])
            remaining.remove(at: position)
        }
        guard exactSign(remaining.map { points[$0] }) > 0 else {
            return nil
        }
        return triangles + [remaining]
    }

    /// Whether the corner at `position` is an ear. Its triangle must have positive exact area, and no other vertex may
    /// lie in it or on the diagonal it cuts. Vertices on the two polygon edges at that corner are allowed.
    private static func isEar(at position: Int, in ring: [Int], points: [Point]) -> Bool {
        let count = ring.count
        let a = points[ring[(position + count - 1) % count]]
        let b = points[ring[position]]
        let c = points[ring[(position + 1) % count]]
        guard exactSign([a, b, c]) > 0 else {
            return false
        }
        return ring.allSatisfy { vertex in
            let p = points[vertex]
            let ab = orientation(a, b, p)
            let bc = orientation(b, c, p)
            let ca = orientation(c, a, p)
            return !(ab >= 0 && bc >= 0 && ca >= 0 && ab != 0 && bc != 0)
        }
    }

    private static func orientation(_ a: Point, _ b: Point, _ c: Point) -> Int {
        RoomClearanceExactPredicates.orientation(
            RoomClearanceExactPoint(a),
            RoomClearanceExactPoint(b),
            RoomClearanceExactPoint(c)
        )
    }

    /// The first vertex that two loops of one group share, or nil when every vertex belongs to one loop.
    private static func pinchVertex(in loops: [Loop]) -> Int? {
        var owners: [Int: Int] = [:]
        for (number, loop) in loops.enumerated() {
            for vertex in loop.indices {
                if let owner = owners[vertex], owner != number {
                    return vertex
                }
                owners[vertex] = number
            }
        }
        return nil
    }

    /// Splits polygons at the horizontal line `height`. Polygons that straddle the line are clipped into two parts,
    /// and each part keeps only its positive exact area.
    private static func split(
        _ polygons: [[Int]],
        atHeight height: Double,
        vertices: inout VertexTable
    ) -> (upper: [[Int]], lower: [[Int]]) {
        var upper: [[Int]] = []
        var lower: [[Int]] = []
        for ids in polygons {
            let offsets = ids.map { vertices.points[$0].z - height }
            if offsets.allSatisfy({ $0 >= 0 }) {
                upper.append(ids)
            } else if offsets.allSatisfy({ $0 <= 0 }) {
                lower.append(ids)
            } else {
                upper.append(clipped(ids, atHeight: height, keepAbove: true, vertices: &vertices))
                lower.append(clipped(ids, atHeight: height, keepAbove: false, vertices: &vertices))
            }
        }
        let points = vertices.points
        return (
            upper.filter { isPositive($0, points: points) },
            lower.filter { isPositive($0, points: points) }
        )
    }

    /// The part of a polygon on one side of the horizontal line `height`. Crossing points lie exactly on that line.
    private static func clipped(
        _ ids: [Int],
        atHeight height: Double,
        keepAbove: Bool,
        vertices: inout VertexTable
    ) -> [Int] {
        func side(_ point: Point) -> Double {
            keepAbove ? point.z - height : height - point.z
        }
        var output: [Int] = []
        var previous = ids[ids.count - 1]
        var previousSide = side(vertices.points[previous])
        for current in ids {
            let currentSide = side(vertices.points[current])
            if currentSide >= 0 {
                // A vertex on the line is its own crossing, so only a strict sign change adds one.
                if previousSide < 0, currentSide > 0 {
                    output.append(splitCrossing(previous, current, height, &vertices))
                }
                output.append(current)
            } else if previousSide > 0 {
                output.append(splitCrossing(previous, current, height, &vertices))
            }
            previous = current
            previousSide = currentSide
        }
        return withoutRepeats(output)
    }

    /// The crossing of a stored edge with the horizontal line `height`. The edge is read from its lexicographically
    /// smaller endpoint and rounded to the nearest double, so both halves of a split receive identical doubles along the
    /// cut.
    private static func splitCrossing(_ a: Int, _ b: Int, _ height: Double, _ vertices: inout VertexTable) -> Int {
        let pointA = vertices.points[a]
        let pointB = vertices.points[b]
        let aFirst = (pointA.x, pointA.z) <= (pointB.x, pointB.z)
        let first = aFirst ? pointA : pointB
        let second = aFirst ? pointB : pointA
        return vertices.index(for: lineCrossing(first, second, vertical: false, value: height))
    }

    /// Drops each index that repeats its predecessor, including the wrap from the last index to the first.
    private static func withoutRepeats(_ ids: [Int]) -> [Int] {
        var result: [Int] = []
        for id in ids where result.last != id {
            result.append(id)
        }
        if result.count > 1, result.first == result.last {
            result.removeLast()
        }
        return result
    }

    /// Polygons grouped by shared clipped edges. Two polygons in one group traverse a shared edge in opposite
    /// directions.
    private static func groups(of polygons: [[Int]]) -> [[[Int]]] {
        var parent = Array(polygons.indices)
        var owner: [DirectedEdge: Int] = [:]
        for (index, ids) in polygons.enumerated() {
            for position in ids.indices {
                let edge = DirectedEdge(from: ids[position], to: ids[(position + 1) % ids.count])
                if let other = owner[DirectedEdge(from: edge.to, to: edge.from)] {
                    union(index, other, in: &parent)
                }
                owner[edge] = index
            }
        }
        var members: [Int: [[Int]]] = [:]
        var roots: [Int] = []
        for index in polygons.indices {
            let root = find(index, in: &parent)
            if members[root] == nil {
                roots.append(root)
            }
            members[root, default: []].append(polygons[index])
        }
        return roots.map { members[$0] ?? [] }
    }

    /// The boundary loops of a group, from the edges that only one of its polygons traverses.
    private static func boundaryLoops(of polygons: [[Int]], points: [Point]) -> [Loop] {
        var edges: [DirectedEdge] = []
        for ids in polygons {
            for position in ids.indices {
                edges.append(DirectedEdge(from: ids[position], to: ids[(position + 1) % ids.count]))
            }
        }
        return simpleCycles(unshared(edges), vertexCount: points.count).map { cycle in
            let indices = cycle.map(\.from)
            return Loop(indices: indices, isHole: exactSign(indices.map { points[$0] }) < 0)
        }
    }

    // MARK: Boundary

    private struct DirectedEdge: Hashable {
        let from: Int
        let to: Int
    }

    /// Removes each edge that another clipped polygon traverses in reverse. What remains bounds the union.
    private static func unshared(_ edges: [DirectedEdge]) -> [DirectedEdge] {
        var pending: [DirectedEdge: [Int]] = [:]
        var cancelled = [Bool](repeating: false, count: edges.count)
        for (index, edge) in edges.enumerated() {
            let reverse = DirectedEdge(from: edge.to, to: edge.from)
            if let partner = pending[reverse]?.popLast() {
                cancelled[index] = true
                cancelled[partner] = true
                if pending[reverse]?.isEmpty == true {
                    pending[reverse] = nil
                }
            } else {
                pending[edge, default: []].append(index)
            }
        }
        return edges.indices.compactMap { cancelled[$0] ? nil : edges[$0] }
    }

    /// Splits the boundary into simple cycles. Each closed walk is traced greedily from an unused edge, which
    /// ends only where it started because the boundary balances at every vertex. Repeated vertices then split
    /// the walk, so a pinch point yields separate loops instead of a figure eight.
    private static func simpleCycles(_ edges: [DirectedEdge], vertexCount: Int) -> [[DirectedEdge]] {
        var outgoing = [[Int]](repeating: [], count: vertexCount)
        for (index, edge) in edges.enumerated() {
            outgoing[edge.from].append(index)
        }
        var cursor = [Int](repeating: 0, count: vertexCount)
        var used = [Bool](repeating: false, count: edges.count)
        var cycles: [[DirectedEdge]] = []
        for start in edges.indices where !used[start] {
            let origin = edges[start].from
            var trail: [DirectedEdge] = []
            var current = origin
            while true {
                var next: Int?
                while next == nil, cursor[current] < outgoing[current].count {
                    let candidate = outgoing[current][cursor[current]]
                    cursor[current] += 1
                    if !used[candidate] {
                        next = candidate
                    }
                }
                guard let index = next else {
                    break
                }
                used[index] = true
                trail.append(edges[index])
                current = edges[index].to
            }
            cycles += splitAtRepeats(trail, origin: origin)
        }
        return cycles
    }

    private static func splitAtRepeats(_ trail: [DirectedEdge], origin: Int) -> [[DirectedEdge]] {
        var cycles: [[DirectedEdge]] = []
        var vertices = [origin]
        var position = [origin: 0]
        var stack: [DirectedEdge] = []
        for edge in trail {
            stack.append(edge)
            if let at = position[edge.to] {
                cycles.append(Array(stack[at...]))
                for vertex in vertices[(at + 1)...] {
                    position[vertex] = nil
                }
                vertices.removeSubrange((at + 1)...)
                stack.removeSubrange(at...)
            } else {
                vertices.append(edge.to)
                position[edge.to] = vertices.count - 1
            }
        }
        return cycles
    }

    // MARK: Clipping

    private static func overlaps(_ triangle: [Point], _ rectangle: Rectangle) -> Bool {
        let xs = triangle.map(\.x)
        let zs = triangle.map(\.z)
        return (xs.min() ?? 0) < rectangle.maxX && (xs.max() ?? 0) > rectangle.minX
            && (zs.min() ?? 0) < rectangle.maxZ && (zs.max() ?? 0) > rectangle.minZ
    }

    /// One side of a rectangle, used as the boundary of one half-plane.
    private enum ClipSide: CaseIterable {
        case minX
        case maxX
        case minZ
        case maxZ

        var isVertical: Bool {
            switch self {
            case .minX, .maxX:
                return true
            case .minZ, .maxZ:
                return false
            }
        }
    }

    /// Where a clipped edge lies. A triangle edge keeps its endpoints in canonical order, so each crossing on it is
    /// computed from the same two doubles. A side edge lies along a rectangle side.
    private enum ClipOrigin {
        case segment(Point, Point)
        case side(ClipSide)
    }

    /// A clipped vertex, with the origin of the edge that leaves it.
    private struct ClipVertex {
        let point: Point
        let origin: ClipOrigin
    }

    /// The convex intersection of one triangle and one rectangle, as points in order. Each half-plane is one
    /// Sutherland-Hodgman pass, but a crossing comes from the origin of its edge rather than from the clipped copy of
    /// that edge, so an earlier pass never rounds a later crossing.
    private static func clip(
        _ triangle: [Point],
        to rectangle: Rectangle,
        _ crossings: RoomArchitecturalACTCrossingTable
    ) throws -> [ClipVertex] {
        var polygon = triangle.indices.map { index -> ClipVertex in
            let start = triangle[index]
            let end = triangle[(index + 1) % triangle.count]
            return ClipVertex(point: start, origin: canonicalSegment(start, end))
        }
        for side in ClipSide.allCases {
            polygon = try clipHalfPlane(polygon, to: side, rectangle, crossings)
        }
        return polygon
    }

    // MARK: Contour coverage

    /// Columns on each side of a contour crossing in which coverage matches the footprint exactly.
    static let exactCoverageColumns = 16

    /// The clipped polygon with each edge along a contour edge replaced by its covering chain.
    private static func covering(
        _ polygon: [ClipVertex],
        in rectangle: Rectangle,
        _ crossings: RoomArchitecturalACTCrossingTable
    ) -> [Point] {
        let points = polygon.map(\.point)
        var result: [Point] = []
        for index in polygon.indices {
            let start = points[index]
            let end = points[(index + 1) % points.count]
            result.append(start)
            guard start.x != end.x || start.z != end.z,
                  case let .segment(first, second) = polygon[index].origin,
                  let edge = crossings.contourEdge(first, second),
                  (end.x - start.x) * (edge.end.x - edge.start.x) + (end.z - start.z) * (edge.end.z - edge.start.z) > 0
            else {
                continue
            }
            let others = points.indices.compactMap { other -> (Point, Point)? in
                let from = points[other]
                let to = points[(other + 1) % points.count]
                return other == index || (from.x == to.x && from.z == to.z) ? nil : (from, to)
            }
            let chain = ContourChain(edge: edge, rectangle: rectangle, others: others)
            result += chain.points(from: start, to: end)
        }
        return result
    }

    /// The covering chain of one clipped edge along a contour edge, from one realized point to the next.
    private struct ContourChain {
        enum Axis: CaseIterable {
            case x
            case z
        }

        let edge: RoomArchitecturalACTCrossingTable.ContourEdge
        let rectangle: Rectangle
        /// The other edges of the clipped polygon. Chain points stay strictly on their inner side.
        let others: [(Point, Point)]

        /// The chain points strictly between `start` and `end`, in order.
        func points(from start: Point, to end: Point) -> [Point] {
            let startSide = orientation(edge.start, edge.end, start)
            let endSide = orientation(edge.start, edge.end, end)
            // A chord between points on or outside the edge already covers every footprint point beside it.
            guard startSide > 0 || endSide > 0 else {
                return []
            }
            let shortSpan = 2 * exactCoverageColumns + 2
            for axis in Axis.allCases where coordinate(edge.start, axis) != coordinate(edge.end, axis) {
                let from = coordinate(start, axis)
                let to = coordinate(end, axis)
                guard var values = Self.columns(from: from, to: to, limit: shortSpan) else {
                    continue
                }
                // An endpoint's own column counts unless it is a rectangle side, which the table already realizes.
                if !isBound(from, axis) {
                    values.insert(from, at: 0)
                }
                if !isBound(to, axis) {
                    values.append(to)
                }
                let candidates = values.map { inner(at: $0, axis) }.filter(admits)
                return Array(Self.hull([start] + candidates + [end]).dropFirst().dropLast())
            }
            let leading = startSide > 0 ? window(at: start, toward: end) : nil
            let trailing = endSide > 0 ? window(at: end, toward: start) : nil
            if let leading, let trailing, !ordered(leading, before: trailing, from: start, to: end) {
                let merged = leading.inner + trailing.inner.reversed()
                return Array(Self.hull([start] + merged + [end]).dropFirst().dropLast())
            }
            var chain: [Point] = []
            if let leading {
                chain += Self.hull([start] + leading.inner).dropFirst()
                chain += leading.outer.map { [$0] } ?? []
            }
            if let trailing {
                chain += trailing.outer.map { [$0] } ?? []
                chain += Self.hull(trailing.inner.reversed() + [end]).dropLast()
            }
            return chain
        }

        /// The inner points of the columns next to a crossing, and the outer point of the column after them. The
        /// columns run across the side line the crossing lies on.
        private func window(at point: Point, toward other: Point) -> (inner: [Point], outer: Point?)? {
            let axis: Axis = point.x == rectangle.minX || point.x == rectangle.maxX ? .x : .z
            let to = coordinate(other, axis)
            guard coordinate(edge.start, axis) != coordinate(edge.end, axis), coordinate(point, axis) != to else {
                return nil
            }
            var value = coordinate(point, axis)
            var inner: [Point] = []
            for _ in 0..<exactCoverageColumns {
                value = Self.step(value, toward: to)
                let candidate = self.inner(at: value, axis)
                guard value != to, admits(candidate) else {
                    return (inner, nil)
                }
                inner.append(candidate)
            }
            value = Self.step(value, toward: to)
            let outer = self.outer(at: value, axis)
            return (inner, value != to && admits(outer) ? outer : nil)
        }

        /// Whether the leading window ends before the trailing window starts along the clipped edge.
        private func ordered(
            _ leading: (inner: [Point], outer: Point?),
            before trailing: (inner: [Point], outer: Point?),
            from start: Point,
            to end: Point
        ) -> Bool {
            let dx = end.x - start.x
            let dz = end.z - start.z
            func along(_ point: Point) -> Double {
                (point.x - start.x) * dx + (point.z - start.z) * dz
            }
            guard let last = leading.outer ?? leading.inner.last, let first = trailing.outer ?? trailing.inner.last else {
                return true
            }
            return along(last) < along(first)
        }

        /// The representable point of column `value` on the footprint's side of the edge that lies nearest the edge,
        /// kept inside the rectangle.
        private func inner(at value: Double, _ axis: Axis) -> Point {
            let vertical = axis == .x
            let exact = RoomArchitecturalACTCrossingTable.quotient(edge.start, edge.end, vertical: vertical, value: value)
            let inward = RoomArchitecturalACTCrossingTable.inward(edge, vertical: vertical)
            let across = RoomArchitecturalACTCrossingTable.directedQuotient(exact.numerator, exact.denominator, toward: inward)
            return point(value, clamped(across, axis), axis)
        }

        /// The representable point of column `value` just past the edge, outside the footprint, kept inside the
        /// rectangle.
        private func outer(at value: Double, _ axis: Axis) -> Point {
            let inside = inner(at: value, axis)
            let across = axis == .x ? inside.z : inside.x
            let inward = RoomArchitecturalACTCrossingTable.inward(edge, vertical: axis == .x)
            return point(value, clamped(inward > 0 ? across.nextDown : across.nextUp, axis), axis)
        }

        private func admits(_ candidate: Point) -> Bool {
            others.allSatisfy { orientation($0.0, $0.1, candidate) > 0 }
        }

        private func point(_ value: Double, _ across: Double, _ axis: Axis) -> Point {
            axis == .x ? Point(x: value, z: across) : Point(x: across, z: value)
        }

        private func coordinate(_ point: Point, _ axis: Axis) -> Double {
            axis == .x ? point.x : point.z
        }

        private func isBound(_ value: Double, _ axis: Axis) -> Bool {
            axis == .x
                ? value == rectangle.minX || value == rectangle.maxX
                : value == rectangle.minZ || value == rectangle.maxZ
        }

        private func clamped(_ across: Double, _ axis: Axis) -> Double {
            axis == .x
                ? min(max(across, rectangle.minZ), rectangle.maxZ)
                : min(max(across, rectangle.minX), rectangle.maxX)
        }

        /// The doubles strictly between `from` and `to`, in order from `from`, or nil when there are more than
        /// `limit`.
        static func columns(from: Double, to: Double, limit: Int) -> [Double]? {
            var values: [Double] = []
            var value = step(from, toward: to)
            while value != to, from != to {
                guard values.count < limit else {
                    return nil
                }
                values.append(value)
                value = step(value, toward: to)
            }
            return values
        }

        static func step(_ value: Double, toward target: Double) -> Double {
            target > value ? value.nextUp : value.nextDown
        }

        /// The convex chain from the first point to the last with every point on its left. Each kept point turns left.
        static func hull(_ points: [Point]) -> [Point] {
            var chain: [Point] = []
            for point in points {
                while chain.count >= 2, orientation(chain[chain.count - 2], chain[chain.count - 1], point) <= 0 {
                    chain.removeLast()
                }
                chain.append(point)
            }
            return chain
        }
    }

    /// The origin of the segment from `start` to `end`, with its endpoints in lexicographic order.
    private static func canonicalSegment(_ start: Point, _ end: Point) -> ClipOrigin {
        (start.x, start.z) <= (end.x, end.z) ? .segment(start, end) : .segment(end, start)
    }

    /// One Sutherland-Hodgman pass. A vertex on the side's line stays as it is. It leaves the half-plane through its
    /// own edge, so the side edge that follows it runs along the line.
    private static func clipHalfPlane(
        _ polygon: [ClipVertex],
        to side: ClipSide,
        _ rectangle: Rectangle,
        _ crossings: RoomArchitecturalACTCrossingTable
    ) throws -> [ClipVertex] {
        var output: [ClipVertex] = []
        for index in polygon.indices {
            let start = polygon[index]
            let end = polygon[(index + 1) % polygon.count]
            let startOffset = offset(of: start.point, from: side, in: rectangle)
            let endOffset = offset(of: end.point, from: side, in: rectangle)
            if startOffset < 0 {
                if endOffset > 0 {
                    let point = try crossing(start.origin, side, rectangle, crossings)
                    output.append(ClipVertex(point: point, origin: start.origin))
                }
            } else if endOffset >= 0 {
                output.append(start)
            } else if startOffset > 0 {
                output.append(start)
                let point = try crossing(start.origin, side, rectangle, crossings)
                output.append(ClipVertex(point: point, origin: .side(side)))
            } else {
                output.append(ClipVertex(point: start.point, origin: .side(side)))
            }
        }
        return output
    }

    /// The distance of `point` inside `side`: positive inside, zero on the line, negative outside. Subtraction rounds
    /// to the sign of the exact difference, so the sign alone decides which side a point lies on.
    private static func offset(of point: Point, from side: ClipSide, in rectangle: Rectangle) -> Double {
        switch side {
        case .minX:
            return point.x - rectangle.minX
        case .maxX:
            return rectangle.maxX - point.x
        case .minZ:
            return point.z - rectangle.minZ
        case .maxZ:
            return rectangle.maxZ - point.z
        }
    }

    /// The point where a clipped edge crosses the line of `side`. A crossing on a triangle edge is the table's realized
    /// position on that edge's line. A rectangle corner is a fixed position of the table, so an edge through a corner
    /// realizes to that corner.
    private static func crossing(
        _ origin: ClipOrigin,
        _ side: ClipSide,
        _ rectangle: Rectangle,
        _ crossings: RoomArchitecturalACTCrossingTable
    ) throws -> Point {
        switch origin {
        case let .side(owner):
            return corner(owner, side, in: rectangle)
        case let .segment(first, second):
            let value = bound(side, in: rectangle)
            let along = try crossings.along(first, second, vertical: side.isVertical, value: value)
            return side.isVertical ? Point(x: value, z: along) : Point(x: along, z: value)
        }
    }

    /// The corner where two perpendicular sides meet.
    private static func corner(_ first: ClipSide, _ second: ClipSide, in rectangle: Rectangle) -> Point {
        let vertical = first.isVertical ? first : second
        let horizontal = first.isVertical ? second : first
        return Point(x: bound(vertical, in: rectangle), z: bound(horizontal, in: rectangle))
    }

    /// The coordinate of a rectangle side's line.
    private static func bound(_ side: ClipSide, in rectangle: Rectangle) -> Double {
        switch side {
        case .minX:
            return rectangle.minX
        case .maxX:
            return rectangle.maxX
        case .minZ:
            return rectangle.minZ
        case .maxZ:
            return rectangle.maxZ
        }
    }

    /// The point where the segment from `first` to `second` meets the line `x = value` when `vertical`, or `z = value`
    /// otherwise, with the coordinate along the line rounded to the nearest double. A split reads its stored edge from
    /// canonical endpoints, so both halves of a split receive the same doubles along the cut.
    private static func lineCrossing(_ first: Point, _ second: Point, vertical: Bool, value: Double) -> Point {
        let exact = RoomArchitecturalACTCrossingTable.quotient(first, second, vertical: vertical, value: value)
        let along = RoomArchitecturalACTCrossingTable.correctlyRoundedQuotient(exact.numerator, exact.denominator)
        return vertical ? Point(x: value, z: along) : Point(x: along, z: value)
    }

    // MARK: Polygons

    /// The sign of the exact doubled area of a ring: positive when counterclockwise, negative when clockwise.
    private static func exactSign(_ ring: [Point]) -> Int {
        RoomClearanceExactArithmetic.sign(RoomNeutralPolygonTriangulator.exactDoubledArea(ring))
    }

    private static func isPositive(_ ids: [Int], points: [Point]) -> Bool {
        ids.count >= 3 && exactSign(ids.map { points[$0] }) > 0
    }

    private static func average(_ points: [Point]) -> Point {
        let count = Double(points.count)
        return Point(
            x: points.reduce(0) { $0 + $1.x } / count,
            z: points.reduce(0) { $0 + $1.z } / count
        )
    }

    private static func find(_ index: Int, in parent: inout [Int]) -> Int {
        var current = index
        while parent[current] != current {
            parent[current] = parent[parent[current]]
            current = parent[current]
        }
        return current
    }

    private static func union(_ first: Int, _ second: Int, in parent: inout [Int]) {
        let a = find(first, in: &parent)
        let b = find(second, in: &parent)
        if a != b {
            parent[max(a, b)] = min(a, b)
        }
    }

    // MARK: Vertices

    /// The distinct points of one clip. Two points share an index only when their coordinates are the same doubles,
    /// with negative zero folded into zero, so a merge is an exact identity and no tolerance decides it.
    private struct VertexTable {
        private struct Key: Hashable {
            let x: UInt64
            let z: UInt64

            init(_ point: Point) {
                x = (point.x == 0 ? 0 : point.x).bitPattern
                z = (point.z == 0 ? 0 : point.z).bitPattern
            }
        }

        private(set) var points: [Point] = []
        private var indices: [Key: Int] = [:]

        mutating func index(for point: Point) -> Int {
            let key = Key(point)
            if let existing = indices[key] {
                return existing
            }
            points.append(point)
            indices[key] = points.count - 1
            return points.count - 1
        }

        /// Adds a point that is never merged with another, such as a fan center.
        mutating func append(_ point: Point) -> Int {
            points.append(point)
            return points.count - 1
        }
    }
}
