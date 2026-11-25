import Foundation
import XCTest
@testable import RoomScanCore

/// ACT grid oracles for lattice cells, tile and tee clipping, and tile-to-tee and tee-to-tee fits.
///
/// Coverage samples points against the declared footprint, containment uses crossing-number tests, and areas
/// use shoelace sums. None of these reuse the generator's lattice or clipping arithmetic.
final class RoomArchitecturalACTCeilingTests: XCTestCase {
    private typealias Shell = RoomArchitecturalShellMeshes
    private typealias Fixtures = NeutralPolygonFixtures
    private typealias Point = RoomArchitecturalPlanPoint
    private typealias Hole = (id: String, corners: [Point])

    private let elevation = 2.7432
    /// 5/8 in tile thickness.
    private let tileThickness = 0.015875
    /// 15/16 in flange width, 1/8 in flange height, 1/8 in web thickness, 1 1/2 in web height.
    private let flangeWidth = 0.0238125
    private let flangeHeight = 0.003175
    private let webThickness = 0.003175
    private let teeHeight = 0.0381
    private let pitchX = 0.6096
    private let pitchZ = 1.2192

    private func id(_ raw: String) throws -> RoomArchitecturalIdentifier {
        try Fixtures.identifier(raw)
    }

    private func pt(_ x: Double, _ z: Double) -> Point {
        Point(x: x, z: z)
    }

    private func rectangle(_ width: Double, _ depth: Double) -> [Point] {
        [pt(0, 0), pt(width, 0), pt(width, depth), pt(0, depth)]
    }

    private func ceiling(
        variant: RoomArchitecturalCeilingVariant,
        pitch: RoomArchitecturalCeilingGridPitch?,
        outer: [Point],
        holes: [Hole] = []
    ) throws -> RoomArchitecturalCeiling {
        RoomArchitecturalCeiling(
            id: try id("ceiling.act"),
            variant: variant,
            footprint: try Fixtures.footprint(outer, holes: holes),
            elevationMeters: elevation,
            gridPitch: pitch,
            materialID: try id("mat.test.finish")
        )
    }

    private func generate(
        _ variant: RoomArchitecturalCeilingVariant,
        _ pitch: RoomArchitecturalCeilingGridPitch,
        outer: [Point],
        holes: [Hole] = []
    ) throws -> [RoomArchitecturalShellComponent] {
        try Shell.ceiling(try ceiling(variant: variant, pitch: pitch, outer: outer, holes: holes))
    }

    private func footprint(_ outer: [Point], holes: [Hole] = []) throws -> RoomArchitecturalFootprint {
        try Fixtures.footprint(outer, holes: holes)
    }

    private func ofKind(
        _ components: [RoomArchitecturalShellComponent],
        _ kind: RoomArchitecturalShellComponentKind
    ) -> [RoomArchitecturalShellComponent] {
        components.filter { $0.kind == kind }
    }

    private func bounds(_ mesh: RoomNeutralMesh) -> (min: SIMD3<Double>, max: SIMD3<Double>) {
        var lower = mesh.positions[0]
        var upper = mesh.positions[0]
        for position in mesh.positions {
            lower = pointwiseMin(lower, position)
            upper = pointwiseMax(upper, position)
        }
        return (lower, upper)
    }

    private func near(_ a: Double, _ b: Double) -> Bool {
        abs(a - b) <= 1e-12
    }

    private func plan(_ mesh: RoomNeutralMesh, _ vertex: Int) -> Point {
        let p = mesh.positions[vertex]
        return pt(p.x, p.z)
    }

    /// Triangles that face up. A prism's upward faces project onto its plan footprint exactly once.
    private func upward(_ component: RoomArchitecturalShellComponent) -> [(Int, Int, Int)] {
        Fixtures.allTriangles(component.mesh).filter { Fixtures.faceNormal(component.mesh, $0).y > 0.5 }
    }

    private func planArea(_ component: RoomArchitecturalShellComponent) -> Double {
        Fixtures.projectedArea(component.mesh, upward(component))
    }

    /// Plan triangles of the faces of one component that point up, or down when `up` is false.
    private func planFaces(_ component: RoomArchitecturalShellComponent, up: Bool) -> [[Point]] {
        Fixtures.allTriangles(component.mesh)
            .filter { triangle in
                let facing = Fixtures.faceNormal(component.mesh, triangle).y
                return up ? facing > 0.5 : facing < -0.5
            }
            .map { triangle in
                [plan(component.mesh, triangle.0), plan(component.mesh, triangle.1), plan(component.mesh, triangle.2)]
            }
    }

    /// Plan area common to two convex triangles, found by clipping `subject` against each edge of `clip`.
    private func overlapArea(_ subject: [Point], _ clip: [Point]) -> Double {
        let sign = shoelace(clip) >= 0 ? 1.0 : -1.0
        var polygon = subject
        for index in clip.indices {
            let start = clip[index]
            let end = clip[(index + 1) % clip.count]
            var next: [Point] = []
            for current in polygon.indices {
                let p = polygon[current]
                let q = polygon[(current + 1) % polygon.count]
                let dp = sign * signedSide(p, start, end)
                let dq = sign * signedSide(q, start, end)
                if dp >= 0 {
                    next.append(p)
                }
                if (dp >= 0) != (dq >= 0) {
                    let t = dp / (dp - dq)
                    next.append(Point(x: p.x + (q.x - p.x) * t, z: p.z + (q.z - p.z) * t))
                }
            }
            polygon = next
            if polygon.count < 3 {
                return 0
            }
        }
        return abs(shoelace(polygon))
    }

    /// Signed plan area of a ring by the shoelace sum, positive when the ring runs counterclockwise.
    private func shoelace(_ ring: [Point]) -> Double {
        var sum = 0.0
        for index in ring.indices {
            let a = ring[index]
            let b = ring[(index + 1) % ring.count]
            sum += a.x * b.z - b.x * a.z
        }
        return sum / 2
    }

    private func isFlange(_ component: RoomArchitecturalShellComponent) -> Bool {
        component.mesh.name.hasSuffix(".flange")
    }

    private func inRegion(_ p: Point, _ footprint: RoomArchitecturalFootprint) -> Bool {
        Fixtures.contains(p, in: footprint.polygonCorners)
            && !footprint.holes.contains { Fixtures.contains(p, in: $0.polygonCorners) }
    }

    private func signedSide(_ p: Point, _ a: Point, _ b: Point) -> Double {
        (b.x - a.x) * (p.z - a.z) - (b.z - a.z) * (p.x - a.x)
    }

    /// Upward triangles of `components` that cover `p`, counting each triangle that contains it.
    private func coverCount(_ p: Point, _ components: [RoomArchitecturalShellComponent]) -> Int {
        var count = 0
        for component in components {
            for triangle in upward(component) {
                let a = plan(component.mesh, triangle.0)
                let b = plan(component.mesh, triangle.1)
                let c = plan(component.mesh, triangle.2)
                let s1 = signedSide(p, a, b)
                let s2 = signedSide(p, b, c)
                let s3 = signedSide(p, c, a)
                if (s1 >= 0 && s2 >= 0 && s3 >= 0) || (s1 <= 0 && s2 <= 0 && s3 <= 0) {
                    count += 1
                }
            }
        }
        return count
    }

    /// The face that a vertical ray from far below meets first at plan point `p`. Every triangle whose plan
    /// projection strictly contains `p` is a candidate, and its height comes from its own plane. The face normal is
    /// the winding cross product, so a room-facing underside reports `facesDown`.
    private func firstHitFromBelow(
        _ p: Point,
        _ components: [RoomArchitecturalShellComponent]
    ) -> (height: Double, kind: RoomArchitecturalShellComponentKind, facesDown: Bool)? {
        var best: (height: Double, kind: RoomArchitecturalShellComponentKind, facesDown: Bool)?
        for component in components {
            for triangle in Fixtures.allTriangles(component.mesh) {
                let a = component.mesh.positions[triangle.0]
                let b = component.mesh.positions[triangle.1]
                let c = component.mesh.positions[triangle.2]
                let s1 = signedSide(p, pt(a.x, a.z), pt(b.x, b.z))
                let s2 = signedSide(p, pt(b.x, b.z), pt(c.x, c.z))
                let s3 = signedSide(p, pt(c.x, c.z), pt(a.x, a.z))
                guard (s1 > 0 && s2 > 0 && s3 > 0) || (s1 < 0 && s2 < 0 && s3 < 0) else {
                    continue
                }
                let ux = b.x - a.x, uy = b.y - a.y, uz = b.z - a.z
                let vx = c.x - a.x, vy = c.y - a.y, vz = c.z - a.z
                let n = SIMD3(uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx)
                guard abs(n.y) > 1e-12 else {
                    continue
                }
                let height = a.y - (n.x * (p.x - a.x) + n.z * (p.z - a.z)) / n.y
                if best == nil || height < best!.height {
                    best = (height, component.kind, n.y < 0)
                }
            }
        }
        return best
    }

    /// Every sample inside the footprint lies under exactly one upward face. Every sample outside lies under none.
    private func assertTilesCoverFootprint(
        _ tiles: [RoomArchitecturalShellComponent],
        _ footprint: RoomArchitecturalFootprint,
        samples: Int = 48,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let xs = footprint.polygonCorners.map(\.x)
        let zs = footprint.polygonCorners.map(\.z)
        var mismatches: [String] = []
        for i in 0..<samples {
            for j in 0..<samples {
                let p = pt(
                    xs.min()! + (xs.max()! - xs.min()!) * (Double(i) + 0.3712) / Double(samples),
                    zs.min()! + (zs.max()! - zs.min()!) * (Double(j) + 0.6181) / Double(samples)
                )
                let expected = inRegion(p, footprint) ? 1 : 0
                let found = coverCount(p, tiles)
                if found != expected {
                    mismatches.append("(\(p.x), \(p.z)) covered \(found), expected \(expected)")
                }
            }
        }
        XCTAssertTrue(mismatches.isEmpty, "\(mismatches.count) sample(s) disagree, first: \(mismatches.prefix(3))", file: file, line: line)
    }

    /// Every upward triangle centroid of every component lies inside the contour and outside every hole.
    private func assertInsideRegion(
        _ components: [RoomArchitecturalShellComponent],
        _ footprint: RoomArchitecturalFootprint,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        for component in components {
            for triangle in upward(component) {
                let centroid = Fixtures.centroid(component.mesh, triangle)
                XCTAssertTrue(
                    inRegion(centroid, footprint),
                    "\(component.mesh.name) has area outside the contour or inside a hole",
                    file: file,
                    line: line
                )
            }
        }
    }

    /// Every component is a closed prism, so two of them overlap by positive volume exactly when their heights
    /// overlap and their upward faces overlap in plan. The plan overlap is measured triangle pair by triangle pair.
    private func assertNoPositiveVolumeOverlap(
        _ components: [RoomArchitecturalShellComponent],
        label: String = "",
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let tops = components.map { planFaces($0, up: true) }
        let heights = components.map { bounds($0.mesh) }
        var overlaps: [String] = []
        for i in components.indices {
            for j in components.indices where j > i {
                let height = min(heights[i].max.y, heights[j].max.y) - max(heights[i].min.y, heights[j].min.y)
                guard height > 1e-9 else {
                    continue
                }
                var area = 0.0
                for a in tops[i] {
                    for b in tops[j] {
                        area += overlapArea(a, b)
                    }
                }
                if area > 1e-12 {
                    overlaps.append("\(components[i].mesh.name) and \(components[j].mesh.name)")
                }
            }
        }
        XCTAssertTrue(overlaps.isEmpty, "\(label) positive-volume overlaps: \(overlaps.prefix(4))", file: file, line: line)
    }

    private func bayFootprintCorners() -> [Point] {
        rectangle(2.4384, 3.048)
    }

    // MARK: Tile coverage

    func testStandardBayTilesCoverEveryCellIncludingTheDiscardedMarginStrips() throws {
        // 2.4384 m by 3.048 m: four modules across, and two rows of 1.2192 m centered in the 3.048 m side, which leaves
        // a 0.3048 m margin strip at each end.
        let outline = bayFootprintCorners()
        let all = try generate(.actTwoByFour, .twoByFour, outer: outline)
        let tiles = ofKind(all, .actTile)
        XCTAssertEqual(tiles.count, 16)
        XCTAssertEqual(tiles.reduce(0) { $0 + planArea($1) }, 2.4384 * 3.048, accuracy: 1e-9)
        assertTilesCoverFootprint(tiles, try footprint(outline))

        let strips = tiles.filter { near(bounds($0.mesh).min.z, 0) || near(bounds($0.mesh).max.z, 3.048) }
        XCTAssertEqual(strips.count, 8)
        XCTAssertEqual(strips.reduce(0) { $0 + planArea($1) }, 1.48644864, accuracy: 1e-9)
        XCTAssertEqual(strips.reduce(0) { $0 + planArea($1) } / (2.4384 * 3.048), 0.2, accuracy: 1e-9)
        for strip in strips {
            let box = bounds(strip.mesh)
            XCTAssertEqual(box.max.x - box.min.x, pitchX, accuracy: 1e-12)
            XCTAssertEqual(box.max.z - box.min.z, 0.3048, accuracy: 1e-12)
            Fixtures.assertClosedPrism(strip.mesh, area: pitchX * 0.3048, height: tileThickness)
        }
    }

    func testFullModulesKeepExactNominalPitchAndCeilingPlaneBottoms() throws {
        let all = try generate(.actTwoByFour, .twoByFour, outer: bayFootprintCorners())
        let full = ofKind(all, .actTile).filter { tile in
            let box = bounds(tile.mesh)
            return !near(box.min.z, 0) && !near(box.max.z, 3.048)
        }
        XCTAssertEqual(full.count, 8)
        for tile in full {
            let box = bounds(tile.mesh)
            XCTAssertEqual(box.max.x - box.min.x, pitchX, accuracy: 1e-12)
            XCTAssertEqual(box.max.z - box.min.z, pitchZ, accuracy: 1e-12)
            // Each tile rests on the flange tops, so its underside sits one flange height above the ceiling plane.
            XCTAssertEqual(box.min.y, elevation + flangeHeight, accuracy: 1e-12)
            XCTAssertEqual(box.max.y, elevation + flangeHeight + tileThickness, accuracy: 1e-12)
            Fixtures.assertClosedPrism(tile.mesh, area: pitchX * pitchZ, height: tileThickness)
            XCTAssertEqual(tile.materialID, try id("mat.test.finish"))
            XCTAssertEqual(Set(tile.mesh.submeshes.map(\.materialSlot)), [0])
        }
    }

    func testSubModuleCeilingEmitsItsClosedIntersectionInsteadOfVanishing() throws {
        // A 0.3 m square holds no whole 0.6096 m module, yet its whole area is ceiling.
        let outline = rectangle(0.3, 0.3)
        let all = try generate(.actTwoByTwo, .twoByTwo, outer: outline)
        let tiles = ofKind(all, .actTile)
        XCTAssertEqual(tiles.count, 1)
        let tile = try XCTUnwrap(tiles.first)
        XCTAssertEqual(planArea(tile), 0.09, accuracy: 1e-12)
        Fixtures.assertClosedPrism(tile.mesh, area: 0.09, height: tileThickness)
        assertTilesCoverFootprint(tiles, try footprint(outline))
        XCTAssertEqual(ofKind(all, .actMainTee).count, 4)
        XCTAssertEqual(ofKind(all, .actCrossTee).count, 4)
    }

    func testTwoByTwoCeilingFullModulesStillMatchTheirPitch() throws {
        let all = try generate(.actTwoByTwo, .twoByTwo, outer: rectangle(1.2192, 1.2192))
        let tiles = ofKind(all, .actTile)
        XCTAssertEqual(tiles.count, 4)
        for tile in tiles {
            let box = bounds(tile.mesh)
            XCTAssertEqual(box.max.x - box.min.x, 0.6096, accuracy: 1e-12)
            XCTAssertEqual(box.max.z - box.min.z, 0.6096, accuracy: 1e-12)
            Fixtures.assertClosedPrism(tile.mesh, area: 0.6096 * 0.6096, height: tileThickness)
        }
        assertTilesCoverFootprint(tiles, try footprint(rectangle(1.2192, 1.2192)))
    }

    func testHoleAlignedWithTheGridRemovesItsAreaFromEveryCellItTouches() throws {
        let hole: Hole = (id: "hole.shaft", corners: [pt(0.9, 1.2), pt(1.5, 1.2), pt(1.5, 1.8), pt(0.9, 1.8)])
        let outline = bayFootprintCorners()
        let footprint = try footprint(outline, holes: [hole])
        let tiles = ofKind(try generate(.actTwoByFour, .twoByFour, outer: outline, holes: [hole]), .actTile)
        XCTAssertEqual(tiles.reduce(0) { $0 + planArea($1) }, 2.4384 * 3.048 - 0.6 * 0.6, accuracy: 1e-9)
        assertTilesCoverFootprint(tiles, footprint)
    }

    func testOffsetShaftInsideOneCellLeavesThatCellAsAClosedSolidWithAHole() throws {
        let hole: Hole = (id: "hole.offset", corners: [pt(0.2, 0.2), pt(0.4, 0.2), pt(0.4, 0.4), pt(0.2, 0.4)])
        let outline = rectangle(1.2192, 1.2192)
        let footprint = try footprint(outline, holes: [hole])
        let all = try generate(.actTwoByTwo, .twoByTwo, outer: outline, holes: [hole])
        let tiles = ofKind(all, .actTile)
        XCTAssertEqual(tiles.count, 4)
        XCTAssertEqual(tiles.reduce(0) { $0 + planArea($1) }, 1.2192 * 1.2192 - 0.04, accuracy: 1e-9)
        for tile in tiles {
            Fixtures.assertClosedPrism(tile.mesh, area: planArea(tile), height: tileThickness)
        }
        assertTilesCoverFootprint(tiles, footprint)
    }

    func testHoleCrossingAGridLineDoesNotLeakIntoEitherCell() throws {
        let hole: Hole = (id: "hole.crossing", corners: [pt(0.5, 0.5), pt(0.8, 0.5), pt(0.8, 0.7), pt(0.5, 0.7)])
        let outline = rectangle(1.2192, 1.2192)
        let footprint = try footprint(outline, holes: [hole])
        let all = try generate(.actTwoByTwo, .twoByTwo, outer: outline, holes: [hole])
        assertTilesCoverFootprint(ofKind(all, .actTile), footprint)
        assertInsideRegion(all, footprint)
    }

    func testNotchedLShapedOutlineCoversItsContourWithClippedCells() throws {
        let outline = [pt(0, 0), pt(2.4384, 0), pt(2.4384, 1.8288), pt(1.2192, 1.8288), pt(1.2192, 3.048), pt(0, 3.048)]
        let footprint = try footprint(outline)
        let all = try generate(.actTwoByFour, .twoByFour, outer: outline)
        let tiles = ofKind(all, .actTile)
        XCTAssertEqual(tiles.reduce(0) { $0 + planArea($1) }, Fixtures.expectedArea(footprint), accuracy: 1e-9)
        assertTilesCoverFootprint(tiles, footprint)
        assertInsideRegion(all, footprint)
    }

    func testAngledOutlineCoversItsSlantedContourWithClippedCells() throws {
        let outline = [pt(0, 0), pt(2.4, 0), pt(3.0, 1.8), pt(0.6, 1.8)]
        let footprint = try footprint(outline)
        let all = try generate(.actTwoByFour, .twoByFour, outer: outline)
        let tiles = ofKind(all, .actTile)
        XCTAssertEqual(tiles.reduce(0) { $0 + planArea($1) }, Fixtures.expectedArea(footprint), accuracy: 1e-9)
        assertTilesCoverFootprint(tiles, footprint)
        assertInsideRegion(all, footprint)
    }

    // MARK: Tee clipping and fit

    func testStandardBayTeeMembersFitTheGridWithoutPositiveVolumeOverlap() throws {
        let all = try generate(.actTwoByFour, .twoByFour, outer: bayFootprintCorners())
        let mains = ofKind(all, .actMainTee)
        let crosses = ofKind(all, .actCrossTee)
        // Five main lines by four rows, and five cross lines by four columns, each as a flange and a web.
        XCTAssertEqual(mains.count, 2 * 5 * 4)
        XCTAssertEqual(crosses.count, 2 * 5 * 4)
        assertNoPositiveVolumeOverlap(all)

        for member in mains {
            let box = bounds(member.mesh)
            let atEdge = near(box.min.x, 0) || near(box.max.x, 2.4384)
            let full = isFlange(member) ? flangeWidth : webThickness
            XCTAssertEqual(box.max.x - box.min.x, atEdge ? full / 2 : full, accuracy: 1e-12)
            let length = box.max.z - box.min.z
            XCTAssertTrue(near(length, 0.3048) || near(length, pitchZ), "main run length \(length)")
        }
        for member in crosses {
            let box = bounds(member.mesh)
            // A cross runs between two mains, so it stops at their faces: flange at the flange edge, web at the web face.
            let expectedX = isFlange(member) ? pitchX - flangeWidth : pitchX - webThickness
            XCTAssertEqual(box.max.x - box.min.x, expectedX, accuracy: 1e-12)
            let atEdge = near(box.min.z, 0) || near(box.max.z, 3.048)
            let full = isFlange(member) ? flangeWidth : webThickness
            XCTAssertEqual(box.max.z - box.min.z, atEdge ? full / 2 : full, accuracy: 1e-12)
        }
    }

    func testFlangesHangAtTheCeilingPlaneWhileWebsRiseFromTheTiles() throws {
        let all = try generate(.actTwoByFour, .twoByFour, outer: bayFootprintCorners())
        let flangeTop = elevation + flangeHeight
        let tees = ofKind(all, .actMainTee) + ofKind(all, .actCrossTee)
        for tile in ofKind(all, .actTile) {
            XCTAssertEqual(bounds(tile.mesh).min.y, flangeTop, accuracy: 1e-12, "\(tile.mesh.name) is not seated on the grid")
        }
        for tee in tees where isFlange(tee) {
            let box = bounds(tee.mesh)
            XCTAssertEqual(box.min.y, elevation, accuracy: 1e-12, "\(tee.mesh.name) is not exposed at the ceiling plane")
            XCTAssertEqual(box.max.y, flangeTop, accuracy: 1e-12, "\(tee.mesh.name) does not meet the tile underside")
        }
        for tee in tees where !isFlange(tee) {
            let box = bounds(tee.mesh)
            XCTAssertEqual(box.min.y, flangeTop + tileThickness, accuracy: 1e-12, "\(tee.mesh.name) does not start at the tile top")
            XCTAssertEqual(box.max.y, elevation + tileThickness + teeHeight, accuracy: 1e-12)
        }
        let lowest = all.map { bounds($0.mesh).min.y }.min() ?? 0
        XCTAssertEqual(lowest, elevation, accuracy: 1e-12)
    }

    func testFirstHitFromBelowFindsExposedFlangesAndSeatedTiles() throws {
        let all = try generate(.actTwoByFour, .twoByFour, outer: bayFootprintCorners())
        let flangeTop = elevation + flangeHeight
        // Five millimetres inside a main flange, away from every cross line.
        let mainFlange = try XCTUnwrap(firstHitFromBelow(pt(pitchX + 0.005, 0.45), all))
        XCTAssertEqual(mainFlange.kind, .actMainTee)
        XCTAssertTrue(mainFlange.facesDown, "the main flange underside must face the room")
        XCTAssertEqual(mainFlange.height, elevation, accuracy: 1e-12)
        // Five millimetres inside a cross flange, away from every main line.
        let crossFlange = try XCTUnwrap(firstHitFromBelow(pt(0.3, 1.524 + 0.005), all))
        XCTAssertEqual(crossFlange.kind, .actCrossTee)
        XCTAssertTrue(crossFlange.facesDown)
        XCTAssertEqual(crossFlange.height, elevation, accuracy: 1e-12)
        // A tile interior and the tile beside a flange both show the tile underside, seated on the flange top.
        let tileInterior = try XCTUnwrap(firstHitFromBelow(pt(0.3, 0.6), all))
        XCTAssertEqual(tileInterior.kind, .actTile)
        XCTAssertTrue(tileInterior.facesDown)
        XCTAssertEqual(tileInterior.height, flangeTop, accuracy: 1e-12)
        let beside = try XCTUnwrap(firstHitFromBelow(pt(pitchX - 0.015, 0.45), all))
        XCTAssertEqual(beside.kind, .actTile)
        XCTAssertEqual(beside.height, flangeTop, accuracy: 1e-12)
    }

    func testFirstHitSweepShowsFlangesOnSeamsAndSeatedTilesElsewhere() throws {
        // Every seam of the 2-by-4 bay carries a flange: mains at each module line, crosses at each row line.
        let all = try generate(.actTwoByFour, .twoByFour, outer: bayFootprintCorners())
        let flangeTop = elevation + flangeHeight
        let mainLines = [0, pitchX, 2 * pitchX, 3 * pitchX, 4 * pitchX]
        let crossLines = [0, 0.3048, 1.524, 2.7432, 3.048]
        let half = flangeWidth / 2
        let samples = 60
        var failures: [String] = []
        for i in 0..<samples {
            for j in 0..<samples {
                let p = pt(2.4384 * (Double(i) + 0.3712) / Double(samples), 3.048 * (Double(j) + 0.6181) / Double(samples))
                guard let hit = firstHitFromBelow(p, all) else {
                    failures.append("(\(p.x), \(p.z)) has no face below")
                    continue
                }
                let onSeam = mainLines.contains { abs(p.x - $0) < half } || crossLines.contains { abs(p.z - $0) < half }
                let kindMatches = onSeam
                    ? (hit.kind == .actMainTee || hit.kind == .actCrossTee)
                    : hit.kind == .actTile
                let expectedHeight = onSeam ? elevation : flangeTop
                if !kindMatches || !hit.facesDown || abs(hit.height - expectedHeight) > 1e-12 {
                    let expected = onSeam ? "a tee flange" : "a tile"
                    failures.append("(\(p.x), \(p.z)) first hit \(hit.kind) at \(hit.height), expected \(expected) at \(expectedHeight)")
                }
            }
        }
        XCTAssertTrue(failures.isEmpty, "\(failures.count) sample(s) disagree, first: \(failures.prefix(3))")
    }

    func testParallelMainsOfNarrowAndShallowMarginsOccupyEachStripOnce() throws {
        // A 0.02 m cell has perimeter mains at x = 0 and x = 0.02, and both flanges, 0.0238 m wide, reach the middle.
        let narrow = rectangle(0.02, 0.3)
        let narrowAll = try generate(.actTwoByTwo, .twoByTwo, outer: narrow)
        XCTAssertEqual(ofKind(narrowAll, .actTile).count, 1)
        assertNoPositiveVolumeOverlap(narrowAll, label: "0.02 by 0.30 m")
        assertInsideRegion(narrowAll, try footprint(narrow))
        assertTilesCoverFootprint(ofKind(narrowAll, .actTile), try footprint(narrow))
        // A 1.2392 m bay with 0.010 m margins has perimeter lines at x = 0 and 0.01, and at 1.2292 and 1.2392.
        let shallow = rectangle(2 * pitchX + 0.02, 2 * pitchX)
        let shallowAll = try generate(.actTwoByTwo, .twoByTwo, outer: shallow)
        assertNoPositiveVolumeOverlap(shallowAll, label: "1.2392 by 1.2192 m")
        assertInsideRegion(shallowAll, try footprint(shallow))
        assertTilesCoverFootprint(ofKind(shallowAll, .actTile), try footprint(shallow))
    }

    func testShaftTangentToAGridLineLeavesACompleteCeilingWithAnEmptyShaft() throws {
        // The apex touches the x = 0.6096 grid line at one vertex, so the cell beside it keeps a pinched outline.
        let apex = pt(0.6096, 0.35)
        let hole: Hole = (id: "hole.tangent", corners: [pt(0.4, 0.2), apex, pt(0.4, 0.5)])
        let outline = rectangle(1.2192, 1.2192)
        let footprint = try footprint(outline, holes: [hole])
        let all = try generate(.actTwoByTwo, .twoByTwo, outer: outline, holes: [hole])
        let tiles = ofKind(all, .actTile)
        let shaftArea = 0.5 * abs((0.6096 - 0.4) * (0.5 - 0.2) - (0.4 - 0.4) * (0.35 - 0.2))
        XCTAssertEqual(tiles.reduce(0) { $0 + planArea($1) }, 1.2192 * 1.2192 - shaftArea, accuracy: 1e-9)
        assertTilesCoverFootprint(tiles, footprint)
        assertInsideRegion(all, footprint)
        assertNoPositiveVolumeOverlap(all, label: "tangent shaft")
        XCTAssertEqual(coverCount(pt(0.5, 0.35), tiles), 0, "the shaft must stay empty")
        XCTAssertEqual(coverCount(pt(0.45, 0.3), tiles), 0, "the shaft interior below the grid line must stay empty")
        XCTAssertEqual(coverCount(pt(0.45, 0.4), tiles), 0, "the shaft interior above the grid line must stay empty")
        // The apex is binary-exact in its meshes: the tile vertex equals it bit for bit.
        let apexKept = tiles.contains { tile in tile.mesh.positions.contains { $0.x == apex.x && $0.z == apex.z } }
        XCTAssertTrue(apexKept, "the shaft apex must appear in the mesh output")
    }

    func testPositiveAreaCellFromAnAngledEdgeKeepsItsClosedIntersection() throws {
        // The diagonal edge runs 1e-6 m below the cell corner, so the lower-right cell keeps a sliver of 2.5e-13 m^2.
        let p = pitchX
        let d = 1e-6
        let outline = [pt(0, 0), pt(2 * p, 2 * p - d), pt(0, 2 * p)]
        let all = try generate(.actTwoByTwo, .twoByTwo, outer: outline)
        let tiles = ofKind(all, .actTile)
        XCTAssertEqual(tiles.reduce(0) { $0 + planArea($1) }, 2 * p * p, accuracy: 1e-9)
        XCTAssertEqual(coverCount(pt(0.609600125, 0.609599875), tiles), 1, "the positive sliver must be ceiling")
        // The sliver is a right triangle with legs d/2 and p·d/(2p−d), so its area is half their product. Its tile keeps
        // that area in the mesh output, which is 1.25e-13 m² (doubled area 2.5e-13).
        let sliverArea = (d / 2) * (p * d / (2 * p - d)) / 2
        let sliver = tiles.filter { tile in
            let box = bounds(tile.mesh)
            return box.min.x >= p - 1e-12 && box.max.x <= p + 1e-5 && box.max.z <= p + 1e-12
        }
        XCTAssertEqual(sliver.count, 1)
        XCTAssertEqual(sliver.reduce(0) { $0 + planArea($1) }, sliverArea, accuracy: 1e-15)
        assertNoPositiveVolumeOverlap(all, label: "angled outline")
        assertInsideRegion(all, try footprint(outline))
    }

    func testOuterEdgeFlangesAreClippedToTheRoomEdge() throws {
        let all = try generate(.actTwoByTwo, .twoByTwo, outer: rectangle(1.2192, 1.2192))
        let leftEdge = ofKind(all, .actMainTee).filter { isFlange($0) && near(bounds($0.mesh).min.x, 0) }
        XCTAssertEqual(leftEdge.count, 2)
        for flange in leftEdge {
            let box = bounds(flange.mesh)
            XCTAssertEqual(box.max.x, flangeWidth / 2, accuracy: 1e-12)
            // Two 2-by-2 modules run along this edge, so each flange spans one 0.6096 m module length.
            XCTAssertEqual(planArea(flange), flangeWidth / 2 * 0.6096, accuracy: 1e-12)
        }
        assertInsideRegion(all, try footprint(rectangle(1.2192, 1.2192)))
    }

    func testTeesStayInsideAShaftAndOutsideTheContourForEveryFixture() throws {
        let hole: Hole = (id: "hole.shaft", corners: [pt(0.9, 1.2), pt(1.5, 1.2), pt(1.5, 1.8), pt(0.9, 1.8)])
        let fixtures: [(outline: [Point], holes: [Hole], variant: RoomArchitecturalCeilingVariant, pitch: RoomArchitecturalCeilingGridPitch)] = [
            (bayFootprintCorners(), [hole], .actTwoByFour, .twoByFour),
            ([pt(0, 0), pt(2.4384, 0), pt(2.4384, 1.8288), pt(1.2192, 1.8288), pt(1.2192, 3.048), pt(0, 3.048)], [], .actTwoByFour, .twoByFour),
            ([pt(0, 0), pt(2.4, 0), pt(3.0, 1.8), pt(0.6, 1.8)], [], .actTwoByFour, .twoByFour)
        ]
        for fixture in fixtures {
            let footprint = try footprint(fixture.outline, holes: fixture.holes)
            let all = try generate(fixture.variant, fixture.pitch, outer: fixture.outline, holes: fixture.holes)
            assertInsideRegion(all, footprint)
        }
    }

    func testModuleCapAppliesWhenOneSideIsNarrowerThanAModule() throws {
        // A 0.3 m side holds no whole module across, so the other side alone sets the lattice: 4097 modules is over the cap.
        assertShellError({
            try Shell.ceiling(try self.ceiling(variant: .actTwoByTwo, pitch: .twoByTwo, outer: self.rectangle(0.3, self.pitchX * 4097)))
        }, isLimitExceeded)
    }

    func testTileAndTeeSolidsNeverOverlapInVolumeAcrossEveryFixture() throws {
        let shaft: Hole = (id: "hole.shaft", corners: [pt(0.9, 1.2), pt(1.5, 1.2), pt(1.5, 1.8), pt(0.9, 1.8)])
        let fixtures: [(label: String, outline: [Point], holes: [Hole], variant: RoomArchitecturalCeilingVariant, pitch: RoomArchitecturalCeilingGridPitch)] = [
            ("bay with shaft", bayFootprintCorners(), [shaft], .actTwoByFour, .twoByFour),
            ("shaft crossing a grid line", rectangle(1.2192, 1.2192), [(id: "hole.crossing", corners: [pt(0.5, 0.5), pt(0.8, 0.5), pt(0.8, 0.7), pt(0.5, 0.7)])], .actTwoByTwo, .twoByTwo),
            ("offset shaft", rectangle(1.2192, 1.2192), [(id: "hole.offset", corners: [pt(0.2, 0.2), pt(0.4, 0.2), pt(0.4, 0.4), pt(0.2, 0.4)])], .actTwoByTwo, .twoByTwo),
            ("notched L", [pt(0, 0), pt(2.4384, 0), pt(2.4384, 1.8288), pt(1.2192, 1.8288), pt(1.2192, 3.048), pt(0, 3.048)], [], .actTwoByFour, .twoByFour),
            ("angled", [pt(0, 0), pt(2.4, 0), pt(3.0, 1.8), pt(0.6, 1.8)], [], .actTwoByFour, .twoByFour),
            ("sub-module square", rectangle(0.3, 0.3), [], .actTwoByTwo, .twoByTwo),
        ]
        for fixture in fixtures {
            let all = try generate(fixture.variant, fixture.pitch, outer: fixture.outline, holes: fixture.holes)
            assertNoPositiveVolumeOverlap(all, label: fixture.label)
        }
    }

    func testRepeatedGenerationProducesIdenticalDigestsInOrder() throws {
        let outline = [pt(0, 0), pt(2.4384, 0), pt(2.4384, 1.8288), pt(1.2192, 1.8288), pt(1.2192, 3.048), pt(0, 3.048)]
        let first = try generate(.actTwoByFour, .twoByFour, outer: outline).map { $0.mesh.digest }
        let second = try generate(.actTwoByFour, .twoByFour, outer: outline).map { $0.mesh.digest }
        XCTAssertFalse(first.isEmpty)
        XCTAssertEqual(first, second)
    }

    // MARK: Errors

    func testCeilingWithMissingOrMismatchedGridPitchFails() throws {
        let outline = rectangle(2.4384, 3.048)
        assertShellError({ try Shell.ceiling(try self.ceiling(variant: .actTwoByFour, pitch: nil, outer: outline)) }, isInvalidMesh)
        assertShellError({
            try Shell.ceiling(try self.ceiling(variant: .actTwoByFour, pitch: .twoByTwo, outer: outline))
        }, isInvalidMesh)
        assertShellError({
            try Shell.ceiling(try self.ceiling(variant: .flatDrywall, pitch: .twoByFour, outer: outline))
        }, isInvalidMesh)
    }

    func testOversizedCeilingFailsWithLimitBeforeBuildingModules() throws {
        let outline = rectangle(100, 100)
        assertShellError({
            try Shell.ceiling(try self.ceiling(variant: .actTwoByTwo, pitch: .twoByTwo, outer: outline))
        }, isLimitExceeded)
    }

    func testModuleCapAdmitsExactlyTheMaximumLatticeAndRejectsOneMore() throws {
        // 64 by 64 modules is 4096, the largest lattice the grid accepts. Each module stays a whole tile.
        let side = pitchX * 64
        let all = try generate(.actTwoByTwo, .twoByTwo, outer: rectangle(side, side))
        let tiles = ofKind(all, .actTile)
        XCTAssertEqual(tiles.count, 4096)
        XCTAssertEqual(tiles.reduce(0) { $0 + planArea($1) }, side * side, accuracy: 1e-6)
        // One more column is 4097 modules, which must fail before any tile is built.
        assertShellError({
            try Shell.ceiling(try self.ceiling(variant: .actTwoByTwo, pitch: .twoByTwo, outer: self.rectangle(self.pitchX * 4097, self.pitchX)))
        }, isLimitExceeded)
    }

    private func assertShellError(
        _ expression: () throws -> [RoomArchitecturalShellComponent],
        _ check: (RoomNeutralMeshError) -> Bool,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertThrowsError(try expression(), file: file, line: line) { error in
            guard let typed = error as? RoomNeutralMeshError else {
                XCTFail("untyped error: \(error)", file: file, line: line)
                return
            }
            XCTAssertTrue(check(typed), "unexpected error: \(typed)", file: file, line: line)
        }
    }

    private func isInvalidMesh(_ error: RoomNeutralMeshError) -> Bool {
        if case .invalidMesh = error { return true }
        return false
    }

    private func isLimitExceeded(_ error: RoomNeutralMeshError) -> Bool {
        if case .limitExceeded = error { return true }
        return false
    }
}
