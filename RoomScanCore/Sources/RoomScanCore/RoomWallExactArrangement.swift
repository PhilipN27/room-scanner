import Foundation

/// A plan point of a wall in exact homogeneous form, `(x / w, z / w)`. The `x` coordinate runs along the wall's `u` axis
/// and `z` runs across it as `v`. A stored corner has `w == 1`, and a world-to-plan image carries the frame determinant as `w`.
/// A crossing of two lines has `w` equal to the cross product of their homogeneous lines. Nothing here rounds, so every sign
/// taken from these points is exact.
struct RoomWallExactPoint: Equatable {
    typealias Expansion = RoomClearanceExactArithmetic.Expansion

    let x: Expansion
    let z: Expansion
    let w: Expansion

    init(x: Expansion, z: Expansion, w: Expansion = RoomClearanceExactArithmetic.expansion(1)) {
        self.x = x
        self.z = z
        self.w = w
    }

    /// The stored point `(u, v)`, which is exact because both coordinates are doubles.
    init(u: Double, v: Double) {
        self.init(x: RoomClearanceExactArithmetic.expansion(u), z: RoomClearanceExactArithmetic.expansion(v))
    }
}

/// Exact predicates on wall plan points. Each answer is the sign of an exact polynomial in expansions, so no answer depends
/// on a tolerance or on the rounding of a coordinate.
enum RoomWallExactSign {
    typealias Exact = RoomClearanceExactArithmetic
    typealias Expansion = Exact.Expansion
    typealias Point = RoomWallExactPoint

    /// `+1` when `c` lies left of the directed line from `a` to `b`, `-1` when it lies right, and `0` when the three points
    /// are collinear. The sign of the homogeneous determinant is corrected by the signs of the denominators.
    static func orientation(_ a: Point, _ b: Point, _ c: Point) -> Int {
        Exact.sign(determinant(a, b, c)) * Exact.sign(a.w) * Exact.sign(b.w) * Exact.sign(c.w)
    }

    /// The exact sign of `a - b`.
    static func compare(_ a: Expansion, _ b: Expansion) -> Int {
        Exact.sign(Exact.difference(a, b))
    }

    /// True when two points are the same point of the plane.
    static func coincides(_ a: Point, _ b: Point) -> Bool {
        compare(Exact.product(a.x, b.w), Exact.product(b.x, a.w)) == 0
            && compare(Exact.product(a.z, b.w), Exact.product(b.z, a.w)) == 0
    }

    /// The exact sign of `x / xw - y / yw` for nonzero denominators, so that points order by their plane coordinates.
    private static func quotientOrder(_ x: Expansion, _ xw: Expansion, _ y: Expansion, _ yw: Expansion) -> Int {
        compare(Exact.product(x, yw), Exact.product(y, xw)) * Exact.sign(xw) * Exact.sign(yw)
    }

    /// The exact crossing of the line through the stored corners `s0` and `e0` with the line through `s1` and `e1`. Corners
    /// may carry any nonzero `w`, so each line is the homogeneous cross product of its two corners, `a x + b z + c w = 0`, and
    /// the crossing is the cross product of the two lines. The lines must not be parallel, which makes the crossing's `w` nonzero.
    static func crossing(_ s0: Point, _ e0: Point, _ s1: Point, _ e1: Point) -> Point {
        let first = homogeneousLine(s0, e0)
        let second = homogeneousLine(s1, e1)
        return Point(
            x: Exact.difference(Exact.product(first.b, second.c), Exact.product(first.c, second.b)),
            z: Exact.difference(Exact.product(first.c, second.a), Exact.product(first.a, second.c)),
            w: Exact.difference(Exact.product(first.a, second.b), Exact.product(first.b, second.a))
        )
    }

    /// The line `a x + b z + c w = 0` through two homogeneous points, as the cross product of their coordinate rows.
    static func homogeneousLine(_ p: Point, _ q: Point) -> (a: Expansion, b: Expansion, c: Expansion) {
        (
            a: Exact.difference(Exact.product(p.z, q.w), Exact.product(p.w, q.z)),
            b: Exact.difference(Exact.product(p.w, q.x), Exact.product(p.x, q.w)),
            c: Exact.difference(Exact.product(p.x, q.z), Exact.product(p.z, q.x))
        )
    }

    /// True when the polygon has positive area. Its points must not all lie on one line.
    static func hasPositiveArea(_ polygon: [Point]) -> Bool {
        guard polygon.count >= 3 else { return false }
        for i in 1..<polygon.count {
            for j in (i + 1)..<max(i + 1, polygon.count) where orientation(polygon[0], polygon[i], polygon[j]) != 0 {
                return true
            }
        }
        return false
    }

    /// True when two convex counterclockwise polygons share a region of positive area. Two convex polygons with positive
    /// area have overlapping interiors exactly when no edge line of either one leaves the other on its closed outer side.
    /// A sliver of any positive area counts. A shared edge, a shared corner, a separated gap, and a zero-area polygon do not.
    static func overlaps(_ subject: [Point], _ clip: [Point]) -> Bool {
        guard hasPositiveArea(subject), hasPositiveArea(clip) else { return false }
        return !hasSeparatingEdge(subject, from: clip) && !hasSeparatingEdge(clip, from: subject)
    }

    /// The counterclockwise convex hull without collinear corners. Points are compared exactly, and equal points are
    /// reduced to one. The result is empty or degenerate when the points do not span an area.
    static func convexHull(_ points: [Point]) -> [Point] {
        let sorted = points.sorted { a, b in
            let order = quotientOrder(a.x, a.w, b.x, b.w)
            return order != 0 ? order < 0 : quotientOrder(a.z, a.w, b.z, b.w) < 0
        }
        var unique: [Point] = []
        for point in sorted where unique.last.map({ !coincides($0, point) }) ?? true {
            unique.append(point)
        }
        guard unique.count >= 3 else { return unique }
        var lower: [Point] = []
        for point in unique {
            while lower.count >= 2, orientation(lower[lower.count - 2], lower[lower.count - 1], point) <= 0 {
                lower.removeLast()
            }
            lower.append(point)
        }
        var upper: [Point] = []
        for point in unique.reversed() {
            while upper.count >= 2, orientation(upper[upper.count - 2], upper[upper.count - 1], point) <= 0 {
                upper.removeLast()
            }
            upper.append(point)
        }
        return Array(lower.dropLast() + upper.dropLast())
    }

    /// The double nearest to the exact quotient `numerator / denominator`, with ties to even. The quotient is rounded once,
    /// from the exact values, so equal exact quotients always give the same double. Nonzero denominator required.
    static func roundedQuotient(_ numerator: Expansion, _ denominator: Expansion) -> Double {
        let denominatorSign = Exact.sign(denominator)
        guard denominatorSign != 0 else { return .nan }
        let scaled = Exact.product(numerator, Exact.expansion(2))
        // The sign of numerator / denominator - (low + high) / 2, computed exactly.
        func side(_ low: Double, _ high: Double) -> Int {
            let midpoint = Exact.sum(Exact.expansion(low), Exact.expansion(high))
            return Exact.sign(Exact.difference(scaled, Exact.product(midpoint, denominator))) * denominatorSign
        }
        var quotient = Exact.rounded(numerator) / Exact.rounded(denominator)
        guard quotient.isFinite else { return quotient }
        while true {
            let above = side(quotient, quotient.nextUp)
            if above > 0 {
                quotient = quotient.nextUp
                continue
            }
            if above == 0 {
                return evenOf(quotient, quotient.nextUp)
            }
            let below = side(quotient.nextDown, quotient)
            if below < 0 {
                quotient = quotient.nextDown
                continue
            }
            if below == 0 {
                return evenOf(quotient.nextDown, quotient)
            }
            return quotient == 0 ? 0 : quotient
        }
    }

    /// The determinant of the rows `(x, z, w)` of `a`, `b`, and `c`. It equals the orientation times the denominators.
    private static func determinant(_ a: Point, _ b: Point, _ c: Point) -> Expansion {
        let first = Exact.product(a.x, Exact.difference(Exact.product(b.z, c.w), Exact.product(b.w, c.z)))
        let second = Exact.product(a.z, Exact.difference(Exact.product(b.x, c.w), Exact.product(b.w, c.x)))
        let third = Exact.product(a.w, Exact.difference(Exact.product(b.x, c.z), Exact.product(b.z, c.x)))
        return Exact.sum(Exact.difference(first, second), third)
    }

    /// True when some edge of `polygon` has every corner of `other` on its closed outer side. A degenerate edge separates nothing.
    private static func hasSeparatingEdge(_ polygon: [Point], from other: [Point]) -> Bool {
        polygon.indices.contains { index in
            let a = polygon[index]
            let b = polygon[(index + 1) % polygon.count]
            guard !coincides(a, b) else { return false }
            return other.allSatisfy { orientation(a, b, $0) <= 0 }
        }
    }

    private static func evenOf(_ first: Double, _ second: Double) -> Double {
        let chosen = first.bitPattern & 1 == 0 ? first : second
        return chosen == 0 ? 0 : chosen
    }
}

/// The plan of one wall, split exactly by a set of lines.
///
/// A vertex is a stored corner or the exact crossing of two stored lines. Vertices are interned by exact identity, so a point
/// on two lines is one vertex however it was reached. A cell is convex and counterclockwise, and each of its edges records
/// the line it lies on. A line splits a cell only where the cell has vertices strictly on both sides of it.
struct RoomWallArrangement {
    struct Cell: Equatable {
        /// Vertex ids, counterclockwise.
        var vertices: [Int]
        /// `edges[k]` is the line through `vertices[k]` and `vertices[k + 1]`.
        var edges: [Int]
    }

    private struct CrossingKey: Hashable {
        let low: Int
        let high: Int
    }

    /// One corner of a cell being split, with the line its outgoing edge lies on.
    private struct Step {
        let vertex: Int
        let edge: Int
    }

    private(set) var points: [RoomWallExactPoint] = []
    /// Each line is the pair of stored corners that it passes through.
    private(set) var lines: [(start: Int, end: Int)] = []
    private var crossings: [CrossingKey: Int] = [:]

    /// The vertex of a stored corner. An exactly equal point reuses its vertex.
    mutating func corner(_ point: RoomWallExactPoint) -> Int {
        if let existing = points.firstIndex(where: { RoomWallExactSign.coincides($0, point) }) {
            return existing
        }
        points.append(point)
        return points.count - 1
    }

    /// The convex cell through `corners` in order, with its corners and edge lines interned. Nil when an edge is degenerate.
    mutating func cell(_ corners: [RoomWallExactPoint]) -> Cell? {
        let ids = corners.map { corner($0) }
        var edges: [Int] = []
        for index in ids.indices {
            guard let lineID = line(from: ids[index], to: ids[(index + 1) % ids.count]) else { return nil }
            edges.append(lineID)
        }
        return Cell(vertices: ids, edges: edges)
    }

    /// The line through two stored corners, or nil when they are the same point.
    mutating func line(from start: Int, to end: Int) -> Int? {
        guard start != end, !RoomWallExactSign.coincides(points[start], points[end]) else { return nil }
        lines.append((start, end))
        return lines.count - 1
    }

    /// `+1` when the vertex lies left of the line, `-1` when right, and `0` when exactly on it.
    func side(_ vertex: Int, of line: Int) -> Int {
        orientation(lines[line].start, lines[line].end, vertex)
    }

    /// The exact orientation of three vertices.
    func orientation(_ a: Int, _ b: Int, _ c: Int) -> Int {
        RoomWallExactSign.orientation(points[a], points[b], points[c])
    }

    /// True when every corner of `cell` lies on the closed inner side of every edge of the convex counterclockwise
    /// polygon with the vertices `polygon`. Each cut edge is a line of the arrangement, so the cell is wholly inside or
    /// wholly outside the polygon.
    func contains(_ cell: Cell, polygon: [Int]) -> Bool {
        polygon.indices.allSatisfy { index in
            let a = polygon[index]
            let b = polygon[(index + 1) % polygon.count]
            return cell.vertices.allSatisfy { orientation(a, b, $0) >= 0 }
        }
    }

    /// Splits the cell by the line when it has vertices strictly on both sides. The pieces share the exact crossings, and a
    /// piece with no positive area is dropped.
    mutating func split(_ cell: Cell, by line: Int) -> [Cell] {
        let sides = cell.vertices.map { side($0, of: line) }
        guard sides.contains(1), sides.contains(-1) else { return [cell] }
        let parts = halves(of: cell, by: line, sides: sides)
        return [parts.positive, parts.negative].compactMap { $0 }
    }

    /// The parts of a cell on the left and on the right of a stored line. A part without positive area is nil. A cell whose
    /// vertices all lie on one closed side comes back whole on that side.
    mutating func partition(_ cell: Cell, by line: Int) -> (left: Cell?, right: Cell?) {
        let sides = cell.vertices.map { side($0, of: line) }
        if !sides.contains(-1) {
            return (cell, nil)
        }
        if !sides.contains(1) {
            return (nil, cell)
        }
        let parts = halves(of: cell, by: line, sides: sides)
        return (left: parts.positive, right: parts.negative)
    }

    /// The positive (left) and negative (right) parts of a cell with vertices strictly on both sides of the line.
    private mutating func halves(of cell: Cell, by line: Int, sides: [Int]) -> (positive: Cell?, negative: Cell?) {
        var positive: [Step] = []
        var negative: [Step] = []
        let count = cell.vertices.count
        for index in 0..<count {
            let next = (index + 1) % count
            let vertex = cell.vertices[index]
            let edge = cell.edges[index]
            let here = sides[index]
            let there = sides[next]
            let crosses = here * there < 0
            // A corner keeps its own edge when the next corner stays on its side, and otherwise its outgoing segment runs
            // along the split line.
            if here >= 0 {
                positive.append(Step(vertex: vertex, edge: there >= 0 || crosses ? edge : line))
            }
            if here <= 0 {
                negative.append(Step(vertex: vertex, edge: there <= 0 || crosses ? edge : line))
            }
            if crosses {
                let point = crossing(edge, line)
                positive.append(Step(vertex: point, edge: there > 0 ? edge : line))
                negative.append(Step(vertex: point, edge: there < 0 ? edge : line))
            }
        }
        return (polygon(positive), polygon(negative))
    }

    /// Triangles of a convex counterclockwise polygon with the arrangement vertices `polygon`, by ear clipping. Only strictly
    /// convex corners are clipped, so every triangle has positive area. Indices refer to `polygon`. Fewer triangles than
    /// corners minus two means no ear remained.
    func triangles(of polygon: [Int]) -> [(Int, Int, Int)] {
        var remaining = Array(polygon.indices)
        var triangles: [(Int, Int, Int)] = []
        while remaining.count > 3 {
            let count = remaining.count
            let ear = remaining.indices.first { position in
                let previous = polygon[remaining[(position + count - 1) % count]]
                let current = polygon[remaining[position]]
                let next = polygon[remaining[(position + 1) % count]]
                return orientation(previous, current, next) > 0
            }
            guard let position = ear else { break }
            triangles.append((remaining[(position + count - 1) % count], remaining[position], remaining[(position + 1) % count]))
            remaining.remove(at: position)
        }
        if remaining.count == 3 {
            triangles.append((remaining[0], remaining[1], remaining[2]))
        }
        return triangles
    }

    /// The vertex where two lines cross. A point already exactly on both lines is reused, so concurrent lines share one vertex.
    private mutating func crossing(_ first: Int, _ second: Int) -> Int {
        let key = CrossingKey(low: min(first, second), high: max(first, second))
        if let vertex = crossings[key] {
            return vertex
        }
        let vertex: Int
        if let existing = points.indices.first(where: { side($0, of: first) == 0 && side($0, of: second) == 0 }) {
            vertex = existing
        } else {
            points.append(
                RoomWallExactSign.crossing(
                    points[lines[first].start],
                    points[lines[first].end],
                    points[lines[second].start],
                    points[lines[second].end]
                )
            )
            vertex = points.count - 1
        }
        crossings[key] = vertex
        return vertex
    }

    /// The cell made of the steps in order. Repeated corners collapse, and a cell without positive area is dropped.
    private func polygon(_ steps: [Step]) -> Cell? {
        var vertices: [Int] = []
        var edges: [Int] = []
        for step in steps {
            if vertices.last == step.vertex {
                edges[edges.count - 1] = step.edge
            } else {
                vertices.append(step.vertex)
                edges.append(step.edge)
            }
        }
        while vertices.count > 1, vertices.first == vertices.last {
            vertices.removeLast()
            edges.removeLast()
        }
        guard vertices.count >= 3, RoomWallExactSign.hasPositiveArea(vertices.map { points[$0] }) else { return nil }
        return Cell(vertices: vertices, edges: edges)
    }
}
