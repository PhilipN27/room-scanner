import Foundation
import XCTest
@testable import RoomScanCore

/// The 40 inch exact-equal tangent-circle regression (m1-route-exact-equal-global-lower-bound-fix).
///
/// The scene is the round-four pair of faces with an off-axis column whose stored center minus radius equals the 80 inch
/// face line exactly. Both faces start at `station + offset`, so the face chord joins two polygon corners and is a free
/// connector. Every point of the column lies at or above the 80 inch plane, so every crosscut from the lower face top to
/// the upper boundary is at least the exact face chord, `bottom - lowTop`, which is the stored double 1.2192 m.
///
/// At a 60 inch leg start, every case is exact green. At a 40 inch start, the same faces propose a circle-root chord
/// whose stored length rounds one ulp below the face chord. Its exact length is not shorter than the face, so the global
/// lower-bound proof excludes it, and the exact face chord is the whole enclosure. The round-four protruding circle must
/// stay uncertain, which `RoomClearanceRadialCircleConflictTests` pins.
final class RoomClearanceExactEqualTangentTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint
    private typealias Support = RoomClearanceTestSupport
    private typealias Leg = RoomClearanceCrosscut.Leg

    /// The stored canonical coordinates of the scene, in meters.
    private struct Values {
        let station: Double
        let lowTop: Double
        let bottom: Double
        let radius: Double
        let legEnd: Double

        init() throws {
            station = try Support.inches(100)
            lowTop = try Support.inches(32)
            bottom = try Support.inches(80)
            radius = 0x1p-3
            legEnd = try Support.inches(70)
        }

        /// The column's center height. Its stored center minus radius equals the 80 inch face line exactly.
        var centerZ: Double {
            bottom + radius
        }

        /// The exact face chord, `bottom - lowTop`, which is the stored double 1.2192 m.
        var face: Double {
            bottom - lowTop
        }
    }

    /// The chord runs along x instead of z, and the holes are listed in reverse order.
    private struct Variant: CustomStringConvertible {
        let alongX: Bool
        let reversedShapes: Bool

        var description: String {
            "alongX=\(alongX), reversedShapes=\(reversedShapes)"
        }

        static let all: [Variant] = [
            Variant(alongX: false, reversedShapes: false),
            Variant(alongX: false, reversedShapes: true),
            Variant(alongX: true, reversedShapes: false),
            Variant(alongX: true, reversedShapes: true)
        ]

        /// The canonical `(x, z)` point in this variant's frame. A transposed variant swaps the axes.
        func point(_ x: Double, _ z: Double) -> Point {
            alongX ? Point(x: z, z: x) : Point(x: x, z: z)
        }
    }

    /// The offsets that the public regression covers, in meters. Zero is the disclosed exact-equal scene.
    private static let offsets = [0.0, -1e-9, 1e-9, -5e-9, 5e-9]

    // MARK: Builders

    private func face(
        _ name: String,
        _ variant: Variant,
        x: (Double, Double),
        z: (Double, Double)
    ) throws -> RoomArchitecturalFootprintHole {
        var corners = [
            variant.point(x.0, z.0),
            variant.point(x.1, z.0),
            variant.point(x.1, z.1),
            variant.point(x.0, z.1)
        ]
        if variant.alongX {
            corners.reverse()
        }
        return RoomArchitecturalFootprintHole(id: try Support.identifier(name), kind: .obstruction, polygonCorners: corners)
    }

    /// The round-four pair of faces, both starting at `faceLeft`. The column stays at the center station.
    private func scene(_ variant: Variant, _ values: Values, faceLeft: Double) throws -> RoomArchitecturalScene {
        let lower = try face(
            "hole.low",
            variant,
            x: (faceLeft, try Support.inches(120)),
            z: (try Support.inches(16), values.lowTop)
        )
        let upper = try face(
            "hole.upper",
            variant,
            x: (faceLeft, try Support.inches(120)),
            z: (values.bottom, values.bottom + Support.inches(2))
        )
        let column = try Support.roundColumn(
            "column.flush",
            centerMeters: variant.point(values.station, values.centerZ),
            diameterMeters: 2 * values.radius
        )
        return try Support.room(
            lengthInches: variant.alongX ? 120 : 240,
            depthInches: variant.alongX ? 240 : 120,
            includeWalls: false,
            floorHoles: variant.reversedShapes ? [upper, lower] : [lower, upper],
            columns: [column]
        )
    }

    private func legs(_ route: [Point]) -> [Leg] {
        zip(route, route.dropFirst()).map { Leg(from: $0.0, to: $0.1) }
    }

    /// Checks one exact-equal case at one leg start: the global minimum is the exact face chord as a point enclosure,
    /// and the public route is exact green at the optimal band.
    private func assertExactFaceChord(legStart: Double, offset: Double, variant: Variant, _ values: Values) throws {
        let message = "legStart \(legStart), offset \(offset), \(variant)"
        let scene = try scene(variant, values, faceLeft: values.station + offset)
        let obstacles = RoomClearanceObstacles(scene: scene)
        let route = [
            variant.point(values.station + offset, legStart),
            variant.point(values.station + offset, values.legEnd)
        ]
        let routeLegs = legs(route)

        let result = try XCTUnwrap(
            RoomClearanceCrosscut.minimum(legs: routeLegs, shapes: obstacles.shapes, isInRoom: obstacles.isInRoom),
            message
        )
        XCTAssertEqual(result.lengthMeters, values.face, "\(message): the minimum is the exact face chord")
        XCTAssertEqual(result.lowerBoundMeters, values.face, "\(message): the global enclosure starts at the face chord")
        XCTAssertEqual(result.upperBoundMeters, values.face, "\(message): the global enclosure ends at the face chord")

        let measurement = Support.assertEvaluated(
            try RouteSceneSupport.evaluate(scene, route),
            color: .green,
            label: .optimal
        )
        XCTAssertEqual(measurement?.measuredMeters, values.face, "\(message): the public width is exactly 1.2192 m")
    }

    // MARK: Public regression

    /// The 40 inch leg start. Before the global lower-bound proof, 18 of these 20 cases returned nil with an uncertain
    /// width, because an uncertain circle-root chord rounded one ulp below the face.
    func testFortyInchExactEqualSceneIsExactGreenAtEveryOffsetAndOrientation() throws {
        let values = try Values()
        let legStart = try Support.inches(40)
        for offset in Self.offsets {
            for variant in Variant.all {
                try assertExactFaceChord(legStart: legStart, offset: offset, variant: variant, values)
            }
        }
    }

    /// The 60 inch controls over the same offsets and orientations. They are exact green before the proof, and the proof
    /// must leave them that way.
    func testSixtyInchExactEqualControlsStayExactGreenAtEveryOffsetAndOrientation() throws {
        let values = try Values()
        let legStart = try Support.inches(60)
        for offset in Self.offsets {
            for variant in Variant.all {
                try assertExactFaceChord(legStart: legStart, offset: offset, variant: variant, values)
            }
        }
    }
}
