import Foundation

/// Schema identity and approved planning language for `RoomArchitecturalScene`.
public enum RoomArchitecturalSceneSchema {
    /// The only schema version this build reads or writes.
    public static let version = "roomscan-arch-scene-v1"

    /// Planning-only language that every encoded scene and every clearance result carries exactly.
    public static let planningDisclaimer =
        "Planning assistance only. Dimensioned plans, fixture schedules, and ADA/pharmacy overlays assist space planning and contractor coordination. They do not constitute final construction documents, structural engineering, MEP, life-safety, or State Board of Pharmacy approval, which require licensed sign-off where mandated."
}

/// Finite bounds that keep untrusted documents from exhausting validation work or memory.
public enum RoomArchitecturalSceneLimits {
    public static let maximumIdentifierLength = 128
    public static let maximumDisplayNameLength = 120
    public static let maximumNoteLength = 500
    public static let maximumCollectionCount = 4_096
    public static let maximumPolygonCorners = 1_024
    public static let maximumHolesPerFootprint = 256
}

/// Failures that name the exact location and rule that rejected a scene or document.
/// Every failure is explicit; no invalid input is clamped, repaired, or partially committed.
public enum RoomArchitecturalSceneError: Error, Sendable, Equatable {
    /// A value at `path` failed a validation rule.
    case invalid(path: String, reason: RoomArchitecturalValidationReason)
    /// The identifier is used by more than one element, hole, or the scene itself.
    case duplicateIdentifier(identifier: String)
    /// A reference names no element.
    case danglingReference(path: String, identifier: String)
    /// A reference names an element of the wrong family.
    case wrongReferenceKind(path: String, identifier: String)
    /// A canonical collection is not in identifier order.
    case unsortedCollection(path: String)
    /// A collection exceeds `RoomArchitecturalSceneLimits`.
    case limitExceeded(path: String)
    /// The document names no supported schema version. `found` is nil when the member is absent.
    case unsupportedSchemaVersion(found: String?)
    /// A discriminated union names a type outside the closed schema, such as a vendor UI type.
    case unsupportedDiscriminator(path: String)
    /// The document has a member the closed schema does not define.
    case noncanonicalEncoding
    /// The document is not well-formed JSON for this schema.
    case malformedDocument(reason: String)
    /// The identifier does not match the stable identifier grammar.
    case invalidIdentifier
}

/// The rule that rejected a value.
public enum RoomArchitecturalValidationReason: Sendable, Equatable {
    case nonFiniteValue
    case outOfRange
    case nonPositiveValue
    case negativeValue
    case textInvalid
    case disclaimerMismatch
    case unsupportedCoordinateSystem
    case zeroLengthWall
    case selfIntersectingWall
    case coveBaseInvalid
    case openingOutsideHost
    case openingSillInvalid
    case openingHeadInvalid
    case doorSillNotAtFloor
    case doorSwingInvalid
    case frameNotAllowed
    case storefrontMullionInvalid
    case transomOutOfRange
    case openingOverlapsOpening
    case polygonTooFewCorners
    case polygonDuplicateVertex
    case polygonDegenerate
    case polygonSelfIntersecting
    case holeOutsideContour
    case holesOverlap
    case invertedElevation
    case ceilingPitchMismatch
    case coincidentFloorNodes
    case openingStraddlesSplit
    case coincidentCalibrationPoints
    case unsafeResourcePath
    case missingResourceReference
    case resourceKindMismatch
    case invalidDigest
    case unsupportedVariant
    case optionValueInvalid
    case missingOption
    case unsupportedOption
    case unsupportedCombination
    case materialSlotMismatch
    case transactionLevelInvalid
    case transactionRunUnrepresentable
    case accessibleSectionInvalid
    case accessibleSectionOutside
    case accessibleSectionOverlap
    case kneeClearanceObstructed
    case offGridPlacement
    case ceilingPlaneMismatch
    case lightOutsideCeiling
    case pendantBelowFloor
}

/// A stable element identifier. Identifiers are ASCII, 1 to 128 characters, start with a letter
/// or digit, and then use letters, digits, `.`, `_`, or `-`.
public struct RoomArchitecturalIdentifier: Codable, Hashable, Comparable, Sendable {
    public let rawValue: String

    public init(validating rawValue: String) throws {
        guard Self.isStable(rawValue) else {
            throw RoomArchitecturalSceneError.invalidIdentifier
        }
        self.rawValue = rawValue
    }

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        try self.init(validating: value)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public static func < (lhs: RoomArchitecturalIdentifier, rhs: RoomArchitecturalIdentifier) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    private static func isStable(_ value: String) -> Bool {
        let scalars = value.unicodeScalars
        guard (1...RoomArchitecturalSceneLimits.maximumIdentifierLength).contains(scalars.count),
              let first = scalars.first,
              isASCIIAlphanumeric(first.value)
        else {
            return false
        }
        return scalars.allSatisfy { scalar in
            isASCIIAlphanumeric(scalar.value) || scalar == "." || scalar == "_" || scalar == "-"
        }
    }

    private static func isASCIIAlphanumeric(_ value: UInt32) -> Bool {
        (0x30...0x39).contains(value) || (0x41...0x5A).contains(value) || (0x61...0x7A).contains(value)
    }
}

/// Right-handed, Y-up coordinates measured in meters. This is the only coordinate system in v1.
public enum RoomArchitecturalCoordinateSystem: Codable, Sendable, Equatable {
    case yUpRightHandedMeters

    private enum CodingKeys: String, CodingKey {
        case handedness, lengthUnit, upAxis
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let handedness = try container.decode(String.self, forKey: .handedness)
        let lengthUnit = try container.decode(String.self, forKey: .lengthUnit)
        let upAxis = try container.decode(String.self, forKey: .upAxis)
        guard handedness == "right", lengthUnit == "meter", upAxis == "y" else {
            throw RoomArchitecturalSceneError.invalid(path: "coordinateSystem", reason: .unsupportedCoordinateSystem)
        }
        self = .yUpRightHandedMeters
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode("right", forKey: .handedness)
        try container.encode("meter", forKey: .lengthUnit)
        try container.encode("y", forKey: .upAxis)
    }
}

/// How a planning scene was authored.
public enum RoomArchitecturalAuthoringSource: String, Codable, Sendable, Equatable {
    case dimensions
}

/// Planning-only metadata. The disclaimer is fixed text that decoding must match exactly.
public struct RoomArchitecturalPlanningMetadata: Codable, Sendable, Equatable {
    public let authoringSource: RoomArchitecturalAuthoringSource
    public let disclaimer: String
    /// Optional single-line note, validated by `RoomArchitecturalScene`.
    public let note: String?

    public init(authoringSource: RoomArchitecturalAuthoringSource, note: String?) {
        self.authoringSource = authoringSource
        self.disclaimer = RoomArchitecturalSceneSchema.planningDisclaimer
        self.note = note
    }

    private enum CodingKeys: String, CodingKey {
        case authoringSource, disclaimer, note
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let disclaimer = try container.decode(String.self, forKey: .disclaimer)
        guard disclaimer == RoomArchitecturalSceneSchema.planningDisclaimer else {
            throw RoomArchitecturalSceneError.invalid(path: "planning.disclaimer", reason: .disclaimerMismatch)
        }
        self.init(
            authoringSource: try container.decode(RoomArchitecturalAuthoringSource.self, forKey: .authoringSource),
            note: try container.decodeIfPresent(String.self, forKey: .note)
        )
    }
}

/// Texture-mapping scale for a material, in meters per repeat.
public struct RoomArchitecturalUVScale: Codable, Sendable, Equatable {
    public let widthMeters: Double
    public let heightMeters: Double

    public init(widthMeters: Double, heightMeters: Double) {
        self.widthMeters = widthMeters
        self.heightMeters = heightMeters
    }

    private enum CodingKeys: String, CodingKey {
        case widthMeters, heightMeters
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            widthMeters: try container.decode(Double.self, forKey: .widthMeters),
            heightMeters: try container.decode(Double.self, forKey: .heightMeters)
        )
    }
}

/// A versioned architectural scene: walls, hosted openings, slabs, ceilings, soffits, columns,
/// chases, PBR materials, lighting, saved cameras, and planning metadata.
///
/// Collections are stored in identifier order, so the same semantic scene always encodes to the
/// same bytes. Construction and decoding both validate the complete scene. A value of this type
/// is always valid.
public struct RoomArchitecturalScene: Codable, Sendable, Equatable {
    public var schemaVersion: String { RoomArchitecturalSceneSchema.version }
    public var coordinateSystem: RoomArchitecturalCoordinateSystem { .yUpRightHandedMeters }
    public let sceneID: RoomArchitecturalIdentifier
    public let planning: RoomArchitecturalPlanningMetadata
    public let materials: [RoomPBRMaterial]
    public let floorNodes: [RoomArchitecturalFloorNode]
    public let walls: [RoomArchitecturalWall]
    public let wallOpenings: [RoomWallOpening]
    public let slabs: [RoomArchitecturalSlab]
    public let ceilings: [RoomArchitecturalCeiling]
    public let soffits: [RoomArchitecturalSoffit]
    public let columns: [RoomArchitecturalColumn]
    public let chases: [RoomArchitecturalChase]
    /// Calibrated blueprint underlays. Empty for scenes that never had one, and omitted from the
    /// encoded document in that case so existing scene bytes do not change.
    public let underlays: [RoomArchitecturalUnderlay]
    /// Placed pharmacy fixtures. Empty for scenes that never had one, and omitted from the encoded
    /// document in that case so existing scene bytes do not change.
    public let fixtures: [RoomPlacedFixture]
    /// Generated commercial lighting and daylight. Nil for scenes that never had a rig, and omitted
    /// from the encoded document in that case so existing scene bytes do not change.
    public let lightingRig: RoomLightingRig?
    /// Saved authoring cameras, in identifier order. Empty scenes omit the member when encoded.
    /// Camera navigation is transient and never lands here unless the author saves a camera.
    public let savedCameras: [RoomArchitecturalCamera]

    /// Validates every element and reference, then stores the collections in identifier order.
    public init(
        sceneID: RoomArchitecturalIdentifier,
        planning: RoomArchitecturalPlanningMetadata,
        materials: [RoomPBRMaterial],
        floorNodes: [RoomArchitecturalFloorNode],
        walls: [RoomArchitecturalWall],
        wallOpenings: [RoomWallOpening],
        slabs: [RoomArchitecturalSlab],
        ceilings: [RoomArchitecturalCeiling],
        soffits: [RoomArchitecturalSoffit],
        columns: [RoomArchitecturalColumn],
        chases: [RoomArchitecturalChase],
        underlays: [RoomArchitecturalUnderlay] = [],
        fixtures: [RoomPlacedFixture] = [],
        lightingRig: RoomLightingRig? = nil,
        savedCameras: [RoomArchitecturalCamera] = []
    ) throws {
        let sortedMaterials = materials.sorted { $0.id < $1.id }
        let sortedFloorNodes = floorNodes.sorted { $0.id < $1.id }
        let sortedWalls = walls.sorted { $0.id < $1.id }
        let sortedOpenings = wallOpenings.sorted { $0.id < $1.id }
        let sortedSlabs = slabs.sorted { $0.id < $1.id }
        let sortedCeilings = ceilings.sorted { $0.id < $1.id }
        let sortedSoffits = soffits.sorted { $0.id < $1.id }
        let sortedColumns = columns.sorted { $0.id < $1.id }
        let sortedChases = chases.sorted { $0.id < $1.id }
        let sortedUnderlays = underlays.sorted { $0.id < $1.id }
        let sortedFixtures = fixtures.sorted { $0.id < $1.id }
        let sortedCameras = savedCameras.sorted { $0.id < $1.id }

        try RoomArchitecturalSceneValidation.validate(
            sceneID: sceneID,
            planning: planning,
            materials: sortedMaterials,
            floorNodes: sortedFloorNodes,
            walls: sortedWalls,
            wallOpenings: sortedOpenings,
            slabs: sortedSlabs,
            ceilings: sortedCeilings,
            soffits: sortedSoffits,
            columns: sortedColumns,
            chases: sortedChases,
            underlays: sortedUnderlays,
            fixtures: sortedFixtures,
            lightingRig: lightingRig,
            savedCameras: sortedCameras
        )

        self.sceneID = sceneID
        self.planning = planning
        self.materials = sortedMaterials
        self.floorNodes = sortedFloorNodes
        self.walls = sortedWalls
        self.wallOpenings = sortedOpenings
        self.slabs = sortedSlabs
        self.ceilings = sortedCeilings
        self.soffits = sortedSoffits
        self.columns = sortedColumns
        self.chases = sortedChases
        self.underlays = sortedUnderlays
        self.fixtures = sortedFixtures
        self.lightingRig = lightingRig
        self.savedCameras = sortedCameras
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, coordinateSystem, sceneID, planning, materials, floorNodes, walls
        case wallOpenings, slabs, ceilings, soffits, columns, chases, underlays, fixtures
        case lightingRig, savedCameras
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let found = try? container.decodeIfPresent(String.self, forKey: .schemaVersion)
        guard found == RoomArchitecturalSceneSchema.version else {
            throw RoomArchitecturalSceneError.unsupportedSchemaVersion(found: found)
        }
        try decoder.requireClosedKeys(CodingKeys.self)

        _ = try container.decode(RoomArchitecturalCoordinateSystem.self, forKey: .coordinateSystem)
        let planning = try container.decode(RoomArchitecturalPlanningMetadata.self, forKey: .planning)
        let materials = try container.decode([RoomPBRMaterial].self, forKey: .materials)
        let floorNodes = try container.decode([RoomArchitecturalFloorNode].self, forKey: .floorNodes)
        let walls = try container.decode([RoomArchitecturalWall].self, forKey: .walls)
        let wallOpenings = try container.decode([RoomWallOpening].self, forKey: .wallOpenings)
        let slabs = try container.decode([RoomArchitecturalSlab].self, forKey: .slabs)
        let ceilings = try container.decode([RoomArchitecturalCeiling].self, forKey: .ceilings)
        let soffits = try container.decode([RoomArchitecturalSoffit].self, forKey: .soffits)
        let columns = try container.decode([RoomArchitecturalColumn].self, forKey: .columns)
        let chases = try container.decode([RoomArchitecturalChase].self, forKey: .chases)
        let underlays = try container.decodeIfPresent([RoomArchitecturalUnderlay].self, forKey: .underlays) ?? []
        let fixtures = try container.decodeIfPresent([RoomPlacedFixture].self, forKey: .fixtures) ?? []
        let lightingRig = try container.decodeIfPresent(RoomLightingRig.self, forKey: .lightingRig)
        let savedCameras = try container.decodeIfPresent([RoomArchitecturalCamera].self, forKey: .savedCameras) ?? []

        try RoomArchitecturalCollectionOrder.requireSorted(underlays.map(\.id), path: "underlays")
        try RoomArchitecturalCollectionOrder.requireSorted(fixtures.map(\.id), path: "fixtures")
        try RoomArchitecturalCollectionOrder.requireSorted(savedCameras.map(\.id), path: "savedCameras")
        try RoomArchitecturalCollectionOrder.requireSorted(materials.map(\.id), path: "materials")
        try RoomArchitecturalCollectionOrder.requireSorted(floorNodes.map(\.id), path: "floorNodes")
        try RoomArchitecturalCollectionOrder.requireSorted(walls.map(\.id), path: "walls")
        try RoomArchitecturalCollectionOrder.requireSorted(wallOpenings.map(\.id), path: "wallOpenings")
        try RoomArchitecturalCollectionOrder.requireSorted(slabs.map(\.id), path: "slabs")
        try RoomArchitecturalCollectionOrder.requireSorted(ceilings.map(\.id), path: "ceilings")
        try RoomArchitecturalCollectionOrder.requireSorted(soffits.map(\.id), path: "soffits")
        try RoomArchitecturalCollectionOrder.requireSorted(columns.map(\.id), path: "columns")
        try RoomArchitecturalCollectionOrder.requireSorted(chases.map(\.id), path: "chases")

        try self.init(
            sceneID: container.decode(RoomArchitecturalIdentifier.self, forKey: .sceneID),
            planning: planning,
            materials: materials,
            floorNodes: floorNodes,
            walls: walls,
            wallOpenings: wallOpenings,
            slabs: slabs,
            ceilings: ceilings,
            soffits: soffits,
            columns: columns,
            chases: chases,
            underlays: underlays,
            fixtures: fixtures,
            lightingRig: lightingRig,
            savedCameras: savedCameras
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try container.encode(coordinateSystem, forKey: .coordinateSystem)
        try container.encode(sceneID, forKey: .sceneID)
        try container.encode(planning, forKey: .planning)
        try container.encode(materials, forKey: .materials)
        try container.encode(floorNodes, forKey: .floorNodes)
        try container.encode(walls, forKey: .walls)
        try container.encode(wallOpenings, forKey: .wallOpenings)
        try container.encode(slabs, forKey: .slabs)
        try container.encode(ceilings, forKey: .ceilings)
        try container.encode(soffits, forKey: .soffits)
        try container.encode(columns, forKey: .columns)
        try container.encode(chases, forKey: .chases)
        if !underlays.isEmpty {
            try container.encode(underlays, forKey: .underlays)
        }
        if !fixtures.isEmpty {
            try container.encode(fixtures, forKey: .fixtures)
        }
        if let lightingRig {
            try container.encode(lightingRig, forKey: .lightingRig)
        }
        if !savedCameras.isEmpty {
            try container.encode(savedCameras, forKey: .savedCameras)
        }
    }

    /// The same scene with its lighting rig replaced. Validation reruns on the complete scene.
    public func replacingLightingRig(_ rig: RoomLightingRig?) throws -> RoomArchitecturalScene {
        try RoomArchitecturalScene(
            sceneID: sceneID,
            planning: planning,
            materials: materials,
            floorNodes: floorNodes,
            walls: walls,
            wallOpenings: wallOpenings,
            slabs: slabs,
            ceilings: ceilings,
            soffits: soffits,
            columns: columns,
            chases: chases,
            underlays: underlays,
            fixtures: fixtures,
            lightingRig: rig,
            savedCameras: savedCameras
        )
    }

    /// The same scene with its saved cameras replaced. Validation reruns on the complete scene.
    public func replacingSavedCameras(_ cameras: [RoomArchitecturalCamera]) throws -> RoomArchitecturalScene {
        try RoomArchitecturalScene(
            sceneID: sceneID,
            planning: planning,
            materials: materials,
            floorNodes: floorNodes,
            walls: walls,
            wallOpenings: wallOpenings,
            slabs: slabs,
            ceilings: ceilings,
            soffits: soffits,
            columns: columns,
            chases: chases,
            underlays: underlays,
            fixtures: fixtures,
            lightingRig: lightingRig,
            savedCameras: cameras
        )
    }
}
