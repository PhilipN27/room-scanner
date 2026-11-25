import XCTest
@testable import RoomScanCore

/// VAL-MESH-001/002: neutral meshes are deterministic, finite, and closed solids pass positional-weld checks.
final class RoomNeutralMeshTests: XCTestCase {
    func testAxisAlignedBoxIsClosedManifoldWithPositiveVolume() throws {
        let mesh = try RoomNeutralMeshBuilder.box(
            name: "box.test",
            materialSlot: 0,
            min: SIMD3<Double>(0, 0, 0),
            max: SIMD3<Double>(1, 2, 3)
        )
        XCTAssertEqual(mesh.indices.count % 3, 0)
        XCTAssertEqual(mesh.triangleCount, 12)
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        XCTAssertTrue(report.isClosedManifold)
        XCTAssertTrue(report.isOutwardOriented)
        XCTAssertEqual(report.signedVolume, 6.0, accuracy: 1e-12)
        XCTAssertEqual(report.boundaryEdgeCount, 0)
        XCTAssertEqual(report.nonManifoldEdgeCount, 0)
    }

    func testFlippingOneFaceBreaksOrientationControl() throws {
        var mesh = try RoomNeutralMeshBuilder.box(
            name: "box.flip",
            materialSlot: 0,
            min: SIMD3<Double>(0, 0, 0),
            max: SIMD3<Double>(1, 1, 1)
        )
        mesh.flipTriangle(at: 0)
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        XCTAssertFalse(report.isOutwardOriented)
    }

    func testRemovingOneFaceLeavesBoundaryEdges() throws {
        var mesh = try RoomNeutralMeshBuilder.box(
            name: "box.open",
            materialSlot: 0,
            min: SIMD3<Double>(0, 0, 0),
            max: SIMD3<Double>(1, 1, 1)
        )
        mesh.removeTriangle(at: 0)
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        XCTAssertFalse(report.isClosedManifold)
        XCTAssertGreaterThan(report.boundaryEdgeCount, 0)
    }

    func testDegenerateBoxFailsWithTypedError() {
        XCTAssertThrowsError(try RoomNeutralMeshBuilder.box(
            name: "box.flat",
            materialSlot: 0,
            min: SIMD3<Double>(0, 0, 0),
            max: SIMD3<Double>(1, 0, 1)
        )) { error in
            XCTAssertEqual(error as? RoomNeutralMeshError, .degenerateGeometry(name: "box.flat"))
        }
    }

    func testNonFiniteBoxFailsWithTypedError() {
        XCTAssertThrowsError(try RoomNeutralMeshBuilder.box(
            name: "box.nan",
            materialSlot: 0,
            min: SIMD3<Double>(0, 0, 0),
            max: SIMD3<Double>(.nan, 1, 1)
        )) { error in
            XCTAssertEqual(error as? RoomNeutralMeshError, .nonFiniteValue(name: "box.nan"))
        }
    }

    func testRepeatedBoxGenerationHasIdenticalDigest() throws {
        let a = try RoomNeutralMeshBuilder.box(name: "b", materialSlot: 1, min: SIMD3<Double>(0, 0, 0), max: SIMD3<Double>(2, 1, 1))
        let b = try RoomNeutralMeshBuilder.box(name: "b", materialSlot: 1, min: SIMD3<Double>(0, 0, 0), max: SIMD3<Double>(2, 1, 1))
        XCTAssertEqual(a.digest, b.digest)
        XCTAssertEqual(a.digest.count, 64)
    }

    /// Welding is exact bit identity. Negative zero is the same position as zero, so a copy written as -0 still welds. A copy
    /// moved by one ulp is a distinct position, however small the step, so its faces no longer close.
    func testWeldIdentityIsExactBitIdentityWithNegativeZeroFolded() throws {
        let box = try RoomNeutralMeshBuilder.box(
            name: "box.weld",
            materialSlot: 0,
            min: SIMD3<Double>(0, 0, 0),
            max: SIMD3<Double>(1, 1, 1)
        )
        XCTAssertTrue(RoomNeutralMeshValidator.closedSolidReport(box).isClosedManifold)

        var signedZero = box
        let zero = try XCTUnwrap(signedZero.positions.firstIndex { $0.x == 0 })
        signedZero.positions[zero].x = -0.0
        XCTAssertTrue(RoomNeutralMeshValidator.closedSolidReport(signedZero).isClosedManifold)

        var displaced = box
        let corner = try XCTUnwrap(displaced.positions.firstIndex { $0.x == 1 })
        displaced.positions[corner].x = (1.0).nextUp
        let report = RoomNeutralMeshValidator.closedSolidReport(displaced)
        XCTAssertFalse(report.isClosedManifold)
        XCTAssertGreaterThan(report.boundaryEdgeCount, 0)
    }

    // MARK: Welded islands are certified one at a time (VAL-MESH-002)

    /// Two disjoint outward islands are each closed and outward. Their analytic volumes add to 9 m³.
    func testDisjointOutwardIslandsEachPassAndSumTheirVolumes() throws {
        let mesh = try RoomNeutralIslandFixtures.combined("islands.outward", [
            try RoomNeutralIslandFixtures.box("island.large", min: SIMD3(0, 0, 0), max: SIMD3(2, 2, 2)),
            try RoomNeutralIslandFixtures.box("island.small", min: SIMD3(10, 0, 0), max: SIMD3(11, 1, 1))
        ])
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        XCTAssertTrue(report.isClosedManifold)
        XCTAssertTrue(report.isOutwardOriented)
        XCTAssertEqual(report.islandVolumes.count, 2)
        XCTAssertEqual(report.islandVolumes.first ?? .nan, 8, accuracy: 1e-9)
        XCTAssertEqual(report.islandVolumes.last ?? .nan, 1, accuracy: 1e-9)
        XCTAssertEqual(report.signedVolume, 9, accuracy: 1e-9)
    }

    /// The smaller island is reversed to -1 m³. The total is +7 m³, but the reversed island is inverted, so the mesh fails.
    func testReversedSmallerIslandCannotHideBehindLargerOutwardIsland() throws {
        let mesh = try RoomNeutralIslandFixtures.combined("islands.reversed", [
            try RoomNeutralIslandFixtures.box("island.large", min: SIMD3(0, 0, 0), max: SIMD3(2, 2, 2)),
            RoomNeutralIslandFixtures.inverted(try RoomNeutralIslandFixtures.box(
                "island.small", min: SIMD3(10, 0, 0), max: SIMD3(11, 1, 1)
            ))
        ])
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        XCTAssertTrue(report.isClosedManifold)
        XCTAssertFalse(report.isOutwardOriented)
        XCTAssertEqual(report.islandVolumes.first ?? .nan, 8, accuracy: 1e-9)
        XCTAssertEqual(report.islandVolumes.last ?? .nan, -1, accuracy: 1e-9)
    }

    /// A closed zero-volume island fails even when another island in the same mesh encloses positive volume.
    func testZeroVolumeIslandFailsEvenBesideAPositiveIsland() throws {
        let pillow = try RoomNeutralIslandFixtures.zeroVolumePillow("island.pillow", at: SIMD3(10, 0, 0))
        let alone = RoomNeutralMeshValidator.closedSolidReport(pillow)
        XCTAssertTrue(alone.isClosedManifold, "the pillow is a closed surface")
        XCTAssertEqual(alone.signedVolume, 0, accuracy: 1e-12)

        let mesh = try RoomNeutralIslandFixtures.combined("islands.zero", [
            try RoomNeutralIslandFixtures.box("island.large", min: SIMD3(0, 0, 0), max: SIMD3(2, 2, 2)),
            pillow
        ])
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        XCTAssertTrue(report.isClosedManifold)
        XCTAssertFalse(report.isOutwardOriented)
    }

    // MARK: Shells that touch at one welded vertex are certified separately (M2-B03, round 7)

    /// An outward 2 m cube and an inverted unit cube meet only at (2,2,2). They share no edge, so each is its own
    /// edge-connected shell, with +8 m³ and -1 m³. The inverted shell must fail even though the pair totals +7 m³.
    func testReversedShellTouchingOutwardShellAtOneVertexFailsOrientation() throws {
        let mesh = try RoomNeutralIslandFixtures.combined("shells.vertex.reversed", [
            try RoomNeutralIslandFixtures.box("shell.large", min: SIMD3(0, 0, 0), max: SIMD3(2, 2, 2)),
            RoomNeutralIslandFixtures.inverted(try RoomNeutralIslandFixtures.box(
                "shell.small", min: SIMD3(2, 2, 2), max: SIMD3(3, 3, 3)
            ))
        ])
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        XCTAssertTrue(report.isClosedManifold, "a shared vertex is not a shared edge")
        XCTAssertEqual(report.islandVolumes.count, 2, "each shell is certified as its own edge-connected island")
        XCTAssertEqual(report.islandVolumes.first ?? .nan, 8, accuracy: 1e-9)
        XCTAssertEqual(report.islandVolumes.last ?? .nan, -1, accuracy: 1e-9)
        XCTAssertFalse(report.isOutwardOriented)
    }

    /// The same mixed pair translated 32,768 m from the origin fails identically.
    func testReversedShellTouchingOutwardShellAtOneVertexFailsFarFromTheOrigin() throws {
        let offset = SIMD3<Double>(32_768, 0, 32_768)
        let mesh = try RoomNeutralIslandFixtures.combined("shells.vertex.far", [
            try RoomNeutralIslandFixtures.box("shell.large", min: offset, max: offset + SIMD3(2, 2, 2)),
            RoomNeutralIslandFixtures.inverted(try RoomNeutralIslandFixtures.box(
                "shell.small", min: offset + SIMD3(2, 2, 2), max: offset + SIMD3(3, 3, 3)
            ))
        ])
        XCTAssertFalse(RoomNeutralMeshValidator.closedSolidReport(mesh).isOutwardOriented)
    }

    /// Two outward shells that meet only at (2,2,2) both pass. The contact is not rejected, and the volumes add to 9 m³.
    func testOutwardShellsTouchingAtOneVertexEachPass() throws {
        let mesh = try RoomNeutralIslandFixtures.combined("shells.vertex.outward", [
            try RoomNeutralIslandFixtures.box("shell.large", min: SIMD3(0, 0, 0), max: SIMD3(2, 2, 2)),
            try RoomNeutralIslandFixtures.box("shell.small", min: SIMD3(2, 2, 2), max: SIMD3(3, 3, 3))
        ])
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        XCTAssertTrue(report.isClosedManifold)
        XCTAssertTrue(report.isOutwardOriented)
        XCTAssertEqual(report.signedVolume, 9, accuracy: 1e-9)
    }

    /// A unit box whose corners are not exact binary values, about 32,768 m from the origin, has exactly 1 m³ of volume.
    /// An origin-anchored triple product loses that answer to rounding at this distance.
    func testBoxWithInexactCornersFarFromTheOriginKeepsItsVolume() throws {
        let offset = SIMD3<Double>(32_768.1, 0.1, 32_768.1)
        let report = RoomNeutralMeshValidator.closedSolidReport(try RoomNeutralIslandFixtures.box(
            "box.far", min: offset, max: offset + SIMD3(1, 1, 1)
        ))
        XCTAssertTrue(report.isClosedManifold)
        XCTAssertTrue(report.isOutwardOriented)
        XCTAssertEqual(report.signedVolume, 1, accuracy: 1e-9)
    }

    /// The +8/-1 pair stays rejected when both islands sit 32,768 m from the origin.
    func testReversedIslandFarFromTheOriginStillFails() throws {
        let offset = SIMD3<Double>(32_768.1, 0.1, 32_768.1)
        let mesh = try RoomNeutralIslandFixtures.combined("islands.far.reversed", [
            try RoomNeutralIslandFixtures.box("island.large", min: offset, max: offset + SIMD3(2, 2, 2)),
            RoomNeutralIslandFixtures.inverted(try RoomNeutralIslandFixtures.box(
                "island.small", min: offset + SIMD3(10, 0, 0), max: offset + SIMD3(11, 1, 1)
            ))
        ])
        XCTAssertFalse(RoomNeutralMeshValidator.closedSolidReport(mesh).isOutwardOriented)
    }

    // MARK: Submesh ranges partition the index buffer exactly

    private func range(_ start: Int, _ count: Int) -> RoomNeutralSubmesh {
        RoomNeutralSubmesh(materialSlot: 0, indexStart: start, indexCount: count)
    }

    /// A closed unit box with 36 indices in 12 triangles, carrying the supplied submeshes.
    private func boxWithSubmeshes(_ submeshes: [RoomNeutralSubmesh]) throws -> RoomNeutralMesh {
        let box = try RoomNeutralMeshBuilder.box(
            name: "partition.box",
            materialSlot: 0,
            min: SIMD3(0, 0, 0),
            max: SIMD3(1, 1, 1)
        )
        return try RoomNeutralMesh(
            name: box.name,
            positions: box.positions,
            normals: box.normals,
            tangents: box.tangents,
            uv0: box.uv0,
            indices: box.indices,
            submeshes: submeshes
        )
    }

    private func assertPartitionRejects(
        _ submeshes: [RoomNeutralSubmesh],
        reason: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertThrowsError(try boxWithSubmeshes(submeshes), file: file, line: line) { error in
            XCTAssertEqual(
                error as? RoomNeutralMeshError,
                .invalidMesh(name: "partition.box", reason: reason),
                file: file,
                line: line
            )
        }
    }

    /// Two [0, 18) ranges cover only half of the 36 indices, yet their sums match the buffer.
    func testDuplicateHalfRangesOverFullIndexBufferAreRejected() {
        assertPartitionRejects([range(0, 18), range(0, 18)], reason: "submeshes overlap")
    }

    /// [0, 18) and [9, 27) have sums of 36 but overlap on [9, 18) and leave [27, 36) uncovered.
    func testSameSumOverlapIsRejected() {
        assertPartitionRejects([range(0, 18), range(9, 18)], reason: "submeshes overlap")
    }

    func testGapBetweenTriangleRangesIsRejected() {
        assertPartitionRejects([range(0, 12), range(18, 18)], reason: "submeshes leave a gap")
    }

    func testRangesThatStopShortOfTheBufferAreRejected() {
        assertPartitionRejects([range(0, 18)], reason: "submeshes do not cover all indices")
    }

    func testNonTriangleAlignedBoundariesAreRejected() {
        assertPartitionRejects([range(0, 4), range(4, 32)], reason: "submesh range is not triangle aligned")
        assertPartitionRejects([range(0, 3), range(3, 31)], reason: "submesh range is not triangle aligned")
    }

    /// Unchecked `indexStart + indexCount` traps on these inputs, so each must return a typed error instead.
    func testOverflowingAndNegativeRangesFailSafelyWithTypedReasons() {
        assertPartitionRejects([range(Int.max - 2, 3), range(0, 33)], reason: "submesh range out of bounds")
        assertPartitionRejects([range(0, Int.max)], reason: "submesh range out of bounds")
        assertPartitionRejects([range(Int.max, Int.max)], reason: "submesh range out of bounds")
        assertPartitionRejects([range(-3, 3), range(0, 36)], reason: "submesh range out of bounds")
        assertPartitionRejects([range(0, -3), range(0, 36)], reason: "submesh range out of bounds")
    }

    /// Adjacent triangle-aligned ranges pass in any order, and zero-count ranges at triangle boundaries stay legitimate.
    func testAdjacentRangesAndZeroCountRangesAtTriangleBoundariesPass() throws {
        XCTAssertNoThrow(try boxWithSubmeshes([range(0, 12), range(12, 12), range(24, 12)]))
        XCTAssertNoThrow(try boxWithSubmeshes([range(24, 12), range(0, 12), range(12, 12)]))
        XCTAssertNoThrow(try boxWithSubmeshes([range(0, 0), range(0, 12), range(12, 24), range(36, 0)]))
    }
}

/// Closed islands for the welded-solid controls. Every coordinate is exact in binary, so each island has a known volume.
enum RoomNeutralIslandFixtures {
    static func box(_ name: String, min lo: SIMD3<Double>, max hi: SIMD3<Double>) throws -> RoomNeutralMesh {
        try RoomNeutralMeshBuilder.box(name: name, materialSlot: 0, min: lo, max: hi)
    }

    /// One mesh holding every island. Each island keeps its own vertices, so only positional welding joins them.
    static func combined(_ name: String, _ islands: [RoomNeutralMesh]) throws -> RoomNeutralMesh {
        var positions: [SIMD3<Double>] = []
        var normals: [SIMD3<Double>] = []
        var tangents: [SIMD4<Double>] = []
        var uv0: [SIMD2<Double>] = []
        var indices: [UInt32] = []
        for island in islands {
            let base = UInt32(positions.count)
            positions += island.positions
            normals += island.normals
            tangents += island.tangents
            uv0 += island.uv0
            indices += island.indices.map { $0 + base }
        }
        return try RoomNeutralMesh(
            name: name,
            positions: positions,
            normals: normals,
            tangents: tangents,
            uv0: uv0,
            indices: indices,
            submeshes: [RoomNeutralSubmesh(materialSlot: 0, indexStart: 0, indexCount: indices.count)]
        )
    }

    /// The same triangles with every winding reversed, so the island encloses negative volume.
    static func inverted(_ mesh: RoomNeutralMesh) -> RoomNeutralMesh {
        var reversed = mesh
        for triangle in stride(from: 0, to: reversed.indices.count, by: 3) {
            reversed.indices.swapAt(triangle + 1, triangle + 2)
        }
        return reversed
    }

    /// A closed two-face surface with no enclosed volume: one triangle and its reverse share all three edges.
    static func zeroVolumePillow(_ name: String, at offset: SIMD3<Double>) throws -> RoomNeutralMesh {
        let a = offset
        let b = offset + SIMD3(1, 0, 0)
        let c = offset + SIMD3(0, 0, 1)
        return try RoomNeutralMesh(
            name: name,
            positions: [a, b, c, a, c, b],
            normals: Array(repeating: SIMD3(0, 1, 0), count: 3) + Array(repeating: SIMD3(0, -1, 0), count: 3),
            tangents: Array(repeating: SIMD4(1, 0, 0, 1), count: 6),
            uv0: Array(repeating: SIMD2(0, 0), count: 6),
            indices: [0, 1, 2, 3, 4, 5],
            submeshes: [RoomNeutralSubmesh(materialSlot: 0, indexStart: 0, indexCount: 6)]
        )
    }
}

/// Mutation controls: deliberately break a valid mesh so the closed-solid checks can be proven.
private extension RoomNeutralMesh {
    mutating func flipTriangle(at triangle: Int) {
        indices.swapAt(triangle * 3 + 1, triangle * 3 + 2)
    }

    mutating func removeTriangle(at triangle: Int) {
        indices.removeSubrange(triangle * 3..<triangle * 3 + 3)
        submeshes = submeshes.map { submesh in
            RoomNeutralSubmesh(
                materialSlot: submesh.materialSlot,
                indexStart: submesh.indexStart,
                indexCount: submesh.indexCount - 3
            )
        }
    }
}
