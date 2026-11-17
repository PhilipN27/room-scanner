import Foundation
import XCTest
@testable import RoomScanCore

/// Exact provenance controls for rational endpoints and the anchored families that attach them.
///
/// A rational point `(x / d, z / d)` gives its reported double through `rounded`. Exact provenance is granted only when
/// the rational point is exactly that double (`reports`), or when the exact rational chord certifies a threshold. These
/// controls pin each rule: exact crossings and their rounding, same-side, same-ray, and stored-end cases, through-anchor
/// partners with stored or interior starts, zero denominators, and a computed point that rounds onto a stored corner.
/// The later controls pin the reported-length guard, the `reports` check on axis chords, the exact collinearity of
/// partners built on a rounding offset, the second-edge range, and the rounding margin of a replaced endpoint.
final class RoomClearanceRationalProvenanceTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint
    private typealias Exact = RoomClearanceExactArithmetic

    private func direction(x: Double, z: Double) -> (x: Exact.Expansion, z: Exact.Expansion) {
        (x: Exact.expansion(x), z: Exact.expansion(z))
    }

    private func unresolved(_ first: Point, _ second: Point) -> RoomClearanceCrosscut.AxisResolution {
        RoomClearanceCrosscut.AxisResolution(
            first: first,
            second: second,
            isAxis: false,
            hasExactProvenance: false,
            isExact: false,
            hasConflictingCircle: false
        )
    }

    // MARK: Rounding and reports

    /// The horizontal line through `(0.6721, 2.794)` meets the vertical edge at `x = 1.2817`. The exact crossing is the point
    /// `(1.2817, 2.794)`, whose coordinates are doubles. The residual correction returns them exactly, so the rational point
    /// reports its rounded point. Before the correction, the reported x was one ulp away, and the axis chord lost exactness.
    func testExactCrossingAtDoubleCoordinatesReportsThoseDoubles() throws {
        let crossing = try XCTUnwrap(RoomClearanceRationalPoint.lineEdgeCrossing(
            origin: Point(x: 0.6721, z: 2.794),
            direction: direction(x: 1, z: 0),
            start: Point(x: 1.2817, z: 2.159),
            end: Point(x: 1.2817, z: 2.921)
        ))
        XCTAssertEqual(crossing.rounded, Point(x: 1.2817, z: 2.794))
        XCTAssertTrue(crossing.reports(crossing.rounded))
    }

    /// The line `z = 0` meets the edge `(0.1, -0.3)`-`(0.7, 0.9)` at exact `x = 0.25` up to the decimal doubles. Its exact
    /// numerators are not a double over the exact denominator, so the rational point does not report its rounded point.
    /// An axis chord through it therefore never gains exactness from the rounded coordinates.
    func testExactCrossingThatIsNotADoubleDoesNotReportItsRoundedPoint() throws {
        let crossing = try XCTUnwrap(RoomClearanceRationalPoint.lineEdgeCrossing(
            origin: Point(x: 0, z: 0),
            direction: direction(x: 1, z: 0),
            start: Point(x: 0.1, z: -0.3),
            end: Point(x: 0.7, z: 0.9)
        ))
        XCTAssertLessThan(abs(crossing.rounded.x - 0.25), 1e-15)
        XCTAssertFalse(crossing.reports(crossing.rounded))
    }

    // MARK: Opposite ray and stored ends

    /// Only a strict crossing on the opposite ray from the origin is exact. A same-ray crossing, a same-side edge, and an
    /// edge on the line each give nil, so no exact provenance reaches a chord that does not pass the origin strictly inside.
    func testOppositeRayEndpointGrantsExactProvenanceOnlyBehindTheOrigin() throws {
        let origin = Point(x: 0, z: 0)
        let ahead = RoomClearanceRationalPoint.oppositeRayEndpoint(
            origin: origin,
            direction: direction(x: 1, z: 0),
            start: Point(x: 1, z: -1),
            end: Point(x: 1, z: 1)
        )
        XCTAssertNil(ahead, "a crossing on the same ray gives no exact provenance")

        let sameSide = RoomClearanceRationalPoint.oppositeRayEndpoint(
            origin: origin,
            direction: direction(x: 1, z: 0),
            start: Point(x: -1, z: 1),
            end: Point(x: 1, z: 1)
        )
        XCTAssertNil(sameSide, "edge ends on one side give no crossing")

        let behind = try XCTUnwrap(RoomClearanceRationalPoint.oppositeRayEndpoint(
            origin: origin,
            direction: direction(x: 1, z: 0),
            start: Point(x: -1, z: -1),
            end: Point(x: -1, z: 1)
        ))
        XCTAssertEqual(behind.point, Point(x: -1, z: 0))
        guard case .exact = behind.provenance else {
            return XCTFail("a strict opposite-ray crossing must carry exact provenance")
        }
    }

    /// A stored edge end on the line keeps stored provenance when it lies on the opposite ray. The same end on the same ray,
    /// or an edge lying on the line, gives nil.
    func testOppositeRayEndpointKeepsStoredEndsOnTheLine() throws {
        let origin = Point(x: 0, z: 0)
        let stored = try XCTUnwrap(RoomClearanceRationalPoint.oppositeRayEndpoint(
            origin: origin,
            direction: direction(x: 1, z: 0),
            start: Point(x: -2, z: 0),
            end: Point(x: -1, z: 1)
        ))
        XCTAssertEqual(stored, RoomClearanceEndpoint.stored(Point(x: -2, z: 0)))

        XCTAssertNil(RoomClearanceRationalPoint.oppositeRayEndpoint(
            origin: origin,
            direction: direction(x: 1, z: 0),
            start: Point(x: 2, z: 0),
            end: Point(x: 1, z: 1)
        ))
        XCTAssertNil(RoomClearanceRationalPoint.oppositeRayEndpoint(
            origin: origin,
            direction: direction(x: 1, z: 0),
            start: Point(x: -1, z: 0),
            end: Point(x: -2, z: 0)
        ))
    }

    // MARK: Through-anchor partners

    /// The stored corner `(0, 0)` and the anchor `(1, 0.25)` give the exact partner `(2, 0.5)` on the opposite edge. That
    /// partner is an exact rational point, so its candidate has authoritative provenance at both ends.
    func testThroughAnchorPartnerFromAStoredCornerIsExact() throws {
        let candidates = RoomClearanceThroughAnchor.provenancedCandidates(
            anchor: Point(x: 1, z: 0.25),
            first: (Point(x: 0, z: 0), Point(x: 0, z: 1)),
            second: (Point(x: 2, z: 0), Point(x: 2, z: 1))
        )
        let pair = try XCTUnwrap(candidates.first { $0.first.point == Point(x: 0, z: 0) })
        XCTAssertEqual(pair.first, RoomClearanceEndpoint.stored(Point(x: 0, z: 0)))
        XCTAssertEqual(pair.second.point, Point(x: 2, z: 0.5))
        guard case .exact = pair.second.provenance else {
            return XCTFail("a stored-corner partner must carry exact provenance")
        }
        XCTAssertTrue(pair.second.provenance.isAuthoritative)
    }

    /// A line through the anchor parallel to the opposite edge has a zero denominator. It yields no candidate from that
    /// corner, so no exact or rounded partner can be attached to it.
    func testThroughAnchorZeroDenominatorYieldsNoPartnerFromThatCorner() {
        let candidates = RoomClearanceThroughAnchor.provenancedCandidates(
            anchor: Point(x: 1, z: 0),
            first: (Point(x: 0, z: 0), Point(x: 0, z: 1)),
            second: (Point(x: 2, z: 0), Point(x: 3, z: 0))
        )
        XCTAssertFalse(candidates.contains { $0.first.point == Point(x: 0, z: 0) })
    }

    /// Between parallel edges the through-anchor projection is an interior root, so its first endpoint is computed. Its
    /// partner keeps computed provenance too, so the interior root retains its rounding bound and never gains exact provenance.
    func testInteriorRootPartnerBetweenParallelEdgesIsComputed() throws {
        let candidates = RoomClearanceThroughAnchor.provenancedCandidates(
            anchor: Point(x: 1, z: 0.5),
            first: (Point(x: 0, z: 0), Point(x: 0, z: 1)),
            second: (Point(x: 2, z: 0), Point(x: 2, z: 1))
        )
        let pair = try XCTUnwrap(candidates.first { abs($0.first.point.z - 0.5) < 1e-9 })
        XCTAssertEqual(pair.first.provenance, .computed)
        XCTAssertEqual(pair.second.provenance, .computed)
        XCTAssertFalse(candidates.contains { $0.first.provenance == .computed && $0.second.provenance.isAuthoritative })
    }

    // MARK: Certificates

    /// A computed point whose coordinates equal a stored corner is not that corner. Its anchored chord keeps the rounding
    /// margin. Only a stored vertex or an exact rational endpoint can grant zero margin.
    func testComputedPointOnAStoredCornerKeepsItsRoundingMargin() {
        let corner = Point(x: 1, z: 1)
        let connector = RoomClearanceCrosscut.Connector(
            first: corner,
            second: Point(x: 0, z: 0),
            uncertainty: 0,
            anchor: .reported(Point(x: 0.5, z: 0.5)),
            firstProvenance: .computed,
            secondProvenance: .storedVertex
        )
        let margin = RoomClearanceCrosscut.certificateMargin(of: connector, resolution: unresolved(corner, Point(x: 0, z: 0)))
        XCTAssertEqual(margin, RoomClearanceCrosscut.rootUncertainty)
    }

    /// An exact rational chord longer than the threshold certifies it, but only without a conflicting circle. The conflict
    /// withdraws the certificate and leaves the rounding enclosure below the threshold.
    func testConflictingCircleWithdrawsTheRationalCertificate() throws {
        let threshold = try RoomArchitecturalUnits.meters(fromInches: 36)
        let origin = Point(x: 0, z: 0)
        let far = Point(x: threshold + 5e-14, z: 0)
        let connector = RoomClearanceCrosscut.Connector(
            first: origin,
            second: far,
            uncertainty: 0,
            anchor: .reported(Point(x: threshold / 2, z: 0)),
            firstProvenance: .storedVertex,
            secondProvenance: .exact(RoomClearanceRationalPoint.stored(far))
        )
        func resolution(conflicting: Bool) -> RoomClearanceCrosscut.AxisResolution {
            RoomClearanceCrosscut.AxisResolution(
                first: origin,
                second: far,
                isAxis: true,
                hasExactProvenance: false,
                isExact: false,
                hasConflictingCircle: conflicting
            )
        }
        let certified = RoomClearanceCrosscut.certifiedEnclosure(
            of: connector,
            resolution: resolution(conflicting: false),
            length: far.x,
            shapes: [],
            thresholds: [threshold]
        )
        XCTAssertEqual(certified.lower, threshold.nextUp)

        let withdrawn = RoomClearanceCrosscut.certifiedEnclosure(
            of: connector,
            resolution: resolution(conflicting: true),
            length: far.x,
            shapes: [],
            thresholds: [threshold]
        )
        XCTAssertLessThan(withdrawn.lower, threshold)
    }

    /// A stored chord whose exact length is above its rounded length. The threshold at that length certifies its next
    /// double, which is above the reported length, so the reported-length guard must withhold the certificate. Otherwise
    /// the enclosure would sit above the length that the public band reports.
    func testCertificateAboveTheReportedLengthIsWithheld() throws {
        let origin = Point(x: 0, z: 0)
        let far = try XCTUnwrap(storedChordRoundedBelowItsExactLength(from: origin))
        let length = RoomClearanceGeometry.distance(origin, far)
        let certificate = try XCTUnwrap(RoomClearanceRationalPoint.certifiedLowerBound(
            .stored(origin),
            .stored(far),
            thresholds: [length]
        ))
        XCTAssertEqual(certificate, length.nextUp, "the witness must certify a bound above its reported length")

        let connector = RoomClearanceCrosscut.Connector(
            first: origin,
            second: far,
            uncertainty: 0,
            anchor: .reported(Point(x: far.x / 2, z: far.z / 2)),
            firstProvenance: .storedVertex,
            secondProvenance: .storedVertex
        )
        let bounds = RoomClearanceCrosscut.certifiedEnclosure(
            of: connector,
            resolution: unresolved(origin, far),
            length: length,
            shapes: [],
            thresholds: [length]
        )
        XCTAssertLessThanOrEqual(bounds.lower, length, "the enclosure must not exceed the reported length")
    }

    /// The first stored chord from `origin` whose exact squared length exceeds the square of its rounded length, found by a
    /// fixed scan. Its exact length is above the reported one, so a threshold at the reported length is certifiable.
    private func storedChordRoundedBelowItsExactLength(from origin: Point) -> Point? {
        for step in 1...400 {
            let far = Point(x: 0.0731 * Double(step), z: 0.1297 * Double(step) + 0.0113)
            let length = RoomClearanceGeometry.distance(origin, far)
            if RoomClearanceRationalPoint.squaredLengthSign(.stored(origin), .stored(far), threshold: length) > 0 {
                return far
            }
        }
        return nil
    }

    /// The line through the origin with slope `0.1` meets the vertical edge at `x = 0.3`. The exact crossing has a `z` that is
    /// not a double, so its reported point does not reproduce it. The stored corner `(0.6, z)` shares the reported `z`, and
    /// the free subtraction `0.6 - 0.3` is exact. Only the `reports` check stops this axis chord from being proven exact.
    func testAxisChordThroughARoundedCrossingIsNotProvenExact() throws {
        let crossing = try XCTUnwrap(RoomClearanceRationalPoint.lineEdgeCrossing(
            origin: Point(x: 0, z: 0),
            direction: direction(x: 1, z: 0.1),
            start: Point(x: 0.3, z: -1),
            end: Point(x: 0.3, z: 1)
        ))
        let reported = crossing.rounded
        XCTAssertFalse(crossing.reports(reported), "the witness crossing must not be a double point")

        let owner = RoomClearanceObstructionID(
            kind: .floorHole,
            identifier: try RoomArchitecturalIdentifier(validating: "hole.axis")
        )
        let corner = Point(x: 2 * 0.3, z: reported.z)
        let shapes: [RoomClearanceShape] = [
            .polygon(
                corners: [Point(x: 0.3, z: -1), Point(x: 0.6, z: -1), corner, Point(x: 0.3, z: 1)],
                edgeOwners: [owner, owner, owner, owner],
                owner: owner
            ),
        ]
        let connector = RoomClearanceCrosscut.Connector(
            first: corner,
            second: reported,
            firstProvenance: .storedVertex,
            secondProvenance: .exact(crossing)
        )
        let resolution = RoomClearanceCrosscut.resolvedAxisChord(connector, shapes: shapes)
        XCTAssertFalse(resolution.isExact, "a rational point that does not report its exact point cannot prove the chord exact")

        let length = RoomClearanceGeometry.distance(resolution.first, resolution.second)
        let bounds = RoomClearanceCrosscut.certifiedEnclosure(
            of: connector,
            resolution: resolution,
            length: length,
            shapes: shapes,
            thresholds: []
        )
        XCTAssertLessThan(bounds.lower, bounds.upper, "a rounded chord keeps a nonzero enclosure")
    }

    /// The corner `(0.9, 0.1)` and the anchor `(0.3, 0.45)` give a partner on the opposite edge `x = -0.3`. The offset
    /// `corner - anchor` does not round exactly, so a partner built from the rounded offset would lie on a different line.
    /// The exact partner must be exactly collinear with the anchor and the corner.
    func testThroughAnchorPartnerIsExactlyCollinearWithItsStoredCorner() throws {
        let anchor = Point(x: 0.3, z: 0.45)
        let corner = Point(x: 0.9, z: 0.1)
        let candidates = RoomClearanceThroughAnchor.provenancedCandidates(
            anchor: anchor,
            first: (corner, Point(x: 0.9, z: 1)),
            second: (Point(x: -0.3, z: -2), Point(x: -0.3, z: 2))
        )
        let pair = try XCTUnwrap(candidates.first { $0.first.point == corner })
        guard case let .exact(partner) = pair.second.provenance else {
            return XCTFail("the stored-corner partner must carry exact provenance")
        }
        XCTAssertLessThan(abs(pair.second.point.z - 0.8), 1e-12)

        let exact = RoomClearanceRationalPoint.exactVector(from: anchor, to: corner)
        let rounded = Point(x: corner.x - anchor.x, z: corner.z - anchor.z)
        let offsetRounds = Exact.sign(Exact.difference(Exact.expansion(rounded.x), exact.x)) != 0
            || Exact.sign(Exact.difference(Exact.expansion(rounded.z), exact.z)) != 0
        XCTAssertTrue(offsetRounds, "the witness offset must round, or the control proves nothing")

        // The cross product of the exact direction with the partner minus the anchor, scaled by the partner's denominator.
        let side = Exact.difference(
            Exact.product(exact.x, Exact.difference(partner.z, Exact.product(Exact.expansion(anchor.z), partner.d))),
            Exact.product(exact.z, Exact.difference(partner.x, Exact.product(Exact.expansion(anchor.x), partner.d)))
        )
        XCTAssertEqual(Exact.sign(side), 0, "the exact partner must lie on the exact line through the anchor and corner")
    }

    /// The corner `(0, 0)` through the anchor `(1, 0.25)` reaches the opposite line at `z = 0.5`. A second edge that stops at
    /// `z = 0.4` does not contain that partner, so the corner gives no candidate.
    func testThroughAnchorPartnerOutsideTheSecondEdgeIsWithheld() {
        let candidates = RoomClearanceThroughAnchor.provenancedCandidates(
            anchor: Point(x: 1, z: 0.25),
            first: (Point(x: 0, z: 0), Point(x: 0, z: 1)),
            second: (Point(x: 2, z: 0), Point(x: 2, z: 0.4))
        )
        XCTAssertFalse(candidates.contains { $0.first.point == Point(x: 0, z: 0) })
    }

    /// A replaced endpoint is not the candidate's own point, so its resolution keeps the rounding margin even when both
    /// stored ends carry authoritative provenance. Only the candidate's own endpoints can claim zero margin.
    func testReplacedEndpointKeepsItsRoundingMargin() {
        let first = Point(x: 0, z: 0)
        let second = Point(x: 1, z: 0)
        let connector = RoomClearanceCrosscut.Connector(
            first: first,
            second: second,
            uncertainty: 0,
            anchor: .reported(Point(x: 0.5, z: 0)),
            firstProvenance: .storedVertex,
            secondProvenance: .storedVertex
        )
        XCTAssertEqual(
            RoomClearanceCrosscut.certificateMargin(of: connector, resolution: unresolved(first, second)),
            0
        )
        XCTAssertEqual(
            RoomClearanceCrosscut.certificateMargin(of: connector, resolution: unresolved(first, Point(x: 1, z: 1e-13))),
            RoomClearanceCrosscut.rootUncertainty
        )
    }
}
