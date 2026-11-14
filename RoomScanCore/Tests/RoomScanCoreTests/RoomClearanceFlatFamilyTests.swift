import Foundation
import XCTest
@testable import RoomScanCore

/// Flat crosscut families along a route leg, and a non-flat minimum at an interior station.
///
/// Parallel edges span chords of one length, so the family is flat. Its validity changes only at vertices and
/// circle tangents, so the cell decomposition in `RoomClearanceFlatFamilies` gives its witnesses along each leg
/// without sampling. The regressions below fail when the flat witnesses or the projection connectors are removed.
final class RoomClearanceFlatFamilyTests: XCTestCase {
    typealias Support = RoomClearanceTestSupport

    private func owner(_ name: String) throws -> RoomClearanceObstructionID {
        try Support.obstruction(.floorHole, name)
    }

    /// A polygon shape in inches, with every edge owned by `name`.
    private func polygon(_ name: String, _ corners: [(Double, Double)]) throws -> RoomClearanceShape {
        let id = try owner(name)
        return .polygon(
            corners: try corners.map { try Support.point($0.0, $0.1) },
            edgeOwners: Array(repeating: id, count: corners.count),
            owner: id
        )
    }

    private func floorHole(_ name: String, _ corners: [(Double, Double)]) throws -> RoomArchitecturalFootprintHole {
        RoomArchitecturalFootprintHole(
            id: try Support.identifier(name),
            kind: .obstruction,
            polygonCorners: try corners.map { try Support.point($0.0, $0.1) }
        )
    }

    /// Two parallel edges, `hole.a` with its bottom edge at z 61 and `hole.b` with its top edge at z 59, both
    /// spanning x 10.2 to 10.3 inches. The route runs along z 60 from x 10 to x 11, so every chord between the
    /// edges crosses it at an interior station. Each chord has length 2 inches.
    private func flatFamilyCorners() -> (a: [(Double, Double)], b: [(Double, Double)]) {
        (
            a: [(10.2, 61), (10.3, 61), (10.3, 62), (10.2, 62)],
            b: [(10.2, 58), (10.3, 58), (10.3, 59), (10.2, 59)]
        )
    }

    // MARK: Flat family along a leg

    /// The open cell between the domain corners at 10.2 and 10.3 inches gives the chord at station 10.25 inches.
    /// That chord is a route-independent family member, not a sampled point. No vertex, projection, or waypoint
    /// connector produces it, so the candidate set that `minimum` measures must contain it from the flat witnesses.
    /// Removing the flat-family witnesses from `RoomClearanceCrosscut.connectors` removes this pair.
    func testFlatFamilyWitnessAtInteriorStationIsGenerated() throws {
        let corners = flatFamilyCorners()
        let shapes = [try polygon("hole.a", corners.a), try polygon("hole.b", corners.b)]
        let legs = [RoomClearanceCrosscut.Leg(from: try Support.point(10, 60), to: try Support.point(11, 60))]

        let witnesses = RoomClearanceCrosscut.connectors(shapes, legs: legs).map { ($0.first, $0.second) }
        let station = try Support.inches(10.25)
        let length = try Support.inches(2)
        let interior = witnesses.filter { pair in
            abs(pair.0.x - station) < 1e-12 && abs(pair.1.x - station) < 1e-12
        }

        XCTAssertFalse(interior.isEmpty, "no flat-family witness at station 10.25 inches among \(witnesses.count) pairs")
        let chord = try XCTUnwrap(interior.first { abs(RoomClearanceGeometry.distance($0.0, $0.1) - length) < 1e-12 })
        XCTAssertEqual(chord.0.z, try Support.inches(59), accuracy: 1e-12)
        XCTAssertEqual(chord.1.z, try Support.inches(61), accuracy: 1e-12)
    }

    /// The public route measures the flat family at 2 inches. Every chord between the edges ties at 2 inches, so
    /// the reported witness is the smallest-start tie, at a station between 10.2 and 10.3 inches.
    func testFlatFamilyMeasuresTwoInchesThroughTheInteriorStation() throws {
        let corners = flatFamilyCorners()
        let scene = try Support.room(floorHoles: [
            try floorHole("hole.a", corners.a),
            try floorHole("hole.b", corners.b)
        ])
        let result = RoomClearanceValidator.evaluatePublicRoute(
            id: try Support.identifier("route.main"),
            waypoints: [try Support.point(10, 60), try Support.point(11, 60)],
            in: scene
        )
        let found = try XCTUnwrap(result.measurement, "Expected an evaluated result, got \(result.outcome)")

        try Support.assertMeters(found.measuredMeters, inches: 2)
        XCTAssertEqual(found.obstructionIDs, [
            try Support.obstruction(.floorHole, "hole.a"),
            try Support.obstruction(.floorHole, "hole.b")
        ])
        let segment = try XCTUnwrap(found.segments.first)
        XCTAssertGreaterThanOrEqual(segment.start.x, try Support.inches(10.2) - 1e-12)
        XCTAssertLessThanOrEqual(segment.start.x, try Support.inches(10.3) + 1e-12)
        XCTAssertEqual(segment.start.x, segment.end.x, accuracy: 1e-12)
    }

    // MARK: Non-flat minimum at an interior station

    /// A wall edge at z 61 and a diamond whose top vertex is at (120.3, 58.5) inches. The wall edge is not parallel
    /// to any diamond edge, so the family is not flat. The minimum is the perpendicular from that vertex to the
    /// wall, length 2.5 inches at station 120.3 inside the leg from 119 to 121. Three generators give that chord: the
    /// vertex-to-edge projections, the closest points of edge pairs, and the flat-family vertex stations. Removing
    /// the vertex-to-edge projections alone leaves the minimum, so the control removes all three.
    func testNonFlatInteriorStationMinimumIsARouteIndependentProjection() throws {
        let scene = try Support.room(floorHoles: [
            try floorHole("hole.wall", [(100, 61), (140, 61), (140, 62), (100, 62)]),
            try floorHole("hole.diamond", [(120.3, 58.5), (120.8, 58), (120.3, 57.5), (119.8, 58)])
        ])
        let result = RoomClearanceValidator.evaluatePublicRoute(
            id: try Support.identifier("route.main"),
            waypoints: [try Support.point(119, 60), try Support.point(121, 60)],
            in: scene
        )
        let found = try XCTUnwrap(result.measurement, "Expected an evaluated result, got \(result.outcome)")

        try Support.assertMeters(found.measuredMeters, inches: 2.5)
        XCTAssertEqual(found.obstructionIDs, [
            try Support.obstruction(.floorHole, "hole.diamond"),
            try Support.obstruction(.floorHole, "hole.wall")
        ])
        let segment = try XCTUnwrap(found.segments.first)
        let ends = [segment.start, segment.end].sorted { $0.z < $1.z }
        XCTAssertEqual(ends[0].x, try Support.inches(120.3), accuracy: 1e-12)
        XCTAssertEqual(ends[0].z, try Support.inches(58.5), accuracy: 1e-12)
        XCTAssertEqual(ends[1].x, try Support.inches(120.3), accuracy: 1e-12)
        XCTAssertEqual(ends[1].z, try Support.inches(61), accuracy: 1e-12)
    }
}
