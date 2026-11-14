import Foundation
import XCTest
@testable import RoomScanCore

/// Whole-route differential between the engine's minimum crosscut and an independent station/angle brute force.
///
/// `RoomClearanceRouteBruteForce` never reads the engine's candidate families. The engine's minimum may not
/// exceed the oracle's minimum by more than the refinement tolerance, and the oracle may not find a shorter valid
/// crosscut than the engine. The engine's witness segment must also pass the oracle's own validity check.
final class RoomClearanceRouteDifferentialTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint

    /// The oracle's compass search stops at 1e-13 in station and angle, so its value sits within this of the truth.
    private let refinementMeters = 1e-6

    private func p(_ x: Double, _ z: Double) -> Point {
        RouteSceneSupport.point(x, z)
    }

    private static let southHole: (name: String, corners: [Point]) = (
        "hole.south",
        RouteSceneSupport.rectangle(minX: -0.5, minZ: -1.5, maxX: 10.5, maxZ: -0.5)
    )

    /// The 8 by 6 meter default room with the triangular obstruction and the 0.6 m center column of the turn-back scene.
    private func turnBackScene(extraColumns: [RoomArchitecturalColumn] = []) throws -> RoomArchitecturalScene {
        let triangle: (name: String, corners: [Point]) = ("hole.triangle", [p(-3, 1.1), p(3, 1.1), p(0, 2.2)])
        let column = try RouteSceneSupport.roundColumn("column.center", center: p(0, 0), diameterMeters: 0.6)
        return try RouteSceneSupport.scene(holes: [triangle], columns: [column] + extraColumns)
    }

    /// A 12 by 5 meter room with a south obstruction, for the tangent and flush scenes along z = 0.
    private func southScene(columns: [RoomArchitecturalColumn]) throws -> RoomArchitecturalScene {
        try RouteSceneSupport.scene(
            outline: RouteSceneSupport.rectangle(minX: -1, minZ: -2, maxX: 11, maxZ: 3),
            holes: [Self.southHole],
            columns: columns
        )
    }

    /// Compares the engine and the oracle on one route and returns the engine's minimum, when it exists.
    @discardableResult
    private func compare(
        _ label: String,
        _ waypoints: [Point],
        in scene: RoomArchitecturalScene,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> Double? {
        let obstacles = RoomClearanceObstacles(scene: scene)
        let legs = zip(waypoints, waypoints.dropFirst())
            .filter { RoomClearanceGeometry.distance($0.0, $0.1) > RoomArchitecturalPlanGeometry.lengthTolerance }
            .map { RoomClearanceCrosscut.Leg(from: $0.0, to: $0.1) }
        guard let engine = RoomClearanceCrosscut.minimum(
            legs: legs,
            shapes: obstacles.shapes,
            isInRoom: obstacles.isInRoom
        ) else {
            XCTFail("\(label): the engine found no valid crosscut", file: file, line: line)
            return nil
        }
        guard let oracle = RoomClearanceRouteBruteForce.minimum(
            waypoints: waypoints,
            shapes: obstacles.shapes,
            isInRoom: obstacles.isInRoom
        ) else {
            XCTFail("\(label): the oracle found no valid crosscut", file: file, line: line)
            return engine.lengthMeters
        }
        XCTAssertGreaterThanOrEqual(
            oracle.lengthMeters,
            engine.lengthMeters - 1e-9,
            "\(label): the oracle found a shorter valid crosscut than the engine",
            file: file,
            line: line
        )
        XCTAssertLessThanOrEqual(
            oracle.lengthMeters - engine.lengthMeters,
            refinementMeters,
            "\(label): the engine is above the oracle minimum",
            file: file,
            line: line
        )
        // An ordinary witness is a valid crosscut. A closure-limit witness is a collinear infimum that the oracle
        // checks by approach, because it is not itself a crosscut.
        let witnessIsValid = engine.isLimitWitness
            ? RoomClearanceRouteBruteForce.isLimitWitness(
                engine.segment.start,
                engine.segment.end,
                waypoints: waypoints,
                shapes: obstacles.shapes,
                isInRoom: obstacles.isInRoom
            )
            : RoomClearanceRouteBruteForce.isValidCrosscut(
                engine.segment.start,
                engine.segment.end,
                waypoints: waypoints,
                shapes: obstacles.shapes,
                isInRoom: obstacles.isInRoom
            )
        XCTAssertTrue(
            witnessIsValid,
            "\(label): the engine's witness segment fails the oracle's validity check",
            file: file,
            line: line
        )
        return engine.lengthMeters
    }

    // MARK: Turning routes at interior waypoints

    func testTurnBackRouteAgreesWithTheOracleAtTheLimitingWidth() throws {
        let scene = try turnBackScene()
        let width = try XCTUnwrap(compare("turn-back", [p(-2, -1), p(0, 0.65), p(-2, -0.9)], in: scene))

        XCTAssertEqual(width, 0.8, accuracy: 1e-9)
    }

    func testMicrometerWaypointControlsAgreeWithTheOracle() throws {
        let scene = try turnBackScene()
        for offset in [-1e-6, 1e-6] {
            compare("waypoint x = \(offset)", [p(-2, -1), p(offset, 0.65), p(-2, -0.9)], in: scene)
        }
    }

    func testMultiLegRouteThroughTheTurnBackObstaclesAgreesWithTheOracle() throws {
        let scene = try turnBackScene()
        compare("multi-leg", [p(-2, -1), p(0, 0.65), p(2, -1), p(3, 0.5)], in: scene)
    }

    func testReversalRouteAgreesWithTheOracle() throws {
        let scene = try turnBackScene()
        compare("reversal", [p(-2, -1), p(0, 0.65), p(-2, -0.9), p(-3, -0.2)], in: scene)
    }

    func testRepeatedWaypointRouteAgreesWithTheOracle() throws {
        let scene = try turnBackScene()
        compare("repeated waypoint", [p(-2, -1), p(0, 0.65), p(0, 0.65), p(-2, -0.9)], in: scene)
    }

    func testNearContactRouteAgreesWithTheOracle() throws {
        // The waypoint sits 1 mm above the column top at z = 0.3 m.
        let scene = try turnBackScene()
        compare("near contact", [p(-2, -1), p(0, 0.301), p(-2, -0.9)], in: scene)
    }

    func testMicrometerPerturbedWaypointRouteAgreesWithTheOracle() throws {
        let scene = try turnBackScene()
        compare("micrometer waypoint", [p(-2, -1), p(0, 0.65 + 1e-6), p(-2, -0.9)], in: scene)
    }

    // MARK: Positive separation at tangent and flush columns

    func testOneMillimeterTangentCircleAgreesWithTheOracle() throws {
        let column = try RouteSceneSupport.roundColumn("column.gap", center: p(5, 1.001), diameterMeters: 2)
        let width = try XCTUnwrap(compare("1 mm tangent", [p(0, 0), p(10, 0)], in: try southScene(columns: [column])))

        XCTAssertEqual(width, 0.501, accuracy: 1e-9)
    }

    func testOneMillimeterFlushColumnAgreesWithTheOracle() throws {
        let column = try RouteSceneSupport.rectangularColumn("column.flush", center: p(4.5, 0.501), widthMeters: 1, depthMeters: 1)
        let width = try XCTUnwrap(compare("1 mm flush", [p(0, 0), p(10, 0)], in: try southScene(columns: [column])))

        XCTAssertEqual(width, 0.501, accuracy: 1e-9)
    }

    func testDiamondAndTwoCircleVariantsAgreeWithTheOracle() throws {
        let diamond: (name: String, corners: [Point]) = ("hole.diamond", [p(0, -0.3), p(0.3, 0), p(0, 0.3), p(-0.3, 0)])
        let triangle: (name: String, corners: [Point]) = ("hole.triangle", [p(-3, 1.1), p(3, 1.1), p(0, 2.2)])
        let center = try RouteSceneSupport.roundColumn("column.center", center: p(0, 0), diameterMeters: 0.6)
        let upper = try RouteSceneSupport.roundColumn("column.upper", center: p(0, 1.5), diameterMeters: 0.8)
        let diamondScene = try RouteSceneSupport.scene(holes: [triangle, diamond])
        let twoCircleScene = try RouteSceneSupport.scene(holes: [triangle], columns: [center, upper])

        compare("diamond", [p(-2, -1), p(0, 0.65), p(-2, -0.9)], in: diamondScene)
        compare("two circles", [p(-2, -1), p(0, 0.65), p(-2, -0.9)], in: twoCircleScene)
    }

    func testTerminalAndCrossingControlsAgreeWithTheOracle() throws {
        let triangle: (name: String, corners: [Point]) = ("hole.triangle", [p(-3, 1.1), p(3, 1.1), p(0, 2.2)])
        let center = try RouteSceneSupport.roundColumn("column.center", center: p(0, 0), diameterMeters: 0.6)
        let scene = try RouteSceneSupport.scene(holes: [triangle], columns: [center])

        compare("terminal", [p(-2, -1), p(0, 0.65)], in: scene)
        compare("crossing", [p(-2, -1), p(0, 0.65), p(2, -1)], in: scene)
    }

    /// Two round columns sit on the route's line. The axis chord between their tangent points is collinear with the
    /// route, so it is not a crosscut. Its infimum is 1.2 m, approached by tilted chords with endpoints at z = -0.001 m
    /// and +0.001 m, whose lengths approach 1.2 m from above. The engine reports that limit segment, and the oracle
    /// checks it by approach.
    func testAlignedColumnsNearTheRouteAgreeWithTheOracle() throws {
        let left = try RouteSceneSupport.roundColumn("column.left", center: p(-1, 0), diameterMeters: 0.8)
        let right = try RouteSceneSupport.roundColumn("column.right", center: p(1, 0), diameterMeters: 0.8)
        let scene = try RouteSceneSupport.scene(columns: [left, right])

        let width = try XCTUnwrap(compare("aligned columns", [p(-0.5, 0), p(0.5, 0)], in: scene))

        XCTAssertEqual(width, 1.2, accuracy: 1e-9)
    }

    /// A tilted chord that approaches the aligned infimum from above, checked by the oracle's ordinary validity rules
    /// alone. The endpoints sit on the two circles at angle 0.0025 rad, one on each side of the route, so the chord
    /// crosses the route inside its extent and measures about 1.2000025 m.
    func testAlignedColumnsTiltedWitnessIsAValidCrosscutNearOneMetreTwo() throws {
        let left = try RouteSceneSupport.roundColumn("column.left", center: p(-1, 0), diameterMeters: 0.8)
        let right = try RouteSceneSupport.roundColumn("column.right", center: p(1, 0), diameterMeters: 0.8)
        let obstacles = RoomClearanceObstacles(scene: try RouteSceneSupport.scene(columns: [left, right]))
        let waypoints = [p(-0.5, 0), p(0.5, 0)]
        let theta = 0.0025
        let first = p(-1 + 0.4 * cos(theta), -0.4 * sin(theta))
        let second = p(1 - 0.4 * cos(theta), 0.4 * sin(theta))

        XCTAssertTrue(RoomClearanceRouteBruteForce.isValidCrosscut(
            first,
            second,
            waypoints: waypoints,
            shapes: obstacles.shapes,
            isInRoom: obstacles.isInRoom
        ))
        XCTAssertLessThan(RoomClearanceGeometry.distance(first, second), 1.2 + 1e-5)
    }

    // MARK: Interior waypoints at a micrometer offset

    /// Two triangles across a turning route, one lower left and one upper right of the corner at the origin. Their
    /// corners are 0.6 sqrt(2) m apart, and the chord between them passes through the waypoint only at x = 0.
    func testTwoTriangleWaypointControlsAgreeWithTheOracle() throws {
        let lower: (name: String, corners: [Point]) = ("hole.lower", [p(-0.3, -0.3), p(-0.3, -1), p(-1, -0.3)])
        let upper: (name: String, corners: [Point]) = ("hole.upper", [p(0.3, 0.3), p(1, 0.3), p(0.3, 1)])
        let scene = try RouteSceneSupport.scene(holes: [lower, upper])

        for offset in [-1e-6, 0, 1e-6] {
            compare("two triangles, waypoint x = \(offset)", [p(-1, 0), p(offset, 0), p(offset, 1)], in: scene)
        }
    }

    // MARK: Aligned columns across other route shapes

    func testAlignedColumnsAcrossAReversalAgreeWithTheOracle() throws {
        let scene = try alignedColumnsScene()
        let width = try XCTUnwrap(compare("reversal", [p(-0.5, 0), p(0.5, 0), p(-0.5, 0)], in: scene))

        XCTAssertEqual(width, 1.2, accuracy: 1e-9)
    }

    func testAlignedColumnsThroughAnInteriorCollinearWaypointAgreeWithTheOracle() throws {
        let scene = try alignedColumnsScene()
        let width = try XCTUnwrap(compare("collinear waypoint", [p(-0.5, 0), p(0, 0), p(0.5, 0)], in: scene))

        XCTAssertEqual(width, 1.2, accuracy: 1e-9)
    }

    func testAlignedColumnsWithAPartialOverlapAgreeWithTheOracle() throws {
        let scene = try alignedColumnsScene()
        let width = try XCTUnwrap(compare("partial overlap", [p(-0.2, 0), p(0.5, 0)], in: scene))

        XCTAssertEqual(width, 1.2, accuracy: 1e-9)
    }

    func testMicrometerShiftedAlignedRouteAgreesWithTheOracle() throws {
        let scene = try alignedColumnsScene()
        let width = try XCTUnwrap(compare("micrometer route", [p(-0.5, 1e-6), p(0.5, 1e-6)], in: scene))

        XCTAssertEqual(width, 1.2, accuracy: 1e-6)
    }

    /// A 0.2 m column between the outer columns cuts the aligned gap. The limit runs from the left column's right
    /// tangent point to the small column's left tangent point, 0.9 m, and the leg lies inside that stretch.
    func testInterveningColumnAgreesWithTheOracle() throws {
        let left = try RouteSceneSupport.roundColumn("column.left", center: p(-1, 0), diameterMeters: 0.8)
        let small = try RouteSceneSupport.roundColumn("column.small", center: p(0.4, 0), diameterMeters: 0.2)
        let right = try RouteSceneSupport.roundColumn("column.right", center: p(1, 0), diameterMeters: 0.8)
        let scene = try RouteSceneSupport.scene(columns: [left, small, right])
        let width = try XCTUnwrap(compare("intervening column", [p(-0.5, 0), p(-0.2, 0)], in: scene))

        XCTAssertEqual(width, 0.9, accuracy: 1e-9)
    }

    private func alignedColumnsScene() throws -> RoomArchitecturalScene {
        let left = try RouteSceneSupport.roundColumn("column.left", center: p(-1, 0), diameterMeters: 0.8)
        let right = try RouteSceneSupport.roundColumn("column.right", center: p(1, 0), diameterMeters: 0.8)
        return try RouteSceneSupport.scene(columns: [left, right])
    }
}
