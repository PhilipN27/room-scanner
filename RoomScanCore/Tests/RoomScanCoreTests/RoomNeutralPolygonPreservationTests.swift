import XCTest
@testable import RoomScanCore

/// Scene-valid authored rings must survive triangulation, extrusion, and the shell path (M2-B01).
/// Corners are neither simplified away nor bridged out of existence, and shallow nonzero geometry is
/// not rejected as flat. Every oracle comes from the authored ring: shoelace area, crossing-number
/// occupancy, and projected cap coverage, never from the generator's own plan.
final class RoomNeutralPolygonPreservationTests: XCTestCase {
    typealias Point = RoomArchitecturalPlanPoint
    typealias Fixtures = NeutralPolygonFixtures

    /// Each of the eight corners is cut by a bevel of 2^-29 m. Every edge stays above the one-nanometer
    /// length tolerance, and every bevel turn is nonzero.
    private var beveledOuter: [Point] {
        let g = 0x1p-29
        return [
            Point(x: g, z: 0), Point(x: 8 - g, z: 0), Point(x: 8, z: g), Point(x: 8, z: 8 - g),
            Point(x: 8 - g, z: 8), Point(x: g, z: 8), Point(x: 0, z: 8 - g), Point(x: 0, z: g)
        ]
    }

    private var beveledHole: [Point] {
        Fixtures.rectangle(minX: 3, minZ: 3, maxX: 5, maxZ: 5)
    }

    /// A 4 m square with a notch of depth 2^-21 m and width 2^-19 m. The notch removes exactly 2^-41 m².
    private var notchedOuter: [Point] {
        let s = 0x1p-20
        let t = 0x1p-21
        return [
            Point(x: 0, z: 0), Point(x: s, z: t), Point(x: 2 * s, z: 0),
            Point(x: 4, z: 0), Point(x: 4, z: 4), Point(x: 0, z: 4)
        ]
    }

    /// A shallow nonzero triangle: base 20 m, apex 1e-8 m off the base line, area 1e-7 m².
    private var shallowTriangle: [Point] {
        [Point(x: 0, z: 0), Point(x: 20, z: 0), Point(x: 40, z: 1e-8)]
    }

    // MARK: P01 beveled footprint with a hole

    func testBeveledFootprintWithHoleExtrudesClosedPrismWithHoleIntact() throws {
        let footprint = try Fixtures.footprint(beveledOuter, holes: [(id: "hole.shaft", corners: beveledHole)])
        let mesh = try Fixtures.extrude(footprint, heightMeters: 1)

        let expectedArea = Fixtures.expectedArea(footprint)
        XCTAssertEqual(expectedArea, 60, accuracy: 1e-12)
        Fixtures.assertClosedPrism(mesh, area: expectedArea, height: 1)

        // Twelve plan vertices (eight contour corners and four hole corners) give twelve nonzero cap triangles.
        let top = Fixtures.triangles(mesh, in: mesh.submeshes[0])
        XCTAssertEqual(top.count, 12)
        XCTAssertEqual(capVertices(top), Set(0..<12), "every authored corner bounds the cap")
        XCTAssertEqual(Fixtures.projectedArea(mesh, top), expectedArea, accuracy: 1e-9)
        XCTAssertFalse(covers(mesh, top, Point(x: 4, z: 4)), "the hole centre is not capped")
        XCTAssertTrue(covers(mesh, top, Point(x: 1, z: 1)))
        XCTAssertTrue(covers(mesh, top, Point(x: 7.5, z: 4)))

        // The hole is lined by four walls of two triangles each.
        XCTAssertEqual(mesh.submeshes.count, 4)
        XCTAssertEqual(mesh.submeshes[3].indexCount, 24)
    }

    func testBeveledFootprintWithHoleSlabKeepsHoleThroughShellPath() throws {
        let footprint = try Fixtures.footprint(beveledOuter, holes: [(id: "hole.shaft", corners: beveledHole)])
        let mesh = try shellSlabMesh(footprint, name: "slab.bevel", elevation: 1, thickness: 1)

        let expectedArea = Fixtures.expectedArea(footprint)
        Fixtures.assertClosedPrism(mesh, area: expectedArea, height: 1)
        let top = Fixtures.triangles(mesh, in: mesh.submeshes[0])
        XCTAssertEqual(top.count, 12)
        XCTAssertEqual(Fixtures.projectedArea(mesh, top), expectedArea, accuracy: 1e-9)
        XCTAssertFalse(covers(mesh, top, Point(x: 4, z: 4)), "the hole centre is not capped")
        XCTAssertTrue(covers(mesh, top, Point(x: 1, z: 1)))
    }

    // MARK: P02 concave notch

    func testConcaveNotchIsRetainedWithIndependentAreaAndOccupancy() throws {
        let footprint = try Fixtures.footprint(notchedOuter)
        let mesh = try Fixtures.extrude(footprint, heightMeters: 1)

        // The authored ring's own shoelace area, not the generator's simplified ring.
        let expectedArea = Fixtures.area(of: footprint.polygonCorners)
        XCTAssertEqual(expectedArea, 16 - 0x1p-41, accuracy: 1e-15)
        Fixtures.assertClosedPrism(mesh, area: expectedArea, height: 1)

        let top = Fixtures.triangles(mesh, in: mesh.submeshes[0])
        XCTAssertEqual(capVertices(top), Set(0..<6), "the notch corners stay on the cap boundary")
        XCTAssertEqual(Fixtures.projectedArea(mesh, top), expectedArea, accuracy: 1e-14)
        assertNotchUncapped(mesh, top, ring: footprint.polygonCorners)
    }

    func testConcaveNotchSlabKeepsNotchThroughShellPath() throws {
        let footprint = try Fixtures.footprint(notchedOuter)
        let mesh = try shellSlabMesh(footprint, name: "slab.notch", elevation: 1, thickness: 1)

        let expectedArea = Fixtures.area(of: footprint.polygonCorners)
        Fixtures.assertClosedPrism(mesh, area: expectedArea, height: 1)
        let top = Fixtures.triangles(mesh, in: mesh.submeshes[0])
        XCTAssertEqual(Fixtures.projectedArea(mesh, top), expectedArea, accuracy: 1e-14)
        assertNotchUncapped(mesh, top, ring: footprint.polygonCorners)
    }

    // MARK: P03 shallow nonzero triangle

    func testShallowTriangleExtrudesNonzeroCapAndPrismVolume() throws {
        let footprint = try Fixtures.footprint(shallowTriangle)
        let mesh = try Fixtures.extrude(footprint, heightMeters: 0.2)

        let expectedArea = Fixtures.area(of: shallowTriangle)
        XCTAssertEqual(expectedArea, 1e-7, accuracy: 1e-15)
        let top = Fixtures.triangles(mesh, in: mesh.submeshes[0])
        XCTAssertEqual(top.count, 1)
        XCTAssertEqual(Fixtures.projectedArea(mesh, top), expectedArea, accuracy: 1e-15)
        assertShallowPrism(mesh, area: expectedArea, height: 0.2)
    }

    func testShallowTriangleSlabKeepsNonzeroCapThroughShellPath() throws {
        let footprint = try Fixtures.footprint(shallowTriangle)
        let mesh = try shellSlabMesh(footprint, name: "slab.shallow", elevation: 0.2, thickness: 0.2)

        let expectedArea = Fixtures.area(of: shallowTriangle)
        assertShallowPrism(mesh, area: expectedArea, height: 0.2)
    }

    // MARK: Typed failures with no partial output

    func testTrueZeroAreaAndInvalidBeveledInputsFailWithTypedErrors() throws {
        assertRejects(
            try Fixtures.footprint([Point(x: 0, z: 0), Point(x: 20, z: 0), Point(x: 40, z: 0)]),
            .degenerateArea(path: "footprint.polygonCorners")
        )

        var duplicated = beveledOuter
        duplicated.insert(duplicated[1], at: 2)
        assertRejects(try Fixtures.footprint(duplicated), .duplicateVertex(path: "footprint.polygonCorners"))

        let outsideHole = Fixtures.rectangle(minX: 9, minZ: 9, maxX: 10, maxZ: 10)
        assertRejects(
            try Fixtures.footprint(beveledOuter, holes: [(id: "hole.far", corners: outsideHole)]),
            .holeOutsideContour(path: "footprint.holes[hole.far]")
        )

        let beveled = try Fixtures.footprint(beveledOuter)
        assertRejects(beveled, heightMeters: 0, .nonPositiveThickness(path: "heightMeters"))
        assertRejects(beveled, heightMeters: .nan, .nonFiniteValue(path: "heightMeters"))

        let flat = try Fixtures.footprint([Point(x: 0, z: 0), Point(x: 20, z: 0), Point(x: 40, z: 0)])
        let flatSlab = try slab(flat, name: "slab.flat", elevation: 1, thickness: 1)
        XCTAssertThrowsError(try RoomArchitecturalShellMeshes.slab(flatSlab)) { error in
            XCTAssertEqual(error as? RoomNeutralMeshError, .degenerateGeometry(name: "slab.flat"))
        }
    }

    // MARK: Footprint regions (exposed plenum and ACT shell paths)

    func testFootprintRegionTriangulatesEveryPreservedWitness() throws {
        let beveled = try Fixtures.footprint(beveledOuter, holes: [(id: "hole.shaft", corners: beveledHole)])
        let region = try RoomNeutralFootprintRegion.make(beveled, name: "region.bevel")
        XCTAssertEqual(region.triangles.count, 36)
        XCTAssertEqual(planArea(region.plan, region.triangles), Fixtures.expectedArea(beveled), accuracy: 1e-9)

        let notched = try Fixtures.footprint(notchedOuter)
        let notchRegion = try RoomNeutralFootprintRegion.make(notched, name: "region.notch")
        XCTAssertEqual(notchRegion.triangles.count, 12)
        XCTAssertEqual(
            planArea(notchRegion.plan, notchRegion.triangles),
            Fixtures.area(of: notched.polygonCorners),
            accuracy: 1e-14
        )
        for probe in [Point(x: 0x1p-20, z: 0x1p-22), Point(x: 1.5 * 0x1p-20, z: 0x1p-23)] {
            XCTAssertFalse(planCovers(notchRegion.plan, notchRegion.triangles, probe), "the notch is capped at \(probe)")
        }

        let shallow = try Fixtures.footprint(shallowTriangle)
        let shallowRegion = try RoomNeutralFootprintRegion.make(shallow, name: "region.shallow")
        XCTAssertEqual(shallowRegion.triangles.count, 3)
        XCTAssertEqual(planArea(shallowRegion.plan, shallowRegion.triangles), 1e-7, accuracy: 1e-15)
    }

    // MARK: Helpers

    private func slab(
        _ footprint: RoomArchitecturalFootprint,
        name: String,
        elevation: Double,
        thickness: Double
    ) throws -> RoomArchitecturalSlab {
        RoomArchitecturalSlab(
            id: try Fixtures.identifier(name),
            footprint: footprint,
            elevationMeters: elevation,
            thicknessMeters: thickness,
            materialID: try Fixtures.identifier("material.finish")
        )
    }

    /// The single closed component mesh that the public shell slab path returns.
    private func shellSlabMesh(
        _ footprint: RoomArchitecturalFootprint,
        name: String,
        elevation: Double,
        thickness: Double
    ) throws -> RoomNeutralMesh {
        let components = try RoomArchitecturalShellMeshes.slab(
            try slab(footprint, name: name, elevation: elevation, thickness: thickness)
        )
        XCTAssertEqual(components.count, 1)
        return try XCTUnwrap(components.first).mesh
    }

    private func assertRejects(
        _ footprint: RoomArchitecturalFootprint,
        heightMeters: Double = 1,
        _ expected: RoomNeutralPolygonError,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertThrowsError(
            try Fixtures.extrude(footprint, heightMeters: heightMeters),
            file: file,
            line: line
        ) { error in
            XCTAssertEqual(error as? RoomNeutralPolygonError, expected, file: file, line: line)
        }
    }

    private func assertNotchUncapped(
        _ mesh: RoomNeutralMesh,
        _ top: [(Int, Int, Int)],
        ring: [Point],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        // Probes inside the removed notch lie outside the authored ring, and no cap triangle may cover them.
        let probes = [Point(x: 0x1p-20, z: 0x1p-22), Point(x: 1.5 * 0x1p-20, z: 0x1p-23)]
        for probe in probes {
            XCTAssertFalse(Fixtures.contains(probe, in: ring), file: file, line: line)
            XCTAssertFalse(covers(mesh, top, probe), "the removed notch is capped at \(probe)", file: file, line: line)
        }
        // The sanity probe avoids the square's diagonal, which the triangulation may use as an edge.
        let body = Point(x: 2.3, z: 1.1)
        XCTAssertTrue(Fixtures.contains(body, in: ring), file: file, line: line)
        XCTAssertTrue(covers(mesh, top, body), file: file, line: line)
    }

    private func assertShallowPrism(
        _ mesh: RoomNeutralMesh,
        area: Double,
        height: Double,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        XCTAssertEqual(report.degenerateTriangleCount, 0, "no false degenerate triangle", file: file, line: line)
        XCTAssertEqual(report.boundaryEdgeCount, 0, file: file, line: line)
        XCTAssertEqual(report.nonManifoldEdgeCount, 0, file: file, line: line)
        XCTAssertTrue(report.isOutwardOriented, file: file, line: line)
        // The volume is checked to a relative 1e-3, because the closed-prism helper's absolute bound is too loose here.
        XCTAssertEqual(report.signedVolume, area * height, accuracy: 1e-3 * area * height, file: file, line: line)
    }

    /// Summed absolute area of a flat triangle list that indexes `plan`.
    private func planArea(_ plan: [Point], _ triangles: [Int]) -> Double {
        stride(from: 0, to: triangles.count, by: 3).reduce(0.0) { sum, first in
            let a = plan[triangles[first]]
            let b = plan[triangles[first + 1]]
            let c = plan[triangles[first + 2]]
            return sum + abs(side(a, b, c)) / 2
        }
    }

    /// True when `point` lies strictly inside one triangle of a flat list that indexes `plan`.
    private func planCovers(_ plan: [Point], _ triangles: [Int], _ point: Point) -> Bool {
        stride(from: 0, to: triangles.count, by: 3).contains { first in
            let a = plan[triangles[first]]
            let b = plan[triangles[first + 1]]
            let c = plan[triangles[first + 2]]
            let s0 = side(a, b, point)
            let s1 = side(b, c, point)
            let s2 = side(c, a, point)
            return (s0 > 0 && s1 > 0 && s2 > 0) || (s0 < 0 && s1 < 0 && s2 < 0)
        }
    }

    private func capVertices(_ triangles: [(Int, Int, Int)]) -> Set<Int> {
        Set(triangles.flatMap { [$0.0, $0.1, $0.2] })
    }

    private func plan(_ mesh: RoomNeutralMesh, _ index: Int) -> Point {
        Point(x: mesh.positions[index].x, z: mesh.positions[index].z)
    }

    /// Side of `point` relative to the directed line from `a` to `b`, from the plan cross product.
    private func side(_ a: Point, _ b: Point, _ point: Point) -> Double {
        (b.x - a.x) * (point.z - a.z) - (b.z - a.z) * (point.x - a.x)
    }

    /// True when `point` lies strictly inside one of `triangles`, whichever way the triangle winds in plan.
    private func covers(_ mesh: RoomNeutralMesh, _ triangles: [(Int, Int, Int)], _ point: Point) -> Bool {
        triangles.contains { triangle in
            let a = plan(mesh, triangle.0)
            let b = plan(mesh, triangle.1)
            let c = plan(mesh, triangle.2)
            let s0 = side(a, b, point)
            let s1 = side(b, c, point)
            let s2 = side(c, a, point)
            return (s0 > 0 && s1 > 0 && s2 > 0) || (s0 < 0 && s1 < 0 && s2 < 0)
        }
    }
}
