import Foundation
import XCTest
@testable import RoomScanCore

/// Round-9 B07 oracles for ACT tiles at shallow footprint crossings. Positive area, coverage, and closedness use exact
/// orientation predicates on emitted top faces and on the declared outline. None of them reuses the clip arithmetic.
final class RoomArchitecturalACTCrossingTests: XCTestCase {
    private typealias Fixtures = NeutralPolygonFixtures
    private typealias Point = RoomArchitecturalPlanPoint

    private let elevation = 2.7432
    /// The 2-by-2 module, 2 ft, that the round-9 witness uses on both axes.
    private let pitch = 0.6096

    private func pt(_ x: Double, _ z: Double) -> Point {
        Point(x: x, z: z)
    }

    /// The tiles of a 2-by-2 ceiling over one outline.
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

    private func plan(_ mesh: RoomNeutralMesh, _ index: Int) -> Point {
        let position = mesh.positions[index]
        return pt(position.x, position.z)
    }

    private func exactOrientation(_ a: Point, _ b: Point, _ c: Point) -> Int {
        RoomClearanceExactPredicates.orientation(
            RoomClearanceExactPoint(a),
            RoomClearanceExactPoint(b),
            RoomClearanceExactPoint(c)
        )
    }

    /// The upward faces of the tiles as counterclockwise plan triangles. Faces of zero exact area are skipped.
    private func topTriangles(_ tiles: [RoomArchitecturalShellComponent]) -> [[Point]] {
        var result: [[Point]] = []
        for tile in tiles {
            for triangle in Fixtures.allTriangles(tile.mesh) where Fixtures.faceNormal(tile.mesh, triangle).y > 0.5 {
                let corners = [plan(tile.mesh, triangle.0), plan(tile.mesh, triangle.1), plan(tile.mesh, triangle.2)]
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

    private func shoelaceDoubledArea(_ polygon: [Point]) -> Double {
        var doubled = 0.0
        for index in polygon.indices {
            let a = polygon[index]
            let b = polygon[(index + 1) % polygon.count]
            doubled += a.x * b.z - b.x * a.z
        }
        return doubled
    }

    /// The polygon with counterclockwise winding. The sign of the doubled shoelace area is far above rounding here.
    private func counterclockwise(_ polygon: [Point]) -> [Point] {
        shoelaceDoubledArea(polygon) >= 0 ? polygon : Array(polygon.reversed())
    }

    /// Whether an edge line of one convex counterclockwise polygon has the other polygon on its closed outer side.
    private func separatesByEdge(_ polygon: [Point], _ other: [Point]) -> Bool {
        polygon.indices.contains { index in
            let a = polygon[index]
            let b = polygon[(index + 1) % polygon.count]
            return other.allSatisfy { exactOrientation(a, b, $0) <= 0 }
        }
    }

    /// Whether two convex counterclockwise polygons share positive exact area.
    private func sharesPositiveArea(_ first: [Point], _ second: [Point]) -> Bool {
        !separatesByEdge(first, second) && !separatesByEdge(second, first)
    }

    /// Whether a point lies strictly inside or on the boundary of a simple polygon, by its exact winding number. A
    /// point on an edge counts as inside, so a probe must sit off every edge to test one tile at a time.
    private func insidePolygon(_ point: Point, _ polygon: [Point]) -> Bool {
        var winding = 0
        for index in polygon.indices {
            let a = polygon[index]
            let b = polygon[(index + 1) % polygon.count]
            if a.z <= point.z {
                if b.z > point.z, exactOrientation(a, b, point) > 0 {
                    winding += 1
                }
            } else if b.z <= point.z, exactOrientation(a, b, point) < 0 {
                winding -= 1
            }
        }
        return winding != 0
    }

    /// Whether a point lies in the closed convex counterclockwise polygon.
    private func contains(_ point: Point, _ polygon: [Point]) -> Bool {
        polygon.indices.allSatisfy { index in
            exactOrientation(polygon[index], polygon[(index + 1) % polygon.count], point) >= 0
        }
    }

    private func area(_ polygon: [Point]) -> Double {
        abs(shoelaceDoubledArea(polygon)) / 2
    }

    /// No two upward faces share positive exact plan area, including two faces of one tile.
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

    /// Every tile is a closed, outward solid with no open, non-manifold, or degenerate edge.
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

    /// Round-9 witness. The lower-right cell [p, 2p] x [0, p] keeps its exact-positive sliver as one tile, and the
    /// probe just above z = p, inside the authored outline, stays covered by an upward face at the tile slab.
    func testRoundNineShallowEdgeKeepsItsExactPositiveLowerRightCell() throws {
        let p = pitch
        let outline = [pt(0, 0), pt(0.4375, p.nextDown), pt(2 * p, p.nextUp.nextUp), pt(0, 2 * p)]
        let generated = try tiles(outline)
        let top = topTriangles(generated)

        let lowerRight = top.filter { triangle in triangle.allSatisfy { $0.x >= p && $0.z <= p } }
        XCTAssertFalse(lowerRight.isEmpty, "the exact-positive lower-right cell [p, 2p] x [0, p] has no tile")

        let probe = pt(0.9375, p.nextUp)
        XCTAssertTrue(insidePolygon(probe, outline), "the probe must lie inside the authored outline")
        let covering = top.filter { contains(probe, $0) }
        XCTAssertFalse(covering.isEmpty, "the probe inside the authored outline has no covering upward face")

        let emittedArea = top.reduce(0.0) { $0 + area($1) }
        XCTAssertEqual(emittedArea, area(outline), accuracy: 1e-9)
        assertNoPositiveOverlap(top, label: "round-9 witness")
        assertClosed(generated, label: "round-9 witness")
    }

    // MARK: Round-12 shallow-edge coverage

    /// The round-9 four-vertex outline O, A, B, D. Only the diagonal A-D lies inside it.
    private var frozenOutline: [Point] {
        let p = pitch
        return [pt(0, 0), pt(0.4375, p.nextDown), pt(2 * p, p.nextUp.nextUp), pt(0, 2 * p)]
    }

    /// The double that the exact crossing z* = 3p/2 + u of edge B-D with x = p rounds to under ties to even. It lies
    /// u/2 below z*, inside the outline.
    private let frozenCrossing = 0x1.d42c3c9eecbfcp-1

    /// `value` moved by `steps` representable doubles, with no clamp.
    private func stepped(_ value: Double, _ steps: Int) -> Double {
        var result = value
        for _ in 0..<abs(steps) {
            result = steps > 0 ? result.nextUp : result.nextDown
        }
        return result
    }

    /// Whether some upward face covers `point`, boundary included.
    private func covered(_ point: Point, _ triangles: [[Point]]) -> Bool {
        triangles.contains { contains(point, $0) }
    }

    /// The upward faces of the tiles of one lattice cell. Tile names end in column, row, and piece index.
    private func cellTop(_ tiles: [RoomArchitecturalShellComponent], column: Int, row: Int) -> [[Point]] {
        topTriangles(tiles.filter { $0.mesh.name.hasPrefix("ceiling.act.tile.\(column).\(row).") })
    }

    /// Representable points beside the crossing of edge `a`-`b` with the line `x = line`, or `z = line` when not
    /// `vertical`. Columns step one double at a time across the line. In each column, rows step one double at a time
    /// across the edge around the edge's coordinate there, so every column holds points on both sides of the edge.
    private func windowPoints(
        _ a: Point,
        _ b: Point,
        vertical: Bool,
        line: Double,
        columns: Int,
        rows: Int
    ) -> [[Point]] {
        (-columns...columns).map { k in
            let station = stepped(line, k)
            let approximate = vertical
                ? a.z + (b.z - a.z) * (station - a.x) / (b.x - a.x)
                : a.x + (b.x - a.x) * (station - a.z) / (b.z - a.z)
            return (-rows...rows).map { j in
                let across = stepped(approximate, j)
                return vertical ? pt(station, across) : pt(across, station)
            }
        }
    }

    /// Round-12 named probes. On the shallow edge B-D the exact crossing with x = p is z* = zHat + u/2, between two
    /// doubles. q = (p + u, zHat) and (p - 2u, zHat + u) are strictly inside the outline, and (p, zHat + u) and
    /// (p + u, zHat + u) are strictly outside it. Each inside probe is covered by an upward face of its own cell at the
    /// tile slab, each outside probe by none, and both cells share the crossing point bit for bit.
    func testFrozenOutlineCoversBothUpperTileProbesWhileBothOutsideControlsStayUncovered() throws {
        let p = pitch
        let u = p.ulp
        XCTAssertEqual(u, 0x1p-53)
        let zHat = frozenCrossing
        let outline = frozenOutline
        let authored = triangulated(outline)
        XCTAssertEqual(authored.count, 2)
        let generated = try tiles(outline)
        let upperRight = cellTop(generated, column: 1, row: 1)
        let upperLeft = cellTop(generated, column: 0, row: 1)
        let all = topTriangles(generated)

        let q = pt(p.nextUp, zHat)
        let leftProbe = pt(p.nextDown.nextDown, zHat.nextUp)
        let sharedControl = pt(p, zHat.nextUp)
        let rightControl = pt(p.nextUp, zHat.nextUp)
        XCTAssertTrue(covered(q, authored), "q must lie inside the authored outline")
        XCTAssertTrue(covered(leftProbe, authored), "(p - 2u, zHat + u) must lie inside the authored outline")
        XCTAssertFalse(covered(sharedControl, authored), "(p, zHat + u) must lie outside the authored outline")
        XCTAssertFalse(covered(rightControl, authored), "(p + u, zHat + u) must lie outside the authored outline")

        XCTAssertTrue(covered(q, upperRight), "q inside the outline is not covered by the upper-right tile")
        XCTAssertTrue(covered(leftProbe, upperLeft), "(p - 2u, zHat + u) inside the outline is not covered by the upper-left tile")
        XCTAssertFalse(covered(sharedControl, all), "(p, zHat + u) outside the outline is covered")
        XCTAssertFalse(covered(rightControl, all), "(p + u, zHat + u) outside the outline is covered")

        for (column, row) in [(1, 1), (0, 1)] {
            let cell = generated.filter { $0.mesh.name.hasPrefix("ceiling.act.tile.\(column).\(row).") }
            XCTAssertFalse(cell.isEmpty, "cell \(column),\(row) has no tile")
            for tile in cell {
                let heights = tile.mesh.positions.map(\.y)
                XCTAssertLessThan(heights.min() ?? .infinity, 2.75, "\(tile.mesh.name) slab starts above y = 2.75")
                XCTAssertGreaterThan(heights.max() ?? -.infinity, 2.75, "\(tile.mesh.name) slab ends below y = 2.75")
            }
            XCTAssertTrue(
                cell.contains { $0.mesh.positions.contains { $0.x == p && $0.z == zHat } },
                "cell \(column),\(row) does not share the crossing (p, zHat) bit for bit"
            )
        }
        assertNoPositiveOverlap(all, label: "frozen outline")
        assertClosed(generated, label: "frozen outline")
    }

    /// A two-sided window of representable points beside the crossing of B-D with x = p: every column from p - 16u to
    /// p + 16u, and rows on both sides of the edge in each. A point is covered by an upward face exactly when it lies
    /// in the authored outline. The transposed outline repeats the window across z = p, so both clip axes are checked.
    func testFrozenOutlineTwoSidedRepresentableWindowMatchesAuthoredCoverageOnBothAxes() throws {
        let p = pitch
        for transposed in [false, true] {
            let frozen = frozenOutline
            let outline = transposed ? counterclockwise(frozen.map(swapped)) : frozen
            let authored = triangulated(outline)
            XCTAssertEqual(authored.count, 2)
            let generated = try tiles(outline)
            let top = topTriangles(generated)
            let b = transposed ? swapped(frozen[2]) : frozen[2]
            let d = transposed ? swapped(frozen[3]) : frozen[3]
            let window = windowPoints(b, d, vertical: !transposed, line: p, columns: 16, rows: 4)
            var mismatches: [String] = []
            for column in window {
                let inside = column.map { covered($0, authored) }
                XCTAssertTrue(inside.contains(true) && inside.contains(false), "column \(column[0]) is not two-sided")
                for (point, expected) in zip(column, inside) where covered(point, top) != expected {
                    mismatches.append("(\(point.x), \(point.z)) authored \(expected)")
                }
            }
            XCTAssertTrue(
                mismatches.isEmpty,
                "\(transposed ? "transposed" : "frozen") window: \(mismatches.count) point(s) disagree, first \(mismatches.prefix(4))"
            )
            assertNoPositiveOverlap(top, label: transposed ? "transposed window" : "frozen window")
            assertClosed(generated, label: transposed ? "transposed window" : "frozen window")
        }
    }

    /// The frozen outline with D one representable step lower, at (0, 2p - ulp). The exact crossing of B-D with x = p is
    /// then a tie that rounds to nearest, with ties to even, outside the outline, so a crossing realized to nearest covers
    /// the representable point just above the edge on the shared line. The same two-sided window must still match the
    /// authored coverage exactly on both clip axes.
    func testOutwardRoundingVariantTwoSidedRepresentableWindowMatchesAuthoredCoverageOnBothAxes() throws {
        let p = pitch
        let frozen = frozenOutline
        let variant = [frozen[0], frozen[1], frozen[2], pt(0, (2 * p).nextDown)]
        // On x = p, midway between B and D in x, the exact crossing is (B.z + D.z) / 2. It is the midpoint of the highest
        // representable point inside and the lowest outside, and ties to even pick the outside one.
        let variantAuthored = triangulated(variant)
        let sharedColumn = windowPoints(variant[2], variant[3], vertical: true, line: p, columns: 0, rows: 4)[0]
        let zIn = try XCTUnwrap(sharedColumn.filter { covered($0, variantAuthored) }.map(\.z).max())
        let zOut = zIn.nextUp
        XCTAssertFalse(covered(pt(p, zOut), variantAuthored))
        let crossingSum = twoSum(variant[2].z, variant[3].z)
        let midpointSum = twoSum(zIn, zOut)
        XCTAssertTrue(crossingSum == midpointSum, "the crossing is not the midpoint of \(zIn) and \(zOut)")
        XCTAssertEqual(zOut.bitPattern & 1, 0, "ties to even do not round the crossing outside the outline")
        for transposed in [false, true] {
            let outline = transposed ? counterclockwise(variant.map(swapped)) : variant
            let authored = triangulated(outline)
            XCTAssertEqual(authored.count, 2)
            let generated = try tiles(outline)
            let top = topTriangles(generated)
            let b = transposed ? swapped(variant[2]) : variant[2]
            let d = transposed ? swapped(variant[3]) : variant[3]
            let window = windowPoints(b, d, vertical: !transposed, line: p, columns: 16, rows: 4)
            var mismatches: [String] = []
            for column in window {
                let inside = column.map { covered($0, authored) }
                XCTAssertTrue(inside.contains(true) && inside.contains(false), "column \(column[0]) is not two-sided")
                for (point, expected) in zip(column, inside) where covered(point, top) != expected {
                    mismatches.append("(\(point.x), \(point.z)) authored \(expected)")
                }
            }
            XCTAssertTrue(
                mismatches.isEmpty,
                "\(transposed ? "transposed" : "variant") window: \(mismatches.count) point(s) disagree, first \(mismatches.prefix(4))"
            )
            assertNoPositiveOverlap(top, label: transposed ? "transposed variant" : "variant")
            assertClosed(generated, label: transposed ? "transposed variant" : "variant")
        }
    }

    /// Exact columns. On the shared line x = p, the rows beside the crossing are covered exactly when authored. On the
    /// round-9 column x = 0.9375, the rows beside the lower edge A-B are covered exactly when authored, which keeps the
    /// round-9 probe (0.9375, p + u) covered and (0.9375, p) uncovered. Away from both crossing windows, at
    /// x = p - 64u and x = 0.9375 near the upper edge, every authored representable point stays covered.
    func testFrozenOutlineRetainsExactColumnsAtTheSharedLineAndTheRoundNineProbe() throws {
        let p = pitch
        let zHat = frozenCrossing
        let outline = frozenOutline
        let authored = triangulated(outline)
        let generated = try tiles(outline)
        let top = topTriangles(generated)

        let shared = (-6...6).map { pt(p, stepped(zHat, $0)) }
        for point in shared {
            XCTAssertEqual(covered(point, top), covered(point, authored), "shared column x = p at z = \(point.z)")
        }
        XCTAssertTrue(covered(pt(p, zHat), top))
        XCTAssertFalse(covered(pt(p, zHat.nextUp), top))

        let probeColumn = (-6...6).map { pt(0.9375, stepped(p, $0)) }
        for point in probeColumn {
            XCTAssertEqual(covered(point, top), covered(point, authored), "round-9 column x = 0.9375 at z = \(point.z)")
        }
        XCTAssertTrue(covered(pt(0.9375, p.nextUp), top), "the round-9 probe (0.9375, p + u) is not covered")
        XCTAssertFalse(covered(pt(0.9375, p), top), "(0.9375, p) below the lower edge is covered")

        let a = outline[1]
        let b = outline[2]
        let d = outline[3]
        let far = windowPoints(b, d, vertical: true, line: stepped(p, -64), columns: 0, rows: 4)
            + windowPoints(b, d, vertical: true, line: 0.9375, columns: 0, rows: 4)
            + windowPoints(a, b, vertical: true, line: 1.1, columns: 0, rows: 4)
        for column in far {
            for point in column where covered(point, authored) {
                XCTAssertTrue(covered(point, top), "authored point (\(point.x), \(point.z)) is not covered")
            }
        }
    }

    /// The rounded sum and its exact error, which together represent `a + b` exactly.
    private func twoSum(_ a: Double, _ b: Double) -> (sum: Double, error: Double) {
        let sum = a + b
        let bVirtual = sum - a
        let aVirtual = sum - bVirtual
        return (sum, (a - aVirtual) + (b - bVirtual))
    }

    /// Doubles from `base`, moved by `steps` representable steps and clamped to the module square.
    private func nudged(_ base: Double, _ steps: Int) -> Double {
        var value = base
        for _ in 0..<abs(steps) {
            value = steps > 0 ? value.nextUp : value.nextDown
        }
        return min(max(value, 0), 2 * pitch)
    }

    private func swapped(_ point: Point) -> Point {
        pt(point.z, point.x)
    }

    /// The four cells of the 2-by-2 module square, each as a counterclockwise rectangle.
    private var moduleCells: [[Point]] {
        let p = pitch
        return [(0.0, p), (p, 2 * p)].flatMap { x in
            [(0.0, p), (p, 2 * p)].map { z in
                [pt(x.0, z.0), pt(x.1, z.0), pt(x.1, z.1), pt(x.0, z.1)]
            }
        }
    }

    /// Two counterclockwise triangles that cover a simple counterclockwise quadrilateral without overlap. Exactly one
    /// diagonal lies inside a simple quadrilateral, and only that diagonal splits it into two counterclockwise
    /// triangles. Returns nothing when neither diagonal does.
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

    /// Checks an outline whose bounding box is the module square, so the production lattice is exactly `moduleCells`.
    /// A cell is exact-positive when it shares positive area with a triangle of the outline. Each exact-positive cell
    /// needs an upward face with positive overlap, and the faces must not overlap, must close, and must cover the area
    /// of the outline.
    private func assertModuleOccupancy(_ outline: [Point], label: String) {
        let quad = counterclockwise(outline)
        let pieces = triangulated(quad)
        guard pieces.count == 2 else {
            XCTFail("\(label): the outline \(quad) has no diagonal that splits it into counterclockwise halves")
            return
        }
        do {
            let generated = try tiles(quad)
            let top = topTriangles(generated)
            for cell in moduleCells where pieces.contains(where: { sharesPositiveArea(cell, $0) }) {
                XCTAssertTrue(
                    top.contains { sharesPositiveArea($0, cell) },
                    "\(label): an exact-positive cell \(cell) has no tile"
                )
            }
            XCTAssertEqual(
                top.reduce(0.0) { $0 + area($1) },
                pieces.reduce(0.0) { $0 + area($1) },
                accuracy: 1e-9,
                label
            )
            assertNoPositiveOverlap(top, label: label)
            assertClosed(generated, label: label)
        } catch {
            XCTFail("\(label) failed to generate: \(error)")
        }
    }

    /// Seeded shallow crossings. Each outline is the quadrilateral (0, 0), near, (2p, far), (0, 2p). Its bounding box is
    /// the module square, so every cell of the production lattice is one of `moduleCells`. The edge from `near` to the
    /// far vertex runs within a few representable steps of the line z = p, so it crosses the line x = p at a shallow
    /// angle. Alternate trials transpose the outline, so the same edge crosses the lines z = p and z = 2p instead.
    func testSeededShallowCrossingsKeepEveryExactPositiveCellWithoutOverlap() {
        var random = ShallowCrossingSeed(state: 0x5EED_B07)
        let p = pitch
        for trial in 0..<128 {
            let transposed = random.index(2) == 1
            let near = pt([0.25, 0.4375, 0.5, 0.75, p][random.index(5)], nudged(p, random.steps()))
            let far = pt(2 * p, nudged(p, random.steps()))
            let outline = [pt(0, 0), near, far, pt(0, 2 * p)]
            let label = "seeded trial \(trial)\(transposed ? " transposed" : ""): outline \(outline)"
            assertModuleOccupancy(transposed ? outline.map(swapped) : outline, label: label)
        }
    }

    /// Exact grid-node and grid-line collisions. A vertex at the node (p, p), or an edge that lies on z = p or passes
    /// within one representable step of the node, meets the cell corners and shared cell edges at realized points.
    func testExactGridNodeAndGridLineCollisionsKeepEveryPositiveCell() {
        let p = pitch
        let outlines: [[Point]] = [
            [pt(0, 0), pt(p, p), pt(2 * p, p), pt(0, 2 * p)],
            [pt(0, 0), pt(p, p.nextDown), pt(2 * p, p.nextUp), pt(0, 2 * p)],
            [pt(0, 0), pt(p, p.nextUp), pt(2 * p, p.nextDown), pt(0, 2 * p)],
            [pt(0, 0), pt(p.nextDown, p), pt(2 * p, p), pt(0, 2 * p)],
            [pt(0, 0), pt(p.nextUp, p), pt(2 * p, p.nextUp), pt(0, 2 * p)],
            [pt(0, 0), pt(0.4375, p), pt(2 * p, p), pt(0, 2 * p)],
            [pt(0, 0), pt(0.25, p), pt(2 * p, p.nextDown), pt(0, 2 * p)]
        ]
        for (index, outline) in outlines.enumerated() {
            assertModuleOccupancy(outline, label: "collision control \(index)")
            assertModuleOccupancy(outline.map(swapped), label: "collision control \(index) transposed")
        }
    }

    /// Every authored representable point beside a crossing of a contour edge with x = p or z = p, in eight columns on
    /// each side and three rows on each side of the edge, is covered by an upward face. The authored side comes from the
    /// test's own triangulation of the outline and exact orientation signs.
    private func assertAuthoredPointsCoveredBesideCrossings(_ outline: [Point], label: String) {
        let p = pitch
        let quad = counterclockwise(outline)
        let authored = triangulated(quad)
        guard authored.count == 2 else {
            XCTFail("\(label): the outline \(quad) has no diagonal that splits it into counterclockwise halves")
            return
        }
        do {
            let top = topTriangles(try tiles(quad))
            var misses: [String] = []
            var checked = 0
            for index in quad.indices {
                let a = quad[index]
                let b = quad[(index + 1) % quad.count]
                for vertical in [true, false] {
                    let low = vertical ? min(a.x, b.x) : min(a.z, b.z)
                    let high = vertical ? max(a.x, b.x) : max(a.z, b.z)
                    guard low < p, p < high else {
                        continue
                    }
                    for column in windowPoints(a, b, vertical: vertical, line: p, columns: 8, rows: 3) {
                        for point in column where (0...(2 * p)).contains(point.x) && (0...(2 * p)).contains(point.z) {
                            guard covered(point, authored) else {
                                continue
                            }
                            checked += 1
                            if !covered(point, top) {
                                misses.append("(\(point.x), \(point.z))")
                            }
                        }
                    }
                }
            }
            XCTAssertGreaterThan(checked, 0, "\(label): no authored point was checked")
            XCTAssertTrue(misses.isEmpty, "\(label): \(misses.count) authored point(s) uncovered, first \(misses.prefix(3))")
        } catch {
            XCTFail("\(label) failed to generate: \(error)")
        }
    }

    /// The seeded shallow outlines of the round-9 control, checked point by point beside each crossing on both axes.
    func testSeededShallowCrossingsCoverEveryAuthoredPointBesideEachCrossing() {
        var random = ShallowCrossingSeed(state: 0x5EED_B07)
        let p = pitch
        for trial in 0..<128 {
            let transposed = random.index(2) == 1
            let near = pt([0.25, 0.4375, 0.5, 0.75, p][random.index(5)], nudged(p, random.steps()))
            let far = pt(2 * p, nudged(p, random.steps()))
            let outline = [pt(0, 0), near, far, pt(0, 2 * p)]
            let label = "seeded trial \(trial)\(transposed ? " transposed" : ""): outline \(outline)"
            assertAuthoredPointsCoveredBesideCrossings(transposed ? outline.map(swapped) : outline, label: label)
        }
    }

    /// The grid-node and grid-line collision outlines, checked point by point beside each crossing on both axes.
    func testGridNodeAndGridLineCollisionsCoverEveryAuthoredPointBesideEachCrossing() {
        let p = pitch
        let outlines: [[Point]] = [
            [pt(0, 0), pt(p, p), pt(2 * p, p), pt(0, 2 * p)],
            [pt(0, 0), pt(p, p.nextDown), pt(2 * p, p.nextUp), pt(0, 2 * p)],
            [pt(0, 0), pt(p, p.nextUp), pt(2 * p, p.nextDown), pt(0, 2 * p)],
            [pt(0, 0), pt(p.nextDown, p), pt(2 * p, p), pt(0, 2 * p)],
            [pt(0, 0), pt(p.nextUp, p), pt(2 * p, p.nextUp), pt(0, 2 * p)],
            [pt(0, 0), pt(0.4375, p), pt(2 * p, p), pt(0, 2 * p)],
            [pt(0, 0), pt(0.25, p), pt(2 * p, p.nextDown), pt(0, 2 * p)],
            frozenOutline
        ]
        for (index, outline) in outlines.enumerated() {
            assertAuthoredPointsCoveredBesideCrossings(outline, label: "collision control \(index)")
            assertAuthoredPointsCoveredBesideCrossings(outline.map(swapped), label: "collision control \(index) transposed")
        }
    }

    /// An edge that passes exactly through the grid node (2p, p) realizes that crossing as the node itself, so the cells
    /// on either side of z = p meet at that corner with no crack and no positive overlap.
    func testEdgePassingExactlyThroughAGridNodeMeetsItsCellsAtThatNode() throws {
        let p = pitch
        // The bounding box is the 2-by-2 module square, so the grid lines sit at p. The vertical edge at x = 2p crosses
        // z = p exactly at the node (2p, p).
        let outline = counterclockwise([pt(0, 0), pt(2 * p, p - 0.01), pt(2 * p, p + 0.01), pt(0, 2 * p)])
        let generated = try tiles(outline)
        let top = topTriangles(generated)
        for cell in moduleCells where sharesPositiveArea(counterclockwise(cell), outline) {
            let occupied = top.contains { sharesPositiveArea($0, cell) }
            XCTAssertTrue(occupied, "an exact-positive cell \(cell) has no tile")
        }
        let node = pt(2 * p, p)
        XCTAssertTrue(top.contains { $0.contains(node) }, "the exact grid node (2p, p) is not an emitted vertex")
        XCTAssertEqual(top.reduce(0.0) { $0 + area($1) }, area(outline), accuracy: 1e-9)
        assertNoPositiveOverlap(top, label: "grid node")
        assertClosed(generated, label: "grid node")
    }
}

/// A small deterministic generator for seeded shallow-crossing controls.
private struct ShallowCrossingSeed {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func index(_ count: Int) -> Int {
        Int(next() % UInt64(count))
    }

    /// Steps from a lattice value, from -6 to 6 representable doubles.
    mutating func steps() -> Int {
        index(13) - 6
    }
}
