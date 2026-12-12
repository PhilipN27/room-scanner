import Foundation
import simd
import RoomScanCore

/// Result of a validated UV1 generation or cache lookup.
struct ArchVizUVCacheResult: Equatable, Sendable {
    let mesh: ArchVizUVParameterizedMesh
    let identity: RoomUVCacheIdentity
    let validationReport: ArchVizUVValidationReport
    let wasCacheHit: Bool
}

/// Fault injection seams for UV cache promotion / allocation testing.
enum ArchVizUVCacheFaultInjection: Equatable, Sendable {
    case none
    case cachePromotionAllocationFailed
}

/// Atomic, symlink-rejecting disk cache for validated UV1 artifacts.
/// Every write stages through a unique owned temp file and promotes atomically only after digest verification.
/// Every read verifies exact cache key, canonical identity bytes, and recomputed artifact digest.
final class ArchVizUVDiskCache: @unchecked Sendable {
    private struct DiskEntryPayload: Codable {
        struct SubmeshDTO: Codable {
            let materialSlot: Int
            let indexStart: Int
            let indexCount: Int
        }

        let schemaVersion: Int
        let cacheKey: String
        let canonicalIdentityBase64: String
        let artifactDigest: String
        let meshName: String
        let sourceMeshDigest: String
        let atlasWidth: Int
        let atlasHeight: Int
        let atlasCount: Int
        let chartCount: Int
        let texelsPerUnit: Double
        let sourceVertexIndices: [UInt32]
        let positions: [[Double]]
        let normals: [[Double]]
        let tangents: [[Double]]
        let uv0: [[Double]]
        let uv1: [[Double]]
        let chartIndices: [Int32]
        let indices: [UInt32]
        let submeshes: [SubmeshDTO]
        let inputDigest: String
        let settingsDigest: String
    }

    let rootDirectory: URL
    private let fileManager = FileManager.default
    private let lock = NSLock()

    init(rootDirectory: URL) throws {
        let standardized = rootDirectory.standardizedFileURL
        try Self.ensureNoSymlink(at: standardized)
        try fileManager.createDirectory(at: standardized, withIntermediateDirectories: true)
        self.rootDirectory = standardized
    }

    func lookup(identity: RoomUVCacheIdentity) -> RoomValidatedCacheLookup<ArchVizUVParameterizedMesh> {
        guard Self.isSafeHexKey(identity.cacheKey) else {
            return .corrupted(reason: "unsafe cache key")
        }
        let fileURL = entryURL(for: identity.cacheKey)

        lock.lock()
        defer { lock.unlock() }

        guard fileManager.fileExists(atPath: fileURL.path) else {
            return .miss
        }
        do {
            try Self.ensureNoSymlink(at: fileURL)
            let data = try Data(contentsOf: fileURL)
            let dto = try JSONDecoder().decode(DiskEntryPayload.self, from: data)
            guard dto.schemaVersion == RoomUVCacheIdentity.schemaVersion,
                  dto.cacheKey == identity.cacheKey,
                  let decodedIdentityBytes = Data(base64Encoded: dto.canonicalIdentityBase64),
                  decodedIdentityBytes == identity.canonicalBytes,
                  RoomSHA256.hexDigest(of: decodedIdentityBytes) == identity.cacheKey else {
                return .corrupted(reason: "disk cache key or canonical identity mismatch")
            }

            let mesh = try Self.reconstructMesh(from: dto)
            let recomputedDigest = try RoomBakeCacheIdentity.canonicalUV1ArtifactDigest(
                atlasWidth: mesh.atlasWidth,
                atlasHeight: mesh.atlasHeight,
                chartCount: mesh.chartCount,
                texelsPerUnit: mesh.texelsPerUnit,
                sourceVertexIndices: mesh.sourceVertexIndices,
                positions: mesh.positions,
                normals: mesh.normals,
                tangents: mesh.tangents,
                uv0: mesh.uv0,
                uv1: mesh.uv1,
                chartIndices: mesh.chartIndices,
                indices: mesh.indices,
                submeshes: mesh.submeshes
            )
            guard recomputedDigest == dto.artifactDigest,
                  recomputedDigest == mesh.artifactDigest else {
                return .corrupted(reason: "disk cache artifact digest mismatch")
            }

            return .hit(RoomValidatedCacheEntry(
                cacheKey: identity.cacheKey,
                canonicalIdentityBytes: identity.canonicalBytes,
                artifactDigest: recomputedDigest,
                artifact: mesh
            ))
        } catch {
            return .corrupted(reason: "failed to read or validate disk cache entry: \(error.localizedDescription)")
        }
    }

    func promote(identity: RoomUVCacheIdentity, mesh: ArchVizUVParameterizedMesh) throws {
        guard Self.isSafeHexKey(identity.cacheKey) else {
            throw ArchVizRenderFault.invalidRenderParameters(reason: "invalid cache key format")
        }
        let dto = DiskEntryPayload(
            schemaVersion: RoomUVCacheIdentity.schemaVersion,
            cacheKey: identity.cacheKey,
            canonicalIdentityBase64: identity.canonicalBytes.base64EncodedString(),
            artifactDigest: mesh.artifactDigest,
            meshName: mesh.meshName,
            sourceMeshDigest: mesh.sourceMeshDigest,
            atlasWidth: mesh.atlasWidth,
            atlasHeight: mesh.atlasHeight,
            atlasCount: mesh.atlasCount,
            chartCount: mesh.chartCount,
            texelsPerUnit: mesh.texelsPerUnit,
            sourceVertexIndices: mesh.sourceVertexIndices,
            positions: mesh.positions.map { [$0.x, $0.y, $0.z] },
            normals: mesh.normals.map { [$0.x, $0.y, $0.z] },
            tangents: mesh.tangents.map { [$0.x, $0.y, $0.z, $0.w] },
            uv0: mesh.uv0.map { [$0.x, $0.y] },
            uv1: mesh.uv1.map { [$0.x, $0.y] },
            chartIndices: mesh.chartIndices,
            indices: mesh.indices,
            submeshes: mesh.submeshes.map {
                DiskEntryPayload.SubmeshDTO(
                    materialSlot: $0.materialSlot,
                    indexStart: $0.indexStart,
                    indexCount: $0.indexCount
                )
            },
            inputDigest: mesh.inputDigest,
            settingsDigest: mesh.settingsDigest
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let payloadData = try encoder.encode(dto)

        let destURL = entryURL(for: identity.cacheKey)
        let tempURL = rootDirectory.appendingPathComponent(".uvcache-tmp-\(UUID().uuidString).json")

        lock.lock()
        defer {
            try? fileManager.removeItem(at: tempURL)
            lock.unlock()
        }

        try Self.ensureNoSymlink(at: rootDirectory)
        try Self.ensureNoSymlink(at: destURL)
        try payloadData.write(to: tempURL, options: [.atomic])
        if fileManager.fileExists(atPath: destURL.path) {
            _ = try fileManager.replaceItemAt(destURL, withItemAt: tempURL)
        } else {
            try fileManager.moveItem(at: tempURL, to: destURL)
        }
    }

    func entryURL(for cacheKey: String) -> URL {
        rootDirectory.appendingPathComponent("uv1-\(cacheKey).json")
    }

    private static func reconstructMesh(from dto: DiskEntryPayload) throws -> ArchVizUVParameterizedMesh {
        func vec3(_ raw: [[Double]]) throws -> [SIMD3<Double>] {
            try raw.map { arr in
                guard arr.count == 3 else {
                    throw ArchVizRenderFault.uvOutputValidationFailed(meshName: dto.meshName, reason: "malformed vec3 in disk cache")
                }
                return SIMD3<Double>(arr[0], arr[1], arr[2])
            }
        }
        func vec4(_ raw: [[Double]]) throws -> [SIMD4<Double>] {
            try raw.map { arr in
                guard arr.count == 4 else {
                    throw ArchVizRenderFault.uvOutputValidationFailed(meshName: dto.meshName, reason: "malformed vec4 in disk cache")
                }
                return SIMD4<Double>(arr[0], arr[1], arr[2], arr[3])
            }
        }
        func vec2(_ raw: [[Double]]) throws -> [SIMD2<Double>] {
            try raw.map { arr in
                guard arr.count == 2 else {
                    throw ArchVizRenderFault.uvOutputValidationFailed(meshName: dto.meshName, reason: "malformed vec2 in disk cache")
                }
                return SIMD2<Double>(arr[0], arr[1])
            }
        }

        return ArchVizUVParameterizedMesh(
            meshName: dto.meshName,
            sourceMeshDigest: dto.sourceMeshDigest,
            atlasWidth: dto.atlasWidth,
            atlasHeight: dto.atlasHeight,
            atlasCount: dto.atlasCount,
            chartCount: dto.chartCount,
            texelsPerUnit: dto.texelsPerUnit,
            sourceVertexIndices: dto.sourceVertexIndices,
            positions: try vec3(dto.positions),
            normals: try vec3(dto.normals),
            tangents: try vec4(dto.tangents),
            uv0: try vec2(dto.uv0),
            uv1: try vec2(dto.uv1),
            chartIndices: dto.chartIndices,
            indices: dto.indices,
            submeshes: dto.submeshes.map {
                RoomNeutralSubmesh(materialSlot: $0.materialSlot, indexStart: $0.indexStart, indexCount: $0.indexCount)
            },
            inputDigest: dto.inputDigest,
            settingsDigest: dto.settingsDigest,
            uvCacheKey: dto.cacheKey,
            artifactDigest: dto.artifactDigest
        )
    }

    private static func isSafeHexKey(_ key: String) -> Bool {
        guard key.count == 64 else { return false }
        return key.unicodeScalars.allSatisfy { scalar in
            (scalar.value >= 48 && scalar.value <= 57) || (scalar.value >= 97 && scalar.value <= 102)
        }
    }

    private static func ensureNoSymlink(at url: URL) throws {
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) {
            let values = try url.resourceValues(forKeys: [.isSymbolicLinkKey])
            if values.isSymbolicLink == true {
                throw ArchVizRenderFault.invalidRenderParameters(reason: "symlink rejected at cache path")
            }
        }
    }
}

/// Coordinates fail-closed xatlas UV1 generation, independent overlap/attribute validation,
/// validated UV caching, and canonical Bake cache identity construction from `ArchVizRenderSnapshot`.
final class ArchVizUVCacheService: @unchecked Sendable {
    private let parameterizer: any ArchVizUVParameterizing
    private let parameterizerID: String
    private let memoryCache: RoomValidatedArtifactCache<ArchVizUVParameterizedMesh>
    private let diskCache: ArchVizUVDiskCache?
    private let faultInjection: ArchVizUVCacheFaultInjection
    private let statsLock = NSLock()
    private var _parameterizationInvocationCount = 0

    init(
        parameterizer: any ArchVizUVParameterizing = RoomXAtlasUVAdapter(),
        parameterizerID: String = ArchVizUVParameterizationOptions.defaultParameterizerID,
        diskCache: ArchVizUVDiskCache? = nil,
        faultInjection: ArchVizUVCacheFaultInjection = .none
    ) {
        self.parameterizer = parameterizer
        self.parameterizerID = parameterizerID
        self.diskCache = diskCache
        self.faultInjection = faultInjection
        self.memoryCache = RoomValidatedArtifactCache<ArchVizUVParameterizedMesh>(digestOf: { mesh in
            try? RoomBakeCacheIdentity.canonicalUV1ArtifactDigest(
                atlasWidth: mesh.atlasWidth,
                atlasHeight: mesh.atlasHeight,
                chartCount: mesh.chartCount,
                texelsPerUnit: mesh.texelsPerUnit,
                sourceVertexIndices: mesh.sourceVertexIndices,
                positions: mesh.positions,
                normals: mesh.normals,
                tangents: mesh.tangents,
                uv0: mesh.uv0,
                uv1: mesh.uv1,
                chartIndices: mesh.chartIndices,
                indices: mesh.indices,
                submeshes: mesh.submeshes
            )
        })
    }

    var parameterizationInvocationCount: Int {
        statsLock.lock()
        defer { statsLock.unlock() }
        return _parameterizationInvocationCount
    }

    var entryCount: Int {
        memoryCache.entryCount
    }

    var cacheStateDigest: String {
        memoryCache.stateDigest
    }

    func parameterize(
        _ mesh: RoomNeutralMesh,
        options: ArchVizUVParameterizationOptions = ArchVizUVParameterizationOptions()
    ) throws -> ArchVizUVCacheResult {
        try parameterize(ArchVizUVMeshInput(mesh), options: options)
    }

    func parameterize(
        _ input: ArchVizUVMeshInput,
        options: ArchVizUVParameterizationOptions = ArchVizUVParameterizationOptions()
    ) throws -> ArchVizUVCacheResult {
        // 1. Validate raw input & options BEFORE touching any cache state or invoking xatlas.
        let validated = try RoomXAtlasUVAdapter.validateInput(input, options: options)
        let chartSettings: RoomUVChartSettings
        do {
            chartSettings = try options.canonicalChartSettings(parameterizerID: parameterizerID)
        } catch {
            throw ArchVizRenderFault.invalidMeshInput(meshName: input.name, reason: "invalid mesh input or options")
        }
        let identity: RoomUVCacheIdentity
        do {
            identity = try RoomUVCacheIdentity(
                meshName: input.name,
                positions: input.positions,
                normals: input.normals,
                tangents: input.tangents,
                uv0: input.uv0,
                indices: input.indices,
                submeshes: input.submeshes,
                settings: chartSettings
            )
        } catch {
            throw ArchVizRenderFault.invalidMeshInput(
                meshName: input.name,
                reason: "failed to compute canonical UV cache identity: \(error)"
            )
        }
        _ = validated

        // 2. Check validated in-memory cache first.
        switch memoryCache.lookup(cacheKey: identity.cacheKey, canonicalIdentityBytes: identity.canonicalBytes) {
        case .hit(let entry):
            let report = ArchVizUVValidator.validate(
                entry.artifact,
                against: input,
                options: options,
                parameterizerID: parameterizerID
            )
            if report.isValid {
                return ArchVizUVCacheResult(
                    mesh: entry.artifact,
                    identity: identity,
                    validationReport: report,
                    wasCacheHit: true
                )
            }
            // Refuse invalid cached entry.
            memoryCache.remove(cacheKey: identity.cacheKey)
        case .corrupted:
            // Refuse corrupted entry and evict so subsequent clean recomputation can replace it.
            memoryCache.remove(cacheKey: identity.cacheKey)
        case .miss:
            break
        }

        // 3. Check optional validated disk cache.
        if let diskCache {
            switch diskCache.lookup(identity: identity) {
            case .hit(let entry):
                let report = ArchVizUVValidator.validate(
                    entry.artifact,
                    against: input,
                    options: options,
                    parameterizerID: parameterizerID
                )
                if report.isValid {
                    _ = memoryCache.promote(
                        cacheKey: identity.cacheKey,
                        canonicalIdentityBytes: identity.canonicalBytes,
                        artifact: entry.artifact
                    )
                    return ArchVizUVCacheResult(
                        mesh: entry.artifact,
                        identity: identity,
                        validationReport: report,
                        wasCacheHit: true
                    )
                }
            case .corrupted, .miss:
                break
            }
        }

        // 4. Cache miss: invoke parameterizer and independently validate output BEFORE promotion.
        statsLock.lock()
        _parameterizationInvocationCount += 1
        statsLock.unlock()

        let generated = try parameterizer.parameterize(input, options: options)
        let report = ArchVizUVValidator.validate(
            generated,
            against: input,
            options: options,
            parameterizerID: parameterizerID
        )
        guard report.isValid else {
            throw ArchVizRenderFault.uvOutputValidationFailed(
                meshName: input.name,
                reason: report.violations.joined(separator: "; ")
            )
        }

        // 5. Promote only after complete validation succeeds.
        if faultInjection == .cachePromotionAllocationFailed {
            throw ArchVizRenderFault.uvAllocationFailed(meshName: input.name)
        }

        if let diskCache {
            try diskCache.promote(identity: identity, mesh: generated)
        }
        guard memoryCache.promote(
            cacheKey: identity.cacheKey,
            canonicalIdentityBytes: identity.canonicalBytes,
            artifact: generated
        ) == generated.artifactDigest else {
            throw ArchVizRenderFault.uvAllocationFailed(meshName: input.name)
        }

        return ArchVizUVCacheResult(
            mesh: generated,
            identity: identity,
            validationReport: report,
            wasCacheHit: false
        )
    }

    /// Generates or fetches validated UV1 charts for every mesh node in an immutable `ArchVizRenderSnapshot`.
    func parameterizeScene(
        _ snapshot: ArchVizRenderSnapshot,
        options: ArchVizUVParameterizationOptions = ArchVizUVParameterizationOptions()
    ) throws -> [String: ArchVizUVCacheResult] {
        var results: [String: ArchVizUVCacheResult] = [:]
        results.reserveCapacity(snapshot.neutralScene.nodes.count)
        for node in snapshot.neutralScene.nodes {
            let sceneMesh = snapshot.neutralScene.meshes[node.meshIndex]
            results[node.name] = try parameterize(sceneMesh.mesh, options: options)
        }
        return results
    }

    /// Computes the complete deterministic Bake cache identity for a composed `ArchVizRenderSnapshot` and
    /// its validated UV1 results. Deliberately excludes transient camera, tone-map, exposure, ghost underlay,
    /// viewport/offline purpose, selection, and UI state.
    func makeBakeCacheIdentity(
        from snapshot: ArchVizRenderSnapshot,
        uvResults: [String: ArchVizUVCacheResult],
        uvOptions: ArchVizUVParameterizationOptions,
        bakeSettings: RoomBakeSettings,
        resourceDigestsByMaterialID: [RoomArchitecturalIdentifier: [String: String]] = [:],
        environmentResourceDigest: String? = nil
    ) throws -> RoomBakeCacheIdentity {
        let uvSettings = try uvOptions.canonicalChartSettings(parameterizerID: parameterizerID)

        var meshBindings: [RoomBakeMeshBinding] = []
        meshBindings.reserveCapacity(snapshot.neutralScene.nodes.count)
        var referencedMaterialIDs = Set<RoomArchitecturalIdentifier>()

        for node in snapshot.neutralScene.nodes {
            let sceneMesh = snapshot.neutralScene.meshes[node.meshIndex]
            guard let uvResult = uvResults[node.name] else {
                throw ArchVizRenderFault.uvOutputValidationFailed(
                    meshName: sceneMesh.mesh.name,
                    reason: "missing validated UV1 result for scene node '\(node.name)'"
                )
            }
            let matIDs = try sceneMesh.submeshMaterialIDs.map { maybeID -> RoomArchitecturalIdentifier in
                guard let id = maybeID else {
                    throw ArchVizRenderFault.snapshotProjectionFailed(
                        reason: "node '\(node.name)' has unbound submesh material"
                    )
                }
                referencedMaterialIDs.insert(id)
                return id
            }
            meshBindings.append(RoomBakeMeshBinding(
                nodeName: node.name,
                sourceMeshDigest: sceneMesh.mesh.digest,
                uv1Digest: uvResult.mesh.artifactDigest,
                uvSettingsDigest: uvResult.identity.settingsDigest,
                transform: node.transform,
                submeshMaterialIDs: matIDs,
                isClosedSolid: sceneMesh.isClosedSolid
            ))
        }

        let materialInputs: [RoomBakeMaterialInput] = try referencedMaterialIDs
            .sorted { $0.rawValue < $1.rawValue }
            .map { matID in
                guard let mat = snapshot.materialsByID[matID] else {
                    throw ArchVizRenderFault.snapshotProjectionFailed(
                        reason: "referenced material '\(matID.rawValue)' missing from snapshot"
                    )
                }
                return RoomBakeMaterialInput(
                    material: mat,
                    resourceDigests: resourceDigestsByMaterialID[matID] ?? [:]
                )
            }

        let envInput = try RoomBakeEnvironmentInput(
            lightingRig: snapshot.lightingRig,
            sunEnabled: snapshot.sunEnabled,
            environmentIntensity: Double(snapshot.environmentIntensity),
            environmentRotationRadians: Double(snapshot.environmentRotationRadians),
            environmentHDRIOverride: snapshot.environmentOverride,
            environmentResourceDigest: environmentResourceDigest
        )

        return try RoomBakeCacheIdentity(
            meshes: meshBindings,
            materials: materialInputs,
            environment: envInput,
            uvSettings: uvSettings,
            bakeSettings: bakeSettings
        )
    }

    /// Test-only hook to simulate corruption of a stored in-memory entry and verify refusal on lookup.
    func unsafeCorruptEntryForTesting(
        cacheKey: String,
        mutate: (inout RoomValidatedCacheEntry<ArchVizUVParameterizedMesh>) -> Void
    ) {
        memoryCache.unsafeMutateEntryForTesting(cacheKey: cacheKey, mutate: mutate)
    }
}
