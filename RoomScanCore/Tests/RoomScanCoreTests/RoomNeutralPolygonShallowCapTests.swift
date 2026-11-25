import XCTest
@testable import RoomScanCore

/// Round-7 M2-B01 witnesses. Two scene-valid shallow triangles must extrude, slab, generate, and triangulate with
/// exact caps in every cyclic order. Every expected area and volume comes from `DyadicOracle` over the stored
/// corner doubles, never from the generator, its triangulation, or its rounded checks.
final class RoomNeutralPolygonShallowCapTests: XCTestCase {
    typealias Point = RoomArchitecturalPlanPoint
    typealias Fixtures = NeutralPolygonFixtures
    typealias SceneFixtures = RoomArchitecturalSceneFixtures
    typealias Dyadic = DyadicOracle

    /// One authored triangle, its prism height in meters, and a label for failure messages.
    private struct Witness {
        let name: String
        let corners: [Point]
        let height: Double
    }

    /// h = 8192 m and d = 2^-40 m. The middle corner sits 3d below the line from the origin to the far corner.
    /// Its exact doubled area is 6hd = 3 * 2^-26 m^2.
    private let triangleWitness = Witness(
        name: "h8192",
        corners: [Point(x: 0, z: 0), Point(x: 8192, z: 8192 - 3 * 0x1p-40), Point(x: 16384, z: 16384)],
        height: 1
    )

    /// The far corner is raised 2^-36 m at 48000 m. Its exact doubled area is 24000 * 2^-36 = 375 * 2^-30 m^2.
    private let farFieldWitness = Witness(
        name: "farfield",
        corners: [Point(x: 0, z: 0), Point(x: 24000, z: 24000), Point(x: 48000, z: 48000 + 0x1p-36)],
        height: 0.25
    )

    private var witnesses: [Witness] {
        [triangleWitness, farFieldWitness]
    }

    /// All six orderings of three corners: the three rotations, each in both windings.
    private func cyclicOrders(_ corners: [Point]) -> [[Point]] {
        let a = corners[0]
        let b = corners[1]
        let c = corners[2]
        return [[a, b, c], [b, c, a], [c, a, b], [a, c, b], [c, b, a], [b, a, c]]
    }

    // MARK: Oracle

    func testDyadicOracleReproducesTheWitnessAreasExactly() {
        XCTAssertEqual(Dyadic.doubledArea(triangleWitness.corners), Dyadic(0x1.8p-25))
        XCTAssertEqual(Dyadic.doubledArea(farFieldWitness.corners), Dyadic(0x1.77p-22))
        for witness in witnesses {
            let reversed = Array(witness.corners.reversed())
            XCTAssertEqual(Dyadic.doubledArea(reversed).magnitude, Dyadic.doubledArea(witness.corners).magnitude)
        }
        // An offset of 2^-80 m that a double sum cannot hold survives in the oracle.
        XCTAssertNotEqual(Dyadic(1) + Dyadic(0x1p-80), Dyadic(1))
    }

    // MARK: Public paths in every cyclic order

    func testShallowWitnessesExtrudeExactClosedSolidInEveryCyclicOrder() throws {
        for witness in witnesses {
            for (index, corners) in cyclicOrders(witness.corners).enumerated() {
                let footprint = try Fixtures.footprint(corners)
                let mesh = try Fixtures.extrude(footprint, name: "polygon.\(witness.name)", heightMeters: witness.height)
                assertExactShallowSolid(mesh, corners: corners, height: witness.height, label: "extrusion \(witness.name) order \(index)")
            }
        }
    }

    func testShallowWitnessesSlabThroughShellPathInEveryCyclicOrder() throws {
        for witness in witnesses {
            for (index, corners) in cyclicOrders(witness.corners).enumerated() {
                let shellSlab = try slab(corners, name: "slab.\(witness.name).\(index)", height: witness.height, material: "material.finish")
                let components = try RoomArchitecturalShellMeshes.slab(shellSlab)
                XCTAssertEqual(components.count, 1, "\(witness.name) order \(index)")
                let mesh = try XCTUnwrap(components.first).mesh
                assertExactShallowSolid(mesh, corners: corners, height: witness.height, label: "slab \(witness.name) order \(index)")
            }
        }
    }

    func testShallowWitnessesGenerateExactSceneSolidInEveryCyclicOrder() throws {
        for witness in witnesses {
            for (index, corners) in cyclicOrders(witness.corners).enumerated() {
                let scene = try SceneFixtures.makeScene(slabs: [
                    try slab(corners, name: "slab.scene.\(index)", height: witness.height, material: SceneFixtures.finishMaterial)
                ])
                let slabs = try RoomNeutralSceneGenerator.generate(scene).meshes.filter { $0.kind == .shell(.slab) }
                XCTAssertEqual(slabs.count, 1, "\(witness.name) order \(index)")
                let mesh = try XCTUnwrap(slabs.first).mesh
                assertExactShallowSolid(mesh, corners: corners, height: witness.height, label: "scene \(witness.name) order \(index)")
            }
        }
    }

    func testShallowWitnessesTriangulateExactFootprintRegionInEveryCyclicOrder() throws {
        for witness in witnesses {
            for (index, corners) in cyclicOrders(witness.corners).enumerated() {
                let region = try RoomNeutralFootprintRegion.make(try Fixtures.footprint(corners), name: "region.\(witness.name)")
                XCTAssertEqual(region.triangles.count, 3, "\(witness.name) order \(index)")
                var covered = Dyadic(0)
                for t in stride(from: 0, to: region.triangles.count, by: 3) {
                    let triangle = [
                        region.plan[region.triangles[t]],
                        region.plan[region.triangles[t + 1]],
                        region.plan[region.triangles[t + 2]]
                    ]
                    covered = covered + Dyadic.doubledArea(triangle)
                }
                XCTAssertEqual(covered, Dyadic.doubledArea(corners).magnitude, "\(witness.name) order \(index)")
            }
        }
    }

    // MARK: Negative control

    func testGenuinelyInvalidRingStillFailsWithTypedSelfIntersection() throws {
        // The edge (0,0)-(2,2) crosses the edge (2,0)-(0.5,1) at (0.8,0.8), so the ring is not simple.
        let bowTie = [Point(x: 0, z: 0), Point(x: 2, z: 2), Point(x: 2, z: 0), Point(x: 0.5, z: 1)]
        XCTAssertThrowsError(try Fixtures.extrude(try Fixtures.footprint(bowTie))) { error in
            guard case .selfIntersection? = error as? RoomNeutralPolygonError else {
                return XCTFail("expected a typed self-intersection, got \(error)")
            }
        }
    }

    // MARK: Helpers

    private func slab(
        _ corners: [Point],
        name: String,
        height: Double,
        material: String
    ) throws -> RoomArchitecturalSlab {
        RoomArchitecturalSlab(
            id: try Fixtures.identifier(name),
            footprint: RoomArchitecturalFootprint(polygonCorners: corners),
            elevationMeters: 0,
            thicknessMeters: height,
            materialID: try Fixtures.identifier(material)
        )
    }

    private func planPoint(_ mesh: RoomNeutralMesh, _ index: Int) -> Point {
        Point(x: mesh.positions[index].x, z: mesh.positions[index].z)
    }

    /// Checks one closed prism whose top cap is `corners` at `height`, with its bottom at zero. Cap area and
    /// volume are exact oracle values. The solid report supplies only topology and orientation.
    private func assertExactShallowSolid(
        _ mesh: RoomNeutralMesh,
        corners: [Point],
        height: Double,
        label: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        XCTAssertEqual(report.boundaryEdgeCount, 0, "\(label): open edges", file: file, line: line)
        XCTAssertEqual(report.nonManifoldEdgeCount, 0, "\(label): non-manifold edges", file: file, line: line)
        XCTAssertEqual(report.degenerateTriangleCount, 0, "\(label): degenerate triangles", file: file, line: line)
        XCTAssertTrue(report.isOutwardOriented, "\(label): inward or inconsistent winding", file: file, line: line)

        let elevations = mesh.positions.map(\.y)
        guard let top = elevations.max(), let bottom = elevations.min() else {
            return XCTFail("\(label): mesh has no vertices", file: file, line: line)
        }
        let exactHeight = Dyadic(top) - Dyadic(bottom)
        XCTAssertEqual(exactHeight, Dyadic(height), "\(label): stored elevations differ from the height", file: file, line: line)

        let caps = Fixtures.allTriangles(mesh).filter { triangle in
            [triangle.0, triangle.1, triangle.2].allSatisfy { mesh.positions[$0].y == top }
        }
        XCTAssertEqual(caps.count, 1, "\(label): one cap triangle", file: file, line: line)
        var covered = Dyadic(0)
        var windings = Set<Bool>()
        for (a, b, c) in caps {
            let area = Dyadic.doubledArea([planPoint(mesh, a), planPoint(mesh, b), planPoint(mesh, c)])
            windings.insert(area.isNegative)
            covered = covered + area
        }
        XCTAssertEqual(windings.count, 1, "\(label): cap triangles disagree on winding", file: file, line: line)
        XCTAssertEqual(
            covered.magnitude,
            Dyadic.doubledArea(corners).magnitude,
            "\(label): cap does not cover the authored area exactly",
            file: file,
            line: line
        )

        // A prism's volume is its area times its height, so six times the volume is 3 * (doubled area) * height.
        var sixfold = Dyadic(0)
        for (a, b, c) in Fixtures.allTriangles(mesh) {
            sixfold = sixfold + Dyadic.sixfoldVolume(mesh.positions[a], mesh.positions[b], mesh.positions[c])
        }
        XCTAssertEqual(
            sixfold,
            Dyadic(3) * Dyadic.doubledArea(corners).magnitude * exactHeight,
            "\(label): solid volume is not exactly area times height",
            file: file,
            line: line
        )
    }
}
