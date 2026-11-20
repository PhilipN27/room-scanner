import Foundation

/// Tee runs of an ACT ceiling, planned from the axis-aligned edges of its tile pieces.
///
/// Each tile edge becomes a tee run. A main runs along z at a fixed x within one row band, and a cross runs along x
/// at a fixed z within one column band. Runs on the same line and band merge, so one tile seam carries one member.
/// A main that no other main continues through reaches past that end by the member's half-width, so the corner
/// where it stops is still carried. A cross gives up the span of every main whose footprint it would enter, so the
/// members of one kind meet at faces rather than overlapping in volume.
struct RoomArchitecturalACTTeeLayout {
    /// One run. `line` is its fixed coordinate, and `lower` through `upper` is its extent along the run.
    struct Run: Equatable {
        let line: Double
        let lower: Double
        let upper: Double
    }

    /// The mains and crosses for one member half-width, each list in a stable order.
    struct Plan: Equatable {
        let mains: [Run]
        let crosses: [Run]
    }

    /// Edge coordinates closer than this are the same line, and runs shorter than this are dropped, in meters.
    static let tolerance = 1e-9

    private var mainRuns = RunSet()
    private var crossRuns = RunSet()

    /// Records the axis-aligned edges of one tile piece cut from row `row` and column `column`.
    mutating func record(_ piece: RoomArchitecturalACTPlanClip.Piece, column: Int, row: Int) {
        for ring in [piece.outer] + piece.holes {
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
        let mains = extendedMains(reach: halfWidth)
        let crosses = crossRuns.runs().flatMap { cross in
            Self.trimmed(cross, against: mains, halfWidth: halfWidth).map { span in
                Run(line: cross.line, lower: span.lower, upper: span.upper)
            }
        }
        return Plan(mains: mains, crosses: crosses)
    }

    /// The spans of `cross` that remain after removing, for each main whose z-extent overlaps the cross
    /// member's band, the main's band of half-width `halfWidth` around its x.
    static func trimmed(
        _ cross: Run,
        against mains: [Run],
        halfWidth: Double
    ) -> [(lower: Double, upper: Double)] {
        var cuts: [(lower: Double, upper: Double)] = []
        for main in mains where main.lower < cross.line + halfWidth && main.upper > cross.line - halfWidth {
            cuts.append((main.line - halfWidth, main.line + halfWidth))
        }
        cuts.sort { $0.lower < $1.lower }
        var spans: [(lower: Double, upper: Double)] = []
        var cursor = cross.lower
        for cut in cuts where cursor < cross.upper {
            if cut.lower > cursor {
                spans.append((cursor, min(cut.lower, cross.upper)))
            }
            cursor = max(cursor, cut.upper)
        }
        if cursor < cross.upper {
            spans.append((cursor, cross.upper))
        }
        return spans.filter { $0.upper - $0.lower > Self.tolerance }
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
