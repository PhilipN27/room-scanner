import Foundation
import RoomScanCore

/// Resolves manifest finishes into the procedural values the app may draw.
///
/// A finish resolves only after its identity, transmission presence, parameter domains, map references, and UV scale
/// all pass. Each map must exist in the catalog, carry the expected role, and match its manifest bytes. The resolver
/// never substitutes a default for a missing value, and it reads only files the catalog has verified.
struct ArchVizFinishResolver {
    /// The UV scale must equal the albedo's declared meters within this bound, the same bound the library tests use.
    private static let uvScaleTolerance = 1e-9
    private static let unitRange: ClosedRange<Double> = 0...1

    private let catalog: ArchVizResourceCatalog
    private let records: [ArchVizFinishRecord]

    /// Rejects a manifest whose finish identities are blank or repeated. Each finish resolves when it is requested.
    init(catalog: ArchVizResourceCatalog) throws {
        var identities = Set<String>()
        for record in catalog.manifest.finishes {
            guard !Self.isBlank(record.finishID) else {
                throw ArchVizFinishResolutionError.invalidFinishIdentity
            }
            guard identities.insert(record.finishID).inserted else {
                throw ArchVizFinishResolutionError.duplicateFinishID(record.finishID)
            }
        }
        self.catalog = catalog
        self.records = catalog.manifest.finishes
    }

    func resolve(finishID: String) throws -> ArchVizResolvedFinish {
        guard let record = records.first(where: { $0.finishID == finishID }) else {
            throw ArchVizFinishResolutionError.unknownFinish(finishID)
        }
        return try Self.resolve(record, catalog: catalog)
    }

    /// Resolves every manifest finish in manifest order. One failure throws, so a partly valid inventory never resolves.
    func resolveAll() throws -> [ArchVizResolvedFinish] {
        try records.map { try Self.resolve($0, catalog: catalog) }
    }

    static func resolve(_ record: ArchVizFinishRecord, catalog: ArchVizResourceCatalog) throws -> ArchVizResolvedFinish {
        guard !isBlank(record.finishID) else {
            throw ArchVizFinishResolutionError.invalidFinishIdentity
        }
        try checkTransmissionPresence(record)
        try checkParameterDomains(record)
        let albedo = try verifiedMap(record.albedoResourceID, role: "albedo", finishID: record.finishID, catalog: catalog)
        let normal = try record.normalResourceID.map {
            try verifiedMap($0, role: "normal", finishID: record.finishID, catalog: catalog)
        }
        let roughness = try record.roughnessResourceID.map {
            try verifiedMap($0, role: "roughness", finishID: record.finishID, catalog: catalog)
        }
        try checkUVScaleMatchesAlbedo(record, albedo: albedo)
        return ArchVizResolvedFinish(
            finishID: record.finishID,
            displayName: record.displayName,
            category: record.category,
            albedo: ArchVizResolvedMap(albedo),
            normal: normal.map { ArchVizResolvedMap($0) },
            roughness: roughness.map { ArchVizResolvedMap($0) },
            uvScaleMeters: record.uvScaleMeters,
            baseColorTint: record.baseColorTint,
            roughnessFactor: record.roughnessFactor,
            metallicFactor: record.metallicFactor,
            transmission: record.transmission
        )
    }

    private static func isBlank(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Glass requires a transmission record. Every opaque category must omit it.
    private static func checkTransmissionPresence(_ record: ArchVizFinishRecord) throws {
        if record.category.isTransmissive {
            guard record.transmission != nil else {
                throw ArchVizFinishResolutionError.missingTransmission(finishID: record.finishID)
            }
        } else if record.transmission != nil {
            throw ArchVizFinishResolutionError.unexpectedTransmission(finishID: record.finishID)
        }
    }

    /// Every factor is finite and inside its physical domain. The index of refraction uses Core's accepted range.
    private static func checkParameterDomains(_ record: ArchVizFinishRecord) throws {
        let id = record.finishID
        try requireUnit(record.baseColorTint.red, "baseColorTint.red", id)
        try requireUnit(record.baseColorTint.green, "baseColorTint.green", id)
        try requireUnit(record.baseColorTint.blue, "baseColorTint.blue", id)
        try requireUnit(record.roughnessFactor, "roughnessFactor", id)
        try requireUnit(record.metallicFactor, "metallicFactor", id)
        try requirePositive(record.uvScaleMeters.width, "uvScaleMeters.width", id)
        try requirePositive(record.uvScaleMeters.height, "uvScaleMeters.height", id)
        if let transmission = record.transmission {
            let ior = transmission.indexOfRefraction
            guard ior.isFinite, RoomPBRMaterialLimits.indexOfRefractionRange.contains(ior) else {
                throw ArchVizFinishResolutionError.invalidParameter(finishID: id, field: "transmission.indexOfRefraction")
            }
            try requireUnit(transmission.amount, "transmission.amount", id)
            try requireUnit(transmission.roughness, "transmission.roughness", id)
        }
    }

    private static func requireUnit(_ value: Double, _ field: String, _ finishID: String) throws {
        guard value.isFinite, unitRange.contains(value) else {
            throw ArchVizFinishResolutionError.invalidParameter(finishID: finishID, field: field)
        }
    }

    private static func requirePositive(_ value: Double, _ field: String, _ finishID: String) throws {
        guard value.isFinite, value > 0 else {
            throw ArchVizFinishResolutionError.invalidParameter(finishID: finishID, field: field)
        }
    }

    /// Looks up a map, checks its role, and verifies its bytes against the manifest digest. Returns the verified record.
    private static func verifiedMap(
        _ resourceID: String,
        role expectedRole: String,
        finishID: String,
        catalog: ArchVizResourceCatalog
    ) throws -> ArchVizResourceRecord {
        let record: ArchVizResourceRecord
        do {
            record = try catalog.record(for: resourceID)
        } catch {
            throw ArchVizFinishResolutionError.unknownMapResource(finishID: finishID, resourceID: resourceID)
        }
        guard record.role == expectedRole else {
            throw ArchVizFinishResolutionError.mapRoleMismatch(
                finishID: finishID,
                resourceID: resourceID,
                expectedRole: expectedRole,
                actualRole: record.role
            )
        }
        do {
            _ = try catalog.verifiedData(for: resourceID)
        } catch let error as ArchVizResourceError {
            throw ArchVizFinishResolutionError.mapUnavailable(finishID: finishID, resourceID: resourceID, reason: error)
        }
        return record
    }

    /// The UV scale must equal the physical size the albedo declares, so tiling matches the bundled texture.
    private static func checkUVScaleMatchesAlbedo(_ record: ArchVizFinishRecord, albedo: ArchVizResourceRecord) throws {
        let uv = record.uvScaleMeters
        guard let width = albedo.physicalScale.widthMeters,
              let height = albedo.physicalScale.heightMeters,
              abs(width - uv.width) <= uvScaleTolerance,
              abs(height - uv.height) <= uvScaleTolerance else {
            throw ArchVizFinishResolutionError.uvScaleMismatch(finishID: record.finishID)
        }
    }
}

/// A verified map: the catalog resource a finish draws, with the digest that bound its bytes.
struct ArchVizResolvedMap: Equatable {
    let resourceID: String
    let file: String
    let sha256: String

    init(_ record: ArchVizResourceRecord) {
        resourceID = record.id
        file = record.file
        sha256 = record.sha256
    }
}

/// One finish with every procedural value resolved. Finishes may share a map, and their own tint, roughness,
/// metallic, and transmission values keep each resolved variant distinct.
struct ArchVizResolvedFinish: Equatable {
    let finishID: String
    let displayName: String
    let category: ArchVizFinishCategory
    let albedo: ArchVizResolvedMap
    let normal: ArchVizResolvedMap?
    let roughness: ArchVizResolvedMap?
    let uvScaleMeters: ArchVizUVScale
    let baseColorTint: ArchVizTint
    let roughnessFactor: Double
    let metallicFactor: Double
    let transmission: ArchVizTransmission?
}

enum ArchVizFinishResolutionError: Error, Equatable {
    case invalidFinishIdentity
    case duplicateFinishID(String)
    case unknownFinish(String)
    case missingTransmission(finishID: String)
    case unexpectedTransmission(finishID: String)
    case invalidParameter(finishID: String, field: String)
    case uvScaleMismatch(finishID: String)
    case unknownMapResource(finishID: String, resourceID: String)
    case mapRoleMismatch(finishID: String, resourceID: String, expectedRole: String, actualRole: String)
    case mapUnavailable(finishID: String, resourceID: String, reason: ArchVizResourceError)
}
