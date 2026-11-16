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
}
