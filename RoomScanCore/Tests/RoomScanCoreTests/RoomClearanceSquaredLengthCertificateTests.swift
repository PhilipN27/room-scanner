import Foundation
import XCTest
@testable import RoomScanCore

/// Focused checks of the exact squared-length certificate. `RoomClearanceExactPredicates.squaredLengthSign` is the exact
/// sign of `|a - b|² - t²` for a stored chord and a threshold `t`. `RoomClearanceCrosscut.certifiedLowerBound` turns a
/// strictly positive sign into the one-sided lower bound `t.nextUp`, and only for a threshold that the chord exceeds.
/// Each rounded-arithmetic shortcut below is checked first, so the expansion result is shown to differ from it.
final class RoomClearanceSquaredLengthCertificateTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint

    private let origin = Point(x: 0, z: 0)

    private func sign(_ second: Point, threshold: Double) -> Int {
        RoomClearanceExactPredicates.squaredLengthSign(origin, second, threshold: threshold)
    }

    // MARK: Positive, longer than the threshold

    func testChordLongerThanTheThresholdIsPositive() {
        XCTAssertEqual(sign(Point(x: 3, z: 4), threshold: Double(5).nextDown), 1)
    }

    // MARK: Zero, equal to the threshold

    func testChordEqualToTheThresholdIsZeroExactly() {
        XCTAssertEqual(sign(Point(x: 3, z: 4), threshold: 5), 0)
    }

    // MARK: Negative, shorter than the threshold

    func testChordShorterThanTheThresholdIsNegative() {
        XCTAssertEqual(sign(Point(x: 3, z: 4), threshold: Double(5).nextUp), -1)
    }

    /// The rounded hypot of this chord is exactly 0.9144, a boundary value that a rounded comparison would accept as at
    /// the threshold. The exact squared length is below 0.9144² by 2.4e-17, so the exact sign is negative. An always
    /// positive or rounded shortcut fails this control.
    func testRoundedBoundaryChordIsNegativeExactly() {
        let second = Point(x: 0.9143999999999999, z: 1.3367754987757223e-08)
        let threshold = 0.9144
        XCTAssertEqual(hypot(second.x, second.z), threshold, "the rounded length equals the threshold")
        XCTAssertEqual(sign(second, threshold: threshold), -1, "the exact squared length is below the threshold")
    }

    // MARK: Certified lower bound

    func testCertifiedLowerBoundIsTheLargestThresholdTheChordExceeds() {
        let second = Point(x: 3, z: 4)
        XCTAssertEqual(
            RoomClearanceCrosscut.certifiedLowerBound(origin, second, thresholds: [4, 4.5, Double(5).nextDown]),
            5,
            "a chord of exact length 5 certifies nextDown(5), whose next double is 5"
        )
    }

    func testCertifiedLowerBoundIsNilWhenTheChordIsNotLonger() {
        let second = Point(x: 3, z: 4)
        XCTAssertNil(RoomClearanceCrosscut.certifiedLowerBound(origin, second, thresholds: [5]), "equal is not certified")
        XCTAssertNil(RoomClearanceCrosscut.certifiedLowerBound(origin, second, thresholds: [Double(5).nextUp]))
        XCTAssertNil(RoomClearanceCrosscut.certifiedLowerBound(origin, second, thresholds: []))
    }

    func testCertifiedLowerBoundRejectsTheRoundedBoundaryChord() {
        let second = Point(x: 0.9143999999999999, z: 1.3367754987757223e-08)
        XCTAssertNil(RoomClearanceCrosscut.certifiedLowerBound(origin, second, thresholds: [0.9144]))
    }

    // MARK: Rounding margin of the candidate

    /// A candidate's exact length can differ from its stored chord by its rounding margin, so a chord that is longer than
    /// a threshold by less than the margin certifies nothing. The 5 - 5e-13 threshold is 5e-13 below the exact length 5,
    /// which is inside the 1e-12 margin. Without the margin the same chord certifies the threshold.
    func testChordWithinItsRoundingMarginOfAThresholdCertifiesNothing() {
        let second = Point(x: 3, z: 4)
        let threshold = 5 - 5e-13
        XCTAssertEqual(RoomClearanceCrosscut.certifiedLowerBound(origin, second, thresholds: [threshold]), threshold.nextUp)
        XCTAssertNil(
            RoomClearanceCrosscut.certifiedLowerBound(origin, second, thresholds: [threshold], margin: 1e-12),
            "the exact length may fall below the threshold by the margin"
        )
    }

    /// A chord that exceeds a threshold by more than its margin still certifies it, so the margin only removes the
    /// certificate for chords within rounding of a threshold.
    func testChordBeyondItsRoundingMarginCertifiesTheThreshold() {
        let second = Point(x: 3, z: 4)
        let threshold = 5 - 1e-10
        XCTAssertEqual(
            RoomClearanceCrosscut.certifiedLowerBound(origin, second, thresholds: [threshold], margin: 1e-12),
            threshold.nextUp
        )
    }

    // MARK: Certified upper bound

    /// The exact length 5 undercuts the thresholds 5.5 and 6. The smallest undercut threshold gives its next-down double.
    func testCertifiedUpperBoundIsTheSmallestThresholdTheChordUndercuts() {
        let second = Point(x: 3, z: 4)
        XCTAssertEqual(
            RoomClearanceRationalPoint.certifiedUpperBound(
                RoomClearanceRationalPoint(origin),
                RoomClearanceRationalPoint(second),
                thresholds: [4, 6, 5.5]
            ),
            Double(5.5).nextDown,
            "the exact length 5 is below 5.5 and 6, so the smallest undercut threshold gives its next-down double"
        )
    }

    /// Equality certifies no upper bound, and a threshold the chord already exceeds is not undercut.
    func testCertifiedUpperBoundIsNilWhenTheChordIsNotShorter() {
        let second = RoomClearanceRationalPoint(Point(x: 3, z: 4))
        let first = RoomClearanceRationalPoint(origin)
        XCTAssertNil(RoomClearanceRationalPoint.certifiedUpperBound(first, second, thresholds: [5]), "equal is not certified")
        XCTAssertNil(RoomClearanceRationalPoint.certifiedUpperBound(first, second, thresholds: [4]), "a shorter threshold is exceeded")
        XCTAssertNil(RoomClearanceRationalPoint.certifiedUpperBound(first, second, thresholds: []))
    }

    /// The rounded length of this chord is exactly 0.9144, but its exact squared length is below 0.9144 squared. The
    /// exact certificate is therefore 0.9144.nextDown. The caller's reported-length guard decides whether it applies.
    func testCertifiedUpperBoundSeesTheRoundedBoundaryChordAsShorterExactly() {
        let second = RoomClearanceRationalPoint(Point(x: 0.9143999999999999, z: 1.3367754987757223e-08))
        XCTAssertEqual(
            RoomClearanceRationalPoint.certifiedUpperBound(RoomClearanceRationalPoint(origin), second, thresholds: [0.9144]),
            0.9144.nextDown
        )
    }

    // MARK: Certified enclosure of a candidate

    /// The enclosure that `RoomClearanceCrosscut.certifiedEnclosure` gives a chord whose resolution is not proven exact.
    /// Each endpoint carries the provenance the caller supplies, so the caller selects the margin rule under test.
    private func enclosure(
        from first: Point,
        firstProvenance: RoomClearanceEndpointProvenance,
        to second: Point,
        secondProvenance: RoomClearanceEndpointProvenance,
        thresholds: [Double]
    ) -> (lower: Double, upper: Double) {
        let resolution = RoomClearanceCrosscut.AxisResolution(
            first: first,
            second: second,
            isAxis: false,
            hasExactProvenance: false,
            isExact: false,
            hasConflictingCircle: false
        )
        let connector = RoomClearanceCrosscut.Connector(
            first: first,
            second: second,
            firstProvenance: firstProvenance,
            secondProvenance: secondProvenance
        )
        return RoomClearanceCrosscut.certifiedEnclosure(
            of: connector,
            resolution: resolution,
            length: RoomClearanceGeometry.distance(first, second),
            shapes: [],
            thresholds: thresholds
        )
    }

    /// The rounded length of this chord is 0.9144, but its exact length is below 0.9144. The exact certificate would give
    /// 0.9144.nextDown, which is below the reported length. The reported-length guard therefore keeps the rounding bound,
    /// and the enclosure still contains the reported length. Without the guard, its upper bound would exclude it.
    func testRoundedBoundaryChordKeepsItsReportedLengthInsideTheEnclosure() {
        let second = Point(x: 0.9143999999999999, z: 1.3367754987757223e-08)
        let length = RoomClearanceGeometry.distance(origin, second)
        XCTAssertGreaterThanOrEqual(length, 0.9144, "the reported length does not undercut the threshold")
        let bounds = enclosure(
            from: origin,
            firstProvenance: .exact(RoomClearanceRationalPoint.stored(origin)),
            to: second,
            secondProvenance: .exact(RoomClearanceRationalPoint.stored(second)),
            thresholds: [0.9144]
        )
        XCTAssertLessThanOrEqual(bounds.lower, length)
        XCTAssertGreaterThanOrEqual(
            bounds.upper,
            length,
            "0.9144.nextDown is below the reported length, so the exact upper certificate must not apply"
        )
    }

    /// The control for the guard. Here the reported length is exactly 0.9144.nextDown, which equals the certified bound, so
    /// the guard passes and the exact upper certificate applies.
    func testCertifiedUpperBoundAppliesWhenTheReportedLengthAgrees() {
        let threshold = 0.9144
        let second = Point(x: threshold.nextDown, z: 0)
        XCTAssertEqual(RoomClearanceGeometry.distance(origin, second), threshold.nextDown)
        let bounds = enclosure(
            from: origin,
            firstProvenance: .exact(RoomClearanceRationalPoint.stored(origin)),
            to: second,
            secondProvenance: .exact(RoomClearanceRationalPoint.stored(second)),
            thresholds: [threshold]
        )
        XCTAssertEqual(bounds.upper, threshold.nextDown, "the exact length undercuts 0.9144, so the certified bound applies")
    }

    /// Two exact rational endpoints with no anchor give zero margin. The exact length is 0.9144 + 5e-13, which lies inside
    /// the 1e-12 rounding band of 0.9144, so only the zero margin lets the certificate raise the lower bound to 0.9144.nextUp.
    func testTwoExactEndpointsCertifyTheLowerBoundWithoutAnAnchor() {
        let threshold = 0.9144
        let second = Point(x: threshold + 5e-13, z: 0)
        let bounds = enclosure(
            from: origin,
            firstProvenance: .exact(RoomClearanceRationalPoint.stored(origin)),
            to: second,
            secondProvenance: .exact(RoomClearanceRationalPoint.stored(second)),
            thresholds: [threshold]
        )
        XCTAssertEqual(bounds.lower, threshold.nextUp, "two exact endpoints certify the lower bound over their rational length")
    }

    /// The same chord with one computed endpoint keeps the rounding band. Its exact length is inside that band, so the
    /// certificate does not apply and the lower bound stays below 0.9144.
    func testOneComputedEndpointKeepsTheRoundingBandAroundTheSameChord() {
        let threshold = 0.9144
        let second = Point(x: threshold + 5e-13, z: 0)
        let bounds = enclosure(
            from: origin,
            firstProvenance: .exact(RoomClearanceRationalPoint.stored(origin)),
            to: second,
            secondProvenance: .computed,
            thresholds: [threshold]
        )
        XCTAssertLessThan(bounds.lower, threshold, "a computed endpoint keeps the rounding band, so nothing is certified")
    }
}
