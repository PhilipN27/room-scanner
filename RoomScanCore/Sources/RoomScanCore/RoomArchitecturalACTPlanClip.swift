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
/// Each exact-positive clipped triangle component is realized by `RoomArchitecturalACTExactHull` as the exact convex
/// hull of the representable points inside the intersection of the rectangle with exact contour half-planes and
/// crossing-table-realized interior half-planes. Positive-area hulls stay strictly inward with zero outside-contour
/// overreach and zero authored coverage loss. When exact clipped area is positive but the representable interior hull
/// has zero area (collinear representable interior points), realization retains at least two collinear endpoints and
/// adds only the deterministic lexicographically selected cell-interior point one representable step outward, failing
/// closed when fewer than two collinear endpoints or no valid cell-interior point exists.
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
            guard let intersection = try realizeTriangle(triangle, in: rectangle, crossings: crossings, name: name) else {
                continue
            }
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

    /// Exact representable-hull realization of `triangle ∩ rectangle`. Returns nil when exact clipped area is zero.
    private static func realizeTriangle(
        _ triangle: [Point],
        in rectangle: Rectangle,
        crossings: RoomArchitecturalACTCrossingTable,
        name: String
    ) throws -> [Point]? {
        // Fast path 1: triangle lies completely inside the closed rectangle.
        if triangle.allSatisfy({
            $0.x >= rectangle.minX && $0.x <= rectangle.maxX &&
            $0.z >= rectangle.minZ && $0.z <= rectangle.maxZ
        }) {
            return exactSign(triangle) > 0 ? triangle : nil
        }

        // Fast path 2: separating edge or closed rectangle completely inside triangle.
        let corners = [
            Point(x: rectangle.minX, z: rectangle.minZ),
            Point(x: rectangle.maxX, z: rectangle.minZ),
            Point(x: rectangle.maxX, z: rectangle.maxZ),
            Point(x: rectangle.minX, z: rectangle.maxZ)
        ]
        var allCornersInside = true
        for index in triangle.indices {
            let start = triangle[index]
            let end = triangle[(index + 1) % triangle.count]
            var anyPositive = false
            var anyNegative = false
            for corner in corners {
                let side = orientation(start, end, corner)
                if side > 0 { anyPositive = true }
                if side < 0 { anyNegative = true }
            }
            if !anyPositive {
                return nil
            }
            if anyNegative {
                allCornersInside = false
            }
        }
        if allCornersInside {
            return corners
        }

        // Exact rational test for positive intersection area.
        let triangleHalfPlanes = triangle.indices.map { index in
            RoomArchitecturalACTExactHull.HalfPlane(
                start: triangle[index],
                end: triangle[(index + 1) % triangle.count]
            )
        }
        let exactTriangleClip = RoomArchitecturalACTExactHull.exactClipHalfPlanes(
            rectangle: rectangle,
            halfPlanes: triangleHalfPlanes
        )
        guard RoomArchitecturalACTExactHull.exactDoubledArea(exactTriangleClip).sign > 0 else {
            return nil
        }

        // Build component half-planes: exact contour edges + crossing-table-realized interior edges.
        var halfPlanes: [RoomArchitecturalACTExactHull.HalfPlane] = []
        var interiorHalfPlanes: [RoomArchitecturalACTExactHull.HalfPlane] = []
        var interiorChanged = false
        for index in triangle.indices {
            let start = triangle[index]
            let end = triangle[(index + 1) % triangle.count]
            if crossings.contourEdge(start, end) != nil {
                halfPlanes.append(RoomArchitecturalACTExactHull.HalfPlane(start: start, end: end))
            } else {
                let realized = try realizedInteriorHalfPlane(
                    from: start,
                    to: end,
                    in: rectangle,
                    crossings: crossings
                )
                if realized.start != start || realized.end != end {
                    interiorChanged = true
                }
                halfPlanes.append(realized)
                interiorHalfPlanes.append(realized)
            }
        }

        let exactA: [RoomArchitecturalACTExactHull.RationalPoint]
        if interiorChanged {
            exactA = RoomArchitecturalACTExactHull.exactClipHalfPlanes(
                rectangle: rectangle,
                halfPlanes: halfPlanes
            )
            guard RoomArchitecturalACTExactHull.exactDoubledArea(exactA).sign > 0 else {
                return nil
            }
        } else {
            exactA = exactTriangleClip
        }

        let hull = RoomArchitecturalACTExactHull.exactRepresentableHull(of: exactA)
        if hull.count >= 3, exactSign(hull) > 0 {
            return hull
        }
        return try RoomArchitecturalACTExactHull.zeroHullRealization(
            rectangle: rectangle,
            hull: hull,
            interiorEdges: interiorHalfPlanes,
            exactPolygon: exactA,
            name: name
        )
    }

    /// Realizes a shared interior edge `start -> end` clipped to `rectangle` using canonical endpoint order and
    /// `crossings`, so the two triangles sharing the edge receive bit-identical reversed half-planes.
    private static func realizedInteriorHalfPlane(
        from start: Point,
        to end: Point,
        in rectangle: Rectangle,
        crossings: RoomArchitecturalACTCrossingTable
    ) throws -> RoomArchitecturalACTExactHull.HalfPlane {
        typealias Rational = RoomACTExactRational
        let forward = (start.x, start.z) <= (end.x, end.z)
        let first = forward ? start : end
        let second = forward ? end : start

        let x0 = Rational(double: first.x)
        let z0 = Rational(double: first.z)
        let dx = Rational(double: second.x) - x0
        let dz = Rational(double: second.z) - z0
        let minXR = Rational(double: rectangle.minX)
        let maxXR = Rational(double: rectangle.maxX)
        let minZR = Rational(double: rectangle.minZ)
        let maxZR = Rational(double: rectangle.maxZ)

        var tLo = Rational.zero
        var tHi = Rational.one
        func clipAxis(_ p0: Rational, _ delta: Rational, _ lo: Rational, _ hi: Rational) -> Bool {
            if delta.isZero {
                return p0 >= lo && p0 <= hi
            }
            let t1 = (lo - p0) / delta
            let t2 = (hi - p0) / delta
            let enter = delta.sign > 0 ? t1 : t2
            let exit = delta.sign > 0 ? t2 : t1
            if enter > tLo { tLo = enter }
            if exit < tHi { tHi = exit }
            return tLo <= tHi
        }

        guard clipAxis(x0, dx, minXR, maxXR), clipAxis(z0, dz, minZR, maxZR), tLo < tHi else {
            return RoomArchitecturalACTExactHull.HalfPlane(start: start, end: end)
        }

        func realizedPoint(at t: Rational) throws -> Point {
            if t == .zero { return first }
            if t == .one { return second }
            let px = x0 + t * dx
            let pz = z0 + t * dz
            let xSide: Double? = px == minXR ? rectangle.minX : (px == maxXR ? rectangle.maxX : nil)
            let zSide: Double? = pz == minZR ? rectangle.minZ : (pz == maxZR ? rectangle.maxZ : nil)
            if let xBound = xSide, let zBound = zSide {
                return Point(x: xBound, z: zBound)
            }
            if let xBound = xSide {
                let along = try crossings.along(first, second, vertical: true, value: xBound)
                return Point(x: xBound, z: along)
            }
            if let zBound = zSide {
                let along = try crossings.along(first, second, vertical: false, value: zBound)
                return Point(x: along, z: zBound)
            }
            preconditionFailure("clipped interior segment endpoint must lie on a rectangle side")
        }

        let pLo = try realizedPoint(at: tLo)
        let pHi = try realizedPoint(at: tHi)
        guard pLo != pHi else {
            return RoomArchitecturalACTExactHull.HalfPlane(start: start, end: end)
        }
        return forward
            ? RoomArchitecturalACTExactHull.HalfPlane(start: pLo, end: pHi)
            : RoomArchitecturalACTExactHull.HalfPlane(start: pHi, end: pLo)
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
