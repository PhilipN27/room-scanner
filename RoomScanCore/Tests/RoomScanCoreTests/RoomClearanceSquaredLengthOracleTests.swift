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

    /// The circle-chord comparison is exact at a tie. With r = 1.25 and offset 0.75, the lower arc sits exactly one unit
    /// below the center, so the chord `cz - sqrt(r² - offset²) - lowTop` is exactly 1.5 for cz = 3 and lowTop = 0.5.
    func testCircleChordComparisonIsExactAtTiesAndSignedOffEachSide() {
        XCTAssertEqual(Squared.compareCircleChord(centerZ: 3, radius: 1.25, stationOffset: 0.75, lowTop: 0.5, bound: 1.5), 0)
        XCTAssertEqual(Squared.compareCircleChord(centerZ: 3, radius: 1.25, stationOffset: -0.75, lowTop: 0.5, bound: 1.5), 0)
        XCTAssertEqual(Squared.compareCircleChord(centerZ: 3, radius: 1.25, stationOffset: 0.75, lowTop: 0.5, bound: 1.5.nextUp), -1)
        XCTAssertEqual(Squared.compareCircleChord(centerZ: 3, radius: 1.25, stationOffset: 0.75, lowTop: 0.5, bound: 1.5.nextDown), 1)
        // A bound above `cz - lowTop` makes the rise minus the bound negative, so the chord is below it.
        XCTAssertEqual(Squared.compareCircleChord(centerZ: 3, radius: 1.25, stationOffset: 0.75, lowTop: 0.5, bound: 2.75), -1)
        // At 2.5 the rise minus the bound is zero, so the sign follows `A² + offset² - r²`, which is negative here.
        XCTAssertEqual(Squared.compareCircleChord(centerZ: 3, radius: 1.25, stationOffset: 0.75, lowTop: 0.5, bound: 2.5), -1)
        XCTAssertEqual(Squared.compareCircleChord(centerZ: 3, radius: 1.25, stationOffset: 0.75, lowTop: 0.5, bound: 0.25), 1)
    }

    /// Off-grid offsets and bounds, offsets beyond the radius, and a negative radius are rejected, never rounded.
    func testCircleChordComparisonRejectsOffGridAndOutOfRangeSetup() {
        XCTAssertNil(Squared.compareCircleChord(centerZ: 3, radius: 1.25, stationOffset: 1e-30, lowTop: 0.5, bound: 1.5))
        XCTAssertNil(Squared.compareCircleChord(centerZ: 3, radius: 1.25, stationOffset: 0.75, lowTop: 0.5, bound: 1e-30))
        XCTAssertNil(Squared.compareCircleChord(centerZ: 3, radius: 1.25, stationOffset: 2, lowTop: 0.5, bound: 1.5))
        XCTAssertNil(Squared.compareCircleChord(centerZ: 3, radius: -1.25, stationOffset: 0, lowTop: 0.5, bound: 1.5))
    }

    /// Away from ties, the square-root-free sign matches a double evaluation of the same chord, which is accurate to
    /// about 1e-15 at these magnitudes. The check covers the round-4 column and station offsets of both signs. Each
    /// offset is a difference of stored doubles, as the route stations are, so it lies on the oracle grid.
    func testCircleChordComparisonAgreesWithDoubleEvaluationAwayFromTies() throws {
        let centerZ = try RoomArchitecturalUnits.meters(fromInches: 88.125)
        let radius = try RoomArchitecturalUnits.meters(fromInches: 16.25) / 2
        let lowTop = try RoomArchitecturalUnits.meters(fromInches: 32)
        let station = try RoomArchitecturalUnits.meters(fromInches: 100)
        var offsets: [Double] = [0]
        for eps in [1e-9, 1.8e-9, 5e-9] {
            offsets += [(station + eps) - station, (station - eps) - station]
        }
        offsets += [0.25 * radius, -0.25 * radius]
        var checked = 0
        for offset in offsets {
            XCTAssertNotNil(Squared.compareCircleChord(centerZ: centerZ, radius: radius, stationOffset: offset, lowTop: lowTop, bound: 1.2192), "offset \(offset) is on grid")
            for step in -8...8 {
                let bound = 1.2192 + Double(step) * 0x1p-30
                let chord = centerZ - (radius * radius - offset * offset).squareRoot() - lowTop
                guard abs(chord - bound) > 1e-12 else {
                    continue
                }
                let expected = chord < bound ? -1 : 1
                XCTAssertEqual(
                    Squared.compareCircleChord(centerZ: centerZ, radius: radius, stationOffset: offset, lowTop: lowTop, bound: bound),
                    expected,
                    "offset \(offset), bound \(bound)"
                )
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 100)
    }
}
