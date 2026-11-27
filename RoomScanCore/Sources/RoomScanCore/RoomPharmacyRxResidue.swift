import Foundation

/// The roundoff-scale residue of Rx counter geometry (VAL-MESH-015, architecture 4.1).
///
/// Inch values convert to meters with roundoff, so a remainder that is zero in inches can come out as a few
/// times 1e-16 m. The measured worst cases were 4.43e-16 m for an exact-imperial conversion, 8.88e-16 m for an
/// exact-fit remainder, and 1.23e-15 m for a random remainder of the expression below. The bound is about 800 times
/// that roundoff and about 750 times smaller than the 0.75 nm side witness. Validation and assembly both read these
/// values, so they accept and emit the same runs. This is not the 1e-9 geometry tolerance.
enum RoomPharmacyRxResidue {
    /// Extents above this many meters are real geometry. Extents at or below it are roundoff and emit nothing.
    static let boundMeters: Double = 1e-12

    static func isPositive(_ extentMeters: Double) -> Bool {
        extentMeters > boundMeters
    }

    /// The remainders beside a straight run's accessible section, measured from each end of the run, in meters.
    static func sideRemainders(
        runLengthMeters: Double,
        sectionStartMeters: Double,
        sectionWidthMeters: Double
    ) -> (left: Double, right: Double) {
        (left: sectionStartMeters, right: runLengthMeters - (sectionStartMeters + sectionWidthMeters))
    }
}
