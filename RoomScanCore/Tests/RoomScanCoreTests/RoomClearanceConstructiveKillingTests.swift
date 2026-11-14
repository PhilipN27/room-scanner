import Foundation
import XCTest
@testable import RoomScanCore

/// Killing scenes for the closure-limit rules that the mutation campaign removes one at a time.
///
/// Each scene first asserts its analytic witness preconditions, using the offsets that the approach solves from, so a
/// failure can only come from the rule under test. The approach is called directly with synthetic shapes. `isInRoom`
/// is always true, because no room boundary lies near these scenes.
final class RoomClearanceConstructiveKillingTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint
    private typealias Geometry = RoomClearanceGeometry

    private let offset = RoomClearanceClosureLimits.witnessOffsetMeters

    private func p(_ x: Double, _ z: Double) -> Point {
        RouteSceneSupport.point(x, z)
    }

    private func polygon(_ corners: [Point], _ name: String) throws -> RoomClearanceShape {
        let owner = RoomClearanceObstructionID(kind: .floorHole, identifier: try RouteSceneSupport.identifier(name))
        return .polygon(corners: corners, edgeOwners: Array(repeating: owner, count: corners.count), owner: owner)
    }

    private func circle(center: Point, radius: Double, _ name: String) throws -> RoomClearanceShape {
        let owner = RoomClearanceObstructionID(kind: .column, identifier: try RouteSceneSupport.identifier(name))
        return .circle(center: center, radius: radius, owner: owner)
    }

    private func approach(
        _ first: Point,
        _ second: Point,
        _ leg: RoomClearanceCrosscut.Leg,
        _ shapes: [RoomClearanceShape]
    ) -> Int? {
        RoomClearanceClosureLimits.approachLeg(first, second, legs: [leg], shapes: shapes, isInRoom: { _ in true })
    }

    private func isFree(
        _ first: RoomClearanceExactPoint,
        _ second: RoomClearanceExactPoint,
        _ shapes: [RoomClearanceShape]
    ) -> Bool {
        RoomClearanceConstructiveTopology.isFreeChord(first, second, shapes: shapes, isInRoom: { _ in true })
    }

    /// The exact point that lies `distance` meters from `start` along the segment toward `end`.
    private func along(_ start: Point, _ end: Point, _ distance: Double) -> RoomClearanceExactPoint {
        let length = Geometry.length(Geometry.subtract(end, start))
        return RoomClearanceExactPoint.along(start, end, distance / length)
    }

    // MARK: Third obstruction away from the witness endpoints

    /// The connector runs along z = 0 from (0.5, 0) to (1.5, 0). Triangle A rises from its first endpoint and triangle
    /// B falls from its second, so each endpoint has one witness of each sign. Both diagonal witnesses leave 1e-7 m
    /// from their endpoints, and their chord crosses the leg at its midpoint, 1e-7 m from the connector. A thin bar
    /// 1e-8 m above the connector, 0.3 m from both witness endpoints, is the only obstruction that crosses that chord.
    /// Dropping the final free check for obstructions away from the witness endpoints would accept this limit.
    func testThirdObstructionAwayFromTheWitnessEndpointsBlocksTheLimit() throws {
        let leg = RoomClearanceCrosscut.Leg(from: p(0, 0), to: p(2, 0))
        let triangleA = try polygon([p(0.5, 0), p(1.5, 1), p(0.5, 1)], "hole.a")
        let triangleB = try polygon([p(1.5, 0), p(2.5, -1), p(2.5, 0)], "hole.b")
        let bar = try polygon([p(0.8, 1e-8), p(1.2, 1e-8), p(1.2, 2e-8), p(0.8, 2e-8)], "hole.bar")
        let first = p(0.5, 0)
        let second = p(1.5, 0)

        // Analytic preconditions: the diagonal witness chord is free without the bar, the bar crosses it, and the bar
        // lies farther from both witness endpoints than the witness offset.
        let firstWitness = along(first, p(1.5, 1), offset)
        let secondWitness = along(second, p(2.5, -1), offset)
        XCTAssertTrue(isFree(firstWitness, secondWitness, [triangleA, triangleB]), "the diagonal witness chord is free")
        XCTAssertFalse(isFree(firstWitness, secondWitness, [triangleA, triangleB, bar]), "the bar crosses the chord")
        XCTAssertGreaterThan(0.8 - (0.5 + offset), offset, "the bar is farther than the offset from the first witness")
        XCTAssertGreaterThan((1.5 - offset) - 1.2, offset, "the bar is farther than the offset from the second witness")

        XCTAssertEqual(approach(first, second, leg, [triangleA, triangleB]), 0, "without the bar the connector is a limit")
        XCTAssertNil(approach(first, second, leg, [triangleA, triangleB, bar]), "the bar blocks every witness chord")
    }

    // MARK: One-sided approach with a small base

    /// Both endpoints lie 1e-9 m below the leg's line, and every witness rises from them, so the approach is one-sided.
    /// The crossing relation has a same-sign solution with positive offsets only because the base is tiny. The chord
    /// between those witnesses is free and crosses the leg, so only the opposite-slope rule keeps this connector out.
    func testOneSidedSmallBaseConnectorWithRisingWitnessesIsNotALimit() throws {
        let leg = RoomClearanceCrosscut.Leg(from: p(0, 0), to: p(2, 0))
        let first = p(0.5, -1e-9)
        let second = p(1.5, -1e-9)
        let riseA = p(2.5, 1 - 1e-9)
        let riseB = p(2.5, 0.001 - 1e-9)
        let triangleA = try polygon([first, riseA, p(0.5, 1)], "hole.a")
        let triangleB = try polygon([second, riseB, p(2.5, 0.0005 - 1e-9)], "hole.b")
        let shapes = [triangleA, triangleB]

        // Analytic preconditions: every witness rises, so no pair has opposite slopes. With the connector at the midpoint
        // fraction 1/2, the base is -1e-9. The first offset that solves the crossing relation for a 1e-7 second offset is
        // positive and within the witness offset, and the chord it defines crosses the leg inside its extent.
        let slopeA = (riseA.z - first.z) / Geometry.length(Geometry.subtract(riseA, first))
        let slopeB = (riseB.z - second.z) / Geometry.length(Geometry.subtract(riseB, second))
        XCTAssertGreaterThan(slopeA, 0, "the first witness rises")
        XCTAssertGreaterThan(slopeB, 0, "the second witness rises")
        let base = 0.5 * first.z + 0.5 * second.z
        XCTAssertEqual(base, -1e-9, accuracy: 1e-15, "the base is small and one-sided")
        let shiftFirst = (-base - 0.5 * slopeB * offset) / (0.5 * slopeA)
        XCTAssertGreaterThan(shiftFirst, 0, "the solved first offset is positive")
        XCTAssertLessThanOrEqual(shiftFirst, offset, "the solved first offset is within the witness offset")

        let firstWitness = along(first, riseA, shiftFirst)
        let secondWitness = along(second, riseB, offset)
        let startSide = firstWitness.rounded.z
        let endSide = secondWitness.rounded.z
        XCTAssertGreaterThan(startSide, 0, "the first witness crosses above the leg")
        XCTAssertLessThan(endSide, 0, "the second witness crosses below the leg")
        let fraction = startSide / (startSide - endSide)
        let station = firstWitness.rounded.x + fraction * (secondWitness.rounded.x - firstWitness.rounded.x)
        XCTAssertTrue((0...2).contains(station), "the crossing lies inside the leg")
        XCTAssertTrue(isFree(firstWitness, secondWitness, shapes), "the same-sign chord is free")

        XCTAssertNil(approach(first, second, leg, shapes), "a one-sided approach never establishes a limit")
    }

    // MARK: Circular crossing beyond the leg end

    /// The connector lies on the leg's line from (1 - 1e-8, 0) to (1 + 1e-8, 0), so its overlap with the leg [0, 1] is
    /// only 1e-8 m long. The circular witness at its first endpoint rises at slope 0.6, and its partner at the second
    /// endpoint falls at slope -0.6 along a 1 m edge. Those witnesses cross the line at station 1 + 3.5e-8, beyond the
    /// leg's end. Circular witnesses skip the per-witness extent check, so the crossing rule must reject this pair.
    func testCircularWitnessCrossingBeyondTheLegEndIsNotALimit() throws {
        let leg = RoomClearanceCrosscut.Leg(from: p(0, 0), to: p(1, 0))
        let first = p(1 - 1e-8, 0)
        let second = p(1 + 1e-8, 0)
        let center = p(1 - 1e-8 - 0.3, 0.4)
        let column = try circle(center: center, radius: 0.5, "column.round")
        // A 5e-9 m edge leaves the second endpoint down-left. Its reach is too short for any offset in the solve.
        let shortEnd = p(1 + 1e-8 - 4e-9, -3e-9)
        let longEnd = p(1 + 1e-8 + 0.8, -0.6)
        let wedge = try polygon([second, shortEnd, longEnd], "hole.wedge")
        let shapes = [column, wedge]

        // Analytic preconditions: the tangent at the first endpoint has slope 0.6, the crossing relation at fraction 1/4
        // solves a 1e-7 second offset with a first offset of about 3.3e-8, and the chord between those points is free.
        let tangent = p(0.8, 0.6)
        XCTAssertEqual(
            Geometry.dot(Geometry.subtract(first, center), tangent),
            0,
            accuracy: 1e-12,
            "the witness direction is tangent to the circle at the first endpoint"
        )
        let slopeFirst = tangent.z
        let slopeSecond = -0.6
        let fraction = 0.25
        let shiftFirst = -(fraction * slopeSecond * offset) / ((1 - fraction) * slopeFirst)
        XCTAssertGreaterThan(shiftFirst, 0, "the solved first offset is positive")
        XCTAssertLessThanOrEqual(shiftFirst, offset, "the solved first offset is within the witness offset")

        let firstWitness = p(first.x + shiftFirst * tangent.x, first.z + shiftFirst * tangent.z)
        let secondWitness = along(second, longEnd, offset)
        let startSide = slopeFirst * shiftFirst
        let endSide = secondWitness.rounded.z
        let crossing = startSide / (startSide - endSide)
        let station = firstWitness.x + crossing * (secondWitness.rounded.x - firstWitness.x)
        XCTAssertGreaterThan(
            station,
            1 + RoomArchitecturalPlanGeometry.lengthTolerance,
            "the crossing lies beyond the leg end"
        )
        XCTAssertTrue(
            isFree(RoomClearanceExactPoint(firstWitness), secondWitness, shapes),
            "the circular witness chord is free"
        )

        XCTAssertNil(approach(first, second, leg, shapes), "a crossing beyond the leg end never establishes a limit")
    }
}
