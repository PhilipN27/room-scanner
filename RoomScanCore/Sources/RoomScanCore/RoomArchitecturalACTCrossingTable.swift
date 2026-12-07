import Foundation

/// The realized crossings of footprint edges with the side lines of one ceiling's rectangles.
///
/// A crossing is the exact point where a footprint triangle edge meets a side line of a rectangle. Every rectangle of one
/// ceiling reads its crossings from one table, so each (line, edge) pair is realized once. Two rectangles that reach the
/// same crossing read the same double, and a side that two rectangles share carries bit-identical points.
///
/// Along each line, a fixed position is a footprint vertex or an intersection of a vertical and a horizontal side line.
/// Every rectangle corner is such an intersection. Realized values keep the exact order of every crossing and every
/// fixed position. Exactly equal positions share one value, and a crossing stays strictly inside the gap between the
/// fixed positions that bound it. So a crossing lies on the same side of every side line as its exact point, and it
/// never coincides with a crossing on a perpendicular line. A crossing of an interior edge takes the double nearest its
/// exact position. A crossing of a contour edge, which only one triangle uses, takes the nearest double on the
/// footprint's side of that edge, so the side line keeps every representable point of the footprint and no point
/// outside it. Either way a crossing moves only as far as that order requires. When two neighbors are one ulp apart,
/// no double fits strictly between them, so the crossing takes the nearer neighbor. That neighbor is a fixed position or
/// another crossing, at most one ulp away, so every crossing is kept.
struct RoomArchitecturalACTCrossingTable {
    typealias Point = RoomArchitecturalPlanPoint
    typealias Rectangle = RoomArchitecturalACTPlanClip.Rectangle
    private typealias Expansion = RoomClearanceExactArithmetic.Expansion

    /// A footprint edge with its endpoints in lexicographic order, as clipping reads it.
    private struct Segment {
        let first: Point
        let second: Point

        init(_ start: Point, _ end: Point) {
            if (start.x, start.z) <= (end.x, end.z) {
                first = start
                second = end
            } else {
                first = end
                second = start
            }
        }
    }

    /// One realized crossing: the line it lies on and the edge it crosses.
    private struct Key: Hashable {
        let vertical: Bool
        let line: UInt64
        let firstX: UInt64
        let firstZ: UInt64
        let secondX: UInt64
        let secondZ: UInt64

        init(vertical: Bool, value: Double, segment: Segment) {
            self.vertical = vertical
            line = foldedBits(value)
            firstX = foldedBits(segment.first.x)
            firstZ = foldedBits(segment.first.z)
            secondX = foldedBits(segment.second.x)
            secondZ = foldedBits(segment.second.z)
        }
    }

    /// A position on one line. A fixed position is a footprint vertex or a side intersection. A crossing is the exact
    /// position of an edge, as a numerator over a positive denominator. `toward` is the direction along the line in
    /// which the footprint lies past a contour crossing, +1 or -1, and 0 for an interior edge.
    private enum Entry {
        case fixed(Double)
        case crossing(numerator: Expansion, denominator: Expansion, key: Key, toward: Int)
    }

    /// A contour edge in the winding of the triangle that uses it, so the footprint lies on its left.
    struct ContourEdge {
        let start: Point
        let end: Point
    }

    private let name: String
    private var realized: [Key: Double] = [:]
    private var contour: [[UInt64]: ContourEdge] = [:]

    private init(name: String) {
        self.name = name
    }

    /// Realizes every crossing of an edge of `triangles` with a side line of `rectangles`.
    init(triangles: [[Point]], rectangles: [Rectangle], name: String) {
        var segments: [Segment] = []
        var segmentUses: [[UInt64]: Int] = [:]
        var windings: [[UInt64]: ContourEdge] = [:]
        for triangle in triangles {
            for index in triangle.indices {
                let start = triangle[index]
                let end = triangle[(index + 1) % triangle.count]
                let segment = Segment(start, end)
                let identity = Self.identity(segment)
                if segmentUses[identity] == nil {
                    segments.append(segment)
                    windings[identity] = ContourEdge(start: start, end: end)
                }
                segmentUses[identity, default: 0] += 1
            }
        }
        // An edge that one triangle uses bounds the footprint, and an edge that two triangles share is interior.
        let contour = windings.filter { segmentUses[$0.key] == 1 }

        // The side lines, each once: vertical lines at x = value and horizontal lines at z = value.
        var verticalLines: [UInt64: Double] = [:]
        var horizontalLines: [UInt64: Double] = [:]
        for rectangle in rectangles {
            verticalLines[foldedBits(rectangle.minX)] = rectangle.minX
            verticalLines[foldedBits(rectangle.maxX)] = rectangle.maxX
            horizontalLines[foldedBits(rectangle.minZ)] = rectangle.minZ
            horizontalLines[foldedBits(rectangle.maxZ)] = rectangle.maxZ
        }

        // Fixed positions, bucketed by the line they lie on: the heights on each vertical line and the widths on each
        // horizontal line. Footprint vertices are fixed, and so is every intersection of a vertical and a horizontal side
        // line, which includes each rectangle corner. A crossing on one line therefore never coincides with a crossing
        // on a perpendicular line.
        var heightsOnVertical: [UInt64: [Double]] = [:]
        var widthsOnHorizontal: [UInt64: [Double]] = [:]
        var fixedPoints = Set<[UInt64]>()
        func addFixed(_ point: Point) {
            guard fixedPoints.insert([foldedBits(point.x), foldedBits(point.z)]).inserted else {
                return
            }
            heightsOnVertical[foldedBits(point.x), default: []].append(point.z)
            widthsOnHorizontal[foldedBits(point.z), default: []].append(point.x)
        }
        for triangle in triangles {
            for point in triangle {
                addFixed(point)
            }
        }
        for vertical in verticalLines.values.sorted() {
            for horizontal in horizontalLines.values.sorted() {
                addFixed(Point(x: vertical, z: horizontal))
            }
        }

        var table = RoomArchitecturalACTCrossingTable(name: name)
        table.contour = contour
        for (key, value) in verticalLines.sorted(by: { $0.key < $1.key }) {
            table.realizeLine(vertical: true, value: value, fixed: heightsOnVertical[key] ?? [], segments: segments)
        }
        for (key, value) in horizontalLines.sorted(by: { $0.key < $1.key }) {
            table.realizeLine(vertical: false, value: value, fixed: widthsOnHorizontal[key] ?? [], segments: segments)
        }
        self = table
    }

    /// The contour edge between `first` and `second` in its triangle's winding, or nil for an interior edge.
    func contourEdge(_ first: Point, _ second: Point) -> ContourEdge? {
        contour[Self.identity(Segment(first, second))]
    }

    /// The direction along a side line, +1 or -1, in which the footprint lies past the crossing of `edge`. The line is
    /// `x = value` when `vertical`, and `z = value` otherwise. The footprint is on the left of the edge.
    static func inward(_ edge: ContourEdge, vertical: Bool) -> Int {
        if vertical {
            return edge.end.x > edge.start.x ? 1 : -1
        }
        return edge.end.z < edge.start.z ? 1 : -1
    }

    private static func identity(_ segment: Segment) -> [UInt64] {
        [foldedBits(segment.first.x), foldedBits(segment.first.z), foldedBits(segment.second.x), foldedBits(segment.second.z)]
    }

    /// The coordinate along the line where the edge from `first` to `second` crosses it, as realized. The line is
    /// `x = value` when `vertical`, and `z = value` otherwise. Throws when the pair was never realized.
    func along(_ first: Point, _ second: Point, vertical: Bool, value: Double) throws -> Double {
        let key = Key(vertical: vertical, value: value, segment: Segment(first, second))
        guard let position = realized[key] else {
            throw RoomNeutralMeshError.invalidMesh(name: name, reason: "footprint crossing has no realized position")
        }
        return position
    }

    /// Realizes the crossings of one line and stores them. Only the edges that strictly cross the line contribute.
    private mutating func realizeLine(vertical: Bool, value: Double, fixed: [Double], segments: [Segment]) {
        var entries: [Entry] = fixed.map { Entry.fixed($0) }
        for segment in segments {
            let crosses = vertical
                ? segment.first.x < value && value < segment.second.x
                : (segment.first.z < value && value < segment.second.z) || (segment.second.z < value && value < segment.first.z)
            guard crosses else {
                continue
            }
            let exact = Self.quotient(segment.first, segment.second, vertical: vertical, value: value)
            entries.append(.crossing(
                numerator: exact.numerator,
                denominator: exact.denominator,
                key: Key(vertical: vertical, value: value, segment: segment),
                toward: contour[Self.identity(segment)].map { Self.inward($0, vertical: vertical) } ?? 0
            ))
        }
        let values = Self.realize(entries)
        for (index, entry) in entries.enumerated() {
            if case let .crossing(_, _, key, _) = entry {
                realized[key] = values[index]
            }
        }
    }

    /// The exact coordinate along the line where the segment from `first` to `second` meets it, as a numerator over a
    /// positive denominator. The line is `x = value` when `vertical`, and `z = value` otherwise.
    static func quotient(
        _ first: Point,
        _ second: Point,
        vertical: Bool,
        value: Double
    ) -> (numerator: RoomClearanceExactArithmetic.Expansion, denominator: RoomClearanceExactArithmetic.Expansion) {
        typealias Exact = RoomClearanceExactArithmetic
        // The coordinate along the line is z for a vertical line and x for a horizontal one.
        let alongStart = vertical ? first.z : first.x
        let alongEnd = vertical ? second.z : second.x
        let acrossStart = vertical ? first.x : first.z
        let acrossEnd = vertical ? second.x : second.z
        // along = (alongStart * span + (alongEnd - alongStart) * (value - acrossStart)) / span, all exact.
        let span = Exact.difference(Exact.expansion(acrossEnd), Exact.expansion(acrossStart))
        let offset = Exact.difference(Exact.expansion(value), Exact.expansion(acrossStart))
        let numerator = Exact.sum(
            Exact.product(Exact.expansion(alongStart), span),
            Exact.product(Exact.difference(Exact.expansion(alongEnd), Exact.expansion(alongStart)), offset)
        )
        guard Exact.sign(span) < 0 else {
            return (numerator, span)
        }
        return (Exact.negated(numerator), Exact.negated(span))
    }

    /// The realized value of every entry, aligned with `entries`. Entries are sorted by exact position. A fixed position
    /// keeps its double, and each group of exactly equal positions shares one value. A contour crossing group keeps its
    /// exact inward double without being pushed outward by neighboring fixed positions. An interior crossing group takes
    /// the nearest double, clamped between neighboring fixed positions and contour bounds so it never moves outside the
    /// footprint or collapses onto a bounding fixed position when an intervening double exists.
    private static func realize(_ entries: [Entry]) -> [Double] {
        let order = entries.indices.sorted { compare(entries[$0], entries[$1]) < 0 }
        struct Group {
            let range: Range<Int>
            let fixed: Double?
            let contourToward: Int
            let target: Double
        }
        var groups: [Group] = []
        var start = 0
        while start < order.count {
            var end = start + 1
            while end < order.count, compare(entries[order[start]], entries[order[end]]) == 0 {
                end += 1
            }
            let slice = order[start..<end]
            let fixedInGroup = slice.compactMap { index -> Double? in
                if case let .fixed(value) = entries[index] {
                    return value
                }
                return nil
            }.first
            if let fixed = fixedInGroup {
                groups.append(Group(range: start..<end, fixed: fixed, contourToward: 0, target: fixed))
            } else {
                guard case let .crossing(numerator, denominator, _, toward) = entries[order[start]] else {
                    preconditionFailure("a group without a fixed position holds crossings")
                }
                // Distinct edges cross at one exact position only where they meet. If their sides disagree there, the
                // group takes the nearest double.
                let agreed = slice.allSatisfy { index in
                    if case let .crossing(_, _, _, other) = entries[index] {
                        return other == toward
                    }
                    return false
                }
                let effectiveToward = agreed ? toward : 0
                let target = directedQuotient(numerator, denominator, toward: effectiveToward)
                groups.append(Group(range: start..<end, fixed: nil, contourToward: effectiveToward, target: target))
            }
            start = end
        }

        // Backward pass: next fixed position and tightest upper bound from fixed or downward-directed contour crossings.
        var nextFixed = [Double?](repeating: nil, count: groups.count + 1)
        var nextUpper = [Double?](repeating: nil, count: groups.count + 1)
        for g in groups.indices.reversed() {
            let group = groups[g]
            nextFixed[g] = group.fixed ?? nextFixed[g + 1]
            if let fixed = group.fixed {
                nextUpper[g] = min(fixed, nextUpper[g + 1] ?? Double.infinity)
            } else if group.contourToward < 0 {
                nextUpper[g] = min(group.target, nextUpper[g + 1] ?? Double.infinity)
            } else {
                nextUpper[g] = nextUpper[g + 1]
            }
        }

        var values = [Double](repeating: 0, count: entries.count)
        var previous: Double?
        var previousFixed: Double?
        var previousRequiresStrictStep = false
        for g in groups.indices {
            let group = groups[g]
            let value: Double
            if let fixed = group.fixed {
                value = fixed
                previousFixed = fixed
            } else if group.contourToward != 0 {
                // Contour crossings always keep their exact inward double and are never pushed outward.
                value = group.target
            } else {
                // Interior crossing: stay inside contour bounds and strictly off fixed/prior-interior bounds when possible.
                let orderLower = previous ?? -Double.infinity
                let orderUpper = nextUpper[g + 1] ?? Double.infinity
                let strictLower = max(
                    previousFixed.map(\.nextUp) ?? -Double.infinity,
                    previousRequiresStrictStep ? (previous.map(\.nextUp) ?? -Double.infinity) : orderLower
                )
                let strictUpper = min(
                    nextFixed[g + 1].map(\.nextDown) ?? Double.infinity,
                    orderUpper
                )
                if strictLower <= strictUpper {
                    value = min(max(group.target, strictLower), strictUpper)
                } else if orderLower <= orderUpper {
                    value = min(max(group.target, orderLower), orderUpper)
                } else {
                    value = min(max(group.target, previousFixed ?? -Double.infinity), nextFixed[g + 1] ?? Double.infinity)
                }
            }
            let stored = foldedZero(value)
            for position in group.range {
                values[order[position]] = stored
            }
            if let prev = previous {
                if stored > prev {
                    previous = stored
                    previousRequiresStrictStep = (group.contourToward == 0)
                } else if stored == prev, group.contourToward == 0 {
                    previousRequiresStrictStep = true
                }
            } else {
                previous = stored
                previousRequiresStrictStep = (group.contourToward == 0)
            }
        }
        return values
    }

    /// The sign of the exact difference between two positions on one line.
    private static func compare(_ lhs: Entry, _ rhs: Entry) -> Int {
        typealias Exact = RoomClearanceExactArithmetic
        switch (lhs, rhs) {
        case let (.fixed(a), .fixed(b)):
            return a < b ? -1 : (a > b ? 1 : 0)
        case let (.fixed(a), .crossing(numerator, denominator, _, _)):
            return Exact.sign(Exact.difference(Exact.product(Exact.expansion(a), denominator), numerator))
        case let (.crossing(numerator, denominator, _, _), .fixed(b)):
            return Exact.sign(Exact.difference(numerator, Exact.product(Exact.expansion(b), denominator)))
        case let (.crossing(n1, d1, _, _), .crossing(n2, d2, _, _)):
            return Exact.sign(Exact.difference(Exact.product(n1, d2), Exact.product(n2, d1)))
        }
    }

    /// The double nearest to the exact quotient `numerator / denominator` in `direction`: the smallest double at or
    /// above it for +1, the largest at or below it for -1, and the nearest with ties to even for 0. The denominator
    /// must be nonzero.
    static func directedQuotient(
        _ numerator: RoomClearanceExactArithmetic.Expansion,
        _ denominator: RoomClearanceExactArithmetic.Expansion,
        toward direction: Int
    ) -> Double {
        typealias Exact = RoomClearanceExactArithmetic
        let nearest = correctlyRoundedQuotient(numerator, denominator)
        guard direction != 0 else {
            return nearest
        }
        // The sign of nearest - n / d, from nearest * d - n with the denominator made positive.
        let positive = Exact.sign(denominator) > 0
        let n = positive ? numerator : Exact.negated(numerator)
        let d = positive ? denominator : Exact.negated(denominator)
        let side = Exact.sign(Exact.difference(Exact.product(Exact.expansion(nearest), d), n))
        if direction > 0, side < 0 {
            return nearest.nextUp
        }
        if direction < 0, side > 0 {
            return nearest.nextDown
        }
        return nearest
    }

    /// The double nearest to the exact quotient `numerator / denominator`, with ties to even. The denominator must be
    /// nonzero. A quotient of two rounded values can land on the wrong side of a midpoint, so the result is checked
    /// against each midpoint with exact arithmetic.
    static func correctlyRoundedQuotient(
        _ numerator: RoomClearanceExactArithmetic.Expansion,
        _ denominator: RoomClearanceExactArithmetic.Expansion
    ) -> Double {
        typealias Exact = RoomClearanceExactArithmetic
        let denominatorSign = Exact.sign(denominator)
        precondition(denominatorSign != 0, "a crossing has a nonzero denominator")
        // A negative denominator flips both operands, which keeps the quotient and makes the denominator positive.
        let n = denominatorSign > 0 ? numerator : Exact.negated(numerator)
        let d = denominatorSign > 0 ? denominator : Exact.negated(denominator)
        let doubled = Exact.sum(n, n)
        // The sign of n / d - (lower + upper) / 2. Because d is positive, this is the sign of 2n - (lower + upper) d.
        func side(_ lower: Double, _ upper: Double) -> Int {
            let midpoint = Exact.sum(Exact.expansion(lower), Exact.expansion(upper))
            return Exact.sign(Exact.difference(doubled, Exact.product(midpoint, d)))
        }
        var quotient = Exact.rounded(n) / Exact.rounded(d)
        while true {
            let upper = quotient.nextUp
            let above = side(quotient, upper)
            if above > 0 {
                quotient = upper
                continue
            }
            if above == 0 {
                return evenNeighbor(quotient, upper)
            }
            let lower = quotient.nextDown
            let below = side(lower, quotient)
            if below < 0 {
                quotient = lower
                continue
            }
            return below == 0 ? evenNeighbor(lower, quotient) : quotient
        }
    }

    /// Of two adjacent doubles, the one whose significand ends in a zero bit. Rounding to nearest with ties to even
    /// picks that one at an exact midpoint.
    private static func evenNeighbor(_ lower: Double, _ upper: Double) -> Double {
        lower.significandBitPattern % 2 == 0 ? lower : upper
    }
}

/// The bit pattern of a coordinate, with negative zero folded into zero, so equal coordinates share one key.
private func foldedBits(_ value: Double) -> UInt64 {
    foldedZero(value).bitPattern
}

/// Negative zero becomes zero. Every other value is unchanged.
private func foldedZero(_ value: Double) -> Double {
    value == 0 ? 0 : value
}
