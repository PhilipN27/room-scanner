import Foundation
import XCTest
@testable import RoomScanCore

/// Exact-arithmetic gates for axis-aligned public-route chords (VAL-CORE-025, VAL-CORE-026).
///
/// Expectations come from `RoomClearanceExactOracle`, which decides in integer 2^-59 units over stored doubles.
/// A rounded `Double` difference is never the oracle. A route whose stored width is not proven exact must fail
/// closed as `uncertainWidth`, and it must never be amber or green.
final class RoomClearanceExactIdentityTests: XCTestCase {
    typealias Support = RoomClearanceTestSupport
    typealias Oracle = RoomClearanceExactOracle

    private let minimumMeters = 0.9144
    private let warningMeters = 1.0668
    private let optimalMeters = 1.2192

    // MARK: Builders

    private func route(_ waypoints: [(Double, Double)]) throws -> [RoomArchitecturalPlanPoint] {
        try waypoints.map { try Support.point($0.0, $0.1) }
    }

    private func evaluate(_ scene: RoomArchitecturalScene, _ waypoints: [RoomArchitecturalPlanPoint]) throws -> RoomClearanceResult {
        RoomClearanceValidator.evaluatePublicRoute(
            id: try Support.identifier("route.main"),
            waypoints: waypoints,
            in: scene
        )
    }

    private func crosscut(_ scene: RoomArchitecturalScene, _ waypoints: [RoomArchitecturalPlanPoint]) throws -> RoomClearanceCrosscut.Result {
        let obstacles = RoomClearanceObstacles(scene: scene)
        let legs = zip(waypoints, waypoints.dropFirst()).map { RoomClearanceCrosscut.Leg(from: $0.0, to: $0.1) }
        return try XCTUnwrap(RoomClearanceCrosscut.minimum(legs: legs, shapes: obstacles.shapes, isInRoom: obstacles.isInRoom))
    }

    /// A floor hole with canonical-meter corners. Its edges are axis-aligned, so each edge's constant coordinate is
    /// a stored double with exact provenance.
    private func hole(_ name: String, minX: Double, maxX: Double, minZ: Double, maxZ: Double) throws -> RoomArchitecturalFootprintHole {
        RoomArchitecturalFootprintHole(
            id: try Support.identifier(name),
            kind: .obstruction,
            polygonCorners: [
                RoomArchitecturalPlanPoint(x: minX, z: minZ),
                RoomArchitecturalPlanPoint(x: maxX, z: minZ),
                RoomArchitecturalPlanPoint(x: maxX, z: maxZ),
                RoomArchitecturalPlanPoint(x: minX, z: maxZ)
            ]
        )
    }

    /// A floor hole from x 80 to 120 inches whose bottom edge is at `z`, two inches thick.
    private func faceHole(_ name: String, bottomZ z: Double) throws -> RoomArchitecturalFootprintHole {
        try hole(name, minX: Support.inches(80), maxX: Support.inches(120), minZ: z, maxZ: z + Support.inches(2))
    }

    /// Red, or not evaluated for uncertain width. Amber and green are false approvals for an unproven width.
    private func assertRedOrUncertain(_ result: RoomClearanceResult, file: StaticString = #filePath, line: UInt = #line) {
        if let measurement = result.measurement {
            XCTAssertEqual(measurement.color, .red, "an unproven width must not be amber or green", file: file, line: line)
        } else {
            Support.assertNotEvaluated(result, .uncertainWidth, file: file, line: line)
        }
    }

    private func assertEnclosureContains(_ result: RoomClearanceCrosscut.Result, _ value: Double, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertLessThanOrEqual(result.lowerBoundMeters, value, file: file, line: line)
        XCTAssertGreaterThanOrEqual(result.upperBoundMeters, value, file: file, line: line)
    }

    // MARK: Circle center plus radius (VAL-CORE-025)

    /// Counterexample. A center at 69 inches with radius 10 inches has its top at 79 inches. Its stored top is
    /// 2.0066 with a residual of 2.2e-16, so the top is not exact. The oracle says the exact stored width to the
    /// 115 inch face is `nextDown(0.9144)`, which is red. Rounding `center + radius` and then subtracting gave
    /// 0.9144000000000001, which was false amber. The route must now fail closed.
    func testSixtyNineInchCenterCircleToOneFifteenInchFaceIsNeverCertifiedAmber() throws {
        let scene = try Support.room(
            floorHoles: [try faceHole("hole.face", bottomZ: Support.inches(115))],
            columns: [try Support.roundColumn("column.round", centerX: 100, centerZ: 69, diameterInches: 20)]
        )
        let waypoints = try route([(100, 100), (200, 100)])

        let centerUnits = try XCTUnwrap(Oracle.units(Support.inches(69)))
        let radiusUnits = try XCTUnwrap(Oracle.units(Support.inches(10)))
        let faceUnits = try XCTUnwrap(Oracle.units(Support.inches(115)))
        XCTAssertEqual(
            faceUnits - (centerUnits + radiusUnits),
            try XCTUnwrap(Oracle.units(minimumMeters.nextDown)),
            "oracle: the exact stored width is nextDown(0.9144)"
        )

        let result = try crosscut(scene, waypoints)
        XCTAssertLessThan(result.lowerBoundMeters, result.upperBoundMeters, "a rounded circle top keeps its enclosure")
        assertEnclosureContains(result, minimumMeters.nextDown)
        assertRedOrUncertain(try evaluate(scene, waypoints))
    }

    // MARK: Polygon-only subtraction (VAL-CORE-025)

    /// Counterexample. Faces at 1 and 37 inches are polygon edges, with no circle involved. Their exact stored
    /// difference is 0.9144 minus 12 units of 2^-59, a true shortfall. The rounded subtraction gives exactly 0.9144,
    /// which was false amber. The subtraction is not exact, so the route keeps its enclosure and fails closed.
    func testPolygonOneInchAndThirtySevenInchFacesAreShortfallNotAmber() throws {
        let scene = try Support.room(
            includeWalls: false,
            floorHoles: [
                try hole("hole.low", minX: Support.inches(80), maxX: Support.inches(120), minZ: Support.inches(0.5), maxZ: Support.inches(1)),
                try hole("hole.high", minX: Support.inches(80), maxX: Support.inches(120), minZ: Support.inches(37), maxZ: Support.inches(39))
            ]
        )
        let waypoints = try route([(100, 20), (200, 20)])

        XCTAssertEqual(
            try XCTUnwrap(Oracle.difference(Support.inches(37), minus: Support.inches(1))),
            try XCTUnwrap(Oracle.units(minimumMeters)) - 12,
            "oracle: the exact stored difference is 12 units of 2^-59 below 0.9144"
        )

        let result = try crosscut(scene, waypoints)
        XCTAssertLessThan(result.lowerBoundMeters, result.upperBoundMeters, "a rounded polygon subtraction keeps its enclosure")
        assertEnclosureContains(result, minimumMeters.nextDown)
        assertRedOrUncertain(try evaluate(scene, waypoints))
    }

    /// Realistic inch-grid controls at 36, 42, and 48 inches, from seven starting heights, which is 21 cases. The exact
    /// stored width of each case is the oracle's `difference`, and its band is decided by exact comparison with the
    /// canonical thresholds. A case the engine evaluates must band as that exact width, at the exact width's rounding. A
    /// case the engine does not evaluate must report `uncertainWidth`. A rounded subtraction that lands in a different band
    /// than the exact width is a rounded-disagreement case, and it must fail closed.
    ///
    /// Under exact stored-width signs, eight cases are evaluated and thirteen are genuinely uncertain, and four cases have a
    /// rounded band that the exact width does not share. The two-exact-endpoint margin rule applies only to a non-exact
    /// resolution, so these grid faces do not depend on it. Its direct controls are in
    /// `RoomClearanceSquaredLengthCertificateTests`. No case may be amber or red on a rounded subtraction alone.
    func testInchGridPolygonFacesBandExactlyOrFailClosedAtEveryThreshold() throws {
        let thresholds: [(inches: Double, label: String)] = [(36, "36"), (42, "42"), (48, "48")]
        var evaluatedCases = 0
        var uncertainCases = 0
        var roundedDisagreementCases = 0
        for threshold in thresholds {
            for start in [1.0, 2, 3, 5, 8, 13, 21] {
                let lowerZ = try Support.inches(start)
                let upperZ = try Support.inches(start + threshold.inches)
                let measured = upperZ - lowerZ
                let scene = try Support.room(
                    includeWalls: false,
                    floorHoles: [
                        try hole("hole.low", minX: Support.inches(80), maxX: Support.inches(120), minZ: Support.inches(start / 2), maxZ: lowerZ),
                        try hole("hole.high", minX: Support.inches(80), maxX: Support.inches(120), minZ: upperZ, maxZ: upperZ + Support.inches(2))
                    ]
                )
                let middleZ = try Support.inches(start + threshold.inches / 2)
                let waypoints = [
                    RoomArchitecturalPlanPoint(x: try Support.inches(100), z: middleZ),
                    RoomArchitecturalPlanPoint(x: try Support.inches(200), z: middleZ)
                ]
                let label = "\(threshold.label) inches from \(start) inches"
                let result = try evaluate(scene, waypoints)

                // The exact band comes from the exact stored difference. The rounded band comes from the rounded subtraction.
                // A case where they differ is a rounded disagreement, and no rounded band may decide it.
                let exactUnits = Oracle.difference(upperZ, minus: lowerZ)
                let exactBand = exactUnits.flatMap { Oracle.band(exactWidth: $0) }
                let roundedBand = Oracle.units(measured).flatMap { Oracle.band(exactWidth: $0) }
                if exactBand != roundedBand {
                    roundedDisagreementCases += 1
                }
                if let measurement = result.measurement {
                    evaluatedCases += 1
                    let band = try XCTUnwrap(exactBand, "\(label): an evaluated width must have an exact band")
                    let expected: (color: RoomClearanceColor, label: RoomClearanceLabel)
                    switch band {
                    case .red: expected = (.red, .minimumFailure)
                    case .amberMinimum: expected = (.amber, .minimumCompliant)
                    case .amberWarning: expected = (.amber, .warning)
                    case .green: expected = (.green, .optimal)
                    }
                    XCTAssertEqual(measurement.measuredMeters, measured, accuracy: 2e-15, label)
                    XCTAssertEqual(measurement.color, expected.color, label)
                    XCTAssertEqual(measurement.label, expected.label, label)
                } else {
                    uncertainCases += 1
                    Support.assertNotEvaluated(result, .uncertainWidth)
                }
            }
        }
        XCTAssertEqual(evaluatedCases, 8, "exact stored-width signs certify eight of the 21 grid cases")
        XCTAssertEqual(uncertainCases, 13, "thirteen grid cases are genuinely uncertain and fail closed")
        XCTAssertEqual(roundedDisagreementCases, 4, "four grid cases have a rounded band that the exact width does not share")
    }

    // MARK: Overlapping circles (VAL-CORE-026)

    /// Identity counterexample. The far column's top is exactly 0.85 m. The near column's center is one ulp higher, so
    /// its top is 0.8500000000000001 m, and the two circles overlap. The chord endpoint lies on both boundaries within
    /// tolerance, so no single circle owns it. The route must fail closed, and it must not depend on column order.
    func testOverlappingCircleEndpointFailsClosedInBothColumnOrders() throws {
        let far = try Support.roundColumn(
            "column.far",
            centerMeters: RoomArchitecturalPlanPoint(x: Support.inches(100), z: 0.6),
            diameterMeters: 0.5
        )
        let near = try Support.roundColumn(
            "column.near",
            centerMeters: RoomArchitecturalPlanPoint(x: Support.inches(100), z: 0.6000000000000001),
            diameterMeters: 0.5
        )
        let edgeZ = 1.7644
        let edgeHole = try hole("hole.edge", minX: Support.inches(80), maxX: Support.inches(120), minZ: edgeZ, maxZ: edgeZ + Support.inches(2))

        let farTopUnits = try XCTUnwrap(Oracle.units(0.6)) + XCTUnwrap(Oracle.units(0.25))
        XCTAssertEqual(try XCTUnwrap(Oracle.difference(edgeZ, minus: 0.85)), try XCTUnwrap(Oracle.units(minimumMeters)), "oracle: far top gives 0.9144")
        XCTAssertEqual(farTopUnits, try XCTUnwrap(Oracle.units(0.85)))
        XCTAssertEqual(
            try XCTUnwrap(Oracle.difference(edgeZ, minus: 0.8500000000000001)),
            try XCTUnwrap(Oracle.units(minimumMeters.nextDown)),
            "oracle: near top gives nextDown(0.9144)"
        )

        let waypoints = try route([(100, 60), (200, 60)])
        let forward = try Support.room(floorHoles: [edgeHole], columns: [far, near])
        let reversed = try Support.room(floorHoles: [edgeHole], columns: [near, far])

        Support.assertNotEvaluated(try evaluate(forward, waypoints), .uncertainWidth)
        Support.assertNotEvaluated(try evaluate(reversed, waypoints), .uncertainWidth)
        XCTAssertEqual(
            try crosscut(forward, waypoints),
            try crosscut(reversed, waypoints),
            "the column order must not change the enclosure or owners"
        )
    }

    /// Near-circle-only control. With one column, the chord's top is unique and its residuals are zero, so the
    /// exact stored width `nextDown(0.9144)` is red with no enclosure.
    func testNearCircleOnlyControlIsExactRed() throws {
        let near = try Support.roundColumn(
            "column.near",
            centerMeters: RoomArchitecturalPlanPoint(x: Support.inches(100), z: 0.6000000000000001),
            diameterMeters: 0.5
        )
        let scene = try Support.room(floorHoles: [try faceHole("hole.edge", bottomZ: 1.7644)], columns: [near])
        let waypoints = try route([(100, 60), (200, 60)])

        let result = try crosscut(scene, waypoints)
        XCTAssertEqual(result.lengthMeters, minimumMeters.nextDown)
        XCTAssertEqual(result.lowerBoundMeters, minimumMeters.nextDown)
        XCTAssertEqual(result.upperBoundMeters, minimumMeters.nextDown)
        let measurement = try XCTUnwrap(try evaluate(scene, waypoints).measurement)
        XCTAssertEqual(measurement.color, .red)
        XCTAssertEqual(measurement.label, .minimumFailure)
    }

    /// Far-circle-only control. The far column's top is exactly 0.85, so the stored width is exactly 0.9144 and amber.
    func testFarCircleOnlyControlIsExactAmber() throws {
        let far = try Support.roundColumn(
            "column.far",
            centerMeters: RoomArchitecturalPlanPoint(x: Support.inches(100), z: 0.6),
            diameterMeters: 0.5
        )
        let scene = try Support.room(floorHoles: [try faceHole("hole.edge", bottomZ: 1.7644)], columns: [far])
        let waypoints = try route([(100, 60), (200, 60)])

        let result = try crosscut(scene, waypoints)
        XCTAssertEqual(result.lengthMeters, minimumMeters)
        XCTAssertEqual(result.lowerBoundMeters, minimumMeters)
        XCTAssertEqual(result.upperBoundMeters, minimumMeters)
        let measurement = try XCTUnwrap(try evaluate(scene, waypoints).measurement)
        XCTAssertEqual(measurement.color, .amber)
        XCTAssertEqual(measurement.label, .minimumCompliant)
    }

    /// Conflicting circles keep the polygon endpoint, and that endpoint is no longer certified exact. Two identical
    /// columns have bottoms at 1.7644 m, one ulp above the edge at 1.7643999999999997 m. Both meet the edge endpoint on the
    /// candidate axis with a nonzero residual, so the endpoint carries no exact provenance. The stored width
    /// 0.9143999999999998 m is a true shortfall, but the enclosure must span the edge point and both circle extents, and it
    /// contains the 0.9144 threshold. The route is therefore uncertain, never red or amber on a rounded value.
    func testAmbiguousCirclesNeverOverrideExactPolygonEdgeProvenance() throws {
        let edgeZ = 1.7643999999999997
        let nearCenter = RoomArchitecturalPlanPoint(x: try Support.inches(100), z: 1.8144)
        let nearA = try Support.roundColumn("column.nearA", centerMeters: nearCenter, diameterMeters: 0.1)
        let nearB = try Support.roundColumn("column.nearB", centerMeters: nearCenter, diameterMeters: 0.1)
        let far = try Support.roundColumn(
            "column.far",
            centerMeters: RoomArchitecturalPlanPoint(x: Support.inches(100), z: 0.6),
            diameterMeters: 0.5
        )
        let scene = try Support.room(
            floorHoles: [try hole("hole.edge", minX: Support.inches(80), maxX: Support.inches(120), minZ: edgeZ, maxZ: edgeZ + Support.inches(2))],
            columns: [far, nearA, nearB]
        )
        let waypoints = try route([(100, 60), (200, 60)])
        let width = 0.9143999999999998

        XCTAssertEqual(try XCTUnwrap(Oracle.difference(edgeZ, minus: 0.85)), try XCTUnwrap(Oracle.units(width)))
        let result = try crosscut(scene, waypoints)
        XCTAssertEqual(result.lengthMeters, width, "stored width")
        XCTAssertLessThan(result.lowerBoundMeters, result.upperBoundMeters, "the conflict widens the enclosure")
        XCTAssertLessThanOrEqual(result.lowerBoundMeters, width, "lower enclosure contains the exact width")
        XCTAssertGreaterThanOrEqual(result.upperBoundMeters, width, "upper enclosure contains the exact width")
        XCTAssertLessThan(result.lowerBoundMeters, 0.9144, "the enclosure reaches below the threshold")
        XCTAssertGreaterThanOrEqual(result.upperBoundMeters, 0.9144, "the enclosure reaches the threshold")
        XCTAssertTrue(result.segment.start.z == edgeZ || result.segment.end.z == edgeZ, "the polygon endpoint is kept")
        Support.assertNotEvaluated(try evaluate(scene, waypoints), .uncertainWidth)
    }

    // MARK: Focused arithmetic gates

    private func owner(_ name: String) throws -> RoomClearanceObstructionID {
        try Support.obstruction(.column, name)
    }

    private func circle(_ name: String, z: Double, radius: Double) throws -> RoomClearanceShape {
        .circle(center: RoomArchitecturalPlanPoint(x: try Support.inches(100), z: z), radius: radius, owner: try owner(name))
    }

    /// A horizontal polygon whose bottom edge runs from `minX` to `maxX` at `z`.
    private func horizontalEdge(_ name: String, minX: Double, maxX: Double, z: Double) throws -> RoomClearanceShape {
        let id = try Support.obstruction(.floorHole, name)
        let corners = [
            RoomArchitecturalPlanPoint(x: minX, z: z),
            RoomArchitecturalPlanPoint(x: maxX, z: z),
            RoomArchitecturalPlanPoint(x: maxX, z: z + 0.01),
            RoomArchitecturalPlanPoint(x: minX, z: z + 0.01)
        ]
        return .polygon(corners: corners, edgeOwners: Array(repeating: id, count: corners.count), owner: id)
    }

    private func isExact(_ first: RoomArchitecturalPlanPoint, _ second: RoomArchitecturalPlanPoint, _ shapes: [RoomClearanceShape]) -> Bool {
        RoomClearanceCrosscut.resolvedAxisChord(
            RoomClearanceCrosscut.Connector(first: first, second: second),
            shapes: shapes
        ).isExact
    }

    private func point(_ x: Double, _ z: Double) -> RoomArchitecturalPlanPoint {
        RoomArchitecturalPlanPoint(x: x, z: z)
    }

    /// Gate: a circle endpoint is exact only when `center ± radius` has a zero compensated residual. Center 1.7526
    /// with radius 0.254 rounds to 2.0066 with a nonzero residual. Center 0.6 with radius 0.25 is exact.
    func testCircleReconstructionRequiresZeroResidualForCenterPlusRadius() throws {
        let inexactCenter = try Support.inches(69)
        let radius = try Support.inches(10)
        let inexactTop = inexactCenter + radius
        let inexact = [
            try circle("column.round", z: inexactCenter, radius: radius),
            try horizontalEdge("hole.face", minX: try Support.inches(80), maxX: try Support.inches(120), z: try Support.inches(115))
        ]
        XCTAssertFalse(isExact(
            point(try Support.inches(100), inexactTop),
            point(try Support.inches(100), try Support.inches(115)),
            inexact
        ), "a rounded center plus radius is not exact")

        let exact = [
            try circle("column.round", z: 0.6, radius: 0.25),
            try horizontalEdge("hole.face", minX: try Support.inches(80), maxX: try Support.inches(120), z: 1.7644)
        ]
        XCTAssertTrue(isExact(point(try Support.inches(100), 0.85), point(try Support.inches(100), 1.7644), exact))
    }

    /// Gate: a circle endpoint is reconstructed only from one unique matching circle. Both orders decline when two circles
    /// match, and a single matching circle is exact.
    func testCircleReconstructionDeclinesMultipleMatchesInEitherOrder() throws {
        let first = try circle("column.a", z: 0.6, radius: 0.25)
        let second = try circle("column.b", z: 0.6000000000000001, radius: 0.25)
        let edge = try horizontalEdge("hole.edge", minX: try Support.inches(80), maxX: try Support.inches(120), z: 1.7644)
        let top = point(try Support.inches(100), 0.85)
        let bottom = point(try Support.inches(100), 1.7644)

        XCTAssertFalse(isExact(top, bottom, [first, second, edge]), "two matches decline reconstruction")
        XCTAssertFalse(isExact(top, bottom, [second, first, edge]), "the order of matches must not change the decision")
        XCTAssertTrue(isExact(top, bottom, [first, edge]), "one unique match is exact")
        XCTAssertTrue(isExact(top, bottom, [second, edge]), "one unique match is exact")
    }

    /// Gate: a polygon-only axis chord is exact only when its free-coordinate subtraction has a zero residual. Faces at 1
    /// and 37 inches round to 0.9144 with a nonzero residual. Faces at 0.85 and 1.7644 subtract exactly.
    func testPolygonOnlySubtractionMustBeExact() throws {
        let inexact = [
            try horizontalEdge("hole.low", minX: try Support.inches(80), maxX: try Support.inches(120), z: try Support.inches(1)),
            try horizontalEdge("hole.high", minX: try Support.inches(80), maxX: try Support.inches(120), z: try Support.inches(37))
        ]
        XCTAssertFalse(isExact(
            point(try Support.inches(100), try Support.inches(1)),
            point(try Support.inches(100), try Support.inches(37)),
            inexact
        ), "a rounded subtraction is not exact")

        let exact = [
            try horizontalEdge("hole.low", minX: try Support.inches(80), maxX: try Support.inches(120), z: 0.85),
            try horizontalEdge("hole.high", minX: try Support.inches(80), maxX: try Support.inches(120), z: 1.7644)
        ]
        XCTAssertTrue(isExact(point(try Support.inches(100), 0.85), point(try Support.inches(100), 1.7644), exact))
    }

    /// Gate: a chord has no transverse component. The two fixed coordinates must be identical, not merely within tolerance.
    func testFixedCoordinatesMustMatchExactly() throws {
        let shapes = [
            try horizontalEdge("hole.low", minX: 2.0, maxX: 3.0, z: 0.85),
            try horizontalEdge("hole.high", minX: 2.0, maxX: 3.0, z: 1.7644)
        ]
        let x = try Support.inches(100)
        XCTAssertFalse(isExact(point(x, 0.85), point(x.nextUp, 1.7644), shapes), "a one-ulp transverse component is not exact")
        XCTAssertTrue(isExact(point(x, 0.85), point(x, 1.7644), shapes))
    }

    /// Gate: a polygon endpoint that a circle on the axis meets with a nonzero residual is never certified exact. The
    /// endpoint keeps its polygon coordinate, and the chord has no exact-provenance privilege.
    func testExactPolygonEndpointIsNotOverriddenByAmbiguousCircles() throws {
        let edgeZ = 1.7644
        let shapes: [RoomClearanceShape] = [
            try circle("column.far", z: 0.6, radius: 0.25),
            try circle("column.nearA", z: 1.8144, radius: 0.05),
            try circle("column.nearB", z: 1.8144, radius: 0.05),
            try horizontalEdge("hole.edge", minX: 2.0, maxX: 3.0, z: edgeZ)
        ]
        let x = try Support.inches(100)
        let polygonPoint = point(x, edgeZ)
        let resolution = RoomClearanceCrosscut.resolvedAxisChord(
            RoomClearanceCrosscut.Connector(first: point(x, 0.85), second: polygonPoint),
            shapes: shapes
        )
        XCTAssertFalse(resolution.isExact, "a residual circle on the axis leaves the chord uncertified")
        XCTAssertFalse(resolution.hasExactProvenance, "the polygon endpoint loses its exact provenance")
        XCTAssertTrue(resolution.hasConflictingCircle)
        XCTAssertEqual(resolution.second, polygonPoint, "the polygon endpoint must not be replaced by a circle point")
    }

    /// Gate: one exact circle that sits one ulp from a polygon edge conflicts with it. The circle's top is `edgeZ.nextUp`,
    /// and its `center + radius` is exact, so it differs from the edge point that it meets within `rootUncertainty`. The
    /// edge keeps its stored coordinate, and the chord has no exact provenance.
    func testSingleExactCircleCannotRebindPolygonEdgeOneUlpAway() throws {
        let topZ = 0.85
        let edgeZ = 1.7644
        let x = try Support.inches(100)
        let shapes: [RoomClearanceShape] = [
            try horizontalEdge("hole.top", minX: 2.0, maxX: 3.0, z: topZ),
            try horizontalEdge("hole.edge", minX: 2.0, maxX: 3.0, z: edgeZ),
            try circle("column.single", z: edgeZ.nextUp - 0.25, radius: 0.25)
        ]
        let resolution = RoomClearanceCrosscut.resolvedAxisChord(
            RoomClearanceCrosscut.Connector(first: point(x, topZ), second: point(x, edgeZ)),
            shapes: shapes
        )
        XCTAssertTrue(resolution.hasConflictingCircle, "the circle conflicts with the edge endpoint")
        XCTAssertFalse(resolution.hasExactProvenance, "a conflicting circle removes exact provenance")
        XCTAssertFalse(resolution.isExact)
        XCTAssertEqual(resolution.second.z, edgeZ, "the exact polygon edge keeps its stored coordinate")
    }
}
