import Foundation

/// Display-only unit modes. Switching modes never changes canonical meters.
public enum RoomDisplayUnit: String, Codable, Sendable, Equatable, CaseIterable {
    /// US architectural feet and inches with 1/4-inch fractions, for example `3'-6 1/4"`.
    case usArchitecturalFractionalInches
    /// US architectural feet and decimal inches with two places, for example `3'-6.25"`.
    case usArchitecturalDecimalInches
    /// Metric meters with millimeter precision, for example `0.914 m`.
    case metricMeters
    /// Metric centimeters with millimeter precision, for example `91.4 cm`.
    case metricCentimeters

    var isUSArchitectural: Bool {
        switch self {
        case .usArchitecturalFractionalInches, .usArchitecturalDecimalInches:
            return true
        case .metricMeters, .metricCentimeters:
            return false
        }
    }
}

/// Formats canonical meters for display and parses user entries back into meters.
///
/// Display rounding only affects labels. Formatting never writes back into the value it receives.
public struct RoomUnitFormatter: Equatable, Sendable {
    public let unit: RoomDisplayUnit

    public init(unit: RoomDisplayUnit) {
        self.unit = unit
    }

    /// Returns the display label for canonical meters.
    /// Non-finite and out-of-range values throw instead of producing a label.
    public func label(forMeters meters: Double) throws -> String {
        let canonical = try RoomArchitecturalUnits.validatedMeters(meters)
        switch unit {
        case .usArchitecturalFractionalInches:
            return Self.fractionalLabel(canonical)
        case .usArchitecturalDecimalInches:
            return Self.decimalLabel(canonical)
        case .metricMeters:
            return Self.metersLabel(canonical)
        case .metricCentimeters:
            return Self.centimetersLabel(canonical)
        }
    }

    /// Parses a user entry into canonical meters.
    /// Bare numbers use this formatter's unit. Explicit `m`, `cm`, `mm`, `'`, or `"` markers take precedence.
    public func parse(_ text: String) throws -> Double {
        try RoomUnitParser.parse(text, defaultUnit: unit)
    }

    // MARK: - Labels

    private static let fractionNames = ["", "1/4", "1/2", "3/4"]

    /// Rounds to the nearest quarter inch. Ties round away from zero, and carries roll into feet.
    private static func fractionalLabel(_ meters: Double) -> String {
        let quarters = displayCount(abs(meters) * 40_000 / 254)
        let feet = quarters / 48
        let remainder = quarters % 48
        let wholeInches = remainder / 4
        let fractionIndex = remainder % 4
        let fraction = fractionIndex == 0 ? "" : " " + fractionNames[fractionIndex]
        return signPrefix(meters, count: quarters) + "\(feet)'-\(wholeInches)\(fraction)\""
    }

    /// Rounds to the nearest hundredth of an inch. Carries roll into feet.
    private static func decimalLabel(_ meters: Double) -> String {
        let hundredths = displayCount(abs(meters) * 1_000_000 / 254)
        let feet = hundredths / 1200
        let remainder = hundredths % 1200
        let wholeInches = remainder / 100
        let fractionDigits = remainder % 100
        return signPrefix(meters, count: hundredths)
            + "\(feet)'-\(wholeInches).\(paddedDigits(fractionDigits, width: 2))\""
    }

    /// Rounds to the nearest millimeter and prints three meter decimal places.
    private static func metersLabel(_ meters: Double) -> String {
        let millimeters = displayCount(abs(meters) * 1_000)
        return signPrefix(meters, count: millimeters)
            + "\(millimeters / 1000).\(paddedDigits(millimeters % 1000, width: 3)) m"
    }

    /// Rounds to the nearest millimeter and prints one centimeter decimal place.
    private static func centimetersLabel(_ meters: Double) -> String {
        let millimeters = displayCount(abs(meters) * 1_000)
        return signPrefix(meters, count: millimeters)
            + "\(millimeters / 10).\(millimeters % 10) cm"
    }

    // MARK: - Helpers

    /// Rounds a display count half away from zero after removing binary noise below one millionth of a step.
    /// The input is bounded by `maximumAbsoluteMeters`, so the scaled values stay well inside `Int`.
    private static func displayCount(_ scaled: Double) -> Int {
        let snapped = (scaled * 1_000_000).rounded(.toNearestOrAwayFromZero) / 1_000_000
        return Int(snapped.rounded(.toNearestOrAwayFromZero))
    }

    private static func signPrefix(_ meters: Double, count: Int) -> String {
        meters < 0 && count != 0 ? "-" : ""
    }

    private static func paddedDigits(_ value: Int, width: Int) -> String {
        let text = String(value)
        return String(repeating: "0", count: max(0, width - text.count)) + text
    }
}
