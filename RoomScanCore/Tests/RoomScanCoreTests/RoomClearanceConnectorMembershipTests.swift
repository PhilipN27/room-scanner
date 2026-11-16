import Foundation
import XCTest
@testable import RoomScanCore

/// Exact closed-leg membership for strictly opposite stored connector endpoints.
///
/// A stored chord that crosses its leg's line outside the closed leg is not a crossing, however close its chord passes
/// to a leg end. The rounding of a stored endpoint can place the chord a few ulps from the leg end, so a miss distance
/// is never a station proof. Membership is decided by the exact orientation of each leg end against the chord. Both
/// leg ends are on opposite closed sides of the chord's line exactly when the crossing lies in the closed leg, so an
/// exact endpoint is accepted, and every strictly outside crossing is rejected.
final class RoomClearanceConnectorMembershipTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint

    private let unitLeg = RoomClearanceCrosscut.Leg(from: Point(x: 0, z: 0), to: Point(x: 1, z: 0))

    private func crosses(_ first: Point, _ second: Point) -> Bool {
        RoomClearanceClosureLimits.crossesClosedLeg(first, second, leg: unitLeg)
    }

    // MARK: Representable out-of-leg chord within rounding of the far end

    /// The chord passes within 1.67e-13 of the far leg end `(1, 0)`, but it crosses the leg line at x = 1.25. The leg-end
    /// miss is not a station proof, so the chord is rejected in both endpoint orders.
    func testChordCrossingBeyondTheFarEndIsRejectedDespiteItsRoundingSizedMiss() {
        let first = Point(x: 0.5, z: 5e-13)
        let second = Point(x: 2, z: -5e-13)
        XCTAssertFalse(crosses(first, second))
        XCTAssertFalse(crosses(second, first), "reversed endpoint order")
    }

    // MARK: Interior and exact endpoint crossings

    func testInteriorCrossingIsAcceptedInBothOrders() {
        XCTAssertTrue(crosses(Point(x: 0.5, z: 1), Point(x: 0.5, z: -1)))
        XCTAssertTrue(crosses(Point(x: 0.5, z: -1), Point(x: 0.5, z: 1)), "reversed endpoint order")
    }

    func testCrossingExactlyOnEitherLegEndIsAccepted() {
        XCTAssertTrue(crosses(Point(x: 1, z: 1), Point(x: 1, z: -1)), "exact far end")
        XCTAssertTrue(crosses(Point(x: 1, z: -1), Point(x: 1, z: 1)), "exact far end, reversed")
        XCTAssertTrue(crosses(Point(x: 0, z: 1), Point(x: 0, z: -1)), "exact near end")
        XCTAssertTrue(crosses(Point(x: 0, z: -1), Point(x: 0, z: 1)), "exact near end, reversed")
    }

    // MARK: Representable just-inside and just-outside controls

    /// The chord from `(1, 1)` to `(1 - 2^-52, -1)` crosses at `1 - 2^-53`, a representable station inside the leg.
    func testRepresentableCrossingJustInsideTheFarEndIsAccepted() {
        let inside = 1 - 0x1p-52
        XCTAssertTrue(crosses(Point(x: 1, z: 1), Point(x: inside, z: -1)))
        XCTAssertTrue(crosses(Point(x: inside, z: -1), Point(x: 1, z: 1)), "reversed endpoint order")
    }

    /// The chord from `(1 + 2^-52, 1)` to `(1, -1)` crosses at `1 + 2^-53`, a representable station just past the leg.
    func testRepresentableCrossingJustOutsideTheFarEndIsRejected() {
        let outside = 1 + 0x1p-52
        XCTAssertFalse(crosses(Point(x: outside, z: 1), Point(x: 1, z: -1)))
        XCTAssertFalse(crosses(Point(x: 1, z: -1), Point(x: outside, z: 1)), "reversed endpoint order")
    }

    func testRepresentableCrossingJustBeforeTheNearEndIsRejected() {
        XCTAssertFalse(crosses(Point(x: -0x1p-52, z: 1), Point(x: 0, z: -1)))
        XCTAssertTrue(crosses(Point(x: 0, z: 1), Point(x: 0x1p-52, z: -1)), "just inside the near end")
    }

    // MARK: Short-route connector whose stored endpoint rounds it past the leg start

    /// The d = 5e-10 short-route connector through the leg start passes 1.17e-7 before the start of `[1.5001, 1.5005]`
    /// after its stored endpoint rounds. It is a strictly out-of-leg crossing and is rejected as one. Its infimum is
    /// reached through the anchored connector, which `approachLeg` admits at the exact leg end.
    func testShortLegConnectorRoundedPastItsStartIsRejectedAsACrossing() {
        let leg = RoomClearanceCrosscut.Leg(from: Point(x: 1.5001, z: 2.63), to: Point(x: 1.5005, z: 2.63))
        let first = Point(x: 2.4143999995, z: 2.6300000005)
        let second = Point(x: 1.4999999994999453, z: 2.6299999999999453)
        XCTAssertFalse(RoomClearanceClosureLimits.crossesClosedLeg(first, second, leg: leg))
    }

    // MARK: Approach through the leg end with boundary witnesses

    /// Triangles put boundary witnesses at both connector endpoints, so the clamped approach of the earlier solver found a
    /// free witness chord that crossed the leg end. The exact membership test rejects the chord in both orders.
    func testRepresentableConnectorIsNotApproachedThroughItsLegEndWithBoundaryWitnesses() throws {
        let triangles = try RouteSceneSupport.scene(
            outline: RouteSceneSupport.rectangle(minX: -1, minZ: -1, maxX: 4, maxZ: 1),
            holes: [
                (name: "hole.t1", corners: [Point(x: 0.5, z: 5e-13), Point(x: 0.2, z: 0.3), Point(x: 0.2, z: -0.3)]),
                (name: "hole.t2", corners: [Point(x: 2, z: -5e-13), Point(x: 2.3, z: 0.3), Point(x: 2.3, z: -0.3)]),
            ]
        )
        let obstacles = RoomClearanceObstacles(scene: triangles)
        let first = Point(x: 0.5, z: 5e-13)
        let second = Point(x: 2, z: -5e-13)
        XCTAssertNil(RoomClearanceClosureLimits.approachLeg(first, second, legs: [unitLeg], shapes: obstacles.shapes, isInRoom: obstacles.isInRoom))
        XCTAssertNil(RoomClearanceClosureLimits.approachLeg(second, first, legs: [unitLeg], shapes: obstacles.shapes, isInRoom: obstacles.isInRoom))
    }
}
