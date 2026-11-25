import Foundation
@testable import RoomScanCore

/// Exact dyadic arithmetic for polygon witnesses. It shares no code with `RoomClearanceExactArithmetic`.
///
/// A value is an integer multiple of 2^-256, held as 40 little-endian 32-bit two's-complement limbs. Any finite
/// double whose lowest set bit is at or above 2^-256 converts exactly. Products are exact when they keep that
/// resolution, and `*` traps otherwise, so a witness that would lose bits fails loudly instead of passing.
struct DyadicOracle: Equatable {
    private static let fractionBits = 256
    private static let fractionLimbs = 8
    private static let limbCount = 40

    private var limbs: [UInt32]

    private init(limbs: [UInt32]) {
        self.limbs = limbs
    }

    /// The exact value of a finite double.
    init(_ value: Double) {
        precondition(value.isFinite, "oracle input must be finite")
        var magnitude = [UInt32](repeating: 0, count: Self.limbCount)
        if value != 0 {
            let bits = value.bitPattern
            let biasedExponent = Int((bits >> 52) & 0x7FF)
            let fraction = bits & ((UInt64(1) << 52) - 1)
            let significand = biasedExponent == 0 ? fraction : fraction | (UInt64(1) << 52)
            // value = significand * 2^exponent for normal and subnormal doubles alike.
            let exponent = (biasedExponent == 0 ? 1 : biasedExponent) - 1075
            let shift = exponent + Self.fractionBits
            precondition(shift >= 0, "oracle input has bits below 2^-256")
            for bit in 0..<53 where (significand >> UInt64(bit)) & 1 == 1 {
                let position = shift + bit
                precondition(position < Self.limbCount * 32 - 1, "oracle input is too large")
                magnitude[position / 32] |= UInt32(1) << UInt32(position % 32)
            }
        }
        limbs = value < 0 ? Self.negated(magnitude) : magnitude
    }

    /// True when the exact value is below zero.
    var isNegative: Bool {
        (limbs[Self.limbCount - 1] & 0x8000_0000) != 0
    }

    /// The exact absolute value.
    var magnitude: DyadicOracle {
        isNegative ? -self : self
    }

    static func + (lhs: DyadicOracle, rhs: DyadicOracle) -> DyadicOracle {
        var result = [UInt32](repeating: 0, count: limbCount)
        var carry: UInt64 = 0
        for index in 0..<limbCount {
            let sum = UInt64(lhs.limbs[index]) + UInt64(rhs.limbs[index]) + carry
            result[index] = UInt32(truncatingIfNeeded: sum)
            carry = sum >> 32
        }
        return DyadicOracle(limbs: result)
    }

    static prefix func - (value: DyadicOracle) -> DyadicOracle {
        DyadicOracle(limbs: negated(value.limbs))
    }

    static func - (lhs: DyadicOracle, rhs: DyadicOracle) -> DyadicOracle {
        lhs + (-rhs)
    }

    /// The exact product. The low words of the full product must vanish, or the product is not representable.
    static func * (lhs: DyadicOracle, rhs: DyadicOracle) -> DyadicOracle {
        var product = [UInt32](repeating: 0, count: limbCount)
        for i in 0..<limbCount where lhs.limbs[i] != 0 {
            var carry: UInt64 = 0
            for j in 0..<(limbCount - i) {
                let term = UInt64(lhs.limbs[i]) * UInt64(rhs.limbs[j]) + UInt64(product[i + j]) + carry
                product[i + j] = UInt32(truncatingIfNeeded: term)
                carry = term >> 32
            }
        }
        precondition(product[0..<fractionLimbs].allSatisfy { $0 == 0 }, "oracle product has bits below 2^-256")
        let fill: UInt32 = (product[limbCount - 1] & 0x8000_0000) != 0 ? UInt32.max : 0
        return DyadicOracle(limbs: Array(product[fractionLimbs...]) + Array(repeating: fill, count: fractionLimbs))
    }

    /// Twice the signed area of a closed ring, by the shoelace formula over the stored corner doubles.
    static func doubledArea(_ ring: [RoomArchitecturalPlanPoint]) -> DyadicOracle {
        var sum = DyadicOracle(0)
        for index in ring.indices {
            let current = ring[index]
            let next = ring[(index + 1) % ring.count]
            sum = sum + (DyadicOracle(current.x) * DyadicOracle(next.z) - DyadicOracle(next.x) * DyadicOracle(current.z))
        }
        return sum
    }

    /// Six times the signed volume of the tetrahedron from the origin through three points: p0 · (p1 x p2).
    static func sixfoldVolume(_ p0: SIMD3<Double>, _ p1: SIMD3<Double>, _ p2: SIMD3<Double>) -> DyadicOracle {
        let x1 = DyadicOracle(p1.x), y1 = DyadicOracle(p1.y), z1 = DyadicOracle(p1.z)
        let x2 = DyadicOracle(p2.x), y2 = DyadicOracle(p2.y), z2 = DyadicOracle(p2.z)
        let crossX = y1 * z2 - z1 * y2
        let crossY = z1 * x2 - x1 * z2
        let crossZ = x1 * y2 - y1 * x2
        return DyadicOracle(p0.x) * crossX + DyadicOracle(p0.y) * crossY + DyadicOracle(p0.z) * crossZ
    }

    private static func negated(_ value: [UInt32]) -> [UInt32] {
        var result = value.map { ~$0 }
        var carry: UInt64 = 1
        for index in result.indices {
            let sum = UInt64(result[index]) + carry
            result[index] = UInt32(truncatingIfNeeded: sum)
            carry = sum >> 32
        }
        return result
    }
}
