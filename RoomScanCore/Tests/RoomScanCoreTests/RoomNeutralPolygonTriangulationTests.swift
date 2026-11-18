import XCTest
@testable import RoomScanCore

/// VAL-MESH-006 and VAL-MESH-002: contours and holes triangulate without collapsing to bounding
/// boxes, and every extruded footprint is a closed, outward-wound prism.
final class RoomNeutralPolygonTriangulationTests: XCTestCase {
    typealias Point = RoomArchitecturalPlanPoint
    typealias Fixtures = NeutralPolygonFixtures

    private func capTriangles(_ mesh: RoomNeutralMesh) throws -> [(Int, Int, Int)] {
        let top = try XCTUnwrap(mesh.submeshes.first)
        return Fixtures.triangles(mesh, in: top)
    }

    func testRectangleContourExtrudesToClosedBox() throws {
        let footprint = try Fixtures.footprint(Fixtures.rectangle(minX: 0, minZ: 0, maxX: 2, maxZ: 3))
        let mesh = try Fixtures.extrude(footprint)
        XCTAssertEqual(mesh.triangleCount, 12)
        Fixtures.assertClosedPrism(mesh, area: 6, height: 2.5)
    }

    func testAngledParallelogramKeepsEveryContourCorner() throws {
        let corners = [Point(x: 0, z: 0), Point(x: 3, z: 0), Point(x: 4, z: 2), Point(x: 1, z: 2)]
        let mesh = try Fixtures.extrude(try Fixtures.footprint(corners))
        Fixtures.assertClosedPrism(mesh, area: 6, height: 2.5)
        let cap = try capTriangles(mesh)
        XCTAssertEqual(cap.count, 2)
        XCTAssertEqual(Fixtures.projectedArea(mesh, cap), 6, accuracy: 1e-12)
        XCTAssertEqual(Set(cap.flatMap { [$0.0, $0.1, $0.2] }).count, 4)
    }

    func testLShapedContourTriangulatesConcaveOutline() throws {
        let corners = [
            Point(x: 0, z: 0), Point(x: 2, z: 0), Point(x: 2, z: 1),
            Point(x: 1, z: 1), Point(x: 1, z: 2), Point(x: 0, z: 2)
        ]
        let mesh = try Fixtures.extrude(try Fixtures.footprint(corners))
        Fixtures.assertClosedPrism(mesh, area: 3, height: 2.5)
        let cap = try capTriangles(mesh)
        XCTAssertEqual(cap.count, 4)
        XCTAssertEqual(Fixtures.projectedArea(mesh, cap), 3, accuracy: 1e-12)
        XCTAssertEqual(Set(cap.flatMap { [$0.0, $0.1, $0.2] }).count, 6)
        for triangle in cap {
            XCTAssertTrue(Fixtures.contains(Fixtures.centroid(mesh, triangle), in: corners))
        }
    }

    func testSquareHoleIsCutOutOfBothCapsAndLinesTheReveal() throws {
        let outer = Fixtures.rectangle(minX: 0, minZ: 0, maxX: 4, maxZ: 4)
        let hole = Fixtures.rectangle(minX: 1, minZ: 1, maxX: 3, maxZ: 3)
        let footprint = try Fixtures.footprint(outer, holes: [(id: "hole.a", corners: hole)])
        let mesh = try Fixtures.extrude(footprint)
        Fixtures.assertClosedPrism(mesh, area: 12, height: 2.5)
        // Eight plan corners with one hole give 8 + 2 - 2 = 8 cap triangles, and 8 triangles per wall ring.
        let cap = try capTriangles(mesh)
        XCTAssertEqual(cap.count, 8)
        XCTAssertEqual(Fixtures.projectedArea(mesh, cap), 12, accuracy: 1e-12)
        for triangle in cap {
            let center = Fixtures.centroid(mesh, triangle)
            XCTAssertTrue(Fixtures.contains(center, in: outer))
            XCTAssertFalse(Fixtures.contains(center, in: hole))
        }
        XCTAssertEqual(mesh.triangleCount, 32)
    }

    func testHoleBehindConcaveNotchBridgesWithoutCrossingWalls() throws {
        let outer = [
            Point(x: 0, z: 0), Point(x: 6, z: 0), Point(x: 6, z: 4), Point(x: 4, z: 4),
            Point(x: 4, z: 1), Point(x: 2, z: 1), Point(x: 2, z: 4), Point(x: 0, z: 4)
        ]
        let hole = Fixtures.rectangle(minX: 0.5, minZ: 1.5, maxX: 1.5, maxZ: 2.5)
        let footprint = try Fixtures.footprint(outer, holes: [(id: "hole.a", corners: hole)])
        let mesh = try Fixtures.extrude(footprint)
        Fixtures.assertClosedPrism(mesh, area: 17, height: 2.5)
        let cap = try capTriangles(mesh)
        XCTAssertEqual(cap.count, 12)
        XCTAssertEqual(Fixtures.projectedArea(mesh, cap), 17, accuracy: 1e-12)
        for triangle in cap {
            let center = Fixtures.centroid(mesh, triangle)
            XCTAssertTrue(Fixtures.contains(center, in: outer))
            XCTAssertFalse(Fixtures.contains(center, in: hole))
        }
    }

    func testSeveralHolesIncludingRotatedAndTriangularVoidsTriangulateExactly() throws {
        let outer = Fixtures.rectangle(minX: 0, minZ: 0, maxX: 10, maxZ: 6)
        let square = Fixtures.rectangle(minX: 1, minZ: 1, maxX: 2, maxZ: 2)
        let triangularHole = [Point(x: 4, z: 1), Point(x: 5, z: 1), Point(x: 4.5, z: 2)]
        // A square with circumradius 0.8 has area 2 * 0.8^2 = 1.28.
        let rotated = (0..<4).map { index -> Point in
            let angle = (30.0 + 90.0 * Double(index)) * Double.pi / 180
            return Point(x: 7 + 0.8 * cos(angle), z: 3 + 0.8 * sin(angle))
        }
        let footprint = try Fixtures.footprint(outer, holes: [
            (id: "hole.a", corners: square),
            (id: "hole.b", corners: triangularHole),
            (id: "hole.c", corners: rotated)
        ])
        let mesh = try Fixtures.extrude(footprint)
        let area = Fixtures.expectedArea(footprint)
        XCTAssertEqual(area, 57.22, accuracy: 1e-12)
        Fixtures.assertClosedPrism(mesh, area: area, height: 2.5)
        // Fifteen plan corners and three holes give 15 + 6 - 2 = 19 cap triangles.
        let cap = try capTriangles(mesh)
        XCTAssertEqual(cap.count, 19)
        XCTAssertEqual(Fixtures.projectedArea(mesh, cap), area, accuracy: 1e-9)
        for triangle in cap {
            let center = Fixtures.centroid(mesh, triangle)
            XCTAssertTrue(Fixtures.contains(center, in: outer))
            XCTAssertFalse(Fixtures.contains(center, in: square))
            XCTAssertFalse(Fixtures.contains(center, in: triangularHole))
            XCTAssertFalse(Fixtures.contains(center, in: rotated))
        }
    }

    func testHoleOneHundredNanometersFromWallTriangulates() throws {
        let outer = Fixtures.rectangle(minX: 0, minZ: 0, maxX: 2, maxZ: 2)
        let hole = Fixtures.rectangle(minX: 1e-7, minZ: 0.5, maxX: 1, maxZ: 1.5)
        let footprint = try Fixtures.footprint(outer, holes: [(id: "hole.a", corners: hole)])
        let mesh = try Fixtures.extrude(footprint)
        Fixtures.assertClosedPrism(mesh, area: Fixtures.expectedArea(footprint), height: 2.5)
        XCTAssertEqual(try capTriangles(mesh).count, 8)
    }

    func testNearlyStraightReflexVertexTriangulates() throws {
        // (1, 1e-7) bends the base edge inward by 1e-7 m, a reflex corner that barely shows.
        let corners = [
            Point(x: 0, z: 0), Point(x: 1, z: 1e-7), Point(x: 2, z: 0),
            Point(x: 2, z: 2), Point(x: 0, z: 2)
        ]
        let footprint = try Fixtures.footprint(corners)
        let mesh = try Fixtures.extrude(footprint)
        Fixtures.assertClosedPrism(mesh, area: Fixtures.expectedArea(footprint), height: 2.5)
        XCTAssertEqual(try capTriangles(mesh).count, 3)
    }

    /// Two holes whose corners sit on nearly one line. Rounding must not let a flat triangle pass as
    /// an ear, so the cap keeps every corner and covers the footprint exactly.
    func testRoundedCollinearHoleCornersTriangulateExactly() throws {
        let outer = Fixtures.rectangle(minX: 0, minZ: 0, maxX: 7, maxZ: 6)
        let holes: [(id: String, corners: [Point])] = [
            (id: "hole.a", corners: [Point(x: 1.0, z: 1.3), Point(x: 1.3, z: 0.75), Point(x: 0.7, z: 0.7)]),
            (id: "hole.b", corners: [Point(x: 1.7, z: 2.7), Point(x: 2.0, z: 3.3), Point(x: 2.3, z: 2.75)]),
            (id: "hole.c", corners: [Point(x: 3.3, z: 4.75), Point(x: 2.7, z: 4.7), Point(x: 3.0, z: 5.3)])
        ]
        let footprint = try Fixtures.footprint(outer, holes: holes)
        let mesh = try Fixtures.extrude(footprint)
        let area = Fixtures.expectedArea(footprint)
        Fixtures.assertClosedPrism(mesh, area: area, height: 2.5)
        // Four contour corners and three triangular holes give 4 + 9 + 6 - 2 = 17 cap triangles.
        let cap = try capTriangles(mesh)
        XCTAssertEqual(cap.count, 17)
        XCTAssertEqual(Fixtures.projectedArea(mesh, cap), area, accuracy: 1e-9)
        for triangle in cap {
            let center = Fixtures.centroid(mesh, triangle)
            XCTAssertTrue(Fixtures.contains(center, in: outer))
            for hole in holes {
                XCTAssertFalse(Fixtures.contains(center, in: hole.corners))
            }
        }
    }

    /// Five holes whose bottom corners share one line within rounding, plus a rotated square. Each
    /// hole corner must appear in the cap, and no triangle may cover a hole.
    func testAlignedHoleCornersAcrossSeveralHolesTriangulateExactly() throws {
        let outer = Fixtures.rectangle(minX: 0, minZ: 0, maxX: 11, maxZ: 5)
        let holes: [(id: String, corners: [Point])] = [
            (id: "hole.a", corners: [Point(x: 1.7, z: 3.7), Point(x: 2.0, z: 4.3), Point(x: 2.3, z: 3.75)]),
            (id: "hole.b", corners: [Point(x: 3.0, z: 3.3), Point(x: 3.3, z: 2.75), Point(x: 2.7, z: 2.7)]),
            (id: "hole.c", corners: [Point(x: 4.3, z: 2.75), Point(x: 3.7, z: 2.7), Point(x: 4.0, z: 3.3)]),
            (id: "hole.d", corners: [Point(x: 5.0, z: 3.3), Point(x: 5.3, z: 2.75), Point(x: 4.7, z: 2.7)]),
            (id: "hole.e", corners: [
                Point(x: 5.129, z: 3.729), Point(x: 4.729, z: 3.871),
                Point(x: 4.871, z: 4.271), Point(x: 5.271, z: 4.129)
            ])
        ]
        let footprint = try Fixtures.footprint(outer, holes: holes)
        let mesh = try Fixtures.extrude(footprint)
        let area = Fixtures.expectedArea(footprint)
        Fixtures.assertClosedPrism(mesh, area: area, height: 2.5)
        // Four contour corners and 16 hole corners give 20 + 2 * 5 - 2 = 28 cap triangles.
        let cap = try capTriangles(mesh)
        XCTAssertEqual(cap.count, 28)
        XCTAssertEqual(Set(cap.flatMap { [$0.0, $0.1, $0.2] }).count, 20)
        XCTAssertEqual(Fixtures.projectedArea(mesh, cap), area, accuracy: 1e-9)
        for triangle in cap {
            let center = Fixtures.centroid(mesh, triangle)
            XCTAssertTrue(Fixtures.contains(center, in: outer))
            for hole in holes {
                XCTAssertFalse(Fixtures.contains(center, in: hole.corners))
            }
        }
    }

    /// Seeded star contours with up to five star holes on a grid. Holes never touch, and each
    /// triangle must lie inside the contour and outside every hole.
    func testSeededStarContoursWithHolesTriangulateExactly() throws {
        let letters = ["a", "b", "c", "d", "e"]
        for seed in 1...40 {
            var random = NeutralPolygonRandom(seed: UInt64(seed))
            let outerCount = random.count(5, 24)
            let outer = Fixtures.star(
                center: Point(x: 0, z: 0),
                vertexCount: outerCount,
                radius: 9...10,
                random: &random
            )
            var slots = Array(0..<25)
            var holes: [(id: String, corners: [Point])] = []
            let holeCount = random.count(0, 5)
            for index in 0..<holeCount {
                let slot = slots.remove(at: random.count(0, slots.count - 1))
                let center = Point(x: Double(slot % 5) * 1.5 - 3, z: Double(slot / 5) * 1.5 - 3)
                let sides = random.count(3, 9)
                let corners = Fixtures.star(center: center, vertexCount: sides, radius: 0.2...0.45, random: &random)
                holes.append((id: "hole.\(letters[index])", corners: corners))
            }

            let footprint = try Fixtures.footprint(outer, holes: holes)
            let mesh = try Fixtures.extrude(footprint)
            let area = Fixtures.expectedArea(footprint)
            Fixtures.assertClosedPrism(mesh, area: area, height: 2.5)
            let cap = try capTriangles(mesh)
            let planCount = outer.count + holes.reduce(0) { $0 + $1.corners.count }
            XCTAssertEqual(cap.count, planCount + 2 * holes.count - 2, "seed \(seed)")
            XCTAssertEqual(Fixtures.projectedArea(mesh, cap), area, accuracy: 1e-9, "seed \(seed)")
            for triangle in cap {
                let center = Fixtures.centroid(mesh, triangle)
                XCTAssertTrue(Fixtures.contains(center, in: outer), "seed \(seed)")
                for hole in holes {
                    XCTAssertFalse(Fixtures.contains(center, in: hole.corners), "seed \(seed)")
                }
            }
        }
    }
}
