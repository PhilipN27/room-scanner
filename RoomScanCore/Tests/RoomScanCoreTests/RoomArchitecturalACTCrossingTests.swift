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
