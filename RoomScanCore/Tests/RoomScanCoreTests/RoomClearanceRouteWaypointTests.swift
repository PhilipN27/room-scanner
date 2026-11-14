import Foundation
import XCTest
@testable import RoomScanCore

/// Interior-waypoint crosscuts for the turn-back route reproduced in scrutiny round 2 (M1R2-B1).
///
/// The route runs up to a waypoint just above a 0.6 m round column at the origin and returns to the left. The
/// limiting crosscut is the vertical chord from the column's top at z = 0.3 m to the base of a triangular
/// obstruction at z = 1.1 m, through that waypoint. Both neighboring waypoints lie on the same side of the chord,
/// so only the incident-leg rule admits it. Its length is 1.1 m minus 0.3 m, which is 0.8 m.
final class RoomClearanceRouteWaypointTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint

    /// 1.1 m base height minus the 0.3 m column radius. Derived from the scene, not from the engine.
    private let limitingMeters = 0.8

    private func p(_ x: Double, _ z: Double) -> Point {
        RouteSceneSupport.point(x, z)
    }

    private func turnBackRoute(waypointX: Double = 0) -> [Point] {
        [p(-2, -1), p(waypointX, 0.65), p(-2, -0.9)]
    }

    private func triangleHole() -> (name: String, corners: [Point]) {
        ("hole.triangle", [p(-3, 1.1), p(3, 1.1), p(0, 2.2)])
    }

    private func centerColumn() throws -> RoomArchitecturalColumn {
        try RouteSceneSupport.roundColumn("column.center", center: p(0, 0), diameterMeters: 0.6)
    }

    private func measurement(
        _ result: RoomClearanceResult,
        _ label: String = "",
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> RoomClearanceMeasurement? {
        guard let measurement = result.measurement else {
            XCTFail("\(label) Expected an evaluated result, got \(result.outcome)", file: file, line: line)
            return nil
        }
        return measurement
    }

    func testTurnBackRouteReturnsTheLimitingCrosscutThroughTheInteriorWaypoint() throws {
        let scene = try RouteSceneSupport.scene(holes: [triangleHole()], columns: [try centerColumn()])
        let result = try RouteSceneSupport.evaluate(scene, turnBackRoute())
        let measured = try XCTUnwrap(measurement(result))

        XCTAssertEqual(measured.measuredMeters, limitingMeters, accuracy: 1e-9)
        XCTAssertEqual(measured.obstructionIDs.map(\.description), ["column:column.center", "floorHole:hole.triangle"])
        // The witness is the vertical chord x = 0 between the column top and the triangle base.
        let segment = try XCTUnwrap(measured.segments.first)
        let low = min(segment.start.z, segment.end.z)
        let high = max(segment.start.z, segment.end.z)
        XCTAssertEqual(segment.start.x, 0, accuracy: 1e-9)
        XCTAssertEqual(segment.end.x, 0, accuracy: 1e-9)
        XCTAssertEqual(low, 0.3, accuracy: 1e-9)
        XCTAssertEqual(high, 1.1, accuracy: 1e-9)
    }

    func testInteriorWaypointMicrometerControlsKeepTheLimitingMinimumWithoutAnUpwardJump() throws {
        let scene = try RouteSceneSupport.scene(holes: [triangleHole()], columns: [try centerColumn()])
        for offset in [-1e-6, 0, 1e-6] {
            let result = try RouteSceneSupport.evaluate(scene, turnBackRoute(waypointX: offset))
            let measured = try XCTUnwrap(measurement(result, "waypoint x = \(offset)"))
            XCTAssertEqual(measured.measuredMeters, limitingMeters, accuracy: 1e-9, "waypoint x = \(offset)")
        }
    }

    func testTwoCircleVariantReturnsTheValidCrosscutInsteadOfOpenBoundary() throws {
        let upper = try RouteSceneSupport.roundColumn("column.upper", center: p(0, 1.5), diameterMeters: 0.8)
        let scene = try RouteSceneSupport.scene(holes: [triangleHole()], columns: [try centerColumn(), upper])
        let result = try RouteSceneSupport.evaluate(scene, turnBackRoute())
        let measured = try XCTUnwrap(measurement(result))

        XCTAssertEqual(measured.measuredMeters, limitingMeters, accuracy: 1e-9)
    }

    func testDiamondVariantReturnsTheVertexChordAtTheSameLimitingWidth() throws {
        let diamond: [Point] = [p(0, -0.3), p(0.3, 0), p(0, 0.3), p(-0.3, 0)]
        let scene = try RouteSceneSupport.scene(holes: [triangleHole(), ("hole.diamond", diamond)])
        let result = try RouteSceneSupport.evaluate(scene, turnBackRoute())
        let measured = try XCTUnwrap(measurement(result))

        XCTAssertEqual(measured.measuredMeters, limitingMeters, accuracy: 1e-9)
    }

    func testTerminalAndCrossingWaypointControlsAreUnchanged() throws {
        let scene = try RouteSceneSupport.scene(holes: [triangleHole()], columns: [try centerColumn()])
        let terminal = try RouteSceneSupport.evaluate(scene, [p(-2, -1), p(0, 0.65)])
        let crossing = try RouteSceneSupport.evaluate(scene, [p(-2, -1), p(0, 0.65), p(2, -1)])

        XCTAssertEqual(try XCTUnwrap(measurement(terminal, "terminal")).measuredMeters, limitingMeters, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(measurement(crossing, "crossing")).measuredMeters, limitingMeters, accuracy: 1e-9)
    }

    /// Two triangles, one lower left and one upper right of the corner. The route runs (-1, 0) to (w, 0) to (w, 1).
    ///
    /// The nearest corners, (-0.3, -0.3) and (0.3, 0.3), are 0.6 sqrt(2) m apart, and no chord between the triangles is
    /// shorter. For w = 0 and w = +1e-6, that corner chord is valid: it crosses the first leg at x = 0 or passes
    /// through the waypoint, so the minimum is 0.6 sqrt(2) exactly. For w = -1e-6 the corner chord passes 1e-6 m
    /// beyond the waypoint and is not valid. The best chord through the waypoint then leaves the lower corner and
    /// reaches the upper triangle's edge at x = 0.3 and z = 0.3 + 2e-6. Its length is 0.6 sqrt(2) + sqrt(2) * 1e-6 to
    /// first order, which is a limit one micrometer above the corner value, not an upward jump toward 1.3435 m.
    func testTwoTriangleWaypointControlsReturnTheirLimitingMinima() throws {
        let lower: (name: String, corners: [Point]) = ("hole.lower", [p(-0.3, -0.3), p(-0.3, -1), p(-1, -0.3)])
        let upper: (name: String, corners: [Point]) = ("hole.upper", [p(0.3, 0.3), p(1, 0.3), p(0.3, 1)])
        let scene = try RouteSceneSupport.scene(holes: [lower, upper])
        let cornerMeters = 0.6 * 2.0.squareRoot()

        for (offset, expected) in [(-1e-6, cornerMeters + 2.0.squareRoot() * 1e-6), (0, cornerMeters), (1e-6, cornerMeters)] {
            let result = try RouteSceneSupport.evaluate(scene, [p(-1, 0), p(offset, 0), p(offset, 1)])
            let measured = try XCTUnwrap(measurement(result, "waypoint x = \(offset)"))

            XCTAssertEqual(measured.measuredMeters, expected, accuracy: 1e-9, "waypoint x = \(offset)")
            XCTAssertLessThan(measured.measuredMeters, 1.3, "waypoint x = \(offset) must not jump to 1.3435 m")
        }
    }
}
