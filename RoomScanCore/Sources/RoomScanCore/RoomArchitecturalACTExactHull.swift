import Foundation

/// Exact arbitrary-precision signed integer for lattice convex hulls and rational clipping.
///
/// Coordinates of representable `Double` values are dyadic rationals `m * 2^e` with 53-bit significands, so every
/// exact rational quantity encountered during plan clipping and Stern-Brocot hull realization fits in a few `UInt64`
/// limbs without overflow or subnormal underflow.
struct RoomACTExactInteger: Comparable, Equatable {
    private(set) var isNegative: Bool
    /// Magnitude in little-endian base-2^64 limbs; empty for zero, and the most significant limb is always nonzero.
    private(set) var limbs: [UInt64]

    static let zero = RoomACTExactInteger(isNegative: false, limbs: [])
    static let one = RoomACTExactInteger(isNegative: false, limbs: [1])

    private init(isNegative: Bool, limbs: [UInt64]) {
        var trimmed = limbs
        while trimmed.last == 0 {
            trimmed.removeLast()
        }
        self.limbs = trimmed
        self.isNegative = trimmed.isEmpty ? false : isNegative
    }

    init(_ value: Int) {
        if value == 0 {
            self.init(isNegative: false, limbs: [])
        } else if value > 0 {
            self.init(isNegative: false, limbs: [UInt64(value)])
        } else {
            self.init(isNegative: true, limbs: [UInt64(value.magnitude)])
        }
    }

    init(_ value: UInt64) {
        self.init(isNegative: false, limbs: value == 0 ? [] : [value])
    }

    var isZero: Bool { limbs.isEmpty }
    var sign: Int { limbs.isEmpty ? 0 : (isNegative ? -1 : 1) }
    var negated: RoomACTExactInteger { RoomACTExactInteger(isNegative: !isNegative, limbs: limbs) }
    var magnitude: RoomACTExactInteger { RoomACTExactInteger(isNegative: false, limbs: limbs) }

    var bitWidth: Int {
        guard let top = limbs.last else { return 0 }
        return (limbs.count - 1) * 64 + (64 - top.leadingZeroBitCount)
    }

    var trailingZeroBitCount: Int {
        for (index, limb) in limbs.enumerated() where limb != 0 {
            return index * 64 + limb.trailingZeroBitCount
        }
        return 0
    }

    var asDoubleMagnitude: Double {
        guard !limbs.isEmpty else { return 0 }
        let width = bitWidth
        if width <= 64 {
            return Double(limbs[0])
        }
        // Take the top 56 bits (rounded toward zero) and scale by power of two; callers refine with exact checks.
        let shift = width - 56
        let shifted = shiftedRight(by: shift)
        let top = shifted.limbs.first ?? 0
        return scalbn(Double(top), shift)
    }

    var exactInt64: Int64? {
        guard !limbs.isEmpty else { return 0 }
        guard limbs.count == 1 else { return nil }
        let mag = limbs[0]
        if isNegative {
            if mag == UInt64(Int64.max) + 1 { return Int64.min }
            guard mag <= UInt64(Int64.max) else { return nil }
            return -Int64(mag)
        } else {
            guard mag <= UInt64(Int64.max) else { return nil }
            return Int64(mag)
        }
    }

    func shiftedLeft(by bits: Int) -> RoomACTExactInteger {
        precondition(bits >= 0)
        guard !isZero, bits > 0 else { return self }
        let wordShift = bits / 64
        let bitShift = bits % 64
        var out = [UInt64](repeating: 0, count: wordShift + limbs.count + (bitShift == 0 ? 0 : 1))
        if bitShift == 0 {
            for i in limbs.indices {
                out[i + wordShift] = limbs[i]
            }
        } else {
            var carry: UInt64 = 0
            for i in limbs.indices {
                out[i + wordShift] = (limbs[i] << bitShift) | carry
                carry = limbs[i] >> (64 - bitShift)
            }
            out[limbs.count + wordShift] = carry
        }
        return RoomACTExactInteger(isNegative: isNegative, limbs: out)
    }

    func shiftedRight(by bits: Int) -> RoomACTExactInteger {
        precondition(bits >= 0)
        guard !isZero, bits > 0 else { return self }
        let wordShift = bits / 64
        guard wordShift < limbs.count else { return .zero }
        let bitShift = bits % 64
        let newCount = limbs.count - wordShift
        var out = [UInt64](repeating: 0, count: newCount)
        if bitShift == 0 {
            for i in 0..<newCount {
                out[i] = limbs[i + wordShift]
            }
        } else {
            for i in 0..<newCount {
                let low = limbs[i + wordShift] >> bitShift
                let high = (i + wordShift + 1 < limbs.count) ? (limbs[i + wordShift + 1] << (64 - bitShift)) : 0
                out[i] = low | high
            }
        }
        return RoomACTExactInteger(isNegative: isNegative, limbs: out)
    }

    private static func compareMagnitude(_ lhs: [UInt64], _ rhs: [UInt64]) -> Int {
        if lhs.count != rhs.count {
            return lhs.count < rhs.count ? -1 : 1
        }
        for i in lhs.indices.reversed() where lhs[i] != rhs[i] {
            return lhs[i] < rhs[i] ? -1 : 1
        }
        return 0
    }

    private static func addMagnitude(_ lhs: [UInt64], _ rhs: [UInt64]) -> [UInt64] {
        let count = max(lhs.count, rhs.count)
        var result: [UInt64] = []
        result.reserveCapacity(count + 1)
        var carry: UInt64 = 0
        for i in 0..<count {
            let a = i < lhs.count ? lhs[i] : 0
            let b = i < rhs.count ? rhs[i] : 0
            let (s1, o1) = a.addingReportingOverflow(b)
            let (s2, o2) = s1.addingReportingOverflow(carry)
            result.append(s2)
            carry = (o1 ? 1 : 0) + (o2 ? 1 : 0)
        }
        if carry != 0 {
            result.append(carry)
        }
        return result
    }

    /// Requires `compareMagnitude(lhs, rhs) >= 0`.
    private static func subMagnitude(_ lhs: [UInt64], _ rhs: [UInt64]) -> [UInt64] {
        var result: [UInt64] = []
        result.reserveCapacity(lhs.count)
        var borrow: UInt64 = 0
        for i in 0..<lhs.count {
            let a = lhs[i]
            let b = i < rhs.count ? rhs[i] : 0
            let (d1, o1) = a.subtractingReportingOverflow(b)
            let (d2, o2) = d1.subtractingReportingOverflow(borrow)
            result.append(d2)
            borrow = (o1 ? 1 : 0) + (o2 ? 1 : 0)
        }
        return result
    }

    static func < (lhs: RoomACTExactInteger, rhs: RoomACTExactInteger) -> Bool {
        if lhs.isNegative != rhs.isNegative {
            return lhs.isNegative
        }
        let cmp = compareMagnitude(lhs.limbs, rhs.limbs)
        return lhs.isNegative ? cmp > 0 : cmp < 0
    }

    static func + (lhs: RoomACTExactInteger, rhs: RoomACTExactInteger) -> RoomACTExactInteger {
        if lhs.isZero { return rhs }
        if rhs.isZero { return lhs }
        if lhs.isNegative == rhs.isNegative {
            return RoomACTExactInteger(isNegative: lhs.isNegative, limbs: addMagnitude(lhs.limbs, rhs.limbs))
        }
        let cmp = compareMagnitude(lhs.limbs, rhs.limbs)
        if cmp == 0 { return .zero }
        if cmp > 0 {
            return RoomACTExactInteger(isNegative: lhs.isNegative, limbs: subMagnitude(lhs.limbs, rhs.limbs))
        }
        return RoomACTExactInteger(isNegative: rhs.isNegative, limbs: subMagnitude(rhs.limbs, lhs.limbs))
    }

    static func - (lhs: RoomACTExactInteger, rhs: RoomACTExactInteger) -> RoomACTExactInteger {
        lhs + rhs.negated
    }

    static func * (lhs: RoomACTExactInteger, rhs: RoomACTExactInteger) -> RoomACTExactInteger {
        guard !lhs.isZero, !rhs.isZero else { return .zero }
        if lhs.limbs.count == 1, rhs.limbs.count == 1 {
            let (high, low) = lhs.limbs[0].multipliedFullWidth(by: rhs.limbs[0])
            let neg = lhs.isNegative != rhs.isNegative
            return RoomACTExactInteger(isNegative: neg, limbs: high == 0 ? [low] : [low, high])
        }
        var out = [UInt64](repeating: 0, count: lhs.limbs.count + rhs.limbs.count)
        for i in lhs.limbs.indices {
            var carry: UInt64 = 0
            let a = lhs.limbs[i]
            for j in rhs.limbs.indices {
                let (high, low) = a.multipliedFullWidth(by: rhs.limbs[j])
                let (s1, o1) = out[i + j].addingReportingOverflow(low)
                let (s2, o2) = s1.addingReportingOverflow(carry)
                out[i + j] = s2
                carry = high &+ (o1 ? 1 : 0) &+ (o2 ? 1 : 0)
            }
            var k = i + rhs.limbs.count
            while carry != 0 {
                let (s, o) = out[k].addingReportingOverflow(carry)
                out[k] = s
                carry = o ? 1 : 0
                k += 1
            }
        }
        return RoomACTExactInteger(isNegative: lhs.isNegative != rhs.isNegative, limbs: out)
    }

    /// Truncating division `(quotient, remainder)` with `lhs == quotient * rhs + remainder` and `|remainder| < |rhs|`.
    static func divMod(_ lhs: RoomACTExactInteger, _ rhs: RoomACTExactInteger) -> (quotient: RoomACTExactInteger, remainder: RoomACTExactInteger) {
        precondition(!rhs.isZero, "exact integer division by zero")
        let cmp = compareMagnitude(lhs.limbs, rhs.limbs)
        if cmp < 0 {
            return (.zero, lhs)
        }
        if cmp == 0 {
            return (RoomACTExactInteger(isNegative: lhs.isNegative != rhs.isNegative, limbs: [1]), .zero)
        }
        if rhs.limbs.count == 1 {
            let d = rhs.limbs[0]
            var q = [UInt64](repeating: 0, count: lhs.limbs.count)
            var rem: UInt64 = 0
            for i in lhs.limbs.indices.reversed() {
                let (qi, ri) = d.dividingFullWidth((high: rem, low: lhs.limbs[i]))
                q[i] = qi
                rem = ri
            }
            return (
                RoomACTExactInteger(isNegative: lhs.isNegative != rhs.isNegative, limbs: q),
                RoomACTExactInteger(isNegative: lhs.isNegative, limbs: rem == 0 ? [] : [rem])
            )
        }
        // In-place binary long division on magnitudes (zero inner-loop allocations).
        let shift = lhs.bitWidth - rhs.bitWidth
        var rem = lhs.limbs
        var shiftedDivisor = rhs.magnitude.shiftedLeft(by: shift).limbs
        var qLimbs = [UInt64](repeating: 0, count: (shift / 64) + 1)
        for bit in stride(from: shift, through: 0, by: -1) {
            if compareMagnitude(rem, shiftedDivisor) >= 0 {
                subMagnitudeInPlace(&rem, shiftedDivisor)
                qLimbs[bit / 64] |= UInt64(1) << (bit % 64)
            }
            if bit > 0 {
                shiftRightOneInPlace(&shiftedDivisor)
            }
        }
        return (
            RoomACTExactInteger(isNegative: lhs.isNegative != rhs.isNegative, limbs: qLimbs),
            RoomACTExactInteger(isNegative: lhs.isNegative, limbs: rem)
        )
    }

    private static func subMagnitudeInPlace(_ lhs: inout [UInt64], _ rhs: [UInt64]) {
        var borrow: UInt64 = 0
        for i in 0..<lhs.count {
            let b = i < rhs.count ? rhs[i] : 0
            let (d1, o1) = lhs[i].subtractingReportingOverflow(b)
            let (d2, o2) = d1.subtractingReportingOverflow(borrow)
            lhs[i] = d2
            borrow = (o1 ? 1 : 0) + (o2 ? 1 : 0)
        }
        while lhs.last == 0 {
            lhs.removeLast()
        }
    }

    private static func shiftRightOneInPlace(_ limbs: inout [UInt64]) {
        guard !limbs.isEmpty else { return }
        for i in 0..<(limbs.count - 1) {
            limbs[i] = (limbs[i] >> 1) | (limbs[i + 1] << 63)
        }
        limbs[limbs.count - 1] >>= 1
        while limbs.last == 0 {
            limbs.removeLast()
        }
    }

    private static func shiftRightInPlace(_ limbs: inout [UInt64], by bits: Int) {
        guard !limbs.isEmpty, bits > 0 else { return }
        let wordShift = bits / 64
        guard wordShift < limbs.count else {
            limbs.removeAll(keepingCapacity: true)
            return
        }
        let bitShift = bits % 64
        let newCount = limbs.count - wordShift
        if bitShift == 0 {
            for i in 0..<newCount {
                limbs[i] = limbs[i + wordShift]
            }
        } else {
            for i in 0..<newCount {
                let low = limbs[i + wordShift] >> bitShift
                let high = (i + wordShift + 1 < limbs.count) ? (limbs[i + wordShift + 1] << (64 - bitShift)) : 0
                limbs[i] = low | high
            }
        }
        limbs.removeLast(wordShift)
        while limbs.last == 0 {
            limbs.removeLast()
        }
    }

    private static func trailingZeros(_ limbs: [UInt64]) -> Int {
        for (index, limb) in limbs.enumerated() where limb != 0 {
            return index * 64 + limb.trailingZeroBitCount
        }
        return 0
    }

    static func / (lhs: RoomACTExactInteger, rhs: RoomACTExactInteger) -> RoomACTExactInteger {
        divMod(lhs, rhs).quotient
    }

    /// Binary GCD (Stein's algorithm), always non-negative, operating in-place on limb buffers.
    static func gcd(_ first: RoomACTExactInteger, _ second: RoomACTExactInteger) -> RoomACTExactInteger {
        if first.isZero { return second.magnitude }
        if second.isZero { return first.magnitude }
        if first.limbs.count == 1, second.limbs.count == 1 {
            var a = first.limbs[0]
            var b = second.limbs[0]
            while b != 0 {
                let r = a % b
                a = b
                b = r
            }
            return RoomACTExactInteger(a)
        }
        var u = first.limbs
        var v = second.limbs
        let uTz = trailingZeros(u)
        let vTz = trailingZeros(v)
        let common = min(uTz, vTz)
        shiftRightInPlace(&u, by: uTz)
        shiftRightInPlace(&v, by: vTz)
        if (u.count == 1 && u[0] == 1) || (v.count == 1 && v[0] == 1) {
            return RoomACTExactInteger.one.shiftedLeft(by: common)
        }
        while !v.isEmpty {
            if u.count == 1, v.count == 1 {
                var a = u[0]
                var b = v[0]
                while b != 0 {
                    let r = a % b
                    a = b
                    b = r
                }
                return RoomACTExactInteger(a).shiftedLeft(by: common)
            }
            if compareMagnitude(u, v) > 0 {
                swap(&u, &v)
            }
            if u.count == 1 && u[0] == 1 {
                return RoomACTExactInteger.one.shiftedLeft(by: common)
            }
            subMagnitudeInPlace(&v, u)
            if !v.isEmpty {
                shiftRightInPlace(&v, by: trailingZeros(v))
            }
        }
        return RoomACTExactInteger(isNegative: false, limbs: u).shiftedLeft(by: common)
    }
}

/// Exact rational number `numerator / denominator` with `denominator > 0` in lowest terms.
struct RoomACTExactRational: Comparable, Equatable {
    typealias BigInt = RoomACTExactInteger

    let numerator: BigInt
    let denominator: BigInt

    static let zero = RoomACTExactRational(normalizedNumerator: .zero, denominator: .one)
    static let one = RoomACTExactRational(normalizedNumerator: .one, denominator: .one)

    private init(normalizedNumerator: BigInt, denominator: BigInt) {
        self.numerator = normalizedNumerator
        self.denominator = denominator
    }

    init(_ numerator: BigInt, _ denominator: BigInt) {
        precondition(!denominator.isZero, "exact rational denominator must be nonzero")
        if numerator.isZero {
            self.numerator = .zero
            self.denominator = .one
            return
        }
        var n = denominator.isNegative ? numerator.negated : numerator
        var d = denominator.magnitude
        let nTz = n.trailingZeroBitCount
        let dTz = d.trailingZeroBitCount
        let common2 = min(nTz, dTz)
        if common2 > 0 {
            n = n.shiftedRight(by: common2)
            d = d.shiftedRight(by: common2)
        }
        // If denominator is 1 or a remaining power of two (while n is now odd), already in lowest terms!
        if d == .one || (dTz - common2) == (d.bitWidth - 1) {
            self.numerator = n
            self.denominator = d
            return
        }
        let g = BigInt.gcd(n, d)
        if g == .one {
            self.numerator = n
            self.denominator = d
        } else {
            self.numerator = n / g
            self.denominator = d / g
        }
    }

    init(_ value: Int) {
        self.init(normalizedNumerator: BigInt(value), denominator: .one)
    }

    /// Exact dyadic rational value of any finite IEEE-754 `Double`.
    init(double value: Double) {
        precondition(value.isFinite, "exact rational requires a finite Double")
        if value == 0 {
            self.numerator = .zero
            self.denominator = .one
            return
        }
        let bits = value.bitPattern
        let negative = (bits >> 63) != 0
        let rawExp = Int((bits >> 52) & 0x7FF)
        let frac = bits & ((UInt64(1) << 52) - 1)
        var sig: UInt64
        var exp: Int
        if rawExp == 0 {
            sig = frac
            exp = -1074
        } else {
            sig = (UInt64(1) << 52) | frac
            exp = rawExp - 1075
        }
        let tz = sig.trailingZeroBitCount
        sig >>= tz
        exp += tz
        let mag = BigInt(sig)
        if exp >= 0 {
            let shifted = mag.shiftedLeft(by: exp)
            self.numerator = negative ? shifted.negated : shifted
            self.denominator = .one
        } else {
            self.numerator = negative ? mag.negated : mag
            self.denominator = BigInt.one.shiftedLeft(by: -exp)
        }
    }

    var isZero: Bool { numerator.isZero }
    var sign: Int { numerator.sign }
    var negated: RoomACTExactRational {
        RoomACTExactRational(normalizedNumerator: numerator.negated, denominator: denominator)
    }

    static func < (lhs: RoomACTExactRational, rhs: RoomACTExactRational) -> Bool {
        (lhs.numerator * rhs.denominator) < (rhs.numerator * lhs.denominator)
    }

    static func + (lhs: RoomACTExactRational, rhs: RoomACTExactRational) -> RoomACTExactRational {
        if lhs.isZero { return rhs }
        if rhs.isZero { return lhs }
        if lhs.denominator == rhs.denominator {
            return RoomACTExactRational(lhs.numerator + rhs.numerator, lhs.denominator)
        }
        return RoomACTExactRational(
            lhs.numerator * rhs.denominator + rhs.numerator * lhs.denominator,
            lhs.denominator * rhs.denominator
        )
    }

    static func - (lhs: RoomACTExactRational, rhs: RoomACTExactRational) -> RoomACTExactRational {
        if rhs.isZero { return lhs }
        if lhs.isZero { return rhs.negated }
        if lhs.denominator == rhs.denominator {
            return RoomACTExactRational(lhs.numerator - rhs.numerator, lhs.denominator)
        }
        return RoomACTExactRational(
            lhs.numerator * rhs.denominator - rhs.numerator * lhs.denominator,
            lhs.denominator * rhs.denominator
        )
    }

    static func * (lhs: RoomACTExactRational, rhs: RoomACTExactRational) -> RoomACTExactRational {
        RoomACTExactRational(lhs.numerator * rhs.numerator, lhs.denominator * rhs.denominator)
    }

    static func / (lhs: RoomACTExactRational, rhs: RoomACTExactRational) -> RoomACTExactRational {
        RoomACTExactRational(lhs.numerator * rhs.denominator, lhs.denominator * rhs.numerator)
    }

    func floorInteger() -> BigInt {
        let (q, r) = BigInt.divMod(numerator, denominator)
        if !r.isZero, numerator.isNegative {
            return q - .one
        }
        return q
    }

    func ceilInteger() -> BigInt {
        let (q, r) = BigInt.divMod(numerator, denominator)
        if !r.isZero, !numerator.isNegative {
            return q + .one
        }
        return q
    }

    /// Initial `Double` approximation within ~1 ulp across the entire finite range (including subnormals).
    private func approximateDouble() -> Double {
        guard !isZero else { return 0 }
        let nMag = numerator.magnitude
        let dMag = denominator
        let expApprox = nMag.bitWidth - dMag.bitWidth
        if expApprox < -1076 {
            return numerator.isNegative ? -Double.leastNonzeroMagnitude : Double.leastNonzeroMagnitude
        }
        if expApprox > 1024 {
            return numerator.isNegative ? -Double.greatestFiniteMagnitude : Double.greatestFiniteMagnitude
        }
        // Compute 56 bits of quotient magnitude: (nMag * 2^shift) / dMag
        let shift = 56 - expApprox
        let q: BigInt
        if shift >= 0 {
            q = nMag.shiftedLeft(by: shift) / dMag
        } else {
            q = nMag / dMag.shiftedLeft(by: -shift)
        }
        let magDouble = scalbn(q.asDoubleMagnitude, -shift)
        let clamped = magDouble.isFinite ? magDouble : Double.greatestFiniteMagnitude
        return numerator.isNegative ? -clamped : clamped
    }

    /// Exact smallest representable `Double` greater than or equal to `self`.
    func ceilDouble() -> Double {
        if isZero { return 0 }
        var d = approximateDouble()
        if !d.isFinite { d = sign > 0 ? Double.greatestFiniteMagnitude : -Double.greatestFiniteMagnitude }
        while RoomACTExactRational(double: d) < self {
            d = d.nextUp
        }
        while d > -Double.greatestFiniteMagnitude {
            let prev = d.nextDown
            if RoomACTExactRational(double: prev) >= self {
                d = prev
            } else {
                break
            }
        }
        return d == 0 ? 0 : d
    }

    /// Exact largest representable `Double` less than or equal to `self`.
    func floorDouble() -> Double {
        if isZero { return 0 }
        var d = approximateDouble()
        if !d.isFinite { d = sign > 0 ? Double.greatestFiniteMagnitude : -Double.greatestFiniteMagnitude }
        while RoomACTExactRational(double: d) > self {
            d = d.nextDown
        }
        while d < Double.greatestFiniteMagnitude {
            let next = d.nextUp
            if RoomACTExactRational(double: next) <= self {
                d = next
            } else {
                break
            }
        }
        return d == 0 ? 0 : d
    }
}

/// Exact representable convex hull realization for ACT clipped convex components.
///
/// Given a clipped convex region `A` (rectangle intersected with exact contour half-planes and crossing-table-realized
/// interior half-planes), computes the exact convex hull of `A ∩ Double^2` without any fixed column cap, tolerance,
/// or outside-contour approximation. When `A` has strictly positive exact area but `conv(A ∩ Double^2)` has zero area
/// (collinear representable interior points), applies the approved deterministic lexicographic 1-ulp cell-interior
/// exception, failing closed when fewer than two collinear endpoints or no valid cell-interior point exists.
enum RoomArchitecturalACTExactHull {
    typealias Point = RoomArchitecturalPlanPoint
    typealias Rectangle = RoomArchitecturalACTPlanClip.Rectangle
    typealias Rational = RoomACTExactRational
    typealias BigInt = RoomACTExactInteger

    struct RationalPoint: Equatable {
        let x: Rational
        let z: Rational
    }

    struct HalfPlane {
        let start: Point
        let end: Point
    }

    /// Clips `rectangle` against every directed half-plane `orient(start, end, p) >= 0` in exact rational arithmetic.
    static func exactClipHalfPlanes(rectangle: Rectangle, halfPlanes: [HalfPlane]) -> [RationalPoint] {
        var polygon: [RationalPoint] = [
            RationalPoint(x: Rational(double: rectangle.minX), z: Rational(double: rectangle.minZ)),
            RationalPoint(x: Rational(double: rectangle.maxX), z: Rational(double: rectangle.minZ)),
            RationalPoint(x: Rational(double: rectangle.maxX), z: Rational(double: rectangle.maxZ)),
            RationalPoint(x: Rational(double: rectangle.minX), z: Rational(double: rectangle.maxZ))
        ]
        for hp in halfPlanes {
            guard !polygon.isEmpty else { break }
            let ax = Rational(double: hp.start.x)
            let az = Rational(double: hp.start.z)
            let dx = Rational(double: hp.end.x) - ax
            let dz = Rational(double: hp.end.z) - az
            func side(_ p: RationalPoint) -> Rational {
                dx * (p.z - az) - dz * (p.x - ax)
            }
            var output: [RationalPoint] = []
            for i in polygon.indices {
                let u = polygon[i]
                let v = polygon[(i + 1) % polygon.count]
                let fu = side(u)
                let fv = side(v)
                if fu.sign >= 0 {
                    output.append(u)
                    if fv.sign < 0 {
                        let t = fu / (fu - fv)
                        output.append(RationalPoint(x: u.x + t * (v.x - u.x), z: u.z + t * (v.z - u.z)))
                    }
                } else if fv.sign > 0 {
                    let t = fu / (fu - fv)
                    output.append(RationalPoint(x: u.x + t * (v.x - u.x), z: u.z + t * (v.z - u.z)))
                }
            }
            polygon = deduplicated(output)
        }
        return polygon
    }

    /// Exact doubled signed area of a rational polygon (> 0 when counterclockwise with positive area).
    static func exactDoubledArea(_ polygon: [RationalPoint]) -> Rational {
        guard polygon.count >= 3 else { return .zero }
        var sum = Rational.zero
        for i in polygon.indices {
            let a = polygon[i]
            let b = polygon[(i + 1) % polygon.count]
            sum = sum + (a.x * b.z - b.x * a.z)
        }
        return sum
    }

    private static func deduplicated(_ polygon: [RationalPoint]) -> [RationalPoint] {
        var out: [RationalPoint] = []
        for p in polygon where out.last != p {
            out.append(p)
        }
        if out.count > 1, out.first == out.last {
            out.removeLast()
        }
        return out
    }

    private static func doubleOrientation(_ a: Point, _ b: Point, _ c: Point) -> Int {
        RoomClearanceExactPredicates.orientation(
            RoomClearanceExactPoint(a),
            RoomClearanceExactPoint(b),
            RoomClearanceExactPoint(c)
        )
    }

    private struct LinearEdge {
        let xStart: Rational
        let xEnd: Rational
        let slope: Rational
        let intercept: Rational
    }

    /// Exact convex hull of `exactPolygon ∩ Double^2`.
    ///
    /// - If `exactPolygon ∩ Double^2` has positive area, returns its strictly convex counterclockwise hull with
    ///   collinear interior vertices removed.
    /// - If `exactPolygon ∩ Double^2` has zero area, returns its sorted unique extreme endpoints (0, 1, or 2 points).
    static func exactRepresentableHull(of exactPolygon: [RationalPoint]) -> [Point] {
        guard exactPolygon.count >= 3 else { return [] }
        // Fast path: if every vertex of the convex rational polygon is already an exact Double,
        // conv(exactPolygon ∩ Double^2) == exactPolygon (after dropping collinear vertices).
        var exactVertices: [Point] = []
        exactVertices.reserveCapacity(exactPolygon.count)
        var allRepresentable = true
        for p in exactPolygon {
            let xd = p.x.floorDouble()
            let zd = p.z.floorDouble()
            if Rational(double: xd) == p.x && Rational(double: zd) == p.z {
                exactVertices.append(Point(x: foldedZero(xd), z: foldedZero(zd)))
            } else {
                allRepresentable = false
                break
            }
        }
        if allRepresentable, exactVertices.count >= 3 {
            var cleaned: [Point] = []
            for i in exactVertices.indices {
                let prev = exactVertices[(i + exactVertices.count - 1) % exactVertices.count]
                let curr = exactVertices[i]
                let next = exactVertices[(i + 1) % exactVertices.count]
                if doubleOrientation(prev, curr, next) != 0 {
                    cleaned.append(curr)
                }
            }
            if cleaned.count >= 3 {
                return cleaned
            }
        }
        var xsSorted: [Rational] = []
        for p in exactPolygon {
            if !xsSorted.contains(p.x) {
                xsSorted.append(p.x)
            }
        }
        xsSorted.sort()
        guard let xMinR = xsSorted.first, let xMaxR = xsSorted.last else { return [] }
        let xLoAll = xMinR.ceilDouble()
        let xHiAll = xMaxR.floorDouble()
        guard xLoAll <= xHiAll else { return [] }

        var lowerEdges: [LinearEdge] = []
        var upperEdges: [LinearEdge] = []
        for i in exactPolygon.indices {
            let u = exactPolygon[i]
            let v = exactPolygon[(i + 1) % exactPolygon.count]
            if v.x > u.x {
                let s = (v.z - u.z) / (v.x - u.x)
                let c = u.z - s * u.x
                lowerEdges.append(LinearEdge(xStart: u.x, xEnd: v.x, slope: s, intercept: c))
            } else if v.x < u.x {
                let s = (u.z - v.z) / (u.x - v.x)
                let c = v.z - s * v.x
                upperEdges.append(LinearEdge(xStart: v.x, xEnd: u.x, slope: s, intercept: c))
            }
        }
        lowerEdges.sort { $0.xStart < $1.xStart }
        upperEdges.sort { $0.xStart < $1.xStart }
        guard !lowerEdges.isEmpty, !upperEdges.isEmpty else { return [] }

        func activeEdge(_ edges: [LinearEdge], at mid: Rational) -> LinearEdge {
            for edge in edges where edge.xStart <= mid && mid <= edge.xEnd {
                return edge
            }
            return edges[edges.count - 1]
        }

        // 1. Find exact leftmost representable x_min and rightmost representable x_max where ceil(z_low(x)) <= floor(z_high(x)).
        var xMinValid: Double?
        let two = Rational(2)
        for k in 0..<(xsSorted.count - 1) {
            let xa = xsSorted[k], xb = xsSorted[k + 1]
            let d0 = xa.ceilDouble(), d1 = xb.floorDouble()
            guard d0 <= d1 else { continue }
            let mid = (xa + xb) / two
            let le = activeEdge(lowerEdges, at: mid)
            let ue = activeEdge(upperEdges, at: mid)
            if let found = firstValidX(s1: le.slope, c1: le.intercept, s2: ue.slope, c2: ue.intercept, xLo: d0, xHi: d1) {
                xMinValid = found
                break
            }
        }
        guard let xMin = xMinValid else { return [] }

        var xMaxValid: Double?
        for k in stride(from: xsSorted.count - 2, through: 0, by: -1) {
            let xa = xsSorted[k], xb = xsSorted[k + 1]
            let d0 = xa.ceilDouble(), d1 = xb.floorDouble()
            guard d0 <= d1 else { continue }
            let mid = (xa + xb) / two
            let le = activeEdge(lowerEdges, at: mid)
            let ue = activeEdge(upperEdges, at: mid)
            if let found = lastValidX(s1: le.slope, c1: le.intercept, s2: ue.slope, c2: ue.intercept, xLo: d0, xHi: d1) {
                xMaxValid = found
                break
            }
        }
        guard let xMax = xMaxValid, xMin <= xMax else { return [] }

        // 2. Exact lower hull of {(x, z) in D^2 : x in [xMin, xMax], z >= z_low(x)} and exact upper hull via z -> -z.
        var lowerCandidates: [Point] = []
        for edge in lowerEdges {
            let d0 = max(xMin, edge.xStart.ceilDouble())
            let d1 = min(xMax, edge.xEnd.floorDouble())
            if d0 <= d1 {
                lowerCandidates += lowerHullOfLine(slope: edge.slope, intercept: edge.intercept, xLo: d0, xHi: d1)
            }
        }
        var upperCandidates: [Point] = []
        for edge in upperEdges {
            let d0 = max(xMin, edge.xStart.ceilDouble())
            let d1 = min(xMax, edge.xEnd.floorDouble())
            if d0 <= d1 {
                upperCandidates += lowerHullOfLine(
                    slope: edge.slope.negated,
                    intercept: edge.intercept.negated,
                    xLo: d0,
                    xHi: d1
                ).map { Point(x: foldedZero($0.x), z: foldedZero(-$0.z)) }
            }
        }

        // Include exact vertical extremes at xMin and xMax in case a single-column vertical segment occurs.
        let lowerSorted = uniqueSortedPoints(lowerCandidates)
        var lowerHull: [Point] = []
        for pt in lowerSorted {
            while lowerHull.count >= 2, doubleOrientation(lowerHull[lowerHull.count - 2], lowerHull[lowerHull.count - 1], pt) <= 0 {
                lowerHull.removeLast()
            }
            lowerHull.append(pt)
        }

        let upperSortedDesc = uniqueSortedPoints(upperCandidates).reversed()
        var upperHull: [Point] = []
        for pt in upperSortedDesc {
            while upperHull.count >= 2, doubleOrientation(upperHull[upperHull.count - 2], upperHull[upperHull.count - 1], pt) <= 0 {
                upperHull.removeLast()
            }
            upperHull.append(pt)
        }

        if lowerHull.count == 1, upperHull.count == 1 {
            return lowerHull[0] == upperHull[0] ? [lowerHull[0]] : [lowerHull[0], upperHull[0]]
        }

        var combined = lowerHull
        for pt in upperHull where pt != combined.last && pt != combined.first {
            combined.append(pt)
        }

        if combined.count >= 3 {
            var cleaned: [Point] = []
            for i in combined.indices {
                let prev = combined[(i + combined.count - 1) % combined.count]
                let curr = combined[i]
                let next = combined[(i + 1) % combined.count]
                if doubleOrientation(prev, curr, next) != 0 {
                    cleaned.append(curr)
                }
            }
            if cleaned.count >= 3 {
                return cleaned
            }
        }

        // Zero-area representable hull: return extreme collinear endpoints sorted lexicographically.
        let allExtreme = uniqueSortedPoints(lowerHull + upperHull)
        if allExtreme.count >= 2 {
            return [allExtreme[0], allExtreme[allExtreme.count - 1]]
        }
        return allExtreme
    }

    /// Approved deterministic zero-hull realization for an exact-positive clipped component whose representable
    /// interior hull has zero area.
    ///
    /// Retains the two extreme collinear representable endpoints and adds ONLY the deterministic lexicographically
    /// selected cell-interior point one representable step outward. Fails closed when fewer than two collinear
    /// endpoints exist or no valid cell-interior point satisfies all interior-edge and single-point constraints.
    static func zeroHullRealization(
        rectangle: Rectangle,
        hull: [Point],
        interiorEdges: [HalfPlane],
        exactPolygon: [RationalPoint],
        name: String
    ) throws -> [Point] {
        guard hull.count >= 2 else {
            throw RoomNeutralMeshError.invalidMesh(
                name: name,
                reason: "exact-positive clipped component has fewer than two collinear representable endpoints"
            )
        }
        let e0 = hull[0]
        let e1 = hull[hull.count - 1]
        guard e0 != e1 else {
            throw RoomNeutralMeshError.invalidMesh(
                name: name,
                reason: "exact-positive clipped component has fewer than two distinct collinear representable endpoints"
            )
        }

        var best: Point?
        func consider(_ candidate: Point) {
            if let existing = best {
                if (candidate.x, candidate.z) < (existing.x, existing.z) {
                    best = candidate
                }
            } else {
                best = candidate
            }
        }

        if e0.z == e1.z {
            let zb = e0.z
            let zbR = Rational(double: zb)
            let x0 = min(e0.x, e1.x)
            let x1 = max(e0.x, e1.x)
            let minZ = exactPolygon.map(\.z).min() ?? zbR
            let maxZ = exactPolygon.map(\.z).max() ?? zbR
            var zCandidates: [Double] = []
            if minZ < zbR, zb.nextDown > rectangle.minZ {
                zCandidates.append(zb.nextDown)
            }
            if maxZ > zbR, zb.nextUp < rectangle.maxZ {
                zCandidates.append(zb.nextUp)
            }
            for zOut in zCandidates {
                if let x = smallestValidCoordinateOnLine(
                    lo: x0, hi: x1,
                    strictMin: rectangle.minX, strictMax: rectangle.maxX,
                    fixedCoord: zOut, fixedIsZ: true, interiorEdges: interiorEdges
                ) {
                    consider(Point(x: foldedZero(x), z: foldedZero(zOut)))
                }
            }
        } else if e0.x == e1.x {
            let xb = e0.x
            let xbR = Rational(double: xb)
            let z0 = min(e0.z, e1.z)
            let z1 = max(e0.z, e1.z)
            let minX = exactPolygon.map(\.x).min() ?? xbR
            let maxX = exactPolygon.map(\.x).max() ?? xbR
            var xCandidates: [Double] = []
            if minX < xbR, xb.nextDown > rectangle.minX {
                xCandidates.append(xb.nextDown)
            }
            if maxX > xbR, xb.nextUp < rectangle.maxX {
                xCandidates.append(xb.nextUp)
            }
            for xOut in xCandidates {
                if let z = smallestValidCoordinateOnLine(
                    lo: z0, hi: z1,
                    strictMin: rectangle.minZ, strictMax: rectangle.maxZ,
                    fixedCoord: xOut, fixedIsZ: false, interiorEdges: interiorEdges
                ) {
                    consider(Point(x: foldedZero(xOut), z: foldedZero(z)))
                }
            }
        } else {
            // General diagonal collinear endpoints: check 1-ulp-outward cell-interior neighbors of e0 and e1
            // and certify via exact closed-triangle representable coverage (edges and interior) that no additional
            // representable point outside exactPolygon other than `cand` is covered.
            let seeds: [Point] = [
                Point(x: e0.x.nextDown, z: e0.z), Point(x: e0.x.nextUp, z: e0.z),
                Point(x: e0.x, z: e0.z.nextDown), Point(x: e0.x, z: e0.z.nextUp),
                Point(x: e1.x.nextDown, z: e1.z), Point(x: e1.x.nextUp, z: e1.z),
                Point(x: e1.x, z: e1.z.nextDown), Point(x: e1.x, z: e1.z.nextUp)
            ]
            var seenCandidates: [Point] = []
            for cand in seeds {
                let normalized = Point(x: foldedZero(cand.x), z: foldedZero(cand.z))
                if seenCandidates.contains(normalized) { continue }
                seenCandidates.append(normalized)
                guard normalized.x > rectangle.minX, normalized.x < rectangle.maxX,
                      normalized.z > rectangle.minZ, normalized.z < rectangle.maxZ,
                      doubleOrientation(e0, e1, normalized) != 0,
                      interiorEdges.allSatisfy({ doubleOrientation($0.start, $0.end, normalized) >= 0 })
                else { continue }
                let tri = doubleOrientation(e0, e1, normalized) > 0 ? [e0, e1, normalized] : [e0, normalized, e1]
                if closedTriangleCoversOnlyCandidateOutside(tri, candidate: normalized, exactPolygon: exactPolygon) {
                    consider(normalized)
                }
            }
        }

        guard let selected = best else {
            throw RoomNeutralMeshError.invalidMesh(
                name: name,
                reason: "exact-positive zero-hull component has no valid cell-interior realization point"
            )
        }
        return doubleOrientation(e0, e1, selected) > 0 ? [e0, e1, selected] : [e0, selected, e1]
    }

    /// Exact closed-triangle representable coverage predicate for the diagonal zero-hull branch.
    ///
    /// Returns `true` iff every representable `Double` point in the closed triangle `tri` (vertices, closed edges, and
    /// interior) other than `candidate` lies inside the convex counterclockwise rational polygon `exactPolygon`.
    ///
    /// Proof: a point `q ∈ tri ∩ Double^2` lies outside `exactPolygon` iff `orient(a, b, q) < 0` for some edge `(a, b)`
    /// of `exactPolygon`. Clipping `tri` to `orient(a, b, q) <= 0` yields `slice`, and partitioning `Double^2 \ {cand}`
    /// into four exact closed regions (`x <= cand.x.nextDown`, `x >= cand.x.nextUp`, and `x == cand.x` with
    /// `z <= cand.z.nextDown` or `z >= cand.z.nextUp`) guarantees by linearity of `orient(a, b, ·)` that `slice \ {cand}`
    /// contains a representable point with `orient(a, b, q) < 0` iff at least one extreme representable point of one of
    /// those four clipped regions has `orient(a, b, v) < 0`.
    private static func closedTriangleCoversOnlyCandidateOutside(
        _ tri: [Point],
        candidate: Point,
        exactPolygon: [RationalPoint]
    ) -> Bool {
        let triRational = tri.map { RationalPoint(x: Rational(double: $0.x), z: Rational(double: $0.z)) }
        let candR = RationalPoint(x: Rational(double: candidate.x), z: Rational(double: candidate.z))

        for i in exactPolygon.indices {
            let a = exactPolygon[i]
            let b = exactPolygon[(i + 1) % exactPolygon.count]
            let dx = b.x - a.x
            let dz = b.z - a.z
            func edgeOrient(_ p: RationalPoint) -> Rational {
                dx * (p.z - a.z) - dz * (p.x - a.x)
            }
            func doublePointStrictlyOutside(_ pt: Point) -> Bool {
                edgeOrient(RationalPoint(x: Rational(double: pt.x), z: Rational(double: pt.z))).sign < 0
            }

            // Since e0, e1 lie in exactPolygon (orient >= 0), only `candidate` can have orient < 0.
            guard edgeOrient(candR).sign < 0 else { continue }

            let slice = clipRationalPolygon(triRational) { p in Rational.zero - edgeOrient(p) }
            guard slice.count >= 3 else { continue }

            // Regions R3 and R4: x == candidate.x, z <= candidate.z.nextDown or z >= candidate.z.nextUp.
            if let (loZ, hiZ) = verticalSliceSpan(of: slice, at: candR.x) {
                let downLimit = Rational(double: candidate.z.nextDown)
                let r3Hi = hiZ < downLimit ? hiZ : downLimit
                if loZ <= r3Hi {
                    let z0 = loZ.ceilDouble()
                    let z1 = r3Hi.floorDouble()
                    if z0 <= z1 {
                        if doublePointStrictlyOutside(Point(x: candidate.x, z: foldedZero(z0)))
                            || doublePointStrictlyOutside(Point(x: candidate.x, z: foldedZero(z1))) {
                            return false
                        }
                    }
                }
                let upLimit = Rational(double: candidate.z.nextUp)
                let r4Lo = loZ > upLimit ? loZ : upLimit
                if r4Lo <= hiZ {
                    let z0 = r4Lo.ceilDouble()
                    let z1 = hiZ.floorDouble()
                    if z0 <= z1 {
                        if doublePointStrictlyOutside(Point(x: candidate.x, z: foldedZero(z0)))
                            || doublePointStrictlyOutside(Point(x: candidate.x, z: foldedZero(z1))) {
                            return false
                        }
                    }
                }
            }

            // Region R1: x <= candidate.x.nextDown.
            let xLeft = foldedZero(candidate.x.nextDown)
            let xLeftR = Rational(double: xLeft)
            let sliceMinX = slice.map(\.x).min()!
            if sliceMinX == xLeftR {
                if let (loZ, hiZ) = verticalSliceSpan(of: slice, at: xLeftR) {
                    let z0 = loZ.ceilDouble(), z1 = hiZ.floorDouble()
                    if z0 <= z1,
                       (doublePointStrictlyOutside(Point(x: xLeft, z: foldedZero(z0)))
                        || doublePointStrictlyOutside(Point(x: xLeft, z: foldedZero(z1)))) {
                        return false
                    }
                }
            } else if sliceMinX < xLeftR {
                let leftPoly = clipRationalPolygon(slice) { p in xLeftR - p.x }
                for v in exactRepresentableHull(of: leftPoly) where doublePointStrictlyOutside(v) {
                    return false
                }
            }

            // Region R2: x >= candidate.x.nextUp.
            let xRight = foldedZero(candidate.x.nextUp)
            let xRightR = Rational(double: xRight)
            let sliceMaxX = slice.map(\.x).max()!
            if sliceMaxX == xRightR {
                if let (loZ, hiZ) = verticalSliceSpan(of: slice, at: xRightR) {
                    let z0 = loZ.ceilDouble(), z1 = hiZ.floorDouble()
                    if z0 <= z1,
                       (doublePointStrictlyOutside(Point(x: xRight, z: foldedZero(z0)))
                        || doublePointStrictlyOutside(Point(x: xRight, z: foldedZero(z1)))) {
                        return false
                    }
                }
            } else if sliceMaxX > xRightR {
                let rightPoly = clipRationalPolygon(slice) { p in p.x - xRightR }
                for v in exactRepresentableHull(of: rightPoly) where doublePointStrictlyOutside(v) {
                    return false
                }
            }
        }
        return true
    }

    private static func clipRationalPolygon(
        _ polygon: [RationalPoint],
        keeping side: (RationalPoint) -> Rational
    ) -> [RationalPoint] {
        guard !polygon.isEmpty else { return [] }
        var output: [RationalPoint] = []
        for i in polygon.indices {
            let u = polygon[i]
            let v = polygon[(i + 1) % polygon.count]
            let fu = side(u)
            let fv = side(v)
            if fu.sign >= 0 {
                output.append(u)
                if fv.sign < 0 {
                    let t = fu / (fu - fv)
                    output.append(RationalPoint(x: u.x + t * (v.x - u.x), z: u.z + t * (v.z - u.z)))
                }
            } else if fv.sign > 0 {
                let t = fu / (fu - fv)
                output.append(RationalPoint(x: u.x + t * (v.x - u.x), z: u.z + t * (v.z - u.z)))
            }
        }
        return deduplicated(output)
    }

    private static func verticalSliceSpan(of polygon: [RationalPoint], at xVal: Rational) -> (Rational, Rational)? {
        var lo: Rational?
        var hi: Rational?
        func record(_ z: Rational) {
            if let cur = lo { if z < cur { lo = z } } else { lo = z }
            if let cur = hi { if z > cur { hi = z } } else { hi = z }
        }
        for i in polygon.indices {
            let a = polygon[i]
            let b = polygon[(i + 1) % polygon.count]
            if a.x == xVal { record(a.z) }
            if b.x == xVal { record(b.z) }
            if (a.x < xVal && xVal < b.x) || (b.x < xVal && xVal < a.x) {
                let z = a.z + (b.z - a.z) * (xVal - a.x) / (b.x - a.x)
                record(z)
            }
        }
        guard let l = lo, let h = hi, l <= h else { return nil }
        return (l, h)
    }

    private static func smallestValidCoordinateOnLine(
        lo: Double,
        hi: Double,
        strictMin: Double,
        strictMax: Double,
        fixedCoord: Double,
        fixedIsZ: Bool,
        interiorEdges: [HalfPlane]
    ) -> Double? {
        var loR = Rational(double: lo)
        var hiR = Rational(double: hi)
        let fixedR = Rational(double: fixedCoord)
        for edge in interiorEdges {
            let ax = Rational(double: edge.start.x), az = Rational(double: edge.start.z)
            let bx = Rational(double: edge.end.x), bz = Rational(double: edge.end.z)
            if fixedIsZ {
                if bz == az {
                    if ((bx - ax) * (fixedR - az)).sign < 0 { return nil }
                } else {
                    let xc = ax + (bx - ax) * (fixedR - az) / (bz - az)
                    if bz < az {
                        if xc > loR { loR = xc }
                    } else {
                        if xc < hiR { hiR = xc }
                    }
                }
            } else {
                if bx == ax {
                    if ((bz - az) * (fixedR - ax)).sign > 0 { return nil }
                } else {
                    let zc = az + (bz - az) * (fixedR - ax) / (bx - ax)
                    if bx > ax {
                        if zc > loR { loR = zc }
                    } else {
                        if zc < hiR { hiR = zc }
                    }
                }
            }
            if loR > hiR { return nil }
        }
        var lx = loR.ceilDouble()
        var hx = hiR.floorDouble()
        if lx <= strictMin { lx = strictMin.nextUp }
        if hx >= strictMax { hx = strictMax.nextDown }
        return lx <= hx ? lx : nil
    }

    // MARK: Exact Lattice Primitives

    private static func posBinade(of v: Double) -> (lo: Double, hi: Double, step: Double) {
        precondition(v > 0 && v.isFinite)
        if v < Double.leastNormalMagnitude {
            return (0.0, Double.leastNormalMagnitude, Double.leastNonzeroMagnitude)
        }
        let lo = Double(sign: .plus, exponent: v.exponent, significand: 1.0)
        return (lo, lo * 2.0, lo.ulp)
    }

    /// Binade `[zLo, zHi]` with uniform spacing `dz` containing adjacent Doubles `mDn < mUp`.
    private static func binadeForAdjacentInterval(_ mDn: Double, _ mUp: Double) -> (lo: Double, hi: Double, dz: Double) {
        if mDn >= 0 {
            if mUp <= Double.leastNormalMagnitude {
                return (0.0, Double.leastNormalMagnitude, Double.leastNonzeroMagnitude)
            }
            let pos = posBinade(of: mDn > 0 ? mDn : mUp)
            return (pos.lo, pos.hi, pos.step)
        } else {
            if -mDn <= Double.leastNormalMagnitude {
                return (-Double.leastNormalMagnitude, 0.0, Double.leastNonzeroMagnitude)
            }
            let pos = posBinade(of: -mUp > 0 ? -mUp : -mDn)
            return (-pos.hi, -pos.lo, pos.step)
        }
    }

    /// Smallest integer `i` in `0...n` such that some integer `j` satisfies `a1*i + b1 <= j <= a2*i + b2`,
    /// assuming `a1*i + b1 <= a2*i + b2` on `0...n`. Runs in `O(log n)` Euclidean reductions.
    private static func minIInWedge(
        a1 inA1: Rational,
        b1 inB1: Rational,
        a2 inA2: Rational,
        b2 inB2: Rational,
        n: BigInt
    ) -> BigInt? {
        if n.isNegative { return nil }
        if inB1.ceilInteger() <= inB2.floorInteger() { return .zero }
        let m = inB1.floorInteger()
        let mR = Rational(m, .one)
        var a1 = inA1, a2 = inA2
        let b1 = inB1 - mR, b2 = inB2 - mR
        // Now 0 < b1 <= b2 < 1.
        if a1.sign >= 0 && a2.sign <= 0 { return nil }
        if a1.sign <= 0 && a2.sign >= 0 {
            var best: BigInt?
            if a1.sign < 0 {
                let i0 = (b1.negated / a1).ceilInteger()
                if !i0.isNegative && i0 <= n { best = i0 }
            }
            if a2.sign > 0 {
                let i1 = ((Rational.one - b2) / a2).ceilInteger()
                if !i1.isNegative && i1 <= n {
                    best = best.map { min($0, i1) } ?? i1
                }
            }
            return best
        }
        if a2.sign < 0 {
            return minIInWedge(
                a1: a2.negated,
                b1: Rational.one - b2,
                a2: a1.negated,
                b2: Rational.one - b1,
                n: n
            )
        }
        // Now a1 > 0 and a2 > 0.
        let k = min(a1, a2).floorInteger()
        if k > .zero {
            let kR = Rational(k, .one)
            a1 = a1 - kR
            a2 = a2 - kR
            if a1.isZero {
                guard !a2.isZero else { return nil }
                let i1 = ((Rational.one - b2) / a2).ceilInteger()
                return i1 <= n ? i1 : nil
            }
            if a2.isZero { return nil }
        }
        let maxJ = (a2 * Rational(n, .one) + b2).floorInteger()
        if maxJ < .one { return nil }
        let iAt1 = ((Rational.one - b2) / a2).ceilInteger()
        if iAt1 <= n && (a1 * Rational(iAt1, .one) + b1) <= .one {
            return iAt1
        }
        let leftAt1 = (Rational.one - b2) / a2
        let rightAt1 = (Rational.one - b1) / a1
        if leftAt1 > rightAt1 { return nil }
        var effectiveMaxJ = maxJ
        if a1 > a2 {
            let jInter = (a1 * b2 - a2 * b1) / (a1 - a2)
            effectiveMaxJ = min(effectiveMaxJ, jInter.floorInteger())
            if effectiveMaxJ < .one { return nil }
        }
        guard let jPrime = minIInWedge(
            a1: Rational.one / a2,
            b1: leftAt1,
            a2: Rational.one / a1,
            b2: rightAt1,
            n: effectiveMaxJ - .one
        ) else {
            return nil
        }
        let jAns = Rational(jPrime + .one, .one)
        let iAns = ((jAns - b2) / a2).ceilInteger()
        return iAns <= n ? iAns : nil
    }

    private static func firstValidX(s1: Rational, c1: Rational, s2: Rational, c2: Rational, xLo: Double, xHi: Double) -> Double? {
        guard xLo <= xHi else { return nil }
        if xLo < 0 {
            let negLo = max(0.0, -xHi)
            let negHi = -xLo
            if let found = lastValidNonNegativeX(s1: s1.negated, c1: c1, s2: s2.negated, c2: c2, xLo: negLo, xHi: negHi) {
                return foldedZero(-found)
            }
        }
        if xHi >= 0 {
            return firstValidNonNegativeX(s1: s1, c1: c1, s2: s2, c2: c2, xLo: max(0.0, xLo), xHi: xHi)
        }
        return nil
    }

    private static func lastValidX(s1: Rational, c1: Rational, s2: Rational, c2: Rational, xLo: Double, xHi: Double) -> Double? {
        guard xLo <= xHi else { return nil }
        if xHi >= 0 {
            if let found = lastValidNonNegativeX(s1: s1, c1: c1, s2: s2, c2: c2, xLo: max(0.0, xLo), xHi: xHi) {
                return found
            }
        }
        if xLo < 0 {
            let negLo = max(0.0, -xHi)
            let negHi = -xLo
            if let found = firstValidNonNegativeX(s1: s1.negated, c1: c1, s2: s2.negated, c2: c2, xLo: negLo, xHi: negHi) {
                return foldedZero(-found)
            }
        }
        return nil
    }

    private static func firstValidNonNegativeX(s1: Rational, c1: Rational, s2: Rational, c2: Rational, xLo: Double, xHi: Double) -> Double? {
        var cur = xLo
        if cur == 0.0 {
            if c1.ceilDouble() <= c2.floorDouble() { return 0.0 }
            if xHi == 0.0 { return nil }
            let mDn = c1.floorDouble()
            let mUp = c1.ceilDouble()
            var xHit: Rational?
            if s1.sign < 0 {
                xHit = (Rational(double: mDn) - c1) / s1
            }
            if s2.sign > 0 {
                let cand = (Rational(double: mUp) - c2) / s2
                xHit = xHit.map { min($0, cand) } ?? cand
            }
            guard let hit = xHit, hit <= Rational(double: xHi) else { return nil }
            cur = max(Double.leastNonzeroMagnitude, hit.ceilDouble())
            if cur > xHi { return nil }
        }
        while cur <= xHi {
            let (_, xHiB, dx) = posBinade(of: cur)
            var segEnd = min(xHi, xHiB)
            let curR = Rational(double: cur)
            let z1 = s1 * curR + c1
            let z2 = s2 * curR + c2
            if z1.ceilDouble() <= z2.floorDouble() { return cur }
            let (zLoB, zHiB, dz) = binadeForAdjacentInterval(z1.floorDouble(), z1.ceilDouble())
            for (s, c) in [(s1, c1), (s2, c2)] {
                if s.sign > 0 {
                    let xl = (Rational(double: zHiB) - c) / s
                    if xl < Rational(double: segEnd) { segEnd = min(segEnd, xl.floorDouble()) }
                } else if s.sign < 0 {
                    let xl = (Rational(double: zLoB) - c) / s
                    if xl < Rational(double: segEnd) { segEnd = min(segEnd, xl.floorDouble()) }
                }
            }
            if segEnd < cur {
                if cur >= xHi { break }
                cur = cur.nextUp
                continue
            }
            let fDx = Rational(double: dx)
            let fDz = Rational(double: dz)
            let fZ0 = Rational(double: zLoB)
            let n = ((Rational(double: segEnd) - curR) / fDx).floorInteger()
            if let res = minIInWedge(
                a1: s1 * fDx / fDz,
                b1: (z1 - fZ0) / fDz,
                a2: s2 * fDx / fDz,
                b2: (z2 - fZ0) / fDz,
                n: n
            ), let idx = res.exactInt64 {
                return foldedZero(cur + Double(idx) * dx)
            }
            if segEnd >= xHi { break }
            cur = segEnd.nextUp
        }
        return nil
    }

    private static func lastValidNonNegativeX(s1: Rational, c1: Rational, s2: Rational, c2: Rational, xLo: Double, xHi: Double) -> Double? {
        var cur = xHi
        while cur >= xLo {
            let curR = Rational(double: cur)
            let z1 = s1 * curR + c1
            let z2 = s2 * curR + c2
            if z1.ceilDouble() <= z2.floorDouble() { return cur }
            if cur == 0.0 || cur <= xLo { return nil }
            let (loB, _, dx) = posBinade(of: cur)
            if cur == loB {
                cur = cur.nextDown
                continue
            }
            var segStart = max(xLo, loB)
            let (zLoB, zHiB, dz) = binadeForAdjacentInterval(z1.floorDouble(), z1.ceilDouble())
            for (s, c) in [(s1, c1), (s2, c2)] {
                if s.sign > 0 {
                    let xl = (Rational(double: zLoB) - c) / s
                    if xl > Rational(double: segStart) { segStart = max(segStart, xl.ceilDouble()) }
                } else if s.sign < 0 {
                    let xl = (Rational(double: zHiB) - c) / s
                    if xl > Rational(double: segStart) { segStart = max(segStart, xl.ceilDouble()) }
                }
            }
            if segStart > cur {
                if cur <= xLo { break }
                cur = cur.nextDown
                continue
            }
            let fNegDx = Rational(double: dx).negated
            let fDz = Rational(double: dz)
            let fZ0 = Rational(double: zLoB)
            let n = ((curR - Rational(double: segStart)) / Rational(double: dx)).floorInteger()
            if let res = minIInWedge(
                a1: s1 * fNegDx / fDz,
                b1: (z1 - fZ0) / fDz,
                a2: s2 * fNegDx / fDz,
                b2: (z2 - fZ0) / fDz,
                n: n
            ), let idx = res.exactInt64 {
                return foldedZero(cur - Double(idx) * dx)
            }
            if segStart <= xLo { break }
            cur = segStart.nextDown
        }
        return nil
    }

    /// Exact lower hull of `{(x, z) in D^2 : x in [xLo, xHi], z >= slope * x + intercept}` across all binades.
    private static func lowerHullOfLine(slope: Rational, intercept: Rational, xLo: Double, xHi: Double) -> [Point] {
        guard xLo <= xHi else { return [] }
        var pts: [Point] = []
        if xHi >= 0 {
            pts += lowerHullNonNegativeX(slope: slope, intercept: intercept, xLo: max(0.0, xLo), xHi: xHi)
        }
        if xLo < 0 {
            pts += lowerHullNonNegativeX(
                slope: slope.negated,
                intercept: intercept,
                xLo: max(0.0, -xHi),
                xHi: -xLo
            ).map { Point(x: foldedZero(-$0.x), z: foldedZero($0.z)) }
        }
        return pts
    }

    private static func lowerHullNonNegativeX(slope s: Rational, intercept c: Rational, xLo: Double, xHi: Double) -> [Point] {
        if s.isZero {
            let zc = c.ceilDouble()
            return xLo < xHi ? [Point(x: xLo, z: zc), Point(x: xHi, z: zc)] : [Point(x: xLo, z: zc)]
        }
        func zOf(_ x: Double) -> Rational { s * Rational(double: x) + c }
        func xOf(_ z: Double) -> Rational { (Rational(double: z) - c) / s }
        var pts: [Point] = []
        var cur = xLo
        if cur == 0.0 {
            let zc0 = c.ceilDouble()
            pts.append(Point(x: 0.0, z: zc0))
            if xHi == 0.0 { return pts }
            if c.isZero {
                // Scale-invariant ray from (0, 0): top 2 normal binades below xHi cover all smaller normal binades.
                let targetExp = max(xHi.exponent - 2, -1022)
                let jumped = Double(sign: .plus, exponent: targetExp, significand: 1.0)
                cur = jumped <= xHi ? jumped : Double.leastNonzeroMagnitude
            } else {
                let zTarget: Double
                if s.sign > 0 {
                    zTarget = (c == Rational(double: zc0)) ? zc0.nextUp : zc0
                } else {
                    zTarget = zc0.nextDown
                }
                let xExit = xOf(zTarget)
                let xJump = xExit.sign > 0 ? min(xHi, xExit.floorDouble()) : 0.0
                if xJump > 0.0 {
                    pts.append(Point(x: xJump, z: zOf(xJump).ceilDouble()))
                    if xJump >= xHi { return pts }
                    cur = xJump.nextUp
                } else {
                    cur = Double.leastNonzeroMagnitude
                }
            }
        }
        while cur <= xHi {
            let (_, xHiB, dx) = posBinade(of: cur)
            var segEnd = min(xHi, xHiB)
            let zCur = zOf(cur)
            let zcCur = zCur.ceilDouble()
            let zcEnd = zOf(segEnd).ceilDouble()
            if zcEnd == zcCur {
                pts.append(Point(x: cur, z: zcCur))
                if segEnd > cur { pts.append(Point(x: segEnd, z: zcEnd)) }
                if segEnd >= xHi { break }
                cur = segEnd.nextUp
                continue
            }
            if s.sign > 0, zcCur.nextUp == zcEnd {
                // Single 1-ulp upward step across [cur, segEnd]: exact hull in O(1).
                let xSwitch = min(segEnd, max(cur, xOf(zcCur).floorDouble()))
                pts.append(Point(x: cur, z: zcCur))
                if xSwitch > cur { pts.append(Point(x: xSwitch, z: zcCur)) }
                if xSwitch < segEnd {
                    let xAfter = xSwitch.nextUp
                    pts.append(Point(x: xAfter, z: zcEnd))
                    if segEnd > xAfter { pts.append(Point(x: segEnd, z: zcEnd)) }
                }
                if segEnd >= xHi { break }
                cur = segEnd.nextUp
                continue
            }
            if s.sign < 0, zcCur.nextDown == zcEnd {
                // Single 1-ulp downward step across [cur, segEnd]: exact hull in O(1).
                let xFirstLower = min(segEnd, max(cur, xOf(zcEnd).ceilDouble()))
                pts.append(Point(x: cur, z: zcCur))
                if xFirstLower > cur {
                    let xBefore = xFirstLower.nextDown
                    if xBefore > cur { pts.append(Point(x: xBefore, z: zcCur)) }
                    pts.append(Point(x: xFirstLower, z: zcEnd))
                }
                if segEnd > xFirstLower { pts.append(Point(x: segEnd, z: zcEnd)) }
                if segEnd >= xHi { break }
                cur = segEnd.nextUp
                continue
            }
            let zLoB: Double
            let zHiB: Double
            let dz: Double
            if zCur.isZero {
                if s.sign > 0 {
                    (zLoB, zHiB, dz) = (0.0, Double.leastNormalMagnitude, Double.leastNonzeroMagnitude)
                } else {
                    (zLoB, zHiB, dz) = (-Double.leastNormalMagnitude, 0.0, Double.leastNonzeroMagnitude)
                }
            } else if zCur.sign > 0 {
                if zcCur <= Double.leastNormalMagnitude {
                    (zLoB, zHiB, dz) = (0.0, Double.leastNormalMagnitude, Double.leastNonzeroMagnitude)
                } else {
                    (zLoB, zHiB, dz) = posBinade(of: zcCur.nextDown)
                }
            } else {
                if zcCur == 0.0 {
                    (zLoB, zHiB, dz) = (-Double.leastNormalMagnitude, 0.0, Double.leastNonzeroMagnitude)
                } else {
                    let av = abs(zcCur)
                    if av < Double.leastNormalMagnitude {
                        (zLoB, zHiB, dz) = (-Double.leastNormalMagnitude, 0.0, Double.leastNonzeroMagnitude)
                    } else {
                        let pos = posBinade(of: av)
                        (zLoB, zHiB, dz) = (-pos.hi, -pos.lo, pos.step)
                    }
                }
            }
            let zLimit = s.sign > 0 ? zHiB : zLoB
            let xLim = xOf(zLimit)
            if xLim < Rational(double: segEnd) {
                let xCut = xLim.floorDouble()
                if xCut < cur {
                    pts.append(Point(x: cur, z: zcCur))
                    if cur >= xHi { break }
                    cur = cur.nextUp
                    continue
                }
                segEnd = min(segEnd, xCut)
            }
            pts += uniformLowerHullAboveLine(s: s, c: c, x0: cur, x1: segEnd, dx: dx, z0: zLoB, dz: dz)
            if segEnd >= xHi { break }
            cur = segEnd.nextUp
        }
        return pts
    }

    /// Exact Stern-Brocot lower hull on a single uniform `(dx, dz)` binade box in `O(log N)` operations.
    private static func uniformLowerHullAboveLine(
        s: Rational,
        c: Rational,
        x0: Double,
        x1: Double,
        dx: Double,
        z0: Double,
        dz: Double
    ) -> [Point] {
        if x0 == x1 {
            return [Point(x: x0, z: (s * Rational(double: x0) + c).ceilDouble())]
        }
        let fX0 = Rational(double: x0)
        let fZ0 = Rational(double: z0)
        let fDx = Rational(double: dx)
        let fDz = Rational(double: dz)
        let n = ((Rational(double: x1) - fX0) / fDx).floorInteger()
        let alpha = s * fDx / fDz
        let beta = (s * fX0 + c - fZ0) / fDz
        // Precompute common denominator D = lcm(alpha.denominator, beta.denominator) so `ok` and `jMin`
        // perform pure integer arithmetic with zero per-call GCD or Rational allocations.
        let gDen = BigInt.gcd(alpha.denominator, beta.denominator)
        let denom = (alpha.denominator / gDen) * beta.denominator
        let numA = alpha.numerator * (beta.denominator / gDen)
        let numB = beta.numerator * (alpha.denominator / gDen)

        func makePoint(_ i: BigInt, _ j: BigInt) -> Point {
            let x = x0 + Double(i.exactInt64!) * dx
            let z = z0 + Double(j.exactInt64!) * dz
            return Point(x: foldedZero(x), z: foldedZero(z))
        }
        func ok(_ i: BigInt, _ j: BigInt) -> Bool {
            guard i <= n else { return false }
            return j * denom >= numA * i + numB
        }
        func jMin(_ i: BigInt) -> BigInt {
            let num = numA * i + numB
            let (q, r) = BigInt.divMod(num, denom)
            return (!r.isZero && !num.isNegative) ? (q + .one) : q
        }

        var curI = BigInt.zero
        var curJ = jMin(.zero)
        var hull = [makePoint(curI, curJ)]

        while curI < n {
            let d1 = jMin(curI + .one) - curJ
            var li = BigInt.one, lj = d1 - .one
            var ri = BigInt.one, rj = d1
            while true {
                let mi = li + ri
                let mj = lj + rj
                if curI + mi > n { break }
                if ok(curI + mi, curJ + mj) {
                    let maxT = (n - curI - ri) / li
                    let i0 = curI + ri
                    let j0 = curJ + rj
                    let slack = j0 * denom - (numA * i0 + numB)
                    let step = numA * li - lj * denom
                    let t = min(maxT, slack / step)
                    ri = ri + t * li
                    rj = rj + t * lj
                } else {
                    if rj * alpha.denominator <= alpha.numerator * ri { break }
                    let maxT = (n - curI - li) / ri
                    let i0 = curI + li
                    let j0 = curJ + lj
                    let deficit = (numA * i0 + numB) - j0 * denom
                    let step = rj * denom - numA * ri
                    let t = min(maxT, (deficit - .one) / step)
                    li = li + t * ri
                    lj = lj + t * rj
                }
            }
            let maxK = (n - curI) / ri
            let stepK = numA * ri - rj * denom
            let k: BigInt
            if stepK.sign <= 0 {
                k = maxK
            } else {
                let slackK = curJ * denom - (numA * curI + numB)
                k = min(maxK, slackK / stepK)
            }
            curI = curI + k * ri
            curJ = curJ + k * rj
            hull.append(makePoint(curI, curJ))
        }
        return hull
    }

    private static func uniqueSortedPoints(_ points: [Point]) -> [Point] {
        let sorted = points
            .map { Point(x: foldedZero($0.x), z: foldedZero($0.z)) }
            .sorted { ($0.x, $0.z) < ($1.x, $1.z) }
        var out: [Point] = []
        for p in sorted where out.last != p {
            out.append(p)
        }
        return out
    }

    private static func foldedZero(_ value: Double) -> Double {
        value == 0 ? 0 : value
    }
}
