import Foundation

/// Plan geometry for wall solids. Every wall outline and cut is a convex polygon in the wall's
/// `(u, v)` plane. Splitting by each cut edge gives a conforming subdivision: a crossing point is
/// inserted into both cells that share the edge, so neighbors always agree on their vertices.
enum RoomWallPlanCells {
    typealias Point = SIMD2<Double>

    /// Exact-match key for a plan point. Coordinates are quantized to nanometers, so the same
    /// crossing computed from either side of an edge maps to one key.
    struct PointKey: Hashable {
        let x: Int64
        let y: Int64

        init(_ point: Point) {
            x = Int64((point.x * 1e9).rounded())
            y = Int64((point.y * 1e9).rounded())
        }
    }

    /// An undirected plan segment, keyed by its two endpoints in canonical order.
    struct EdgeKey: Hashable {
        let first: PointKey
        let second: PointKey

        init(_ a: Point, _ b: Point) {
            let (low, high) = RoomWallPlanCells.ordered(a, b)
            first = PointKey(low)
            second = PointKey(high)
        }
    }

    /// Distances nearer the line than this are treated as zero, so a vertex on a line is never split.
    private static let sideTolerance = 1e-10

    /// Splits `boundary` by every line, keeping both sides of each split. The result is a list of
    /// convex counterclockwise cells that together fill the boundary.
    static func arrange(boundary: [Point], lines: [(Point, Point)]) -> [[Point]] {
        var cells = [normalized(boundary)]
        for (a, b) in lines {
            cells = cells.flatMap { split($0, lineFrom: a, to: b) }
        }
        return cells
    }

    /// The directed edges of a polygon, in its order.
    static func edges(of polygon: [Point]) -> [(Point, Point)] {
        polygon.indices.map { (polygon[$0], polygon[($0 + 1) % polygon.count]) }
    }

    /// Signed area, positive for counterclockwise polygons.
    static func area(_ polygon: [Point]) -> Double {
        var twice = 0.0
        for (a, b) in edges(of: polygon) {
            twice += a.x * b.y - b.x * a.y
        }
        return twice / 2
    }

    /// The average of the corners. For a convex polygon of positive area this point is strictly inside.
    static func centroid(_ polygon: [Point]) -> Point {
        polygon.reduce(Point.zero, +) / Double(polygon.count)
    }

    /// True when two convex counterclockwise polygons share a region of positive area. The decision is exact on
    /// the stored corners and uses no area tolerance. Two convex polygons have overlapping interiors exactly when no
    /// edge line of either polygon leaves the other on its closed outer side, so each test is the sign of one exact
    /// orientation. A sliver of any positive area counts. A shared edge or corner has zero area and does not.
    static func overlaps(_ subject: [Point], _ clip: [Point]) -> Bool {
        !hasSeparatingEdge(subject, from: clip) && !hasSeparatingEdge(clip, from: subject)
    }

    /// True when some edge of `polygon` has every corner of `other` on its closed outer side. A degenerate edge
    /// separates nothing.
    private static func hasSeparatingEdge(_ polygon: [Point], from other: [Point]) -> Bool {
        let corners = polygon.map(exactPoint)
        let rivals = other.map(exactPoint)
        return corners.indices.contains { index in
            let a = corners[index]
            let b = corners[(index + 1) % corners.count]
            guard !RoomClearanceExactPredicates.coincides(a, b) else { return false }
            return rivals.allSatisfy { RoomClearanceExactPredicates.orientation(a, b, $0) <= 0 }
        }
    }

    /// The exact form of a stored plan corner. The wall's `(u, v)` pair is carried as plan coordinates `(x, z)`.
    private static func exactPoint(_ point: Point) -> RoomClearanceExactPredicates.Point {
        RoomClearanceExactPredicates.Point(RoomArchitecturalPlanPoint(x: point.x, z: point.y))
    }

    /// True when `point` is strictly inside a convex counterclockwise polygon.
    static func contains(_ polygon: [Point], _ point: Point) -> Bool {
        edges(of: polygon).allSatisfy { a, b in cross(b - a, point - a) > 0 }
    }

    /// True when `point` lies on an edge of the polygon, within the side tolerance.
    static func isOnBoundary(_ point: Point, of polygon: [Point]) -> Bool {
        edges(of: polygon).contains { a, b in
            let length = (b - a).length
            guard length > 0 else { return false }
            let offset = cross(b - a, point - a) / length
            let along = dot(b - a, point - a) / length
            return abs(offset) <= 1e-9 && along >= -1e-9 && along <= length + 1e-9
        }
    }

    /// Triangles over a convex counterclockwise polygon by ear clipping. Only strict corners are
    /// clipped, so a midpoint on an edge becomes a triangle corner without a degenerate sliver.
    /// Indices refer to `polygon`.
    static func triangulate(_ polygon: [Point]) -> [(Int, Int, Int)] {
        var remaining = Array(polygon.indices)
        var triangles: [(Int, Int, Int)] = []
        while remaining.count > 3 {
            var clipped = false
            for position in remaining.indices {
                let previous = remaining[(position + remaining.count - 1) % remaining.count]
                let current = remaining[position]
                let next = remaining[(position + 1) % remaining.count]
                if isStrictCorner(polygon[previous], polygon[current], polygon[next]) {
                    triangles.append((previous, current, next))
                    remaining.remove(at: position)
                    clipped = true
                    break
                }
            }
            guard clipped else { break }
        }
        if remaining.count == 3 {
            triangles.append((remaining[0], remaining[1], remaining[2]))
        }
        return triangles
    }

    /// Counterclockwise convex hull without collinear corners.
    static func convexHull(_ points: [Point]) -> [Point] {
        let sorted = Array(Set(points)).sorted { $0.x < $1.x || ($0.x == $1.x && $0.y < $1.y) }
        guard sorted.count >= 3 else { return sorted }
        var lower: [Point] = []
        for point in sorted {
            while lower.count >= 2, cross(lower[lower.count - 1] - lower[lower.count - 2], point - lower[lower.count - 2]) <= 0 {
                lower.removeLast()
            }
            lower.append(point)
        }
        var upper: [Point] = []
        for point in sorted.reversed() {
            while upper.count >= 2, cross(upper[upper.count - 1] - upper[upper.count - 2], point - upper[upper.count - 2]) <= 0 {
                upper.removeLast()
            }
            upper.append(point)
        }
        return Array(lower.dropLast() + upper.dropLast())
    }

    // MARK: Private helpers

    private static func split(_ polygon: [Point], lineFrom a: Point, to b: Point) -> [[Point]] {
        let sides = polygon.map { signedDistance($0, a, b) }
        let classes = sides.map { value -> Int in
            if value > sideTolerance { return 1 }
            if value < -sideTolerance { return -1 }
            return 0
        }
        guard classes.contains(1), classes.contains(-1) else { return [polygon] }

        var positive: [Point] = []
        var negative: [Point] = []
        for index in polygon.indices {
            let next = (index + 1) % polygon.count
            if classes[index] >= 0 { positive.append(polygon[index]) }
            if classes[index] <= 0 { negative.append(polygon[index]) }
            if classes[index] * classes[next] < 0 {
                let crossing = crossingPoint(polygon[index], polygon[next], a, b)
                positive.append(crossing)
                negative.append(crossing)
            }
        }
        return [positive, negative].filter { $0.count >= 3 }
    }

    /// The point where a segment crosses a line. The endpoints are ordered first, so both cells that
    /// share the segment compute the same bits.
    private static func crossingPoint(_ p: Point, _ q: Point, _ a: Point, _ b: Point) -> Point {
        let (low, high) = ordered(p, q)
        let sideLow = signedDistance(low, a, b)
        let sideHigh = signedDistance(high, a, b)
        let t = sideLow / (sideLow - sideHigh)
        return low + (high - low) * t
    }

    /// Positive on the left of the directed line from `a` to `b`, in meters.
    private static func signedDistance(_ point: Point, _ a: Point, _ b: Point) -> Double {
        let direction = b - a
        return cross(direction, point - a) / direction.length
    }

    /// Removes repeated corners and makes the polygon counterclockwise.
    private static func normalized(_ polygon: [Point]) -> [Point] {
        var corners: [Point] = []
        for point in polygon where corners.last.map({ PointKey($0) != PointKey(point) }) ?? true {
            corners.append(point)
        }
        if corners.count > 1, PointKey(corners[0]) == PointKey(corners[corners.count - 1]) {
            corners.removeLast()
        }
        return area(corners) < 0 ? corners.reversed() : corners
    }

    /// Ear test for a convex polygon: a corner turning left by a clear margin.
    private static func isStrictCorner(_ a: Point, _ b: Point, _ c: Point) -> Bool {
        let first = b - a
        let second = c - b
        return cross(first, second) > 1e-12 * first.length * second.length
    }

    /// The endpoints in lexicographic order.
    private static func ordered(_ p: Point, _ q: Point) -> (Point, Point) {
        p.x < q.x || (p.x == q.x && p.y <= q.y) ? (p, q) : (q, p)
    }

    private static func cross(_ a: Point, _ b: Point) -> Double {
        a.x * b.y - a.y * b.x
    }

    private static func dot(_ a: Point, _ b: Point) -> Double {
        a.x * b.x + a.y * b.y
    }
}

private extension SIMD2 where Scalar == Double {
    var length: Double {
        (x * x + y * y).squareRoot()
    }
}
