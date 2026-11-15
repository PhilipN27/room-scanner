import Foundation
import XCTest
@testable import RoomScanCore

/// Radial circle conflicts at off-axis route stations (VAL-CORE-025, VAL-CORE-026; M1R4-B2 and its certified recovery).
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
/// the arc at the station. `RoomClearanceSquaredLengthOracle.compareCircleChord` decides each side exactly.
///
/// The independent polygon certificate keeps the face chord at +5e-9 a point, because the endpoint lies strictly outside
/// the column by an exact squared-distance margin. That is not the infimum, though. A tilted chord that ends on the
/// column's lower arc is 3.302103e-18 m shorter than 1.2192, so +5e-9 stays uncertain with an enclosure that contains
/// that witness. A leg that starts at -5e-9 also contains the center-line chord, so that station stays uncertain.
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

    /// One of the sixteen scene and route variants that every station is checked against.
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
    /// `upperBottom`, and both span x 80 to 120 inches before the variant's transposition. A given `faceEnd` replaces
    /// the 120 inch end, so the faces can stop at a station.
    private func scene(_ variant: Variant, column: Column, upperBottom: Double, faceEnd: Double? = nil) throws -> RoomArchitecturalScene {
        let names = variant.renamed
            ? (lower: "hole.beta", upper: "hole.alpha", column: "column.omega")
            : (lower: "hole.low", upper: "hole.upper", column: "column.flush")
        let end = try faceEnd ?? Support.inches(120)
        let lowerFace = try face(names.lower, variant, x: (Support.inches(80), end), z: (Support.inches(16), Support.inches(32)))
        let upperFace = try face(names.upper, variant, x: (Support.inches(80), end), z: (upperBottom, upperBottom + Support.inches(2)))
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

    /// Both signs of each epsilon, without the center line. Each station is recomputed from the stored station.
    private func offsetStations(_ values: Values, epsilons: [Double]) -> [Station] {
        epsilons.flatMap { eps in
            [values.station + eps, values.station - eps].map { Station(station: $0, offset: $0 - values.station) }
        }
    }

    /// The center station, followed by both signs of each epsilon.
    private func stations(_ values: Values, epsilons: [Double]) -> [Station] {
        [Station(station: values.station, offset: 0)] + offsetStations(values, epsilons: epsilons)
    }

    /// The uncertain stations of the round-4 sweep: the center line, both signs of 5e-10 through 2e-9, and -5e-9.
    /// The leg that starts at -5e-9 contains the center-line chord, which lies 16 units of 2^-59 below 1.2192, so every
    /// variant fails closed there. The +5e-9 station is certified separately.
    private func uncertainSweepStations(_ values: Values) -> [Station] {
        stations(values, epsilons: [5e-10, 1e-9, 1.4e-9, 1.8e-9, 2e-9])
            + offsetStations(values, epsilons: [5e-9]).filter { $0.offset < 0 }
    }

    private func evaluate(_ scene: RoomArchitecturalScene, _ waypoints: [RoomArchitecturalPlanPoint]) throws -> RoomClearanceResult {
        RoomClearanceValidator.evaluatePublicRoute(id: try Support.identifier("route.main"), waypoints: waypoints, in: scene)
    }

    private func crosscut(_ scene: RoomArchitecturalScene, _ waypoints: [RoomArchitecturalPlanPoint]) throws -> RoomClearanceCrosscut.Result {
        let obstacles = RoomClearanceObstacles(scene: scene)
        let legs = zip(waypoints, waypoints.dropFirst()).map { RoomClearanceCrosscut.Leg(from: $0.0, to: $0.1) }
        return try XCTUnwrap(RoomClearanceCrosscut.minimum(legs: legs, shapes: obstacles.shapes, isInRoom: obstacles.isInRoom))
    }

    /// The vertical chord of one station: from the lower face's top to the face's bottom, in the variant's frame.
    private func stationChord(_ variant: Variant, values: Values, station: Double) -> RoomClearanceCrosscut.Connector {
        RoomClearanceCrosscut.Connector(
            first: point(variant, x: station, z: values.lowTop),
            second: point(variant, x: station, z: values.bottom)
        )
    }

    private func units(_ value: Double, _ message: String, file: StaticString = #filePath, line: UInt = #line) throws -> Int64 {
        try XCTUnwrap(Oracle.units(value), "\(message): off the oracle grid", file: file, line: line)
    }

    /// The exact decimal of a stored double, for comparisons with the high-precision witness.
    private func exact(_ value: Double) throws -> Decimal {
        try RoomClearanceHighPrecisionWitness.decimal(value)
    }

    /// A decimal literal, parsed exactly.
    private func decimal(_ text: String) throws -> Decimal {
        try XCTUnwrap(Decimal(string: text), "\(text) is not a decimal literal")
    }

    /// The tilted arc witness that the +5e-9 station must enclose, with the arc endpoint 2.02e-9 m from the column's
    /// bottom and the lower face-top endpoint solved to cross the leg at its origin.
    private func tiltedWitness(_ values: Values, station: Station) throws -> RoomClearanceHighPrecisionWitness.Witness {
        try RoomClearanceHighPrecisionWitness.tiltedArcWitness(
            centerLine: values.station,
            legOrigin: station.station,
            centerZ: values.centerZ,
            radius: values.radius,
            lowTop: values.lowTop,
            bottom: values.bottom,
            chordHeight: values.chord,
            arcOffset: try decimal("2.02e-9")
        )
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

    /// Every uncertain round-4 station, of both signs, in all sixteen variants, fails closed. Each variant reproduces the
    /// same enclosure for a given station, so shape order, IDs, and route direction never change the result.
    func testRoundFourStationSweepFailsClosedInEveryVariant() throws {
        let values = try Values()
        let column = Column(centerZ: values.centerZ, radius: values.radius)
        for station in uncertainSweepStations(values) {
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

    /// The +5e-9 station is uncertain in every variant, not exact green. The certificate keeps the polygon face chord a
    /// point at exactly 1.2192 m, and that chord bounds the aggregate from above. A tilted chord to the column's lower
    /// arc is shorter than 1.2192 by 3.302103e-18 m, so the lower bound must reach that witness. The raw radial conflict
    /// at the endpoint is still reported, and every variant returns the same enclosure.
    func testRoundFourPlusFiveNanometerStationFailsClosedAroundTheTiltedWitness() throws {
        let values = try Values()
        let column = Column(centerZ: values.centerZ, radius: values.radius)
        let station = try XCTUnwrap(offsetStations(values, epsilons: [5e-9]).first { $0.offset > 0 })
        let face = values.bottom - values.lowTop
        let witness = try tiltedWitness(values, station: station)
        var baseline: Signature?
        for variant in Variant.all {
            let message = "offset \(station.offset), \(variant)"
            let scene = try scene(variant, column: column, upperBottom: values.bottom)
            let chord = stationChord(variant, values: values, station: station.station)
            let resolution = RoomClearanceCrosscut.resolvedAxisChord(chord, shapes: RoomClearanceObstacles(scene: scene).shapes)
            XCTAssertTrue(resolution.hasConflictingCircle, "\(message): the raw radial conflict is retained")
            XCTAssertFalse(resolution.isExact, "\(message): the raw resolution stays uncertified")
            XCTAssertFalse(resolution.hasExactProvenance, "\(message): the raw resolution has no exact provenance")
            XCTAssertEqual(resolution.first, chord.first, "\(message): the conflicted first endpoint keeps its point")
            XCTAssertEqual(resolution.second, chord.second, "\(message): the conflicted second endpoint keeps its point")

            let route = waypoints(variant, values: values, station: station.station)
            let result = try evaluate(scene, route)
            Support.assertNotEvaluated(result, .uncertainWidth)
            let enclosure = try crosscut(scene, route)
            XCTAssertLessThan(enclosure.lowerBoundMeters, enclosure.upperBoundMeters, "\(message): the enclosure must not be a point")
            XCTAssertEqual(enclosure.upperBoundMeters, face, "\(message): the certified face chord bounds the aggregate from above")
            XCTAssertLessThanOrEqual(try exact(enclosure.lowerBoundMeters), witness.length, "\(message): the lower bound reaches the tilted witness")
            XCTAssertGreaterThanOrEqual(try exact(enclosure.upperBoundMeters), witness.length, "\(message): the upper bound contains the tilted witness")
            let signature = Signature(enclosure)
            if let baseline {
                XCTAssertEqual(signature, baseline, "\(message): the enclosure must not depend on shape order, IDs, or route direction")
            } else {
                baseline = signature
            }
        }
    }

    /// The tilted witness of the +5e-9 station, checked in 38-digit decimal arithmetic on the stored doubles. The chord
    /// meets the column's lower arc, stays outside the column, lies below the upper face, and crosses the leg at its
    /// origin. Its length is 3.302103e-18 m shorter than the 1.2192 m face chord. It is independent of the production
    /// candidates, so no double comparison decides these checks.
    func testTiltedArcWitnessIsValidAndShorterThanTheFaceAtPlusFiveNanometers() throws {
        let values = try Values()
        let station = try XCTUnwrap(offsetStations(values, epsilons: [5e-9]).first { $0.offset > 0 })
        let witness = try tiltedWitness(values, station: station)

        XCTAssertLessThan(abs(witness.arcResidual), try decimal("1e-30"), "the arc endpoint lies on the column")
        XCTAssertGreaterThanOrEqual(witness.clearance, try decimal("-1e-30"), "the open chord stays outside the column")
        XCTAssertLessThan(witness.arcBelowFace, 0, "the arc endpoint lies below the 80 inch face")
        XCTAssertLessThan(abs(witness.crossingOffset), try decimal("1e-30"), "the chord crosses the leg at its origin")
        XCTAssertGreaterThan(witness.shortfall, 0, "the witness is shorter than the face chord")
        XCTAssertLessThan(
            abs(witness.shortfall - (try decimal("3.302103e-18"))),
            try decimal("1e-23"),
            "the shortfall is 3.302103e-18 m"
        )
    }

    /// compareCircleChord is even in its station offset, so the raw signs at +5e-9 and -5e-9 agree. The leg that starts
    /// at offset s contains the center-line chord when s <= 0. When s > 0, its nearest chord sits at offset s. The leg
    /// minimum therefore compares the chord at max(s, 0): +1 at +5e-9, and -1 at -5e-9 through the center line.
    func testCompareCircleChordSignsFollowTheLegMinimum() throws {
        let values = try Values()
        let forward = try XCTUnwrap(offsetStations(values, epsilons: [5e-9]).first { $0.offset > 0 })
        let backward = try XCTUnwrap(offsetStations(values, epsilons: [5e-9]).first { $0.offset < 0 })
        func sign(_ offset: Double) -> Int? {
            Squared.compareCircleChord(
                centerZ: values.centerZ,
                radius: values.radius,
                stationOffset: offset,
                lowTop: values.lowTop,
                bound: optimalMeters
            )
        }
        XCTAssertEqual(sign(forward.offset), 1, "+5e-9: the chord at the station clears 1.2192")
        XCTAssertEqual(sign(backward.offset), sign(forward.offset), "the raw chord is even in its offset")
        XCTAssertEqual(sign(max(forward.offset, 0)), 1, "+5e-9: the leg minimum is the station chord")
        XCTAssertEqual(sign(max(backward.offset, 0)), -1, "-5e-9: the leg minimum is the center-line chord, below 1.2192")
    }

    /// The three former false greens, 1e-9, 1.4e-9, and 1.8e-9 meters, both signs. Their vertical chord `L(offset)` is
    /// provably below 1.2192, so green is impossible there. Every variant fails closed instead.
    func testFormerlyGreenStationsAreProvenBelowOptimalAndFailClosed() throws {
        let values = try Values()
        let column = Column(centerZ: values.centerZ, radius: values.radius)
        for station in offsetStations(values, epsilons: formerlyGreenEpsilons) {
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

    /// Global-selection control. At -5e-9 the certified polygon chord at the station is exactly 1.2192, but the leg also
    /// contains the center-line chord, an uncertain candidate 16 units of 2^-59 shorter. The certified chord must not
    /// hide that candidate. Every variant therefore fails closed with a non-point aggregate enclosure, and its upper
    /// bound is the certified face chord.
    func testCertifiedChordDoesNotHideUncertainShorterCandidate() throws {
        let values = try Values()
        let column = Column(centerZ: values.centerZ, radius: values.radius)
        let station = try XCTUnwrap(offsetStations(values, epsilons: [5e-9]).first { $0.offset < 0 })
        let exactFloor = try units(values.centerZ, "cz") - units(values.radius, "r") - units(values.lowTop, "lowTop")
        let faceChord = values.bottom - values.lowTop
        for variant in Variant.all {
            let message = "offset \(station.offset), \(variant)"
            let scene = try scene(variant, column: column, upperBottom: values.bottom)
            let route = waypoints(variant, values: values, station: station.station)
            let result = try evaluate(scene, route)
            Support.assertNotEvaluated(result, .uncertainWidth)
            let enclosure = try crosscut(scene, route)
            XCTAssertLessThan(enclosure.lowerBoundMeters, enclosure.upperBoundMeters, "\(message): the aggregate must not be a point")
            XCTAssertLessThanOrEqual(try units(enclosure.lowerBoundMeters, "\(message) lower"), exactFloor, "\(message): the center-line candidate stays in the lower bound")
            XCTAssertEqual(enclosure.upperBoundMeters, faceChord, "\(message): the certified 1.2192 chord bounds the aggregate from above")
        }
    }

    // MARK: Off-axis exact-equal control

    /// An off-axis circle whose stored `center - radius` equals the face's bottom exactly. Its on-axis extremum matches
    /// the polygon coordinate, but the circle is not exactly coaxial with the station, so it never supplies an exact
    /// coordinate. The polygon endpoint on the face's bottom line keeps its point, and the raw chord loses exact
    /// provenance. The endpoint lies strictly outside the circle by `offset²`, so the certificate recovers the exact
    /// face chord. Both signs and both offsets return an evaluated green point at exactly 1.2192 m in every variant.
    ///
    /// The faces end at the station, so the station chord is the only vertical crosscut of length 1.2192 that crosses
    /// the leg. With faces to 120 inches, a polygon-only chord at x = 120 inches would supply an exact 1.2192 without the
    /// certificate, and the control would not depend on it. Disabling the certificate makes this control uncertain.
    func testOffAxisExactEqualCircleIsExactGreenAtEveryOffset() throws {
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
        for station in offsetStations(values, epsilons: [1e-9, 5e-9]) where station.offset != 0 {
            for variant in Variant.all {
                let message = "offset \(station.offset), \(variant)"
                let scene = try scene(variant, column: column, upperBottom: values.bottom, faceEnd: station.station)
                let chord = stationChord(variant, values: values, station: station.station)
                let resolution = RoomClearanceCrosscut.resolvedAxisChord(chord, shapes: RoomClearanceObstacles(scene: scene).shapes)
                XCTAssertTrue(resolution.hasConflictingCircle, "\(message): the off-axis match must conflict")
                XCTAssertFalse(resolution.isExact, "\(message): a conflicted chord is never exact")
                XCTAssertFalse(resolution.hasExactProvenance, "\(message): a conflicted chord has no exact provenance")
                XCTAssertEqual(resolution.first, chord.first, "\(message): the conflicted first endpoint keeps its point")
                XCTAssertEqual(resolution.second, chord.second, "\(message): the conflicted second endpoint keeps its point")

                let route = waypoints(variant, values: values, station: station.station)
                let result = try evaluate(scene, route)
                let measurement = Support.assertEvaluated(result, color: .green, label: .optimal)
                XCTAssertEqual(measurement?.measuredMeters, optimalMeters, "\(message): the measured width is exactly 1.2192 m")
                let enclosure = try crosscut(scene, route)
                XCTAssertEqual(enclosure.lowerBoundMeters, enclosure.upperBoundMeters, "\(message): the exact green is a point")
                XCTAssertEqual(try units(enclosure.lowerBoundMeters, "\(message) lower"), exact, "\(message): the point is the exact face chord")
                XCTAssertEqual(try units(enclosure.upperBoundMeters, "\(message) upper"), exact, "\(message): the upper bound is the exact face chord")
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
            let chord = stationChord(variant, values: values, station: values.station)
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
