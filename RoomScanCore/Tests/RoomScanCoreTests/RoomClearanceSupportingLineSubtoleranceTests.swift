import Foundation
import XCTest
@testable import RoomScanCore

/// Sub-tolerance heights for the round-four scene, where the apex and the block corner sit `d` meters from the route line
/// (M1R4-B1 follow-up).
///
/// The round-four scene has a triangular floor hole whose apex is `(1.5, 2.63 + d)` and a block whose lower-left corner is
/// `(xr, 2.63 + d)`. The route line is `z = 2.63`. For `d` inside the 1e-9 tolerance band, the apex and the block
/// corner are within tolerance of the route line.
///
/// The width `W = xr - 1.5` sits `shortfall` = 5e-10 m below its threshold. The closed-form infimum for the centered route
/// lies above that threshold, and its excess over `W` is the chord's leg-start term `t = W d / (reach - d)`, where
/// `reach = W + 1.5 - s` and `s` is the leg's start station. The closed form is `L = hypot(W + t, t)`.
///
/// At HEAD the supporting-line list used tolerance-extended line hits on polygon edges. For the block, that admitted the
/// corner's projection `(xr, 2.63)`, which is not a boundary point. The triangle contributed a point on the route line at
/// `x = 1.5 - d` for `d = 9e-10` and at `x = 1.5 + d` for `d = 5e-10`. Paired, they formed a horizontal candidate of
/// length `W + d` at `d = 9e-10`, which is 4.4e-10 above the closed form, and `W - d` at `d = 5e-10`, which bands red
/// where the closed form bands amber. The supporting-line classification now decides each polygon edge by the exact
/// signs of its stored endpoints, so the corner projection is no longer proposed and the pair is gone.
///
/// The d = 5e-10 centered and rotated matrices are asserted here as well. Their public result comes from the connector
/// path, and `RoomClearanceConnectorIsolationTests` proves that path in isolation. The short route at d = 5e-10 has a
/// closed-form infimum only 5e-14 m above each threshold. Its infimum chord runs from the block corner to an exact
/// rational crossing of the triangle edge, which carries exact provenance. The exact chord certifies each band, so the
/// short-route bands are evaluated again. At HEAD the same chord fails closed with `uncertainWidth`, because a rounded
/// crossing has no proof of its exact length.
///
/// The opposite-side connector at d = 5e-9 is asserted for all three thresholds. At 36 and 42 inches its crossing lies
/// inside the leg, so its length is hypot(W, 2d). At 48 inches its crossing lies past the leg end, so it is not a
/// connector limit, and its infimum is the leg-end-limited chord through the leg's end station.
final class RoomClearanceSupportingLineSubtoleranceTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint

    private let routeLine = 2.63
    private let apexX = 1.5
    private let shortfall = 5e-10

    private struct Band {
        let threshold: Double
        let above: (color: RoomClearanceColor, label: RoomClearanceLabel)
        let below: (color: RoomClearanceColor, label: RoomClearanceLabel)
    }

    /// The 36, 42, and 48 inch bands. A value at or above a threshold lands in that threshold's band, and a value below
    /// it lands in the band beneath.
    private let bands = [
        Band(threshold: 36, above: (.amber, .minimumCompliant), below: (.red, .minimumFailure)),
        Band(threshold: 42, above: (.amber, .warning), below: (.amber, .minimumCompliant)),
        Band(threshold: 48, above: (.green, .optimal), below: (.amber, .warning)),
    ]

    private let centered = (name: "centered", start: 1.8, end: 2.1)
    private let short = (name: "short", start: 1.5001, end: 1.5005)

    private func p(_ x: Double, _ z: Double) -> Point {
        RouteSceneSupport.point(x, z)
    }

    /// The round-4 scene for `inches`, with the width `shortfall` below that threshold. The apex sits `apexOffset` above
    /// the route line, and the block corner sits `cornerOffset` above it. `transform` maps every stored point, so a
    /// rotation keeps the same geometry.
    private func scene(
        inches: Double,
        apexOffset: Double,
        cornerOffset: Double,
        transform: (Point) -> Point = { $0 }
    ) throws -> RoomArchitecturalScene {
        let xr = 1.5 + (try RoomArchitecturalUnits.meters(fromInches: inches) - shortfall)
        let apexZ = routeLine + apexOffset
        let cornerZ = routeLine + cornerOffset
        let triangle = [p(apexX, apexZ), p(1.09, apexZ - 0.41), p(1.09, apexZ + 0.41)].map(transform)
        let block = [p(xr, cornerZ), p(xr + 0.2, cornerZ), p(xr + 0.2, 3.3), p(xr, 3.3)].map(transform)
        return try RouteSceneSupport.scene(
            outline: RouteSceneSupport.rectangle(minX: 0, minZ: 0, maxX: 6, maxZ: 5.3),
            holes: [(name: "hole.triangle", corners: triangle), (name: "hole.block", corners: block)]
        )
    }

    /// The closed-form infimum for a route whose leg starts at `start` and whose apex is `height` above the line.
    private func closedForm(inches: Double, start: Double, height: Double) throws -> Double {
        let width = 1.5 + (try RoomArchitecturalUnits.meters(fromInches: inches) - shortfall) - apexX
        let reach = width + apexX - start
        let offset = width * height / (reach - height)
        return hypot(width + offset, offset)
    }

    /// The opposite-side connector at offset `height` for the centered leg. Inside the leg the connector's crossing is
    /// ordinary, and its length is hypot(W, 2d). At 48 inches the crossing lies at x = 2.1096, past the leg end at 2.1,
    /// so the connector is not a limit. Its infimum is the smaller positive root `t` of
    /// `t^2 + (r - W - 2d) t + d (W - 2r) = 0`, with `r` the leg end's distance from the apex, and `L = hypot(W + t, 2d - t)`.
    private func oppositeSideExpected(inches: Double, height d: Double) throws -> Double {
        let width = 1.5 + (try RoomArchitecturalUnits.meters(fromInches: inches) - shortfall) - apexX
        guard inches >= 48 else {
            return hypot(width, 2 * d)
        }
        let r = centered.end - apexX
        let b = r - width - 2 * d
        let c = d * (width - 2 * r)
        let root = (-b - (b * b - 4 * c).squareRoot()) / 2
        return hypot(width + root, 2 * d - root)
    }

    /// Rotates `point` about `pivot` by `angle` radians.
    private func rotate(_ point: Point, about pivot: Point, by angle: Double) -> Point {
        let dx = point.x - pivot.x
        let dz = point.z - pivot.z
        return Point(
            x: pivot.x + cos(angle) * dx - sin(angle) * dz,
            z: pivot.z + sin(angle) * dx + cos(angle) * dz
        )
    }

    private func route(_ leg: (name: String, start: Double, end: Double), transform: (Point) -> Point = { $0 }) -> [Point] {
        [transform(p(leg.start, routeLine)), transform(p(leg.end, routeLine))]
    }

    /// Asserts the public width, its band, and its label for one scene. `accuracy` is the allowed error in meters.
    private func assertMeasurement(
        _ scene: RoomArchitecturalScene,
        route: [Point],
        expected: Double,
        band: (color: RoomClearanceColor, label: RoomClearanceLabel),
        accuracy: Double,
        _ message: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let measurement = try XCTUnwrap(RouteSceneSupport.evaluate(scene, route).measurement, message, file: file, line: line)
        XCTAssertEqual(measurement.measuredMeters, expected, accuracy: accuracy, message, file: file, line: line)
        XCTAssertEqual(measurement.color, band.color, message, file: file, line: line)
        XCTAssertEqual(measurement.label, band.label, message, file: file, line: line)
    }

    // MARK: Sub-tolerance closed forms

    /// At d = 5e-10 and d = 9e-10, the centered route and the short route at d = 9e-10 return the closed-form infimum in
    /// the band above each threshold. The closed form lies above its threshold, so the public band is the one at or above
    /// it. A false `W - 1e-9` result would land in the band beneath. The short route at d = 5e-10 is covered by its own
    /// fail-closed test below.
    func testSubToleranceHeightReturnsTheClosedFormInfimumOnBothRoutes() throws {
        for height in [5e-10, 9e-10] {
            for leg in [centered, short] where !(leg.name == short.name && height < 9e-10) {
                for band in bands {
                    let message = "\(leg.name) route, \(band.threshold) inches, d=\(height)"
                    let scene = try scene(inches: band.threshold, apexOffset: height, cornerOffset: height)
                    let expected = try closedForm(inches: band.threshold, start: leg.start, height: height)
                    XCTAssertGreaterThan(expected, try RoomArchitecturalUnits.meters(fromInches: band.threshold), message)
                    try assertMeasurement(
                        scene,
                        route: route(leg),
                        expected: expected,
                        band: band.above,
                        accuracy: 1e-12,
                        message
                    )
                }
            }
        }
    }

    /// The short route at d = 5e-10 has a closed-form infimum 5e-14 m above each threshold. That infimum is the chord from
    /// the block corner through the leg start, and its far endpoint is a computed crossing of the triangle edge, not a
    /// stored corner. The stored double of that crossing rounds away from the exact chord by more than 5e-14 m, so the
    /// exact rational endpoints certify each band instead. Each band is evaluated at the closed-form value, which the
    /// test recomputes, and each band is recorded on its own.
    func testShortRouteFiveNanometerInfimumIsCertifiedByItsExactChord() throws {
        let literals: [(inches: Double, expected: Double)] = [
            (36, 0.9144000000000547),
            (42, 1.0668000000000468),
            (48, 1.219200000000041),
        ]
        for literal in literals {
            let band = try XCTUnwrap(bands.first { $0.threshold == literal.inches })
            let message = "short route, \(literal.inches) inches, d=5e-10"
            let scene = try scene(inches: literal.inches, apexOffset: 5e-10, cornerOffset: 5e-10)
            XCTAssertEqual(
                try closedForm(inches: literal.inches, start: short.start, height: 5e-10),
                literal.expected,
                accuracy: 1e-12,
                message
            )
            try assertMeasurement(
                scene,
                route: route(short),
                expected: literal.expected,
                band: band.above,
                accuracy: 1e-12,
                message
            )
        }
    }

    /// The same short-route infimum after a rotation about the apex. Rotation is an isometry, so the closed form is
    /// unchanged. The rotated stored coordinates round, but the exact chord between the rotated rational endpoints still
    /// certifies each band, so every rotated band is evaluated.
    func testRotatedShortRouteFiveNanometerInfimumIsCertifiedByItsExactChord() throws {
        for angle in [0.3, -0.7] {
            let pivot = p(apexX, routeLine)
            let rotation: (Point) -> Point = { self.rotate($0, about: pivot, by: angle) }
            for band in bands {
                let message = "rotated short route \(angle) rad, \(band.threshold) inches, d=5e-10"
                let scene = try scene(
                    inches: band.threshold,
                    apexOffset: 5e-10,
                    cornerOffset: 5e-10,
                    transform: rotation
                )
                let expected = try closedForm(inches: band.threshold, start: short.start, height: 5e-10)
                try assertMeasurement(
                    scene,
                    route: route(short, transform: rotation),
                    expected: expected,
                    band: band.above,
                    accuracy: 1e-12,
                    message
                )
            }
        }
    }

    // MARK: Controls

    /// The same sub-tolerance scene rotated about the apex keeps its infimum, because rotation is an isometry. The
    /// rotated hit pairs are not axis aligned, so the rounding of the rotated coordinates is the only difference.
    func testRotatedSubToleranceSceneKeepsTheClosedFormInfimum() throws {
        for height in [5e-10, 9e-10] {
            for angle in [0.3, -0.7] {
                let pivot = p(apexX, routeLine)
                let rotation: (Point) -> Point = { self.rotate($0, about: pivot, by: angle) }
                for band in bands {
                    let message = "rotated \(angle) rad, \(band.threshold) inches, d=\(height)"
                    let scene = try scene(
                        inches: band.threshold,
                        apexOffset: height,
                        cornerOffset: height,
                        transform: rotation
                    )
                    let expected = try closedForm(inches: band.threshold, start: centered.start, height: height)
                    XCTAssertGreaterThan(expected, try RoomArchitecturalUnits.meters(fromInches: band.threshold), message)
                    try assertMeasurement(
                        scene,
                        route: route(centered, transform: rotation),
                        expected: expected,
                        band: band.above,
                        accuracy: 1e-12,
                        message
                    )
                }
            }
        }
    }

    /// The apex and the block corner are on the route line. Both endpoints are on the line, so the segment between them
    /// is a genuine supporting-line limit, and its length is the width itself, which lies below its threshold.
    func testOnLineEndpointsKeepTheirSegmentAsTheLimit() throws {
        for band in bands {
            let message = "on-line, \(band.threshold) inches"
            let scene = try scene(inches: band.threshold, apexOffset: 0, cornerOffset: 0)
            let width = 1.5 + (try RoomArchitecturalUnits.meters(fromInches: band.threshold) - shortfall) - apexX
            try assertMeasurement(
                scene,
                route: route(centered),
                expected: width,
                band: band.below,
                accuracy: 1e-12,
                message
            )
        }
    }

    /// The on-line scene rotated about a pivot 0.2 above the line, so every rotated coordinate is rounded and the apex is
    /// not the pivot. The segment between the rotated endpoints is still a genuine limit, and its length is the width W,
    /// which lies below its threshold.
    func testRotatedOnLineEndpointsKeepTheirSegmentAsTheLimit() throws {
        for angle in [0.3, -0.7] {
            let pivot = p(apexX, routeLine + 0.2)
            let rotation: (Point) -> Point = { self.rotate($0, about: pivot, by: angle) }
            for band in bands {
                let message = "rotated on-line \(angle) rad, \(band.threshold) inches"
                let scene = try scene(
                    inches: band.threshold,
                    apexOffset: 0,
                    cornerOffset: 0,
                    transform: rotation
                )
                let width = 1.5 + (try RoomArchitecturalUnits.meters(fromInches: band.threshold) - shortfall) - apexX
                try assertMeasurement(
                    scene,
                    route: route(centered, transform: rotation),
                    expected: width,
                    band: band.below,
                    accuracy: 1e-12,
                    message
                )
            }
        }
    }

    /// The apex is above the line by d and the block corner is below it by d, with d far above the tolerance band. The
    /// connector between them crosses the line at x = (1.5 + xr) / 2. At 36 and 42 inches that station lies inside the
    /// centered leg, so ordinary crossing supplies the width, and its length is hypot(W, 2d). At 48 inches the crossing
    /// lies past the leg end, so the connector is not a limit, and the infimum is the leg-end-limited chord, which is
    /// longer than W. No chord between these boundaries is shorter than W, because every triangle point lies at x <= 1.5
    /// and every block point at x >= xr. Each case is also checked under a rotation about the apex.
    func testOppositeSideConnectorAboveToleranceKeepsItsWidthAtEveryThreshold() throws {
        let height = 5e-9
        let rotations: [(name: String, transform: (Point) -> Point)] = [
            ("identity", { $0 }),
            ("rotated 0.3", { self.rotate($0, about: self.p(self.apexX, self.routeLine), by: 0.3) }),
            ("rotated -0.7", { self.rotate($0, about: self.p(self.apexX, self.routeLine), by: -0.7) }),
        ]
        for rotation in rotations {
            for band in bands {
                let message = "opposite sides, \(band.threshold) inches, d=\(height), \(rotation.name)"
                let scene = try scene(
                    inches: band.threshold,
                    apexOffset: height,
                    cornerOffset: -height,
                    transform: rotation.transform
                )
                let expected = try oppositeSideExpected(inches: band.threshold, height: height)
                try assertMeasurement(
                    scene,
                    route: route(centered, transform: rotation.transform),
                    expected: expected,
                    band: band.below,
                    accuracy: 1e-12,
                    message
                )
                if band.threshold == 48, rotation.name == "identity" {
                    XCTAssertEqual(expected, 1.219199999655039, accuracy: 1e-12, "the leg-end-limited 48 inch width")
                }
            }
        }
    }
}
