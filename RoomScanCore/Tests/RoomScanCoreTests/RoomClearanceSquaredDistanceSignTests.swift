import Foundation
import XCTest
@testable import RoomScanCore

/// Focused checks of `RoomClearanceExactPredicates.squaredDistanceSign`, the exact sign of `|p - c|² - r²`. The
/// independent polygon certificate uses it to prove that a polygon endpoint is strictly clear of a radially matching
/// circle. Each rounded-arithmetic trap below is checked first, so the expansion result is shown to differ from it.
final class RoomClearanceSquaredDistanceSignTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint
    private typealias Support = RoomClearanceTestSupport

    private let origin = Point(x: 0, z: 0)

    private func sign(_ point: Point, center: Point, radius: Double) -> Int {
        RoomClearanceExactPredicates.squaredDistanceSign(point, center: center, radius: radius)
    }

    /// The double-precision value of `|p - c|² - r²`, which a rounded comparison would test against zero.
    private func roundedDifference(_ point: Point, center: Point, radius: Double) -> Double {
        let dx = point.x - center.x
        let dz = point.z - center.z
        return (dx * dx + dz * dz) - radius * radius
    }

    // MARK: Positive, strictly outside

    func testPointJustOutsideTheCircleIsPositiveWhereRoundingSeesABoundaryPoint() {
        // (1 + 2^-52)² is 1 + 2^-51 + 2^-104, and 2^-120 is added to it by the z term. Both round to 1 + 2^-51.
        let radius = 1 + 0x1p-52
        let point = Point(x: 1 + 0x1p-52, z: 0x1p-60)

        XCTAssertEqual(roundedDifference(point, center: origin, radius: radius), 0, "rounded arithmetic sees a boundary point")
        XCTAssertEqual(sign(point, center: origin, radius: radius), 1, "the exact difference is 2^-120")
    }

    func testPointOutsideTheStoredRoundColumnIsPositiveOnlyBeyondTheStoredCenterOffset() throws {
        // The stored column center minus radius lies 16 units of 2^-59 m below the 80 inch line, so the bottom point
        // at offset eps is outside the column by eps² minus a fixed 1.15e-17 m² term. The sign follows eps², so 5e-9
        // clears that term in both directions, while 2e-9 and smaller offsets do not.
        let station = try Support.inches(100)
        let center = Point(x: station, z: try Support.inches(88.125))
        let radius = try Support.inches(16.25) / 2
        let bottom = try Support.inches(80)

        let expected: [(offset: Double, sign: Int)] = [
            (0, -1),
            (1e-9, -1),
            (2e-9, -1),
            (5e-9, 1),
            (-1e-9, -1),
            (-5e-9, 1)
        ]
        for (offset, sign) in expected {
            XCTAssertEqual(
                self.sign(Point(x: station + offset, z: bottom), center: center, radius: radius),
                sign,
                "offset \(offset)"
            )
        }
    }

    func testPointOutsideAnOffAxisExactEqualCircleIsPositiveAtEveryNonzeroOffset() throws {
        // The exact-equal circle's center minus radius is the 80 inch line itself, so the squared margin is eps² alone.
        let station = try Support.inches(100)
        let bottom = try Support.inches(80)
        let radius: Double = 0x1p-3
        let center = Point(x: station, z: bottom + radius)

        for offset in [1e-9, -1e-9, 5e-9, -5e-9] {
            XCTAssertEqual(
                sign(Point(x: station + offset, z: bottom), center: center, radius: radius),
                1,
                "offset \(offset)"
            )
        }
    }

    // MARK: Zero, on the boundary

    func testPointOnTheCircleIsZeroExactly() {
        XCTAssertEqual(sign(Point(x: 3, z: 4), center: origin, radius: 5), 0)
        XCTAssertEqual(sign(Point(x: 0.5, z: 0), center: Point(x: 0.5, z: -0.25), radius: 0.25), 0)
        XCTAssertEqual(sign(Point(x: 0.5, z: 0.5), center: Point(x: 0.5, z: 0), radius: 0.5), 0)
    }

    func testBoundaryPointAtTheSquaredRadiusBoundaryIsZeroExactly() {
        let radius = 1 + 0x1p-52
        XCTAssertEqual(sign(Point(x: radius, z: 0), center: origin, radius: radius), 0)
    }

    // MARK: Negative, strictly inside

    func testPointInsideTheCircleIsNegative() {
        XCTAssertEqual(sign(Point(x: 0.5, z: 0), center: origin, radius: 1), -1)
        XCTAssertEqual(sign(Point(x: 0.5, z: 0.5), center: origin, radius: 1), -1)
    }

    func testPointInsideTheCircleIsNegativeWhereRoundingSeesABoundaryPoint() {
        // The squared sums of this pair round to the same double as the squared radius, but the exact difference is
        // about -2.5e-16, so only the expansion sign is negative.
        let radius = 1.3495118355595879
        let point = Point(x: 1.3495118355595876, z: 1.8636587253676525e-08)

        XCTAssertEqual(roundedDifference(point, center: origin, radius: radius), 0, "rounded arithmetic sees a boundary point")
        XCTAssertEqual(sign(point, center: origin, radius: radius), -1)
    }
}
