import Foundation

/// Canonical architectural length rules.
///
/// Persisted lengths are finite `Double` meters in a right-handed Y-up scene.
/// Imperial values convert only through the approved exact factor of 0.0254 m per inch.
public enum RoomArchitecturalUnits {
    /// Approved exact international inch definition.
    public static let metersPerInch: Double = 0.0254

    /// Largest magnitude accepted for a canonical architectural length (100 km).
    /// Values beyond this bound fail instead of being clamped.
    public static let maximumAbsoluteMeters: Double = 100_000

    /// Converts inches to canonical meters.
    ///
    /// Multiplying by 254 before dividing by 10,000 keeps integer and fractional-inch values
    /// exact until one correctly rounded division. For example, 48 inches is exactly 1.2192 m,
    /// while `48 * 0.0254` would round to 1.2191999999999998.
    public static func meters(fromInches inches: Double) throws -> Double {
        guard inches.isFinite else {
            throw RoomUnitError.nonFiniteValue
        }
        let meters = (inches * 254) / 10_000
        guard meters.isFinite else {
            throw RoomUnitError.outOfRange
        }
        return try validatedMeters(meters)
    }

    /// Returns the value unchanged when it is finite and within the accepted range.
    public static func validatedMeters(_ meters: Double) throws -> Double {
        guard meters.isFinite else {
            throw RoomUnitError.nonFiniteValue
        }
        guard abs(meters) <= maximumAbsoluteMeters else {
            throw RoomUnitError.outOfRange
        }
        return meters
    }
}

/// Failures for architectural unit conversion, formatting, and parsing.
/// Every failure is explicit; no input is clamped or partially committed.
public enum RoomUnitError: Error, Sendable, Equatable {
    /// NaN or infinity was supplied.
    case nonFiniteValue
    /// The value exceeds `RoomArchitecturalUnits.maximumAbsoluteMeters` or overflows exact arithmetic.
    case outOfRange
    /// The text is not a supported architectural or metric length.
    case malformedInput
    /// The text has more precision than exact conversion supports.
    case unsupportedPrecision
}
