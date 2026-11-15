import Foundation
import XCTest
@testable import RoomScanCore

/// Mixed circle/polygon and non-axis enclosure gates (VAL-CORE-025, VAL-CORE-026; M1R3-B3 and M1R3-B4).
///
/// Axis expectations come from `RoomClearanceExactOracle` in 2^-59 units. Diagonal expectations come from
/// `RoomClearanceSquaredLengthOracle`, which compares exact squared lengths. Every design checks its own oracle
/// preconditions first, so a mis-built or off-grid setup fails here instead of expecting an uncertain result.
final class RoomClearanceMixedBoundaryEnclosureTests: XCTestCase {
    typealias Support = RoomClearanceTestSupport
    typealias Oracle = RoomClearanceExactOracle
    typealias Squared = RoomClearanceSquaredLengthOracle

    private let minimumMeters = 0.9144
    private let warningMeters = 1.0668
    private let optimalMeters = 1.2192
    /// One 2^-56 m step, a power of two. It moves a conflicting circle's exact boundary off the face by a residual that
    /// no stored double near one meter can hold, yet that boundary lies on the 2^-59 oracle grid.
    private let residual = 0x1p-56

    private enum Orientation: CaseIterable {
        /// The chord runs along z at x = 100 inches.
        case alongZ
        /// The chord runs along x at z = 100 inches.
        case alongX
    }

    private enum AxisKind: CaseIterable {
        case polygonPair
        case circlePair
        case exactEqualMixed
        case conflictInward
        case conflictOutward
    }

    private struct AxisDesign {
        let threshold: Double
        let offset: Double
        let orientation: Orientation
        let fixed: Double
        /// The lower obstacle's top, the chord's lower coordinate. It is exact in the oracle.
        let top: Double
        /// The upper obstacle's bottom. Its exact difference from `top` is `threshold + offset`.
        let bottom: Double
        let radius: Double
    }

    // MARK: Builders

    private func route(_ waypoints: [(Double, Double)]) throws -> [RoomArchitecturalPlanPoint] {
        waypoints.map { RoomArchitecturalPlanPoint(x: $0.0, z: $0.1) }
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

    private func expectedBand(_ band: Oracle.Band) -> (color: RoomClearanceColor, label: RoomClearanceLabel) {
        switch band {
        case .red: return (.red, .minimumFailure)
        case .amberMinimum: return (.amber, .minimumCompliant)
        case .amberWarning: return (.amber, .warning)
        case .green: return (.green, .optimal)
        }
    }

    // MARK: Assertions

    /// The exact width, in units, must lie inside the enclosure. Bounds are doubles, so they are on the grid.
    private func assertEnclosure(
        _ enclosure: RoomClearanceCrosscut.Result,
        containsUnits exact: Int64,
        _ message: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let lower = try XCTUnwrap(Oracle.units(enclosure.lowerBoundMeters), "\(message): lower bound off grid", file: file, line: line)
        let upper = try XCTUnwrap(Oracle.units(enclosure.upperBoundMeters), "\(message): upper bound off grid", file: file, line: line)
        XCTAssertLessThanOrEqual(lower, exact, "\(message): lower bound excludes the exact width", file: file, line: line)
        XCTAssertLessThanOrEqual(exact, upper, "\(message): upper bound excludes the exact width", file: file, line: line)
    }

    /// Checks one axis chord against the oracle. An evaluated result must band as the exact width. An uncertain result
    /// must enclose the exact width, and it must not band at all.
    private func assertAxisOracle(
        _ scene: RoomArchitecturalScene,
        _ waypoints: [RoomArchitecturalPlanPoint],
        exactUnits: Int64,
        expectUncertain: Bool,
        _ message: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let result = try evaluate(scene, waypoints)
        let enclosure = try crosscut(scene, waypoints)
        try assertEnclosure(enclosure, containsUnits: exactUnits, message, file: file, line: line)
        if expectUncertain {
            Support.assertNotEvaluated(result, .uncertainWidth, file: file, line: line)
        } else {
            let measurement = try XCTUnwrap(result.measurement, "\(message): expected an evaluated band, got \(result.outcome)", file: file, line: line)
            let band = try XCTUnwrap(Oracle.band(exactWidth: exactUnits), "\(message): exact width off grid", file: file, line: line)
            let expected = expectedBand(band)
            XCTAssertEqual(measurement.color, expected.color, message, file: file, line: line)
            XCTAssertEqual(measurement.label, expected.label, message, file: file, line: line)
        }
    }

    /// Checks one diagonal chord against exact squared comparisons. `exactSign` is the oracle's sign of the exact
    /// squared length minus the threshold squared, and `straddles` requires the enclosure to contain the threshold.
    private func assertDiagonalOracle(
        _ scene: RoomArchitecturalScene,
        _ waypoints: [RoomArchitecturalPlanPoint],
        lower: RoomArchitecturalPlanPoint,
        upper: RoomArchitecturalPlanPoint,
        threshold: Double,
        exactSign: Int,
        expectUncertain: Bool,
        _ message: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        XCTAssertEqual(Squared.compare(from: lower, to: upper, withBound: threshold), exactSign, "oracle: \(message)", file: file, line: line)
        let result = try evaluate(scene, waypoints)
        let enclosure = try crosscut(scene, waypoints)
        let endpoints = [enclosure.segment.start, enclosure.segment.end]
        XCTAssertTrue(endpoints.contains(lower) && endpoints.contains(upper), "\(message): the witness must be the designed chord", file: file, line: line)
        XCTAssertEqual(
            Squared.encloses(from: lower, to: upper, lower: enclosure.lowerBoundMeters, upper: enclosure.upperBoundMeters),
            true,
            "\(message): the enclosure must contain the exact squared length",
            file: file,
            line: line
        )
        if expectUncertain {
            Support.assertNotEvaluated(result, .uncertainWidth, file: file, line: line)
            XCTAssertLessThan(enclosure.lowerBoundMeters, threshold, "\(message): the enclosure must straddle the threshold", file: file, line: line)
            XCTAssertGreaterThanOrEqual(enclosure.upperBoundMeters, threshold, "\(message): the enclosure must straddle the threshold", file: file, line: line)
        } else {
            let measurement = try XCTUnwrap(result.measurement, "\(message): expected an evaluated band, got \(result.outcome)", file: file, line: line)
            let band = try XCTUnwrap(Squared.band(from: lower, to: upper), "\(message): off grid", file: file, line: line)
            let expected = expectedBand(band)
            XCTAssertEqual(measurement.color, expected.color, message, file: file, line: line)
            XCTAssertEqual(measurement.label, expected.label, message, file: file, line: line)
        }
    }

    // MARK: M1R3-B3 flush circle on the inch grid

    /// M1R3-B3 counterexample. The lower face's top is 32 inches. The upper face's bottom is 80 inches, and a flush
    /// column's bottom is 80 inches too, but its stored `center - radius` lies 2.8e-17 m below that face. The exact
    /// stored width is slightly below 1.2192, so the route must fail closed, with no green band.
    func testFlushCircleFortyEightInchCounterexampleFailsClosedNotGreen() throws {
        try assertFlushCircle(
            lowTopInches: 32,
            upperBottomInches: 80,
            centerInches: 88.125,
            diameterInches: 16.25,
            threshold: optimalMeters,
            exactBand: .amberWarning
        )
    }

    /// The 42-inch counterpart keeps the 48-inch lower face and the 16.25-inch column, with the upper face at 74 inches.
    /// Its exact width is 1.0668 minus 2.8e-17, which is minimum-compliant, so it must never be amber on the warning
    /// band. It fails closed. This is a guard, not a pre-feature red control: at HEAD cb1dc2c the circle connector
    /// lands one ulp below the stored face coordinate, so HEAD already returns uncertainWidth here. The 42-inch
    /// wrong-label red controls are the 3-4-5 diagonal and the outward-conflict matrix cells.
    func testFlushCircleFortyTwoInchCounterpartCannotBeAmberWarning() throws {
        try assertFlushCircle(
            lowTopInches: 32,
            upperBottomInches: 74,
            centerInches: 82.125,
            diameterInches: 16.25,
            threshold: warningMeters,
            exactBand: .amberMinimum
        )
    }

    private func assertFlushCircle(
        lowTopInches: Double,
        upperBottomInches: Double,
        centerInches: Double,
        diameterInches: Double,
        threshold: Double,
        exactBand: Oracle.Band
    ) throws {
        let lowTop = try Support.inches(lowTopInches)
        let upperBottom = try Support.inches(upperBottomInches)
        let lowerFace = try hole("hole.low", minX: Support.inches(80), maxX: Support.inches(120), minZ: Support.inches(16), maxZ: lowTop)
        let upperFace = try hole("hole.upper", minX: Support.inches(80), maxX: Support.inches(120), minZ: upperBottom, maxZ: upperBottom + Support.inches(2))
        let column = try Support.roundColumn("column.flush", centerX: 100, centerZ: centerInches, diameterInches: diameterInches)
        let waypoints = try route([(try Support.inches(100), try Support.inches(56)), (try Support.inches(200), try Support.inches(56))])

        let centerUnits = try XCTUnwrap(Oracle.units(try Support.inches(centerInches)))
        let radiusUnits = try XCTUnwrap(Oracle.units(try Support.inches(diameterInches) / 2))
        let bottomUnits = try XCTUnwrap(Oracle.units(upperBottom))
        let lowTopUnits = try XCTUnwrap(Oracle.units(lowTop))
        XCTAssertEqual(bottomUnits - (centerUnits - radiusUnits), 16, "oracle: the flush column bottom is 16 units below the face")
        let exactUnits = centerUnits - radiusUnits - lowTopUnits
        XCTAssertEqual(Oracle.band(exactWidth: exactUnits), exactBand, "oracle: the exact stored band")

        let forward = try Support.room(includeWalls: false, floorHoles: [lowerFace, upperFace], columns: [column])
        let reversed = try Support.room(includeWalls: false, floorHoles: [upperFace, lowerFace], columns: [column])
        for (scene, order) in [(forward, "forward"), (reversed, "reversed")] {
            let result = try evaluate(scene, waypoints)
            let enclosure = try crosscut(scene, waypoints)
            XCTAssertLessThan(enclosure.lowerBoundMeters, threshold, "\(order): lower < threshold")
            XCTAssertGreaterThanOrEqual(enclosure.upperBoundMeters, threshold, "\(order): upper >= threshold")
            try assertEnclosure(enclosure, containsUnits: exactUnits, "\(order) flush circle")
            Support.assertNotEvaluated(result, .uncertainWidth)
        }
    }

    // MARK: M1R3-B4 non-axis diagonals

    /// M1R3-B4. A 3-4-5 diagonal scaled to 48 inches, with decimal-inch corners. Its exact squared length is below
    /// 1.2192 squared by 1.08e-16 m², while the rounded hypot equals 1.2192. The route must fail closed.
    func testDecimalThreeFourFiveDiagonalFailsClosedBelowFortyEightInches() throws {
        try assertDecimalDiagonal(
            lowerX: 40.125,
            lowerZ: 20.125,
            upperX: 68.925,
            upperZ: 58.525,
            threshold: optimalMeters,
            exactSign: -1,
            label: "48 inch decimal 3-4-5"
        )
    }

    /// The same 3-4-5 construction scaled to 42 inches. Its exact squared length is below 1.0668 squared by 1.9e-16 m².
    func testDecimalThreeFourFiveDiagonalFailsClosedBelowFortyTwoInches() throws {
        try assertDecimalDiagonal(
            lowerX: 40.125,
            lowerZ: 20.125,
            upperX: 65.325,
            upperZ: 53.725,
            threshold: warningMeters,
            exactSign: -1,
            label: "42 inch decimal 3-4-5"
        )
    }

    private func assertDecimalDiagonal(
        lowerX: Double,
        lowerZ: Double,
        upperX: Double,
        upperZ: Double,
        threshold: Double,
        exactSign: Int,
        label: String
    ) throws {
        let lower = RoomArchitecturalPlanPoint(x: try Support.inches(lowerX), z: try Support.inches(lowerZ))
        let upper = RoomArchitecturalPlanPoint(x: try Support.inches(upperX), z: try Support.inches(upperZ))
        XCTAssertEqual(hypot(upper.x - lower.x, upper.z - lower.z), threshold, "\(label): the rounded hypot equals the threshold")
        let scene = try Support.room(includeWalls: false, floorHoles: [
            try hole("hole.a", minX: Support.inches(10), maxX: lower.x, minZ: Support.inches(5), maxZ: lower.z),
            try hole("hole.b", minX: upper.x, maxX: Support.inches(230), minZ: upper.z, maxZ: Support.inches(115))
        ])
        let middle = (lower.z + upper.z) / 2
        let waypoints = try [RoomArchitecturalPlanPoint(x: Support.inches(5), z: middle), RoomArchitecturalPlanPoint(x: Support.inches(235), z: middle)]
        try assertDiagonalOracle(
            scene,
            waypoints,
            lower: lower,
            upper: upper,
            threshold: threshold,
            exactSign: exactSign,
            expectUncertain: true,
            label
        )
    }

    /// Canonical-meter controls at 48 inches. Both corners are ulp-nudged canonical doubles. The rounded-up control has
    /// an exact squared length above the threshold, and the rounded-down control has one below it. Both round `hypot`
    /// to exactly 1.2192, and both must fail closed rather than band on the rounded value.
    func testCanonicalMeterRoundedUpAndDownDiagonalControlsFailClosed() throws {
        let lower = RoomArchitecturalPlanPoint(x: try Support.inches(40.125), z: try Support.inches(20.125))
        let up = RoomArchitecturalPlanPoint(x: 1.7506949999999915, z: 1.4865350000000066)
        let down = RoomArchitecturalPlanPoint(x: 1.7506949999999912, z: 1.4865350000000066)
        for (corner, sign, label) in [(up, 1, "rounded up"), (down, -1, "rounded down")] {
            let scene = try Support.room(includeWalls: false, floorHoles: [
                try hole("hole.a", minX: Support.inches(10), maxX: lower.x, minZ: Support.inches(5), maxZ: lower.z),
                try hole("hole.b", minX: corner.x, maxX: Support.inches(230), minZ: corner.z, maxZ: Support.inches(115))
            ])
            let middle = (lower.z + corner.z) / 2
            let waypoints = try [RoomArchitecturalPlanPoint(x: Support.inches(5), z: middle), RoomArchitecturalPlanPoint(x: Support.inches(235), z: middle)]
            XCTAssertEqual(hypot(corner.x - lower.x, corner.z - lower.z), optimalMeters, "\(label): rounded hypot equals the threshold")
            try assertDiagonalOracle(
                scene,
                waypoints,
                lower: lower,
                upper: corner,
                threshold: optimalMeters,
                exactSign: sign,
                expectUncertain: true,
                "48 inch canonical \(label)"
            )
        }
    }

    // MARK: Axis mixed-boundary matrix at 36, 42, and 48 inches

    private func point(_ along: Double, _ design: AxisDesign) -> RoomArchitecturalPlanPoint {
        switch design.orientation {
        case .alongZ: return RoomArchitecturalPlanPoint(x: design.fixed, z: along)
        case .alongX: return RoomArchitecturalPlanPoint(x: along, z: design.fixed)
        }
    }

    /// Faces span 15 inches on each side of the fixed coordinate, so they never touch a room wall.
    private func face(_ name: String, low: Double, high: Double, _ design: AxisDesign) throws -> RoomArchitecturalFootprintHole {
        let half = try Support.inches(15)
        switch design.orientation {
        case .alongZ:
            return try hole(name, minX: design.fixed - half, maxX: design.fixed + half, minZ: low, maxZ: high)
        case .alongX:
            return try hole(name, minX: low, maxX: high, minZ: design.fixed - half, maxZ: design.fixed + half)
        }
    }

    private func column(_ name: String, center: Double, radius: Double, _ design: AxisDesign) throws -> RoomArchitecturalColumn {
        try Support.roundColumn(name, centerMeters: point(center, design), diameterMeters: 2 * radius)
    }

    /// The upper circle. Its center is `bottom + radius`, so the exact boundary `center - radius` is `bottom + offset`
    /// when the radius is `radius - offset`. The boundary is checked on the oracle grid before the scene is built.
    private func upperCircle(_ design: AxisDesign, boundary offset: Double) throws -> RoomArchitecturalColumn {
        let center = design.bottom + design.radius
        let radius = design.radius - offset
        let centerUnits = try XCTUnwrap(Oracle.units(center), "oracle: upper circle center is on the grid")
        let radiusUnits = try XCTUnwrap(Oracle.units(radius), "oracle: upper circle radius is on the grid")
        XCTAssertEqual(
            centerUnits - radiusUnits,
            try XCTUnwrap(Oracle.units(design.bottom)) + (try XCTUnwrap(Oracle.units(offset))),
            "oracle: upper circle boundary is bottom + \(offset) exactly"
        )
        return try column("column.upper", center: center, radius: radius, design)
    }

    private func lowerFace(_ design: AxisDesign) throws -> RoomArchitecturalFootprintHole {
        try face("hole.lower", low: design.top - Support.inches(2), high: design.top, design)
    }

    private func upperFace(_ bottom: Double, _ design: AxisDesign) throws -> RoomArchitecturalFootprintHole {
        try face("hole.upper", low: bottom, high: bottom + Support.inches(2), design)
    }

    private func axisScene(_ kind: AxisKind, _ design: AxisDesign, reversed: Bool) throws -> RoomArchitecturalScene {
        let lowerCircle = try column("column.lower", center: design.top - design.radius, radius: design.radius, design)
        var holes: [RoomArchitecturalFootprintHole] = []
        var columns: [RoomArchitecturalColumn] = []
        switch kind {
        case .polygonPair:
            holes = [try lowerFace(design), try upperFace(design.bottom, design)]
        case .circlePair:
            columns = [lowerCircle, try upperCircle(design, boundary: 0)]
        case .exactEqualMixed:
            holes = [try upperFace(design.bottom, design)]
            columns = [lowerCircle, try upperCircle(design, boundary: 0)]
        case .conflictInward:
            holes = [try lowerFace(design), try upperFace(design.bottom, design)]
            columns = [try upperCircle(design, boundary: residual)]
        case .conflictOutward:
            holes = [try lowerFace(design), try upperFace(design.bottom, design)]
            columns = [try upperCircle(design, boundary: -residual)]
        }
        if reversed {
            holes.reverse()
            columns.reverse()
        }
        return try Support.room(includeWalls: false, floorHoles: holes, columns: columns)
    }

    /// The exact minimum width of each kind, in units. An outward conflict's circle boundary lies one residual below the
    /// face's bottom, and the polygon chord through that point is inside the circle, so the circle chord is the true
    /// minimum. Every other kind is bounded by the face chord at `bottom - top`. An inward circle lies beyond the face
    /// chord, and parallel face edges give the same width at every coordinate.
    private func exactUnits(_ kind: AxisKind, _ design: AxisDesign) throws -> Int64 {
        let width = try XCTUnwrap(Oracle.difference(design.bottom, minus: design.top))
        guard kind == .conflictOutward else {
            return width
        }
        return width - (try XCTUnwrap(Oracle.units(residual)))
    }

    private func axisWaypoints(_ design: AxisDesign) throws -> [RoomArchitecturalPlanPoint] {
        let middle = (design.top + design.bottom) / 2
        switch design.orientation {
        case .alongZ:
            return [RoomArchitecturalPlanPoint(x: try Support.inches(70), z: middle), RoomArchitecturalPlanPoint(x: try Support.inches(130), z: middle)]
        case .alongX:
            return [RoomArchitecturalPlanPoint(x: middle, z: try Support.inches(70)), RoomArchitecturalPlanPoint(x: middle, z: try Support.inches(110))]
        }
    }

    /// Every kind at every threshold, in both orientations, with the offset one 2^-20 step below, at, and above.
    /// Exact-equal and circle-circle controls evaluate their exact band at every offset. A conflicting circle sits
    /// one residual off the face. The outward one is the true shorter boundary, so it fails closed when its width
    /// lies at the threshold, and it keeps that boundary in its enclosure. The inward one is never shorter than the
    /// face chord, so its exact band stands. Shape order never changes the result.
    func testAxisMixedBoundaryMatrixMatchesExactOracleInBothOrientations() throws {
        let fixed = try Support.inches(100)
        let radius = 0x1p-7
        let top = 0.0625
        var evaluatedCells = 0
        var uncertainCells = 0
        for threshold in [minimumMeters, warningMeters, optimalMeters] {
            for orientation in Orientation.allCases {
                for offset in [-0x1p-20, 0.0, 0x1p-20] {
                    let bottom = (top + threshold) + offset
                    let design = AxisDesign(
                        threshold: threshold,
                        offset: offset,
                        orientation: orientation,
                        fixed: fixed,
                        top: top,
                        bottom: bottom,
                        radius: radius
                    )
                    let thresholdUnits = try XCTUnwrap(Oracle.units(threshold))
                    let offsetUnits = try XCTUnwrap(Oracle.units(offset))
                    XCTAssertEqual(
                        Oracle.difference(bottom, minus: top),
                        thresholdUnits + offsetUnits,
                        "oracle: the design width is exactly threshold + offset (\(threshold), \(orientation), \(offset))"
                    )
                    // The lower circle's exact top is the face top, so its design is exact by construction.
                    let radiusUnits = try XCTUnwrap(Oracle.units(radius))
                    XCTAssertEqual(try XCTUnwrap(Oracle.units(top - radius)) + radiusUnits, try XCTUnwrap(Oracle.units(top)), "oracle: lower circle top")
                    let waypoints = try axisWaypoints(design)
                    for kind in AxisKind.allCases {
                        let label = "\(threshold) \(orientation) \(kind) offset \(offset)"
                        let uncertain = kind == .conflictOutward && offset == 0
                        try assertAxisOracle(
                            try axisScene(kind, design, reversed: false),
                            waypoints,
                            exactUnits: try exactUnits(kind, design),
                            expectUncertain: uncertain,
                            label
                        )
                        // Reversed shape order must not change the enclosure, owners, or witness.
                        XCTAssertEqual(
                            try crosscut(try axisScene(kind, design, reversed: true), waypoints),
                            try crosscut(try axisScene(kind, design, reversed: false), waypoints),
                            "shape order must not change the result: \(label)"
                        )
                        if uncertain {
                            uncertainCells += 1
                        } else {
                            evaluatedCells += 1
                        }
                    }
                }
            }
        }
        XCTAssertGreaterThan(evaluatedCells, 0, "the matrix must include exact evaluated cells")
        XCTAssertEqual(uncertainCells, 6, "exactly the outward conflicts at each threshold and orientation, at offset zero, fail closed")
    }

    // MARK: Polygon diagonal matrix at 36, 42, and 48 inches

    /// Polygon-polygon diagonals with corners at `(x0, top)` and `(x0 + 0.8 L, top + 0.6 L)`, where `L` is the threshold
    /// plus one of -1e-9, 0, or +1e-9. The 1e-9 steps exceed `rootUncertainty` and must band by the exact squared
    /// comparison. The zero step has an exact length within rounding of the threshold, and must fail closed.
    func testPolygonDiagonalMatrixMatchesSquaredOracleAtEveryThreshold() throws {
        let x0 = try Support.inches(40)
        let top = 0.0625
        for threshold in [minimumMeters, warningMeters, optimalMeters] {
            for offset in [-1e-9, 0.0, 1e-9] {
                let length = threshold + offset
                let lower = RoomArchitecturalPlanPoint(x: x0, z: top)
                let upper = RoomArchitecturalPlanPoint(x: x0 + 0.8 * length, z: top + 0.6 * length)
                let scene = try Support.room(includeWalls: false, floorHoles: [
                    try hole("hole.lower", minX: x0 - Support.inches(30), maxX: x0, minZ: top - Support.inches(2), maxZ: top),
                    try hole("hole.upper", minX: upper.x, maxX: upper.x + Support.inches(30), minZ: upper.z, maxZ: upper.z + Support.inches(2))
                ])
                let middle = (top + upper.z) / 2
                let waypoints = try [
                    RoomArchitecturalPlanPoint(x: x0 - Support.inches(20), z: middle),
                    RoomArchitecturalPlanPoint(x: upper.x + Support.inches(20), z: middle)
                ]
                let sign = Squared.compare(from: lower, to: upper, withBound: threshold) ?? 0
                try assertDiagonalOracle(
                    scene,
                    waypoints,
                    lower: lower,
                    upper: upper,
                    threshold: threshold,
                    exactSign: sign,
                    expectUncertain: offset == 0,
                    "polygon diagonal \(threshold) offset \(offset)"
                )
            }
        }
    }
}
