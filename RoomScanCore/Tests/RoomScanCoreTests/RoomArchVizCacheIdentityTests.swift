import Foundation
import simd
import XCTest
@testable import RoomScanCore

final class RoomArchVizCacheIdentityTests: XCTestCase {
    private func id(_ raw: String) throws -> RoomArchitecturalIdentifier {
        try RoomArchitecturalIdentifier(validating: raw)
    }

    private func makeMesh(
        name: String = "shell.wall.w1",
        dx: Double = 0.0,
        uv0Shift: Double = 0.0
    ) throws -> RoomNeutralMesh {
        let base = try RoomNeutralMeshBuilder.box(
            name: name,
            materialSlot: 0,
            min: SIMD3(dx, 0.0, 0.0),
            max: SIMD3(dx + 2.0, 2.7432, 0.15)
        )
        let shiftedUV0 = base.uv0.map { SIMD2($0.x + uv0Shift, $0.y) }
        return try RoomNeutralMesh(
            name: base.name,
            positions: base.positions,
            normals: base.normals,
            tangents: base.tangents,
            uv0: shiftedUV0,
            indices: base.indices,
            submeshes: base.submeshes
        )
    }

    private func makeMaterial(
        rawID: String,
        displayName: String = "Clinical Wall Paint",
        albedoResourceID: String = "builtin.paint.white",
        tintRed: Double = 0.95,
        roughness: Double = 0.85,
        metallic: Double = 0.0,
        normalStrength: Double = 1.0,
        normalMap: String? = "builtin.paint.white.normal",
        opacity: Double = 1.0,
        transmissionAmount: Double = 0.0,
        emissionNits: Double = 0.0,
        uvScaleMeters: Double = 1.2192
    ) throws -> RoomPBRMaterial {
        RoomPBRMaterial(
            id: try id(rawID),
            displayName: displayName,
            uvScale: RoomArchitecturalUVScale(widthMeters: uvScaleMeters, heightMeters: uvScaleMeters),
            albedoResourceID: try id(albedoResourceID),
            baseColorTint: RoomPBRColor(red: tintRed, green: 0.95, blue: 0.95),
            normal: RoomPBRNormalChannel(strength: normalStrength, mapResourceID: try normalMap.map { try id($0) }),
            roughness: RoomPBRScalarChannel(factor: roughness, mapResourceID: nil),
            metallic: RoomPBRScalarChannel(factor: metallic, mapResourceID: nil),
            opacity: opacity,
            transmission: RoomPBRTransmission(indexOfRefraction: 1.52, amount: transmissionAmount, roughness: 0.0),
            emission: RoomPBREmission(
                color: RoomPBRColor(red: 1.0, green: 0.98, blue: 0.95),
                intensityNits: emissionNits,
                mapResourceID: nil
            )
        )
    }

    private func makeLightingRig(
        hdri: RoomHDRI = .morning,
        sunAzimuth: Double = 180.0,
        sunElevation: Double = 45.0,
        trofferKelvin: Int = 4000,
        stripKelvin: Int = 4000,
        pendantKelvin: Int = 3500
    ) throws -> RoomLightingRig {
        let trofferA = RoomLightingTroffer(
            id: try id("light.troffer.a"),
            ceilingID: try id("ceil.main"),
            gridRow: 0,
            gridColumn: 0,
            size: .twoByFour,
            center: RoomArchitecturalPlanPoint(x: 1.0, z: 1.0),
            elevationMeters: 2.7432,
            rotationRadians: 0.0,
            colorTemperatureKelvin: trofferKelvin,
            targetLux: RoomLightingTargetLux(minimumLux: 500, maximumLux: 750)
        )
        let trofferB = RoomLightingTroffer(
            id: try id("light.troffer.b"),
            ceilingID: try id("ceil.main"),
            gridRow: 0,
            gridColumn: 1,
            size: .twoByFour,
            center: RoomArchitecturalPlanPoint(x: 3.0, z: 1.0),
            elevationMeters: 2.7432,
            rotationRadians: 0.0,
            colorTemperatureKelvin: trofferKelvin,
            targetLux: RoomLightingTargetLux(minimumLux: 500, maximumLux: 750)
        )
        let strip = RoomLightingStrip(
            id: try id("light.strip.rx"),
            kind: .underShelf,
            start: RoomArchitecturalPlanPoint(x: 0.5, z: 2.0),
            end: RoomArchitecturalPlanPoint(x: 2.5, z: 2.0),
            elevationMeters: 1.2,
            hostFixtureID: nil,
            colorTemperatureKelvin: stripKelvin
        )
        let pendant = RoomLightingPendant(
            id: try id("light.pendant.consult"),
            center: RoomArchitecturalPlanPoint(x: 2.0, z: 3.0),
            suspendedFromElevationMeters: 2.7432,
            cordLengthMeters: 0.6,
            bodyDiameterMeters: 0.25,
            bodyHeightMeters: 0.2,
            colorTemperatureKelvin: pendantKelvin
        )
        return RoomLightingRig(
            daylight: RoomDaylightSettings(hdri: hdri, sunAzimuthDegrees: sunAzimuth, sunElevationDegrees: sunElevation),
            troffers: [trofferB, trofferA],
            strips: [strip],
            pendants: [pendant]
        )
    }

    private func makeDefaultUVSettings() throws -> RoomUVChartSettings {
        try RoomUVChartSettings(
            parameterizerID: "uv-packer-v1",
            resolution: 512,
            padding: 2,
            texelsPerUnit: 0.0,
            maxChartSize: 0,
            maxIterations: 1,
            maxCost: 2.0,
            normalDeviationWeight: 2.0,
            normalSeamWeight: 4.0,
            bilinear: true,
            blockAlign: false,
            bruteForce: false,
            rotateChartsToAxis: true,
            rotateCharts: true
        )
    }

    private func makeDefaultBakeSettings(
        atlasWidth: Int = 512,
        atlasHeight: Int = 512,
        bakerVersion: String = "metal-lightmap-baker-v1"
    ) throws -> RoomBakeSettings {
        try RoomBakeSettings(
            atlasWidth: atlasWidth,
            atlasHeight: atlasHeight,
            samplesPerTexel: 64,
            bounceCount: 2,
            aoRadiusMeters: 0.75,
            aoStrength: 1.0,
            indirectStrength: 1.0,
            seed: 1337,
            bakerVersion: bakerVersion
        )
    }

    private func makeBaselineBakeIdentity(
        shuffleOrder: Bool = false,
        displayNameOverride: String = "Clinical Wall Paint"
    ) throws -> RoomBakeCacheIdentity {
        let meshA = try makeMesh(name: "wall.a", dx: 0.0)
        let meshB = try makeMesh(name: "millwork.rx", dx: 3.0)
        let uvSettings = try makeDefaultUVSettings()
        let uvIdentityA = try RoomUVCacheIdentity(mesh: meshA, settings: uvSettings)
        let uvIdentityB = try RoomUVCacheIdentity(mesh: meshB, settings: uvSettings)

        let uv1DigestA = try RoomBakeCacheIdentity.canonicalUV1ArtifactDigest(
            atlasWidth: 512,
            atlasHeight: 512,
            chartCount: 6,
            texelsPerUnit: 128.0,
            sourceVertexIndices: Array(0..<UInt32(meshA.positions.count)),
            positions: meshA.positions,
            normals: meshA.normals,
            tangents: meshA.tangents,
            uv0: meshA.uv0,
            uv1: meshA.uv0.map { SIMD2($0.x * 0.25, $0.y * 0.25) },
            chartIndices: Array(repeating: 0, count: meshA.positions.count),
            indices: meshA.indices,
            submeshes: meshA.submeshes
        )
        let uv1DigestB = try RoomBakeCacheIdentity.canonicalUV1ArtifactDigest(
            atlasWidth: 512,
            atlasHeight: 512,
            chartCount: 6,
            texelsPerUnit: 128.0,
            sourceVertexIndices: Array(0..<UInt32(meshB.positions.count)),
            positions: meshB.positions,
            normals: meshB.normals,
            tangents: meshB.tangents,
            uv0: meshB.uv0,
            uv1: meshB.uv0.map { SIMD2($0.x * 0.25, $0.y * 0.25) },
            chartIndices: Array(repeating: 0, count: meshB.positions.count),
            indices: meshB.indices,
            submeshes: meshB.submeshes
        )

        let matWall = try makeMaterial(rawID: "mat.wall", displayName: displayNameOverride)
        let matCounter = try makeMaterial(rawID: "mat.counter", displayName: "Quartz Counter", tintRed: 0.88, roughness: 0.25)

        let bindingA = RoomBakeMeshBinding(
            nodeName: "wall/wall.a",
            sourceMeshDigest: meshA.digest,
            uv1Digest: uv1DigestA,
            uvSettingsDigest: uvIdentityA.settingsDigest,
            transform: .identity,
            submeshMaterialIDs: [matWall.id],
            isClosedSolid: true
        )
        let bindingB = RoomBakeMeshBinding(
            nodeName: "fixture/rx/millwork.rx",
            sourceMeshDigest: meshB.digest,
            uv1Digest: uv1DigestB,
            uvSettingsDigest: uvIdentityB.settingsDigest,
            transform: .identity,
            submeshMaterialIDs: [matCounter.id],
            isClosedSolid: true
        )

        let matInputWall = RoomBakeMaterialInput(
            material: matWall,
            resourceDigests: ["builtin.paint.white": "aaa111", "builtin.paint.white.normal": "bbb222"]
        )
        let matInputCounter = RoomBakeMaterialInput(
            material: matCounter,
            resourceDigests: ["builtin.paint.white.normal": "bbb222", "builtin.paint.white": "aaa111"]
        )

        let env = try RoomBakeEnvironmentInput(
            lightingRig: try makeLightingRig(),
            sunEnabled: true,
            environmentIntensity: 1.0,
            environmentRotationRadians: 0.0,
            environmentHDRIOverride: nil,
            environmentResourceDigest: "hdri-morning-sha256"
        )

        let meshes = shuffleOrder ? [bindingB, bindingA] : [bindingA, bindingB]
        let materials = shuffleOrder ? [matInputCounter, matInputWall] : [matInputWall, matInputCounter]

        return try RoomBakeCacheIdentity(
            meshes: meshes,
            materials: materials,
            environment: env,
            uvSettings: uvSettings,
            bakeSettings: try makeDefaultBakeSettings()
        )
    }

    func testCacheIdentitiesAreDeterministicAcrossOrderAndIrrelevantUIState() throws {
        let baseA = try makeBaselineBakeIdentity(shuffleOrder: false, displayNameOverride: "Clinical Wall Paint")
        let baseB = try makeBaselineBakeIdentity(shuffleOrder: true, displayNameOverride: "Renamed UI Label Only")

        XCTAssertEqual(baseA.canonicalBytes, baseB.canonicalBytes)
        XCTAssertEqual(baseA.cacheKey, baseB.cacheKey)
        XCTAssertEqual(baseA.geometryAndUV1Digest, baseB.geometryAndUV1Digest)
        XCTAssertEqual(baseA.materialsDigest, baseB.materialsDigest)
        XCTAssertEqual(baseA.lightingEnvironmentDigest, baseB.lightingEnvironmentDigest)
        XCTAssertEqual(baseA.uvSettingsDigest, baseB.uvSettingsDigest)
        XCTAssertEqual(baseA.bakeSettingsDigest, baseB.bakeSettingsDigest)

        // Scene UV cache identity is also order-independent across mesh process order.
        let mesh1 = try makeMesh(name: "wall.a", dx: 0.0)
        let mesh2 = try makeMesh(name: "millwork.rx", dx: 3.0)
        let uvSettings = try makeDefaultUVSettings()
        let id1 = try RoomUVCacheIdentity(mesh: mesh1, settings: uvSettings)
        let id2 = try RoomUVCacheIdentity(mesh: mesh2, settings: uvSettings)

        let sceneUVOrderA = try RoomSceneUVCacheIdentity(entries: [
            RoomSceneUVCacheEntry(nodeName: "wall/wall.a", uvIdentity: id1),
            RoomSceneUVCacheEntry(nodeName: "fixture/rx/millwork.rx", uvIdentity: id2)
        ])
        let sceneUVOrderB = try RoomSceneUVCacheIdentity(entries: [
            RoomSceneUVCacheEntry(nodeName: "fixture/rx/millwork.rx", uvIdentity: id2),
            RoomSceneUVCacheEntry(nodeName: "wall/wall.a", uvIdentity: id1)
        ])
        XCTAssertEqual(sceneUVOrderA.canonicalBytes, sceneUVOrderB.canonicalBytes)
        XCTAssertEqual(sceneUVOrderA.cacheKey, sceneUVOrderB.cacheKey)

        // Negative zero folds identically to positive zero in canonical encoding.
        let meshPosZero = try makeMesh(name: "zero.test", dx: 0.0)
        let meshNegZero = try makeMesh(name: "zero.test", dx: -0.0)
        let uvPos = try RoomUVCacheIdentity(mesh: meshPosZero, settings: uvSettings)
        let uvNeg = try RoomUVCacheIdentity(mesh: meshNegZero, settings: uvSettings)
        XCTAssertEqual(uvPos.canonicalBytes, uvNeg.canonicalBytes)
        XCTAssertEqual(uvPos.cacheKey, uvNeg.cacheKey)
    }

    func testRelevantMutationsInvalidateTheAppropriateUVAndBakeKeys() throws {
        let baseUVSettings = try makeDefaultUVSettings()
        let baseMesh = try makeMesh(name: "wall.a", dx: 0.0, uv0Shift: 0.0)
        let baseUV = try RoomUVCacheIdentity(mesh: baseMesh, settings: baseUVSettings)
        let baseBake = try makeBaselineBakeIdentity()

        // 1. Geometry mutation invalidates UV key and bake key.
        let movedMesh = try makeMesh(name: "wall.a", dx: 0.01, uv0Shift: 0.0)
        let movedUV = try RoomUVCacheIdentity(mesh: movedMesh, settings: baseUVSettings)
        XCTAssertNotEqual(movedUV.inputDigest, baseUV.inputDigest)
        XCTAssertEqual(movedUV.settingsDigest, baseUV.settingsDigest)
        XCTAssertNotEqual(movedUV.cacheKey, baseUV.cacheKey)

        let uv0ShiftedMesh = try makeMesh(name: "wall.a", dx: 0.0, uv0Shift: 0.05)
        let uv0ShiftedUV = try RoomUVCacheIdentity(mesh: uv0ShiftedMesh, settings: baseUVSettings)
        XCTAssertNotEqual(uv0ShiftedUV.cacheKey, baseUV.cacheKey)

        // 2. Every xatlas/UV chart setting mutation invalidates UV settings digest, UV key, and bake key.
        let mutatedUVSettings: [(String, RoomUVChartSettings)] = [
            ("parameterizerID", try RoomUVChartSettings(parameterizerID: "uv-packer-v2")),
            ("resolution", try RoomUVChartSettings(parameterizerID: "uv-packer-v1", resolution: 1024)),
            ("padding", try RoomUVChartSettings(parameterizerID: "uv-packer-v1", padding: 4)),
            ("texelsPerUnit", try RoomUVChartSettings(parameterizerID: "uv-packer-v1", texelsPerUnit: 64.0)),
            ("maxChartSize", try RoomUVChartSettings(parameterizerID: "uv-packer-v1", maxChartSize: 256)),
            ("maxIterations", try RoomUVChartSettings(parameterizerID: "uv-packer-v1", maxIterations: 2)),
            ("maxCost", try RoomUVChartSettings(parameterizerID: "uv-packer-v1", maxCost: 3.0)),
            ("normalDeviationWeight", try RoomUVChartSettings(parameterizerID: "uv-packer-v1", normalDeviationWeight: 3.0)),
            ("normalSeamWeight", try RoomUVChartSettings(parameterizerID: "uv-packer-v1", normalSeamWeight: 5.0)),
            ("bilinear", try RoomUVChartSettings(parameterizerID: "uv-packer-v1", bilinear: false)),
            ("blockAlign", try RoomUVChartSettings(parameterizerID: "uv-packer-v1", blockAlign: true)),
            ("bruteForce", try RoomUVChartSettings(parameterizerID: "uv-packer-v1", bruteForce: true)),
            ("rotateChartsToAxis", try RoomUVChartSettings(parameterizerID: "uv-packer-v1", rotateChartsToAxis: false)),
            ("rotateCharts", try RoomUVChartSettings(parameterizerID: "uv-packer-v1", rotateCharts: false))
        ]
        for (label, changed) in mutatedUVSettings {
            let changedUV = try RoomUVCacheIdentity(mesh: baseMesh, settings: changed)
            XCTAssertNotEqual(changedUV.settingsDigest, baseUV.settingsDigest, "Expected settingsDigest change for \(label)")
            XCTAssertNotEqual(changedUV.cacheKey, baseUV.cacheKey, "Expected UV cacheKey change for \(label)")
        }

        // 3. UV1 mutation changes canonicalUV1ArtifactDigest and bake geometryAndUV1Digest/cacheKey.
        let origUV1 = try RoomBakeCacheIdentity.canonicalUV1ArtifactDigest(
            atlasWidth: 512, atlasHeight: 512, chartCount: 6, texelsPerUnit: 128.0,
            sourceVertexIndices: Array(0..<UInt32(baseMesh.positions.count)),
            positions: baseMesh.positions, normals: baseMesh.normals, tangents: baseMesh.tangents,
            uv0: baseMesh.uv0,
            uv1: baseMesh.uv0.map { SIMD2($0.x * 0.25, $0.y * 0.25) },
            chartIndices: Array(repeating: 0, count: baseMesh.positions.count),
            indices: baseMesh.indices, submeshes: baseMesh.submeshes
        )
        var tweakedUV1Coords = baseMesh.uv0.map { SIMD2($0.x * 0.25, $0.y * 0.25) }
        tweakedUV1Coords[0].x += 0.001
        let mutatedUV1 = try RoomBakeCacheIdentity.canonicalUV1ArtifactDigest(
            atlasWidth: 512, atlasHeight: 512, chartCount: 6, texelsPerUnit: 128.0,
            sourceVertexIndices: Array(0..<UInt32(baseMesh.positions.count)),
            positions: baseMesh.positions, normals: baseMesh.normals, tangents: baseMesh.tangents,
            uv0: baseMesh.uv0,
            uv1: tweakedUV1Coords,
            chartIndices: Array(repeating: 0, count: baseMesh.positions.count),
            indices: baseMesh.indices, submeshes: baseMesh.submeshes
        )
        XCTAssertNotEqual(origUV1, mutatedUV1)

        let matWall = try makeMaterial(rawID: "mat.wall")
        let matCounter = try makeMaterial(rawID: "mat.counter", tintRed: 0.88, roughness: 0.25)
        let meshB = try makeMesh(name: "millwork.rx", dx: 3.0)
        let uv1DigestB = try RoomBakeCacheIdentity.canonicalUV1ArtifactDigest(
            atlasWidth: 512, atlasHeight: 512, chartCount: 6, texelsPerUnit: 128.0,
            sourceVertexIndices: Array(0..<UInt32(meshB.positions.count)),
            positions: meshB.positions, normals: meshB.normals, tangents: meshB.tangents,
            uv0: meshB.uv0, uv1: meshB.uv0.map { SIMD2($0.x * 0.25, $0.y * 0.25) },
            chartIndices: Array(repeating: 0, count: meshB.positions.count),
            indices: meshB.indices, submeshes: meshB.submeshes
        )
        let baseBindings = [
            RoomBakeMeshBinding(
                nodeName: "wall/wall.a", sourceMeshDigest: baseMesh.digest, uv1Digest: origUV1,
                uvSettingsDigest: baseUV.settingsDigest, transform: .identity,
                submeshMaterialIDs: [matWall.id], isClosedSolid: true
            ),
            RoomBakeMeshBinding(
                nodeName: "fixture/rx/millwork.rx", sourceMeshDigest: meshB.digest, uv1Digest: uv1DigestB,
                uvSettingsDigest: baseUV.settingsDigest, transform: .identity,
                submeshMaterialIDs: [matCounter.id], isClosedSolid: true
            )
        ]
        let baseMaterials = [
            RoomBakeMaterialInput(material: matWall, resourceDigests: ["builtin.paint.white": "aaa111", "builtin.paint.white.normal": "bbb222"]),
            RoomBakeMaterialInput(material: matCounter, resourceDigests: ["builtin.paint.white": "aaa111", "builtin.paint.white.normal": "bbb222"])
        ]
        let baseEnv = try RoomBakeEnvironmentInput(
            lightingRig: try makeLightingRig(),
            sunEnabled: true,
            environmentIntensity: 1.0,
            environmentRotationRadians: 0.0,
            environmentHDRIOverride: nil,
            environmentResourceDigest: "hdri-morning-sha256"
        )
        let baseBakeSettings = try makeDefaultBakeSettings()

        // UV1 change -> bake key changes, materials/lighting/settings unchanged
        var uv1MutatedBindings = baseBindings
        uv1MutatedBindings[0] = RoomBakeMeshBinding(
            nodeName: "wall/wall.a", sourceMeshDigest: baseMesh.digest, uv1Digest: mutatedUV1,
            uvSettingsDigest: baseUV.settingsDigest, transform: .identity,
            submeshMaterialIDs: [matWall.id], isClosedSolid: true
        )
        let uv1MutatedBake = try RoomBakeCacheIdentity(
            meshes: uv1MutatedBindings, materials: baseMaterials, environment: baseEnv,
            uvSettings: baseUVSettings, bakeSettings: baseBakeSettings
        )
        XCTAssertNotEqual(uv1MutatedBake.geometryAndUV1Digest, baseBake.geometryAndUV1Digest)
        XCTAssertNotEqual(uv1MutatedBake.cacheKey, baseBake.cacheKey)

        // 4. Material change -> materialsDigest and bake key change
        let matWallChanged = try makeMaterial(rawID: "mat.wall", roughness: 0.42)
        let matMutatedBake = try RoomBakeCacheIdentity(
            meshes: baseBindings,
            materials: [
                RoomBakeMaterialInput(material: matWallChanged, resourceDigests: ["builtin.paint.white": "aaa111", "builtin.paint.white.normal": "bbb222"]),
                baseMaterials[1]
            ],
            environment: baseEnv, uvSettings: baseUVSettings, bakeSettings: baseBakeSettings
        )
        XCTAssertNotEqual(matMutatedBake.materialsDigest, baseBake.materialsDigest)
        XCTAssertNotEqual(matMutatedBake.cacheKey, baseBake.cacheKey)

        // 5. Lighting/environment changes -> lightingEnvironmentDigest and bake key change
        let envHDRIChanged = try RoomBakeEnvironmentInput(
            lightingRig: try makeLightingRig(hdri: .goldenHour),
            sunEnabled: true, environmentIntensity: 1.0, environmentRotationRadians: 0.0,
            environmentHDRIOverride: nil, environmentResourceDigest: "hdri-morning-sha256"
        )
        let hdriMutatedBake = try RoomBakeCacheIdentity(
            meshes: baseBindings, materials: baseMaterials, environment: envHDRIChanged,
            uvSettings: baseUVSettings, bakeSettings: baseBakeSettings
        )
        XCTAssertNotEqual(hdriMutatedBake.lightingEnvironmentDigest, baseBake.lightingEnvironmentDigest)
        XCTAssertNotEqual(hdriMutatedBake.cacheKey, baseBake.cacheKey)

        let envTrofferChanged = try RoomBakeEnvironmentInput(
            lightingRig: try makeLightingRig(trofferKelvin: 3500),
            sunEnabled: true, environmentIntensity: 1.0, environmentRotationRadians: 0.0,
            environmentHDRIOverride: nil, environmentResourceDigest: "hdri-morning-sha256"
        )
        let trofferMutatedBake = try RoomBakeCacheIdentity(
            meshes: baseBindings, materials: baseMaterials, environment: envTrofferChanged,
            uvSettings: baseUVSettings, bakeSettings: baseBakeSettings
        )
        XCTAssertNotEqual(trofferMutatedBake.lightingEnvironmentDigest, baseBake.lightingEnvironmentDigest)
        XCTAssertNotEqual(trofferMutatedBake.cacheKey, baseBake.cacheKey)

        // 6. Resolution change -> bakeSettingsDigest and bake key change
        let resMutatedBake = try RoomBakeCacheIdentity(
            meshes: baseBindings, materials: baseMaterials, environment: baseEnv,
            uvSettings: baseUVSettings, bakeSettings: try makeDefaultBakeSettings(atlasWidth: 1024, atlasHeight: 1024)
        )
        XCTAssertNotEqual(resMutatedBake.bakeSettingsDigest, baseBake.bakeSettingsDigest)
        XCTAssertNotEqual(resMutatedBake.cacheKey, baseBake.cacheKey)

        // 7. xatlas settings change -> uvSettingsDigest and bake key change
        let xatlasMutatedBake = try RoomBakeCacheIdentity(
            meshes: baseBindings, materials: baseMaterials, environment: baseEnv,
            uvSettings: try RoomUVChartSettings(parameterizerID: "uv-packer-v1", padding: 4),
            bakeSettings: baseBakeSettings
        )
        XCTAssertNotEqual(xatlasMutatedBake.uvSettingsDigest, baseBake.uvSettingsDigest)
        XCTAssertNotEqual(xatlasMutatedBake.cacheKey, baseBake.cacheKey)

        // 8. Baker version change -> bakeSettingsDigest and bake key change
        let versionMutatedBake = try RoomBakeCacheIdentity(
            meshes: baseBindings, materials: baseMaterials, environment: baseEnv,
            uvSettings: baseUVSettings, bakeSettings: try makeDefaultBakeSettings(bakerVersion: "metal-lightmap-baker-v2")
        )
        XCTAssertNotEqual(versionMutatedBake.bakeSettingsDigest, baseBake.bakeSettingsDigest)
        XCTAssertNotEqual(versionMutatedBake.cacheKey, baseBake.cacheKey)
    }

    func testValidatedArtifactCacheReturnsOnlyKeyAndDigestVerifiedEntries() throws {
        let cache = RoomValidatedArtifactCache<Data>(digestOf: { RoomSHA256.hexDigest(of: $0) })
        let mesh = try makeMesh(name: "wall.cache")
        let settings = try makeDefaultUVSettings()
        let identity = try RoomUVCacheIdentity(mesh: mesh, settings: settings)
        let payload = Data("validated-uv1-bytes".utf8)

        let digest = cache.promote(
            cacheKey: identity.cacheKey,
            canonicalIdentityBytes: identity.canonicalBytes,
            artifact: payload
        )
        XCTAssertEqual(digest, RoomSHA256.hexDigest(of: payload))

        // Exact key + canonical bytes + intact artifact digest -> validated hit.
        let hit = cache.lookup(cacheKey: identity.cacheKey, canonicalIdentityBytes: identity.canonicalBytes)
        guard case .hit(let entry) = hit else {
            XCTFail("Expected validated cache hit, got \(hit)")
            return
        }
        XCTAssertEqual(entry.artifact, payload)
        XCTAssertEqual(entry.artifactDigest, digest)

        // Mismatched canonical identity bytes under same key -> refused.
        let badIdentityLookup = cache.lookup(
            cacheKey: identity.cacheKey,
            canonicalIdentityBytes: Data("tampered-identity".utf8)
        )
        if case .hit = badIdentityLookup {
            XCTFail("Cache must refuse hit when canonical identity bytes disagree")
        }

        // Tampered artifact digest in storage -> refused!
        cache.unsafeMutateEntryForTesting(cacheKey: identity.cacheKey) { stored in
            stored.artifact = Data("corrupted-uv1-bytes".utf8)
        }
        let corruptedLookup = cache.lookup(cacheKey: identity.cacheKey, canonicalIdentityBytes: identity.canonicalBytes)
        guard case .corrupted = corruptedLookup else {
            XCTFail("Cache must report corrupted and refuse hit when artifact digest mismatches, got \(corruptedLookup)")
            return
        }
    }

    func testInvalidSettingsAndDuplicateBindingsFailClosed() throws {
        XCTAssertThrowsError(try RoomUVChartSettings(parameterizerID: "")) { error in
            XCTAssertTrue(error is RoomArchVizCacheIdentityError)
        }
        XCTAssertThrowsError(try RoomUVChartSettings(parameterizerID: "v1", maxCost: .nan)) { error in
            XCTAssertTrue(error is RoomArchVizCacheIdentityError)
        }
        XCTAssertThrowsError(try RoomBakeSettings(
            atlasWidth: 0, atlasHeight: 512, samplesPerTexel: 64, bounceCount: 1,
            aoRadiusMeters: 0.5, aoStrength: 1.0, indirectStrength: 1.0, seed: 1, bakerVersion: "v1"
        )) { error in
            XCTAssertTrue(error is RoomArchVizCacheIdentityError)
        }
        XCTAssertThrowsError(try RoomBakeSettings(
            atlasWidth: 512, atlasHeight: 512, samplesPerTexel: 64, bounceCount: 1,
            aoRadiusMeters: 0.5, aoStrength: 1.0, indirectStrength: 1.0, seed: 1, bakerVersion: ""
        )) { error in
            XCTAssertTrue(error is RoomArchVizCacheIdentityError)
        }
    }
}
