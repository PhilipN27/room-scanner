import XCTest
@testable import RoomScanCore

/// VAL-MESH-007: malformed polygons, holes, coordinates, and thicknesses fail with typed errors and
/// never return a mesh. Valid geometry just outside each failure still succeeds.
final class RoomNeutralPolygonNegativeTests: XCTestCase {
    typealias Point = RoomArchitecturalPlanPoint
    typealias Fixtures = NeutralPolygonFixtures

    private func assertRejects(
        _ footprint: RoomArchitecturalFootprint,
        heightMeters: Double = 2.5,
        bottomElevationMeters: Double = 0,
        _ expected: RoomNeutralPolygonError,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertThrowsError(
            try Fixtures.extrude(footprint, bottomElevationMeters: bottomElevationMeters, heightMeters: heightMeters),
            file: file,
            line: line
        ) { error in
            XCTAssertEqual(error as? RoomNeutralPolygonError, expected, file: file, line: line)
        }
    }

    private let square = Fixtures.rectangle(minX: 0, minZ: 0, maxX: 4, maxZ: 4)

    func testEmptyContourIsRejected() throws {
        let footprint = try Fixtures.footprint([])
        assertRejects(footprint, .tooFewCorners(path: "footprint.polygonCorners"))
    }

    func testTwoCornerContourIsRejected() throws {
        let footprint = try Fixtures.footprint([Point(x: 0, z: 0), Point(x: 1, z: 1)])
        assertRejects(footprint, .tooFewCorners(path: "footprint.polygonCorners"))
    }

    func testRepeatedNeighborCornerIsRejectedAsDuplicateVertex() throws {
        let footprint = try Fixtures.footprint([
            Point(x: 0, z: 0), Point(x: 4, z: 0), Point(x: 4, z: 0), Point(x: 4, z: 4), Point(x: 0, z: 4)
        ])
        assertRejects(footprint, .duplicateVertex(path: "footprint.polygonCorners"))
    }

    func testSubToleranceSquareIsRejectedAsDuplicateVertex() throws {
        let footprint = try Fixtures.footprint(Fixtures.rectangle(minX: 0, minZ: 0, maxX: 1e-10, maxZ: 1e-10))
        assertRejects(footprint, .duplicateVertex(path: "footprint.polygonCorners"))
    }

    func testCollinearContourHasDegenerateArea() throws {
        let footprint = try Fixtures.footprint([Point(x: 0, z: 0), Point(x: 1, z: 0), Point(x: 2, z: 0), Point(x: 3, z: 0)])
        assertRejects(footprint, .degenerateArea(path: "footprint.polygonCorners"))
    }

    func testSliverBelowAreaToleranceHasDegenerateArea() throws {
        let footprint = try Fixtures.footprint([Point(x: 0, z: 0), Point(x: 1, z: 0), Point(x: 0.5, z: 1e-13)])
        assertRejects(footprint, .degenerateArea(path: "footprint.polygonCorners"))
    }

    func testBowTieContourSelfIntersects() throws {
        let footprint = try Fixtures.footprint([Point(x: 0, z: 0), Point(x: 4, z: 1), Point(x: 4, z: 0), Point(x: 0, z: 3)])
        assertRejects(footprint, .selfIntersection(path: "footprint.polygonCorners"))
    }

    func testFoldedBackSpikeSelfIntersects() throws {
        let footprint = try Fixtures.footprint([Point(x: 0, z: 0), Point(x: 2, z: 0), Point(x: 1, z: 0), Point(x: 1, z: 2)])
        assertRejects(footprint, .selfIntersection(path: "footprint.polygonCorners"))
    }

    func testHoleOutsideContourIsRejected() throws {
        let footprint = try Fixtures.footprint(square, holes: [
            (id: "hole.a", corners: Fixtures.rectangle(minX: 5, minZ: 5, maxX: 6, maxZ: 6))
        ])
        assertRejects(footprint, .holeOutsideContour(path: "footprint.holes[hole.a]"))
    }

    func testHoleTouchingWallIsRejectedWhileHundredNanometerGapSucceeds() throws {
        let touching = try Fixtures.footprint(square, holes: [
            (id: "hole.a", corners: Fixtures.rectangle(minX: 0, minZ: 1, maxX: 1, maxZ: 2))
        ])
        assertRejects(touching, .holeOutsideContour(path: "footprint.holes[hole.a]"))

        let nearby = try Fixtures.footprint(square, holes: [
            (id: "hole.a", corners: Fixtures.rectangle(minX: 1e-7, minZ: 1, maxX: 1, maxZ: 2))
        ])
        let mesh = try Fixtures.extrude(nearby)
        Fixtures.assertClosedPrism(mesh, area: Fixtures.expectedArea(nearby), height: 2.5)
    }

    func testOverlappingHolesAreRejected() throws {
        let footprint = try Fixtures.footprint(square, holes: [
            (id: "hole.a", corners: Fixtures.rectangle(minX: 1, minZ: 1, maxX: 2, maxZ: 2)),
            (id: "hole.b", corners: Fixtures.rectangle(minX: 1.5, minZ: 1.5, maxX: 2.5, maxZ: 2.5))
        ])
        assertRejects(footprint, .holesOverlap(path: "footprint.holes[hole.b]"))
    }

    func testHoleWithTwoCornersIsRejected() throws {
        let footprint = try Fixtures.footprint(square, holes: [
            (id: "hole.a", corners: [Point(x: 1, z: 1), Point(x: 2, z: 2)])
        ])
        assertRejects(footprint, .tooFewCorners(path: "footprint.holes[hole.a].polygonCorners"))
    }

    func testSelfIntersectingHoleIsRejected() throws {
        let footprint = try Fixtures.footprint(square, holes: [
            (id: "hole.a", corners: [Point(x: 1, z: 1), Point(x: 5, z: 2), Point(x: 5, z: 1), Point(x: 1, z: 4)])
        ])
        assertRejects(footprint, .selfIntersection(path: "footprint.holes[hole.a].polygonCorners"))
    }

    func testNonFiniteContourCoordinateIsRejected() throws {
        let footprint = try Fixtures.footprint([
            Point(x: 0, z: 0), Point(x: .nan, z: 0), Point(x: 4, z: 4), Point(x: 0, z: 4)
        ])
        assertRejects(footprint, .nonFiniteValue(path: "footprint.polygonCorners[1].x"))
    }

    func testInfiniteHoleCoordinateIsRejected() throws {
        let footprint = try Fixtures.footprint(square, holes: [
            (id: "hole.a", corners: [Point(x: 1, z: .infinity), Point(x: 2, z: 1), Point(x: 2, z: 2)])
        ])
        assertRejects(footprint, .nonFiniteValue(path: "footprint.holes[hole.a].polygonCorners[0].z"))
    }

    func testCoordinateBeyondPhysicalBoundIsRejected() throws {
        let footprint = try Fixtures.footprint(Fixtures.rectangle(minX: 0, minZ: 0, maxX: 1e6, maxZ: 4))
        assertRejects(footprint, .coordinateOutOfRange(path: "footprint.polygonCorners[1].x"))
    }

    func testContourBeyondCornerLimitIsRejected() throws {
        let count = RoomArchitecturalSceneLimits.maximumPolygonCorners + 1
        let ring = (0..<count).map { index -> Point in
            let angle = 2 * Double.pi * Double(index) / Double(count)
            return Point(x: 5 * cos(angle), z: 5 * sin(angle))
        }
        let footprint = try Fixtures.footprint(ring)
        assertRejects(footprint, .limitExceeded(path: "footprint.polygonCorners"))
    }

    func testZeroThicknessIsRejected() throws {
        let footprint = try Fixtures.footprint(square)
        assertRejects(footprint, heightMeters: 0, .nonPositiveThickness(path: "heightMeters"))
    }

    func testNegativeThicknessIsRejected() throws {
        let footprint = try Fixtures.footprint(square)
        assertRejects(footprint, heightMeters: -0.1, .nonPositiveThickness(path: "heightMeters"))
    }

    func testNonFiniteThicknessIsRejected() throws {
        let footprint = try Fixtures.footprint(square)
        assertRejects(footprint, heightMeters: .nan, .nonFiniteValue(path: "heightMeters"))
    }

    func testNonFiniteElevationIsRejected() throws {
        let footprint = try Fixtures.footprint(square)
        assertRejects(footprint, bottomElevationMeters: .infinity, .nonFiniteValue(path: "bottomElevationMeters"))
    }

    func testSliverAboveAreaToleranceSucceeds() throws {
        let footprint = try Fixtures.footprint([Point(x: 0, z: 0), Point(x: 1, z: 0), Point(x: 0.5, z: 1e-6)])
        let mesh = try Fixtures.extrude(footprint)
        Fixtures.assertClosedPrism(mesh, area: 5e-7, height: 2.5)
        XCTAssertEqual(mesh.triangleCount, 8)
    }

    func testFailedRegenerationLeavesPriorMeshDigestUnchanged() throws {
        let valid = try Fixtures.footprint(square)
        let prior = try Fixtures.extrude(valid)
        let digest = prior.digest

        let invalid = try Fixtures.footprint([Point(x: 0, z: 0), Point(x: 4, z: 0)])
        XCTAssertThrowsError(try Fixtures.extrude(invalid))
        XCTAssertEqual(prior.digest, digest)

        let regenerated = try Fixtures.extrude(valid)
        XCTAssertEqual(regenerated.digest, digest)
    }
}
