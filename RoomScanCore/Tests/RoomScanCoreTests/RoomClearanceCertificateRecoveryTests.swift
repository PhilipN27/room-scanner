import Foundation
import XCTest
@testable import RoomScanCore

/// Certificate recovery through the two limit sources that propose a conflicted polygon-polygon axis chord (VAL-CORE-025,
/// VAL-CORE-026). The scene is the round-4 pair of faces, with an off-axis column whose stored center minus radius equals
/// the 80 inch face line exactly. Each path is first shown to propose the face chord by its own membership check, so the
/// recovery is not inferred from the shared enclosure code.
///
/// - Connector-derived limit: both faces start at `station + offset`, so the face chord joins two polygon corners and is
///   a free connector. The route leg runs along the chord's own line from 60 to 70 inches. Both chord endpoints lie on
///   that line, so no endpoint is strictly on either side and ordinary crossing rejects the chord. The closure-limit
///   approach admits the connector through `approachLeg`, and the certificate then makes it exact.
/// - Supporting-line hit pair: the faces start at 80 inches, and a leg along the chord's own line from 60 to 70 inches
///   has consecutive boundary hits at the lower face top and the upper face bottom. Those hits form the limit, and the
///   leg touches no obstruction.
///
/// The connector scene is not isolated from the hit pair. Its leg lies on the chord's line, so the supporting-line hits
/// also pair the two corners and propose the same chord. The connector test therefore asserts the connector predicates
/// directly (membership, ordinary rejection, and approach admission) and does not claim that the hit pair is absent.
///
/// The column conflicts at the face endpoint, so the raw resolution keeps its conflict. Only the independent polygon
/// certificate lets the chord be exact, and the public route then reports green at exactly 1.2192 m with a point
/// enclosure.
final class RoomClearanceCertificateRecoveryTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint
    private typealias Support = RoomClearanceTestSupport
    private typealias Leg = RoomClearanceCrosscut.Leg

    /// The stored canonical coordinates of the scene, in meters.
    private struct Values {
        let station: Double
        let lowTop: Double
        let bottom: Double
        let radius: Double
        let legStart: Double
        let legEnd: Double

        init() throws {
            station = try Support.inches(100)
            lowTop = try Support.inches(32)
            bottom = try Support.inches(80)
            radius = 0x1p-3
            legStart = try Support.inches(60)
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

    /// Two variants: the chord runs along x instead of z, and the holes are listed in reverse order.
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

    /// The round-4 pair of faces. Both faces start at `faceLeft`, which is 80 inches unless a test moves the chord's
    /// station onto a face corner. The column stays at the center station.
    private func scene(_ variant: Variant, _ values: Values, faceLeft: Double? = nil) throws -> RoomArchitecturalScene {
        let left = try faceLeft ?? Support.inches(80)
        let lower = try face(
            "hole.low",
            variant,
            x: (left, try Support.inches(120)),
            z: (try Support.inches(16), values.lowTop)
        )
        let upper = try face(
            "hole.upper",
            variant,
            x: (left, try Support.inches(120)),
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

    /// True when the two points are the same chord, in either order.
    private func isSameChord(_ candidate: RoomClearanceClosureLimits.Candidate, _ first: Point, _ second: Point) -> Bool {
        (candidate.first == first && candidate.second == second) || (candidate.first == second && candidate.second == first)
    }

    private func isSameConnector(_ connector: RoomClearanceCrosscut.Connector, _ first: Point, _ second: Point) -> Bool {
        (connector.first == first && connector.second == second) || (connector.first == second && connector.second == first)
    }

    // MARK: Connector-derived limit path

    /// The ordinary-rejected connector path. The leg is the chord's own line, from 60 to 70 inches, so both chord endpoints
    /// lie on the leg's line and no endpoint is strictly on a side. Ordinary crossing therefore rejects the chord. The
    /// closure-limit approach accepts it through its connector form, and the certificate must recover its exact length.
    ///
    /// The 60 inch start matches the hit-pair leg. The merged supporting-line hit at the upper corner is then the exact
    /// corner. A 40 inch start over the same faces keeps a parametric hit one ulp below the corner, which the certificate
    /// cannot certify, so that scene reports an uncertain width. That is the existing hit merge, not this certificate.
    func testConnectorDerivedLimitRecoversTheExactFaceChordThroughTheCertificate() throws {
        let values = try Values()
        for offset in [-5e-9, -1e-9, 1e-9, 5e-9] {
            for variant in Variant.all {
                let message = "offset \(offset), \(variant)"
                let scene = try scene(variant, values, faceLeft: values.station + offset)
                let obstacles = RoomClearanceObstacles(scene: scene)
                let route = [
                    variant.point(values.station + offset, values.legStart),
                    variant.point(values.station + offset, values.legEnd)
                ]
                let routeLegs = legs(route)
                let lower = variant.point(values.station + offset, values.lowTop)
                let upper = variant.point(values.station + offset, values.bottom)

                let raw = RoomClearanceCrosscut.resolvedAxisChord(
                    RoomClearanceCrosscut.Connector(first: lower, second: upper),
                    shapes: obstacles.shapes
                )
                XCTAssertTrue(raw.hasConflictingCircle, "\(message): the raw resolution keeps its circle conflict")
                XCTAssertFalse(raw.isExact, "\(message): the raw resolution is not exact")
                XCTAssertTrue(
                    RoomClearanceCrosscut.connectors(obstacles.shapes, legs: routeLegs).contains { isSameConnector($0, lower, upper) },
                    "\(message): the chord is proposed as a connector"
                )
                XCTAssertNil(
                    RoomClearanceCrosscut.crossedLeg(lower, upper, legs: routeLegs),
                    "\(message): ordinary crossing rejects the chord, because both endpoints lie on the leg's line"
                )
                XCTAssertTrue(
                    RoomClearanceCrosscut.isFreeCrosscut(lower, upper, shapes: obstacles.shapes, isInRoom: obstacles.isInRoom),
                    "\(message): the chord itself is free"
                )
                XCTAssertEqual(
                    RoomClearanceClosureLimits.approachLeg(
                        lower,
                        upper,
                        legs: routeLegs,
                        shapes: obstacles.shapes,
                        isInRoom: obstacles.isInRoom
                    ),
                    0,
                    "\(message): the closure-limit approach accepts the connector"
                )

                let result = try XCTUnwrap(
                    RoomClearanceCrosscut.minimum(legs: routeLegs, shapes: obstacles.shapes, isInRoom: obstacles.isInRoom),
                    message
                )
                XCTAssertEqual(result.lengthMeters, values.face, "\(message): the length is the exact face chord")
                XCTAssertEqual(result.lowerBoundMeters, values.face, "\(message): the certified connector is a point")
                XCTAssertEqual(result.upperBoundMeters, values.face, "\(message): the certified connector is a point")

                let measurement = Support.assertEvaluated(
                    try RouteSceneSupport.evaluate(scene, route),
                    color: .green,
                    label: .optimal
                )
                XCTAssertEqual(measurement?.measuredMeters, values.face, "\(message): the public width is exactly 1.2192 m")
            }
        }
    }

    // MARK: Supporting-line hit-pair path

    /// The supporting-line hit-pair path. The leg runs along the face chord's own line from 60 to 70 inches, so the
    /// consecutive boundary hits on that line are the lower face top and the upper face bottom. The certificate must
    /// recover that pair's exact length, and the leg itself touches no obstruction.
    func testSupportingLineHitPairRecoversTheExactFaceChordThroughTheCertificate() throws {
        let values = try Values()
        for offset in [-5e-9, -1e-9, 1e-9, 5e-9] {
            for variant in Variant.all {
                let message = "offset \(offset), \(variant)"
                let scene = try scene(variant, values)
                let obstacles = RoomClearanceObstacles(scene: scene)
                let route = [
                    variant.point(values.station + offset, values.legStart),
                    variant.point(values.station + offset, values.legEnd)
                ]
                let routeLegs = legs(route)
                let lower = variant.point(values.station + offset, values.lowTop)
                let upper = variant.point(values.station + offset, values.bottom)

                let raw = RoomClearanceCrosscut.resolvedAxisChord(
                    RoomClearanceCrosscut.Connector(first: lower, second: upper),
                    shapes: obstacles.shapes
                )
                XCTAssertTrue(raw.hasConflictingCircle, "\(message): the raw resolution keeps its circle conflict")
                XCTAssertFalse(raw.isExact, "\(message): the raw resolution is not exact")
                let hitPairs = RoomClearanceClosureLimits.candidates(legs: routeLegs, shapes: obstacles.shapes, isInRoom: obstacles.isInRoom)
                XCTAssertTrue(
                    hitPairs.contains { isSameChord($0, lower, upper) },
                    "\(message): consecutive supporting-line hits propose the face chord"
                )
                XCTAssertNil(
                    RoomClearanceCrosscut.crossedLeg(lower, upper, legs: routeLegs),
                    "\(message): the collinear chord is not an ordinary crossing"
                )

                let result = try XCTUnwrap(
                    RoomClearanceCrosscut.minimum(legs: routeLegs, shapes: obstacles.shapes, isInRoom: obstacles.isInRoom),
                    message
                )
                XCTAssertEqual(result.lengthMeters, values.face, "\(message): the length is the exact face chord")
                XCTAssertEqual(result.lowerBoundMeters, values.face, "\(message): the certified hit pair is a point")
                XCTAssertEqual(result.upperBoundMeters, values.face, "\(message): the certified hit pair is a point")

                let measurement = Support.assertEvaluated(
                    try RouteSceneSupport.evaluate(scene, route),
                    color: .green,
                    label: .optimal
                )
                XCTAssertEqual(measurement?.measuredMeters, values.face, "\(message): the public width is exactly 1.2192 m")
            }
        }
    }
}
