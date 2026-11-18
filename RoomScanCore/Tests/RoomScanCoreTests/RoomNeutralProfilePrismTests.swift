import Foundation
import XCTest
@testable import RoomScanCore

/// Oracles for the swept profile primitive. Volumes, winding, and tangent frames come from
/// closed-form geometry, so the primitive is never checked only against its own output.
final class RoomNeutralProfilePrismTests: XCTestCase {
    private typealias Point3 = SIMD3<Double>
    private typealias Fixtures = NeutralPolygonFixtures

    /// A 0.3 m by 0.2 m rectangle in the x-y plane, counterclockwise about +z.
    private let rectangle: [Point3] = [
        Point3(0, 0, 0), Point3(0.3, 0, 0), Point3(0.3, 0.2, 0), Point3(0, 0.2, 0)
    ]

    private func make(
        _ profile: [Point3],
        sweep: Point3 = Point3(0, 0, 1.5),
        slots: RoomNeutralPolygonMaterialSlots = RoomNeutralPolygonMaterialSlots()
    ) throws -> RoomNeutralMesh {
        try RoomNeutralProfilePrism.make(name: "prism.test", profile: profile, sweep: sweep, slots: slots)
    }

    func testRectangularProfileSweptAlongZIsClosedBoxWithExactVolume() throws {
        Fixtures.assertClosedPrism(try make(rectangle), area: 0.06, height: 1.5)
    }

    func testClockwiseProfileIsReorientedToAnOutwardSolid() throws {
        Fixtures.assertClosedPrism(try make(Array(rectangle.reversed())), area: 0.06, height: 1.5)
    }

    func testProfileInAnotherPlaneSweptAlongXIsClosedWithExactVolume() throws {
        // The same 0.2 m by 0.3 m section in the y-z plane, swept 1.5 m along +x.
        let profile = [Point3(0, 0, 0), Point3(0, 0.2, 0), Point3(0, 0.2, 0.3), Point3(0, 0, 0.3)]
        Fixtures.assertClosedPrism(try make(profile, sweep: Point3(1.5, 0, 0)), area: 0.06, height: 1.5)
    }

    func testConcaveTSectionIsClosedWithItsExactAreaAndTriangleCounts() throws {
        // A T-bar section: a 0.0238125 m flange over a 0.003175 m web, 0.0381 m tall.
        let half = 0.0238125 / 2
        let web = 0.003175 / 2
        let flangeHeight = 0.003175
        let height = 0.0381
        let profile = [
            Point3(-half, 0, 0), Point3(half, 0, 0), Point3(half, flangeHeight, 0), Point3(web, flangeHeight, 0),
            Point3(web, height, 0), Point3(-web, height, 0), Point3(-web, flangeHeight, 0), Point3(-half, flangeHeight, 0)
        ]
        let area = 0.0238125 * flangeHeight + 0.003175 * (height - flangeHeight)
        let mesh = try make(profile, sweep: Point3(0, 0, 1.2192))
        Fixtures.assertClosedPrism(mesh, area: area, height: 1.2192)
        // An eight-sided section has six triangles per cap and eight quads on its sides.
        XCTAssertEqual(mesh.submeshes.map(\.indexCount), [18, 18, 48])
    }

    func testSubmeshesFollowTopBottomWallOrderWithRequestedSlots() throws {
        let mesh = try make(rectangle, slots: RoomNeutralPolygonMaterialSlots(top: 2, bottom: 3, wall: 4, reveal: 0))
        XCTAssertEqual(mesh.submeshes, [
            RoomNeutralSubmesh(materialSlot: 2, indexStart: 0, indexCount: 6),
            RoomNeutralSubmesh(materialSlot: 3, indexStart: 6, indexCount: 6),
            RoomNeutralSubmesh(materialSlot: 4, indexStart: 12, indexCount: 24)
        ])
    }

    func testCapAndWallUVZeroIsPhysicalMeters() throws {
        let mesh = try make(rectangle)
        // The end cap comes first. Its UV spans the 0.3 m by 0.2 m section.
        let capU = mesh.uv0[0..<4].map(\.x)
        let capV = mesh.uv0[0..<4].map(\.y)
        XCTAssertEqual(capU.max()! - capU.min()!, 0.3, accuracy: 1e-12)
        XCTAssertEqual(capV.max()! - capV.min()!, 0.2, accuracy: 1e-12)
        // Walls start after both caps, at vertex 8. Their V runs along the 1.5 m sweep.
        let wallV = mesh.uv0[8...].map(\.y)
        XCTAssertEqual(wallV.min()!, 0, accuracy: 1e-12)
        XCTAssertEqual(wallV.max()!, 1.5, accuracy: 1e-12)
    }

    func testEveryVertexHasUnitNormalAndTangentOrthogonalToIt() throws {
        let mesh = try make(rectangle)
        for index in mesh.positions.indices {
            let normal = mesh.normals[index]
            let tangent = mesh.tangents[index]
            let direction = Point3(tangent.x, tangent.y, tangent.z)
            XCTAssertEqual(Fixtures.length(normal), 1, accuracy: 1e-12)
            XCTAssertEqual(Fixtures.length(direction), 1, accuracy: 1e-12)
            XCTAssertEqual(Fixtures.dot(normal, direction), 0, accuracy: 1e-12)
            XCTAssertEqual(abs(tangent.w), 1)
        }
    }

    func testNonPerpendicularProfileIsInvalid() {
        assertFails({ try self.make(self.rectangle, sweep: Point3(1, 0, 0)) }, isInvalidMesh)
    }

    func testZeroSweepIsDegenerate() {
        assertFails({ try self.make(self.rectangle, sweep: Point3(0, 0, 0)) }, isDegenerate)
    }

    func testNonFiniteSweepIsRejected() {
        assertFails({ try self.make(self.rectangle, sweep: Point3(0, 0, .nan)) }, isNonFinite)
    }

    func testNonFiniteProfileIsRejected() {
        let profile = [Point3(0, 0, 0), Point3(.infinity, 0, 0), Point3(0.3, 0.2, 0)]
        assertFails({ try self.make(profile) }, isNonFinite)
    }

    func testDuplicateProfileVertexIsDegenerate() {
        let profile = [Point3(0, 0, 0), Point3(0, 0, 0), Point3(0.3, 0, 0), Point3(0.3, 0.2, 0), Point3(0, 0.2, 0)]
        assertFails({ try self.make(profile) }, isDegenerate)
    }

    func testSelfIntersectingBowtieFails() {
        // A bowtie has zero net area, so it fails as degenerate or as an invalid polygon.
        let bowtie = [Point3(0, 0, 0), Point3(0.3, 0.2, 0), Point3(0.3, 0, 0), Point3(0, 0.2, 0)]
        assertFails({ try self.make(bowtie) }, { self.isDegenerate($0) || self.isInvalidMesh($0) })
    }

    func testCollinearProfileHasNoAreaAndFails() {
        let line = [Point3(0, 0, 0), Point3(0.1, 0, 0), Point3(0.2, 0, 0)]
        assertFails({ try self.make(line) }, { self.isDegenerate($0) || self.isInvalidMesh($0) })
    }

    func testTinyPositiveProfileStillSucceeds() throws {
        let tiny = [Point3(0, 0, 0), Point3(1e-6, 0, 0), Point3(1e-6, 1e-6, 0), Point3(0, 1e-6, 0)]
        let mesh = try make(tiny, sweep: Point3(0, 0, 1.5))
        XCTAssertTrue(RoomNeutralMeshValidator.closedSolidReport(mesh).isClosedManifold)
    }

    private func assertFails(
        _ expression: () throws -> RoomNeutralMesh,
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

    private func isDegenerate(_ error: RoomNeutralMeshError) -> Bool {
        if case .degenerateGeometry = error { return true }
        return false
    }

    private func isNonFinite(_ error: RoomNeutralMeshError) -> Bool {
        if case .nonFiniteValue = error { return true }
        return false
    }
}
