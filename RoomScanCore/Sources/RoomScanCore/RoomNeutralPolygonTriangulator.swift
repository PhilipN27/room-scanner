import Foundation

/// Deterministic triangulation of a plan polygon with holes.
///
/// `RoomNeutralPolygonBridges` chooses one bridge per hole. Each bridge splices its hole into the
/// contour, so the result is one ring. The ring is then clipped one ear at a time. The clipping
/// follows the public-domain earcut design without its spatial index. Every decision is a sign test
/// on the input coordinates, so equal input always yields equal triangles. Clipping first treats areas
/// within `areaTolerance` as flat, which absorbs rounding in nearly collinear corners. When that pass
/// cannot finish, the exact-sign pass runs. Each result is checked before it is returned.
enum RoomNeutralPolygonTriangulator {
    /// Triangles as global vertex indices, three per triangle, each counterclockwise in plan (x, z).
    /// Vertices number the contour first, then each hole in order. The contour must be
    /// counterclockwise and every hole clockwise. Every vertex appears, including corners that lie on
    /// a straight edge. Returns nil when no admissible bridge exists, or when neither pass yields a
    /// complete, counterclockwise triangulation covering the expected area.
    static func triangulate(
        outer: [RoomArchitecturalPlanPoint],
        holes: [[RoomArchitecturalPlanPoint]]
    ) -> [Int]? {
        let points = outer + holes.flatMap { $0 }
        var rings = [RoomNeutralPolygonRing(offset: 0, count: outer.count)]
        var offset = outer.count
        for hole in holes {
            rings.append(RoomNeutralPolygonRing(offset: offset, count: hole.count))
            offset += hole.count
        }
        guard let sequence = RoomNeutralPolygonBridges.mergedRing(points: points, rings: rings) else {
            return nil
        }
        let expectedArea = RoomArchitecturalPlanGeometry.doubledSignedArea(outer) / 2
            + holes.reduce(0.0) { $0 + RoomArchitecturalPlanGeometry.doubledSignedArea($1) / 2 }
        for flatTolerance in [RoomArchitecturalPlanGeometry.areaTolerance, 0.0] {
            var clipper = EarClipper(flatTolerance: flatTolerance)
            guard let start = clipper.link(sequence, points: points) else {
                return nil
            }
            clipper.earcutLinked(start, pass: 0)
            if let triangles = restoringUnusedVertices(clipper.triangles, points: points),
               isComplete(triangles, points: points, expectedArea: expectedArea, holeCount: holes.count) {
                return triangles
            }
        }
        return nil
    }

    /// True when the triangles have the expected count, wind counterclockwise, and cover the expected area.
    private static func isComplete(
        _ triangles: [Int],
        points: [RoomArchitecturalPlanPoint],
        expectedArea: Double,
        holeCount: Int
    ) -> Bool {
        guard triangles.count == 3 * (points.count + 2 * holeCount - 2) else {
            return false
        }
        var covered = 0.0
        for t in stride(from: 0, to: triangles.count, by: 3) {
            let doubled = RoomArchitecturalPlanGeometry.cross(
                points[triangles[t]],
                points[triangles[t + 1]],
                points[triangles[t + 2]]
            )
            guard doubled > 0 else {
                return false
            }
            covered += doubled / 2
        }
        return abs(covered - expectedArea) <= 1e-9 * max(1, expectedArea)
    }

    /// Earcut drops a vertex that lies exactly on the line through its neighbors, so no triangle
    /// uses it. Its walls still need it, so each such vertex is spliced into the triangle edge that
    /// spans it. Returns nil when a vertex lies on no triangle edge.
    static func restoringUnusedVertices(
        _ triangles: [Int],
        points: [RoomArchitecturalPlanPoint]
    ) -> [Int]? {
        var result = triangles
        var used = Set(result)
        for vertex in points.indices where !used.contains(vertex) {
            var placed = false
            var triangle = 0
            while triangle < result.count && !placed {
                let corners = [result[triangle], result[triangle + 1], result[triangle + 2]]
                for edge in 0..<3 {
                    let from = corners[edge]
                    let to = corners[(edge + 1) % 3]
                    let opposite = corners[(edge + 2) % 3]
                    guard isStrictlyBetween(points[vertex], points[from], points[to]) else {
                        continue
                    }
                    // Both replacements keep the original counterclockwise winding.
                    result[triangle] = from
                    result[triangle + 1] = vertex
                    result[triangle + 2] = opposite
                    result.append(contentsOf: [vertex, to, opposite])
                    placed = true
                    break
                }
                triangle += 3
            }
            guard placed else {
                return nil
            }
            used.insert(vertex)
        }
        return result
    }

    /// True when `point` lies on the open segment from `start` to `end`, within the length tolerance.
    private static func isStrictlyBetween(
        _ point: RoomArchitecturalPlanPoint,
        _ start: RoomArchitecturalPlanPoint,
        _ end: RoomArchitecturalPlanPoint
    ) -> Bool {
        let length = RoomArchitecturalPlanGeometry.distance(start, end)
        guard length > 0 else {
            return false
        }
        let offLine = abs(RoomArchitecturalPlanGeometry.cross(start, end, point)) / length
        guard offLine <= RoomArchitecturalPlanGeometry.lengthTolerance else {
            return false
        }
        let along = ((point.x - start.x) * (end.x - start.x) + (point.z - start.z) * (end.z - start.z))
            / (length * length)
        return along > 0 && along < 1
    }
}

/// Ring storage for ear clipping. Nodes live in one array and link by position, so the output
/// depends only on the input order and never on object identity.
fileprivate struct EarClipper {
    struct Node {
        let index: Int
        let x: Double
        let y: Double
        var previous: Int
        var next: Int
    }

    private(set) var nodes: [Node] = []
    private(set) var triangles: [Int] = []
    /// Doubled area within which a corner counts as flat. Zero compares exactly.
    private let flatTolerance: Double

    init(flatTolerance: Double) {
        self.flatTolerance = flatTolerance
    }

    /// Links the vertices into one ring in the given order and returns one of its nodes. Returns nil
    /// for an empty sequence.
    mutating func link(_ indices: [Int], points: [RoomArchitecturalPlanPoint]) -> Int? {
        var last: Int?
        for index in indices {
            last = insert(index: index, points[index], after: last)
        }
        return last
    }

    // MARK: Ear clipping

    /// Clips ears from the ring that starts at `start`. `pass` escalates when no ear is found:
    /// 0 is plain clipping, 1 removes flat nodes and retries, 2 repairs crossings, and the last
    /// stage splits the ring along a valid diagonal.
    mutating func earcutLinked(_ start: Int?, pass: Int) {
        guard var ear = start else {
            return
        }
        var stop = ear
        while before(ear) != after(ear) {
            let previous = before(ear)
            let following = after(ear)
            if isEar(ear) {
                triangles.append(contentsOf: [nodes[previous].index, nodes[ear].index, nodes[following].index])
                remove(ear)
                ear = after(following)
                stop = ear
                continue
            }
            ear = following
            if ear == stop {
                if pass == 0 {
                    let filtered = filterPoints(ear)
                    earcutLinked(filtered, pass: 1)
                } else if pass == 1 {
                    let filtered = filterPoints(ear)
                    let cured = cureLocalIntersections(filtered)
                    earcutLinked(cured, pass: 2)
                } else {
                    splitEarcut(ear)
                }
                break
            }
        }
    }

    private mutating func cureLocalIntersections(_ start: Int) -> Int {
        var first = start
        var p = start
        repeat {
            let a = before(p)
            let b = after(after(p))
            if !equals(a, b) && intersects(a, p, after(p), b) && locallyInside(a, b) && locallyInside(b, a) {
                triangles.append(contentsOf: [nodes[a].index, nodes[p].index, nodes[b].index])
                let following = after(p)
                remove(p)
                remove(following)
                p = b
                first = b
            }
            p = after(p)
        } while p != first
        return filterPoints(p)
    }

    private mutating func splitEarcut(_ start: Int) {
        var a = start
        repeat {
            var b = after(after(a))
            while b != before(a) {
                if nodes[a].index != nodes[b].index && isValidDiagonal(a, b) {
                    let c = splitPolygon(a, b)
                    let front = filterPoints(a, through: after(a))
                    let back = filterPoints(c, through: after(c))
                    earcutLinked(front, pass: 0)
                    earcutLinked(back, pass: 0)
                    return
                }
                b = after(b)
            }
            a = after(a)
        } while a != start
    }

    // MARK: Ears

    private func isEar(_ ear: Int) -> Bool {
        let a = before(ear)
        let b = ear
        let c = after(ear)
        if area(a, b, c) >= -flatTolerance {
            return false
        }
        let ax = nodes[a].x
        let ay = nodes[a].y
        let bx = nodes[b].x
        let by = nodes[b].y
        let cx = nodes[c].x
        let cy = nodes[c].y
        let minX = min(ax, bx, cx)
        let maxX = max(ax, bx, cx)
        let minY = min(ay, by, cy)
        let maxY = max(ay, by, cy)
        var p = after(c)
        while p != a {
            let px = nodes[p].x
            let py = nodes[p].y
            // Any other vertex in the closed triangle blocks the ear, including a convex one on its diagonal.
            // A vertex at a corner's position is another copy of that corner, so it does not block.
            if px >= minX && px <= maxX && py >= minY && py <= maxY
                && pointInTriangle(ax, ay, bx, by, cx, cy, px, py)
                && !([a, b, c].contains { equals($0, p) }) {
                return false
            }
            p = after(p)
        }
        return true
    }

    private func isValidDiagonal(_ a: Int, _ b: Int) -> Bool {
        if nodes[after(a)].index == nodes[b].index || nodes[before(a)].index == nodes[b].index {
            return false
        }
        if intersectsPolygon(a, b) {
            return false
        }
        let visible = locallyInside(a, b) && locallyInside(b, a) && middleInside(a, b)
            && (area(before(a), a, before(b)) != 0 || area(a, before(b), b) != 0)
        let coincident = equals(a, b)
            && area(before(a), a, after(a)) > 0
            && area(before(b), b, after(b)) > 0
        return visible || coincident
    }

    private func intersectsPolygon(_ a: Int, _ b: Int) -> Bool {
        var p = a
        repeat {
            let n = after(p)
            if nodes[p].index != nodes[a].index && nodes[n].index != nodes[a].index
                && nodes[p].index != nodes[b].index && nodes[n].index != nodes[b].index
                && intersects(p, n, a, b) {
                return true
            }
            p = n
        } while p != a
        return false
    }

    private func intersects(_ p1: Int, _ q1: Int, _ p2: Int, _ q2: Int) -> Bool {
        let o1 = orientationSign(area(p1, q1, p2))
        let o2 = orientationSign(area(p1, q1, q2))
        let o3 = orientationSign(area(p2, q2, p1))
        let o4 = orientationSign(area(p2, q2, q1))
        if o1 != o2 && o3 != o4 {
            return true
        }
        if o1 == 0 && onSegment(p1, p2, q1) { return true }
        if o2 == 0 && onSegment(p1, q2, q1) { return true }
        if o3 == 0 && onSegment(p2, p1, q2) { return true }
        if o4 == 0 && onSegment(p2, q1, q2) { return true }
        return false
    }

    private func onSegment(_ p: Int, _ q: Int, _ r: Int) -> Bool {
        nodes[q].x <= max(nodes[p].x, nodes[r].x) && nodes[q].x >= min(nodes[p].x, nodes[r].x)
            && nodes[q].y <= max(nodes[p].y, nodes[r].y) && nodes[q].y >= min(nodes[p].y, nodes[r].y)
    }

    /// True when the ring crosses the segment from `a` to `b` at its midpoint an odd number of times.
    private func middleInside(_ a: Int, _ b: Int) -> Bool {
        let px = (nodes[a].x + nodes[b].x) / 2
        let py = (nodes[a].y + nodes[b].y) / 2
        var inside = false
        var p = a
        repeat {
            let n = after(p)
            let y0 = nodes[p].y
            let y1 = nodes[n].y
            if (y0 > py) != (y1 > py) && y1 != y0
                && px < (nodes[n].x - nodes[p].x) * (py - y0) / (y1 - y0) + nodes[p].x {
                inside.toggle()
            }
            p = n
        } while p != a
        return inside
    }

    /// Whether the diagonal from `a` starts into the interior angle at `a`.
    private func locallyInside(_ a: Int, _ b: Int) -> Bool {
        if area(before(a), a, after(a)) < 0 {
            return area(a, b, after(a)) >= 0 && area(a, before(a), b) >= 0
        }
        return area(a, b, before(a)) < 0 || area(a, after(a), b) < 0
    }

    /// True when no other node in the ring carries the same vertex index. Bridge copies fail this test,
    /// and removing one would detach its bridge from the ring.
    private func appearsOnce(_ node: Int) -> Bool {
        var p = after(node)
        while p != node {
            if nodes[p].index == nodes[node].index {
                return false
            }
            p = after(p)
        }
        return true
    }

    // MARK: Filtering

    /// Removes duplicate and flat nodes, and returns the node where filtering stopped.
    @discardableResult
    mutating func filterPoints(_ start: Int, through end: Int? = nil) -> Int {
        var stop = end ?? start
        var p = start
        var again = false
        repeat {
            again = false
            if equals(p, after(p)) || (abs(area(before(p), p, after(p))) <= flatTolerance && appearsOnce(p)) {
                remove(p)
                p = before(p)
                stop = p
                if p == after(p) {
                    break
                }
                again = true
            } else {
                p = after(p)
            }
        } while again || p != stop
        return stop
    }

    // MARK: Ring primitives

    /// Orientation test used throughout. Negative for a convex counterclockwise turn at `b`.
    private func area(_ p: Int, _ q: Int, _ r: Int) -> Double {
        let a = nodes[p]
        let b = nodes[q]
        let c = nodes[r]
        return (b.y - a.y) * (c.x - b.x) - (b.x - a.x) * (c.y - b.y)
    }

    private func equals(_ a: Int, _ b: Int) -> Bool {
        nodes[a].x == nodes[b].x && nodes[a].y == nodes[b].y
    }

    private func before(_ node: Int) -> Int {
        nodes[node].previous
    }

    private func after(_ node: Int) -> Int {
        nodes[node].next
    }

    @discardableResult
    private mutating func insert(index: Int, _ point: RoomArchitecturalPlanPoint, after last: Int?) -> Int {
        let id = nodes.count
        if let last {
            let following = nodes[last].next
            nodes.append(Node(index: index, x: point.x, y: point.z, previous: last, next: following))
            nodes[following].previous = id
            nodes[last].next = id
        } else {
            nodes.append(Node(index: index, x: point.x, y: point.z, previous: id, next: id))
        }
        return id
    }

    /// Splits the ring at the diagonal `a`-`b` and returns the copy of `b` that starts the second ring.
    private mutating func splitPolygon(_ a: Int, _ b: Int) -> Int {
        let a2 = copyNode(of: a)
        let b2 = copyNode(of: b)
        let an = after(a)
        let bp = before(b)
        nodes[a].next = b
        nodes[b].previous = a
        nodes[a2].next = an
        nodes[an].previous = a2
        nodes[b2].next = a2
        nodes[a2].previous = b2
        nodes[bp].next = b2
        nodes[b2].previous = bp
        return b2
    }

    private mutating func copyNode(of source: Int) -> Int {
        let id = nodes.count
        let node = nodes[source]
        nodes.append(Node(index: node.index, x: node.x, y: node.y, previous: id, next: id))
        return id
    }

    /// Unlinks `node`. Its own pointers stay intact, so callers may still follow them.
    private mutating func remove(_ node: Int) {
        let previous = nodes[node].previous
        let following = nodes[node].next
        nodes[following].previous = previous
        nodes[previous].next = following
    }
}

fileprivate func pointInTriangle(
    _ ax: Double, _ ay: Double,
    _ bx: Double, _ by: Double,
    _ cx: Double, _ cy: Double,
    _ px: Double, _ py: Double
) -> Bool {
    (cx - px) * (ay - py) >= (ax - px) * (cy - py)
        && (ax - px) * (by - py) >= (bx - px) * (ay - py)
        && (bx - px) * (cy - py) >= (cx - px) * (by - py)
}

fileprivate func orientationSign(_ value: Double) -> Int {
    value > 0 ? 1 : (value < 0 ? -1 : 0)
}
