import Foundation
import XCTest
@testable import RoomScanCore

/// Route contact with obstruction boundaries (M1R2-B1 tangent, flush, and inch-grid scenes).
///
/// A route that touches an obstruction has no width it can certify. The validator reports `noClearance` with the
/// responsible identities, never a green width and never a measured zero. A route kept 1 mm or more clear of
/// every boundary is still measured.
final class RoomClearanceRouteContactTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint

    /// A 12 m by 5 m outline. The route runs along z = 0, and a floor-hole obstruction lies 0.5 m south of it.
    private static let outline = RouteSceneSupport.rectangle(minX: -1, minZ: -2, maxX: 11, maxZ: 3)
    private static let southHole: (name: String, corners: [Point]) = (
        "hole.south",
        RouteSceneSupport.rectangle(minX: -0.5, minZ: -1.5, maxX: 10.5, maxZ: -0.5)
    )

    private func p(_ x: Double, _ z: Double) -> Point {
        RouteSceneSupport.point(x, z)
    }

    private func scene(
        holes: [(name: String, corners: [Point])] = [],
        columns: [RoomArchitecturalColumn] = []
    ) throws -> RoomArchitecturalScene {
        try RouteSceneSupport.scene(
            outline: Self.outline,
            holes: [Self.southHole] + holes,
            columns: columns
        )
    }

    private func measurement(
        _ result: RoomClearanceResult,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> RoomClearanceMeasurement? {
        guard let measurement = result.measurement else {
            XCTFail("Expected an evaluated result, got \(result.outcome)", file: file, line: line)
            return nil
        }
        return measurement
    }

    private func message(of result: RoomClearanceResult) -> String {
        result.diagnostics.first?.message ?? ""
    }

    /// Asserts a touch: `noClearance`, the exact touch message, and no penetration or zero-width wording.
    private func assertTouches(
        _ result: RoomClearanceResult,
        _ owners: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        RoomClearanceTestSupport.assertNotEvaluated(result, .noClearance, file: file, line: line)
        XCTAssertEqual(
            message(of: result),
            "The route touches \(owners), so no clear width is measured.",
            file: file,
            line: line
        )
        XCTAssertFalse(message(of: result).contains("blocked"), file: file, line: line)
        XCTAssertFalse(message(of: result).contains("zero"), file: file, line: line)
    }

    // MARK: Touching routes

    func testTangentCircleOnTheRouteIsNotEvaluated() throws {
        let column = try RouteSceneSupport.roundColumn("column.tangent", center: p(5, 1), diameterMeters: 2)
        let result = try RouteSceneSupport.evaluate(try scene(columns: [column]), [p(0, 0), p(10, 0)])

        assertTouches(result, "column:column.tangent")
    }

    func testFlushRectangularColumnOnTheRouteFaceIsNotEvaluated() throws {
        let column = try RouteSceneSupport.rectangularColumn("column.flush", center: p(4.5, 0.5), widthMeters: 1, depthMeters: 1)
        let result = try RouteSceneSupport.evaluate(try scene(columns: [column]), [p(0, 0), p(10, 0)])

        assertTouches(result, "column:column.flush")
    }

    func testInchGridTangentColumnIsNotEvaluatedAsAGreenWidth() throws {
        // Column center (92, 46) in with an 18 in diameter. The route at z = 37 in is tangent to its bottom.
        let column = try RoomClearanceTestSupport.roundColumn("column.grid", centerX: 92, centerZ: 46, diameterInches: 18)
        let room = try RoomClearanceTestSupport.room(columns: [column])
        let route = [try RoomClearanceTestSupport.point(12, 37), try RoomClearanceTestSupport.point(220, 37)]
        let result = RoomClearanceValidator.evaluatePublicRoute(
            id: try RoomArchitecturalIdentifier(validating: "route.grid"),
            waypoints: route,
            in: room
        )

        assertTouches(result, "column:column.grid")
    }

    func testRouteAlongTheMiddleOfALongWallFaceIsNotEvaluated() throws {
        // The route lies inside the bottom edge of a long obstruction. No corner of that edge lies on the route,
        // so only the collinear overlap rule sees the contact.
        let face: (name: String, corners: [Point]) = ("hole.face", RouteSceneSupport.rectangle(minX: -0.5, minZ: 0, maxX: 10.5, maxZ: 1))
        let result = try RouteSceneSupport.evaluate(try scene(holes: [face]), [p(2, 0), p(8, 0)])

        assertTouches(result, "floorHole:hole.face")
    }

    func testVertexContactIsNotEvaluated() throws {
        // The route passes exactly through the lower-left corner (1, 1) of the square column.
        let column = try RouteSceneSupport.rectangularColumn("column.vertex", center: p(1.5, 1.5), widthMeters: 1, depthMeters: 1)
        let result = try RouteSceneSupport.evaluate(try scene(columns: [column]), [p(0, 2), p(2, 0)])

        assertTouches(result, "column:column.vertex")
    }

    func testEdgeContactAtAnInteriorWaypointIsNotEvaluated() throws {
        // The interior waypoint (1, 1) lies on the square column's bottom edge at z = 1.
        let column = try RouteSceneSupport.rectangularColumn("column.edge", center: p(1, 1.5), widthMeters: 1, depthMeters: 1)
        let result = try RouteSceneSupport.evaluate(try scene(columns: [column]), [p(0, 0), p(1, 1), p(2, 0)])

        assertTouches(result, "column:column.edge")
    }

    func testTangencyAtAnInteriorWaypointIsNotEvaluated() throws {
        // The interior waypoint (5, 0) is the tangent point of the circle centered at (5, 1).
        let column = try RouteSceneSupport.roundColumn("column.apex", center: p(5, 1), diameterMeters: 2)
        let result = try RouteSceneSupport.evaluate(try scene(columns: [column]), [p(0, 0), p(5, 0), p(10, 0)])

        assertTouches(result, "column:column.apex")
    }

    func testTerminalWaypointOnAnEdgeIsNotEvaluated() throws {
        // The route starts at (1, 1), which lies on the square column's bottom edge.
        let column = try RouteSceneSupport.rectangularColumn("column.terminal", center: p(1, 1.5), widthMeters: 1, depthMeters: 1)
        let result = try RouteSceneSupport.evaluate(try scene(columns: [column]), [p(1, 1), p(3, 0)])

        assertTouches(result, "column:column.terminal")
    }

    func testPositiveLengthCollinearOverlapWithAFloorHoleEdgeIsNotEvaluated() throws {
        let flush: (name: String, corners: [Point]) = ("hole.flush", RouteSceneSupport.rectangle(minX: 1, minZ: 0, maxX: 3, maxZ: 1))
        let result = try RouteSceneSupport.evaluate(try scene(holes: [flush]), [p(0, 0), p(4, 0)])

        assertTouches(result, "floorHole:hole.flush")
    }

    func testTouchingEveryObstructionIsListedInIdentityOrder() throws {
        // Both circles are tangent to the route. Identity order puts column.alpha before column.zeta.
        let zeta = try RouteSceneSupport.roundColumn("column.zeta", center: p(2, 1), diameterMeters: 2)
        let alpha = try RouteSceneSupport.roundColumn("column.alpha", center: p(6, 1), diameterMeters: 2)
        let result = try RouteSceneSupport.evaluate(try scene(columns: [zeta, alpha]), [p(0, 0), p(8, 0)])

        assertTouches(result, "column:column.alpha, column:column.zeta")
    }

    func testIntrusionWithinGeometricToleranceCountsAsContact() throws {
        // The circle reaches 5e-10 m past the route, inside the 1e-9 m geometric tolerance.
        let column = try RouteSceneSupport.roundColumn("column.sub", center: p(5, 1 - 5e-10), diameterMeters: 2)
        let result = try RouteSceneSupport.evaluate(try scene(columns: [column]), [p(0, 0), p(10, 0)])

        assertTouches(result, "column:column.sub")
    }

    // MARK: Penetration stays a block

    func testPenetratingCircleIsBlockedNotReportedAsTouching() throws {
        let column = try RouteSceneSupport.roundColumn("column.deep", center: p(5, 0.9), diameterMeters: 2)
        let result = try RouteSceneSupport.evaluate(try scene(columns: [column]), [p(0, 0), p(10, 0)])

        RoomClearanceTestSupport.assertNotEvaluated(result, .noClearance)
        XCTAssertEqual(message(of: result), "The route is blocked by column:column.deep.")
    }

    func testMicrometerPenetrationStaysBlocked() throws {
        let column = try RouteSceneSupport.roundColumn("column.micro", center: p(5, 1 - 1e-6), diameterMeters: 2)
        let result = try RouteSceneSupport.evaluate(try scene(columns: [column]), [p(0, 0), p(10, 0)])

        RoomClearanceTestSupport.assertNotEvaluated(result, .noClearance)
        XCTAssertEqual(message(of: result), "The route is blocked by column:column.micro.")
    }

    // MARK: Positive separation is measured

    func testOneMillimeterGapToTheTangentCircleIsStillMeasured() throws {
        // The circle bottom sits 1 mm above the route. Its lowest point is the limiting chord to the south
        // hole's top edge at z = -0.5 m, so the crosscut is 0.501 m.
        let column = try RouteSceneSupport.roundColumn("column.gap", center: p(5, 1.001), diameterMeters: 2)
        let result = try RouteSceneSupport.evaluate(try scene(columns: [column]), [p(0, 0), p(10, 0)])
        let measured = try XCTUnwrap(measurement(result))

        XCTAssertEqual(measured.measuredMeters, 0.501, accuracy: 1e-9)
    }

    func testGapJustAboveTheToleranceIsMeasured() throws {
        // A 1e-8 m gap is above the 1e-9 m tolerance, so the same chord is 0.5 m plus that gap.
        let column = try RouteSceneSupport.roundColumn("column.edgegap", center: p(5, 1 + 1e-8), diameterMeters: 2)
        let result = try RouteSceneSupport.evaluate(try scene(columns: [column]), [p(0, 0), p(10, 0)])
        let measured = try XCTUnwrap(measurement(result))

        XCTAssertEqual(measured.measuredMeters, 0.5 + 1e-8, accuracy: 1e-9)
    }

    func testOneMillimeterGapAboveTheFlushColumnIsStillMeasured() throws {
        // The column face sits 1 mm above the route, and the limiting chord from the wall top is 0.501 m.
        let column = try RouteSceneSupport.rectangularColumn("column.flushgap", center: p(4.5, 0.501), widthMeters: 1, depthMeters: 1)
        let result = try RouteSceneSupport.evaluate(try scene(columns: [column]), [p(0, 0), p(10, 0)])
        let measured = try XCTUnwrap(measurement(result))

        XCTAssertEqual(measured.measuredMeters, 0.501, accuracy: 1e-9)
    }

    func testOneMillimeterGapAboveTheInchGridTangentColumnIsStillMeasured() throws {
        // The column bottom is 1 mm above the route at z = 37 in. The limiting chord runs from the north wall
        // inner face at z = 3 in to that bottom, so the width is 34 in plus 1 mm.
        let column = try RoomClearanceTestSupport.roundColumn(
            "column.grid",
            centerMeters: p(try RoomClearanceTestSupport.inches(92), try RoomClearanceTestSupport.inches(46) + 0.001),
            diameterMeters: try RoomClearanceTestSupport.inches(18)
        )
        let room = try RoomClearanceTestSupport.room(columns: [column])
        let route = [try RoomClearanceTestSupport.point(12, 37), try RoomClearanceTestSupport.point(220, 37)]
        let result = RoomClearanceValidator.evaluatePublicRoute(
            id: try RoomArchitecturalIdentifier(validating: "route.grid"),
            waypoints: route,
            in: room
        )
        let measured = try XCTUnwrap(measurement(result))

        XCTAssertEqual(measured.measuredMeters, try RoomClearanceTestSupport.inches(34) + 0.001, accuracy: 1e-9)
    }
}
