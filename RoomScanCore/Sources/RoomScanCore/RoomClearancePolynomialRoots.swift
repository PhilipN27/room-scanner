import Foundation

/// A double-double value `high + low`, about 106 significant bits, for polynomial coefficients whose
/// terms cancel in double precision. `high` is the rounded value, and `low` is its rounding error.
struct RoomClearanceDoubleDouble: Equatable {
    let high: Double
    let low: Double

    init(_ value: Double) {
        high = value
        low = 0
    }

    private init(high: Double, low: Double) {
        self.high = high
        self.low = low
    }

    static func + (lhs: Self, rhs: Self) -> Self {
        let (s1, s2) = twoSum(lhs.high, rhs.high)
        let (t1, t2) = twoSum(lhs.low, rhs.low)
        let (u1, u2) = quickTwoSum(s1, s2 + t1)
        let (v1, v2) = quickTwoSum(u1, u2 + t2)
        return Self(high: v1, low: v2)
    }

    static prefix func - (value: Self) -> Self {
        Self(high: -value.high, low: -value.low)
    }

    static func - (lhs: Self, rhs: Self) -> Self {
        lhs + (-rhs)
    }

    static func * (lhs: Self, rhs: Self) -> Self {
        let (p1, p2) = twoProduct(lhs.high, rhs.high)
        let (q1, q2) = quickTwoSum(p1, p2 + lhs.high * rhs.low + lhs.low * rhs.high)
        return Self(high: q1, low: q2)
    }

    /// The sign of the value. Normalization keeps `high` at the sign of the whole value.
    var isZero: Bool {
        high == 0
    }

    var isNegative: Bool {
        high < 0
    }

    /// The value rounded to double precision.
    var doubleValue: Double {
        high + low
    }

    /// True when `a + b` is exactly representable, so the rounded sum is the exact sum. Knuth's TwoSum gives a zero
    /// error exactly in that case. A difference is `isExactSum(later, -earlier)`.
    static func isExactSum(_ a: Double, _ b: Double) -> Bool {
        twoSum(a, b).1 == 0
    }

    /// The one or two adjacent doubles that enclose the exact sum `a + b`. TwoSum gives the rounded sum and its exact
    /// error, and the sign of the error says on which side of the rounded sum the exact value lies. Rounding moves the
    /// exact sum by at most half a unit in the last place, so the enclosure is at most one unit wide.
    static func sumEnclosure(_ a: Double, _ b: Double) -> (lower: Double, upper: Double) {
        let (sum, error) = twoSum(a, b)
        if error == 0 {
            return (sum, sum)
        }
        return error < 0 ? (sum.nextDown, sum) : (sum, sum.nextUp)
    }

    /// Knuth's TwoSum: the rounded sum and its exact rounding error, so `a + b` equals the pair exactly.
    static func twoSum(_ a: Double, _ b: Double) -> (Double, Double) {
        let s = a + b
        let bb = s - a
        let error = (a - (s - bb)) + (b - bb)
        return (s, error)
    }

    private static func quickTwoSum(_ a: Double, _ b: Double) -> (Double, Double) {
        let s = a + b
        return (s, b - (s - a))
    }

    /// The exact product as a sum of two doubles, using a fused multiply-add for the error term.
    static func twoProduct(_ a: Double, _ b: Double) -> (Double, Double) {
        let p = a * b
        let error = (-p).addingProduct(a, b)
        return (p, error)
    }
}

/// Polynomials with ascending double-double coefficients, and deterministic real root isolation.
///
/// Root isolation is exact in its sign decisions: each sign is taken from the double-double value, so a
/// root is isolated by sign changes between the knots of its derivative. A monotone piece holds at most one
/// root, and each root is refined by bisection on doubles. A root of even multiplicity is not a sign change,
/// so `candidateRoots` also returns the real roots of every derivative. Each real root of a polynomial is
/// then a root of some derivative that changes sign, so no real root is omitted.
enum RoomClearancePolynomialRoots {
    typealias Number = RoomClearanceDoubleDouble
    typealias Polynomial = [Number]

    /// Every real root in the closed interval `lower...upper`, sorted and without duplicates, together with
    /// the real roots of each derivative in that interval. Extra points only add candidate parameters, and
    /// every candidate is rebuilt from the original geometry, so a superset never moves a minimum.
    static func candidateRoots(_ coefficients: Polynomial, in lower: Double = 0, _ upper: Double = 1) -> [Double] {
        let polynomial = trimmed(coefficients)
        guard polynomial.count > 1 else {
            return []
        }
        let critical = candidateRoots(derivative(polynomial), in: lower, upper)
        let knots = [lower] + critical.filter { $0 > lower && $0 < upper } + [upper]
        var found = critical
        for (low, high) in zip(knots, knots.dropFirst()) where low < high {
            let lowValue = evaluate(polynomial, low)
            if lowValue.isZero {
                found.append(low)
            } else if lowValue.isNegative != evaluate(polynomial, high).isNegative, !evaluate(polynomial, high).isZero {
                found.append(bisect(polynomial, low: low, high: high))
            }
        }
        if evaluate(polynomial, upper).isZero {
            found.append(upper)
        }
        return Array(Set(found)).sorted()
    }

    /// The reversed polynomial, whose roots in `-1...1` are the reciprocals of the roots of the original.
    static func reversed(_ coefficients: Polynomial) -> Polynomial {
        Array(coefficients.reversed())
    }

    static func multiply(_ p: Polynomial, _ q: Polynomial) -> Polynomial {
        guard !p.isEmpty, !q.isEmpty else {
            return []
        }
        var result = Array(repeating: Number(0), count: p.count + q.count - 1)
        for (i, a) in p.enumerated() {
            for (j, b) in q.enumerated() {
                result[i + j] = result[i + j] + a * b
            }
        }
        return result
    }

    static func add(_ p: Polynomial, _ q: Polynomial) -> Polynomial {
        var result = Array(repeating: Number(0), count: max(p.count, q.count))
        for (i, a) in p.enumerated() {
            result[i] = result[i] + a
        }
        for (i, b) in q.enumerated() {
            result[i] = result[i] + b
        }
        return result
    }

    static func scale(_ p: Polynomial, _ factor: Number) -> Polynomial {
        p.map { $0 * factor }
    }

    static func trimmed(_ coefficients: Polynomial) -> Polynomial {
        var result = coefficients
        while result.count > 1, result.last?.isZero == true {
            result.removeLast()
        }
        return result
    }

    private static func derivative(_ polynomial: Polynomial) -> Polynomial {
        guard polynomial.count > 1 else {
            return [Number(0)]
        }
        return (1..<polynomial.count).map { Number(Double($0)) * polynomial[$0] }
    }

    /// Horner evaluation in double-double arithmetic.
    static func evaluate(_ polynomial: Polynomial, _ x: Double) -> Number {
        let point = Number(x)
        return polynomial.reversed().reduce(Number(0)) { $0 * point + $1 }
    }

    /// Bisection on a bracket with a sign change. It stops when the midpoint equals an endpoint, so the
    /// result is the adjacent double pair that brackets the root.
    private static func bisect(_ polynomial: Polynomial, low: Double, high: Double) -> Double {
        var a = low
        var b = high
        let aNegative = evaluate(polynomial, a).isNegative
        for _ in 0..<4096 {
            let mid = a + (b - a) / 2
            if mid <= a || mid >= b {
                break
            }
            let value = evaluate(polynomial, mid)
            if value.isZero {
                return mid
            }
            if value.isNegative == aNegative {
                a = mid
            } else {
                b = mid
            }
        }
        return a + (b - a) / 2
    }
}
