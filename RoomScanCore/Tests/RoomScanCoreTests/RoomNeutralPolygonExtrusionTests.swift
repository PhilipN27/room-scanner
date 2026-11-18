import XCTest
@testable import RoomScanCore

/// Normals, tangent frames, UV0, submeshes, determinism, and mutation controls for extruded polygons
/// (VAL-MESH-001, VAL-MESH-002, and VAL-MESH-003).
final class RoomNeutralPolygonExtrusionTests: XCTestCase {
    typealias Point = RoomArchitecturalPlanPoint
    typealias Fixtures = NeutralPolygonFixtures

    /// Angled-free L contour with one floor void. Submeshes: top 30, bottom 30, walls 36, reveal 24 indices.
    private func lShapeWithHole() throws -> RoomArchitecturalFootprint {
        try Fixtures.footprint(
            [
                Point(x: 0, z: 0), Point(x: 2, z: 0), Point(x: 2, z: 1),
                Point(x: 1, z: 1), Point(x: 1, z: 2), Point(x: 0, z: 2)
            ],
            holes: [(id: "hole.a", corners: Fixtures.rectangle(minX: 0.25, minZ: 0.25, maxX: 0.5, maxZ: 0.5))]
        )
    }

    /// Rebuilds the mesh without its first top-cap triangle, keeping submesh ranges consistent.
    private func droppingFirstCapTriangle(_ mesh: RoomNeutralMesh) throws -> RoomNeutralMesh {
        var indices = mesh.indices
        indices.removeSubrange(0..<3)
        let submeshes = mesh.submeshes.enumerated().map { offset, submesh in
            RoomNeutralSubmesh(
                materialSlot: submesh.materialSlot,
                indexStart: offset == 0 ? 0 : submesh.indexStart - 3,
                indexCount: offset == 0 ? submesh.indexCount - 3 : submesh.indexCount
            )
        }
        return try RoomNeutralMesh(
            name: mesh.name,
            positions: mesh.positions,
            normals: mesh.normals,
            tangents: mesh.tangents,
            uv0: mesh.uv0,
            indices: indices,
            submeshes: submeshes
        )
    }

    /// Rebuilds the mesh with the first wall triangle wound the other way.
    private func flippingFirstWallTriangle(_ mesh: RoomNeutralMesh) throws -> RoomNeutralMesh {
        var indices = mesh.indices
        let wallStart = mesh.submeshes[2].indexStart
        indices.swapAt(wallStart + 1, wallStart + 2)
        return try RoomNeutralMesh(
            name: mesh.name,
            positions: mesh.positions,
            normals: mesh.normals,
            tangents: mesh.tangents,
            uv0: mesh.uv0,
            indices: indices,
            submeshes: mesh.submeshes
        )
    }

    func testCapsAndWallsHaveSharpNormalsThatMatchEveryFace() throws {
        let mesh = try Fixtures.extrude(try lShapeWithHole())
        XCTAssertEqual(mesh.submeshes.count, 4)
        for (group, submesh) in mesh.submeshes.enumerated() {
            // Top caps face +Y, bottom caps -Y, and walls and reveals are vertical.
            let expectedY: Double = group == 0 ? 1 : (group == 1 ? -1 : 0)
            for triangle in Fixtures.triangles(mesh, in: submesh) {
                let face = Fixtures.faceNormal(mesh, triangle)
                XCTAssertEqual(face.y, expectedY, accuracy: 1e-9, "submesh \(group)")
                for vertex in [triangle.0, triangle.1, triangle.2] {
                    let normal = mesh.normals[vertex]
                    XCTAssertEqual(Fixtures.length(normal), 1, accuracy: 1e-12)
                    XCTAssertEqual(Fixtures.dot(normal, face), 1, accuracy: 1e-9, "submesh \(group)")
                }
            }
        }
    }

    func testTangentFramesAreOrthonormalWithUnitHandedness() throws {
        let mesh = try Fixtures.extrude(try lShapeWithHole())
        for index in mesh.positions.indices {
            let tangent = mesh.tangents[index]
            let direction = SIMD3(tangent.x, tangent.y, tangent.z)
            XCTAssertEqual(Fixtures.length(direction), 1, accuracy: 1e-12)
            XCTAssertEqual(Fixtures.dot(direction, mesh.normals[index]), 0, accuracy: 1e-12)
            XCTAssertTrue(tangent.w == 1 || tangent.w == -1)
        }
    }

    /// The UV gradient of every triangle must follow the tangent, and its bitangent must follow
    /// cross(normal, tangent) times handedness. Both are measured from the triangle, not the stored frame.
    func testUVGradientsFollowTangentAndBitangentOnEveryTriangle() throws {
        let mesh = try Fixtures.extrude(try lShapeWithHole())
        for triangle in Fixtures.allTriangles(mesh) {
            let p0 = mesh.positions[triangle.0]
            let p1 = mesh.positions[triangle.1]
            let p2 = mesh.positions[triangle.2]
            let uv0 = mesh.uv0[triangle.0]
            let uv1 = mesh.uv0[triangle.1]
            let uv2 = mesh.uv0[triangle.2]
            let e1 = p1 - p0
            let e2 = p2 - p0
            let d1 = uv1 - uv0
            let d2 = uv2 - uv0
            let determinant = d1.x * d2.y - d2.x * d1.y
            XCTAssertNotEqual(determinant, 0)
            let e1ScaledU: SIMD3<Double> = e1 * d2.y
            let e2ScaledU: SIMD3<Double> = e2 * d1.y
            let e2ScaledV: SIMD3<Double> = e2 * d1.x
            let e1ScaledV: SIMD3<Double> = e1 * d2.x
            let dPdU: SIMD3<Double> = (e1ScaledU - e2ScaledU) / determinant
            let dPdV: SIMD3<Double> = (e2ScaledV - e1ScaledV) / determinant

            let tangent = mesh.tangents[triangle.0]
            let direction = SIMD3(tangent.x, tangent.y, tangent.z)
            let bitangent = Fixtures.cross(mesh.normals[triangle.0], direction) * tangent.w
            XCTAssertGreaterThan(Fixtures.dot(Fixtures.unit(dPdU), direction), 1 - 1e-9)
            XCTAssertGreaterThan(Fixtures.dot(Fixtures.unit(dPdV), Fixtures.unit(bitangent)), 1 - 1e-9)
        }
    }

    /// UV0 is in meters: every triangle edge keeps its world length in UV space.
    func testUVEdgeLengthsEqualWorldMetersOnEveryFace() throws {
        let mesh = try Fixtures.extrude(try lShapeWithHole())
        for triangle in Fixtures.allTriangles(mesh) {
            let corners = [triangle.0, triangle.1, triangle.2]
            for (i, j) in [(0, 1), (1, 2), (2, 0)] {
                let world = Fixtures.length(mesh.positions[corners[i]] - mesh.positions[corners[j]])
                let delta = mesh.uv0[corners[i]] - mesh.uv0[corners[j]]
                XCTAssertEqual(Fixtures.length2(delta), world, accuracy: 1e-9)
            }
        }
    }

    func testCapAndWallUVSpansMatchDeclaredDimensions() throws {
        let footprint = try Fixtures.footprint(Fixtures.rectangle(minX: 0, minZ: 0, maxX: 2, maxZ: 3))
        let mesh = try Fixtures.extrude(footprint, heightMeters: 2.5)
        let topUVs: [SIMD2<Double>] = uvs(of: mesh, submesh: mesh.submeshes[0])
        let wallUVs: [SIMD2<Double>] = uvs(of: mesh, submesh: mesh.submeshes[2])
        XCTAssertEqual(span(topUVs.map { $0.x }), 2, accuracy: 1e-12)
        XCTAssertEqual(span(topUVs.map { $0.y }), 3, accuracy: 1e-12)
        XCTAssertEqual(span(wallUVs.map { $0.y }), 2.5, accuracy: 1e-12)
    }

    /// Distinct UV values used by the triangles of one submesh.
    private func uvs(of mesh: RoomNeutralMesh, submesh: RoomNeutralSubmesh) -> [SIMD2<Double>] {
        var used = Set<Int>()
        for triangle in Fixtures.triangles(mesh, in: submesh) {
            used.insert(triangle.0)
            used.insert(triangle.1)
            used.insert(triangle.2)
        }
        return used.sorted().map { mesh.uv0[$0] }
    }

    private func span(_ values: [Double]) -> Double {
        (values.max() ?? 0) - (values.min() ?? 0)
    }

    func testSubmeshesAreStableAndCoverEveryIndex() throws {
        let slots = RoomNeutralPolygonMaterialSlots(top: 10, bottom: 11, wall: 12, reveal: 13)
        let mesh = try Fixtures.extrude(try lShapeWithHole(), slots: slots)
        XCTAssertEqual(mesh.submeshes.map(\.materialSlot), [10, 11, 12, 13])
        // Ten plan corners with one hole give 10 + 2 - 2 = 10 cap triangles, and each wall edge gives two.
        XCTAssertEqual(mesh.submeshes.map(\.indexCount), [30, 30, 36, 24])
        var expectedStart = 0
        for submesh in mesh.submeshes {
            XCTAssertEqual(submesh.indexStart, expectedStart)
            expectedStart += submesh.indexCount
        }
        XCTAssertEqual(expectedStart, mesh.indices.count)
        XCTAssertTrue(mesh.indices.allSatisfy { Int($0) < mesh.positions.count })
    }

    func testSolidWithoutHolesOmitsRevealSubmesh() throws {
        let footprint = try Fixtures.footprint(Fixtures.rectangle(minX: 0, minZ: 0, maxX: 2, maxZ: 3))
        let mesh = try Fixtures.extrude(footprint)
        XCTAssertEqual(mesh.submeshes.map(\.indexCount), [6, 6, 24])
        XCTAssertEqual(mesh.submeshes.map(\.materialSlot), [0, 0, 0])
    }

    func testMaterialSlotChangeLeavesGeometryAndUVScaleUnchanged() throws {
        let footprint = try lShapeWithHole()
        let base = try Fixtures.extrude(footprint)
        let remapped = try Fixtures.extrude(
            footprint,
            slots: RoomNeutralPolygonMaterialSlots(top: 7, bottom: 8, wall: 9, reveal: 6)
        )
        XCTAssertEqual(remapped.positions, base.positions)
        XCTAssertEqual(remapped.normals, base.normals)
        XCTAssertEqual(remapped.tangents, base.tangents)
        XCTAssertEqual(remapped.uv0, base.uv0)
        XCTAssertEqual(remapped.indices, base.indices)
        XCTAssertEqual(remapped.submeshes.map(\.materialSlot), [7, 8, 9, 6])
        XCTAssertEqual(remapped.submeshes.map(\.indexStart), base.submeshes.map(\.indexStart))
    }

    func testRepeatedExtrusionProducesIdenticalBuffersAndDigest() throws {
        let footprint = try lShapeWithHole()
        let first = try Fixtures.extrude(footprint)
        let second = try Fixtures.extrude(footprint)
        XCTAssertEqual(first.digest, second.digest)
        XCTAssertEqual(first.positions, second.positions)
        XCTAssertEqual(first.indices, second.indices)
        XCTAssertEqual(first.submeshes, second.submeshes)
    }

    func testShuffledHoleDeclarationOrderProducesIdenticalDigest() throws {
        let holeA = RoomArchitecturalFootprintHole(
            id: try Fixtures.identifier("hole.a"),
            kind: .void,
            polygonCorners: Fixtures.rectangle(minX: 0.25, minZ: 0.25, maxX: 0.5, maxZ: 0.5)
        )
        let holeB = RoomArchitecturalFootprintHole(
            id: try Fixtures.identifier("hole.b"),
            kind: .obstruction,
            polygonCorners: Fixtures.rectangle(minX: 1.25, minZ: 0.25, maxX: 1.5, maxZ: 0.5)
        )
        let outer = Fixtures.rectangle(minX: 0, minZ: 0, maxX: 2, maxZ: 2)
        let forward = try Fixtures.extrude(RoomArchitecturalFootprint(polygonCorners: outer, holes: [holeA, holeB]))
        let reversed = try Fixtures.extrude(RoomArchitecturalFootprint(polygonCorners: outer, holes: [holeB, holeA]))
        XCTAssertEqual(forward.digest, reversed.digest)
    }

    func testBottomElevationOffsetsEveryVertexAndKeepsHeight() throws {
        let footprint = try Fixtures.footprint(Fixtures.rectangle(minX: 0, minZ: 0, maxX: 2, maxZ: 3))
        let mesh = try Fixtures.extrude(footprint, bottomElevationMeters: 1.2, heightMeters: 2.5)
        let heights: [Double] = mesh.positions.map { $0.y }
        XCTAssertEqual(heights.min() ?? 0, 1.2, accuracy: 1e-12)
        XCTAssertEqual(heights.max() ?? 0, 3.7, accuracy: 1e-12)
        Fixtures.assertClosedPrism(mesh, area: 6, height: 2.5)
    }

    func testDroppedCapTriangleOpensTheSolidAndFlippedWallBreaksWinding() throws {
        let mesh = try Fixtures.extrude(try lShapeWithHole())
        XCTAssertTrue(RoomNeutralMeshValidator.closedSolidReport(mesh).isClosedManifold)
        let missing = RoomNeutralMeshValidator.closedSolidReport(try droppingFirstCapTriangle(mesh))
        XCTAssertGreaterThan(missing.boundaryEdgeCount, 0)
        XCTAssertFalse(missing.isClosedManifold)
        let flipped = RoomNeutralMeshValidator.closedSolidReport(try flippingFirstWallTriangle(mesh))
        XCTAssertFalse(flipped.isOutwardOriented)
    }
}
