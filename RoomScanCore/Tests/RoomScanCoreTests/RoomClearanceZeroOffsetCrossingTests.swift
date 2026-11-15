import Foundation
import XCTest
@testable import RoomScanCore

/// Public-validator regressions for one-sided connectors that a fixed-offset witness used to approach (M1R4-B1).
///
/// The scene has a triangular floor hole whose apex is `(1.5, 2.63 + d)` and a block whose lower-left corner is
/// `(xr, 2.63 + d)`. The connector between them lies strictly above the route line `z = 2.63`, so no sequence of valid
/// crosscuts approaches it. The former solver accepted it anyway, and its length became the reported width. The true
/// infimum is the chord from the block corner through the leg's origin station `s`, with the closed form
///
///     b = xr - 1.5,   q = b d / (xr - s - d),   L = sqrt((b + q)^2 + q^2),
///
/// which is `b sqrt(v^2 + d^2) / (v - d)` for `v = xr - s`. Each threshold stores `xr = 1.5 + (threshold - 2e-8)`, as
/// the reproduction does, so the apex offset `d` alone decides which band the infimum reaches.
final class RoomClearanceZeroOffsetCrossingTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint

    private struct Threshold {
        let inches: Double
        let color: RoomClearanceColor
        let label: RoomClearanceLabel
    }

    private struct Route {
        let name: String
        let start: Double
        let end: Double
    }

    /// The 36, 42, and 48 inch bands. A threshold-above infimum lands in the band of its own threshold.
    private let thresholds = [
        Threshold(inches: 36, color: .amber, label: .minimumCompliant),
        Threshold(inches: 42, color: .amber, label: .warning),
        Threshold(inches: 48, color: .green, label: .optimal),
    ]

    /// The centered route and the short route of the reproduction, both on the line `z = 2.63`.
    private let routes = [
        Route(name: "centered", start: 1.8, end: 2.1),
        Route(name: "short", start: 1.5001, end: 1.5005),
    ]

    private let routeLine = 2.63

    private func p(_ x: Double, _ z: Double) -> Point {
        RouteSceneSupport.point(x, z)
    }

    /// The block corner station `xr`, which stores the threshold minus 2e-8 meters from the apex station 1.5.
    private func cornerStation(inches: Double) throws -> Double {
        let meters = try RoomArchitecturalUnits.meters(fromInches: inches)
        return 1.5 + (meters - 2e-8)
    }

    /// The reproduced scene: a triangle whose apex sits `d` meters above the route line, and a block whose lower-left
    /// corner is level with that apex. The outline is the same 6 by 5.3 meter rectangle as the reproduction.
    private func scene(inches: Double, offset d: Double) throws -> RoomArchitecturalScene {
        let xr = try cornerStation(inches: inches)
        let apexZ = routeLine + d
        let triangle = [p(1.5, apexZ), p(1.09, apexZ - 0.41), p(1.09, apexZ + 0.41)]
        let block = [p(xr, apexZ), p(xr + 0.2, apexZ), p(xr + 0.2, 3.3), p(xr, 3.3)]
        return try RouteSceneSupport.scene(
            outline: RouteSceneSupport.rectangle(minX: 0, minZ: 0, maxX: 6, maxZ: 5.3),
            holes: [(name: "hole.triangle", corners: triangle), (name: "hole.block", corners: block)]
        )
    }

    /// The closed-form infimum of the connector family on a leg whose origin station is `s`.
    private func closedFormInfimum(inches: Double, station s: Double, offset d: Double) throws -> Double {
        let xr = try cornerStation(inches: inches)
        let b = xr - 1.5
        let q = b * d / (xr - s - d)
        return ((b + q) * (b + q) + q * q).squareRoot()
    }

    private func assertInfimum(
        _ threshold: Threshold,
        route: Route,
        offset d: Double,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let label = "\(threshold.inches) in, \(route.name) route, d=\(d)"
        let scene = try scene(inches: threshold.inches, offset: d)
        let result = try RouteSceneSupport.evaluate(scene, [p(route.start, routeLine), p(route.end, routeLine)])
        let measurement = try XCTUnwrap(result.measurement, label, file: file, line: line)
        let meters = try RoomArchitecturalUnits.meters(fromInches: threshold.inches)
        let expected = try closedFormInfimum(inches: threshold.inches, station: route.start, offset: d)
        // The infimum must clear its threshold by far more than rounding, so the band is decided rather than uncertain.
        XCTAssertGreaterThan(expected - meters, 1e-9, label, file: file, line: line)
        XCTAssertEqual(measurement.measuredMeters, expected, accuracy: 1e-12, label, file: file, line: line)
        XCTAssertEqual(measurement.color, threshold.color, label, file: file, line: line)
        XCTAssertEqual(measurement.label, threshold.label, label, file: file, line: line)
    }

    // MARK: Reproduced offset

    /// At d = 3e-8 the former 0.91439998, 1.06679998, and 1.21919998 same-side witnesses are gone. Each threshold and
    /// both routes return the closed-form infimum in the band above that threshold.
    func testReproducedOffsetReturnsTheClosedFormInfimumAtEveryThresholdOnBothRoutes() throws {
        for threshold in thresholds {
            for route in routes {
                try assertInfimum(threshold, route: route, offset: 3e-8)
            }
        }
    }

    // MARK: Persistence and control offsets

    /// The one-sided connector is accepted at offsets whose witness travel stays inside the 1e-7 neighborhood, so the
    /// same false width remains at 5e-8 and 6e-8. At 8e-8 the travel exceeds that neighborhood, and the former correct
    /// value must not move.
    func testPersistenceAndControlOffsetsReturnTheClosedFormInfimumOnBothRoutes() throws {
        for d in [5e-8, 6e-8, 8e-8] {
            for threshold in thresholds {
                for route in routes {
                    try assertInfimum(threshold, route: route, offset: d)
                }
            }
        }
    }

    // MARK: Approach control

    /// The same-side connector is rejected by exact sign on each route leg, before any witness offset is solved.
    func testSameSideApexConnectorIsNotApproachedOnEitherRouteLeg() throws {
        let d = 3e-8
        for threshold in thresholds {
            let scene = try scene(inches: threshold.inches, offset: d)
            let obstacles = RoomClearanceObstacles(scene: scene)
            let xr = try cornerStation(inches: threshold.inches)
            for route in routes {
                let leg = RoomClearanceCrosscut.Leg(from: p(route.start, routeLine), to: p(route.end, routeLine))
                XCTAssertNil(
                    RoomClearanceClosureLimits.approachLeg(
                        p(1.5, routeLine + d),
                        p(xr, routeLine + d),
                        legs: [leg],
                        shapes: obstacles.shapes,
                        isInRoom: obstacles.isInRoom
                    ),
                    "\(threshold.inches) in, \(route.name) route"
                )
            }
        }
    }
}
