import Foundation

/// An exact rational oracle over stored doubles, independent of the production compensated arithmetic.
///
/// A finite double with magnitude below 8 that is an integer multiple of 2^-59 maps to an `Int64` count of
/// 2^-59 units. Sums and differences of such values are exact integers, so every comparison below is exact and
/// involves no rounding. A double that needs finer bits than 2^-59 returns nil instead of being rounded.
enum RoomClearanceExactOracle {
    /// Units per canonical meter. A power of two, so scaling a double by it is exact.
    static let unitsPerMeter: Double = 0x1p59

    /// The exact value of a stored double in units, or nil when it is not on the 2^-59 grid.
    static func units(_ value: Double) -> Int64? {
        guard value.isFinite, abs(value) < 8 else {
            return nil
        }
        let scaled = value * unitsPerMeter
        guard scaled == scaled.rounded(.towardZero) else {
            return nil
        }
        return Int64(scaled)
    }

    /// The exact difference `later - earlier` of two stored doubles, in units, or nil when either is off the grid.
    static func difference(_ later: Double, minus earlier: Double) -> Int64? {
        guard let laterUnits = units(later), let earlierUnits = units(earlier) else {
            return nil
        }
        return laterUnits - earlierUnits
    }

    /// The approved public-route band of an exact width, compared against the canonical threshold doubles.
    enum Band: Equatable {
        case red
        case amberMinimum
        case amberWarning
        case green
    }

    /// The band of an exact width. `minimum`, `warning`, and `optimal` are the canonical threshold doubles that
    /// `RoomClearanceValidator` compares against: 36, 42, and 48 inches.
    static func band(
        exactWidth width: Int64,
        minimum: Double = 0.9144,
        warning: Double = 1.0668,
        optimal: Double = 1.2192
    ) -> Band? {
        guard let minimumUnits = units(minimum), let warningUnits = units(warning), let optimalUnits = units(optimal) else {
            return nil
        }
        if width < minimumUnits {
            return .red
        }
        if width < warningUnits {
            return .amberMinimum
        }
        if width < optimalUnits {
            return .amberWarning
        }
        return .green
    }
}
