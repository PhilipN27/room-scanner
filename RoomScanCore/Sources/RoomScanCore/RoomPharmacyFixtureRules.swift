import Foundation

/// Exact canonical lengths for catalog constants and validation thresholds.
enum RoomPharmacyConstant {
    /// Canonical meters for an inch constant. Catalog constants are finite and in range by
    /// construction, so a conversion failure is a programming error.
    static func meters(inches: Double) -> Double {
        guard let meters = try? RoomArchitecturalUnits.meters(fromInches: inches) else {
            preconditionFailure("Catalog length \(inches) inches is outside the canonical range")
        }
        return meters
    }

    /// Tolerance for sums and differences of canonical meters, such as `start + width <= run`.
    /// One nanometer is far below any inch-scale value, so it only absorbs binary rounding.
    static let geometryToleranceMeters: Double = 1e-9
}

/// The allowed values for one dimension, in exact inches. Each allowed value is converted to
/// canonical meters before a variant is compared with it.
struct RoomPharmacyDimension: Sendable, Equatable {
    enum Rule: Sendable, Equatable {
        /// Only these exact values are supported; anything else fails rather than snapping.
        case exact([Double])
        /// Any value within these inclusive bounds is supported.
        case within(ClosedRange<Double>)
    }

    let rule: Rule
    /// The catalog default, which must satisfy `rule`.
    let defaultInches: Double

    static func exact(_ inches: [Double], default defaultInches: Double) -> RoomPharmacyDimension {
        RoomPharmacyDimension(rule: .exact(inches), defaultInches: defaultInches)
    }

    static func within(_ inches: ClosedRange<Double>, default defaultInches: Double) -> RoomPharmacyDimension {
        RoomPharmacyDimension(rule: .within(inches), defaultInches: defaultInches)
    }
}

/// One declared option. Every family lists all of its option keys, and a variant must supply
/// exactly those keys with values of the declared kind.
struct RoomPharmacyOptionSpec: Sendable, Equatable {
    enum Kind: Sendable, Equatable {
        case choice([String])
        case flag
        case count(ClosedRange<Int>)
    }

    let key: String
    let kind: Kind
    let defaultValue: RoomPharmacyOptionValue

    static func choice(_ key: String, _ values: [String], default value: String) -> RoomPharmacyOptionSpec {
        RoomPharmacyOptionSpec(key: key, kind: .choice(values), defaultValue: .choice(value))
    }

    static func flag(_ key: String, default value: Bool) -> RoomPharmacyOptionSpec {
        RoomPharmacyOptionSpec(key: key, kind: .flag, defaultValue: .flag(value))
    }

    static func count(_ key: String, _ range: ClosedRange<Int>, default value: Int) -> RoomPharmacyOptionSpec {
        RoomPharmacyOptionSpec(key: key, kind: .count(range), defaultValue: .count(value))
    }

    /// True when `value` has this option's kind and an allowed value.
    func accepts(_ value: RoomPharmacyOptionValue) -> Bool {
        switch (kind, value) {
        case let (.choice(allowed), .choice(actual)): return allowed.contains(actual)
        case (.flag, .flag): return true
        case let (.count(range), .count(actual)): return range.contains(actual)
        default: return false
        }
    }
}

/// The complete parameter contract for a standard (non-Rx-counter) family.
struct RoomPharmacyStandardRules: Sendable, Equatable {
    let width: RoomPharmacyDimension
    let depth: RoomPharmacyDimension
    let height: RoomPharmacyDimension
    let options: [RoomPharmacyOptionSpec]
}

/// Validation for placed fixtures. Every check runs before a placed fixture exists, so an
/// unsupported value never commits and is never clamped to a neighboring variant.
enum RoomPharmacyFixtureValidation {
    static func validate(
        fixtureID: RoomPharmacyFixtureID,
        placement: RoomPlacedFixturePlacement,
        variant: RoomPharmacyFixtureVariant,
        materialAssignments: [RoomPharmacyMaterialAssignment],
        allowedMissingMaterialSlots: Set<RoomPharmacyMaterialSlot> = []
    ) throws {
        try validatePlacement(placement)
        try validateMaterialSlots(
            fixtureID: fixtureID,
            materialAssignments: materialAssignments,
            allowedMissingMaterialSlots: allowedMissingMaterialSlots
        )

        switch variant {
        case let .standard(standard):
            guard fixtureID != .rxCounter,
                  let rules = RoomPharmacyFixtureCatalog.entry(for: fixtureID).standardRules
            else {
                throw RoomArchitecturalSceneError.invalid(path: "variant", reason: .unsupportedVariant)
            }
            try validateStandard(standard, fixtureID: fixtureID, rules: rules)
        case let .rxCounter(counter):
            guard fixtureID == .rxCounter else {
                throw RoomArchitecturalSceneError.invalid(path: "variant", reason: .unsupportedVariant)
            }
            try RoomPharmacyRxCounterValidation.validate(counter)
        }
    }

    // MARK: - Placement and material slots

    private static func validatePlacement(_ placement: RoomPlacedFixturePlacement) throws {
        try RoomArchitecturalSceneValidation.requireBounded(placement.center.x, "placement.center.x")
        try RoomArchitecturalSceneValidation.requireBounded(placement.center.z, "placement.center.z")
        try RoomArchitecturalSceneValidation.requireNonNegative(placement.elevationMeters, "placement.elevationMeters")
        try RoomArchitecturalSceneValidation.requireFinite(placement.rotationRadians, "placement.rotationRadians")
        guard abs(placement.rotationRadians) <= 2 * Double.pi else {
            throw RoomArchitecturalSceneError.invalid(path: "placement.rotationRadians", reason: .outOfRange)
        }
    }

    /// Slots a literal historical document may omit. New values always use the complete current table.
    static func historicalMissingMaterialSlots(for fixtureID: RoomPharmacyFixtureID) -> Set<RoomPharmacyMaterialSlot> {
        switch fixtureID {
        case .gondolaEndcap: return [.backer, .productProxy]
        case .rxRefrigerator: return [.ledGlow]
        case .rxCompounding: return [.taskLight]
        default: return []
        }
    }

    private static func validateMaterialSlots(
        fixtureID: RoomPharmacyFixtureID,
        materialAssignments: [RoomPharmacyMaterialAssignment],
        allowedMissingMaterialSlots: Set<RoomPharmacyMaterialSlot>
    ) throws {
        let expected = Set(RoomPharmacyFixtureCatalog.entry(for: fixtureID).materialSlots)
        let actual = materialAssignments.map(\.slot)
        let unique = Set(actual)
        let missing = expected.subtracting(unique)
        // Explicit duplicates, foreign slots, and partial versions of a historical package always fail. Slots added
        // together, such as the two endcap slots, form one all-or-none compatibility omission.
        guard actual.count == unique.count,
              unique.isSubset(of: expected),
              missing.isEmpty || missing == allowedMissingMaterialSlots
        else {
            throw RoomArchitecturalSceneError.invalid(path: "materialAssignments", reason: .materialSlotMismatch)
        }
    }

    // MARK: - Standard families

    private static func validateStandard(
        _ variant: RoomPharmacyStandardVariant,
        fixtureID: RoomPharmacyFixtureID,
        rules: RoomPharmacyStandardRules
    ) throws {
        try validateDimension(variant.widthMeters, rules.width, path: "variant.widthMeters")
        try validateDimension(variant.depthMeters, rules.depth, path: "variant.depthMeters")
        try validateDimension(variant.heightMeters, rules.height, path: "variant.heightMeters")
        try validateOptions(variant.options, specs: rules.options)
        try validateCombinations(fixtureID: fixtureID, variant: variant)
    }

    private static func validateDimension(
        _ meters: Double,
        _ dimension: RoomPharmacyDimension,
        path: String
    ) throws {
        try RoomArchitecturalSceneValidation.requirePositive(meters, path)
        switch dimension.rule {
        case let .exact(inches):
            let allowed = inches.map { RoomPharmacyConstant.meters(inches: $0) }
            guard allowed.contains(meters) else {
                throw RoomArchitecturalSceneError.invalid(path: path, reason: .unsupportedVariant)
            }
        case let .within(range):
            let lower = RoomPharmacyConstant.meters(inches: range.lowerBound)
            let upper = RoomPharmacyConstant.meters(inches: range.upperBound)
            guard meters >= lower, meters <= upper else {
                throw RoomArchitecturalSceneError.invalid(path: path, reason: .outOfRange)
            }
        }
    }

    private static func validateOptions(
        _ options: [String: RoomPharmacyOptionValue],
        specs: [RoomPharmacyOptionSpec]
    ) throws {
        let declared = Set(specs.map(\.key))
        for key in options.keys.sorted() where !declared.contains(key) {
            throw RoomArchitecturalSceneError.invalid(path: "variant.options.\(key)", reason: .unsupportedOption)
        }
        for spec in specs {
            let path = "variant.options.\(spec.key)"
            guard let value = options[spec.key] else {
                throw RoomArchitecturalSceneError.invalid(path: path, reason: .missingOption)
            }
            guard spec.accepts(value) else {
                throw RoomArchitecturalSceneError.invalid(path: path, reason: .optionValueInvalid)
            }
        }
    }

    /// Cross-parameter rules. Each one rejects a combination that the family cannot physically build.
    private static func validateCombinations(
        fixtureID: RoomPharmacyFixtureID,
        variant: RoomPharmacyStandardVariant
    ) throws {
        let options = variant.options
        func count(_ key: String) -> Int? {
            if case let .count(value)? = options[key] { return value }
            return nil
        }
        func choice(_ key: String) -> String? {
            if case let .choice(value)? = options[key] { return value }
            return nil
        }
        func require(_ satisfied: Bool) throws {
            guard satisfied else {
                throw RoomArchitecturalSceneError.invalid(path: "variant", reason: .unsupportedCombination)
            }
        }
        let inches = { (value: Double) in RoomPharmacyConstant.meters(inches: value) }

        switch fixtureID {
        case .waitingSeating:
            // Tandem seats need 24 inches of clear width per seat.
            try require(variant.widthMeters >= inches(24 * Double(count("seatCount") ?? 0)))
        case .waitingCooler:
            // Two glass doors need a 30-inch cabinet.
            try require(count("doorCount") != 2 || variant.widthMeters >= inches(30))
        case .rxConsultation:
            // A full-height enclosure is a room-height partition, at least 84 inches.
            try require(choice("enclosure") != "full-height" || variant.heightMeters >= inches(84))
            // Seating pairs run lengthwise along the depth, so the booth must be deep enough for each pair.
            try require(variant.depthMeters >= inches(RoomPharmacyWaitingAssemblies.minimumConsultationDepthInches(pairs: count("seatCount") ?? 1)))
        case .rxSafe:
            try require(count("doorCount") != 2 || variant.widthMeters >= inches(30))
            // Under-counter safes sit at or below 34 inches; floor safes stand at least 48 inches.
            try require(choice("mounting") != "under-counter" || variant.heightMeters <= inches(34))
            try require(choice("mounting") != "floor" || variant.heightMeters >= inches(48))
        default:
            break
        }
    }
}
