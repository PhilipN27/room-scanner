import Foundation

/// Tee runs of an ACT ceiling, planned from the axis-aligned edges of its tile pieces.
///
/// Each tile edge becomes a tee run. A main runs along z at a fixed x within one row band, and a cross runs along x
/// at a fixed z within one column band. Runs on the same line and band merge, so one tile seam carries one member.
/// A main that no other main continues through reaches past that end by the member's half-width, so the corner
/// where it stops is still carried. Parallel members on lines closer than twice the half-width split the gap between
/// their lines at its midpoint where their runs overlap, so each strip they share is occupied once. A cross gives up
/// the span of every main whose footprint it would enter, so the members of one kind meet at faces rather than
/// overlapping in volume.
struct RoomArchitecturalACTTeeLayout {
    /// One run. `line` is its fixed coordinate, and `lower` through `upper` is its extent along the run.
    struct Run: Equatable {
        let line: Double
        let lower: Double
        let upper: Double
    }

    /// A run and the breadth it occupies across its line, from `breadthLower` through `breadthUpper`.
    struct Member: Equatable {
        let run: Run
        let breadthLower: Double
        let breadthUpper: Double
    }

    /// The mains and crosses for one member half-width, each list in a stable order.
    struct Plan: Equatable {
        let mains: [Member]
        let crosses: [Member]
    }

    /// Edge coordinates closer than this are the same line, and runs shorter than this are dropped, in meters.
    static let tolerance = 1e-9

    private var mainRuns = RunSet()
    private var crossRuns = RunSet()

    /// Records the axis-aligned edges of the boundary `rings` of one tile piece cut from row `row` and column `column`.
    mutating func record(_ rings: [[RoomArchitecturalPlanPoint]], column: Int, row: Int) {
        for ring in rings {
            for index in ring.indices {
                let start = ring[index]
                let end = ring[(index + 1) % ring.count]
                let alongX = abs(start.x - end.x) > Self.tolerance
                let alongZ = abs(start.z - end.z) > Self.tolerance
                if !alongX, alongZ {
                    mainRuns.add(line: start.x, band: row, lower: min(start.z, end.z), upper: max(start.z, end.z))
                } else if !alongZ, alongX {
                    crossRuns.add(line: start.z, band: column, lower: min(start.x, end.x), upper: max(start.x, end.x))
                }
            }
        }
    }

    /// The mains and crosses for members of half-width `halfWidth`.
    func plan(halfWidth: Double) -> Plan {
        let mains = Self.allocated(extendedMains(reach: halfWidth), halfWidth: halfWidth)
        let crosses = Self.allocated(crossRuns.runs(), halfWidth: halfWidth).flatMap { cross in
            Self.trimmed(cross, against: mains).map { span in
                Member(
                    run: Run(line: cross.run.line, lower: span.lower, upper: span.upper),
                    breadthLower: cross.breadthLower,
                    breadthUpper: cross.breadthUpper
                )
            }
        }
        return Plan(mains: mains, crosses: crosses)
    }

    /// The spans of `cross` that remain after removing, for each main whose extent along the run overlaps the cross
    /// member's breadth, the breadth that main occupies across its line.
    static func trimmed(_ cross: Member, against mains: [Member]) -> [(lower: Double, upper: Double)] {
        var cuts: [(lower: Double, upper: Double)] = []
        for main in mains where main.run.lower < cross.breadthUpper && main.run.upper > cross.breadthLower {
            cuts.append((main.breadthLower, main.breadthUpper))
        }
        cuts.sort { $0.lower < $1.lower }
        var spans: [(lower: Double, upper: Double)] = []
        var cursor = cross.run.lower
        for cut in cuts where cursor < cross.run.upper {
            if cut.lower > cursor {
                spans.append((cursor, min(cut.lower, cross.run.upper)))
            }
            cursor = max(cursor, cut.upper)
        }
        if cursor < cross.run.upper {
            spans.append((cursor, cross.run.upper))
        }
        return spans.filter { $0.upper - $0.lower > Self.tolerance }
    }

    /// The breadth of each run. A run whose extent overlaps a parallel run on a line closer than twice `halfWidth`
    /// stops at the midpoint between the two lines, so the strip they share belongs to one of them. Runs without
    /// that overlap keep their full breadth.
    private static func allocated(_ runs: [Run], halfWidth: Double) -> [Member] {
        let reach = 2 * halfWidth
        let order = runs.indices.sorted { runs[$0].line < runs[$1].line }
        var members = runs.map { Member(run: $0, breadthLower: $0.line - halfWidth, breadthUpper: $0.line + halfWidth) }
        for (position, index) in order.enumerated() {
            let run = runs[index]
            var lower = run.line - halfWidth
            var upper = run.line + halfWidth
            // Lines are sorted, so the first line beyond the reach ends the search on that side.
            for neighbor in order[..<position].reversed() {
                let other = runs[neighbor]
                guard run.line - other.line < reach else {
                    break
                }
                if other.line < run.line, overlaps(run, other) {
                    lower = max(lower, (other.line + run.line) / 2)
                }
            }
            for neighbor in order[(position + 1)...] {
                let other = runs[neighbor]
                guard other.line - run.line < reach else {
                    break
                }
                if other.line > run.line, overlaps(run, other) {
                    upper = min(upper, (run.line + other.line) / 2)
                }
            }
            members[index] = Member(run: run, breadthLower: lower, breadthUpper: upper)
        }
        return members
    }

    /// True when two runs share more than a tolerance of extent along their common direction.
    private static func overlaps(_ first: Run, _ second: Run) -> Bool {
        min(first.upper, second.upper) - max(first.lower, second.lower) > Self.tolerance
    }

    /// Mains in their recorded order. A main end that no other main on the same line shares is extended by `reach`.
    private func extendedMains(reach: Double) -> [Run] {
        let runs = mainRuns.runs()
        let order = runs.indices.sorted { first, second in
            if runs[first].line != runs[second].line {
                return runs[first].line < runs[second].line
            }
            return runs[first].lower < runs[second].lower
        }
        var extended = runs
        for (position, index) in order.enumerated() {
            let run = runs[index]
            let below = position > 0 ? runs[order[position - 1]] : nil
            let above = position + 1 < order.count ? runs[order[position + 1]] : nil
            let continuesBelow = below.map {
                abs($0.line - run.line) <= Self.tolerance && abs($0.upper - run.lower) <= Self.tolerance
            } ?? false
            let continuesAbove = above.map {
                abs($0.line - run.line) <= Self.tolerance && abs($0.lower - run.upper) <= Self.tolerance
            } ?? false
            extended[index] = Run(
                line: run.line,
                lower: continuesBelow ? run.lower : run.lower - reach,
                upper: continuesAbove ? run.upper : run.upper + reach
            )
        }
        return extended
    }
}

/// Runs grouped by fixed line and band. Groups keep their insertion order until `runs()` sorts them.
private struct RunSet {
    private struct Key: Hashable {
        let line: Int
        let band: Int
    }

    private var lines = LineClusters()
    private var order: [Key] = []
    private var spans: [Key: [(lower: Double, upper: Double)]] = [:]

    mutating func add(line value: Double, band: Int, lower: Double, upper: Double) {
        let key = Key(line: lines.index(of: value), band: band)
        if spans[key] == nil {
            order.append(key)
            spans[key] = []
        }
        spans[key]?.append((lower, upper))
    }

    /// Runs sorted by line, then band, with overlapping spans of one group merged.
    func runs() -> [RoomArchitecturalACTTeeLayout.Run] {
        let keys = order.sorted { first, second in
            let a = lines.values[first.line]
            let b = lines.values[second.line]
            return a != b ? a < b : first.band < second.band
        }
        var result: [RoomArchitecturalACTTeeLayout.Run] = []
        for key in keys {
            var merged: [(lower: Double, upper: Double)] = []
            for span in (spans[key] ?? []).sorted(by: { $0.lower < $1.lower }) {
                if let last = merged.last, span.lower <= last.upper + RoomArchitecturalACTTeeLayout.tolerance {
                    merged[merged.count - 1].upper = max(last.upper, span.upper)
                } else {
                    merged.append(span)
                }
            }
            for span in merged where span.upper - span.lower > RoomArchitecturalACTTeeLayout.tolerance {
                result.append(
                    RoomArchitecturalACTTeeLayout.Run(line: lines.values[key.line], lower: span.lower, upper: span.upper)
                )
            }
        }
        return result
    }
}

/// Assigns one index to each line coordinate, merging values within `RoomArchitecturalACTTeeLayout.tolerance`.
private struct LineClusters {
    private(set) var values: [Double] = []

    mutating func index(of value: Double) -> Int {
        if let existing = values.firstIndex(where: { abs($0 - value) <= RoomArchitecturalACTTeeLayout.tolerance }) {
            return existing
        }
        values.append(value)
        return values.count - 1
    }
}
