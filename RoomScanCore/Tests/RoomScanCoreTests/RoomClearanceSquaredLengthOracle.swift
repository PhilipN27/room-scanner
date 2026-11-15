import Foundation
@testable import RoomScanCore

/// Test-only exact squared-length comparisons over stored doubles, decided in 128-bit integer arithmetic.
///
/// Each canonical coordinate below 8 m is an `Int64` count of 2^-59 units (`RoomClearanceExactOracle`). A squared
/// chord length `dx² + dz²` is then an integer below 2^127, held as two `UInt64` halves. Squares use
/// `UInt64.multipliedFullWidth`, and every addition is checked. Off-grid values return nil. They are never rounded
/// into the oracle, so a test whose setup is off grid fails loudly instead of expecting an uncertain result.
enum RoomClearanceSquaredLengthOracle {
    typealias Oracle = RoomClearanceExactOracle

    /// An unsigned 128-bit integer as two 64-bit halves, ordered by value.
    struct Wide: Equatable, Comparable {
        let high: UInt64
        let low: UInt64

        init(high: UInt64, low: UInt64) {
            self.high = high
            self.low = low
        }

        /// The exact square of a magnitude.
        init(square magnitude: UInt64) {
            let product = magnitude.multipliedFullWidth(by: magnitude)
            high = product.high
            low = product.low
        }

        static func < (lhs: Wide, rhs: Wide) -> Bool {
            lhs.high != rhs.high ? lhs.high < rhs.high : lhs.low < rhs.low
        }

        /// The checked sum, or nil when it does not fit in 128 bits.
        func adding(_ other: Wide) -> Wide? {
            let low = self.low.addingReportingOverflow(other.low)
            let high = self.high.addingReportingOverflow(other.high)
            let carried = high.partialValue.addingReportingOverflow(low.overflow ? 1 : 0)
            guard !high.overflow, !carried.overflow else {
                return nil
            }
            return Wide(high: carried.partialValue, low: low.partialValue)
        }
    }

    /// The exact `dx² + dz²` of a chord whose coordinate differences are given in units, or nil on overflow.
    static func squaredLength(deltaXUnits: Int64, deltaZUnits: Int64) -> Wide? {
        Wide(square: deltaXUnits.magnitude).adding(Wide(square: deltaZUnits.magnitude))
    }

    /// The exact squared length of the stored chord from `first` to `second`, or nil when a coordinate is off grid.
    static func squaredLength(from first: RoomArchitecturalPlanPoint, to second: RoomArchitecturalPlanPoint) -> Wide? {
        guard let deltaX = Oracle.difference(second.x, minus: first.x),
              let deltaZ = Oracle.difference(second.z, minus: first.z)
        else {
            return nil
        }
        return squaredLength(deltaXUnits: deltaX, deltaZUnits: deltaZ)
    }

    /// The square of a non-negative bound in units, or nil when the bound is off grid or negative.
    static func squaredBound(_ meters: Double) -> Wide? {
        guard let units = Oracle.units(meters), units >= 0 else {
            return nil
        }
        return Wide(square: units.magnitude)
    }

    /// The sign of the stored chord's exact length minus `bound`: -1, 0, or 1. Nil when a value is off grid.
    static func compare(from first: RoomArchitecturalPlanPoint, to second: RoomArchitecturalPlanPoint, withBound bound: Double) -> Int? {
        guard let squared = squaredLength(from: first, to: second), let limit = squaredBound(bound) else {
            return nil
        }
        if squared < limit {
            return -1
        }
        return squared == limit ? 0 : 1
    }

    /// True when the exact stored length lies in `[lower, upper]`. Nil when a value is off grid.
    static func encloses(
        from first: RoomArchitecturalPlanPoint,
        to second: RoomArchitecturalPlanPoint,
        lower: Double,
        upper: Double
    ) -> Bool? {
        guard let squared = squaredLength(from: first, to: second),
              let lowerSquare = squaredBound(lower),
              let upperSquare = squaredBound(upper)
        else {
            return nil
        }
        return lowerSquare <= squared && squared <= upperSquare
    }

    /// The exact band of a stored chord, decided by squared comparisons with the canonical thresholds. Nil when a
    /// coordinate is off grid.
    static func band(from first: RoomArchitecturalPlanPoint, to second: RoomArchitecturalPlanPoint) -> Oracle.Band? {
        guard let squared = squaredLength(from: first, to: second) else {
            return nil
        }
        let limits: [(bound: Double, band: Oracle.Band)] = [
            (0.9144, .red),
            (1.0668, .amberMinimum),
            (1.2192, .amberWarning)
        ]
        for limit in limits {
            guard let square = squaredBound(limit.bound) else {
                return nil
            }
            if squared < square {
                return limit.band
            }
        }
        return .green
    }

    /// The sign of `a² + b² - c²` for values in units. Each square is a full 128-bit product, so no step overflows
    /// for magnitudes below 2^63 units. Nil only when the checked sum does not fit.
    static func signOfUnitSquareSum(_ a: Int64, _ b: Int64, minusSquareOf c: Int64) -> Int? {
        guard let sum = Wide(square: a.magnitude).adding(Wide(square: b.magnitude)) else {
            return nil
        }
        let limit = Wide(square: c.magnitude)
        if sum < limit {
            return -1
        }
        return sum == limit ? 0 : 1
    }

    /// The sign of `(centerZ - sqrt(radius² - stationOffset²) - lowTop) - bound`, decided without a square root.
    ///
    /// This is the length of the chord from a lower top at `lowTop` up to a circle's lower arc at station offset
    /// `stationOffset` from the center line. With `A = centerZ - lowTop - bound`, the chord minus the bound has the sign
    /// of `A - sqrt(radius² - stationOffset²)`. That sign is -1 when `A < 0`. Otherwise it is the sign of
    /// `A² + stationOffset² - radius²`, because both sides are nonnegative. Nil when a value is off grid, when
    /// `|stationOffset| > radius`, or when an intermediate difference overflows.
    static func compareCircleChord(
        centerZ: Double,
        radius: Double,
        stationOffset: Double,
        lowTop: Double,
        bound: Double
    ) -> Int? {
        guard let center = Oracle.units(centerZ),
              let radiusUnits = Oracle.units(radius),
              let offset = Oracle.units(stationOffset),
              let low = Oracle.units(lowTop),
              let limit = Oracle.units(bound),
              radiusUnits >= 0,
              offset.magnitude <= radiusUnits.magnitude
        else {
            return nil
        }
        let (rise, riseOverflow) = center.subtractingReportingOverflow(low)
        let (difference, differenceOverflow) = rise.subtractingReportingOverflow(limit)
        guard !riseOverflow, !differenceOverflow else {
            return nil
        }
        guard difference >= 0 else {
            return -1
        }
        return signOfUnitSquareSum(difference, offset, minusSquareOf: radiusUnits)
    }

    /// True when the exact value `units · 2^-59` is a double, which holds when its odd part has at most 53 bits.
    static func isRepresentable(units value: Int64) -> Bool {
        guard value != 0 else {
            return true
        }
        let magnitude = value.magnitude
        let odd = magnitude >> UInt64(magnitude.trailingZeroBitCount)
        return odd < (UInt64(1) << 53)
    }
}
