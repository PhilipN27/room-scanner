import Foundation
import XCTest
@testable import RoomScanCore

/// Self-checks for the test-only squared-length oracle. Production has no big-number arithmetic, so every diagonal
/// expectation in the mixed-boundary gates depends on these 128-bit comparisons and their off-grid rejection.
final class RoomClearanceSquaredLengthOracleTests: XCTestCase {
    typealias Squared = RoomClearanceSquaredLengthOracle
    typealias Wide = RoomClearanceSquaredLengthOracle.Wide

    func testFullWidthSquaresMatchKnownHalves() {
        XCTAssertEqual(Wide(square: UInt64(1) << 62), Wide(high: UInt64(1) << 60, low: 0))
        XCTAssertEqual(Wide(square: UInt64.max), Wide(high: UInt64.max - 1, low: 1))
        XCTAssertEqual(Wide(square: 3), Wide(high: 0, low: 9))
    }

    func testCheckedAdditionCarriesAcrossHalvesAndRejectsOverflow() {
        XCTAssertEqual(Wide(high: 0, low: UInt64.max).adding(Wide(high: 0, low: 1)), Wide(high: 1, low: 0))
        XCTAssertNil(Wide(high: UInt64.max, low: UInt64.max).adding(Wide(high: 0, low: 1)))
        XCTAssertNil(Wide(high: UInt64.max, low: 0).adding(Wide(high: 1, low: 0)))
    }

    func testSquaredUnitDifferencesAreExactIntegers() {
        XCTAssertEqual(Squared.squaredLength(deltaXUnits: 3, deltaZUnits: 4), Wide(high: 0, low: 25))
        XCTAssertEqual(Squared.squaredLength(deltaXUnits: -3, deltaZUnits: 4), Wide(high: 0, low: 25))
        XCTAssertEqual(Squared.squaredLength(deltaXUnits: 0, deltaZUnits: 0), Wide(high: 0, low: 0))
    }

    /// Off-grid setup is rejected. A value that needs bits finer than 2^-59 must never be rounded into an expectation.
    func testOffGridCoordinatesAreRejectedNotRounded() {
        let origin = RoomArchitecturalPlanPoint(x: 0, z: 0)
        let offGrid = RoomArchitecturalPlanPoint(x: 1e-30, z: 0)
        XCTAssertNil(Squared.squaredLength(from: origin, to: offGrid))
        XCTAssertNil(Squared.compare(from: origin, to: offGrid, withBound: 1))
        XCTAssertNil(Squared.squaredBound(1e-30))
        XCTAssertNil(Squared.squaredBound(-1))
    }

    /// The 48-inch decimal diagonal control from `diagonal_search`. Its stored corner-to-corner squared length is
    /// above the squared threshold by 2.2e-16 m² in the rounded-up control and below it by 1.1e-16 m² in the
    /// rounded-down control, although both round `hypot` to exactly 1.2192 m.
    func testDiagonalControlsRoundUpAndDownAgainstTheExactThreshold() throws {
        let lower = RoomArchitecturalPlanPoint(x: (40.125 * 254) / 10_000, z: (20.125 * 254) / 10_000)
        let up = RoomArchitecturalPlanPoint(x: 1.7506949999999915, z: 1.4865350000000066)
        let down = RoomArchitecturalPlanPoint(x: 1.7506949999999912, z: 1.4865350000000066)
        XCTAssertEqual(hypot(up.x - lower.x, up.z - lower.z), 1.2192, "the rounded hypot equals the threshold")
        XCTAssertEqual(hypot(down.x - lower.x, down.z - lower.z), 1.2192, "the rounded hypot equals the threshold")
        XCTAssertEqual(Squared.compare(from: lower, to: up, withBound: 1.2192), 1)
        XCTAssertEqual(Squared.compare(from: lower, to: down, withBound: 1.2192), -1)
        XCTAssertEqual(Squared.encloses(from: lower, to: up, lower: 1.2192 - 1e-12, upper: 1.2192 + 1e-12), true)
        XCTAssertEqual(Squared.encloses(from: lower, to: down, lower: 1.2192 - 1e-12, upper: 1.2192 + 1e-12), true)
    }

    func testExactSquaredBandsFollowEachCanonicalThreshold() {
        let origin = RoomArchitecturalPlanPoint(x: 0, z: 0)
        func horizontal(_ length: Double) -> RoomArchitecturalPlanPoint {
            RoomArchitecturalPlanPoint(x: length, z: 0)
        }
        XCTAssertEqual(Squared.band(from: origin, to: horizontal(0.9144.nextDown)), .red)
        XCTAssertEqual(Squared.band(from: origin, to: horizontal(0.9144)), .amberMinimum)
        XCTAssertEqual(Squared.band(from: origin, to: horizontal(1.0668.nextDown)), .amberMinimum)
        XCTAssertEqual(Squared.band(from: origin, to: horizontal(1.0668)), .amberWarning)
        XCTAssertEqual(Squared.band(from: origin, to: horizontal(1.2192.nextDown)), .amberWarning)
        XCTAssertEqual(Squared.band(from: origin, to: horizontal(1.2192)), .green)
    }
}
