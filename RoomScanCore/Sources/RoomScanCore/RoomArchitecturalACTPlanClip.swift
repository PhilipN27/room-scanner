import Foundation

/// Clips axis-aligned rectangles against a footprint region into closed plan pieces.
///
/// The region arrives triangulated, so each triangle clipped to a rectangle is convex. A clipped triangle keeps its
/// exact positive area, however small, and becomes a polygon. Polygons that share a clipped edge form one piece.
/// Edges shared by two polygons of a piece cancel in pairs, which leaves the boundary of their union. That boundary
/// splits into simple loops at repeated vertices. Counterclockwise loops bound the piece from outside, and clockwise
/// loops are holes.
///
/// A hole that touches the outer loop at a vertex pinches the piece there, and no closed solid can meet itself at a
/// vertex. Such a piece splits along the horizontal line through the pinch vertex, which turns the hole into a notch
/// on each side. Each resulting solid is fanned from an interior point of each polygon, so its caps are exact.
/// Vertices within `coincidenceTolerance` merge, and a vertex that close to a rectangle side snaps onto that side,
/// so a full cell keeps its exact lattice corners.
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

    /// Vertices closer than this merge, and points this close to a rectangle side snap onto it, in meters.
    static let coincidenceTolerance = 1e-9
    /// Hash bucket width. It is larger than the tolerance, so a merge test needs only the neighboring buckets.
    private static let bucketSize = 1e-6
    /// Splits allowed while separating pinched pieces. A pinch that survives this many splits is rejected.
    private static let maximumSplitDepth = 4

    /// Pieces of `rectangle` that lie inside the region described by `triangles`, each a counterclockwise triangle.
    /// Triangles that only touch the rectangle contribute nothing, and neither does a polygon of zero exact area.
    static func pieces(in rectangle: Rectangle, triangles: [[Point]], name: String) throws -> [Piece] {
        var vertices = VertexTable(rectangle: rectangle)
        var polygons: [[Int]] = []
        for triangle in triangles where overlaps(triangle, rectangle) {
            var ids: [Int] = []
            for point in clip(triangle, to: rectangle) {
                let id = vertices.index(for: point)
                if ids.last != id {
                    ids.append(id)
                }
            }
            if ids.count > 1, ids.first == ids.last {
                ids.removeLast()
            }
            guard ids.count >= 3, exactSign(ids.map { vertices.points[$0] }) > 0 else {
                continue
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

    /// A solid fanned from an interior point of each polygon. Each fan triangle has positive exact area, so every
    /// polygon edge bounds exactly one triangle.
    private static func solid(
        _ polygons: [[Int]],
        loops: [Loop],
        name: String,
        vertices: inout VertexTable
    ) throws -> Solid {
        var fan: [[Int]] = []
        for ids in polygons {
            let corners = ids.map { vertices.points[$0] }
            let center = vertices.append(average(corners))
            for position in ids.indices {
                let from = ids[position]
                let to = ids[(position + 1) % ids.count]
                guard exactSign([vertices.points[center], vertices.points[from], vertices.points[to]]) > 0 else {
                    throw RoomNeutralMeshError.invalidMesh(name: name, reason: "clipped polygon has no interior fan")
                }
                fan.append([center, from, to])
            }
        }
        return Solid(triangles: fan, loops: loops)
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
                if previousSide < 0 {
                    output.append(crossing(previous, current, previousSide, currentSide, height, &vertices))
                }
                output.append(current)
            } else if previousSide >= 0 {
                output.append(crossing(previous, current, previousSide, currentSide, height, &vertices))
            }
            previous = current
            previousSide = currentSide
        }
        return withoutRepeats(output)
    }

    private static func crossing(
        _ a: Int,
        _ b: Int,
        _ sideA: Double,
        _ sideB: Double,
        _ height: Double,
        _ vertices: inout VertexTable
    ) -> Int {
        let start = vertices.points[a]
        let end = vertices.points[b]
        let t = sideA / (sideA - sideB)
        return vertices.index(for: Point(x: start.x + (end.x - start.x) * t, z: height))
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

    private static func clip(_ polygon: [Point], to rectangle: Rectangle) -> [Point] {
        var result = clipHalfPlane(polygon) { $0.x - rectangle.minX }
        result = clipHalfPlane(result) { rectangle.maxX - $0.x }
        result = clipHalfPlane(result) { $0.z - rectangle.minZ }
        return clipHalfPlane(result) { rectangle.maxZ - $0.z }
    }

    /// Sutherland-Hodgman clip keeping the part where `distance` is nonnegative.
    private static func clipHalfPlane(_ polygon: [Point], distance: (Point) -> Double) -> [Point] {
        guard let last = polygon.last else {
            return []
        }
        var output: [Point] = []
        var previous = last
        var previousDistance = distance(last)
        for current in polygon {
            let currentDistance = distance(current)
            if currentDistance >= 0 {
                if previousDistance < 0 {
                    output.append(crossingPoint(previous, current, previousDistance, currentDistance))
                }
                output.append(current)
            } else if previousDistance >= 0 {
                output.append(crossingPoint(previous, current, previousDistance, currentDistance))
            }
            previous = current
            previousDistance = currentDistance
        }
        return output
    }

    private static func crossingPoint(_ a: Point, _ b: Point, _ distanceA: Double, _ distanceB: Double) -> Point {
        let t = distanceA / (distanceA - distanceB)
        return Point(x: a.x + (b.x - a.x) * t, z: a.z + (b.z - a.z) * t)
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

    private struct Bucket: Hashable {
        let x: Int
        let z: Int
    }

    /// Vertices of one clip. Points within the tolerance share an index, and points near a rectangle side
    /// snap onto that side first.
    private struct VertexTable {
        private(set) var points: [Point] = []
        private var buckets: [Bucket: [Int]] = [:]
        private let rectangle: Rectangle

        init(rectangle: Rectangle) {
            self.rectangle = rectangle
        }

        mutating func index(for candidate: Point) -> Int {
            let point = snapped(candidate)
            let home = bucket(of: point)
            for dx in -1...1 {
                for dz in -1...1 {
                    for index in buckets[Bucket(x: home.x + dx, z: home.z + dz)] ?? [] {
                        let existing = points[index]
                        if abs(existing.x - point.x) <= coincidenceTolerance,
                           abs(existing.z - point.z) <= coincidenceTolerance {
                            return index
                        }
                    }
                }
            }
            points.append(point)
            buckets[home, default: []].append(points.count - 1)
            return points.count - 1
        }

        /// Adds a point that is never merged with another, such as a fan center.
        mutating func append(_ point: Point) -> Int {
            points.append(point)
            return points.count - 1
        }

        private func snapped(_ point: Point) -> Point {
            var x = point.x
            var z = point.z
            if abs(x - rectangle.minX) <= coincidenceTolerance {
                x = rectangle.minX
            } else if abs(x - rectangle.maxX) <= coincidenceTolerance {
                x = rectangle.maxX
            }
            if abs(z - rectangle.minZ) <= coincidenceTolerance {
                z = rectangle.minZ
            } else if abs(z - rectangle.maxZ) <= coincidenceTolerance {
                z = rectangle.maxZ
            }
            return Point(x: x, z: z)
        }

        private func bucket(of point: Point) -> Bucket {
            Bucket(x: Int((point.x / bucketSize).rounded(.down)), z: Int((point.z / bucketSize).rounded(.down)))
        }
    }
}
