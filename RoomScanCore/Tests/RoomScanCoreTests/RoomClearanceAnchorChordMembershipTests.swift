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

    /// The decimal chord from `(0.1, -0.3)` to `(6.9, 3.3)` passes exactly through `(3.5, 1.5)`, the end of the leg from
    /// `(2, 1.5)`. Its stored doubles cross the leg line at `3.5000000000000004`, just past that end, so the rounded chord
    /// rejects the terminal. A raw anchor is trusted only as stored-double membership, which that chord fails, so it falls
    /// back to the stored chord. Only the exact rational proof places the crossing at the leg end, in both orders.
    func testChordThatMissesTheLegEndByRoundingStillDecidesTheTerminalWithItsExactProof() {
        let leg = Crosscut.Leg(from: p(2.0, 1.5), to: p(3.5, 1.5))
        let first = p(0.1, -0.3)
        let second = p(6.9, 3.3)
        let anchor = p(3.5, 1.5)
        XCTAssertNotEqual(
            RoomClearanceExactPredicates.orientation(
                RoomClearanceExactPoint(first),
                RoomClearanceExactPoint(second),
                RoomClearanceExactPoint(anchor)
            ),
            0,
            "the stored chord misses the anchor exactly"
        )
        XCTAssertNil(Crosscut.crossedLeg(first, second, legs: [leg]), "the rounded crossing lies just past the leg end")
        XCTAssertEqual(
            Crosscut.crossedLeg(first, second, legs: [leg], anchor: anchor),
            Crosscut.crossedLeg(first, second, legs: [leg]),
            "a raw anchor that the rounded chord misses is not trusted"
        )
        // Over denominator 10, the decimal endpoints have exact numerators, so their chord is exact and passes the anchor.
        let exactFirst = RoomClearanceRationalPoint(
            x: RoomClearanceExactArithmetic.expansion(1),
            z: RoomClearanceExactArithmetic.expansion(-3),
            d: RoomClearanceExactArithmetic.expansion(10)
        )
        let exactSecond = RoomClearanceRationalPoint(
            x: RoomClearanceExactArithmetic.expansion(69),
            z: RoomClearanceExactArithmetic.expansion(33),
            d: RoomClearanceExactArithmetic.expansion(10)
        )
        // The proof certifies exactly this chord, so its endpoint records are the chord's own exact records.
        let chord = RoomClearanceCertifiedChord(
            first: RoomClearanceEndpoint(point: first, provenance: .exact(exactFirst)),
            second: RoomClearanceEndpoint(point: second, provenance: .exact(exactSecond))
        )
        let proof = RoomClearanceCertifiedAnchor(
            point: anchor,
            proof: .rational(first: exactFirst, second: exactSecond),
            chord: chord
        )
        XCTAssertEqual(Crosscut.crossedLeg(first, second, legs: [leg], certifiedAnchor: proof), 0, "rounded miss, exact proof")
        XCTAssertEqual(Crosscut.crossedLeg(second, first, legs: [leg], certifiedAnchor: proof), 0, "rounded miss, exact proof, reversed")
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
                guard let anchor = connector.anchor?.point else {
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
                certifiedAnchor: exactAnchor,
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
                certifiedAnchor: exactAnchor,
                legs: legs,
                shapes: obstacles.shapes,
                isInRoom: obstacles.isInRoom
            ),
            0,
            "exact rational connector through the leg origin, reversed"
        )
    }

    // MARK: Adversarial false chord (M1R6-B1)

    /// The 16-ulp allowance of commit 4a49d21 admitted this chord. Its anchor misses the horizontal chord by exactly
    /// `8 ulp`, which is a representable double. Exact membership rejects it, so neither the crossing nor the closure path
    /// may trust the anchor, in either chord order or leg order.
    func testAdversarialChordAnchoredEightUlpsOffIsNotACrossingInAnyOrder() {
        let falseOffset = 8 * Double.ulpOfOne
        let falseAnchor = p(0.5, falseOffset)
        let chordStart = p(0, 0)
        let chordEnd = p(1, 0)
        XCTAssertNotEqual(
            RoomClearanceExactPredicates.orientation(
                RoomClearanceExactPoint(chordStart),
                RoomClearanceExactPoint(chordEnd),
                RoomClearanceExactPoint(falseAnchor)
            ),
            0,
            "the false chord must miss its anchor exactly"
        )
        let leg = Crosscut.Leg(from: falseAnchor, to: p(0.5, 1))
        let reversedLeg = Crosscut.Leg(from: p(0.5, 1), to: falseAnchor)
        for legs in [[leg], [reversedLeg]] {
            XCTAssertNil(Crosscut.crossedLeg(chordStart, chordEnd, legs: legs), "unanchored terminal control, legs \(legs)")
            XCTAssertNil(Crosscut.crossedLeg(chordEnd, chordStart, legs: legs), "unanchored terminal control, reversed chord")
            XCTAssertNil(
                Crosscut.crossedLeg(chordStart, chordEnd, legs: legs, anchor: falseAnchor),
                "8-ulp false anchor, legs \(legs)"
            )
            XCTAssertNil(
                Crosscut.crossedLeg(chordEnd, chordStart, legs: legs, anchor: falseAnchor),
                "8-ulp false anchor, reversed chord, legs \(legs)"
            )
        }
    }

    /// The closure path does not retain the false chord anchor either. The sanitized anchor is dropped against the exact chord,
    /// so the approach equals the unanchored one in both chord orders and leg orders. The on-chord anchor is kept.
    func testAdversarialChordAnchorIsNotRetainedByTheClosureLimitPath() {
        let falseAnchor = p(0.5, 8 * Double.ulpOfOne)
        let anchor = RoomClearanceCertifiedAnchor.reported(falseAnchor)
        let start = RoomClearanceEndpoint.stored(p(0, 0))
        let end = RoomClearanceEndpoint.stored(p(1, 0))
        XCTAssertFalse(anchor.isOnExactChord(start, end), "the false anchor is off the exact chord")
        XCTAssertFalse(anchor.isOnExactChord(end, start), "the false anchor is off the exact chord, reversed")
        XCTAssertNil(
            RoomClearanceClosureLimits.sanitizedChordAnchor(anchor, start, end),
            "the closure path drops the 8-ulp false anchor"
        )
        XCTAssertEqual(
            RoomClearanceClosureLimits.sanitizedChordAnchor(RoomClearanceCertifiedAnchor.reported(p(0.5, 0)), start, end),
            p(0.5, 0),
            "the just-on-chord anchor is kept by the closure path"
        )
        XCTAssertTrue(
            RoomClearanceCertifiedAnchor.reported(p(0.5, 0)).isOnExactChord(start, end),
            "the just-on-chord anchor stays on the exact chord"
        )
        let legs = [
            Crosscut.Leg(from: falseAnchor, to: p(0.5, 1)),
            Crosscut.Leg(from: p(0.5, 1), to: falseAnchor),
        ]
        for leg in legs {
            for (first, second) in [(start, end), (end, start)] {
                XCTAssertEqual(
                    RoomClearanceClosureLimits.approachLeg(
                        first,
                        second,
                        certifiedAnchor: anchor,
                        legs: [leg],
                        shapes: [],
                        isInRoom: { _ in true }
                    ),
                    RoomClearanceClosureLimits.approachLeg(
                        first,
                        second,
                        certifiedAnchor: nil,
                        legs: [leg],
                        shapes: [],
                        isInRoom: { _ in true }
                    ),
                    "closure path, leg \(leg)"
                )
            }
        }
    }

    /// The horizontal control above cannot reach the anchor, because `approachLeg` rejects a horizontal chord at its
    /// `alongFirst != alongSecond` guard first. This tilted chord reaches it. The chord `(0,0)->(1,1)` misses the anchor
    /// `(0.5, 0.5 + 8 ulp)` by 8 ulp, which is inside the 16-ulp allowance of commit 4a49d21. The exact chord crosses the leg
    /// line `z` at `0.5`, before the leg origin, so neither leg order has an approach through the anchor.
    func testTiltedAdversarialChordAnchorIsNotRetainedByTheClosureLimitPath() {
        let falseAnchor = p(0.5, 0.5 + 8 * Double.ulpOfOne)
        let anchor = RoomClearanceCertifiedAnchor.reported(falseAnchor)
        let start = RoomClearanceEndpoint.stored(p(0, 0))
        let end = RoomClearanceEndpoint.stored(p(1, 1))
        XCTAssertNotEqual(
            RoomClearanceExactPredicates.orientation(
                RoomClearanceExactPoint(p(0, 0)),
                RoomClearanceExactPoint(p(1, 1)),
                RoomClearanceExactPoint(falseAnchor)
            ),
            0,
            "the tilted false chord must miss its anchor exactly"
        )
        XCTAssertFalse(anchor.isOnExactChord(start, end), "the tilted false anchor is off the exact chord")
        XCTAssertNil(
            RoomClearanceClosureLimits.sanitizedChordAnchor(anchor, start, end),
            "the closure path drops the tilted false anchor"
        )
        XCTAssertNil(
            RoomClearanceClosureLimits.sanitizedChordAnchor(anchor, end, start),
            "the closure path drops the tilted false anchor, reversed"
        )
        let legs = [
            Crosscut.Leg(from: falseAnchor, to: p(0.5, 1)),
            Crosscut.Leg(from: p(0.5, 1), to: falseAnchor),
        ]
        for leg in legs {
            for (first, second) in [(start, end), (end, start)] {
                let unanchored = RoomClearanceClosureLimits.approachLeg(
                    first,
                    second,
                    certifiedAnchor: nil,
                    legs: [leg],
                    shapes: [],
                    isInRoom: { _ in true }
                )
                XCTAssertNil(unanchored, "unanchored control, leg \(leg)")
                XCTAssertEqual(
                    RoomClearanceClosureLimits.approachLeg(
                        first,
                        second,
                        certifiedAnchor: anchor,
                        legs: [leg],
                        shapes: [],
                        isInRoom: { _ in true }
                    ),
                    unanchored,
                    "tilted false anchor on the closure path, leg \(leg)"
                )
            }
        }
    }

    /// The same anchored leg with the chord exactly through the anchor is a crossing at the leg origin. Its anchor is a
    /// stored double on the stored chord, so exact membership admits it in both chord orders.
    func testJustOnChordAnchorAtTheLegOriginIsACrossingInBothChordOrders() {
        let onChordAnchor = p(0.5, 0)
        let leg = Crosscut.Leg(from: onChordAnchor, to: p(0.5, 1))
        XCTAssertEqual(Crosscut.crossedLeg(p(0, 0), p(1, 0), legs: [leg], anchor: onChordAnchor), 0, "just-on-chord control")
        XCTAssertEqual(Crosscut.crossedLeg(p(1, 0), p(0, 0), legs: [leg], anchor: onChordAnchor), 0, "just-on-chord, reversed chord")
    }
}
