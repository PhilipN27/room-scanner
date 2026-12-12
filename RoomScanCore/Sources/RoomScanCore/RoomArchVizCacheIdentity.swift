import Foundation
import simd

/// Typed failures for canonical UV and lightmap bake cache identity construction.
public enum RoomArchVizCacheIdentityError: Error, Equatable, Sendable {
    case nonFiniteValue(field: String)
    case invalidValue(field: String, reason: String)
    case duplicateEntry(kind: String, id: String)
}

/// Deterministic little-endian canonical binary encoder used for UV and bake cache keys.
/// Normalizes IEEE-754 negative zero to positive zero and rejects non-finite floats.
public struct RoomCanonicalBinaryEncoder: Sendable {
    public private(set) var data = Data()

    public init(domainTag: String) {
        appendString(domainTag)
    }

    public mutating func appendBool(_ value: Bool) {
        data.append(value ? 1 : 0)
    }

    public mutating func appendUInt32(_ value: UInt32) {
        var little = value.littleEndian
        withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
    }

    public mutating func appendInt32(_ value: Int32) {
        appendUInt32(UInt32(bitPattern: value))
    }

    public mutating func appendUInt64(_ value: UInt64) {
        var little = value.littleEndian
        withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
    }

    public mutating func appendInt64(_ value: Int64) {
        appendUInt64(UInt64(bitPattern: value))
    }

    public mutating func appendInt(_ value: Int) {
        appendInt64(Int64(value))
    }

    public mutating func appendFloat(_ value: Float, field: String) throws {
        guard value.isFinite else {
            throw RoomArchVizCacheIdentityError.nonFiniteValue(field: field)
        }
        let normalized: Float = (value == 0) ? 0 : value
        appendUInt32(normalized.bitPattern)
    }

    public mutating func appendDouble(_ value: Double, field: String) throws {
        guard value.isFinite else {
            throw RoomArchVizCacheIdentityError.nonFiniteValue(field: field)
        }
        let normalized: Double = (value == 0) ? 0 : value
        appendUInt64(normalized.bitPattern)
    }

    public mutating func appendString(_ value: String) {
        let utf8 = Array(value.utf8)
        appendUInt64(UInt64(utf8.count))
        data.append(contentsOf: utf8)
    }

    public mutating func appendOptionalString(_ value: String?) {
        if let value {
            appendBool(true)
            appendString(value)
        } else {
            appendBool(false)
        }
    }

    public mutating func appendBytes(_ bytes: Data) {
        appendUInt64(UInt64(bytes.count))
        data.append(bytes)
    }

    public mutating func appendSIMD2(_ v: SIMD2<Double>, field: String) throws {
        try appendDouble(v.x, field: "\(field).x")
        try appendDouble(v.y, field: "\(field).y")
    }

    public mutating func appendSIMD3(_ v: SIMD3<Double>, field: String) throws {
        try appendDouble(v.x, field: "\(field).x")
        try appendDouble(v.y, field: "\(field).y")
        try appendDouble(v.z, field: "\(field).z")
    }

    public mutating func appendSIMD4(_ v: SIMD4<Double>, field: String) throws {
        try appendDouble(v.x, field: "\(field).x")
        try appendDouble(v.y, field: "\(field).y")
        try appendDouble(v.z, field: "\(field).z")
        try appendDouble(v.w, field: "\(field).w")
    }
}

/// Vendor-neutral canonical parameterization and chart packing options for UV1 cache identity.
public struct RoomUVChartSettings: Equatable, Hashable, Codable, Sendable {
    public let parameterizerID: String
    public let resolution: UInt32
    public let padding: UInt32
    public let texelsPerUnit: Float
    public let maxChartSize: UInt32
    public let maxIterations: UInt32
    public let maxCost: Float
    public let normalDeviationWeight: Float
    public let normalSeamWeight: Float
    public let bilinear: Bool
    public let blockAlign: Bool
    public let bruteForce: Bool
    public let rotateChartsToAxis: Bool
    public let rotateCharts: Bool

    public init(
        parameterizerID: String,
        resolution: UInt32 = 512,
        padding: UInt32 = 2,
        texelsPerUnit: Float = 0.0,
        maxChartSize: UInt32 = 0,
        maxIterations: UInt32 = 1,
        maxCost: Float = 2.0,
        normalDeviationWeight: Float = 2.0,
        normalSeamWeight: Float = 4.0,
        bilinear: Bool = true,
        blockAlign: Bool = false,
        bruteForce: Bool = false,
        rotateChartsToAxis: Bool = true,
        rotateCharts: Bool = true
    ) throws {
        guard !parameterizerID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw RoomArchVizCacheIdentityError.invalidValue(field: "parameterizerID", reason: "must not be empty")
        }
        guard resolution <= 16_384 else {
            throw RoomArchVizCacheIdentityError.invalidValue(field: "resolution", reason: "exceeds maximum 16384")
        }
        guard padding <= 256 else {
            throw RoomArchVizCacheIdentityError.invalidValue(field: "padding", reason: "exceeds maximum 256")
        }
        guard texelsPerUnit.isFinite else {
            throw RoomArchVizCacheIdentityError.nonFiniteValue(field: "texelsPerUnit")
        }
        guard texelsPerUnit >= 0 else {
            throw RoomArchVizCacheIdentityError.invalidValue(field: "texelsPerUnit", reason: "must be non-negative")
        }
        guard maxCost.isFinite else {
            throw RoomArchVizCacheIdentityError.nonFiniteValue(field: "maxCost")
        }
        guard maxCost > 0 else {
            throw RoomArchVizCacheIdentityError.invalidValue(field: "maxCost", reason: "must be positive")
        }
        guard normalDeviationWeight.isFinite else {
            throw RoomArchVizCacheIdentityError.nonFiniteValue(field: "normalDeviationWeight")
        }
        guard normalDeviationWeight >= 0 else {
            throw RoomArchVizCacheIdentityError.invalidValue(field: "normalDeviationWeight", reason: "must be non-negative")
        }
        guard normalSeamWeight.isFinite else {
            throw RoomArchVizCacheIdentityError.nonFiniteValue(field: "normalSeamWeight")
        }
        guard normalSeamWeight >= 0 else {
            throw RoomArchVizCacheIdentityError.invalidValue(field: "normalSeamWeight", reason: "must be non-negative")
        }

        self.parameterizerID = parameterizerID
        self.resolution = resolution
        self.padding = padding
        self.texelsPerUnit = (texelsPerUnit == 0) ? 0 : texelsPerUnit
        self.maxChartSize = maxChartSize
        self.maxIterations = maxIterations
        self.maxCost = maxCost
        self.normalDeviationWeight = (normalDeviationWeight == 0) ? 0 : normalDeviationWeight
        self.normalSeamWeight = (normalSeamWeight == 0) ? 0 : normalSeamWeight
        self.bilinear = bilinear
        self.blockAlign = blockAlign
        self.bruteForce = bruteForce
        self.rotateChartsToAxis = rotateChartsToAxis
        self.rotateCharts = rotateCharts
    }

    public func canonicalBytes() throws -> Data {
        var encoder = RoomCanonicalBinaryEncoder(domainTag: "roomscan-uv-settings-v1")
        encoder.appendString(parameterizerID)
        encoder.appendUInt32(resolution)
        encoder.appendUInt32(padding)
        try encoder.appendFloat(texelsPerUnit, field: "texelsPerUnit")
        encoder.appendUInt32(maxChartSize)
        encoder.appendUInt32(maxIterations)
        try encoder.appendFloat(maxCost, field: "maxCost")
        try encoder.appendFloat(normalDeviationWeight, field: "normalDeviationWeight")
        try encoder.appendFloat(normalSeamWeight, field: "normalSeamWeight")
        encoder.appendBool(bilinear)
        encoder.appendBool(blockAlign)
        encoder.appendBool(bruteForce)
        encoder.appendBool(rotateChartsToAxis)
        encoder.appendBool(rotateCharts)
        return encoder.data
    }

    public func digest() throws -> String {
        RoomSHA256.hexDigest(of: try canonicalBytes())
    }
}

/// Complete deterministic identity for one mesh's UV1 parameterization cache entry.
public struct RoomUVCacheIdentity: Equatable, Sendable {
    public static let schemaVersion = 1

    public let schemaVersion: Int
    public let meshName: String
    public let inputDigest: String
    public let settingsDigest: String
    public let canonicalBytes: Data
    public let cacheKey: String

    public init(
        meshName: String,
        positions: [SIMD3<Double>],
        normals: [SIMD3<Double>],
        tangents: [SIMD4<Double>],
        uv0: [SIMD2<Double>],
        indices: [UInt32],
        submeshes: [RoomNeutralSubmesh],
        settings: RoomUVChartSettings
    ) throws {
        guard !meshName.isEmpty else {
            throw RoomArchVizCacheIdentityError.invalidValue(field: "meshName", reason: "must not be empty")
        }
        guard normals.count == positions.count,
              tangents.count == positions.count,
              uv0.count == positions.count else {
            throw RoomArchVizCacheIdentityError.invalidValue(
                field: "attributes",
                reason: "positions, normals, tangents, and uv0 counts must match"
            )
        }

        let inputBytes = try Self.canonicalMeshInputBytes(
            meshName: meshName,
            positions: positions,
            normals: normals,
            tangents: tangents,
            uv0: uv0,
            indices: indices,
            submeshes: submeshes
        )
        let inputDigest = RoomSHA256.hexDigest(of: inputBytes)
        let settingsBytes = try settings.canonicalBytes()
        let settingsDigest = RoomSHA256.hexDigest(of: settingsBytes)

        var keyEncoder = RoomCanonicalBinaryEncoder(domainTag: "roomscan-uv-cache-identity-v1")
        keyEncoder.appendInt(Self.schemaVersion)
        keyEncoder.appendString(meshName)
        keyEncoder.appendString(inputDigest)
        keyEncoder.appendString(settingsDigest)
        keyEncoder.appendBytes(settingsBytes)

        self.schemaVersion = Self.schemaVersion
        self.meshName = meshName
        self.inputDigest = inputDigest
        self.settingsDigest = settingsDigest
        self.canonicalBytes = keyEncoder.data
        self.cacheKey = RoomSHA256.hexDigest(of: keyEncoder.data)
    }

    public init(mesh: RoomNeutralMesh, settings: RoomUVChartSettings) throws {
        try self.init(
            meshName: mesh.name,
            positions: mesh.positions,
            normals: mesh.normals,
            tangents: mesh.tangents,
            uv0: mesh.uv0,
            indices: mesh.indices,
            submeshes: mesh.submeshes,
            settings: settings
        )
    }

    public static func canonicalMeshInputBytes(
        meshName: String,
        positions: [SIMD3<Double>],
        normals: [SIMD3<Double>],
        tangents: [SIMD4<Double>],
        uv0: [SIMD2<Double>],
        indices: [UInt32],
        submeshes: [RoomNeutralSubmesh]
    ) throws -> Data {
        var encoder = RoomCanonicalBinaryEncoder(domainTag: "roomscan-uv-mesh-input-v1")
        encoder.appendString(meshName)
        encoder.appendUInt64(UInt64(positions.count))
        for p in positions { try encoder.appendSIMD3(p, field: "positions") }
        for n in normals { try encoder.appendSIMD3(n, field: "normals") }
        for t in tangents { try encoder.appendSIMD4(t, field: "tangents") }
        for uv in uv0 { try encoder.appendSIMD2(uv, field: "uv0") }
        encoder.appendUInt64(UInt64(indices.count))
        for idx in indices { encoder.appendUInt32(idx) }
        encoder.appendUInt64(UInt64(submeshes.count))
        for sm in submeshes {
            encoder.appendInt(sm.materialSlot)
            encoder.appendInt(sm.indexStart)
            encoder.appendInt(sm.indexCount)
        }
        return encoder.data
    }
}

/// One node's UV identity entry inside a scene-wide UV cache identity.
public struct RoomSceneUVCacheEntry: Equatable, Sendable {
    public let nodeName: String
    public let uvIdentity: RoomUVCacheIdentity

    public init(nodeName: String, uvIdentity: RoomUVCacheIdentity) {
        self.nodeName = nodeName
        self.uvIdentity = uvIdentity
    }
}

/// Order-independent canonical identity for a collection of scene meshes' UV1 parameterizations.
public struct RoomSceneUVCacheIdentity: Equatable, Sendable {
    public static let schemaVersion = 1

    public let schemaVersion: Int
    public let canonicalBytes: Data
    public let cacheKey: String

    public init(entries: [RoomSceneUVCacheEntry]) throws {
        var seen = Set<String>()
        for entry in entries {
            guard !entry.nodeName.isEmpty else {
                throw RoomArchVizCacheIdentityError.invalidValue(field: "nodeName", reason: "must not be empty")
            }
            guard seen.insert(entry.nodeName).inserted else {
                throw RoomArchVizCacheIdentityError.duplicateEntry(kind: "sceneUVNode", id: entry.nodeName)
            }
        }
        let sorted = entries.sorted { $0.nodeName < $1.nodeName }
        var encoder = RoomCanonicalBinaryEncoder(domainTag: "roomscan-scene-uv-cache-identity-v1")
        encoder.appendInt(Self.schemaVersion)
        encoder.appendUInt64(UInt64(sorted.count))
        for entry in sorted {
            encoder.appendString(entry.nodeName)
            encoder.appendString(entry.uvIdentity.cacheKey)
            encoder.appendBytes(entry.uvIdentity.canonicalBytes)
        }
        self.schemaVersion = Self.schemaVersion
        self.canonicalBytes = encoder.data
        self.cacheKey = RoomSHA256.hexDigest(of: encoder.data)
    }
}

/// Canonical geometry + UV1 + transform + material slot binding for one mesh in a lightmap bake.
public struct RoomBakeMeshBinding: Equatable, Sendable {
    public let nodeName: String
    public let sourceMeshDigest: String
    public let uv1Digest: String
    public let uvSettingsDigest: String
    public let transform: RoomNeutralTransform
    public let submeshMaterialIDs: [RoomArchitecturalIdentifier]
    public let isClosedSolid: Bool

    public init(
        nodeName: String,
        sourceMeshDigest: String,
        uv1Digest: String,
        uvSettingsDigest: String,
        transform: RoomNeutralTransform,
        submeshMaterialIDs: [RoomArchitecturalIdentifier],
        isClosedSolid: Bool
    ) {
        self.nodeName = nodeName
        self.sourceMeshDigest = sourceMeshDigest
        self.uv1Digest = uv1Digest
        self.uvSettingsDigest = uvSettingsDigest
        self.transform = transform
        self.submeshMaterialIDs = submeshMaterialIDs
        self.isClosedSolid = isClosedSolid
    }
}

/// Canonical PBR material input participating in a bake, including optional content digests of resolved maps.
/// Non-visual UI metadata such as `displayName` is deliberately excluded from the canonical digest.
public struct RoomBakeMaterialInput: Equatable, Sendable {
    public let material: RoomPBRMaterial
    public let resourceDigests: [String: String]

    public init(material: RoomPBRMaterial, resourceDigests: [String: String] = [:]) {
        self.material = material
        self.resourceDigests = resourceDigests
    }
}

/// Canonical lighting and environment input participating in a bake.
public struct RoomBakeEnvironmentInput: Equatable, Sendable {
    public let lightingRig: RoomLightingRig
    public let sunEnabled: Bool
    public let environmentIntensity: Double
    public let environmentRotationRadians: Double
    public let environmentHDRIOverride: RoomHDRI?
    public let environmentResourceDigest: String?

    public init(
        lightingRig: RoomLightingRig,
        sunEnabled: Bool,
        environmentIntensity: Double,
        environmentRotationRadians: Double,
        environmentHDRIOverride: RoomHDRI? = nil,
        environmentResourceDigest: String? = nil
    ) throws {
        guard environmentIntensity.isFinite, environmentIntensity >= 0 else {
            throw RoomArchVizCacheIdentityError.invalidValue(
                field: "environmentIntensity",
                reason: "must be finite and non-negative"
            )
        }
        guard environmentRotationRadians.isFinite else {
            throw RoomArchVizCacheIdentityError.nonFiniteValue(field: "environmentRotationRadians")
        }
        self.lightingRig = lightingRig
        self.sunEnabled = sunEnabled
        self.environmentIntensity = (environmentIntensity == 0) ? 0 : environmentIntensity
        self.environmentRotationRadians = (environmentRotationRadians == 0) ? 0 : environmentRotationRadians
        self.environmentHDRIOverride = environmentHDRIOverride
        self.environmentResourceDigest = environmentResourceDigest
    }

    public var effectiveHDRI: RoomHDRI {
        environmentHDRIOverride ?? lightingRig.daylight.hdri
    }
}

/// Canonical resolution, sampling, bounce, AO, seed, and baker-version settings for lightmap baking.
public struct RoomBakeSettings: Equatable, Hashable, Codable, Sendable {
    public let atlasWidth: Int
    public let atlasHeight: Int
    public let samplesPerTexel: Int
    public let bounceCount: Int
    public let aoRadiusMeters: Double
    public let aoStrength: Double
    public let indirectStrength: Double
    public let seed: UInt64
    public let bakerVersion: String

    public init(
        atlasWidth: Int,
        atlasHeight: Int,
        samplesPerTexel: Int,
        bounceCount: Int,
        aoRadiusMeters: Double,
        aoStrength: Double,
        indirectStrength: Double,
        seed: UInt64,
        bakerVersion: String
    ) throws {
        guard atlasWidth > 0, atlasWidth <= 8_192 else {
            throw RoomArchVizCacheIdentityError.invalidValue(field: "atlasWidth", reason: "must be in 1...8192")
        }
        guard atlasHeight > 0, atlasHeight <= 8_192 else {
            throw RoomArchVizCacheIdentityError.invalidValue(field: "atlasHeight", reason: "must be in 1...8192")
        }
        guard samplesPerTexel > 0, samplesPerTexel <= 4_096 else {
            throw RoomArchVizCacheIdentityError.invalidValue(field: "samplesPerTexel", reason: "must be in 1...4096")
        }
        guard bounceCount >= 0, bounceCount <= 16 else {
            throw RoomArchVizCacheIdentityError.invalidValue(field: "bounceCount", reason: "must be in 0...16")
        }
        guard aoRadiusMeters.isFinite, aoRadiusMeters > 0 else {
            throw RoomArchVizCacheIdentityError.invalidValue(field: "aoRadiusMeters", reason: "must be finite and positive")
        }
        guard aoStrength.isFinite, aoStrength >= 0 else {
            throw RoomArchVizCacheIdentityError.invalidValue(field: "aoStrength", reason: "must be finite and non-negative")
        }
        guard indirectStrength.isFinite, indirectStrength >= 0 else {
            throw RoomArchVizCacheIdentityError.invalidValue(field: "indirectStrength", reason: "must be finite and non-negative")
        }
        guard !bakerVersion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw RoomArchVizCacheIdentityError.invalidValue(field: "bakerVersion", reason: "must not be empty")
        }

        self.atlasWidth = atlasWidth
        self.atlasHeight = atlasHeight
        self.samplesPerTexel = samplesPerTexel
        self.bounceCount = bounceCount
        self.aoRadiusMeters = aoRadiusMeters
        self.aoStrength = (aoStrength == 0) ? 0 : aoStrength
        self.indirectStrength = (indirectStrength == 0) ? 0 : indirectStrength
        self.seed = seed
        self.bakerVersion = bakerVersion
    }

    public func canonicalBytes() throws -> Data {
        var encoder = RoomCanonicalBinaryEncoder(domainTag: "roomscan-bake-settings-v1")
        encoder.appendInt(atlasWidth)
        encoder.appendInt(atlasHeight)
        encoder.appendInt(samplesPerTexel)
        encoder.appendInt(bounceCount)
        try encoder.appendDouble(aoRadiusMeters, field: "aoRadiusMeters")
        try encoder.appendDouble(aoStrength, field: "aoStrength")
        try encoder.appendDouble(indirectStrength, field: "indirectStrength")
        encoder.appendUInt64(seed)
        encoder.appendString(bakerVersion)
        return encoder.data
    }

    public func digest() throws -> String {
        RoomSHA256.hexDigest(of: try canonicalBytes())
    }
}

/// Complete deterministic cache identity for AO/indirect-bounce lightmap baking.
/// Order-independent across meshes, materials, resource digests, and lights; excludes camera,
/// selection, ghost underlay, tone mapping, and transient UI state.
public struct RoomBakeCacheIdentity: Equatable, Sendable {
    public static let schemaVersion = 1

    public let schemaVersion: Int
    public let geometryAndUV1Digest: String
    public let materialsDigest: String
    public let lightingEnvironmentDigest: String
    public let uvSettingsDigest: String
    public let bakeSettingsDigest: String
    public let canonicalBytes: Data
    public let cacheKey: String

    public init(
        meshes: [RoomBakeMeshBinding],
        materials: [RoomBakeMaterialInput],
        environment: RoomBakeEnvironmentInput,
        uvSettings: RoomUVChartSettings,
        bakeSettings: RoomBakeSettings
    ) throws {
        // 1. Canonical geometry + UV1 section (sorted by nodeName).
        var seenNodes = Set<String>()
        for binding in meshes {
            guard !binding.nodeName.isEmpty else {
                throw RoomArchVizCacheIdentityError.invalidValue(field: "nodeName", reason: "must not be empty")
            }
            guard !binding.sourceMeshDigest.isEmpty, !binding.uv1Digest.isEmpty, !binding.uvSettingsDigest.isEmpty else {
                throw RoomArchVizCacheIdentityError.invalidValue(field: "meshBindingDigest", reason: "digests must not be empty")
            }
            guard seenNodes.insert(binding.nodeName).inserted else {
                throw RoomArchVizCacheIdentityError.duplicateEntry(kind: "bakeMesh", id: binding.nodeName)
            }
        }
        let sortedMeshes = meshes.sorted { $0.nodeName < $1.nodeName }
        var geomEncoder = RoomCanonicalBinaryEncoder(domainTag: "roomscan-bake-geometry-uv1-v1")
        geomEncoder.appendUInt64(UInt64(sortedMeshes.count))
        for m in sortedMeshes {
            geomEncoder.appendString(m.nodeName)
            geomEncoder.appendString(m.sourceMeshDigest)
            geomEncoder.appendString(m.uv1Digest)
            geomEncoder.appendString(m.uvSettingsDigest)
            try geomEncoder.appendSIMD3(m.transform.translation, field: "transform.translation")
            try geomEncoder.appendSIMD4(m.transform.rotation, field: "transform.rotation")
            geomEncoder.appendUInt64(UInt64(m.submeshMaterialIDs.count))
            for matID in m.submeshMaterialIDs {
                geomEncoder.appendString(matID.rawValue)
            }
            geomEncoder.appendBool(m.isClosedSolid)
        }
        let geometryAndUV1Digest = RoomSHA256.hexDigest(of: geomEncoder.data)

        // 2. Canonical materials section (sorted by material.id.rawValue; excludes non-visual displayName).
        var seenMaterials = Set<String>()
        for entry in materials {
            guard seenMaterials.insert(entry.material.id.rawValue).inserted else {
                throw RoomArchVizCacheIdentityError.duplicateEntry(kind: "bakeMaterial", id: entry.material.id.rawValue)
            }
        }
        let sortedMaterials = materials.sorted { $0.material.id.rawValue < $1.material.id.rawValue }
        var matEncoder = RoomCanonicalBinaryEncoder(domainTag: "roomscan-bake-materials-v1")
        matEncoder.appendUInt64(UInt64(sortedMaterials.count))
        for entry in sortedMaterials {
            let mat = entry.material
            matEncoder.appendString(mat.id.rawValue)
            try matEncoder.appendDouble(mat.uvScale.widthMeters, field: "material.uvScale.widthMeters")
            try matEncoder.appendDouble(mat.uvScale.heightMeters, field: "material.uvScale.heightMeters")
            matEncoder.appendString(mat.albedoResourceID.rawValue)
            try matEncoder.appendDouble(mat.baseColorTint.red, field: "material.baseColorTint.red")
            try matEncoder.appendDouble(mat.baseColorTint.green, field: "material.baseColorTint.green")
            try matEncoder.appendDouble(mat.baseColorTint.blue, field: "material.baseColorTint.blue")
            try matEncoder.appendDouble(mat.normal.strength, field: "material.normal.strength")
            matEncoder.appendOptionalString(mat.normal.mapResourceID?.rawValue)
            try matEncoder.appendDouble(mat.roughness.factor, field: "material.roughness.factor")
            matEncoder.appendOptionalString(mat.roughness.mapResourceID?.rawValue)
            try matEncoder.appendDouble(mat.metallic.factor, field: "material.metallic.factor")
            matEncoder.appendOptionalString(mat.metallic.mapResourceID?.rawValue)
            try matEncoder.appendDouble(mat.opacity, field: "material.opacity")
            try matEncoder.appendDouble(mat.transmission.indexOfRefraction, field: "material.transmission.ior")
            try matEncoder.appendDouble(mat.transmission.amount, field: "material.transmission.amount")
            try matEncoder.appendDouble(mat.transmission.roughness, field: "material.transmission.roughness")
            try matEncoder.appendDouble(mat.emission.color.red, field: "material.emission.color.red")
            try matEncoder.appendDouble(mat.emission.color.green, field: "material.emission.color.green")
            try matEncoder.appendDouble(mat.emission.color.blue, field: "material.emission.color.blue")
            try matEncoder.appendDouble(mat.emission.intensityNits, field: "material.emission.intensityNits")
            matEncoder.appendOptionalString(mat.emission.mapResourceID?.rawValue)

            let sortedDigests = entry.resourceDigests.sorted { $0.key < $1.key }
            matEncoder.appendUInt64(UInt64(sortedDigests.count))
            for (resID, resDigest) in sortedDigests {
                matEncoder.appendString(resID)
                matEncoder.appendString(resDigest)
            }
        }
        let materialsDigest = RoomSHA256.hexDigest(of: matEncoder.data)

        // 3. Canonical lighting and environment section (lights explicitly sorted by id).
        var envEncoder = RoomCanonicalBinaryEncoder(domainTag: "roomscan-bake-lighting-environment-v1")
        envEncoder.appendString(environment.effectiveHDRI.rawValue)
        envEncoder.appendOptionalString(environment.environmentResourceDigest)
        envEncoder.appendBool(environment.sunEnabled)
        try envEncoder.appendDouble(environment.lightingRig.daylight.sunAzimuthDegrees, field: "daylight.sunAzimuthDegrees")
        try envEncoder.appendDouble(environment.lightingRig.daylight.sunElevationDegrees, field: "daylight.sunElevationDegrees")
        try envEncoder.appendDouble(environment.environmentIntensity, field: "environmentIntensity")
        try envEncoder.appendDouble(environment.environmentRotationRadians, field: "environmentRotationRadians")

        let sortedTroffers = environment.lightingRig.troffers.sorted { $0.id.rawValue < $1.id.rawValue }
        envEncoder.appendUInt64(UInt64(sortedTroffers.count))
        for t in sortedTroffers {
            envEncoder.appendString(t.id.rawValue)
            envEncoder.appendString(t.ceilingID.rawValue)
            envEncoder.appendInt(t.gridRow)
            envEncoder.appendInt(t.gridColumn)
            envEncoder.appendString(t.size.rawValue)
            try envEncoder.appendDouble(t.center.x, field: "troffer.center.x")
            try envEncoder.appendDouble(t.center.z, field: "troffer.center.z")
            try envEncoder.appendDouble(t.elevationMeters, field: "troffer.elevationMeters")
            try envEncoder.appendDouble(t.rotationRadians, field: "troffer.rotationRadians")
            envEncoder.appendInt(t.colorTemperatureKelvin)
            try envEncoder.appendDouble(t.targetLux.minimumLux, field: "troffer.targetLux.minimumLux")
            try envEncoder.appendDouble(t.targetLux.maximumLux, field: "troffer.targetLux.maximumLux")
        }

        let sortedStrips = environment.lightingRig.strips.sorted { $0.id.rawValue < $1.id.rawValue }
        envEncoder.appendUInt64(UInt64(sortedStrips.count))
        for s in sortedStrips {
            envEncoder.appendString(s.id.rawValue)
            envEncoder.appendString(s.kind.rawValue)
            try envEncoder.appendDouble(s.start.x, field: "strip.start.x")
            try envEncoder.appendDouble(s.start.z, field: "strip.start.z")
            try envEncoder.appendDouble(s.end.x, field: "strip.end.x")
            try envEncoder.appendDouble(s.end.z, field: "strip.end.z")
            try envEncoder.appendDouble(s.elevationMeters, field: "strip.elevationMeters")
            envEncoder.appendOptionalString(s.hostFixtureID?.rawValue)
            envEncoder.appendInt(s.colorTemperatureKelvin)
        }

        let sortedPendants = environment.lightingRig.pendants.sorted { $0.id.rawValue < $1.id.rawValue }
        envEncoder.appendUInt64(UInt64(sortedPendants.count))
        for p in sortedPendants {
            envEncoder.appendString(p.id.rawValue)
            try envEncoder.appendDouble(p.center.x, field: "pendant.center.x")
            try envEncoder.appendDouble(p.center.z, field: "pendant.center.z")
            try envEncoder.appendDouble(p.suspendedFromElevationMeters, field: "pendant.suspendedFromElevationMeters")
            try envEncoder.appendDouble(p.cordLengthMeters, field: "pendant.cordLengthMeters")
            try envEncoder.appendDouble(p.bodyDiameterMeters, field: "pendant.bodyDiameterMeters")
            try envEncoder.appendDouble(p.bodyHeightMeters, field: "pendant.bodyHeightMeters")
            envEncoder.appendInt(p.colorTemperatureKelvin)
        }
        let lightingEnvironmentDigest = RoomSHA256.hexDigest(of: envEncoder.data)

        // 4. Canonical UV settings and bake settings sections.
        let uvSettingsBytes = try uvSettings.canonicalBytes()
        let uvSettingsDigest = RoomSHA256.hexDigest(of: uvSettingsBytes)
        let bakeSettingsBytes = try bakeSettings.canonicalBytes()
        let bakeSettingsDigest = RoomSHA256.hexDigest(of: bakeSettingsBytes)

        // 5. Combine all sections into canonical key bytes.
        var keyEncoder = RoomCanonicalBinaryEncoder(domainTag: "roomscan-bake-cache-identity-v1")
        keyEncoder.appendInt(Self.schemaVersion)
        keyEncoder.appendString(geometryAndUV1Digest)
        keyEncoder.appendString(materialsDigest)
        keyEncoder.appendString(lightingEnvironmentDigest)
        keyEncoder.appendString(uvSettingsDigest)
        keyEncoder.appendString(bakeSettingsDigest)
        keyEncoder.appendBytes(geomEncoder.data)
        keyEncoder.appendBytes(matEncoder.data)
        keyEncoder.appendBytes(envEncoder.data)
        keyEncoder.appendBytes(uvSettingsBytes)
        keyEncoder.appendBytes(bakeSettingsBytes)

        self.schemaVersion = Self.schemaVersion
        self.geometryAndUV1Digest = geometryAndUV1Digest
        self.materialsDigest = materialsDigest
        self.lightingEnvironmentDigest = lightingEnvironmentDigest
        self.uvSettingsDigest = uvSettingsDigest
        self.bakeSettingsDigest = bakeSettingsDigest
        self.canonicalBytes = keyEncoder.data
        self.cacheKey = RoomSHA256.hexDigest(of: keyEncoder.data)
    }

    /// Canonical SHA-256 digest of a UV1-parameterized mesh artifact's complete geometry and chart attributes.
    public static func canonicalUV1ArtifactDigest(
        atlasWidth: Int,
        atlasHeight: Int,
        chartCount: Int,
        texelsPerUnit: Double,
        sourceVertexIndices: [UInt32],
        positions: [SIMD3<Double>],
        normals: [SIMD3<Double>],
        tangents: [SIMD4<Double>],
        uv0: [SIMD2<Double>],
        uv1: [SIMD2<Double>],
        chartIndices: [Int32],
        indices: [UInt32],
        submeshes: [RoomNeutralSubmesh]
    ) throws -> String {
        var encoder = RoomCanonicalBinaryEncoder(domainTag: "roomscan-uv1-artifact-v1")
        encoder.appendInt(atlasWidth)
        encoder.appendInt(atlasHeight)
        encoder.appendInt(chartCount)
        try encoder.appendDouble(texelsPerUnit, field: "texelsPerUnit")
        encoder.appendUInt64(UInt64(sourceVertexIndices.count))
        for xref in sourceVertexIndices { encoder.appendUInt32(xref) }
        encoder.appendUInt64(UInt64(positions.count))
        for p in positions { try encoder.appendSIMD3(p, field: "positions") }
        encoder.appendUInt64(UInt64(normals.count))
        for n in normals { try encoder.appendSIMD3(n, field: "normals") }
        encoder.appendUInt64(UInt64(tangents.count))
        for t in tangents { try encoder.appendSIMD4(t, field: "tangents") }
        encoder.appendUInt64(UInt64(uv0.count))
        for uv in uv0 { try encoder.appendSIMD2(uv, field: "uv0") }
        encoder.appendUInt64(UInt64(uv1.count))
        for uv in uv1 { try encoder.appendSIMD2(uv, field: "uv1") }
        encoder.appendUInt64(UInt64(chartIndices.count))
        for ci in chartIndices { encoder.appendInt32(ci) }
        encoder.appendUInt64(UInt64(indices.count))
        for idx in indices { encoder.appendUInt32(idx) }
        encoder.appendUInt64(UInt64(submeshes.count))
        for sm in submeshes {
            encoder.appendInt(sm.materialSlot)
            encoder.appendInt(sm.indexStart)
            encoder.appendInt(sm.indexCount)
        }
        return RoomSHA256.hexDigest(of: encoder.data)
    }
}

/// Validated immutable cache entry returned only when complete key bytes and artifact digest match.
public struct RoomValidatedCacheEntry<Artifact: Sendable>: Sendable {
    public let cacheKey: String
    public let canonicalIdentityBytes: Data
    public let artifactDigest: String
    public var artifact: Artifact

    public init(
        cacheKey: String,
        canonicalIdentityBytes: Data,
        artifactDigest: String,
        artifact: Artifact
    ) {
        self.cacheKey = cacheKey
        self.canonicalIdentityBytes = canonicalIdentityBytes
        self.artifactDigest = artifactDigest
        self.artifact = artifact
    }
}

/// Result of a validated cache lookup. Never returns unvalidated or corrupted payloads as hits.
public enum RoomValidatedCacheLookup<Artifact: Sendable>: Sendable {
    case hit(RoomValidatedCacheEntry<Artifact>)
    case miss
    case corrupted(reason: String)
}

/// Thread-safe validated in-memory artifact cache that enforces complete key, canonical-bytes,
/// and artifact-digest validation on every lookup.
public final class RoomValidatedArtifactCache<Artifact: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [String: RoomValidatedCacheEntry<Artifact>] = [:]
    private let digestOf: @Sendable (Artifact) -> String?

    public init(digestOf: @escaping @Sendable (Artifact) -> String?) {
        self.digestOf = digestOf
    }

    @discardableResult
    public func promote(
        cacheKey: String,
        canonicalIdentityBytes: Data,
        artifact: Artifact
    ) -> String? {
        guard !cacheKey.isEmpty,
              RoomSHA256.hexDigest(of: canonicalIdentityBytes) == cacheKey,
              let artifactDigest = digestOf(artifact),
              !artifactDigest.isEmpty else {
            return nil
        }
        let entry = RoomValidatedCacheEntry(
            cacheKey: cacheKey,
            canonicalIdentityBytes: canonicalIdentityBytes,
            artifactDigest: artifactDigest,
            artifact: artifact
        )
        lock.lock()
        entries[cacheKey] = entry
        lock.unlock()
        return artifactDigest
    }

    public func lookup(
        cacheKey: String,
        canonicalIdentityBytes: Data
    ) -> RoomValidatedCacheLookup<Artifact> {
        lock.lock()
        let stored = entries[cacheKey]
        lock.unlock()

        guard let stored else {
            return .miss
        }
        guard stored.cacheKey == cacheKey,
              stored.canonicalIdentityBytes == canonicalIdentityBytes,
              RoomSHA256.hexDigest(of: stored.canonicalIdentityBytes) == cacheKey else {
            return .corrupted(reason: "stored cache key or canonical identity bytes do not match request")
        }
        guard let actualDigest = digestOf(stored.artifact),
              actualDigest == stored.artifactDigest else {
            return .corrupted(reason: "stored artifact digest mismatch")
        }
        return .hit(stored)
    }

    public var entryCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return entries.count
    }

    /// Deterministic SHA-256 fingerprint over all currently promoted cache keys and artifact digests.
    public var stateDigest: String {
        lock.lock()
        let snapshot = entries
        lock.unlock()

        var encoder = RoomCanonicalBinaryEncoder(domainTag: "roomscan-cache-state-v1")
        let sortedKeys = snapshot.keys.sorted()
        encoder.appendUInt64(UInt64(sortedKeys.count))
        for key in sortedKeys {
            if let entry = snapshot[key] {
                encoder.appendString(entry.cacheKey)
                encoder.appendString(entry.artifactDigest)
                encoder.appendBytes(entry.canonicalIdentityBytes)
            }
        }
        return RoomSHA256.hexDigest(of: encoder.data)
    }

    public func remove(cacheKey: String) {
        lock.lock()
        entries.removeValue(forKey: cacheKey)
        lock.unlock()
    }

    public func removeAll() {
        lock.lock()
        entries.removeAll()
        lock.unlock()
    }

    /// Test-only hook to simulate in-memory corruption and verify lookup refuses unvalidated entries.
    public func unsafeMutateEntryForTesting(
        cacheKey: String,
        mutate: (inout RoomValidatedCacheEntry<Artifact>) -> Void
    ) {
        lock.lock()
        defer { lock.unlock() }
        guard var entry = entries[cacheKey] else { return }
        mutate(&entry)
        entries[cacheKey] = entry
    }
}
