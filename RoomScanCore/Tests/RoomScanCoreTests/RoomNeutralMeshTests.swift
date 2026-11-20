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
