import Foundation
import XCTest
@testable import RoomScanCore

/// Independent 38-digit decimal arithmetic for the tilted arc witness of the round-4 +5e-9 station.
///
/// The witness joins an irrational arc point to the lower face top, so no stored double chord can carry it. Its
/// 3.302103e-18 m shortfall from the 1.2192 m face chord is also far below one unit in the last place of 1.2192. This
/// helper rebuilds the witness in `Decimal`, from the exact 2^-59 units of the stored scene doubles. It follows the
/// independent script `family_witness.py` and calls no production geometry.
enum RoomClearanceHighPrecisionWitness {
    /// The checked fields of one witness chord. Every value is a decimal with about 38 significant digits.
    struct Witness {
        /// The chord length `|Q - P|`, where `P` is on the column's lower arc and `Q` is on the lower face top.
        let length: Decimal
        /// The face chord minus the witness length. Positive when the witness is shorter than the face chord.
        let shortfall: Decimal
        /// `|P - center| - radius`. Zero for a point on the circle.
        let arcResidual: Decimal
        /// The distance from the center to the nearest point of the closed chord, minus the radius. Nonnegative
        /// when the chord stays outside the column.
        let clearance: Decimal
        /// The witness's crossing with the leg line, minus the leg origin along the chord axis. Zero when the chord
        /// crosses the leg at its origin.
        let crossingOffset: Decimal
        /// The arc endpoint's height minus the upper face bottom. Negative when the arc endpoint lies below that face.
        let arcBelowFace: Decimal
    }

    /// The exact decimal value of a stored double. Every canonical coordinate here is on the 2^-59 grid.
    static func decimal(_ value: Double) throws -> Decimal {
        let units = try XCTUnwrap(RoomClearanceExactOracle.units(value), "\(value) is off the 2^-59 grid")
        return Decimal(Int(units)) / Decimal(Int(1) << 59)
    }

    /// The square root of a positive decimal, by Newton iteration from a double estimate.
    static func squareRoot(_ value: Decimal) -> Decimal {
        guard value > 0 else {
            return 0
        }
        var root = Decimal(NSDecimalNumber(decimal: value).doubleValue.squareRoot())
        for _ in 0..<6 {
            root = (root + value / root) / 2
        }
        return root
    }

    /// The witness whose arc endpoint sits `arcOffset` meters from the column's bottom, on the center line's side
    /// of the column. The chord is then solved to cross the leg line at `legOrigin`.
    ///
    /// - Parameters:
    ///   - centerLine: the column center's station, and the leg's chord-axis coordinate before the offset.
    ///   - legOrigin: the leg origin's station, which the witness chord must cross.
    ///   - centerZ, radius: the column center's height and radius.
    ///   - lowTop, bottom: the lower face top and the upper face bottom, as stored doubles.
    ///   - chordHeight: the leg's height, where the chord crossing is solved.
    static func tiltedArcWitness(
        centerLine: Double,
        legOrigin: Double,
        centerZ: Double,
        radius: Double,
        lowTop: Double,
        bottom: Double,
        chordHeight: Double,
        arcOffset: Decimal
    ) throws -> Witness {
        let column = try decimal(centerLine)
        let center = try decimal(centerZ)
        let r = try decimal(radius)
        let low = try decimal(lowTop)
        let high = try decimal(bottom)
        let height = try decimal(chordHeight)
        let origin = try decimal(legOrigin)
        let a = arcOffset

        let arcX = column + a
        let arcZ = center - squareRoot(r * r - a * a)
        // The crossing fraction along P to Q, at the leg height.
        let fraction = (arcZ - height) / (arcZ - low)
        let lowX = arcX + (origin - arcX) / fraction
        let dx = lowX - arcX
        let dz = arcZ - low
        let length = squareRoot(dx * dx + dz * dz)

        // The nearest point of the chord to the center, clamped to the segment, measured against the radius.
        let ux = lowX - arcX
        let uz = low - arcZ
        var param = ((column - arcX) * ux + (center - arcZ) * uz) / (ux * ux + uz * uz)
        param = min(max(param, 0), 1)
        let nearX = arcX + param * ux
        let nearZ = arcZ + param * uz
        let nearDistance = squareRoot((nearX - column) * (nearX - column) + (nearZ - center) * (nearZ - center))

        let face = high - low
        return Witness(
            length: length,
            shortfall: face - length,
            arcResidual: squareRoot((arcX - column) * (arcX - column) + (arcZ - center) * (arcZ - center)) - r,
            clearance: nearDistance - r,
            crossingOffset: arcX + dx * fraction - origin,
            arcBelowFace: arcZ - high
        )
    }
}
