import Foundation

/// The plan shape of a pharmacy Rx counter. The main run runs along local X, with the customer
/// side at Z = 0. An L-shaped counter adds a return leg along Z at the far end of the run.
public enum RoomPharmacyRxCounterShape: String, Codable, Sendable, Equatable {
    case straight
    case lShaped
}

/// The separate accessible section of an Rx counter, with its approach and knee-clearance volumes.
///
/// The section lies on the main run from `startMeters` to `startMeters + widthMeters`. Its top is
/// at or below 34 inches and at least 27 inches for knee clearance. The approach volume sits in
/// front of the section and the knee volume sits under it. Storage stays behind the knee volume.
public struct RoomPharmacyAccessibleSection: Codable, Sendable, Equatable {
    /// Distance from the counter's left end to the section's left edge, along the main run.
    public let startMeters: Double
    public let widthMeters: Double
    /// Height of the accessible top above the floor.
    public let heightMeters: Double
    /// Clear floor depth in front of the section, at least 48 inches.
    public let approachDepthMeters: Double
    /// Depth of the knee void under the section, at least 11 inches and no more than the counter depth. A knee as high
    /// as the section and as deep as the counter leaves nothing for the top, so that exact pair is rejected.
    public let kneeClearanceDepthMeters: Double
    /// Height of the knee void above the floor, at least 27 inches and no more than the section height.
    public let kneeClearanceHeightMeters: Double

    public init(
        startMeters: Double,
        widthMeters: Double,
        heightMeters: Double,
        approachDepthMeters: Double,
        kneeClearanceDepthMeters: Double,
        kneeClearanceHeightMeters: Double
    ) {
        self.startMeters = startMeters
        self.widthMeters = widthMeters
        self.heightMeters = heightMeters
        self.approachDepthMeters = approachDepthMeters
        self.kneeClearanceDepthMeters = kneeClearanceDepthMeters
        self.kneeClearanceHeightMeters = kneeClearanceHeightMeters
    }

    private enum CodingKeys: String, CodingKey {
        case startMeters, widthMeters, heightMeters, approachDepthMeters
        case kneeClearanceDepthMeters, kneeClearanceHeightMeters
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            startMeters: try container.decode(Double.self, forKey: .startMeters),
            widthMeters: try container.decode(Double.self, forKey: .widthMeters),
            heightMeters: try container.decode(Double.self, forKey: .heightMeters),
            approachDepthMeters: try container.decode(Double.self, forKey: .approachDepthMeters),
            kneeClearanceDepthMeters: try container.decode(Double.self, forKey: .kneeClearanceDepthMeters),
            kneeClearanceHeightMeters: try container.decode(Double.self, forKey: .kneeClearanceHeightMeters)
        )
    }
}

/// A straight or L-shaped Rx counter. Every instance has a 42-inch transaction level and one
/// accessible section, so no parameter edit can remove the section from a valid counter.
///
/// Validation runs before a placed fixture exists. Each limit is an exact inch value converted
/// to canonical meters.
public struct RoomPharmacyRxCounterVariant: Codable, Sendable, Equatable {
    public let shape: RoomPharmacyRxCounterShape
    /// Length of the main run along X, 48 to 192 inches.
    public let runLengthMeters: Double
    /// Length of the L-shaped return leg along Z, 24 to 96 inches. Nil for a straight counter.
    public let returnLengthMeters: Double?
    /// Counter depth along Z, 18 to 30 inches.
    public let depthMeters: Double
    /// Transaction top height, which must be exactly 42 inches.
    public let transactionLevelMeters: Double
    public let accessibleSection: RoomPharmacyAccessibleSection
    /// Privacy divider top, above the 42-inch transaction level and no higher than 72 inches.
    public let privacyDividerHeightMeters: Double
    /// Under-counter storage depth at the back of the counter. It may not reach the knee volume.
    public let storageDepthMeters: Double

    public init(
        shape: RoomPharmacyRxCounterShape,
        runLengthMeters: Double,
        returnLengthMeters: Double?,
        depthMeters: Double,
        transactionLevelMeters: Double,
        accessibleSection: RoomPharmacyAccessibleSection,
        privacyDividerHeightMeters: Double,
        storageDepthMeters: Double
    ) {
        self.shape = shape
        self.runLengthMeters = runLengthMeters
        self.returnLengthMeters = returnLengthMeters
        self.depthMeters = depthMeters
        self.transactionLevelMeters = transactionLevelMeters
        self.accessibleSection = accessibleSection
        self.privacyDividerHeightMeters = privacyDividerHeightMeters
        self.storageDepthMeters = storageDepthMeters
    }

    private enum CodingKeys: String, CodingKey {
        case shape, runLengthMeters, returnLengthMeters, depthMeters, transactionLevelMeters
        case accessibleSection, privacyDividerHeightMeters, storageDepthMeters
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            shape: try container.decode(RoomPharmacyRxCounterShape.self, forKey: .shape),
            runLengthMeters: try container.decode(Double.self, forKey: .runLengthMeters),
            returnLengthMeters: try container.decodeIfPresent(Double.self, forKey: .returnLengthMeters),
            depthMeters: try container.decode(Double.self, forKey: .depthMeters),
            transactionLevelMeters: try container.decode(Double.self, forKey: .transactionLevelMeters),
            accessibleSection: try container.decode(RoomPharmacyAccessibleSection.self, forKey: .accessibleSection),
            privacyDividerHeightMeters: try container.decode(Double.self, forKey: .privacyDividerHeightMeters),
            storageDepthMeters: try container.decode(Double.self, forKey: .storageDepthMeters)
        )
    }

    /// The catalog default: an 8-foot straight counter with a 36-inch accessible section at the
    /// left end, a 24-inch depth, a 60-inch divider, and 13 inches of under-counter storage.
    public static let catalogDefault = RoomPharmacyRxCounterVariant(
        shape: .straight,
        runLengthMeters: RoomPharmacyConstant.meters(inches: 96),
        returnLengthMeters: nil,
        depthMeters: RoomPharmacyConstant.meters(inches: 24),
        transactionLevelMeters: RoomPharmacyConstant.meters(inches: 42),
        accessibleSection: RoomPharmacyAccessibleSection(
            startMeters: RoomPharmacyConstant.meters(inches: 0),
            widthMeters: RoomPharmacyConstant.meters(inches: 36),
            heightMeters: RoomPharmacyConstant.meters(inches: 34),
            approachDepthMeters: RoomPharmacyConstant.meters(inches: 48),
            kneeClearanceDepthMeters: RoomPharmacyConstant.meters(inches: 11),
            kneeClearanceHeightMeters: RoomPharmacyConstant.meters(inches: 27)
        ),
        privacyDividerHeightMeters: RoomPharmacyConstant.meters(inches: 60),
        storageDepthMeters: RoomPharmacyConstant.meters(inches: 13)
    )
}

/// Enforces the Rx counter contract. Each failure names the rule that a parameter edit broke.
enum RoomPharmacyRxCounterValidation {
    private static let tolerance = RoomPharmacyConstant.geometryToleranceMeters

    static func validate(_ counter: RoomPharmacyRxCounterVariant) throws {
        let base = "variant"
        let section = counter.accessibleSection
        let sectionBase = "\(base).accessibleSection"

        // Every number must be finite before any comparison.
        try RoomArchitecturalSceneValidation.requireBounded(counter.runLengthMeters, "\(base).runLengthMeters")
        try RoomArchitecturalSceneValidation.requireBounded(counter.depthMeters, "\(base).depthMeters")
        try RoomArchitecturalSceneValidation.requireBounded(counter.transactionLevelMeters, "\(base).transactionLevelMeters")
        try RoomArchitecturalSceneValidation.requireBounded(counter.privacyDividerHeightMeters, "\(base).privacyDividerHeightMeters")
        try RoomArchitecturalSceneValidation.requireBounded(counter.storageDepthMeters, "\(base).storageDepthMeters")
        try RoomArchitecturalSceneValidation.requireBounded(section.startMeters, "\(sectionBase).startMeters")
        try RoomArchitecturalSceneValidation.requireBounded(section.widthMeters, "\(sectionBase).widthMeters")
        try RoomArchitecturalSceneValidation.requireBounded(section.heightMeters, "\(sectionBase).heightMeters")
        try RoomArchitecturalSceneValidation.requireBounded(section.approachDepthMeters, "\(sectionBase).approachDepthMeters")
        try RoomArchitecturalSceneValidation.requireBounded(
            section.kneeClearanceDepthMeters,
            "\(sectionBase).kneeClearanceDepthMeters"
        )
        try RoomArchitecturalSceneValidation.requireBounded(
            section.kneeClearanceHeightMeters,
            "\(sectionBase).kneeClearanceHeightMeters"
        )

        try requireRange(counter.runLengthMeters, inches: 48...192, path: "\(base).runLengthMeters", reason: .outOfRange)
        try requireRange(counter.depthMeters, inches: 18...30, path: "\(base).depthMeters", reason: .outOfRange)

        switch counter.shape {
        case .straight:
            guard counter.returnLengthMeters == nil else {
                throw RoomArchitecturalSceneError.invalid(path: "\(base).returnLengthMeters", reason: .unsupportedVariant)
            }
        case .lShaped:
            guard let returnLength = counter.returnLengthMeters else {
                throw RoomArchitecturalSceneError.invalid(path: "\(base).returnLengthMeters", reason: .unsupportedVariant)
            }
            try requireRange(returnLength, inches: 24...96, path: "\(base).returnLengthMeters", reason: .outOfRange)
        }

        // The transaction level is a fixed 42-inch plane, never a free parameter.
        guard counter.transactionLevelMeters == RoomPharmacyConstant.meters(inches: 42) else {
            throw RoomArchitecturalSceneError.invalid(path: "\(base).transactionLevelMeters", reason: .transactionLevelInvalid)
        }

        try validateAccessibleSection(section, counter: counter, base: sectionBase)

        // The divider must sit strictly above the transaction level, and no higher than 72 inches.
        guard counter.privacyDividerHeightMeters > counter.transactionLevelMeters,
              counter.privacyDividerHeightMeters <= RoomPharmacyConstant.meters(inches: 72)
        else {
            throw RoomArchitecturalSceneError.invalid(path: "\(base).privacyDividerHeightMeters", reason: .outOfRange)
        }

        // Storage is positive and stays behind the knee volume.
        try RoomArchitecturalSceneValidation.requirePositive(counter.storageDepthMeters, "\(base).storageDepthMeters")
        let kneeFreeDepth = counter.depthMeters - section.kneeClearanceDepthMeters
        guard counter.storageDepthMeters <= kneeFreeDepth + tolerance else {
            throw RoomArchitecturalSceneError.invalid(path: "\(base).storageDepthMeters", reason: .kneeClearanceObstructed)
        }
    }

    private static func validateAccessibleSection(
        _ section: RoomPharmacyAccessibleSection,
        counter: RoomPharmacyRxCounterVariant,
        base: String
    ) throws {
        try RoomArchitecturalSceneValidation.requirePositive(section.widthMeters, "\(base).widthMeters")
        try RoomArchitecturalSceneValidation.requirePositive(section.heightMeters, "\(base).heightMeters")
        guard section.widthMeters >= RoomPharmacyConstant.meters(inches: 36) else {
            throw RoomArchitecturalSceneError.invalid(path: "\(base).widthMeters", reason: .accessibleSectionInvalid)
        }
        guard section.heightMeters >= RoomPharmacyConstant.meters(inches: 27),
              section.heightMeters <= RoomPharmacyConstant.meters(inches: 34)
        else {
            throw RoomArchitecturalSceneError.invalid(path: "\(base).heightMeters", reason: .accessibleSectionInvalid)
        }

        // Approach and knee-clearance volumes have exact minimums and must fit under the section.
        guard section.approachDepthMeters >= RoomPharmacyConstant.meters(inches: 48) else {
            throw RoomArchitecturalSceneError.invalid(path: "\(base).approachDepthMeters", reason: .accessibleSectionInvalid)
        }
        guard section.kneeClearanceDepthMeters >= RoomPharmacyConstant.meters(inches: 11),
              section.kneeClearanceDepthMeters <= counter.depthMeters
        else {
            throw RoomArchitecturalSceneError.invalid(path: "\(base).kneeClearanceDepthMeters", reason: .accessibleSectionInvalid)
        }
        guard section.kneeClearanceHeightMeters >= RoomPharmacyConstant.meters(inches: 27),
              section.kneeClearanceHeightMeters <= section.heightMeters
        else {
            throw RoomArchitecturalSceneError.invalid(path: "\(base).kneeClearanceHeightMeters", reason: .accessibleSectionInvalid)
        }

        // A knee as high as the section and as deep as the counter leaves no body or top behind it. Only that exact
        // pair is infeasible. Both operands are authored values, so the comparisons take no tolerance band.
        let kneeIsFullHeight = section.kneeClearanceHeightMeters == section.heightMeters
        let kneeIsFullDepth = section.kneeClearanceDepthMeters == counter.depthMeters
        guard !(kneeIsFullHeight && kneeIsFullDepth) else {
            throw RoomArchitecturalSceneError.invalid(path: "\(base).kneeClearanceDepthMeters", reason: .accessibleSectionInvalid)
        }

        // The section must lie on the main run.
        let end = section.startMeters + section.widthMeters
        guard section.startMeters >= 0, end <= counter.runLengthMeters + tolerance else {
            throw RoomArchitecturalSceneError.invalid(path: "\(base).startMeters", reason: .accessibleSectionOutside)
        }

        switch counter.shape {
        case .straight:
            // A straight counter needs a transaction top beside the section. The left run comes from the authored start,
            // and the right run from the calculated remainder. Assembly applies the same two tests, so an accepted counter
            // always has a run.
            let rightRemainder = RoomPharmacyRxResidue.rightRemainder(
                runLengthMeters: counter.runLengthMeters,
                sectionStartMeters: section.startMeters,
                sectionWidthMeters: section.widthMeters
            )
            let hasLeftRun = section.startMeters > 0
            guard hasLeftRun || RoomPharmacyRxResidue.isPositive(rightRemainder) else {
                throw RoomArchitecturalSceneError.invalid(path: "\(base).widthMeters", reason: .transactionLevelInvalid)
            }
            // Exact representability exception (VAL-CORE-018): when the sole stored left run width is exactly zero and
            // the calculated right remainder is also exactly zero, reject typed before mesh generation so no partial
            // transaction, storage, or privacy parts are emitted.
            let half = counter.runLengthMeters / 2
            let storedLeftRunWidth = (section.startMeters - half) - (-half)
            if hasLeftRun, rightRemainder == 0, storedLeftRunWidth == 0 {
                throw RoomArchitecturalSceneError.invalid(
                    path: "\(base).startMeters",
                    reason: .transactionRunUnrepresentable
                )
            }
        case .lShaped:
            // The return leg occupies the last `depth` of the run, so the section must end before it.
            let returnFootprintStart = counter.runLengthMeters - counter.depthMeters
            guard end <= returnFootprintStart + tolerance else {
                throw RoomArchitecturalSceneError.invalid(path: "\(base).startMeters", reason: .accessibleSectionOverlap)
            }
        }
    }

    private static func requireRange(
        _ meters: Double,
        inches: ClosedRange<Double>,
        path: String,
        reason: RoomArchitecturalValidationReason
    ) throws {
        let lower = RoomPharmacyConstant.meters(inches: inches.lowerBound)
        let upper = RoomPharmacyConstant.meters(inches: inches.upperBound)
        guard meters >= lower, meters <= upper else {
            throw RoomArchitecturalSceneError.invalid(path: path, reason: reason)
        }
    }
}
