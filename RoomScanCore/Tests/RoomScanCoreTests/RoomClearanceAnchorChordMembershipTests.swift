import Foundation
import XCTest
@testable import RoomScanCore

/// An anchor trusted only on its applicable closed chord (m1-route-anchor-chord-membership-fix, M1R6-B1).
///
/// Round six found that a connector's anchor was used without checking that it lies on the connector's own chord.
/// The disclosed scene has an apex at `(1.5, 2.63 + 1e-13)` and a block corner at `(xr, 2.63 + 1e-13)`, with
/// `xr = 1.5 + (threshold - 1e-14)`. The horizontal chord between them is `xr - 1.5` long, one shortfall below the
/// threshold. Its anchor `(1.5005, 2.63)` is the leg origin, but the chord sits 1e-13 above it, so the anchor is off
/// the chord. The false chord was then admitted as an ordinary crossing and reported red.
///
/// The expected widths are exact infimums. `oracle_matrix.py` in the readiness directory computes them with Python
/// `Fraction` arithmetic over the same stored doubles. Its floor and ceiling doubles give the exact enclosure, so the
/// reported enclosure must contain each exact value, and the public width must agree within `accuracy`.
final class RoomClearanceAnchorChordMembershipTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint
    private typealias Band = (color: RoomClearanceColor, label: RoomClearanceLabel)
    private typealias Crosscut = RoomClearanceCrosscut

    /// The sub-band accuracy of a public width. The stored coordinates are near 2.4, so one rounding step is about 4e-16.
    private let accuracy = 2e-15
    private let routeLine = 2.63
    private let shortfall = 1e-14
    private let offset = 1e-13
    private let zMirrorLine = 5.3

    /// The public-route thresholds, which the validator passes to `RoomClearanceCrosscut.minimum`.
    private let publicThresholds = [
        RoomClearanceThresholds.publicRouteMinimumMeters,
        RoomClearanceThresholds.publicRouteWarningMeters,
        RoomClearanceThresholds.publicRouteOptimalMeters,
    ]

    /// The exact infimum of each threshold scene, as the floor and ceiling doubles of its exact length from
    /// `oracle_matrix.py`. The public width is the floor, and the band is the one for a width just above the threshold.
    private let exactInfimums: [(threshold: Double, lower: Double, upper: Double, band: Band)] = [
        (0.9144, 0.9144000000000898, 0.9144000000000899, (.amber, .minimumCompliant)),
        (1.0668, 1.06680000000009, 1.0668000000000901, (.amber, .warning)),
        (1.2192, 1.21920000000009, 1.2192000000000902, (.green, .optimal)),
    ]

    private func p(_ x: Double, _ z: Double) -> Point {
        RouteSceneSupport.point(x, z)
    }

    /// Reflects `point` about `z = 5.3` when `zMirrored`. It is one IEEE subtraction, as in the readiness oracle.
    private func mirror(_ point: Point, _ zMirrored: Bool) -> Point {
        zMirrored ? Point(x: point.x, z: zMirrorLine - point.z) : point
    }

    private var apexZ: Double { routeLine + offset }
    private var cornerZ: Double { routeLine + offset }

    private func blockCornerX(_ threshold: Double) -> Double {
        1.5 + (threshold - shortfall)
    }

    /// The disclosed scene for one threshold. The triangle has its apex at `(1.5, apexZ)` and its lower edge ends at
    /// `(1.09, apexZ - 0.41)`. The block's corner sits at `(xr, cornerZ)`.
    private func disclosedScene(_ threshold: Double, zMirrored: Bool) throws -> RoomArchitecturalScene {
        let xr = blockCornerX(threshold)
        let triangle = [p(1.5, apexZ), p(1.09, apexZ - 0.41), p(1.09, apexZ + 0.41)].map { mirror($0, zMirrored) }
        let block = [p(xr, cornerZ), p(xr + 0.2, cornerZ), p(xr + 0.2, 3.3), p(xr, 3.3)].map { mirror($0, zMirrored) }
        let outline = RouteSceneSupport.rectangle(minX: 0, minZ: 0, maxX: 6, maxZ: zMirrorLine).map { mirror($0, zMirrored) }
        return try RouteSceneSupport.scene(
            outline: outline,
            holes: [(name: "hole.triangle", corners: triangle), (name: "hole.block", corners: block)]
        )
    }

    /// The route's leg, origin, and end, with the route itself mirrored when `zMirrored`.
    private func verticalRoute(zMirrored: Bool, reversed: Bool) -> [Point] {
        let route = [p(1.5005, routeLine), p(1.5005, 0.5)].map { mirror($0, zMirrored) }
        return reversed ? route.reversed() : route
    }

    /// The four variants the disclosed scene is checked in: vertical, reversed vertical, z-mirrored, and reversed z-mirrored.
    private let variants: [(name: String, zMirrored: Bool, reversed: Bool)] = [
        ("vertical", false, false),
        ("reversed vertical", false, true),
        ("z-mirrored", true, false),
        ("reversed z-mirrored", true, true),
    ]

    /// The leg through the route's near end `(1.5005, 2.63)`, down to `(1.5005, 0.5)`, and its reverse.
    private var leg: Crosscut.Leg { Crosscut.Leg(from: p(1.5005, routeLine), to: p(1.5005, 0.5)) }
    private var reversedLeg: Crosscut.Leg { Crosscut.Leg(from: p(1.5005, 0.5), to: p(1.5005, routeLine)) }
    private var anchor: Point { p(1.5005, routeLine) }

    // MARK: Public matrix

    /// Each variant at each threshold returns the exact infimum of its scene, in its band. The reported enclosure
    /// contains that exact value. The old horizontal apex-to-corner witness is not the selected segment, in either order.
    func testDisclosedApexCornerSceneReturnsExactInfimumsInEveryVariantAndBand() throws {
        for variant in variants {
            for infimum in exactInfimums {
                let message = "\(variant.name), threshold \(infimum.threshold)"
                let scene = try disclosedScene(infimum.threshold, zMirrored: variant.zMirrored)
                let route = verticalRoute(zMirrored: variant.zMirrored, reversed: variant.reversed)
                let measurement = try XCTUnwrap(RouteSceneSupport.evaluate(scene, route).measurement, message)
                XCTAssertEqual(measurement.measuredMeters, infimum.lower, accuracy: accuracy, message)
                XCTAssertEqual(measurement.color, infimum.band.color, message)
                XCTAssertEqual(measurement.label, infimum.band.label, message)

                let obstacles = RoomClearanceObstacles(scene: scene)
                let legs = zip(route, route.dropFirst()).map { Crosscut.Leg(from: $0.0, to: $0.1) }
                let crosscut = try XCTUnwrap(
                    Crosscut.minimum(legs: legs, shapes: obstacles.shapes, isInRoom: obstacles.isInRoom, thresholds: publicThresholds),
                    message
                )
                // The floor and ceiling doubles bracket the exact length, so containing both contains the exact value.
                XCTAssertLessThanOrEqual(crosscut.lowerBoundMeters, infimum.lower, "\(message), enclosure lower bound")
                XCTAssertGreaterThanOrEqual(crosscut.upperBoundMeters, infimum.upper, "\(message), enclosure upper bound")

                let xr = blockCornerX(infimum.threshold)
                let apex = mirror(p(1.5, apexZ), variant.zMirrored)
                let corner = mirror(p(xr, cornerZ), variant.zMirrored)
                let oldWitness = RoomClearanceSegment(start: apex, end: corner)
                XCTAssertFalse(measurement.segments.contains(oldWitness), "\(message), old apex-to-corner witness")
                XCTAssertFalse(
                    measurement.segments.contains(RoomClearanceSegment(start: corner, end: apex)),
                    "\(message), old apex-to-corner witness, reversed"
                )
            }
        }
    }

    // MARK: Ordinary terminal crossing

    /// The off-chord anchor is not the crossing of the chord with the leg. Its chord crosses above the leg origin, so the
    /// chord is not a terminal crossing of the leg in either chord order or leg order.
    func testOffChordTerminalAnchorDoesNotDecideTheCrossingInAnyOrder() {
        let xr = blockCornerX(0.9144)
        let apex = p(1.5, apexZ)
        let corner = p(xr, cornerZ)
        for legs in [[leg], [reversedLeg]] {
            XCTAssertNil(Crosscut.crossedLeg(apex, corner, legs: legs, anchor: anchor), "apex to corner, legs \(legs)")
            XCTAssertNil(Crosscut.crossedLeg(corner, apex, legs: legs, anchor: anchor), "corner to apex, legs \(legs)")
        }
    }

    /// The anchor's exact orientation with the off-chord chord is nonzero, so it is not on the chord. The sign flips with
    /// the chord order.
    func testOffChordAnchorHasNonzeroExactOrientationWithItsChord() {
        let xr = blockCornerX(0.9144)
        let apex = RoomClearanceExactPoint(p(1.5, apexZ))
        let corner = RoomClearanceExactPoint(p(xr, cornerZ))
        let exactAnchor = RoomClearanceExactPoint(anchor)
        XCTAssertEqual(RoomClearanceExactPredicates.orientation(apex, corner, exactAnchor), -1, "apex to corner")
        XCTAssertEqual(RoomClearanceExactPredicates.orientation(corner, apex, exactAnchor), 1, "corner to apex")
    }

    /// The same anchor on the chord at `z = 2.63` is the chord's exact crossing, so it decides the terminal in both orders.
    func testOnChordTerminalAnchorDecidesTheCrossingInBothChordAndLegOrders() {
        let xr = blockCornerX(0.9144)
        let first = p(1.5, routeLine)
        let second = p(xr, routeLine)
        XCTAssertEqual(Crosscut.crossedLeg(first, second, legs: [leg], anchor: anchor), 0, "on-chord control")
        XCTAssertEqual(Crosscut.crossedLeg(second, first, legs: [leg], anchor: anchor), 0, "on-chord control, reversed chord")
        XCTAssertEqual(Crosscut.crossedLeg(first, second, legs: [reversedLeg], anchor: anchor), 0, "on-chord control, reversed leg")
        XCTAssertEqual(Crosscut.crossedLeg(second, first, legs: [reversedLeg], anchor: anchor), 0, "on-chord, reversed chord and leg")
    }

    /// An anchor on the chord and on the leg's line, but outside the closed leg, is not a crossing. It must not fall through
    /// to the stored chord, so the result is nil.
    func testOnChordAnchorOutsideTheClosedLegIsNotACrossing() {
        let above = p(1.5005, 3.0)
        XCTAssertNil(Crosscut.crossedLeg(p(1.5, 3.0), p(2.0, 3.0), legs: [leg], anchor: above), "anchor beyond the leg end")
        XCTAssertNil(Crosscut.crossedLeg(p(2.0, 3.0), p(1.5, 3.0), legs: [leg], anchor: above), "anchor beyond the leg end, reversed")
    }

    /// A chord that passes through the leg's end in the scene's decimal coordinates, but whose stored doubles miss that end by
    /// a few units in the last place, still decides the terminal. A real offset, such as the disclosed `1e-13`, does not.
    func testChordThatMissesTheLegEndByRoundingStillDecidesTheTerminal() {
        let tieLeg = Crosscut.Leg(from: p(3.0476698, 1.524), to: p(3.048, 1.524))
        let first = p(6.1722, -0.0762)
        let second = p(-0.0762, 3.1242)
        let tieAnchor = p(3.048, 1.524)
        XCTAssertNotEqual(
            RoomClearanceExactPredicates.orientation(
                RoomClearanceExactPoint(first),
                RoomClearanceExactPoint(second),
                RoomClearanceExactPoint(tieAnchor)
            ),
            0,
            "the stored chord misses the anchor exactly"
        )
        XCTAssertEqual(Crosscut.crossedLeg(first, second, legs: [tieLeg], anchor: tieAnchor), 0, "rounded tie")
        XCTAssertEqual(Crosscut.crossedLeg(second, first, legs: [tieLeg], anchor: tieAnchor), 0, "rounded tie, reversed")
    }

    // MARK: Waypoint fallback

    /// Two legs turn at `(1.5005, 2.63)`. The off-chord chord misses the waypoint on its own chord, so the fallback must not
    /// admit it through the waypoint anchor in either order.
    func testOffChordWaypointAnchorDoesNotAdmitTheChordInAnyOrder() {
        let turning = [
            Crosscut.Leg(from: p(0.5005, routeLine), to: p(1.5005, routeLine)),
            Crosscut.Leg(from: p(1.5005, routeLine), to: p(1.5005, 0.5)),
        ]
        let xr = blockCornerX(0.9144)
        let apex = p(1.5, apexZ)
        let corner = p(xr, cornerZ)
        XCTAssertNil(Crosscut.crossedLeg(apex, corner, legs: turning, anchor: anchor), "waypoint fallback, off-chord")
        XCTAssertNil(Crosscut.crossedLeg(corner, apex, legs: turning, anchor: anchor), "waypoint fallback, off-chord, reversed")
    }

    /// The same two legs with the chord at `z = 2.63` pass through the waypoint, and the incident leg 1 decides.
    func testOnChordWaypointAnchorReturnsTheIncidentLeg() {
        let turning = [
            Crosscut.Leg(from: p(0.5005, routeLine), to: p(1.5005, routeLine)),
            Crosscut.Leg(from: p(1.5005, routeLine), to: p(1.5005, 0.5)),
        ]
        let xr = blockCornerX(0.9144)
        let first = p(1.5, routeLine)
        let second = p(xr, routeLine)
        XCTAssertEqual(Crosscut.crossedLeg(first, second, legs: turning, anchor: anchor), 1, "on-chord control")
        XCTAssertEqual(Crosscut.crossedLeg(second, first, legs: turning, anchor: anchor), 1, "on-chord control, reversed")
    }

    // MARK: Closure limits

    /// The disclosed off-chord connector is not approached through the leg origin, in either endpoint order. Its stored
    /// block corner and computed apex are the connector's own endpoints.
    func testDisclosedOffChordConnectorIsNotApproachedThroughTheLegOrigin() throws {
        let scene = try disclosedScene(0.9144, zMirrored: false)
        let obstacles = RoomClearanceObstacles(scene: scene)
        let corner = RoomClearanceEndpoint.stored(p(blockCornerX(0.9144), cornerZ))
        let apex = RoomClearanceEndpoint.computed(p(1.5, apexZ))
        XCTAssertNil(RoomClearanceClosureLimits.approachLeg(
            corner,
            apex,
            anchor: anchor,
            legs: [leg],
            shapes: obstacles.shapes,
            isInRoom: obstacles.isInRoom
        ), "corner to apex")
        XCTAssertNil(RoomClearanceClosureLimits.approachLeg(
            apex,
            corner,
            anchor: anchor,
            legs: [leg],
            shapes: obstacles.shapes,
            isInRoom: obstacles.isInRoom
        ), "apex to corner")
    }

    /// An endpoint on the leg's line one shortfall beyond its origin is not approached through an off-chord anchor at the
    /// origin. Its own station lies outside the closed leg. The anchor is not on the chord, so it is ignored, and the approach
    /// is rejected with that anchor as it is without one, in both endpoint orders.
    func testOffChordAnchorDoesNotApproachAnOnLineEndpointBeyondTheLegOrigin() throws {
        let scene = try RouteSceneSupport.scene(
            outline: RouteSceneSupport.rectangle(minX: 0, minZ: 0, maxX: 6, maxZ: zMirrorLine),
            holes: [
                (name: "hole.apex", corners: [p(1.5005, apexZ), p(1.9, 2.3), p(1.9, 2.9)]),
                (name: "hole.block", corners: [p(1.0, 2.0), p(1.2, 2.0), p(1.2, 2.2), p(1.0, 2.2)]),
            ]
        )
        let obstacles = RoomClearanceObstacles(scene: scene)
        let onLine = RoomClearanceEndpoint.stored(p(1.5005, apexZ))
        let block = RoomClearanceEndpoint.stored(p(1.2, 2.2))
        XCTAssertNil(RoomClearanceClosureLimits.approachLeg(
            onLine,
            block,
            legs: [leg],
            shapes: obstacles.shapes,
            isInRoom: obstacles.isInRoom
        ), "no anchor, endpoint order")
        XCTAssertNil(RoomClearanceClosureLimits.approachLeg(
            onLine,
            block,
            anchor: anchor,
            legs: [leg],
            shapes: obstacles.shapes,
            isInRoom: obstacles.isInRoom
        ), "off-chord anchor, endpoint order")
        XCTAssertNil(RoomClearanceClosureLimits.approachLeg(
            block,
            onLine,
            anchor: anchor,
            legs: [leg],
            shapes: obstacles.shapes,
            isInRoom: obstacles.isInRoom
        ), "off-chord anchor, reversed order")
    }

    /// The exact rational connector through the leg origin is approached even though its rounded chord misses the anchor.
    /// Its exact chord passes through the anchor, so the closure path must use exact rational coordinates, not the rounded
    /// double that a stored-double guard would test.
    func testExactRationalConnectorThroughTheLegOriginIsApproachedWhenItsRoundedChordMissesTheAnchor() throws {
        let scene = try disclosedScene(0.9144, zMirrored: false)
        let obstacles = RoomClearanceObstacles(scene: scene)
        let legs = [leg]
        let connector = try XCTUnwrap(
            Crosscut.connectors(obstacles.shapes, legs: legs).first { connector in
                guard let anchor = connector.anchor else {
                    return false
                }
                let first = RoomClearanceEndpoint(point: connector.first, provenance: connector.firstProvenance)
                let second = RoomClearanceEndpoint(point: connector.second, provenance: connector.secondProvenance)
                let roundedSign = RoomClearanceExactPredicates.orientation(
                    RoomClearanceExactPoint(first.point),
                    RoomClearanceExactPoint(second.point),
                    RoomClearanceExactPoint(anchor)
                )
                let exactSign = RoomClearanceRationalPoint.orientation(first.exactPoint, second.exactPoint, .stored(anchor))
                return roundedSign != 0 && exactSign == 0
            },
            "an exact connector whose rounded chord misses its exact anchor"
        )
        let first = RoomClearanceEndpoint(point: connector.first, provenance: connector.firstProvenance)
        let second = RoomClearanceEndpoint(point: connector.second, provenance: connector.secondProvenance)
        let exactAnchor = try XCTUnwrap(connector.anchor)
        XCTAssertEqual(
            RoomClearanceClosureLimits.approachLeg(
                first,
                second,
                anchor: exactAnchor,
                legs: legs,
                shapes: obstacles.shapes,
                isInRoom: obstacles.isInRoom
            ),
            0,
            "exact rational connector through the leg origin"
        )
        XCTAssertEqual(
            RoomClearanceClosureLimits.approachLeg(
                second,
                first,
                anchor: exactAnchor,
                legs: legs,
                shapes: obstacles.shapes,
                isInRoom: obstacles.isInRoom
            ),
            0,
            "exact rational connector through the leg origin, reversed"
        )
    }
}
