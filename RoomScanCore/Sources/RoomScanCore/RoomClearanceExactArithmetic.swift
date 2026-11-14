import Foundation

/// Exact sums of finite doubles, used to certify signs in constructive closure-limit topology.
///
/// An expansion is a list of doubles whose exact sum is the value. Its components are nonoverlapping and increase in
/// magnitude, so the sign of the sum is the sign of its largest component. Every operation here is exact. TwoSum and
/// TwoProduct record each rounding error, and grow-expansion folds those errors in without loss. Operands are small
/// (a point coordinate or an edge vector), so an expansion never grows beyond a few dozen components, and no
/// arbitrary-precision dependency is needed.
enum RoomClearanceExactArithmetic {
    typealias Expansion = [Double]

    /// The expansion of one finite double. Zero is the empty expansion.
    static func expansion(_ value: Double) -> Expansion {
        value == 0 ? [] : [value]
    }

    /// Adds one double to a nonoverlapping expansion exactly (Shewchuk's grow-expansion). The result is nonoverlapping,
    /// increasing, and free of zero components.
    static func grow(_ expansion: Expansion, by value: Double) -> Expansion {
        var result: Expansion = []
        result.reserveCapacity(expansion.count + 1)
        var carry = value
        for component in expansion {
            let (sum, error) = RoomClearanceDoubleDouble.twoSum(carry, component)
            if error != 0 {
                result.append(error)
            }
            carry = sum
        }
        if carry != 0 {
            result.append(carry)
        }
        return result
    }

    static func sum(_ lhs: Expansion, _ rhs: Expansion) -> Expansion {
        rhs.reduce(lhs) { grow($0, by: $1) }
    }

    static func negated(_ value: Expansion) -> Expansion {
        value.map { -$0 }
    }

    static func difference(_ lhs: Expansion, _ rhs: Expansion) -> Expansion {
        sum(lhs, negated(rhs))
    }

    /// The exact product. Each pairwise TwoProduct contributes its rounded product and its exact error.
    static func product(_ lhs: Expansion, _ rhs: Expansion) -> Expansion {
        var result: Expansion = []
        for left in lhs {
            for right in rhs {
                let (high, low) = RoomClearanceDoubleDouble.twoProduct(left, right)
                result = grow(grow(result, by: low), by: high)
            }
        }
        return result
    }

    /// The sign of the exact value: -1, 0, or 1.
    static func sign(_ value: Expansion) -> Int {
        guard let largest = value.last else {
            return 0
        }
        return largest > 0 ? 1 : -1
    }

    /// The nearest double to the exact value, summed from the smallest component upward.
    static func rounded(_ value: Expansion) -> Double {
        value.reduce(0, +)
    }
}

/// A point whose coordinates are exact expansions. A stored point is an exact point with single-component coordinates.
/// A point on a polygon edge at a double parameter is exact too, because `start + t * (end - start)` is representable as
/// an expansion, so a sub-ulp witness keeps its true side of every line.
struct RoomClearanceExactPoint {
    typealias Expansion = RoomClearanceExactArithmetic.Expansion

    let x: Expansion
    let z: Expansion

    init(_ point: RoomArchitecturalPlanPoint) {
        x = RoomClearanceExactArithmetic.expansion(point.x)
        z = RoomClearanceExactArithmetic.expansion(point.z)
    }

    init(x: Expansion, z: Expansion) {
        self.x = x
        self.z = z
    }

    /// The exact point `start + (t + shift) * (end - start)` for double parameters `t` and `shift`. It lies exactly on
    /// the segment's line. The parameter is kept as the exact sum `t + shift`, so a shift far below the rounding of `t`
    /// still moves the point.
    static func along(
        _ start: RoomArchitecturalPlanPoint,
        _ end: RoomArchitecturalPlanPoint,
        _ t: Double,
        shift: Double = 0
    ) -> RoomClearanceExactPoint {
        typealias Exact = RoomClearanceExactArithmetic
        let scale = Exact.sum(Exact.expansion(t), Exact.expansion(shift))
        let dx = Exact.difference(Exact.expansion(end.x), Exact.expansion(start.x))
        let dz = Exact.difference(Exact.expansion(end.z), Exact.expansion(start.z))
        return RoomClearanceExactPoint(
            x: Exact.sum(Exact.expansion(start.x), Exact.product(dx, scale)),
            z: Exact.sum(Exact.expansion(start.z), Exact.product(dz, scale))
        )
    }

    /// The exact point `start + offset` for stored `start` and an exact expansion offset, used for circle witnesses.
    static func translated(_ start: RoomArchitecturalPlanPoint, by offset: RoomArchitecturalPlanPoint) -> RoomClearanceExactPoint {
        typealias Exact = RoomClearanceExactArithmetic
        return RoomClearanceExactPoint(
            x: Exact.sum(Exact.expansion(start.x), Exact.expansion(offset.x)),
            z: Exact.sum(Exact.expansion(start.z), Exact.expansion(offset.z))
        )
    }

    /// The exact midpoint of two exact points.
    static func midpoint(_ first: RoomClearanceExactPoint, _ second: RoomClearanceExactPoint) -> RoomClearanceExactPoint {
        typealias Exact = RoomClearanceExactArithmetic
        let x = Exact.sum(first.x, second.x).map { $0 * 0.5 }
        let z = Exact.sum(first.z, second.z).map { $0 * 0.5 }
        return RoomClearanceExactPoint(x: x, z: z)
    }

    /// The nearest plan point, for tolerance-based reporting and room tests.
    var rounded: RoomArchitecturalPlanPoint {
        RoomArchitecturalPlanPoint(
            x: RoomClearanceExactArithmetic.rounded(x),
            z: RoomClearanceExactArithmetic.rounded(z)
        )
    }
}
