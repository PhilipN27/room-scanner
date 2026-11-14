import Foundation

/// Exact base-10 value `mantissa × 10^exponent`.
///
/// Parsed input and approved conversions stay exact until the final conversion to `Double`.
/// That conversion is a single correctly rounded division, so decimal literals such as
/// `0.9144` produce the same bits as the Swift literal.
struct RoomExactDecimal: Equatable {
    /// Largest integer whose every value is exactly representable as a `Double`.
    private static let exactDoubleMantissaLimit: UInt = 1 << 53
    /// Largest power of ten that is exactly representable as a `Double`.
    private static let exactPowerOfTenLimit = 22

    let mantissa: Int
    let exponent: Int

    init(mantissa: Int, exponent: Int) {
        self.mantissa = mantissa
        self.exponent = exponent
    }

    var negated: RoomExactDecimal {
        RoomExactDecimal(mantissa: -mantissa, exponent: exponent)
    }

    func shifted(by places: Int) -> RoomExactDecimal {
        RoomExactDecimal(mantissa: mantissa, exponent: exponent + places)
    }

    func multiplied(by factor: Int) throws -> RoomExactDecimal {
        let (product, overflow) = mantissa.multipliedReportingOverflow(by: factor)
        guard !overflow else {
            throw RoomUnitError.outOfRange
        }
        return RoomExactDecimal(mantissa: product, exponent: exponent)
    }

    static func + (lhs: RoomExactDecimal, rhs: RoomExactDecimal) throws -> RoomExactDecimal {
        let commonExponent = min(lhs.exponent, rhs.exponent)
        let left = try lhs.mantissa(atExponent: commonExponent)
        let right = try rhs.mantissa(atExponent: commonExponent)
        let (sum, overflow) = left.addingReportingOverflow(right)
        guard !overflow else {
            throw RoomUnitError.outOfRange
        }
        return RoomExactDecimal(mantissa: sum, exponent: commonExponent)
    }

    /// Returns the nearest `Double` to this exact value.
    /// Values outside the exact conversion range fail instead of rounding twice.
    func toDouble() throws -> Double {
        if mantissa == 0 {
            return 0
        }

        if exponent >= 0 {
            var scaled = mantissa
            for _ in 0..<exponent {
                let (next, overflow) = scaled.multipliedReportingOverflow(by: 10)
                guard !overflow else {
                    throw RoomUnitError.outOfRange
                }
                scaled = next
            }
            return Double(scaled)
        }

        let places = -exponent
        guard places <= Self.exactPowerOfTenLimit, mantissa.magnitude <= Self.exactDoubleMantissaLimit else {
            throw RoomUnitError.unsupportedPrecision
        }
        return Double(mantissa) / Self.powerOfTen(places)
    }

    private func mantissa(atExponent target: Int) throws -> Int {
        var result = mantissa
        for _ in 0..<(exponent - target) {
            let (next, overflow) = result.multipliedReportingOverflow(by: 10)
            guard !overflow else {
                throw RoomUnitError.outOfRange
            }
            result = next
        }
        return result
    }

    private static func powerOfTen(_ places: Int) -> Double {
        var value = 1.0
        for _ in 0..<places {
            value *= 10
        }
        return value
    }
}
