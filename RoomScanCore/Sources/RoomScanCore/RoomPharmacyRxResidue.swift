import Foundation

/// The roundoff-scale residue of Rx counter geometry (VAL-MESH-015, architecture 4.1).
///
/// Only a calculated remainder can be roundoff. Inch values convert to meters with roundoff, so a right remainder that is
/// zero in inches can come out as a few times 1e-16 m. The measured worst cases were 4.43e-16 m for an exact-imperial
/// conversion, 8.88e-16 m for an exact-fit remainder, and 1.23e-15 m for a random remainder of the expression below. The
/// bound is about 800 times that roundoff and about 750 times smaller than the 0.75 nm side witness. Validation and
/// assembly both read these tests, so they accept and emit the same runs. This is not the 1e-9 geometry tolerance.
///
/// Authored values do not use the bound. A positive section start is a real left run, and a positive storage depth is a
/// real bin. Each emits at its exact coordinates unless rounding leaves it no extent.
enum RoomPharmacyRxResidue {
    /// Calculated extents above this many meters are real geometry. Calculated extents at or below it are roundoff.
    static let boundMeters: Double = 1e-12

    static func isPositive(_ calculatedExtentMeters: Double) -> Bool {
        calculatedExtentMeters > boundMeters
    }

    /// The calculated right remainder beside a straight run's accessible section, in meters: the run length less the
    /// section's far edge. The left remainder is the authored start and is not calculated.
    static func rightRemainder(
        runLengthMeters: Double,
        sectionStartMeters: Double,
        sectionWidthMeters: Double
    ) -> Double {
        runLengthMeters - (sectionStartMeters + sectionWidthMeters)
    }

    /// True when a positive authored start emits a left run. The run spans from the counter's left end to the section
    /// start, so the start must move that near end in the computed coordinates. A start too small to do so emits nothing.
    static func leftRunIsEmitted(runLengthMeters: Double, sectionStartMeters: Double) -> Bool {
        let half = runLengthMeters / 2
        return sectionStartMeters > 0 && sectionStartMeters - half > -half
    }
}
