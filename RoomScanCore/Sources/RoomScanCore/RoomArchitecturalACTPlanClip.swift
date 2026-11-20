import Foundation

/// Clips axis-aligned rectangles against a footprint region into closed plan pieces.
///
/// The region arrives triangulated, so each triangle clipped to a rectangle is convex. Edges shared by two
/// clipped triangles cancel in pairs, which leaves the boundary of their union. That boundary splits into
/// simple loops at repeated vertices. Counterclockwise loops are outer rings. Clockwise loops are holes, and
/// each lies inside one outer ring. Vertices within `coincidenceTolerance` merge, and a vertex that close to a
/// rectangle side snaps onto that side, so a full cell keeps its exact lattice corners.
enum RoomArchitecturalACTPlanClip {
    typealias Point = RoomArchitecturalPlanPoint

    /// A plan region: a counterclockwise outer ring and clockwise holes, without collinear corners.
    struct Piece {
        let outer: [Point]
        let holes: [[Point]]
    }

    struct Rectangle {
        let minX: Double
        let maxX: Double
        let minZ: Double
        let maxZ: Double
    }

    /// Vertices closer than this merge, and points this close to a rectangle side snap onto it, in meters.
    static let coincidenceTolerance = 1e-9
    /// Doubled areas at or below this are slivers that carry no ceiling.
    private static let sliverDoubledArea = 1e-12
    /// Hash bucket width. It is larger than the tolerance, so a merge test needs only the neighboring buckets.
    private static let bucketSize = 1e-6

    /// Pieces of `rectangle` that lie inside the region described by `triangles`, each a counterclockwise
    /// triangle. Triangles that only touch the rectangle contribute nothing.
    static func pieces(in rectangle: Rectangle, triangles: [[Point]], name: String) throws -> [Piece] {
        var vertices = VertexTable(rectangle: rectangle)
        var edges: [DirectedEdge] = []
        for triangle in triangles where overlaps(triangle, rectangle) {
            let clipped = clip(triangle, to: rectangle)
            guard clipped.count >= 3, abs(RoomArchitecturalPlanGeometry.doubledSignedArea(clipped)) > sliverDoubledArea else {
                continue
            }
            let ids = clipped.map { vertices.index(for: $0) }
            for index in ids.indices {
                let from = ids[index]
                let to = ids[(index + 1) % ids.count]
                if from != to {
                    edges.append(DirectedEdge(from: from, to: to))
                }
            }
        }

        var outers: [[Point]] = []
        var holes: [[Point]] = []
        for cycle in simpleCycles(unshared(edges), vertexCount: vertices.points.count) {
            let ring = withoutCollinear(cycle.map { vertices.points[$0.from] })
            guard ring.count >= 3 else {
                continue
            }
            let doubled = RoomArchitecturalPlanGeometry.doubledSignedArea(ring)
            guard abs(doubled) > sliverDoubledArea else {
                continue
            }
            if doubled > 0 {
                outers.append(ring)
            } else {
                holes.append(ring)
            }
        }

        var assigned = [[[Point]]](repeating: [], count: outers.count)
        for hole in holes {
            guard let owner = owner(of: hole[0], in: outers) else {
                throw RoomNeutralMeshError.invalidMesh(name: name, reason: "clipped hole lies outside every boundary")
            }
            assigned[owner].append(hole)
        }
        return outers.indices.map { Piece(outer: outers[$0], holes: assigned[$0]) }
    }

    // MARK: Boundary

    private struct DirectedEdge: Hashable {
        let from: Int
        let to: Int
    }

    /// Removes each edge that another clipped triangle traverses in reverse. What remains bounds the union.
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
                    output.append(crossing(previous, current, previousDistance, currentDistance))
                }
                output.append(current)
            } else if previousDistance >= 0 {
                output.append(crossing(previous, current, previousDistance, currentDistance))
            }
            previous = current
            previousDistance = currentDistance
        }
        return output
    }

    private static func crossing(_ a: Point, _ b: Point, _ distanceA: Double, _ distanceB: Double) -> Point {
        let t = distanceA / (distanceA - distanceB)
        return Point(x: a.x + (b.x - a.x) * t, z: a.z + (b.z - a.z) * t)
    }

    // MARK: Rings

    /// Drops corners that continue straight through, so each ring has only real bends.
    private static func withoutCollinear(_ ring: [Point]) -> [Point] {
        var current = ring
        var changed = true
        while changed, current.count > 3 {
            changed = false
            let count = current.count
            var kept: [Point] = []
            for index in 0..<count {
                let before = current[(index + count - 1) % count]
                let corner = current[index]
                let after = current[(index + 1) % count]
                if isStraight(before, corner, after) {
                    changed = true
                } else {
                    kept.append(corner)
                }
            }
            guard kept.count >= 3 else {
                break
            }
            current = kept
        }
        return current
    }

    private static func isStraight(_ before: Point, _ corner: Point, _ after: Point) -> Bool {
        let ux = corner.x - before.x
        let uz = corner.z - before.z
        let vx = after.x - corner.x
        let vz = after.z - corner.z
        let lengths = (ux * ux + uz * uz).squareRoot() * (vx * vx + vz * vz).squareRoot()
        guard lengths > 0 else {
            return false
        }
        return ux * vx + uz * vz > 0 && abs(ux * vz - uz * vx) <= 1e-12 * lengths
    }

    /// The smallest outer ring containing `point`. Holes sit strictly inside their outer ring.
    private static func owner(of point: Point, in outers: [[Point]]) -> Int? {
        var best: Int?
        var bestArea = Double.infinity
        for (index, ring) in outers.enumerated() where contains(point, in: ring) {
            let area = abs(RoomArchitecturalPlanGeometry.doubledSignedArea(ring))
            if area < bestArea {
                best = index
                bestArea = area
            }
        }
        return best
    }

    /// Crossing-number containment. Callers keep the test point off every edge.
    private static func contains(_ point: Point, in ring: [Point]) -> Bool {
        var inside = false
        var previous = ring[ring.count - 1]
        for current in ring {
            if (current.z > point.z) != (previous.z > point.z),
               point.x < (previous.x - current.x) * (point.z - current.z) / (previous.z - current.z) + current.x {
                inside.toggle()
            }
            previous = current
        }
        return inside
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
