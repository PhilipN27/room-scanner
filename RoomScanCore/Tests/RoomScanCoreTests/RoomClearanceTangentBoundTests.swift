import Foundation
import XCTest
@testable import RoomScanCore

/// Direct controls for the global lower-bound proof (m1-route-exact-equal-global-lower-bound-fix). Each predicate is
/// checked on stored doubles at the exact boundary: tangency, one ulp of protrusion, the other endpoint's height, and
/// the face certificate. The public regressions are in `RoomClearanceExactEqualTangentTests`.
final class RoomClearanceTangentBoundTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint
    private typealias Connector = RoomClearanceCrosscut.Connector
    private typealias Support = RoomClearanceTestSupport

    /// The 40 inch scene: the lower face top at 32 inches, the upper face bottom at 80 inches, and a column of radius
    /// 0x1p-3 whose center sits at the bottom plane plus its radius. The sum is exact, so the lowest point of the circle
    /// lies exactly on that plane.
    private struct Scene {
        let station: Double
        let lowTop: Double
        let bottom: Double
        let radius: Double

        init() throws {
            station = try Support.inches(100)
            lowTop = try Support.inches(32)
            bottom = try Support.inches(80)
            radius = 0x1p-3
        }

        var centerZ: Double {
            bottom + radius
        }

        /// The vertical face at `station`, from the lower face top to the upper face bottom.
        var face: RoomClearanceTangentBound.Face? {
            RoomClearanceTangentBound.face(
                first: Point(x: station, z: lowTop),
                second: Point(x: station, z: bottom),
                firstProvenance: .storedVertex,
                secondProvenance: .storedVertex,
                lengths: (bottom - lowTop, bottom - lowTop)
            )
        }

        /// A connector from a circle root at `rootZ` to a planar edge point at height `edgeHeight`. The circle has the
        /// given center height and the same radius.
        func connector(rootZ: Double, centerZ: Double? = nil, edgeHeight: Double? = nil) -> Connector {
            let height = edgeHeight ?? lowTop
            return Connector(
                first: Point(x: station, z: rootZ),
                second: Point(x: station + 1e-9, z: height),
                uncertainty: RoomClearanceCrosscut.rootUncertainty,
                firstProvenance: .circleRoot(center: Point(x: station, z: centerZ ?? self.centerZ), radius: radius),
                secondProvenance: .planarEdge(axis: .z, height: height)
            )
        }
    }

    // MARK: Face certificate

    func testExactVerticalFaceIsCertifiedAtItsStoredGap() throws {
        let scene = try Scene()
        let face = try XCTUnwrap(scene.face, "the stored gap between the face heights is certified")
        XCTAssertEqual(face.axis, .z)
        XCTAssertEqual(face.lower, scene.lowTop)
        XCTAssertEqual(face.upper, scene.bottom)
        XCTAssertEqual(face.length, scene.bottom - scene.lowTop)
    }

    func testFaceNeedsAPointLengthEnclosure() throws {
        let scene = try Scene()
        let face = RoomClearanceTangentBound.face(
            first: Point(x: scene.station, z: scene.lowTop),
            second: Point(x: scene.station, z: scene.bottom),
            firstProvenance: .storedVertex,
            secondProvenance: .storedVertex,
            lengths: (scene.bottom - scene.lowTop, (scene.bottom - scene.lowTop).nextUp)
        )
        XCTAssertNil(face, "an uncertain length never certifies a face")
    }

    func testFaceNeedsNoCircleRootEndpoint() throws {
        let scene = try Scene()
        let face = RoomClearanceTangentBound.face(
            first: Point(x: scene.station, z: scene.lowTop),
            second: Point(x: scene.station, z: scene.bottom),
            firstProvenance: .storedVertex,
            secondProvenance: .circleRoot(center: Point(x: scene.station, z: scene.centerZ), radius: scene.radius),
            lengths: (scene.bottom - scene.lowTop, scene.bottom - scene.lowTop)
        )
        XCTAssertNil(face, "a face with a circle-root endpoint could be excluded by another face, so it is never a face")
    }

    func testFaceNeedsASharedCoordinate() throws {
        let scene = try Scene()
        let face = RoomClearanceTangentBound.face(
            first: Point(x: scene.station, z: scene.lowTop),
            second: Point(x: scene.station + 1e-9, z: scene.bottom),
            firstProvenance: .storedVertex,
            secondProvenance: .storedVertex,
            lengths: (scene.bottom - scene.lowTop, scene.bottom - scene.lowTop)
        )
        XCTAssertNil(face, "a slanted chord has no exact axis-aligned gap")
    }

    func testFaceRejectsALengthAboveItsExactGap() throws {
        let scene = try Scene()
        let gap = scene.bottom - scene.lowTop
        let face = RoomClearanceTangentBound.face(
            first: Point(x: scene.station, z: scene.lowTop),
            second: Point(x: scene.station, z: scene.bottom),
            firstProvenance: .storedVertex,
            secondProvenance: .storedVertex,
            lengths: (gap.nextUp, gap.nextUp)
        )
        XCTAssertNil(face, "a point length above the exact gap would overstate the face")
    }

    // MARK: Tangent proof

    func testCircleExactlyOnTheBottomPlaneIsNoShorterThanTheFace() throws {
        let scene = try Scene()
        let face = try XCTUnwrap(scene.face)
        let connector = scene.connector(rootZ: scene.bottom)
        XCTAssertTrue(RoomClearanceTangentBound.isNoShorter(connector, than: face))
    }

    func testOrderOfTheTwoEndpointsDoesNotMatter() throws {
        let scene = try Scene()
        let face = try XCTUnwrap(scene.face)
        let forward = scene.connector(rootZ: scene.bottom)
        let reversed = Connector(
            first: forward.second,
            second: forward.first,
            uncertainty: forward.uncertainty,
            firstProvenance: forward.secondProvenance,
            secondProvenance: forward.firstProvenance
        )
        XCTAssertTrue(RoomClearanceTangentBound.isNoShorter(reversed, than: face))
    }

    func testCircleProtrudingOneUlpBelowTheBottomPlaneIsNotExcluded() throws {
        let scene = try Scene()
        let face = try XCTUnwrap(scene.face)
        // The center one ulp lower moves the circle's lowest point one ulp below the face's upper plane, exactly.
        let protrudingCenter = scene.centerZ.nextDown
        let connector = scene.connector(rootZ: scene.bottom, centerZ: protrudingCenter)
        XCTAssertFalse(
            RoomClearanceTangentBound.isNoShorter(connector, than: face),
            "a circle whose lowest point is below the face's upper plane may be shorter than the face"
        )
    }

    func testCircleAboveTheBottomPlaneIsNoShorterThanTheFace() throws {
        let scene = try Scene()
        let face = try XCTUnwrap(scene.face)
        let connector = scene.connector(rootZ: scene.bottom + 0.01, centerZ: scene.centerZ + 0.01)
        XCTAssertTrue(RoomClearanceTangentBound.isNoShorter(connector, than: face))
    }

    func testOtherEndpointOneUlpAboveTheFaceLowerIsNotExcluded() throws {
        let scene = try Scene()
        let face = try XCTUnwrap(scene.face)
        let connector = scene.connector(rootZ: scene.bottom, edgeHeight: scene.lowTop.nextUp)
        XCTAssertFalse(
            RoomClearanceTangentBound.isNoShorter(connector, than: face),
            "the other endpoint must sit exactly at the face's lower height"
        )
    }

    func testOtherEndpointWithoutExactHeightIsNotExcluded() throws {
        let scene = try Scene()
        let face = try XCTUnwrap(scene.face)
        let connector = Connector(
            first: Point(x: scene.station, z: scene.bottom),
            second: Point(x: scene.station, z: scene.lowTop),
            uncertainty: RoomClearanceCrosscut.rootUncertainty,
            firstProvenance: .circleRoot(center: Point(x: scene.station, z: scene.centerZ), radius: scene.radius),
            secondProvenance: .computed
        )
        XCTAssertFalse(RoomClearanceTangentBound.isNoShorter(connector, than: face))
    }

    func testStoredVertexOtherEndpointUsesItsStoredHeight() throws {
        let scene = try Scene()
        let face = try XCTUnwrap(scene.face)
        let connector = Connector(
            first: Point(x: scene.station, z: scene.bottom),
            second: Point(x: scene.station + 1e-9, z: scene.lowTop),
            uncertainty: RoomClearanceCrosscut.rootUncertainty,
            firstProvenance: .circleRoot(center: Point(x: scene.station, z: scene.centerZ), radius: scene.radius),
            secondProvenance: .storedVertex
        )
        XCTAssertTrue(RoomClearanceTangentBound.isNoShorter(connector, than: face))
    }

    func testOtherEndpointOnAnAxisAbsentFromTheFaceIsNotExcluded() throws {
        let scene = try Scene()
        let face = try XCTUnwrap(scene.face)
        let connector = Connector(
            first: Point(x: scene.station, z: scene.bottom),
            second: Point(x: scene.lowTop, z: scene.station),
            uncertainty: RoomClearanceCrosscut.rootUncertainty,
            firstProvenance: .circleRoot(center: Point(x: scene.station, z: scene.centerZ), radius: scene.radius),
            secondProvenance: .planarEdge(axis: .x, height: scene.lowTop)
        )
        XCTAssertFalse(RoomClearanceTangentBound.isNoShorter(connector, than: face))
    }

    func testZeroRadiusCircleIsNotExcluded() throws {
        let scene = try Scene()
        let face = try XCTUnwrap(scene.face)
        let connector = Connector(
            first: Point(x: scene.station, z: scene.bottom),
            second: Point(x: scene.station, z: scene.lowTop),
            uncertainty: RoomClearanceCrosscut.rootUncertainty,
            firstProvenance: .circleRoot(center: Point(x: scene.station, z: scene.bottom), radius: 0),
            secondProvenance: .storedVertex
        )
        XCTAssertFalse(RoomClearanceTangentBound.isNoShorter(connector, than: face))
    }

    func testChordWithoutCircleRootIsNotExcluded() throws {
        let scene = try Scene()
        let face = try XCTUnwrap(scene.face)
        let connector = Connector(
            first: Point(x: scene.station, z: scene.bottom),
            second: Point(x: scene.station, z: scene.lowTop),
            firstProvenance: .storedVertex,
            secondProvenance: .storedVertex
        )
        XCTAssertFalse(RoomClearanceTangentBound.isNoShorter(connector, than: face))
    }

    func testEdgeProvenanceOfAnEdgeEndpointIsStoredAndInteriorPointsKeepTheConstantAxis() {
        let horizontal = (Point(x: 1, z: 2), Point(x: 3, z: 2))
        XCTAssertEqual(RoomClearanceCrosscut.edgeProvenance(of: horizontal.0, edge: horizontal), .storedVertex)
        XCTAssertEqual(
            RoomClearanceCrosscut.edgeProvenance(of: Point(x: 2, z: 2), edge: horizontal),
            .planarEdge(axis: .z, height: 2)
        )
        let slanted = (Point(x: 1, z: 2), Point(x: 3, z: 3))
        XCTAssertEqual(RoomClearanceCrosscut.edgeProvenance(of: Point(x: 2, z: 2.5), edge: slanted), .computed)
    }
}
