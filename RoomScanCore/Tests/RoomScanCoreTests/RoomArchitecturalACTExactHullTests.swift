import Foundation
import XCTest
@testable import RoomScanCore

/// Round-12 follow-up exact representable-hull oracles for ACT tiles.
///
/// Every oracle checks authored membership, exact positive area, representable interior hulls, and the narrow approved
/// zero-hull exception directly from the declared outline and emitted top faces using exact predicates. None of these
/// helpers reuses `RoomArchitecturalACTPlanClip` or `RoomArchitecturalACTCrossingTable`.
final class RoomArchitecturalACTExactHullTests: XCTestCase {
    private typealias Fixtures = NeutralPolygonFixtures
    private typealias Point = RoomArchitecturalPlanPoint

    private let elevation = 2.7432
    private let pitch = 0.6096

    private func pt(_ x: Double, _ z: Double) -> Point {
        Point(x: x, z: z)
    }

    private func swapped(_ point: Point) -> Point {
        pt(point.z, point.x)
    }

    private func stepped(_ value: Double, _ steps: Int) -> Double {
        var result = value
        for _ in 0..<abs(steps) {
            result = steps > 0 ? result.nextUp : result.nextDown
        }
        return result
    }

    private func nudged(_ base: Double, _ steps: Int) -> Double {
        min(max(stepped(base, steps), 0), 2 * pitch)
    }

    private func exactOrientation(_ a: Point, _ b: Point, _ c: Point) -> Int {
        RoomClearanceExactPredicates.orientation(
            RoomClearanceExactPoint(a),
            RoomClearanceExactPoint(b),
            RoomClearanceExactPoint(c)
        )
    }

    private func shoelaceDoubledArea(_ polygon: [Point]) -> Double {
        var doubled = 0.0
        for index in polygon.indices {
            let a = polygon[index]
            let b = polygon[(index + 1) % polygon.count]
            doubled += a.x * b.z - b.x * a.z
        }
        return doubled
    }

    private func counterclockwise(_ polygon: [Point]) -> [Point] {
        shoelaceDoubledArea(polygon) >= 0 ? polygon : Array(polygon.reversed())
    }

    private func triangulated(_ quad: [Point]) -> [[Point]] {
        let splits: [[[Point]]] = [
            [[quad[0], quad[1], quad[2]], [quad[0], quad[2], quad[3]]],
            [[quad[1], quad[2], quad[3]], [quad[1], quad[3], quad[0]]]
        ]
        for split in splits where split.allSatisfy({ exactOrientation($0[0], $0[1], $0[2]) > 0 }) {
            return split
        }
        return []
    }

    private func tiles(_ outline: [Point]) throws -> [RoomArchitecturalShellComponent] {
        let ceiling = RoomArchitecturalCeiling(
            id: try Fixtures.identifier("ceiling.act"),
            variant: .actTwoByTwo,
            footprint: try Fixtures.footprint(outline, holes: []),
            elevationMeters: elevation,
            gridPitch: .twoByTwo,
            materialID: try Fixtures.identifier("mat.test.finish")
        )
        return try RoomArchitecturalShellMeshes.ceiling(ceiling).filter { $0.kind == .actTile }
    }

    private func topTriangles(_ tiles: [RoomArchitecturalShellComponent]) -> [[Point]] {
        var result: [[Point]] = []
        for tile in tiles {
            for triangle in Fixtures.allTriangles(tile.mesh) where Fixtures.faceNormal(tile.mesh, triangle).y > 0.5 {
                let corners = [triangle.0, triangle.1, triangle.2].map {
                    pt(tile.mesh.positions[$0].x, tile.mesh.positions[$0].z)
                }
                let sign = exactOrientation(corners[0], corners[1], corners[2])
                if sign > 0 {
                    result.append(corners)
                } else if sign < 0 {
                    result.append([corners[0], corners[2], corners[1]])
                }
            }
        }
        return result
    }

    private func cellTop(_ tiles: [RoomArchitecturalShellComponent], column: Int, row: Int) -> [[Point]] {
        topTriangles(tiles.filter { $0.mesh.name.hasPrefix("ceiling.act.tile.\(column).\(row).") })
    }

    private func contains(_ point: Point, _ polygon: [Point]) -> Bool {
        if polygon.count == 3 {
            let a = polygon[0], b = polygon[1], c = polygon[2]
            guard point.x >= min(a.x, min(b.x, c.x)), point.x <= max(a.x, max(b.x, c.x)),
                  point.z >= min(a.z, min(b.z, c.z)), point.z <= max(a.z, max(b.z, c.z)) else {
                return false
            }
            return exactOrientation(a, b, point) >= 0
                && exactOrientation(b, c, point) >= 0
                && exactOrientation(c, a, point) >= 0
        }
        return polygon.indices.allSatisfy { index in
            exactOrientation(polygon[index], polygon[(index + 1) % polygon.count], point) >= 0
        }
    }

    private func covered(_ point: Point, _ triangles: [[Point]]) -> Bool {
        triangles.contains { contains(point, $0) }
    }

    private func separatesByEdge(_ polygon: [Point], _ other: [Point]) -> Bool {
        polygon.indices.contains { index in
            let a = polygon[index]
            let b = polygon[(index + 1) % polygon.count]
            return other.allSatisfy { exactOrientation(a, b, $0) <= 0 }
        }
    }

    private func sharesPositiveArea(_ first: [Point], _ second: [Point]) -> Bool {
        !separatesByEdge(first, second) && !separatesByEdge(second, first)
    }

    private func assertNoPositiveOverlap(
        _ triangles: [[Point]],
        label: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        var overlaps: [String] = []
        for i in triangles.indices {
            for j in triangles.indices where j > i && sharesPositiveArea(triangles[i], triangles[j]) {
                overlaps.append("\(triangles[i]) and \(triangles[j])")
            }
        }
        XCTAssertTrue(
            overlaps.isEmpty,
            "\(label): \(overlaps.count) positive overlap(s), first \(overlaps.prefix(1))",
            file: file,
            line: line
        )
    }

    private func assertClosed(
        _ tiles: [RoomArchitecturalShellComponent],
        label: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        for tile in tiles {
            let report = RoomNeutralMeshValidator.closedSolidReport(tile.mesh)
            XCTAssertTrue(
                report.isClosedManifold && report.isOutwardOriented,
                "\(label): \(tile.mesh.name) is not a closed outward solid",
                file: file,
                line: line
            )
        }
    }

    private struct ModuleCell {
        let column: Int
        let row: Int
        let minX: Double
        let maxX: Double
        let minZ: Double
        let maxZ: Double

        var ring: [Point] {
            [Point(x: minX, z: minZ), Point(x: maxX, z: minZ), Point(x: maxX, z: maxZ), Point(x: minX, z: maxZ)]
        }

        func strictlyContains(_ point: Point) -> Bool {
            point.x > minX && point.x < maxX && point.z > minZ && point.z < maxZ
        }
    }

    private var moduleCells: [ModuleCell] {
        let p = pitch
        return [
            ModuleCell(column: 0, row: 0, minX: 0, maxX: p, minZ: 0, maxZ: p),
            ModuleCell(column: 1, row: 0, minX: p, maxX: 2 * p, minZ: 0, maxZ: p),
            ModuleCell(column: 0, row: 1, minX: 0, maxX: p, minZ: p, maxZ: 2 * p),
            ModuleCell(column: 1, row: 1, minX: p, maxX: 2 * p, minZ: p, maxZ: 2 * p)
        ]
    }

    private struct PointKey: Hashable {
        let x: UInt64
        let z: UInt64

        init(_ point: Point) {
            x = (point.x == 0 ? 0 : point.x).bitPattern
            z = (point.z == 0 ? 0 : point.z).bitPattern
        }
    }

    /// Independent exact oracle for the narrow approved zero-hull exception inside one module cell.
    ///
    /// For each authored triangle whose exact intersection with `cell` has positive area, checks whether any
    /// representable point strictly inside `cell` (or on a non-collinear side) lies in the authored triangle. When all
    /// representable points in `triangle ∩ cell` are collinear on one cell boundary (`z = minZ/maxZ` or `x = minX/maxX`)
    /// with at least two collinear endpoints, returns the unique deterministic lexicographically smallest cell-interior
    /// point one representable step outward from that collinear segment (and inside the triangle's interior diagonal if
    /// present).
    /// Independent exact cell lattice for any outline bounding box, centered on the bounding box at `pitch`.
    private func latticeCells(for quad: [Point]) -> [ModuleCell] {
        let minX = quad.map(\.x).min() ?? 0
        let maxX = quad.map(\.x).max() ?? 0
        let minZ = quad.map(\.z).min() ?? 0
        let maxZ = quad.map(\.z).max() ?? 0
        func cuts(from lo: Double, to hi: Double) -> [Double] {
            let count = Int(((hi - lo) / pitch + 1e-9).rounded(.down))
            guard count >= 1 else { return [lo, hi] }
            let margin = ((hi - lo) - Double(count) * pitch) / 2
            var result: [Double] = [lo]
            if margin > 1e-12 {
                for i in 0...count {
                    result.append(lo + margin + Double(i) * pitch)
                }
                result.append(hi)
            } else {
                let start = (lo + hi) / 2 - Double(count) * pitch / 2
                for i in 1..<count {
                    result.append(start + Double(i) * pitch)
                }
                result.append(hi)
            }
            return result
        }
        let xs = cuts(from: minX, to: maxX)
        let zs = cuts(from: minZ, to: maxZ)
        var cells: [ModuleCell] = []
        for r in 0..<(zs.count - 1) {
            for c in 0..<(xs.count - 1) {
                cells.append(ModuleCell(column: c, row: r, minX: xs[c], maxX: xs[c + 1], minZ: zs[r], maxZ: zs[r + 1]))
            }
        }
        return cells
    }

    private func independentApprovedZeroHullPoints(
        authored: [[Point]],
        quad: [Point],
        cells: [ModuleCell]
    ) -> Set<PointKey> {
        let p = pitch
        var allowed = Set<PointKey>()
        for cell in cells {
            for tri in authored where sharesPositiveArea(cell.ring, tri) {
                // Collect boundary representable points of tri ∩ cell on each of the four sides of cell.
                let zMinPts = boundarySegment(tri: tri, fixedAxis: .z, value: cell.minZ, lo: cell.minX, hi: cell.maxX)
                let zMaxPts = boundarySegment(tri: tri, fixedAxis: .z, value: cell.maxZ, lo: cell.minX, hi: cell.maxX)
                let xMinPts = boundarySegment(tri: tri, fixedAxis: .x, value: cell.minX, lo: cell.minZ, hi: cell.maxZ)
                let xMaxPts = boundarySegment(tri: tri, fixedAxis: .x, value: cell.maxX, lo: cell.minZ, hi: cell.maxZ)

                // Check whether any representable point exists STRICTLY inside the cell 1 ulp inside each side
                // (excluding points that lie on the perpendicular boundary sides themselves).
                let hasNearZMin = cell.minZ.nextUp < cell.maxZ && cell.minX.nextUp <= cell.maxX.nextDown
                    && boundarySegment(tri: tri, fixedAxis: .z, value: cell.minZ.nextUp, lo: cell.minX.nextUp, hi: cell.maxX.nextDown) != nil
                let hasNearZMax = cell.maxZ.nextDown > cell.minZ && cell.minX.nextUp <= cell.maxX.nextDown
                    && boundarySegment(tri: tri, fixedAxis: .z, value: cell.maxZ.nextDown, lo: cell.minX.nextUp, hi: cell.maxX.nextDown) != nil
                let hasNearXMin = cell.minX.nextUp < cell.maxX && cell.minZ.nextUp <= cell.maxZ.nextDown
                    && boundarySegment(tri: tri, fixedAxis: .x, value: cell.minX.nextUp, lo: cell.minZ.nextUp, hi: cell.maxZ.nextDown) != nil
                let hasNearXMax = cell.maxX.nextDown > cell.minX && cell.minZ.nextUp <= cell.maxZ.nextDown
                    && boundarySegment(tri: tri, fixedAxis: .x, value: cell.maxX.nextDown, lo: cell.minZ.nextUp, hi: cell.maxZ.nextDown) != nil

                if hasNearZMin || hasNearZMax || hasNearXMin || hasNearXMax {
                    continue
                }
                // Check whether representable points span two distinct lines (positive hull).
                var extreme: [Point] = []
                for seg in [zMinPts, zMaxPts, xMinPts, xMaxPts].compactMap({ $0 }) {
                    extreme.append(seg.0)
                    extreme.append(seg.1)
                }
                let hasPositiveHull = extreme.count >= 3 && (0..<extreme.count).contains { i in
                    (i + 1..<extreme.count).contains { j in
                        (j + 1..<extreme.count).contains { k in
                            exactOrientation(extreme[i], extreme[j], extreme[k]) != 0
                        }
                    }
                }
                if hasPositiveHull {
                    continue
                }

                // Zero-area representable hull on a cell boundary: identify the unique deterministic lexicographically
                // smallest cell-interior point 1 ulp outward from the collinear segment.
                let contourSet = Set(quad.indices.map { i -> [UInt64] in
                    let a = quad[i], b = quad[(i + 1) % quad.count]
                    let first = (a.x, a.z) <= (b.x, b.z) ? a : b
                    let second = (a.x, a.z) <= (b.x, b.z) ? b : a
                    return [first.x.bitPattern, first.z.bitPattern, second.x.bitPattern, second.z.bitPattern]
                })
                let interiorEdges: [(Point, Point)] = tri.indices.compactMap { i in
                    let a = tri[i], b = tri[(i + 1) % 3]
                    let first = (a.x, a.z) <= (b.x, b.z) ? a : b
                    let second = (a.x, a.z) <= (b.x, b.z) ? b : a
                    let key = [first.x.bitPattern, first.z.bitPattern, second.x.bitPattern, second.z.bitPattern]
                    return contourSet.contains(key) ? nil : (a, b)
                }

                var best: Point?
                if let seg = zMaxPts, seg.0.x < seg.1.x {
                    let zOut = cell.maxZ.nextDown
                    if zOut > cell.minZ, let x = smallestValidAlong(
                        lo: seg.0.x, hi: seg.1.x,
                        cellLo: cell.minX, cellHi: cell.maxX,
                        fixedCoord: zOut, fixedIsZ: true, interiorEdges: interiorEdges
                    ) {
                        best = pt(x, zOut)
                    }
                } else if let seg = zMinPts, seg.0.x < seg.1.x {
                    let zOut = cell.minZ.nextUp
                    if zOut < cell.maxZ, let x = smallestValidAlong(
                        lo: seg.0.x, hi: seg.1.x,
                        cellLo: cell.minX, cellHi: cell.maxX,
                        fixedCoord: zOut, fixedIsZ: true, interiorEdges: interiorEdges
                    ) {
                        best = pt(x, zOut)
                    }
                } else if let seg = xMaxPts, seg.0.z < seg.1.z {
                    let xOut = cell.maxX.nextDown
                    if xOut > cell.minX, let z = smallestValidAlong(
                        lo: seg.0.z, hi: seg.1.z,
                        cellLo: cell.minZ, cellHi: cell.maxZ,
                        fixedCoord: xOut, fixedIsZ: false, interiorEdges: interiorEdges
                    ) {
                        best = pt(xOut, z)
                    }
                } else if let seg = xMinPts, seg.0.z < seg.1.z {
                    let xOut = cell.minX.nextUp
                    if xOut < cell.maxX, let z = smallestValidAlong(
                        lo: seg.0.z, hi: seg.1.z,
                        cellLo: cell.minZ, cellHi: cell.maxZ,
                        fixedCoord: xOut, fixedIsZ: false, interiorEdges: interiorEdges
                    ) {
                        best = pt(xOut, z)
                    }
                }
                if let best {
                    XCTAssertTrue(cell.strictlyContains(best), "approved zero-hull point must be cell-interior")
                    allowed.insert(PointKey(best))
                }
            }
        }
        _ = p
        return allowed
    }

    private enum FixedAxis { case x, z }

    /// Exact representable endpoints of `tri ∩ {coord = value}` clipped to `[lo, hi]` (with `0 <= lo <= hi`), or nil
    /// when empty. Uses 53-step exact orientation binary search on IEEE-754 bit patterns so it is independent of
    /// production clipping and guaranteed O(log D).
    private func boundarySegment(
        tri: [Point],
        fixedAxis: FixedAxis,
        value: Double,
        lo: Double,
        hi: Double
    ) -> (Point, Point)? {
        guard lo <= hi, lo >= 0 else { return nil }
        func makePoint(_ along: Double) -> Point {
            fixedAxis == .z ? pt(along, value) : pt(value, along)
        }
        var lowerBits = (lo == 0 ? 0.0 : lo).bitPattern
        var upperBits = (hi == 0 ? 0.0 : hi).bitPattern
        for i in 0..<3 {
            let a = tri[i], b = tri[(i + 1) % 3]
            let loOk = exactOrientation(a, b, makePoint(Double(bitPattern: lowerBits))) >= 0
            let hiOk = exactOrientation(a, b, makePoint(Double(bitPattern: upperBits))) >= 0
            if loOk && hiOk {
                continue
            }
            if !loOk && !hiOk {
                return nil
            }
            if loOk {
                // Monotone decreasing: find largest bit pattern in [lowerBits, upperBits] with orient >= 0.
                var l = lowerBits, r = upperBits
                while l < r {
                    let mid = l + (r - l + 1) / 2
                    if exactOrientation(a, b, makePoint(Double(bitPattern: mid))) >= 0 {
                        l = mid
                    } else {
                        r = mid - 1
                    }
                }
                upperBits = l
            } else {
                // Monotone increasing: find smallest bit pattern in [lowerBits, upperBits] with orient >= 0.
                var l = lowerBits, r = upperBits
                while l < r {
                    let mid = l + (r - l) / 2
                    if exactOrientation(a, b, makePoint(Double(bitPattern: mid))) >= 0 {
                        r = mid
                    } else {
                        l = mid + 1
                    }
                }
                lowerBits = l
            }
            if lowerBits > upperBits {
                return nil
            }
        }
        return (makePoint(Double(bitPattern: lowerBits)), makePoint(Double(bitPattern: upperBits)))
    }

    private func smallestValidAlong(
        lo: Double,
        hi: Double,
        cellLo: Double,
        cellHi: Double,
        fixedCoord: Double,
        fixedIsZ: Bool,
        interiorEdges: [(Point, Point)]
    ) -> Double? {
        var cur = lo <= cellLo ? cellLo.nextUp : lo
        let limit = hi >= cellHi ? cellHi.nextDown : hi
        guard cur <= limit else { return nil }
        // Advance past any interior diagonal constraint using exact orientation.
        for (a, b) in interiorEdges {
            let p0 = fixedIsZ ? pt(cur, fixedCoord) : pt(fixedCoord, cur)
            if exactOrientation(a, b, p0) >= 0 { continue }
            let p1 = fixedIsZ ? pt(limit, fixedCoord) : pt(fixedCoord, limit)
            guard exactOrientation(a, b, p1) >= 0 else { return nil }
            // Step forward by binary search on Double bit patterns (both cur and limit are >= 0 in module square).
            var leftBits = cur.bitPattern
            var rightBits = limit.bitPattern
            while leftBits < rightBits {
                let midBits = leftBits + (rightBits - leftBits) / 2
                let mid = Double(bitPattern: midBits)
                let pm = fixedIsZ ? pt(mid, fixedCoord) : pt(fixedCoord, mid)
                if exactOrientation(a, b, pm) >= 0 {
                    rightBits = midBits
                } else {
                    leftBits = midBits + 1
                }
            }
            cur = Double(bitPattern: leftBits)
        }
        guard cur <= limit else { return nil }
        let check = fixedIsZ ? pt(cur, fixedCoord) : pt(fixedCoord, cur)
        guard interiorEdges.allSatisfy({ exactOrientation($0.0, $0.1, check) >= 0 }) else { return nil }
        return cur
    }

    /// Runs the full exception-aware one-sided no-overreach + zero-loss audit across all four contour edges of `outline`,
    /// probing far beyond the former 16-column window (±48 columns around `p`, near every vertex, and across the full
    /// span of every edge).
    private func assertExceptionAwareExactCoverage(
        _ outline: [Point],
        label: String,
        columnsAroundGrid: Int = 48,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let p = pitch
        let quad = counterclockwise(outline)
        let authored = triangulated(quad)
        XCTAssertEqual(authored.count, 2, "\(label): expected simple quad triangulation", file: file, line: line)
        let generated = try tiles(quad)
        let top = topTriangles(generated)
        let cells = latticeCells(for: quad)
        let approvedExceptions = independentApprovedZeroHullPoints(authored: authored, quad: quad, cells: cells)

        var losses: [String] = []
        var unapprovedOverreaches: [String] = []
        var checked = 0

        for i in quad.indices {
            let a = quad[i]
            let b = quad[(i + 1) % quad.count]
            for vertical in [true, false] {
                let s0 = vertical ? min(a.x, b.x) : min(a.z, b.z)
                let s1 = vertical ? max(a.x, b.x) : max(a.z, b.z)
                guard s0 < s1 else { continue }
                var stations: [Double] = []
                if s0 < p, p < s1 {
                    for k in -columnsAroundGrid...columnsAroundGrid {
                        stations.append(stepped(p, k))
                    }
                }
                for f in [0.05, 0.15, 0.25, 0.4, 0.5, 0.6, 0.75, 0.85, 0.95] {
                    let base = s0 + (s1 - s0) * f
                    for k in -2...2 {
                        stations.append(stepped(base, k))
                    }
                }
                for k in 1...4 {
                    if s0 > 0 { stations.append(stepped(s0, k)) }
                    stations.append(stepped(s1, -k))
                }
                for st in stations where s0 < st && st < s1 {
                    let approx = vertical
                        ? a.z + (b.z - a.z) * (st - a.x) / (b.x - a.x)
                        : a.x + (b.x - a.x) * (st - a.z) / (b.z - a.z)
                    for j in -3...3 {
                        let ac = stepped(approx, j)
                        let probe = vertical ? pt(st, ac) : pt(ac, st)
                        guard (0...(2 * p)).contains(probe.x), (0...(2 * p)).contains(probe.z) else { continue }
                        checked += 1
                        let inAuthored = covered(probe, authored)
                        let inEmitted = covered(probe, top)
                        if inAuthored && !inEmitted {
                            losses.append("(\(probe.x), \(probe.z))")
                        }
                        if !inAuthored && inEmitted && !approvedExceptions.contains(PointKey(probe)) {
                            unapprovedOverreaches.append("(\(probe.x), \(probe.z))")
                        }
                    }
                }
            }
        }

        // Also check every emitted vertex of every tile: every emitted vertex must either lie inside the authored
        // footprint OR be an explicitly approved zero-hull cell-interior exception point!
        for tile in generated {
            for pos in tile.mesh.positions {
                let v = pt(pos.x, pos.z)
                if !covered(v, authored) && !approvedExceptions.contains(PointKey(v)) {
                    unapprovedOverreaches.append("vertex(\(v.x), \(v.z)) in \(tile.mesh.name)")
                }
            }
        }

        XCTAssertGreaterThan(checked, 0, "\(label): no points were audited", file: file, line: line)
        XCTAssertTrue(
            losses.isEmpty,
            "\(label): \(losses.count) authored point(s) lost, first \(losses.prefix(4))",
            file: file,
            line: line
        )
        XCTAssertTrue(
            unapprovedOverreaches.isEmpty,
            "\(label): \(unapprovedOverreaches.count) unapproved outside overreach(es), first \(unapprovedOverreaches.prefix(4))",
            file: file,
            line: line
        )
        // Every exact-positive lattice cell must be occupied.
        for cell in cells where authored.contains(where: { sharesPositiveArea(cell.ring, $0) }) {
            XCTAssertTrue(
                top.contains { sharesPositiveArea($0, cell.ring) },
                "\(label): exact-positive cell (\(cell.column),\(cell.row)) has no emitted tile",
                file: file,
                line: line
            )
        }
        assertNoPositiveOverlap(top, label: label, file: file, line: line)
        assertClosed(generated, label: label, file: file, line: line)
    }

    // MARK: Round-12 follow-up tests

    /// Beyond the former 16-column cap, both the frozen round-9 outline and its outward-rounding variant (and both
    /// transposes) must have zero authored loss and zero outside overreach on every positive-hull cell, while the
    /// exact-positive zero-hull lower-right cell covers only its deterministic lexicographic 1-ulp cell-interior point
    /// `(p.nextUp, p.nextDown)` outside the authored contour and keeps its shared `z = p` crossings bit-identical.
    func testFrozenAndVariantOutlinesHaveZeroOverreachAndZeroLossBeyondFormerSixteenColumnWindow() throws {
        let p = pitch
        let frozen = [pt(0, 0), pt(0.4375, p.nextDown), pt(2 * p, p.nextUp.nextUp), pt(0, 2 * p)]
        let variant = [pt(0, 0), pt(0.4375, p.nextDown), pt(2 * p, p.nextUp.nextUp), pt(0, (2 * p).nextDown)]

        for (name, outline) in [("frozen", frozen), ("variant", variant)] {
            try assertExceptionAwareExactCoverage(outline, label: name)
            try assertExceptionAwareExactCoverage(outline.map(swapped), label: "\(name) transposed")
        }

        // Explicitly inspect the zero-hull lower-right cell (1, 0) of the frozen outline.
        let generated = try tiles(frozen)
        let lowerRightTiles = generated.filter { $0.mesh.name.hasPrefix("ceiling.act.tile.1.0.") }
        let upperRightTiles = generated.filter { $0.mesh.name.hasPrefix("ceiling.act.tile.1.1.") }
        XCTAssertEqual(lowerRightTiles.count, 1, "frozen lower-right zero-hull cell should emit one closed tile")
        let lowerRightTop = cellTop(generated, column: 1, row: 0)
        let upperRightTop = cellTop(generated, column: 1, row: 1)

        // Approved exceptional point (p.nextUp, p.nextDown) is covered; adjacent outside points on z = p.nextDown are NOT!
        let approved = pt(p.nextUp, p.nextDown)
        XCTAssertTrue(covered(approved, lowerRightTop), "deterministic lexicographic zero-hull point must be covered")
        XCTAssertFalse(covered(pt(p, p.nextDown), lowerRightTop), "shared side x = p must not be covered outside contour")
        XCTAssertFalse(covered(pt(p.nextUp.nextUp, p.nextDown), lowerRightTop), "only the selected zero-hull point may be covered outside")
        XCTAssertFalse(covered(pt(p.nextUp, p.nextDown.nextDown), lowerRightTop), "no 2-ulp outward coverage is allowed")

        // Shared side z = p between lower-right (1, 0) and upper-right (1, 1) has bit-identical endpoints!
        let lrOnZ = Set(lowerRightTiles.flatMap(\.mesh.positions).filter { $0.z == p }.map { $0.x.bitPattern })
        let urOnZ = Set(upperRightTiles.flatMap(\.mesh.positions).filter { $0.z == p }.map { $0.x.bitPattern })
        XCTAssertEqual(lrOnZ.count, 2, "lower-right zero-hull cell must retain two collinear endpoints on z = p")
        XCTAssertTrue(lrOnZ.isSubset(of: urOnZ), "lower-right shared endpoints on z = p must be bit-identical in upper-right cell")
        XCTAssertFalse(covered(pt(p.nextUp, p.nextDown), upperRightTop), "adjacent upper-right cell must be unaffected")
    }

    /// Disclosed round-12 grid-node and grid-line collision controls (`c0`..`c6`) and their transposes must have zero
    /// authored loss and zero unapproved outside overreach across all positive-hull cells and collision crossings.
    func testGridNodeAndGridLineCollisionControlsHaveZeroUnapprovedOverreachAndZeroLoss() throws {
        let p = pitch
        let outlines: [(String, [Point])] = [
            ("c0", [pt(0, 0), pt(p, p), pt(2 * p, p), pt(0, 2 * p)]),
            ("c1", [pt(0, 0), pt(p, p.nextDown), pt(2 * p, p.nextUp), pt(0, 2 * p)]),
            ("c2", [pt(0, 0), pt(p, p.nextUp), pt(2 * p, p.nextDown), pt(0, 2 * p)]),
            ("c3", [pt(0, 0), pt(p.nextDown, p), pt(2 * p, p), pt(0, 2 * p)]),
            ("c4", [pt(0, 0), pt(p.nextUp, p), pt(2 * p, p.nextUp), pt(0, 2 * p)]),
            ("c5", [pt(0, 0), pt(0.4375, p), pt(2 * p, p), pt(0, 2 * p)]),
            ("c6", [pt(0, 0), pt(0.25, p), pt(2 * p, p.nextDown), pt(0, 2 * p)])
        ]
        for (name, outline) in outlines {
            try assertExceptionAwareExactCoverage(outline, label: name)
            try assertExceptionAwareExactCoverage(outline.map(swapped), label: "\(name) transposed")
        }
    }

    /// All 128 seeded shallow-crossing outlines (both original and transposed) must satisfy the exception-aware exact
    /// representable-hull oracle well beyond the former 16-column window.
    func testSeededShallowCrossingsMatchExceptionAwareExactHullOracleWithoutUnapprovedOverreach() throws {
        var state: UInt64 = 0x5EED_B07
        func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        func index(_ count: Int) -> Int { Int(next() % UInt64(count)) }
        func steps() -> Int { index(13) - 6 }

        let p = pitch
        for trial in 0..<128 {
            let transposed = index(2) == 1
            let near = pt([0.25, 0.4375, 0.5, 0.75, p][index(5)], nudged(p, steps()))
            let far = pt(2 * p, nudged(p, steps()))
            let outline = [pt(0, 0), near, far, pt(0, 2 * p)]
            let oriented = transposed ? outline.map(swapped) : outline
            try assertExceptionAwareExactCoverage(
                oriented,
                label: "seeded trial \(trial)\(transposed ? " transposed" : "")",
                columnsAroundGrid: 32
            )
        }
    }

    /// An exact-positive sub-ulp component whose representable interior points contain fewer than two collinear
    /// endpoints (here only the single lattice corner `(p, p)` in `[p, 2p] x [0, p]`) must fail closed with
    /// `RoomNeutralMeshError.invalidMesh` rather than dropping the cell or overreaching past the narrow approval.
    func testSubUlpComponentWithFewerThanTwoCollinearEndpointsFailsClosed() throws {
        let p = pitch
        // Edge (0.25, 0.25) -> (2p, (2p).nextDown) crosses x = p at z ≈ p - 0.742u ∈ (p.nextDown, p)
        // and crosses z = p at x ≈ p + 0.742u ∈ (p, p.nextUp).
        // Exact intersection with lower-right cell [p, 2p] x [0, p] has strictly positive area,
        // yet its ONLY representable interior point is (p, p) — fewer than two collinear endpoints.
        let outline = [pt(0, 0), pt(0.25, 0.25), pt(2 * p, (2 * p).nextDown), pt(0, 2 * p)]
        let authored = triangulated(counterclockwise(outline))
        XCTAssertEqual(authored.count, 2)
        let lowerRight = moduleCells[1]
        XCTAssertTrue(authored.contains { sharesPositiveArea(lowerRight.ring, $0) }, "lower-right cell must be exact-positive")
        XCTAssertTrue(covered(pt(p, p), authored))
        XCTAssertFalse(covered(pt(p.nextUp, p), authored))
        XCTAssertFalse(covered(pt(p, p.nextDown), authored))

        XCTAssertThrowsError(try tiles(outline), "component with fewer than two collinear representable endpoints must fail closed") { error in
            guard case RoomNeutralMeshError.invalidMesh = error else {
                XCTFail("expected RoomNeutralMeshError.invalidMesh, got \(error)")
                return
            }
        }
    }

    // MARK: - Diagonal Zero-Hull Closed-Triangle Coverage Witness (E-Q-V)

    private func orderedFiniteBits(_ value: Double) -> UInt64 {
        let folded = value == 0 ? 0.0 : value
        let bits = folded.bitPattern
        return (bits & (1 << 63)) != 0 ? ~bits : (bits | (1 << 63))
    }

    private func doubleFromOrderedFiniteBits(_ ordered: UInt64) -> Double {
        let bits = (ordered & (1 << 63)) != 0 ? (ordered & ~(1 << 63)) : ~ordered
        let value = Double(bitPattern: bits)
        return value == 0 ? 0.0 : value
    }

    /// Independent exact point-in-closed-simple-polygon predicate using only exact orientation (no ACT code reused).
    private func pointInSimplePolygonExact(_ point: Point, _ ring: [Point]) -> Bool {
        var inside = false
        for i in ring.indices {
            let a = ring[i]
            let b = ring[(i + 1) % ring.count]
            if exactOrientation(a, b, point) == 0,
               min(a.x, b.x) <= point.x, point.x <= max(a.x, b.x),
               min(a.z, b.z) <= point.z, point.z <= max(a.z, b.z) {
                return true
            }
            if a.z <= point.z && b.z > point.z {
                if exactOrientation(a, b, point) > 0 { inside.toggle() }
            } else if b.z <= point.z && a.z > point.z {
                if exactOrientation(b, a, point) > 0 { inside.toggle() }
            }
        }
        return inside
    }

    /// Independently enumerates every representable `Double` point in a closed CCW triangle (vertices, closed edges,
    /// and interior) that lies strictly outside `outline`, using exact orientation + ordered-`Double` binary search.
    private func exactClosedTriangleOutsidePoints(
        _ triangle: [Point],
        outside outline: [Point],
        maxColumns: UInt64 = 4096
    ) -> [Point]? {
        precondition(triangle.count == 3)
        let ccw = exactOrientation(triangle[0], triangle[1], triangle[2]) > 0
            ? triangle
            : [triangle[0], triangle[2], triangle[1]]
        let minX = min(ccw[0].x, min(ccw[1].x, ccw[2].x))
        let maxX = max(ccw[0].x, max(ccw[1].x, ccw[2].x))
        let minZ = min(ccw[0].z, min(ccw[1].z, ccw[2].z))
        let maxZ = max(ccw[0].z, max(ccw[1].z, ccw[2].z))

        let xStart = orderedFiniteBits(minX)
        let xEnd = orderedFiniteBits(maxX)
        guard xEnd >= xStart, xEnd - xStart <= maxColumns else { return nil }

        let zMinBits = orderedFiniteBits(minZ)
        let zMaxBits = orderedFiniteBits(maxZ)
        let edges: [(Point, Point)] = [(ccw[0], ccw[1]), (ccw[1], ccw[2]), (ccw[2], ccw[0])]
        var seen = Set<PointKey>()
        var outside: [Point] = []

        var xBits = xStart
        while true {
            let x = doubleFromOrderedFiniteBits(xBits)
            var lo = zMinBits
            var hi = zMaxBits
            var empty = false

            for (u, v) in edges {
                if v.x == u.x {
                    if exactOrientation(u, v, pt(x, minZ)) < 0 {
                        empty = true
                        break
                    }
                } else if v.x > u.x {
                    // orient(u, v, (x, z)) is strictly increasing in z -> tighten lower bound `lo`.
                    if exactOrientation(u, v, pt(x, doubleFromOrderedFiniteBits(hi))) < 0 {
                        empty = true
                        break
                    }
                    var l = lo
                    var r = hi
                    while l < r {
                        let mid = l + (r - l) / 2
                        if exactOrientation(u, v, pt(x, doubleFromOrderedFiniteBits(mid))) >= 0 {
                            r = mid
                        } else {
                            l = mid + 1
                        }
                    }
                    lo = l
                } else {
                    // orient(u, v, (x, z)) is strictly decreasing in z -> tighten upper bound `hi`.
                    if exactOrientation(u, v, pt(x, doubleFromOrderedFiniteBits(lo))) < 0 {
                        empty = true
                        break
                    }
                    var l = lo
                    var r = hi
                    while l < r {
                        let mid = l + (r - l + 1) / 2
                        if exactOrientation(u, v, pt(x, doubleFromOrderedFiniteBits(mid))) >= 0 {
                            l = mid
                        } else {
                            r = mid - 1
                        }
                    }
                    hi = l
                }
                if lo > hi {
                    empty = true
                    break
                }
            }

            if !empty {
                var zBits = lo
                while true {
                    let candidate = pt(x, doubleFromOrderedFiniteBits(zBits))
                    let key = PointKey(candidate)
                    if seen.insert(key).inserted && !pointInSimplePolygonExact(candidate, outline) {
                        outside.append(candidate)
                    }
                    if zBits == hi { break }
                    zBits += 1
                }
            }

            if xBits == xEnd { break }
            xBits += 1
        }
        return outside
    }

    /// Public diagonal zero-hull witness (`E-Q-V`) and its transpose.
    ///
    /// In cell `(1, 1)` (`[p, 2p] x [p, 2p]`), the exact-positive ear `A-V-C` has zero-area representable interior hull
    /// `{E = (p, 0.875), V = (p.nextUp, 0.875 + 2u)}`. Vertex-only certification wrongly selects `P = (p.nextUp, 0.875)`
    /// because closed edge `P-V` also covers `Q = (p.nextUp, 0.875 + u)` strictly outside the authored contour.
    /// Exact closed-triangle coverage rejects `P` and selects `E-Q-V` so `E`, `V`, and approved `Q` are covered while
    /// `P`, `W`, and every other representable outside point in the closed triangle remain uncovered.
    func testDiagonalZeroHullWitnessSelectsOnlyApprovedPointQAndExcludesPAndW() throws {
        let p = pitch
        let v = 0.875
        let e = pt(p, v)
        let pointP = pt(p.nextUp, v)
        let pointQ = pt(p.nextUp, v.nextUp)
        let pointV = pt(p.nextUp, v.nextUp.nextUp)
        let pointW = pt(p.nextUp, v.nextUp.nextUp.nextUp)

        let ring: [Point] = [
            pt(0.375, 0x1.0bd3c36113404p-1), // C
            pt(0.0, 2 * p),                   // D
            pt(0.0, 0.0),                     // O
            pt(2 * p, 0.0),                   // R
            pt(0.375, 0x1.276c8b4395810p-2), // A
            pointV                            // V
        ]

        // Independent check of authored membership of the key points before calling production generation.
        XCTAssertTrue(pointInSimplePolygonExact(e, ring), "endpoint E must lie in authored outline")
        XCTAssertTrue(pointInSimplePolygonExact(pointV, ring), "endpoint V must lie in authored outline")
        XCTAssertFalse(pointInSimplePolygonExact(pointP, ring), "P must lie outside authored outline")
        XCTAssertFalse(pointInSimplePolygonExact(pointQ, ring), "Q must lie outside authored outline")
        XCTAssertFalse(pointInSimplePolygonExact(pointW, ring), "W must lie outside authored outline")

        for (label, outline, isSwapped) in [("E-Q-V", ring, false), ("E-Q-V transposed", ring.map(swapped), true)] {
            let generated = try tiles(outline)
            let top = topTriangles(generated)
            let cellTop11 = cellTop(generated, column: 1, row: 1)
            XCTAssertEqual(cellTop11.count, 1, "\(label): cell (1,1) must emit one closed zero-hull triangle")

            let xform: (Point) -> Point = { isSwapped ? self.swapped($0) : $0 }
            let expectedE = xform(e)
            let expectedV = xform(pointV)
            let expectedQ = xform(pointQ)
            let expectedP = xform(pointP)
            let expectedW = xform(pointW)

            XCTAssertTrue(covered(expectedE, cellTop11), "\(label): endpoint E must be covered")
            XCTAssertTrue(covered(expectedV, cellTop11), "\(label): endpoint V must be covered")
            XCTAssertTrue(covered(expectedQ, cellTop11), "\(label): approved candidate Q must be covered")
            XCTAssertFalse(covered(expectedP, top), "\(label): rejected candidate P must NOT be covered")
            XCTAssertFalse(covered(expectedW, top), "\(label): non-selected candidate W must NOT be covered")

            // Exact closed-triangle coverage oracle over EVERY representable Double point (edges + interior) of cell (1,1).
            guard let outsideInCell11 = exactClosedTriangleOutsidePoints(cellTop11[0], outside: outline) else {
                XCTFail("\(label): emitted cell (1,1) triangle exceeded bounded column span")
                return
            }
            XCTAssertEqual(
                Set(outsideInCell11.map(PointKey.init)),
                Set([PointKey(expectedQ)]),
                "\(label): closed cell (1,1) triangle must cover ONLY approved Q outside authored outline, got \(outsideInCell11)"
            )

            // Local representable neighborhood around E..V across all emitted tiles: zero authored loss and zero
            // unapproved outside coverage.
            for dx in -2...3 {
                for dz in -2...5 {
                    let probe = xform(pt(stepped(p, dx), stepped(v, dz)))
                    let inAuthored = pointInSimplePolygonExact(probe, outline)
                    let inEmitted = covered(probe, top)
                    if inAuthored {
                        XCTAssertTrue(inEmitted, "\(label): authored point \(probe) lost")
                    } else if PointKey(probe) == PointKey(expectedQ) {
                        XCTAssertTrue(inEmitted, "\(label): approved Q must be covered")
                    } else {
                        XCTAssertFalse(inEmitted, "\(label): unapproved outside point \(probe) was covered")
                    }
                }
            }

            // Shared boundary crossing on x = p (or z = p when transposed) remains bit-identical with adjacent cell.
            let cell11Tiles = generated.filter { $0.mesh.name.hasPrefix("ceiling.act.tile.1.1.") }
            let adjTiles = generated.filter {
                $0.mesh.name.hasPrefix(isSwapped ? "ceiling.act.tile.1.0." : "ceiling.act.tile.0.1.")
            }
            let boundary11 = Set(
                cell11Tiles.flatMap(\.mesh.positions)
                    .filter { isSwapped ? $0.z == p : $0.x == p }
                    .map { (isSwapped ? $0.x : $0.z).bitPattern }
            )
            let boundaryAdj = Set(
                adjTiles.flatMap(\.mesh.positions)
                    .filter { isSwapped ? $0.z == p : $0.x == p }
                    .map { (isSwapped ? $0.x : $0.z).bitPattern }
            )
            XCTAssertEqual(boundary11, Set([v.bitPattern]), "\(label): shared crossing must stay at exact endpoint E")
            XCTAssertTrue(boundary11.isSubset(of: boundaryAdj), "\(label): shared crossing must be bit-identical in adjacent cell")

            assertNoPositiveOverlap(top, label: label)
            assertClosed(generated, label: label)
        }
    }
}
