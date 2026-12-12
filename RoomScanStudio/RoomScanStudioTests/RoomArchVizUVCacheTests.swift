import Foundation
import simd
import XCTest
import RoomScanCore
@testable import RoomScanStudio

/// Validates VAL-RENDER-014, VAL-RENDER-015, and VAL-RENDER-016:
/// - xatlas UV1 generation on real Milestone 2 static shell and millwork meshes
/// - Independent UV1 coordinate bounds, source position/UV0 preservation, index/triangle preservation,
///   positive area, and 2D triangle overlap validation within declared epsilons
/// - UV1 PNG chart visualization attachments and JSON validation reports
/// - Invalid-input, wrapper-failure, and allocation-failure fault matrix with zero cache poisoning
/// - Deterministic UV and Bake cache identity across process order, irrelevant UI/camera/ghost state,
///   complete mutation invalidation matrix, and validated hit/corruption refusal (memory + disk)
final class RoomArchVizUVCacheTests: XCTestCase {
    private func id(_ raw: String) throws -> RoomArchitecturalIdentifier {
        try RoomArchitecturalIdentifier(validating: raw)
    }

    private func makeMaterial(
        _ rawID: String,
        name: String,
        albedoResource: String,
        normalResource: String? = nil,
        roughnessResource: String? = nil,
        tint: RoomPBRColor = RoomPBRColor(red: 1, green: 1, blue: 1),
        roughness: Double = 0.6,
        metallic: Double = 0.0,
        transmissionAmount: Double = 0.0,
        emissionNits: Double = 0.0
    ) throws -> RoomPBRMaterial {
        let catalog = try ArchVizResourceCatalog(bundle: .main)
        let record = try catalog.record(for: albedoResource)
        let uvScale = RoomArchitecturalUVScale(
            widthMeters: record.physicalScale.widthMeters ?? RoomArchitecturalResourceRepeat.fourFootRepeat.widthMeters,
            heightMeters: record.physicalScale.heightMeters ?? RoomArchitecturalResourceRepeat.fourFootRepeat.heightMeters
        )
        return RoomPBRMaterial(
            id: try id(rawID),
            displayName: name,
            uvScale: uvScale,
            albedoResourceID: try id(albedoResource),
            baseColorTint: tint,
            normal: RoomPBRNormalChannel(
                strength: normalResource == nil ? 0.0 : 1.0,
                mapResourceID: try normalResource.map { try id($0) }
            ),
            roughness: RoomPBRScalarChannel(
                factor: roughness,
                mapResourceID: try roughnessResource.map { try id($0) }
            ),
            metallic: RoomPBRScalarChannel(factor: metallic, mapResourceID: nil),
            opacity: 1.0,
            transmission: RoomPBRTransmission(indexOfRefraction: 1.52, amount: transmissionAmount, roughness: 0.0),
            emission: RoomPBREmission(color: RoomPBRColor(red: 1, green: 0.98, blue: 0.95), intensityNits: emissionNits, mapResourceID: nil)
        )
    }

    private func makeFixture(
        _ rawID: String,
        fixtureID: RoomPharmacyFixtureID,
        x: Double,
        z: Double,
        rotation: Double = 0.0,
        materialForSlot: (RoomPharmacyMaterialSlot) throws -> RoomArchitecturalIdentifier
    ) throws -> RoomPlacedFixture {
        let entry = RoomPharmacyFixtureCatalog.entry(for: fixtureID)
        let assignments = try entry.materialSlots.map { slot in
            RoomPharmacyMaterialAssignment(slot: slot, materialID: try materialForSlot(slot))
        }
        return try RoomPlacedFixture(
            id: try id(rawID),
            fixtureID: fixtureID,
            placement: RoomPlacedFixturePlacement(
                center: RoomArchitecturalPlanPoint(x: x, z: z),
                elevationMeters: 0.0,
                rotationRadians: rotation
            ),
            variant: entry.defaultVariant,
            materialAssignments: assignments
        )
    }

    private func makePharmacyScene(
        wallRoughness: Double = 0.90,
        hdri: RoomHDRI = .morning,
        sunAzimuth: Double = 210.0,
        sunElevation: Double = 36.0,
        lightingPreset: RoomLightingPreset = .rxClinical,
        rxCounterX: Double = 4.5,
        materialDisplayName: String = "Matte Pure White"
    ) throws -> RoomArchitecturalScene {
        let width = 6.096
        let depth = 4.8768
        let height = 2.7432
        let thickness = try RoomArchitecturalWallThickness.interior.meters()

        let floorMat = try makeMaterial(
            "mat.floor.oak",
            name: "Light Oak LVP",
            albedoResource: "builtin.floor.lvp-light-oak",
            normalResource: "builtin.floor.lvp-light-oak.normal",
            roughnessResource: "builtin.floor.lvp-light-oak.roughness",
            roughness: 0.75
        )
        let wallWhiteMat = try makeMaterial(
            "mat.wall.white",
            name: materialDisplayName,
            albedoResource: "builtin.paint.white",
            normalResource: "builtin.paint.white.normal",
            roughnessResource: "builtin.paint.white.roughness",
            roughness: wallRoughness
        )
        let ceilingMat = try makeMaterial(
            "mat.ceiling.act",
            name: "Fissured ACT",
            albedoResource: "builtin.ceiling.fissured-2x4",
            normalResource: "builtin.ceiling.fissured-2x4.normal",
            roughnessResource: "builtin.ceiling.fissured-2x4.roughness",
            roughness: 0.95
        )
        let metalMat = try makeMaterial(
            "mat.metal.stainless",
            name: "Brushed Stainless",
            albedoResource: "builtin.metal.satin",
            normalResource: "builtin.metal.satin.normal",
            roughnessResource: "builtin.metal.satin.roughness",
            roughness: 0.22,
            metallic: 0.90
        )
        let woodMat = try makeMaterial(
            "mat.millwork.maple",
            name: "Natural Maple",
            albedoResource: "builtin.wood.maple",
            normalResource: "builtin.wood.maple.normal",
            roughnessResource: "builtin.wood.maple.roughness",
            roughness: 0.55
        )
        let counterMat = try makeMaterial(
            "mat.counter.quartz",
            name: "Quartz Countertop",
            albedoResource: "builtin.countertop.quartz-proxy-marble",
            normalResource: "builtin.countertop.quartz-proxy-marble.normal",
            roughnessResource: "builtin.countertop.quartz-proxy-marble.roughness",
            roughness: 0.25
        )
        let clearGlassMat = try makeMaterial(
            "mat.opening.glass",
            name: "Storefront Clear Glass",
            albedoResource: "builtin.glass.clear",
            roughness: 0.05,
            transmissionAmount: 0.95
        )

        var canonicalDefaults = try RoomArchitecturalMaterialCompatibility.canonicalMaterials()
        canonicalDefaults.removeAll { $0.id == clearGlassMat.id }
        let materials = [floorMat, wallWhiteMat, ceilingMat, metalMat, woodMat, counterMat, clearGlassMat] + canonicalDefaults

        let corners: [(String, Double, Double)] = [
            ("node.sw", 0, 0),
            ("node.se", width, 0),
            ("node.ne", width, depth),
            ("node.nw", 0, depth)
        ]
        let nodes = try corners.map {
            RoomArchitecturalFloorNode(id: try id($0.0), position: RoomArchitecturalPlanPoint(x: $0.1, z: $0.2))
        }
        let walls = try [
            RoomArchitecturalWall(
                id: id("wall.south"), startNodeID: id("node.sw"), endNodeID: id("node.se"),
                baseElevationMeters: 0, heightMeters: height, thicknessMeters: thickness,
                startJoin: .miter, endJoin: .miter,
                leftFaceMaterialID: wallWhiteMat.id, rightFaceMaterialID: wallWhiteMat.id, coveBase: nil
            ),
            RoomArchitecturalWall(
                id: id("wall.east"), startNodeID: id("node.se"), endNodeID: id("node.ne"),
                baseElevationMeters: 0, heightMeters: height, thicknessMeters: thickness,
                startJoin: .miter, endJoin: .miter,
                leftFaceMaterialID: wallWhiteMat.id, rightFaceMaterialID: wallWhiteMat.id, coveBase: nil
            ),
            RoomArchitecturalWall(
                id: id("wall.north"), startNodeID: id("node.ne"), endNodeID: id("node.nw"),
                baseElevationMeters: 0, heightMeters: height, thicknessMeters: thickness,
                startJoin: .miter, endJoin: .miter,
                leftFaceMaterialID: wallWhiteMat.id, rightFaceMaterialID: wallWhiteMat.id, coveBase: nil
            ),
            RoomArchitecturalWall(
                id: id("wall.west"), startNodeID: id("node.nw"), endNodeID: id("node.sw"),
                baseElevationMeters: 0, heightMeters: height, thicknessMeters: thickness,
                startJoin: .miter, endJoin: .miter,
                leftFaceMaterialID: wallWhiteMat.id, rightFaceMaterialID: wallWhiteMat.id, coveBase: nil
            )
        ]
        let storefrontOpening = try RoomWallOpening(
            id: id("opening.storefront.south"),
            hostWallID: id("wall.south"),
            startOffsetMeters: 0.65,
            widthMeters: 2.80,
            sillHeightMeters: 0.0,
            headHeightMeters: 2.35,
            ledgeDepthMeters: 0.0,
            kind: .storefront(
                RoomStorefrontSpecification(
                    frame: .aluminumStorefront,
                    glazing: .clear,
                    mullionSpacingMeters: 1.40,
                    transomHeightMeters: 2.0
                )
            )
        )
        let footprint = RoomArchitecturalFootprint(
            polygonCorners: corners.map { RoomArchitecturalPlanPoint(x: $0.1, z: $0.2) },
            holes: []
        )
        let slab = try RoomArchitecturalSlab(
            id: id("slab.floor"),
            footprint: footprint,
            elevationMeters: 0,
            thicknessMeters: 0.15,
            materialID: floorMat.id
        )
        let ceiling = RoomArchitecturalCeiling(
            id: try id("ceiling.main"),
            variant: .actTwoByFour,
            footprint: footprint,
            elevationMeters: height,
            gridPitch: .twoByFour,
            materialID: ceilingMat.id
        )

        let rxCounter = try makeFixture("fix.rx.counter", fixtureID: .rxCounter, x: rxCounterX, z: 1.2) { slot in
            switch slot {
            case .counterTop, .accessibleTop: return counterMat.id
            case .glass: return clearGlassMat.id
            case .hardware: return metalMat.id
            default: return woodMat.id
            }
        }
        let consultation = try makeFixture("fix.rx.consult", fixtureID: .rxConsultation, x: 1.2, z: 3.6) { slot in
            switch slot {
            case .glass: return clearGlassMat.id
            case .counterTop: return counterMat.id
            case .frame, .hardware: return metalMat.id
            default: return woodMat.id
            }
        }

        let rig = RoomLightingRig(
            daylight: RoomDaylightSettings(hdri: hdri, sunAzimuthDegrees: sunAzimuth, sunElevationDegrees: sunElevation),
            troffers: [],
            strips: [],
            pendants: []
        )

        let scene = try RoomArchitecturalScene(
            sceneID: try id("scene.pharmacy.uvcache"),
            planning: RoomArchitecturalPlanningMetadata(authoringSource: .dimensions, note: "UV1 and cache validation scene"),
            materials: materials,
            floorNodes: nodes,
            walls: walls,
            wallOpenings: [storefrontOpening],
            slabs: [slab],
            ceilings: [ceiling],
            soffits: [],
            columns: [],
            chases: [],
            fixtures: [rxCounter, consultation],
            lightingRig: rig
        )
        return try RoomLightingAutoLayout.applyingPreset(lightingPreset, to: scene)
    }

    private func makeValidUnitBoxInput(name: String = "unit-box") throws -> ArchVizUVMeshInput {
        let box = try RoomNeutralMeshBuilder.box(
            name: name,
            materialSlot: 0,
            min: SIMD3(0, 0, 0),
            max: SIMD3(1, 1, 1)
        )
        return ArchVizUVMeshInput(box)
    }

    // MARK: - VAL-RENDER-014: Valid, non-overlapping UV1 on Milestone 2 static shell and millwork meshes

    func testStaticShellAndMillworkMeshesProduceValidNonOverlappingUV1AndPreserveAttributes() throws {
        let scene = try makePharmacyScene()
        let neutralScene = try RoomNeutralSceneGenerator.generate(scene)
        let service = ArchVizUVCacheService()
        let options = ArchVizUVParameterizationOptions(resolution: 512, padding: 2)

        // Select representative Milestone 2 static shell meshes (wall with opening cutout + floor slab)
        // and millwork meshes (stepped Rx counter + consultation booth components).
        var shellMeshes: [(nodeName: String, mesh: RoomNeutralMesh)] = []
        var millworkMeshes: [(nodeName: String, mesh: RoomNeutralMesh)] = []

        for node in neutralScene.nodes {
            let entry = neutralScene.meshes[node.meshIndex]
            switch entry.kind {
            case .wall:
                if node.name.contains("wall.south") || shellMeshes.count < 2 {
                    shellMeshes.append((node.name, entry.mesh))
                }
            case .shell(.slab):
                shellMeshes.append((node.name, entry.mesh))
            case .fixture(let fixID, _):
                if fixID.rawValue == "fix.rx.counter" || fixID.rawValue == "fix.rx.consult" {
                    millworkMeshes.append((node.name, entry.mesh))
                }
            default:
                break
            }
        }

        XCTAssertFalse(shellMeshes.isEmpty, "Expected Milestone 2 static shell meshes")
        XCTAssertFalse(millworkMeshes.isEmpty, "Expected Milestone 2 millwork meshes")

        var reports: [ArchVizUVValidationReport] = []
        var attachedShellPNG = false
        var attachedMillworkPNG = false

        for (category, group) in [("shell", shellMeshes), ("millwork", millworkMeshes)] {
            for (nodeName, mesh) in group {
                let result = try service.parameterize(mesh, options: options)
                let report = result.validationReport
                reports.append(report)

                XCTAssertTrue(
                    report.isValid,
                    "UV1 validation failed for \(category) mesh \(nodeName): \(report.violations)"
                )
                XCTAssertEqual(report.triangleCount, mesh.triangleCount)
                XCTAssertGreaterThan(report.chartCount, 0)
                XCTAssertGreaterThan(report.minTriangleUVArea, 0.0, "Zero-area UV1 triangle in \(nodeName)")
                XCTAssertGreaterThan(report.totalUVArea, 0.0)
                XCTAssertEqual(report.overlapPairCount, 0, "Unexpected UV1 overlap in \(nodeName): \(report.overlappingPairs)")
                XCTAssertLessThanOrEqual(report.maxObservedOverlapPenetration, ArchVizUVValidator.overlapEpsilon)
                XCTAssertGreaterThanOrEqual(report.minU, -ArchVizUVValidator.uvRangeTolerance)
                XCTAssertLessThanOrEqual(report.maxU, 1.0 + ArchVizUVValidator.uvRangeTolerance)
                XCTAssertGreaterThanOrEqual(report.minV, -ArchVizUVValidator.uvRangeTolerance)
                XCTAssertLessThanOrEqual(report.maxV, 1.0 + ArchVizUVValidator.uvRangeTolerance)
                XCTAssertLessThanOrEqual(report.maxPositionError, ArchVizUVValidator.sourceAttributeTolerance)
                XCTAssertLessThanOrEqual(report.maxUV0Error, ArchVizUVValidator.sourceAttributeTolerance)
                XCTAssertEqual(result.mesh.inputDigest.count, 64)
                XCTAssertEqual(result.mesh.settingsDigest.count, 64)
                XCTAssertEqual(result.mesh.uvCacheKey.count, 64)
                XCTAssertEqual(result.mesh.artifactDigest.count, 64)

                // Attach real UV1 PNG visualizations for representative shell and millwork meshes.
                if category == "shell" && !attachedShellPNG && nodeName.contains("wall.south") {
                    let png = try ArchVizUVVisualizationRenderer.renderPNG(mesh: result.mesh, size: 1024)
                    let decoded = try ArchVizImageCodecAndAnalysis.decodeImage(png)
                    XCTAssertEqual(decoded.width, 1024)
                    XCTAssertEqual(decoded.height, 1024)
                    attachEvidence(png, name: "val-render-014-uv1-shell-\(mesh.name)", ext: "png", uti: "public.png")
                    attachedShellPNG = true
                }
                if category == "millwork" && !attachedMillworkPNG && result.mesh.triangleCount >= 12 {
                    let png = try ArchVizUVVisualizationRenderer.renderPNG(mesh: result.mesh, size: 1024)
                    let decoded = try ArchVizImageCodecAndAnalysis.decodeImage(png)
                    XCTAssertEqual(decoded.width, 1024)
                    XCTAssertEqual(decoded.height, 1024)
                    attachEvidence(png, name: "val-render-014-uv1-millwork-\(mesh.name)", ext: "png", uti: "public.png")
                    attachedMillworkPNG = true
                }
            }
        }

        XCTAssertTrue(attachedShellPNG, "Expected shell UV1 visualization attachment")
        XCTAssertTrue(attachedMillworkPNG, "Expected millwork UV1 visualization attachment")

        let reportEncoder = JSONEncoder()
        reportEncoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let reportData = try reportEncoder.encode(reports)
        attachEvidence(reportData, name: "val-render-014-uv1-validation-report", ext: "json", uti: "public.json")
    }

    private func attachEvidence(_ data: Data, name: String, ext: String, uti: String) {
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: uti)
        attachment.name = "\(name).\(ext)"
        attachment.lifetime = .keepAlways
        add(attachment)

        if let dir = ProcessInfo.processInfo.environment["ARCHVIZ_RENDER_EVIDENCE_DIR"], !dir.isEmpty {
            let folder = URL(fileURLWithPath: dir, isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let fileURL = folder.appendingPathComponent("\(name).\(ext)")
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    func testIndependentUVOverlapAndAttributeCheckerRejectsBadChartsAndAcceptsSharedBoundary() throws {
        // Two triangles forming a unit quad in 3D with non-degenerate areas.
        let positions: [SIMD3<Double>] = [
            SIMD3(0, 0, 0), SIMD3(1, 0, 0), SIMD3(1, 1, 0), SIMD3(0, 1, 0)
        ]
        let normals = Array(repeating: SIMD3<Double>(0, 0, 1), count: 4)
        let tangents = Array(repeating: SIMD4<Double>(1, 0, 0, 1), count: 4)
        let uv0: [SIMD2<Double>] = [SIMD2(0, 0), SIMD2(1, 0), SIMD2(1, 1), SIMD2(0, 1)]
        let indices: [UInt32] = [0, 1, 2, 0, 2, 3]
        let submeshes = [RoomNeutralSubmesh(materialSlot: 0, indexStart: 0, indexCount: 6)]
        let source = ArchVizUVMeshInput(
            name: "checker-quad",
            positions: positions,
            normals: normals,
            tangents: tangents,
            uv0: uv0,
            indices: indices,
            submeshes: submeshes
        )
        let options = ArchVizUVParameterizationOptions(resolution: 256, padding: 2)
        let settings = try options.canonicalChartSettings()
        let identity = try RoomUVCacheIdentity(
            meshName: source.name, positions: positions, normals: normals, tangents: tangents,
            uv0: uv0, indices: indices, submeshes: submeshes, settings: settings
        )

        func makeSyntheticOutput(
            outPositions: [SIMD3<Double>] = positions,
            outUV0: [SIMD2<Double>] = uv0,
            uv1: [SIMD2<Double>],
            outIndices: [UInt32] = indices
        ) throws -> ArchVizUVParameterizedMesh {
            let xrefs = Array(0..<UInt32(outPositions.count))
            let charts = Array(repeating: Int32(0), count: outPositions.count)
            let artifactDigest = try RoomBakeCacheIdentity.canonicalUV1ArtifactDigest(
                atlasWidth: 256, atlasHeight: 256, chartCount: 1, texelsPerUnit: 256.0,
                sourceVertexIndices: xrefs, positions: outPositions, normals: Array(repeating: normals[0], count: outPositions.count),
                tangents: Array(repeating: tangents[0], count: outPositions.count),
                uv0: outUV0, uv1: uv1, chartIndices: charts, indices: outIndices, submeshes: submeshes
            )
            return ArchVizUVParameterizedMesh(
                meshName: source.name,
                sourceMeshDigest: identity.inputDigest,
                atlasWidth: 256,
                atlasHeight: 256,
                atlasCount: 1,
                chartCount: 1,
                texelsPerUnit: 256.0,
                sourceVertexIndices: xrefs,
                positions: outPositions,
                normals: Array(repeating: normals[0], count: outPositions.count),
                tangents: Array(repeating: tangents[0], count: outPositions.count),
                uv0: outUV0,
                uv1: uv1,
                chartIndices: charts,
                indices: outIndices,
                submeshes: submeshes,
                inputDigest: identity.inputDigest,
                settingsDigest: identity.settingsDigest,
                uvCacheKey: identity.cacheKey,
                artifactDigest: artifactDigest
            )
        }

        // Control 1: Shared boundary edge along diagonal (0.1,0.1)-(0.9,0.9) -> valid, 0 overlaps.
        let cleanUV1: [SIMD2<Double>] = [SIMD2(0.1, 0.1), SIMD2(0.9, 0.1), SIMD2(0.9, 0.9), SIMD2(0.1, 0.9)]
        let cleanReport = ArchVizUVValidator.validate(try makeSyntheticOutput(uv1: cleanUV1), against: source, options: options)
        XCTAssertTrue(cleanReport.isValid, "Expected valid shared-edge quad, got \(cleanReport.violations)")
        XCTAssertEqual(cleanReport.overlapPairCount, 0)

        // Control 2: Two separate triangles overlapping by 0.05 (> 1e-5) -> MUST FAIL.
        let overlapPositions: [SIMD3<Double>] = [
            positions[0], positions[1], positions[2],
            positions[0], positions[2], positions[3]
        ]
        let overlapUV0: [SIMD2<Double>] = [uv0[0], uv0[1], uv0[2], uv0[0], uv0[2], uv0[3]]
        let overlapXrefs: [UInt32] = [0, 1, 2, 0, 2, 3]
        let overlapUV1: [SIMD2<Double>] = [
            SIMD2(0.10, 0.10), SIMD2(0.60, 0.10), SIMD2(0.60, 0.60),
            SIMD2(0.20, 0.15), SIMD2(0.70, 0.60), SIMD2(0.20, 0.60)
        ]
        let overlapOutIndices: [UInt32] = [0, 1, 2, 3, 4, 5]
        let overlapDigest = try RoomBakeCacheIdentity.canonicalUV1ArtifactDigest(
            atlasWidth: 256, atlasHeight: 256, chartCount: 2, texelsPerUnit: 256.0,
            sourceVertexIndices: overlapXrefs, positions: overlapPositions,
            normals: Array(repeating: normals[0], count: 6),
            tangents: Array(repeating: tangents[0], count: 6),
            uv0: overlapUV0, uv1: overlapUV1, chartIndices: [0, 0, 0, 1, 1, 1],
            indices: overlapOutIndices, submeshes: submeshes
        )
        let overlappingMesh = ArchVizUVParameterizedMesh(
            meshName: source.name, sourceMeshDigest: identity.inputDigest,
            atlasWidth: 256, atlasHeight: 256, atlasCount: 1, chartCount: 2, texelsPerUnit: 256.0,
            sourceVertexIndices: overlapXrefs, positions: overlapPositions,
            normals: Array(repeating: normals[0], count: 6),
            tangents: Array(repeating: tangents[0], count: 6),
            uv0: overlapUV0, uv1: overlapUV1, chartIndices: [0, 0, 0, 1, 1, 1],
            indices: overlapOutIndices, submeshes: submeshes,
            inputDigest: identity.inputDigest, settingsDigest: identity.settingsDigest,
            uvCacheKey: identity.cacheKey, artifactDigest: overlapDigest
        )
        let overlapReport = ArchVizUVValidator.validate(overlappingMesh, against: source, options: options)
        XCTAssertFalse(overlapReport.isValid)
        XCTAssertEqual(overlapReport.overlapPairCount, 1)
        XCTAssertGreaterThan(overlapReport.maxObservedOverlapPenetration, ArchVizUVValidator.overlapEpsilon)

        // Control 3: UV1 outside [0, 1] by 2e-6 (> 1e-6) -> MUST FAIL.
        var outOfRangeUV1 = cleanUV1
        outOfRangeUV1[2] = SIMD2(1.0 + 2e-6, 0.9)
        let rangeReport = ArchVizUVValidator.validate(try makeSyntheticOutput(uv1: outOfRangeUV1), against: source, options: options)
        XCTAssertFalse(rangeReport.isValid)

        // Control 4: Position drifted by 2e-6 (> 1e-6) -> MUST FAIL.
        var driftedPos = positions
        driftedPos[0].x += 2e-6
        let posDriftReport = ArchVizUVValidator.validate(try makeSyntheticOutput(outPositions: driftedPos, uv1: cleanUV1), against: source, options: options)
        XCTAssertFalse(posDriftReport.isValid)

        // Control 5: UV0 drifted by 2e-6 (> 1e-6) -> MUST FAIL.
        var driftedUV0 = uv0
        driftedUV0[1].y += 2e-6
        let uv0DriftReport = ArchVizUVValidator.validate(try makeSyntheticOutput(outUV0: driftedUV0, uv1: cleanUV1), against: source, options: options)
        XCTAssertFalse(uv0DriftReport.isValid)

        // Control 6: Zero-area UV1 triangle -> MUST FAIL.
        let collapsedUV1: [SIMD2<Double>] = [SIMD2(0.2, 0.2), SIMD2(0.4, 0.4), SIMD2(0.6, 0.6), SIMD2(0.1, 0.9)]
        let zeroAreaReport = ArchVizUVValidator.validate(try makeSyntheticOutput(uv1: collapsedUV1), against: source, options: options)
        XCTAssertFalse(zeroAreaReport.isValid)
    }

    // MARK: - VAL-RENDER-015: Invalid UV input, wrapper failure, and allocation failure cannot poison the cache

    func testInvalidInputsWrapperAndAllocationFailuresReturnTypedFaultsWithoutPoisoningCache() throws {
        let validBox = try makeValidUnitBoxInput(name: "prior-valid-shell")
        let options = ArchVizUVParameterizationOptions(resolution: 256, padding: 2)
        let service = ArchVizUVCacheService()

        // Seed cache with one valid entry and snapshot its exact state digest.
        let seeded = try service.parameterize(validBox, options: options)
        XCTAssertFalse(seeded.wasCacheHit)
        XCTAssertEqual(service.entryCount, 1)
        let digestBefore = service.cacheStateDigest

        // Build all invalid-input cases required by VAL-RENDER-015.
        let validN = SIMD3<Double>(0, 0, 1)
        let validT = SIMD4<Double>(1, 0, 0, 1)
        let singleSubmesh = [RoomNeutralSubmesh(materialSlot: 0, indexStart: 0, indexCount: 3)]

        let invalidInputs: [(label: String, input: ArchVizUVMeshInput)] = [
            ("empty-geometry", ArchVizUVMeshInput(
                name: "bad-empty", positions: [], normals: [], tangents: [], uv0: [], indices: [], submeshes: []
            )),
            ("zero-area-repeated-index", ArchVizUVMeshInput(
                name: "bad-zero-area-idx",
                positions: [SIMD3(0, 0, 0), SIMD3(1, 0, 0), SIMD3(0, 1, 0)],
                normals: [validN, validN, validN],
                tangents: [validT, validT, validT],
                uv0: [SIMD2(0, 0), SIMD2(1, 0), SIMD2(0, 1)],
                indices: [0, 0, 1],
                submeshes: singleSubmesh
            )),
            ("zero-area-collinear", ArchVizUVMeshInput(
                name: "bad-zero-area-collinear",
                positions: [SIMD3(0, 0, 0), SIMD3(1, 0, 0), SIMD3(2, 0, 0)],
                normals: [validN, validN, validN],
                tangents: [validT, validT, validT],
                uv0: [SIMD2(0, 0), SIMD2(0.5, 0), SIMD2(1, 0)],
                indices: [0, 1, 2],
                submeshes: singleSubmesh
            )),
            ("nan-position", ArchVizUVMeshInput(
                name: "bad-nan-pos",
                positions: [SIMD3(.nan, 0, 0), SIMD3(1, 0, 0), SIMD3(0, 1, 0)],
                normals: [validN, validN, validN],
                tangents: [validT, validT, validT],
                uv0: [SIMD2(0, 0), SIMD2(1, 0), SIMD2(0, 1)],
                indices: [0, 1, 2],
                submeshes: singleSubmesh
            )),
            ("inf-position", ArchVizUVMeshInput(
                name: "bad-inf-pos",
                positions: [SIMD3(.infinity, 0, 0), SIMD3(1, 0, 0), SIMD3(0, 1, 0)],
                normals: [validN, validN, validN],
                tangents: [validT, validT, validT],
                uv0: [SIMD2(0, 0), SIMD2(1, 0), SIMD2(0, 1)],
                indices: [0, 1, 2],
                submeshes: singleSubmesh
            )),
            ("nan-uv0", ArchVizUVMeshInput(
                name: "bad-nan-uv0",
                positions: [SIMD3(0, 0, 0), SIMD3(1, 0, 0), SIMD3(0, 1, 0)],
                normals: [validN, validN, validN],
                tangents: [validT, validT, validT],
                uv0: [SIMD2(.nan, 0), SIMD2(1, 0), SIMD2(0, 1)],
                indices: [0, 1, 2],
                submeshes: singleSubmesh
            )),
            ("inf-uv0", ArchVizUVMeshInput(
                name: "bad-inf-uv0",
                positions: [SIMD3(0, 0, 0), SIMD3(1, 0, 0), SIMD3(0, 1, 0)],
                normals: [validN, validN, validN],
                tangents: [validT, validT, validT],
                uv0: [SIMD2(0, -.infinity), SIMD2(1, 0), SIMD2(0, 1)],
                indices: [0, 1, 2],
                submeshes: singleSubmesh
            )),
            ("out-of-range-index", ArchVizUVMeshInput(
                name: "bad-oob-index",
                positions: [SIMD3(0, 0, 0), SIMD3(1, 0, 0), SIMD3(0, 1, 0)],
                normals: [validN, validN, validN],
                tangents: [validT, validT, validT],
                uv0: [SIMD2(0, 0), SIMD2(1, 0), SIMD2(0, 1)],
                indices: [0, 1, 99],
                submeshes: singleSubmesh
            )),
            ("non-multiple-of-3-indices", ArchVizUVMeshInput(
                name: "bad-index-count",
                positions: [SIMD3(0, 0, 0), SIMD3(1, 0, 0), SIMD3(0, 1, 0)],
                normals: [validN, validN, validN],
                tangents: [validT, validT, validT],
                uv0: [SIMD2(0, 0), SIMD2(1, 0), SIMD2(0, 1)],
                indices: [0, 1],
                submeshes: []
            )),
            ("inconsistent-normals-count", ArchVizUVMeshInput(
                name: "bad-attr-normals",
                positions: [SIMD3(0, 0, 0), SIMD3(1, 0, 0), SIMD3(0, 1, 0)],
                normals: [validN, validN],
                tangents: [validT, validT, validT],
                uv0: [SIMD2(0, 0), SIMD2(1, 0), SIMD2(0, 1)],
                indices: [0, 1, 2],
                submeshes: singleSubmesh
            )),
            ("inconsistent-uv0-count", ArchVizUVMeshInput(
                name: "bad-attr-uv0",
                positions: [SIMD3(0, 0, 0), SIMD3(1, 0, 0), SIMD3(0, 1, 0)],
                normals: [validN, validN, validN],
                tangents: [validT, validT, validT],
                uv0: [SIMD2(0, 0)],
                indices: [0, 1, 2],
                submeshes: singleSubmesh
            ))
        ]

        for (label, badInput) in invalidInputs {
            var returnedOutput: ArchVizUVCacheResult?
            XCTAssertThrowsError(try { returnedOutput = try service.parameterize(badInput, options: options) }()) { error in
                guard case .invalidMeshInput = error as? ArchVizRenderFault else {
                    XCTFail("Expected .invalidMeshInput for \(label), got \(error)")
                    return
                }
            }
            XCTAssertNil(returnedOutput, "Must not return fabricated UV output for \(label)")
            XCTAssertEqual(service.entryCount, 1, "Invalid input \(label) must not promote a cache entry")
            XCTAssertEqual(service.cacheStateDigest, digestBefore, "Invalid input \(label) mutated prior cache state")
        }

        // Test wrapper and allocation failures through seeded caches using a distinct valid mesh.
        let secondBox = try makeValidUnitBoxInput(name: "fault-target-mesh")
        let wrapperFaultCases: [(String, RoomXAtlasUVAdapter.InjectedFault, (ArchVizRenderFault) -> Bool)] = [
            ("atlasCreateNull", .atlasCreateNull, { if case .uvAllocationFailed = $0 { return true }; return false }),
            ("outputAllocationFailure", .outputAllocationFailure, { if case .uvAllocationFailed = $0 { return true }; return false }),
            ("addMeshFailure", .addMeshFailure, { if case .uvParameterizationFailed = $0 { return true }; return false }),
            ("emptyOutput", .emptyOutput, { if case .uvOutputValidationFailed = $0 { return true }; return false }),
            ("nonFiniteOutput", .nonFiniteOutput, { if case .uvOutputValidationFailed = $0 { return true }; return false }),
            ("cancelled", .cancelled, { if case .uvParameterizationCancelled = $0 { return true }; return false }),
            ("cppException", .cppException, { if case .uvParameterizationFailed = $0 { return true }; return false })
        ]

        for (label, injected, matchesExpected) in wrapperFaultCases {
            let faultService = ArchVizUVCacheService(parameterizer: RoomXAtlasUVAdapter(faultInjection: injected))
            let beforeFaultDigest = faultService.cacheStateDigest
            var output: ArchVizUVCacheResult?
            XCTAssertThrowsError(try { output = try faultService.parameterize(secondBox, options: options) }()) { error in
                guard let fault = error as? ArchVizRenderFault, matchesExpected(fault) else {
                    XCTFail("Unexpected fault for \(label): \(error)")
                    return
                }
            }
            XCTAssertNil(output)
            XCTAssertEqual(faultService.entryCount, 0, "Fault \(label) must promote no cache entry")
            XCTAssertEqual(faultService.cacheStateDigest, beforeFaultDigest)
        }

        // Test cache-promotion allocation failure leaves cache unpoisoned.
        let allocFaultService = ArchVizUVCacheService(faultInjection: .cachePromotionAllocationFailed)
        let beforeAllocDigest = allocFaultService.cacheStateDigest
        XCTAssertThrowsError(try allocFaultService.parameterize(secondBox, options: options)) { error in
            XCTAssertEqual(error as? ArchVizRenderFault, .uvAllocationFailed(meshName: secondBox.name))
        }
        XCTAssertEqual(allocFaultService.entryCount, 0)
        XCTAssertEqual(allocFaultService.cacheStateDigest, beforeAllocDigest)

        // Prior valid entry in main service must still hit intact with identical artifact digest.
        let hitAfterFaults = try service.parameterize(validBox, options: options)
        XCTAssertTrue(hitAfterFaults.wasCacheHit)
        XCTAssertEqual(hitAfterFaults.mesh.artifactDigest, seeded.mesh.artifactDigest)
        XCTAssertEqual(service.cacheStateDigest, digestBefore)
    }

    // MARK: - VAL-RENDER-016: Complete deterministic UV & Bake cache identity, mutation matrix, and digest-validated hits

    func testSnapshotIntegratedBakeAndUVCacheIdentityAndValidatedDiskMemoryHits() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("archviz-uvcache-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let diskCache = try ArchVizUVDiskCache(rootDirectory: tempDir)
        let uvService = ArchVizUVCacheService(diskCache: diskCache)
        let uvOptions = ArchVizUVParameterizationOptions(resolution: 256, padding: 2)
        let bakeSettings = try RoomBakeSettings(
            atlasWidth: 512,
            atlasHeight: 512,
            samplesPerTexel: 64,
            bounceCount: 2,
            aoRadiusMeters: 0.75,
            aoStrength: 1.0,
            indirectStrength: 1.0,
            seed: 42,
            bakerVersion: "metal-lightmap-baker-v1"
        )

        let baseScene = try makePharmacyScene()
        let cameraA = try ArchVizRenderCamera(
            position: SIMD3(1.5, 1.6, 4.2),
            target: SIMD3(4.0, 1.1, 1.5),
            focalLengthMillimeters: 28.0,
            verticalCorrection: .twoPoint
        )
        let cameraB = try ArchVizRenderCamera(
            position: SIMD3(5.0, 1.5, 3.8),
            target: SIMD3(1.2, 1.0, 1.0),
            focalLengthMillimeters: 35.0,
            verticalCorrection: .none
        )

        // Two snapshots of the SAME scene differing only in irrelevant camera, tone-map, exposure,
        // ghost underlay, viewport/offline purpose, and material displayName.
        let snapshotA = try ArchVizRenderSnapshotBuilder.makeSnapshot(
            from: baseScene,
            headRevisionID: "rev-001",
            purpose: .viewport,
            camera: cameraA,
            toneMapping: .agx,
            exposureEV: 0.0
        )
        let renamedUIScene = try makePharmacyScene(materialDisplayName: "Different UI Display Name Only")
        let snapshotB = try ArchVizRenderSnapshotBuilder.makeSnapshot(
            from: renamedUIScene,
            headRevisionID: "rev-001",
            purpose: .offlineFinalRender,
            camera: cameraB,
            toneMapping: .aces,
            exposureEV: 1.25,
            ghostUnderlay: try ArchVizGhostUnderlaySettings(isVisible: true, opacity: 0.50, mesh: nil)
        )

        let uvResultsA = try uvService.parameterizeScene(snapshotA, options: uvOptions)
        let invocationsAfterFirstPass = uvService.parameterizationInvocationCount
        XCTAssertEqual(invocationsAfterFirstPass, snapshotA.neutralScene.nodes.count)

        // Second pass on snapshotB MUST be 100% cache hits (0 new xatlas invocations).
        let uvResultsB = try uvService.parameterizeScene(snapshotB, options: uvOptions)
        XCTAssertEqual(uvService.parameterizationInvocationCount, invocationsAfterFirstPass)
        XCTAssertTrue(uvResultsB.values.allSatisfy(\.wasCacheHit))

        let bakeIdA = try uvService.makeBakeCacheIdentity(
            from: snapshotA,
            uvResults: uvResultsA,
            uvOptions: uvOptions,
            bakeSettings: bakeSettings
        )
        let bakeIdB = try uvService.makeBakeCacheIdentity(
            from: snapshotB,
            uvResults: uvResultsB,
            uvOptions: uvOptions,
            bakeSettings: bakeSettings
        )
        XCTAssertEqual(bakeIdA.canonicalBytes, bakeIdB.canonicalBytes)
        XCTAssertEqual(bakeIdA.cacheKey, bakeIdB.cacheKey)

        // Fresh service reading only from disk cache MUST hit every validated entry with 0 xatlas calls!
        let coldService = ArchVizUVCacheService(diskCache: diskCache)
        let uvResultsFromDisk = try coldService.parameterizeScene(snapshotA, options: uvOptions)
        XCTAssertEqual(coldService.parameterizationInvocationCount, 0)
        XCTAssertTrue(uvResultsFromDisk.values.allSatisfy(\.wasCacheHit))

        // Corrupt one disk cache file and verify cold service REFUSES the corrupted entry and recomputes!
        let sampleNode = try XCTUnwrap(snapshotA.neutralScene.nodes.first)
        let sampleKey = try XCTUnwrap(uvResultsA[sampleNode.name]?.identity.cacheKey)
        let diskEntryURL = diskCache.entryURL(for: sampleKey)
        var rawDiskJSON = try String(contentsOf: diskEntryURL, encoding: .utf8)
        rawDiskJSON = rawDiskJSON.replacingOccurrences(of: sampleKey, with: String(repeating: "0", count: 64))
        try Data(rawDiskJSON.utf8).write(to: diskEntryURL, options: [.atomic])

        let afterCorruptionService = ArchVizUVCacheService(diskCache: diskCache)
        let sampleMesh = snapshotA.neutralScene.meshes[sampleNode.meshIndex].mesh
        let recovered = try afterCorruptionService.parameterize(sampleMesh, options: uvOptions)
        XCTAssertFalse(recovered.wasCacheHit, "Corrupted disk cache entry must be refused and recomputed")
        XCTAssertEqual(afterCorruptionService.parameterizationInvocationCount, 1)
        XCTAssertEqual(recovered.mesh.artifactDigest, uvResultsA[sampleNode.name]?.mesh.artifactDigest)

        // Corrupt one in-memory entry and verify service REFUSES it and recomputes!
        afterCorruptionService.unsafeCorruptEntryForTesting(cacheKey: sampleKey) { entry in
            entry.artifact = ArchVizUVParameterizedMesh(
                meshName: entry.artifact.meshName,
                sourceMeshDigest: entry.artifact.sourceMeshDigest,
                atlasWidth: entry.artifact.atlasWidth,
                atlasHeight: entry.artifact.atlasHeight,
                atlasCount: entry.artifact.atlasCount,
                chartCount: entry.artifact.chartCount,
                texelsPerUnit: entry.artifact.texelsPerUnit,
                sourceVertexIndices: entry.artifact.sourceVertexIndices,
                positions: entry.artifact.positions,
                normals: entry.artifact.normals,
                tangents: entry.artifact.tangents,
                uv0: entry.artifact.uv0,
                uv1: entry.artifact.uv1.map { SIMD2($0.x * 0.5, $0.y * 0.5) },
                chartIndices: entry.artifact.chartIndices,
                indices: entry.artifact.indices,
                submeshes: entry.artifact.submeshes,
                inputDigest: entry.artifact.inputDigest,
                settingsDigest: entry.artifact.settingsDigest,
                uvCacheKey: entry.artifact.uvCacheKey,
                artifactDigest: entry.artifact.artifactDigest
            )
        }
        // Also remove disk file so we specifically exercise in-memory corruption refusal -> fresh recomputation.
        try? FileManager.default.removeItem(at: diskEntryURL)
        let afterMemCorruption = try afterCorruptionService.parameterize(sampleMesh, options: uvOptions)
        XCTAssertFalse(afterMemCorruption.wasCacheHit, "Corrupted in-memory entry must be refused")
        XCTAssertEqual(afterCorruptionService.parameterizationInvocationCount, 2)

        // Mutation matrix over real snapshots: geometry, material, lighting/env, resolution, xatlas settings, baker version.
        let geomScene = try makePharmacyScene(rxCounterX: 4.35)
        let geomSnap = try ArchVizRenderSnapshotBuilder.makeSnapshot(from: geomScene, headRevisionID: "rev-002", camera: cameraA)
        let geomUVs = try uvService.parameterizeScene(geomSnap, options: uvOptions)
        let geomBakeId = try uvService.makeBakeCacheIdentity(
            from: geomSnap, uvResults: geomUVs, uvOptions: uvOptions, bakeSettings: bakeSettings
        )
        XCTAssertNotEqual(geomBakeId.geometryAndUV1Digest, bakeIdA.geometryAndUV1Digest)
        XCTAssertNotEqual(geomBakeId.cacheKey, bakeIdA.cacheKey)

        let matScene = try makePharmacyScene(wallRoughness: 0.40)
        let matSnap = try ArchVizRenderSnapshotBuilder.makeSnapshot(from: matScene, headRevisionID: "rev-003", camera: cameraA)
        let matUVs = try uvService.parameterizeScene(matSnap, options: uvOptions)
        let matBakeId = try uvService.makeBakeCacheIdentity(
            from: matSnap, uvResults: matUVs, uvOptions: uvOptions, bakeSettings: bakeSettings
        )
        XCTAssertEqual(matBakeId.geometryAndUV1Digest, bakeIdA.geometryAndUV1Digest)
        XCTAssertNotEqual(matBakeId.materialsDigest, bakeIdA.materialsDigest)
        XCTAssertNotEqual(matBakeId.cacheKey, bakeIdA.cacheKey)

        let lightScene = try makePharmacyScene(hdri: .goldenHour, lightingPreset: .retailSales)
        let lightSnap = try ArchVizRenderSnapshotBuilder.makeSnapshot(from: lightScene, headRevisionID: "rev-004", camera: cameraA)
        let lightBakeId = try uvService.makeBakeCacheIdentity(
            from: lightSnap, uvResults: uvResultsA, uvOptions: uvOptions, bakeSettings: bakeSettings
        )
        XCTAssertNotEqual(lightBakeId.lightingEnvironmentDigest, bakeIdA.lightingEnvironmentDigest)
        XCTAssertNotEqual(lightBakeId.cacheKey, bakeIdA.cacheKey)

        let resBakeSettings = try RoomBakeSettings(
            atlasWidth: 1024, atlasHeight: 1024, samplesPerTexel: 64, bounceCount: 2,
            aoRadiusMeters: 0.75, aoStrength: 1.0, indirectStrength: 1.0, seed: 42,
            bakerVersion: "metal-lightmap-baker-v1"
        )
        let resBakeId = try uvService.makeBakeCacheIdentity(
            from: snapshotA, uvResults: uvResultsA, uvOptions: uvOptions, bakeSettings: resBakeSettings
        )
        XCTAssertNotEqual(resBakeId.bakeSettingsDigest, bakeIdA.bakeSettingsDigest)
        XCTAssertNotEqual(resBakeId.cacheKey, bakeIdA.cacheKey)

        let altUVOptions = ArchVizUVParameterizationOptions(resolution: 256, padding: 4)
        let altUVs = try uvService.parameterizeScene(snapshotA, options: altUVOptions)
        let altUVBakeId = try uvService.makeBakeCacheIdentity(
            from: snapshotA, uvResults: altUVs, uvOptions: altUVOptions, bakeSettings: bakeSettings
        )
        XCTAssertNotEqual(altUVBakeId.uvSettingsDigest, bakeIdA.uvSettingsDigest)
        XCTAssertNotEqual(altUVBakeId.cacheKey, bakeIdA.cacheKey)

        let v2BakeSettings = try RoomBakeSettings(
            atlasWidth: 512, atlasHeight: 512, samplesPerTexel: 64, bounceCount: 2,
            aoRadiusMeters: 0.75, aoStrength: 1.0, indirectStrength: 1.0, seed: 42,
            bakerVersion: "metal-lightmap-baker-v2"
        )
        let v2BakeId = try uvService.makeBakeCacheIdentity(
            from: snapshotA, uvResults: uvResultsA, uvOptions: uvOptions, bakeSettings: v2BakeSettings
        )
        XCTAssertNotEqual(v2BakeId.bakeSettingsDigest, bakeIdA.bakeSettingsDigest)
        XCTAssertNotEqual(v2BakeId.cacheKey, bakeIdA.cacheKey)
    }
}
