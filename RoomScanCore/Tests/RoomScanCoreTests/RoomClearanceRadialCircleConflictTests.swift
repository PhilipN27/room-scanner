import Foundation
import XCTest
@testable import RoomScanCore

/// Radial circle conflicts at off-axis route stations (VAL-CORE-025, VAL-CORE-026; M1R4-B2).
///
/// The reproduction has a 16.25 inch round column centered at (100, 88.125) inches, above a lower face whose top is
/// 32 inches and an upper face whose bottom is 80 inches. The column's lower arc meets the face's bottom line, but its
/// stored `center - radius` lies 16 units of 2^-59 m, about 2.8e-17 m, below that line. A route origin at
/// `100 inches + offset` sits off the column's center line. The former center-axis filter skipped the column there,
/// so the station chord reported green.
///
/// Exact bounds come from a square-root-free sandwich over the valid crosscuts that reach the column:
///
///     cz - r - lowTop  <=  exact width  <=  L(offset) = cz - sqrt(r² - offset²) - lowTop
///
/// The lower bound holds because every such crosscut joins a point at or below 32 inches to a point of the column or
/// the 80 inch face, and both lie at or above `cz - r`. The upper bound is the vertical chord from the lower face to
/// the arc at the station. `RoomClearanceSquaredLengthOracle.compareCircleChord` decides each side exactly. Every
/// variant must report uncertain width, never green, with an enclosure that contains the sandwich.
final class RoomClearanceRadialCircleConflictTests: XCTestCase {
    typealias Support = RoomClearanceTestSupport
    typealias Oracle = RoomClearanceExactOracle
    typealias Squared = RoomClearanceSquaredLengthOracle

    /// The 48 inch optimal threshold, in meters.
    private let optimalMeters = 1.2192
    /// The rounding bound that the crosscut applies to every candidate it cannot prove exact.
    private let radialTolerance = 1e-12
    /// Offsets of 1e-9, 1.4e-9, and 1.8e-9 meters, both signs. The former code returned green for each of them.
    private let formerlyGreenEpsilons = [1e-9, 1.4e-9, 1.8e-9]
    /// The round-4 sweep: 5e-10, 1e-9, 1.4e-9, 1.8e-9, 2e-9, and 5e-9 meters, both signs, plus the center line.
    private let sweepEpsilons = [5e-10, 1e-9, 1.4e-9, 1.8e-9, 2e-9, 5e-9]

    /// One of the eight scene and route variants that every station is checked against.
    private struct Variant: CustomStringConvertible {
        /// The chord runs along x, so the scene and route are transposed.
        let alongX: Bool
        /// The holes are listed in reverse order.
        let reversedShapes: Bool
        /// The holes and the column carry other IDs, so ID order differs from insertion order.
        let renamed: Bool
        /// The route runs from the far station toward the column.
        let mirrored: Bool

        var description: String {
            "alongX=\(alongX), reversedShapes=\(reversedShapes), renamed=\(renamed), mirrored=\(mirrored)"
        }

        static var all: [Variant] {
            var variants: [Variant] = []
            for alongX in [false, true] {
                for reversedShapes in [false, true] {
                    for renamed in [false, true] {
                        for mirrored in [false, true] {
                            variants.append(Variant(alongX: alongX, reversedShapes: reversedShapes, renamed: renamed, mirrored: mirrored))
                        }
                    }
                }
            }
            return variants
        }
    }

    /// The reproduction's canonical values in meters, converted from inches once.
    private struct Values {
        /// The route origin at 100 inches, which lies on the column's center line.
        let station: Double
        /// The far route end at 200 inches.
        let far: Double
        /// The route height, 56 inches.
        let chord: Double
        /// The lower face's top, 32 inches.
        let lowTop: Double
        /// The upper face's bottom, 80 inches.
        let bottom: Double
        /// The column's center on the chord axis, 88.125 inches.
        let centerZ: Double
        /// The column's radius, half of 16.25 inches.
        let radius: Double

        init() throws {
            station = try Support.inches(100)
            far = try Support.inches(200)
            chord = try Support.inches(56)
            lowTop = try Support.inches(32)
            bottom = try Support.inches(80)
            centerZ = try Support.inches(88.125)
            radius = try Support.inches(16.25) / 2
        }
    }

    /// A round column's center on the chord axis and its radius, in meters.
    private struct Column {
        let centerZ: Double
        let radius: Double
    }

    /// A route origin and its offset from the center line. The offset is the stored station minus the center station,
    /// so it is an exact value on the oracle grid.
    private struct Station {
        let station: Double
        let offset: Double
    }

    /// The enclosure fields that every variant must reproduce exactly.
    private struct Signature: Equatable {
        let length: Double
        let lower: Double
        let upper: Double

        init(_ result: RoomClearanceCrosscut.Result) {
            length = result.lengthMeters
            lower = result.lowerBoundMeters
            upper = result.upperBoundMeters
        }
    }

    // MARK: Builders

    /// The canonical `(x, z)` point in the variant's frame. A transposed variant swaps the axes.
    private func point(_ variant: Variant, x: Double, z: Double) -> RoomArchitecturalPlanPoint {
        variant.alongX ? RoomArchitecturalPlanPoint(x: z, z: x) : RoomArchitecturalPlanPoint(x: x, z: z)
    }

    /// A rectangular face in the variant's frame. Transposition reflects the corners, so a transposed face lists them in
    /// reverse to stay counterclockwise.
    private func face(
        _ name: String,
        _ variant: Variant,
        x: (Double, Double),
        z: (Double, Double)
    ) throws -> RoomArchitecturalFootprintHole {
        var corners = [
            point(variant, x: x.0, z: z.0),
            point(variant, x: x.1, z: z.0),
            point(variant, x: x.1, z: z.1),
            point(variant, x: x.0, z: z.1)
        ]
        if variant.alongX {
            corners.reverse()
        }
        return RoomArchitecturalFootprintHole(id: try Support.identifier(name), kind: .obstruction, polygonCorners: corners)
    }

    /// The round-4 scene with the given column. The lower face spans z 16 to 32 inches, the upper face starts at
    /// `upperBottom`, and both span x 80 to 120 inches before the variant's transposition.
    private func scene(_ variant: Variant, column: Column, upperBottom: Double) throws -> RoomArchitecturalScene {
        let names = variant.renamed
            ? (lower: "hole.beta", upper: "hole.alpha", column: "column.omega")
            : (lower: "hole.low", upper: "hole.upper", column: "column.flush")
        let lowerFace = try face(names.lower, variant, x: (Support.inches(80), Support.inches(120)), z: (Support.inches(16), Support.inches(32)))
        let upperFace = try face(names.upper, variant, x: (Support.inches(80), Support.inches(120)), z: (upperBottom, upperBottom + Support.inches(2)))
        let round = try Support.roundColumn(
            names.column,
            centerMeters: point(variant, x: Support.inches(100), z: column.centerZ),
            diameterMeters: 2 * column.radius
        )
        return try Support.room(
            lengthInches: variant.alongX ? 120 : 240,
            depthInches: variant.alongX ? 240 : 120,
            includeWalls: false,
            floorHoles: variant.reversedShapes ? [upperFace, lowerFace] : [lowerFace, upperFace],
            columns: [round]
        )
    }

    /// The route from the station to the far end, at the chord height. A mirrored variant lists the far end first.
    private func waypoints(_ variant: Variant, values: Values, station: Double) -> [RoomArchitecturalPlanPoint] {
        var points = [
            point(variant, x: station, z: values.chord),
            point(variant, x: values.far, z: values.chord)
        ]
        if variant.mirrored {
            points.reverse()
        }
        return points
    }

    /// The center station and the offsets of the sweep, both signs, each recomputed from the stored station.
    private func stations(_ values: Values, epsilons: [Double]) -> [Station] {
        var result = [Station(station: values.station, offset: 0)]
        for eps in epsilons {
            for station in [values.station + eps, values.station - eps] {
                result.append(Station(station: station, offset: station - values.station))
            }
        }
        return result
    }

    private func evaluate(_ scene: RoomArchitecturalScene, _ waypoints: [RoomArchitecturalPlanPoint]) throws -> RoomClearanceResult {
        RoomClearanceValidator.evaluatePublicRoute(id: try Support.identifier("route.main"), waypoints: waypoints, in: scene)
    }

    private func crosscut(_ scene: RoomArchitecturalScene, _ waypoints: [RoomArchitecturalPlanPoint]) throws -> RoomClearanceCrosscut.Result {
        let obstacles = RoomClearanceObstacles(scene: scene)
        let legs = zip(waypoints, waypoints.dropFirst()).map { RoomClearanceCrosscut.Leg(from: $0.0, to: $0.1) }
        return try XCTUnwrap(RoomClearanceCrosscut.minimum(legs: legs, shapes: obstacles.shapes, isInRoom: obstacles.isInRoom))
    }

    private func units(_ value: Double, _ message: String, file: StaticString = #filePath, line: UInt = #line) throws -> Int64 {
        try XCTUnwrap(Oracle.units(value), "\(message): off the oracle grid", file: file, line: line)
    }

    // MARK: Assertions

    /// Checks the enclosure against the square-root-free sandwich. The lower bound must not exceed `cz - r - lowTop`,
    /// and it must lie below the optimal threshold. The exact width is at most the station chord `L(offset)` and, when
    /// the arc clears the 80 inch face, at most the face chord `F = 1.2192`. So the upper bound must reach
    /// `min(L, F)`, which means it must reach L or reach F. Both comparisons are exact.
    private func assertSandwich(
        _ enclosure: RoomClearanceCrosscut.Result,
        values: Values,
        offset: Double,
        _ message: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let lower = try units(enclosure.lowerBoundMeters, "\(message) lower", file: file, line: line)
        let upper = try units(enclosure.upperBoundMeters, "\(message) upper", file: file, line: line)
        let exactFloor = try units(values.centerZ, "\(message) cz") - units(values.radius, "\(message) r") - units(values.lowTop, "\(message) lowTop")
        XCTAssertLessThanOrEqual(lower, exactFloor, "\(message): the lower bound exceeds cz - r - lowTop", file: file, line: line)
        XCTAssertLessThan(lower, try units(optimalMeters, "optimal"), "\(message): the lower bound must lie below 1.2192", file: file, line: line)
        XCTAssertLessThan(enclosure.lowerBoundMeters, enclosure.upperBoundMeters, "\(message): the enclosure must not be a point", file: file, line: line)
        let sign = Squared.compareCircleChord(
            centerZ: values.centerZ,
            radius: values.radius,
            stationOffset: offset,
            lowTop: values.lowTop,
            bound: enclosure.upperBoundMeters
        )
        XCTAssertNotNil(sign, "\(message): the station chord setup is off grid", file: file, line: line)
        let face = try units(values.bottom, "\(message) bottom") - units(values.lowTop, "\(message) lowTop")
        XCTAssertTrue(
            sign == -1 || sign == 0 || upper >= face,
            "\(message): the upper bound must reach L(offset) or the 1.2192 face chord",
            file: file,
            line: line
        )
    }

    /// A station whose chord fails closed: uncertain width in every variant, with an enclosure containing the sandwich.
    private func assertFailsClosed(
        _ variant: Variant,
        values: Values,
        station: Station,
        column: Column,
        _ message: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> RoomClearanceCrosscut.Result {
        let scene = try scene(variant, column: column, upperBottom: values.bottom)
        let route = waypoints(variant, values: values, station: station.station)
        let result = try evaluate(scene, route)
        Support.assertNotEvaluated(result, .uncertainWidth, file: file, line: line)
        let enclosure = try crosscut(scene, route)
        try assertSandwich(enclosure, values: values, offset: station.offset, message, file: file, line: line)
        return enclosure
    }

    // MARK: Round-4 station sweep

    /// Every round-4 station offset of both signs, in all eight variants, fails closed. The center line keeps its
    /// uncertain result, and each variant reproduces the same enclosure for a given station.
    func testRoundFourStationSweepFailsClosedInEveryVariant() throws {
        let values = try Values()
        let column = Column(centerZ: values.centerZ, radius: values.radius)
        for station in stations(values, epsilons: sweepEpsilons) {
            var baseline: Signature?
            for variant in Variant.all {
                let message = "offset \(station.offset), \(variant)"
                let enclosure = try assertFailsClosed(variant, values: values, station: station, column: column, message)
                let signature = Signature(enclosure)
                if let baseline {
                    XCTAssertEqual(signature, baseline, "\(message): the enclosure must not depend on shape order, IDs, or route direction")
                } else {
                    baseline = signature
                }
            }
        }
    }

    /// The three former false greens, 1e-9, 1.4e-9, and 1.8e-9 meters, both signs. Their vertical chord `L(offset)` is
    /// provably below 1.2192, so green is impossible there. Every variant fails closed instead.
    func testFormerlyGreenStationsAreProvenBelowOptimalAndFailClosed() throws {
        let values = try Values()
        let column = Column(centerZ: values.centerZ, radius: values.radius)
        for station in stations(values, epsilons: formerlyGreenEpsilons) where station.offset != 0 {
            let below = Squared.compareCircleChord(
                centerZ: values.centerZ,
                radius: values.radius,
                stationOffset: station.offset,
                lowTop: values.lowTop,
                bound: optimalMeters
            )
            XCTAssertEqual(below, -1, "oracle: L(\(station.offset)) lies below 1.2192 exactly")
            for variant in Variant.all {
                _ = try assertFailsClosed(variant, values: values, station: station, column: column, "offset \(station.offset), \(variant)")
            }
        }
    }

    // MARK: Off-axis exact-equal control

    /// An off-axis circle whose stored `center - radius` equals the face's bottom exactly. Its on-axis extremum matches
    /// the polygon coordinate, but the circle is not exactly coaxial with the station, so it must never supply an exact
    /// coordinate. The polygon endpoint on the face's bottom line therefore conflicts: it keeps its point, the chord
    /// loses exact provenance, and the reported enclosure contains the exact width.
    ///
    /// The exact width is the face chord, exactly 1.2192 m, and the column's bottom point lies on the same line. The
    /// verdict may be uncertain, or it may be a green point at exactly 1.2192 m. It may never be amber or red.
    func testOffAxisExactEqualCircleConflictsAtItsPolygonEndpoint() throws {
        let values = try Values()
        let radius: Double = 0x1p-3
        let centerZ = values.bottom + radius
        XCTAssertEqual(
            try units(centerZ, "center") - units(radius, "radius"),
            try units(values.bottom, "bottom"),
            "oracle: the circle's stored center minus radius equals the face's bottom"
        )
        let exact = try units(values.bottom, "bottom") - units(values.lowTop, "lowTop")
        XCTAssertEqual(Oracle.band(exactWidth: exact), .green, "oracle: the exact face chord is 1.2192 m")
        let column = Column(centerZ: centerZ, radius: radius)
        for station in stations(values, epsilons: [1e-9, 5e-9]) where station.offset != 0 {
            for variant in Variant.all {
                let message = "offset \(station.offset), \(variant)"
                let scene = try scene(variant, column: column, upperBottom: values.bottom)
                let chord = RoomClearanceCrosscut.Connector(
                    first: point(variant, x: station.station, z: values.lowTop),
                    second: point(variant, x: station.station, z: values.bottom)
                )
                let resolution = RoomClearanceCrosscut.resolvedAxisChord(chord, shapes: RoomClearanceObstacles(scene: scene).shapes)
                XCTAssertTrue(resolution.hasConflictingCircle, "\(message): the off-axis match must conflict")
                XCTAssertFalse(resolution.isExact, "\(message): a conflicted chord is never exact")
                XCTAssertFalse(resolution.hasExactProvenance, "\(message): a conflicted chord has no exact provenance")
                XCTAssertEqual(resolution.first, chord.first, "\(message): the conflicted first endpoint keeps its point")
                XCTAssertEqual(resolution.second, chord.second, "\(message): the conflicted second endpoint keeps its point")

                let route = waypoints(variant, values: values, station: station.station)
                let result = try evaluate(scene, route)
                let enclosure = try crosscut(scene, route)
                let lower = try units(enclosure.lowerBoundMeters, "\(message) lower")
                let upper = try units(enclosure.upperBoundMeters, "\(message) upper")
                XCTAssertLessThanOrEqual(lower, exact, "\(message): the lower bound excludes the exact width")
                XCTAssertLessThanOrEqual(exact, upper, "\(message): the upper bound excludes the exact width")
                if result.measurement != nil {
                    XCTAssertEqual(lower, upper, "\(message): an evaluated green must be a point at the exact width")
                    _ = Support.assertEvaluated(result, color: .green, label: .optimal)
                } else {
                    Support.assertNotEvaluated(result, .uncertainWidth)
                }
            }
        }
    }

    // MARK: Coaxial control

    /// The same exact-equal circle on the center line stays an exact evaluated green in every variant, as before.
    func testCoaxialExactEqualCircleStillBandsGreenInEveryVariant() throws {
        let values = try Values()
        let radius: Double = 0x1p-3
        let column = Column(centerZ: values.bottom + radius, radius: radius)
        let exact = try units(values.bottom, "bottom") - units(values.lowTop, "lowTop")
        for variant in Variant.all {
            let scene = try scene(variant, column: column, upperBottom: values.bottom)
            let chord = RoomClearanceCrosscut.Connector(
                first: point(variant, x: values.station, z: values.lowTop),
                second: point(variant, x: values.station, z: values.bottom)
            )
            let resolution = RoomClearanceCrosscut.resolvedAxisChord(chord, shapes: RoomClearanceObstacles(scene: scene).shapes)
            XCTAssertTrue(resolution.isExact, "\(variant): the exactly coaxial chord is exact")
            XCTAssertFalse(resolution.hasConflictingCircle, "\(variant): the exactly coaxial match does not conflict")
            let route = waypoints(variant, values: values, station: values.station)
            let result = try evaluate(scene, route)
            _ = Support.assertEvaluated(result, color: .green, label: .optimal)
            let enclosure = try crosscut(scene, route)
            XCTAssertEqual(enclosure.lowerBoundMeters, enclosure.upperBoundMeters, "\(variant): the coaxial exact chord is a point")
            XCTAssertEqual(try units(enclosure.lowerBoundMeters, "\(variant) lower"), exact, "\(variant): the point is the exact face chord")
        }
    }

    // MARK: Distant control

    /// A circle whose boundary lies 1e-6 m above the face is far outside `rootUncertainty`, so it does not participate.
    /// At an off-axis station the exact polygon chord keeps its exact green band and point enclosure.
    func testDistantCircleOutsideRootUncertaintyKeepsExactPolygonBand() throws {
        let values = try Values()
        let radius: Double = 0x1p-3
        let column = Column(centerZ: values.bottom + 1e-6 + radius, radius: radius)
        let station = try XCTUnwrap(stations(values, epsilons: [1e-9]).first { $0.offset > 0 })
        XCTAssertGreaterThan(
            abs(hypot(station.offset, column.centerZ - values.bottom) - radius),
            radialTolerance,
            "the distant circle lies outside rootUncertainty"
        )
        let exact = try units(values.bottom, "bottom") - units(values.lowTop, "lowTop")
        for variant in Variant.all {
            let scene = try scene(variant, column: column, upperBottom: values.bottom)
            let route = waypoints(variant, values: values, station: station.station)
            let result = try evaluate(scene, route)
            _ = Support.assertEvaluated(result, color: .green, label: .optimal)
            let enclosure = try crosscut(scene, route)
            XCTAssertEqual(enclosure.lowerBoundMeters, enclosure.upperBoundMeters, "\(variant): the polygon chord is a point")
            XCTAssertEqual(try units(enclosure.lowerBoundMeters, "\(variant) lower"), exact, "\(variant): the point is the exact face chord")
        }
    }
}
