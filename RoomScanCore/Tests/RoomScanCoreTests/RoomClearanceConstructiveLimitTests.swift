import Foundation
import XCTest
@testable import RoomScanCore

/// Constructive closure-limit approaches for free boundary connectors that ordinary crossing rejects.
///
/// A connector is a limit only when chords whose endpoints slide along its actual edges or circles approach it from
/// strictly opposite sides and cross the leg inside its extent. Tolerance-band proximity, one-sided approach, and
/// leg-disjoint projections never establish a limit. These tests pin the public-route values that the former
/// `maximumOffsetRatio` and `slopeFloor` cutoffs lost, and they sweep the offsets listed in the feature contract.
final class RoomClearanceConstructiveLimitTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint

    /// Offsets in meters at which the near-vertex counterexample keeps its red infimum.
    private let nearVertexOffsets = [0.0, 1e-12, 5e-10, 1e-9, 1.5e-9, 2e-9, 1e-8, 1e-7, 1e-6, 2e-6]

    private func p(_ x: Double, _ z: Double) -> Point {
        RouteSceneSupport.point(x, z)
    }

    private func alignedColumnsScene() throws -> RoomArchitecturalScene {
        let left = try RouteSceneSupport.roundColumn("column.left", center: p(-1, 0), diameterMeters: 0.8)
        let right = try RouteSceneSupport.roundColumn("column.right", center: p(1, 0), diameterMeters: 0.8)
        return try RouteSceneSupport.scene(columns: [left, right])
    }

    /// A near-vertex triangle hole with apex (1.69, 2.63 + d) on the route line, a rectangular column whose corner
    /// (2.52, 2.63 + d) sits on that line, and a round column away from the route.
    private func nearVertexScene(_ d: Double) throws -> RoomArchitecturalScene {
        let triangle = [p(1.69, 2.63 + d), p(1.28, 2.22 + d), p(1.28, 3.04 + d)]
        let rect = try RouteSceneSupport.rectangularColumn(
            "column.rect",
            center: p(2.625, 2.875 + d),
            widthMeters: 0.21,
            depthMeters: 0.49
        )
        let round = try RouteSceneSupport.roundColumn("column.round", center: p(3.64, 1.7), diameterMeters: 0.59)
        return try RouteSceneSupport.walledScene(
            outline: RouteSceneSupport.rectangle(minX: 0, minZ: 0, maxX: 6, maxZ: 4),
            holes: [(name: "hole.triangle", corners: triangle)],
            columns: [rect, round]
        )
    }

    /// A shallow wedge with apex (1.69, 2.63) and base at x = 1.28 spanning z = 2.63 +/- `halfHeight`.
    private func wedgeScene(halfHeight h: Double, column: RoomArchitecturalColumn) throws -> RoomArchitecturalScene {
        let wedge = [p(1.69, 2.63), p(1.28, 2.63 - h), p(1.28, 2.63 + h)]
        return try RouteSceneSupport.walledScene(
            outline: RouteSceneSupport.rectangle(minX: 0, minZ: 0, maxX: 6, maxZ: 4),
            holes: [(name: "hole.wedge", corners: wedge)],
            columns: [column]
        )
    }

    private func assertRedInfimum(
        _ result: RoomClearanceResult,
        _ expected: Double,
        accuracy: Double,
        _ message: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let measurement = try XCTUnwrap(result.measurement, message, file: file, line: line)
        XCTAssertEqual(measurement.measuredMeters, expected, accuracy: accuracy, message, file: file, line: line)
        XCTAssertEqual(measurement.color, .red, message, file: file, line: line)
        XCTAssertEqual(measurement.label, .minimumFailure, message, file: file, line: line)
    }

    // MARK: Aligned short legs

    func testShortAlignedLegsReturnAmberWarningWithSortedLimitOwners() throws {
        let scene = try alignedColumnsScene()
        let routes: [[Point]] = [
            [p(-0.5999, 0), p(-0.5998, 0)],
            [p(-0.5995, 0), p(-0.599, 0)],
            [p(-0.59, 0), p(-0.58, 0)],
        ]
        for route in routes {
            let measurement = try XCTUnwrap(RouteSceneSupport.evaluate(scene, route).measurement)
            XCTAssertEqual(measurement.measuredMeters, 1.2, accuracy: 1e-9, "route \(route)")
            XCTAssertEqual(measurement.color, .amber, "route \(route)")
            XCTAssertEqual(measurement.label, .warning, "route \(route)")
            XCTAssertEqual(
                measurement.obstructionIDs.map(\.identifier.rawValue),
                ["column.left", "column.right"],
                "route \(route)"
            )
        }
    }

    // MARK: Near-vertex sweep

    func testNearVertexInfimumStaysRedAcrossTheOffsetSweepForBothRoutes() throws {
        for d in nearVertexOffsets {
            let scene = try nearVertexScene(d)
            try assertRedInfimum(
                RouteSceneSupport.evaluate(scene, [p(1.6901, 2.63), p(1.6905, 2.63)]),
                0.83,
                accuracy: 1e-5,
                "short route at d=\(d)"
            )
            try assertRedInfimum(
                RouteSceneSupport.evaluate(scene, [p(1.98, 2.63), p(2.33, 2.63)]),
                0.83,
                accuracy: 1e-5,
                "centered route at d=\(d)"
            )
        }
    }

    func testNearVertexInfimumIsExactAtZeroOffset() throws {
        // The apex (1.69, 2.63) and the rectangle corner (2.52, 2.63) lie on the route line, so the infimum is their
        // exact separation, 0.83 m, and no rounding of the sweep above can hide it.
        let scene = try nearVertexScene(0)
        let measurement = try XCTUnwrap(RouteSceneSupport.evaluate(scene, [p(1.98, 2.63), p(2.33, 2.63)]).measurement)
        XCTAssertEqual(measurement.measuredMeters, 0.83, accuracy: 1e-12)
        XCTAssertEqual(measurement.color, .red)
    }

    func testValidCrosscutFromTheNearVertexSweepBoundsTheInfimumFromAbove() throws {
        // A free crosscut with endpoints on opposite sides of the route line is a valid crosscut, so the reported
        // infimum may not exceed its length. At d = 1e-6 the crosscut from the triangle's lower edge to the rectangle
        // edge has length 0.8300010105 and crosses the leg near x = 1.6903.
        let scene = try nearVertexScene(1e-6)
        let measurement = try XCTUnwrap(RouteSceneSupport.evaluate(scene, [p(1.6901, 2.63), p(1.6905, 2.63)]).measurement)
        XCTAssertLessThanOrEqual(measurement.measuredMeters, 0.8300010105 + 1e-12)
        XCTAssertEqual(measurement.color, .red)
    }

    // MARK: Shallow wedges

    func testCenteredRouteBesideShallowWedgeKeepsRectangleAndRoundInfimums() throws {
        let rect = try RouteSceneSupport.rectangularColumn(
            "column.rect",
            center: p(2.625, 2.875),
            widthMeters: 0.21,
            depthMeters: 0.49
        )
        let round = try RouteSceneSupport.roundColumn("column.round", center: p(2.9, 2.63), diameterMeters: 0.6)
        let route = [p(1.9, 2.63), p(2.3, 2.63)]
        for h in [1e-4, 1e-3, 1e-2, 1e-6] {
            try assertRedInfimum(
                RouteSceneSupport.evaluate(try wedgeScene(halfHeight: h, column: rect), route),
                0.83,
                accuracy: 1e-9,
                "rectangle at h=\(h)"
            )
            try assertRedInfimum(
                RouteSceneSupport.evaluate(try wedgeScene(halfHeight: h, column: round), route),
                0.91,
                accuracy: 1e-9,
                "round column at h=\(h)"
            )
        }
    }

    // MARK: Approach controls

    func testApproachLegAcceptsOnLineConnectorWithPositiveOverlapOfTheShortLeg() throws {
        // The apex-to-corner connector lies on the leg's supporting line, and its projection overlaps the short leg
        // (1.6901, 1.6905) in a positive-length interval. Its endpoints slide along the triangle and rectangle edges,
        // so the connector is approached from both sides and crossing inside the leg.
        let scene = try nearVertexScene(0)
        let obstacles = RoomClearanceObstacles(scene: scene)
        let leg = RoomClearanceCrosscut.Leg(from: p(1.6901, 2.63), to: p(1.6905, 2.63))
        let approached = RoomClearanceClosureLimits.approachLeg(
            p(1.69, 2.63),
            p(2.52, 2.63),
            legs: [leg],
            shapes: obstacles.shapes,
            isInRoom: obstacles.isInRoom
        )
        XCTAssertEqual(approached, 0)
    }

    func testApproachLegRejectsOneSidedAndFreeSpaceConnectors() throws {
        let scene = try alignedColumnsScene()
        let obstacles = RoomClearanceObstacles(scene: scene)
        let leg = RoomClearanceCrosscut.Leg(from: p(-0.5, 0), to: p(0.5, 0))
        func approach(_ first: Point, _ second: Point) -> Int? {
            RoomClearanceClosureLimits.approachLeg(
                first,
                second,
                legs: [leg],
                shapes: obstacles.shapes,
                isInRoom: obstacles.isInRoom
            )
        }

        // Both endpoints on the tangent tops of the columns: one-sided, so no witness reaches the other side.
        XCTAssertNil(approach(p(-1, 0.4), p(1, 0.4)), "A one-sided tangent chord is never a limit.")
        // Endpoints in free space have no boundary direction to slide along.
        XCTAssertNil(approach(p(-2, -0.5), p(2, 0.1)), "Free-space endpoints are never a limit.")
    }

    func testApproachLegRejectsConnectorWhoseProjectionMissesTheLeg() throws {
        // The apex-to-corner connector lies on z = 2.63 and projects onto x in [1.69, 2.52]. A leg at x in [1.0, 1.1]
        // on the same line has no projected overlap, so the connector is leg-disjoint and never a limit of that leg.
        let scene = try nearVertexScene(0)
        let obstacles = RoomClearanceObstacles(scene: scene)
        let disjoint = RoomClearanceCrosscut.Leg(from: p(1.0, 2.63), to: p(1.1, 2.63))
        XCTAssertNil(
            RoomClearanceClosureLimits.approachLeg(
                p(1.69, 2.63),
                p(2.52, 2.63),
                legs: [disjoint],
                shapes: obstacles.shapes,
                isInRoom: obstacles.isInRoom
            )
        )
    }
}
