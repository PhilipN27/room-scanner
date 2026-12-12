import Foundation
import Metal
import simd
import XCTest
import RoomScanCore
@testable import RoomScanStudio

/// Deterministic offscreen Metal/Satin PBR test harness verifying:
/// - Shared immutable viewport/offline snapshot identity and stale-head rejection
/// - VAL-RENDER-008: decoded PBR geometry, luminance, variance, distinct colors, zero validation errors
/// - VAL-RENDER-009: transmission and emissive controls plus surrounding emissive radiance
/// - VAL-RENDER-010: IBL HDRI changes, directional shadows, AgX/ACES tone mapping, repeatability control
/// - VAL-RENDER-011: two-point vertical perspective correction measured on decoded image edges
/// - VAL-RENDER-012: capture ghost underlay opacity 0.15–1.00 and final-render exclusion
/// - VAL-RENDER-035: rectangular area troffer receiver illumination and soft nonbinary penumbra
/// - Typed fault translation for shader, texture, pipeline, acceleration-structure, allocation, command-buffer, and writer failures
final class RoomArchVizOffscreenRenderTests: XCTestCase {
    private static let inchesPerMeter = 1.0 / 0.0254

    private static var sharedRenderer: RoomArchVizRenderer?

    private func makeRenderer() throws -> RoomArchVizRenderer {
        if let existing = Self.sharedRenderer {
            return existing
        }
        let created = try RoomArchVizRenderer()
        Self.sharedRenderer = created
        return created
    }

    // MARK: - Scene Construction Helpers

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
        transmissionRoughness: Double = 0.0,
        ior: Double = 1.52,
        emissionColor: RoomPBRColor = RoomPBRColor(red: 0, green: 0, blue: 0),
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
            transmission: RoomPBRTransmission(
                indexOfRefraction: ior,
                amount: transmissionAmount,
                roughness: transmissionRoughness
            ),
            emission: RoomPBREmission(color: emissionColor, intensityNits: emissionNits, mapResourceID: nil)
        )
    }

    private func makeFixture(
        _ rawID: String,
        fixtureID: RoomPharmacyFixtureID,
        x: Double,
        z: Double,
        elevation: Double = 0.0,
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
                elevationMeters: elevation,
                rotationRadians: rotation
            ),
            variant: entry.defaultVariant,
            materialAssignments: assignments
        )
    }

    /// Builds a realistic, calibrated synthetic pharmacy scene with textured floor/walls, storefront glass,
    /// ACT ceiling with 2x4 troffers, Rx counter, metallic gondola, glass-door refrigerator, frosted
    /// consultation screen, and illuminated Rx bulkhead signage.
    private func makeCalibratedPharmacyScene(
        sceneID: String = "scene.pharmacy.offscreen",
        storefrontTransmission: Double = 1.0,
        storefrontRoughness: Double = 0.0,
        emissiveSignNits: Double = 1400.0,
        hdri: RoomHDRI = .morning,
        sunAzimuth: Double = 210.0,
        sunElevation: Double = 36.0,
        includeACTCeilingAndTroffers: Bool = true,
        includeFixtures: Bool = true
    ) throws -> RoomArchitecturalScene {
        let width = 6.096   // 20 ft (10 x 2ft modules)
        let depth = 4.8768  // 16 ft (4 x 4ft modules)
        let height = 2.7432 // 9 ft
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
            name: "Matte Pure White",
            albedoResource: "builtin.paint.white",
            normalResource: "builtin.paint.white.normal",
            roughnessResource: "builtin.paint.white.roughness",
            roughness: 0.90
        )
        let wallAccentMat = try makeMaterial(
            "mat.wall.sage",
            name: "Clinical Sage Teal",
            albedoResource: "builtin.paint.sage-teal",
            normalResource: "builtin.paint.sage-teal.normal",
            roughnessResource: "builtin.paint.sage-teal.roughness",
            roughness: 0.85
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
            tint: RoomPBRColor(red: 0.92, green: 0.94, blue: 0.96),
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
        let gondolaSteelMat = try makeMaterial(
            "mat.fixture.steel",
            name: "Charcoal Gondola Steel",
            albedoResource: "builtin.fixture.gondola-steel",
            normalResource: "builtin.fixture.gondola-steel.normal",
            roughnessResource: "builtin.fixture.gondola-steel.roughness",
            tint: RoomPBRColor(red: 0.26, green: 0.28, blue: 0.32),
            roughness: 0.35,
            metallic: 0.65
        )
        let clearGlassMat = try makeMaterial(
            "mat.opening.glass",
            name: "Storefront Clear Glass",
            albedoResource: "builtin.glass.clear",
            tint: storefrontTransmission > 0.01
                ? RoomPBRColor(red: 0.95, green: 0.98, blue: 1.0)
                : RoomPBRColor(red: 0.12, green: 0.18, blue: 0.26),
            roughness: storefrontTransmission > 0.01 ? storefrontRoughness : 0.75,
            metallic: 0.0,
            transmissionAmount: storefrontTransmission,
            transmissionRoughness: storefrontRoughness,
            ior: 1.52
        )
        let frostedGlassMat = try makeMaterial(
            "mat.glass.frosted",
            name: "Frosted Privacy Glass",
            albedoResource: "builtin.glass.frosted",
            tint: RoomPBRColor(red: 0.95, green: 0.97, blue: 0.98),
            roughness: 0.35,
            metallic: 0.0,
            transmissionAmount: 0.92,
            transmissionRoughness: 0.35,
            ior: 1.52
        )
        let emissiveSignMat = try makeMaterial(
            "mat.sign.emissive",
            name: "Illuminated Rx Sign",
            albedoResource: "builtin.paint.white",
            tint: RoomPBRColor(red: 0.95, green: 0.98, blue: 1.0),
            roughness: 0.30,
            emissionColor: RoomPBRColor(red: 0.85, green: 0.96, blue: 1.0),
            emissionNits: emissiveSignNits
        )

        var canonicalDefaults = try RoomArchitecturalMaterialCompatibility.canonicalMaterials()
        canonicalDefaults.removeAll { $0.id == clearGlassMat.id }
        let materials = [
            floorMat, wallWhiteMat, wallAccentMat, ceilingMat, metalMat,
            woodMat, counterMat, gondolaSteelMat, clearGlassMat, frostedGlassMat, emissiveSignMat
        ] + canonicalDefaults

        let corners: [(String, Double, Double)] = [
            ("node.sw", 0, 0),
            ("node.se", width, 0),
            ("node.ne", width, depth),
            ("node.nw", 0, depth),
        ]
        let nodes = try corners.map {
            RoomArchitecturalFloorNode(id: try id($0.0), position: RoomArchitecturalPlanPoint(x: $0.1, z: $0.2))
        }

        let walls = try [
            RoomArchitecturalWall(
                id: id("wall.south"),
                startNodeID: id("node.sw"),
                endNodeID: id("node.se"),
                baseElevationMeters: 0,
                heightMeters: height,
                thicknessMeters: thickness,
                startJoin: .miter,
                endJoin: .miter,
                leftFaceMaterialID: wallAccentMat.id,
                rightFaceMaterialID: wallWhiteMat.id,
                coveBase: nil
            ),
            RoomArchitecturalWall(
                id: id("wall.east"),
                startNodeID: id("node.se"),
                endNodeID: id("node.ne"),
                baseElevationMeters: 0,
                heightMeters: height,
                thicknessMeters: thickness,
                startJoin: .miter,
                endJoin: .miter,
                leftFaceMaterialID: wallWhiteMat.id,
                rightFaceMaterialID: wallWhiteMat.id,
                coveBase: nil
            ),
            RoomArchitecturalWall(
                id: id("wall.north"),
                startNodeID: id("node.ne"),
                endNodeID: id("node.nw"),
                baseElevationMeters: 0,
                heightMeters: height,
                thicknessMeters: thickness,
                startJoin: .miter,
                endJoin: .miter,
                leftFaceMaterialID: wallWhiteMat.id,
                rightFaceMaterialID: wallWhiteMat.id,
                coveBase: nil
            ),
            RoomArchitecturalWall(
                id: id("wall.west"),
                startNodeID: id("node.nw"),
                endNodeID: id("node.sw"),
                baseElevationMeters: 0,
                heightMeters: height,
                thicknessMeters: thickness,
                startJoin: .miter,
                endJoin: .miter,
                leftFaceMaterialID: wallWhiteMat.id,
                rightFaceMaterialID: wallWhiteMat.id,
                coveBase: nil
            ),
        ]

        // Wide storefront glass opening along south wall (z = 0) so HDRI sky & daylight enter cleanly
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

        let ceilings: [RoomArchitecturalCeiling]
        if includeACTCeilingAndTroffers {
            ceilings = [
                RoomArchitecturalCeiling(
                    id: try id("ceiling.main"),
                    variant: .actTwoByFour,
                    footprint: footprint,
                    elevationMeters: height,
                    gridPitch: .twoByFour,
                    materialID: ceilingMat.id
                )
            ]
        } else {
            ceilings = []
        }

        var fixtures: [RoomPlacedFixture] = []
        if includeFixtures {
            let rxCounter = try makeFixture("fix.rx.counter", fixtureID: .rxCounter, x: 4.5, z: 1.2, rotation: 0) { slot in
                switch slot {
                case .counterTop, .accessibleTop: return counterMat.id
                case .glass: return clearGlassMat.id
                case .hardware: return metalMat.id
                default: return woodMat.id
                }
            }
            let gondola = try makeFixture("fix.gondola.main", fixtureID: .gondolaDouble, x: 2.0, z: 2.5, rotation: 0) { slot in
                switch slot {
                case .frame, .shelf, .deck: return gondolaSteelMat.id
                case .priceRail: return metalMat.id
                default: return woodMat.id
                }
            }
            let fridge = try makeFixture("fix.rx.fridge", fixtureID: .rxRefrigerator, x: 5.2, z: 3.1, rotation: -.pi / 2) { slot in
                switch slot {
                case .glass: return clearGlassMat.id
                case .ledGlow: return emissiveSignMat.id
                case .frame, .body, .hardware: return metalMat.id
                default: return wallWhiteMat.id
                }
            }
            let consultation = try makeFixture("fix.rx.consult", fixtureID: .rxConsultation, x: 1.2, z: 3.8, rotation: 0) { slot in
                switch slot {
                case .glass: return frostedGlassMat.id
                case .counterTop: return counterMat.id
                case .frame, .hardware: return metalMat.id
                default: return woodMat.id
                }
            }
            let sign = try makeFixture("fix.signage.rx", fixtureID: .signageBulkhead, x: 4.4, z: 0.45, elevation: 2.10, rotation: 0) { slot in
                switch slot {
                case .letter, .lightPanel, .faceplate: return emissiveSignMat.id
                default: return gondolaSteelMat.id
                }
            }
            fixtures = [rxCounter, gondola, fridge, consultation, sign]
        }

        let daylight = RoomDaylightSettings(
            hdri: hdri,
            sunAzimuthDegrees: sunAzimuth,
            sunElevationDegrees: sunElevation
        )
        let initialRig = RoomLightingRig(daylight: daylight, troffers: [], strips: [], pendants: [])

        var scene = try RoomArchitecturalScene(
            sceneID: try id(sceneID),
            planning: RoomArchitecturalPlanningMetadata(authoringSource: .dimensions, note: "Calibrated offscreen render test"),
            materials: materials,
            floorNodes: nodes,
            walls: walls,
            wallOpenings: [storefrontOpening],
            slabs: [slab],
            ceilings: ceilings,
            soffits: [],
            columns: [],
            chases: [],
            fixtures: fixtures,
            lightingRig: initialRig
        )

        if includeACTCeilingAndTroffers {
            scene = try RoomLightingAutoLayout.applyingPreset(.rxClinical, to: scene)
        }
        return scene
    }

    private func attachPNG(_ data: Data, named name: String) {
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)

        if let dir = ProcessInfo.processInfo.environment["ARCHVIZ_RENDER_EVIDENCE_DIR"], !dir.isEmpty {
            let folder = URL(fileURLWithPath: dir, isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let fileURL = folder.appendingPathComponent("\(name).png")
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    private func attachJSONReport(_ dict: [String: Any], named name: String) {
        guard let data = try? JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted, .sortedKeys]) else {
            return
        }
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)

        if let dir = ProcessInfo.processInfo.environment["ARCHVIZ_RENDER_EVIDENCE_DIR"], !dir.isEmpty {
            let folder = URL(fileURLWithPath: dir, isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let fileURL = folder.appendingPathComponent("\(name).json")
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    /// Computes a clamped screen-space pixel mask from a set of 3D world-space corner points.
    private func projectedMask(
        name: String,
        worldPoints: [SIMD3<Double>],
        camera: ArchVizRenderCamera,
        width: Int,
        height: Int,
        insetPixels: Int = 2
    ) -> ArchVizPixelMask {
        var minX = Float.greatestFiniteMagnitude
        var minY = Float.greatestFiniteMagnitude
        var maxX = -Float.greatestFiniteMagnitude
        var maxY = -Float.greatestFiniteMagnitude
        for pt in worldPoints {
            let p = camera.projectWorldPoint(pt, width: width, height: height)
            minX = min(minX, p.x)
            minY = min(minY, p.y)
            maxX = max(maxX, p.x)
            maxY = max(maxY, p.y)
        }
        return ArchVizPixelMask(
            name: name,
            minX: Int(minX.rounded(.up)) + insetPixels,
            minY: Int(minY.rounded(.up)) + insetPixels,
            maxX: Int(maxX.rounded(.down)) - insetPixels,
            maxY: Int(maxY.rounded(.down)) - insetPixels
        ).clamped(width: width, height: height)
    }

    // MARK: - Negative Controls: Oracles Reject Cleared/Flat/Binary/Uncorrected Images

    func testPixelOraclesRejectBlackFlatBinaryAndUncorrectedControls() throws {
        // 1. All-black 128x128 PNG must fail VAL-RENDER-008
        let blackBGRA = [UInt8](repeating: 0, count: 128 * 128 * 4)
        let blackPNG = try ArchVizImageCodecAndAnalysis.encodeBGRA8ToPNG(bgraBytes: blackBGRA, width: 128, height: 128, bytesPerRow: 128 * 4)
        let blackDecoded = try ArchVizImageCodecAndAnalysis.decodeImage(blackPNG)
        let blackMetrics = ArchVizImageCodecAndAnalysis.computeMetrics(blackDecoded)
        XCTAssertFalse(blackMetrics.valRender008Violations(expectedWidth: 128, expectedHeight: 128).isEmpty)

        // 2. Flat constant mid-gray 128x128 PNG must fail VAL-RENDER-008 (zero variance & 1 color)
        var grayBGRA = [UInt8](repeating: 140, count: 128 * 128 * 4)
        for i in stride(from: 3, to: grayBGRA.count, by: 4) { grayBGRA[i] = 255 }
        let grayPNG = try ArchVizImageCodecAndAnalysis.encodeBGRA8ToPNG(bgraBytes: grayBGRA, width: 128, height: 128, bytesPerRow: 128 * 4)
        let grayDecoded = try ArchVizImageCodecAndAnalysis.decodeImage(grayPNG)
        let grayMetrics = ArchVizImageCodecAndAnalysis.computeMetrics(grayDecoded)
        XCTAssertFalse(grayMetrics.valRender008Violations(expectedWidth: 128, expectedHeight: 128).isEmpty)

        // 3. Hard binary shadow (0 or 200 only) must report 0 intermediate penumbra pixels
        let w = 64, h = 64
        let offBytes = [UInt8](repeating: 20, count: w * h * 4)
        var onBytes = [UInt8](repeating: 20, count: w * h * 4)
        for y in 0..<h {
            for x in 0..<w {
                let idx = (y * w + x) * 4
                let v: UInt8 = x >= 32 ? 220 : 20
                onBytes[idx] = v; onBytes[idx + 1] = v; onBytes[idx + 2] = v; onBytes[idx + 3] = 255
            }
        }
        let offImg = ArchVizDecodedImage(width: w, height: h, rgbaBytes: offBytes)
        let onImg = ArchVizDecodedImage(width: w, height: h, rgbaBytes: onBytes)
        let binaryPenumbra = ArchVizImageCodecAndAnalysis.analyzeTrofferPenumbra(
            trofferOff: offImg,
            trofferOn: onImg,
            shadowMask: ArchVizPixelMask(name: "binary-shadow", minX: 16, minY: 8, maxX: 48, maxY: 56),
            litReceiverMask: ArchVizPixelMask(name: "lit", minX: 40, minY: 8, maxX: 60, maxY: 56)
        )
        XCTAssertEqual(binaryPenumbra.intermediatePixelCount, 0)
        XCTAssertEqual(binaryPenumbra.distinctIntermediateLevels, 0)

        // 4. Slanted synthetic vertical edge must report measurable x drift > 1px / 1000px
        let ew = 128, eh = 200
        var slantRGBA = [UInt8](repeating: 30, count: ew * eh * 4)
        for y in 0..<eh {
            let edgeX = 40 + Int(Double(y) * 0.10) // 20px drift over 200px height => 100px per 1000px
            for x in edgeX..<ew {
                let idx = (y * ew + x) * 4
                slantRGBA[idx] = 230; slantRGBA[idx + 1] = 230; slantRGBA[idx + 2] = 230; slantRGBA[idx + 3] = 255
            }
        }
        let slantImg = ArchVizDecodedImage(width: ew, height: eh, rgbaBytes: slantRGBA)
        let measured = try XCTUnwrap(
            ArchVizImageCodecAndAnalysis.measureVerticalEdge(
                in: slantImg,
                label: "synthetic-slant",
                yStart: 10,
                yEnd: 190,
                searchXRange: 30...80
            )
        )
        XCTAssertGreaterThan(measured.driftPer1000HeightPixels, 80.0)
    }

    // MARK: - Shared Immutable Snapshot Identity & Stale-Head Rejection

    func testViewportAndOfflineSnapshotsShareAuthoritativeIdentity() async throws {
        let scene = try makeCalibratedPharmacyScene()
        let camera = try ArchVizRenderCamera(
            position: SIMD3(3.0, 1.55, 4.4),
            target: SIMD3(3.0, 1.35, 0.5),
            focalLengthMillimeters: 28,
            verticalCorrection: .twoPoint
        )
        let ghostMesh = RoomMeshPLYMesh(
            vertices: [SIMD3(1, 0.5, 2), SIMD3(2, 0.5, 2), SIMD3(1.5, 1.5, 2)],
            normals: [SIMD3(0, 0, 1), SIMD3(0, 0, 1), SIMD3(0, 0, 1)],
            colors: [SIMD3(0, 220, 255), SIMD3(0, 220, 255), SIMD3(0, 220, 255)],
            faces: [0, 1, 2]
        )
        let ghost = try ArchVizGhostUnderlaySettings(isVisible: true, opacity: 0.50, mesh: ghostMesh)

        let viewportSnapshot = try ArchVizRenderSnapshotBuilder.makeSnapshot(
            from: scene,
            headRevisionID: "rev-head-001",
            projectID: "proj-pharmacy-01",
            roomID: "room-main-01",
            purpose: .viewport,
            camera: camera,
            ghostUnderlay: ghost
        )
        let offlineSnapshot = viewportSnapshot.forOfflineFinalRender()
        let directOffline = try ArchVizRenderSnapshotBuilder.makeSnapshot(
            from: scene,
            headRevisionID: "rev-head-001",
            projectID: "proj-pharmacy-01",
            roomID: "room-main-01",
            purpose: .offlineFinalRender,
            camera: camera,
            ghostUnderlay: ghost
        )

        // Viewport and offline jobs share identical authoritative head/scene identity and composed scene data.
        XCTAssertEqual(viewportSnapshot.identity, offlineSnapshot.identity)
        XCTAssertEqual(viewportSnapshot.identity, directOffline.identity)
        XCTAssertEqual(viewportSnapshot.neutralScene, offlineSnapshot.neutralScene)
        XCTAssertEqual(viewportSnapshot.materialsByID, offlineSnapshot.materialsByID)
        XCTAssertEqual(viewportSnapshot.lightingRig, offlineSnapshot.lightingRig)

        // Ghost is active in viewport, excluded in offline final renders, and never changes scene digest.
        XCTAssertNotNil(viewportSnapshot.effectiveGhostUnderlay)
        XCTAssertNil(offlineSnapshot.effectiveGhostUnderlay)
        XCTAssertNil(directOffline.effectiveGhostUnderlay)

        let ghostUpdated = viewportSnapshot.withTransientControls(
            ghostUnderlay: try ArchVizGhostUnderlaySettings(isVisible: true, opacity: 1.0, mesh: ghostMesh)
        )
        XCTAssertEqual(ghostUpdated.identity, viewportSnapshot.identity)

        // Stale expected head on a persisted store package fails closed with typed staleHeadRevision.
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("ArchVizSnapshot-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: tempRoot) }

        let store = LocalRoomProjectStore(rootURL: tempRoot)
        let now = Date(timeIntervalSince1970: 1_730_000_000)
        let draft = RoomBlueprintDraft(
            metadata: RoomMetadata(
                projectID: "proj-arch-head",
                customName: "Pharmacy Head Test",
                captureDate: now,
                lastRevisedDate: now,
                manualLocation: "Dispensary",
                optionalGPS: nil,
                notes: "Snapshot head identity test",
                tags: ["pharmacy"],
                thumbnailRelativePath: nil,
                archived: false
            ),
            scene: scene
        )
        let savedSummary = try await store.saveBlueprintDraft(draft, decision: .save)
        let summary = try XCTUnwrap(savedSummary)
        let createdPackage = try await store.load(projectID: summary.projectID)
        let currentHead = createdPackage.manifest.headRevisionID
        let storeSnapshot = try ArchVizRenderSnapshotBuilder.makeSnapshot(
            from: createdPackage,
            expectedHeadRevisionID: currentHead,
            purpose: .offlineFinalRender,
            camera: camera
        )
        XCTAssertEqual(storeSnapshot.identity.headRevisionID, currentHead)
        XCTAssertEqual(storeSnapshot.identity.sceneDigest, viewportSnapshot.identity.sceneDigest)

        XCTAssertThrowsError(
            try ArchVizRenderSnapshotBuilder.makeSnapshot(
                from: createdPackage,
                expectedHeadRevisionID: "rev-stale-mismatch",
                purpose: .offlineFinalRender,
                camera: camera
            )
        ) { error in
            XCTAssertEqual(
                error as? ArchVizRenderFault,
                .staleHeadRevision(expected: "rev-stale-mismatch", actual: currentHead)
            )
        }
    }

    // MARK: - VAL-RENDER-008: Actual Viewport Output Contains Decoded PBR Geometry & Shading

    func testVAL_RENDER_008_OffscreenViewportRendersShadedPBRPharmacyScene() throws {
        let renderer = try makeRenderer()
        let scene = try makeCalibratedPharmacyScene()
        let camera = try ArchVizRenderCamera(
            position: SIMD3(2.8, 1.55, 4.35),
            target: SIMD3(3.1, 1.30, 0.45),
            focalLengthMillimeters: 24,
            verticalCorrection: .twoPoint
        )
        let snapshot = try ArchVizRenderSnapshotBuilder.makeSnapshot(
            from: scene,
            headRevisionID: "rev-val-008",
            projectID: "proj-val-008",
            roomID: "room-pharmacy",
            purpose: .viewport,
            camera: camera,
            toneMapping: .agx
        )

        let width = 640
        let height = 480
        let output = try renderer.renderOffscreen(snapshot, width: width, height: height)
        let decoded = try ArchVizImageCodecAndAnalysis.decodeImage(output.pngData)
        let metrics = ArchVizImageCodecAndAnalysis.computeMetrics(decoded)

        attachPNG(output.pngData, named: "VAL-RENDER-008-pharmacy-pbr")
        attachJSONReport([
            "assertion": "VAL-RENDER-008",
            "width": metrics.width,
            "height": metrics.height,
            "validFiniteRatio": metrics.validFiniteRatio,
            "meanLinearLuminance": metrics.meanLinearLuminance,
            "luminanceStandardDeviation": metrics.luminanceStandardDeviation,
            "distinctQuantizedRGBCount": metrics.distinctQuantizedRGBCount,
            "headRevisionID": output.snapshotIdentity.headRevisionID,
            "sceneDigest": output.snapshotIdentity.sceneDigest,
            "rendererLabel": output.rendererLabel,
            "metalDeviceName": output.metalDeviceName,
            "metalValidationEnabled": output.metalValidationEnabled,
            "commandBufferStatus": output.commandBufferStatusRawValue,
            "evidenceTier": "Simulator-Metal"
        ], named: "VAL-RENDER-008-metrics")

        let violations = metrics.valRender008Violations(expectedWidth: width, expectedHeight: height)
        XCTAssertTrue(violations.isEmpty, "VAL-RENDER-008 violations: \(violations.joined(separator: "; "))")
        XCTAssertEqual(output.commandBufferStatusRawValue, MTLCommandBufferStatus.completed.rawValue)
        XCTAssertGreaterThan(output.preparedMeshCount, 10)
        XCTAssertGreaterThan(output.preparedMaterialCount, 8)

        // Verify visible material-region differences (floor vs ceiling vs storefront/signage regions)
        let floorMask = ArchVizPixelMask(name: "floor", minX: 180, minY: 360, maxX: 460, maxY: 460)
        let upperMask = ArchVizPixelMask(name: "upper", minX: 180, minY: 20, maxX: 460, maxY: 110)
        let leftMask = ArchVizPixelMask(name: "left-storefront", minX: 60, minY: 140, maxX: 280, maxY: 320)
        let rightMask = ArchVizPixelMask(name: "right-rx", minX: 380, minY: 140, maxX: 600, maxY: 320)

        let floorLum = ArchVizImageCodecAndAnalysis.meanLinearLuminance(decoded, in: floorMask)
        let upperLum = ArchVizImageCodecAndAnalysis.meanLinearLuminance(decoded, in: upperMask)
        let leftLum = ArchVizImageCodecAndAnalysis.meanLinearLuminance(decoded, in: leftMask)
        let rightLum = ArchVizImageCodecAndAnalysis.meanLinearLuminance(decoded, in: rightMask)

        XCTAssertGreaterThan(abs(floorLum - upperLum) + abs(leftLum - rightLum), 0.04, "Material regions must show distinct shaded luminance")
    }

    // MARK: - VAL-RENDER-009: Transmission & Emissive Controls Change Rendered Surfaces

    func testVAL_RENDER_009_TransmissionAndEmissiveControlsChangeRenderedSurfaces() throws {
        let renderer = try makeRenderer()
        let width = 512
        let height = 384

        // Part A: Storefront glass transmission OFF (0.0) vs ON (1.0)
        let transCamera = try ArchVizRenderCamera(
            position: SIMD3(2.05, 1.35, 2.85),
            target: SIMD3(2.05, 1.30, 0.0),
            focalLengthMillimeters: 28,
            verticalCorrection: .twoPoint
        )
        let sceneTransOff = try makeCalibratedPharmacyScene(
            storefrontTransmission: 0.0,
            emissiveSignNits: 0.0,
            hdri: .morning,
            includeFixtures: false
        )
        let sceneTransOn = try makeCalibratedPharmacyScene(
            storefrontTransmission: 1.0,
            emissiveSignNits: 0.0,
            hdri: .morning,
            includeFixtures: false
        )
        let snapTransOff = try ArchVizRenderSnapshotBuilder.makeSnapshot(
            from: sceneTransOff,
            headRevisionID: "rev-009-trans-off",
            purpose: .viewport,
            camera: transCamera
        )
        let snapTransOn = try ArchVizRenderSnapshotBuilder.makeSnapshot(
            from: sceneTransOn,
            headRevisionID: "rev-009-trans-on",
            purpose: .viewport,
            camera: transCamera
        )
        let outTransOff = try renderer.renderOffscreen(snapTransOff, width: width, height: height)
        let outTransOn = try renderer.renderOffscreen(snapTransOn, width: width, height: height)
        let imgTransOff = try ArchVizImageCodecAndAnalysis.decodeImage(outTransOff.pngData)
        let imgTransOn = try ArchVizImageCodecAndAnalysis.decodeImage(outTransOn.pngData)

        let glassMask = projectedMask(
            name: "storefront-glass",
            worldPoints: [
                SIMD3(0.85, 0.45, 0.0), SIMD3(3.25, 0.45, 0.0),
                SIMD3(0.85, 2.15, 0.0), SIMD3(3.25, 2.15, 0.0)
            ],
            camera: transCamera,
            width: width,
            height: height,
            insetPixels: 8
        )
        let transDiff = ArchVizImageCodecAndAnalysis.compare(imgTransOff, imgTransOn, in: glassMask, distanceThreshold: 0.03)
        XCTAssertGreaterThan(glassMask.pixelCount, 1000)
        XCTAssertGreaterThanOrEqual(
            transDiff.fractionExceedingDistanceThreshold,
            0.05,
            "Transmission OFF vs ON must change >=5% of glass mask by >0.03 RGB distance (got \(transDiff.fractionExceedingDistanceThreshold))"
        )

        attachPNG(outTransOff.pngData, named: "VAL-RENDER-009-transmission-off")
        attachPNG(outTransOn.pngData, named: "VAL-RENDER-009-transmission-on")

        // Part B: Emissive signage OFF (0 nits) vs ON (1800 nits) — both on sign mask AND surrounding wall/ceiling radiance
        let emissiveCamera = try ArchVizRenderCamera(
            position: SIMD3(4.4, 1.85, 2.55),
            target: SIMD3(4.4, 2.05, 0.40),
            focalLengthMillimeters: 28,
            verticalCorrection: .twoPoint
        )
        let sceneEmissiveOff = try makeCalibratedPharmacyScene(
            storefrontTransmission: 1.0,
            emissiveSignNits: 0.0,
            hdri: .eveningInteriorShowcase,
            includeACTCeilingAndTroffers: false,
            includeFixtures: true
        )
        let sceneEmissiveOn = try makeCalibratedPharmacyScene(
            storefrontTransmission: 1.0,
            emissiveSignNits: 1800.0,
            hdri: .eveningInteriorShowcase,
            includeACTCeilingAndTroffers: false,
            includeFixtures: true
        )
        let snapEmissiveOff = try ArchVizRenderSnapshotBuilder.makeSnapshot(
            from: sceneEmissiveOff,
            headRevisionID: "rev-009-emissive-off",
            purpose: .viewport,
            camera: emissiveCamera,
            sunEnabled: false,
            environmentIntensity: 0.25
        )
        let snapEmissiveOn = try ArchVizRenderSnapshotBuilder.makeSnapshot(
            from: sceneEmissiveOn,
            headRevisionID: "rev-009-emissive-on",
            purpose: .viewport,
            camera: emissiveCamera,
            sunEnabled: false,
            environmentIntensity: 0.25
        )
        let outEmissiveOff = try renderer.renderOffscreen(snapEmissiveOff, width: width, height: height)
        let outEmissiveOn = try renderer.renderOffscreen(snapEmissiveOn, width: width, height: height)
        let imgEmissiveOff = try ArchVizImageCodecAndAnalysis.decodeImage(outEmissiveOff.pngData)
        let imgEmissiveOn = try ArchVizImageCodecAndAnalysis.decodeImage(outEmissiveOn.pngData)

        let emissiveMask = projectedMask(
            name: "signage-emissive",
            worldPoints: [
                SIMD3(3.65, 2.12, 0.45), SIMD3(5.15, 2.12, 0.45),
                SIMD3(3.65, 2.48, 0.45), SIMD3(5.15, 2.48, 0.45)
            ],
            camera: emissiveCamera,
            width: width,
            height: height,
            insetPixels: 2
        )
        // Wall area directly below the bulkhead sign (disjoint from sign pixels) must receive real emissive spill radiance
        let surroundingWallMask = projectedMask(
            name: "surrounding-wall-radiance",
            worldPoints: [
                SIMD3(3.75, 1.45, 0.10), SIMD3(5.05, 1.45, 0.10),
                SIMD3(3.75, 1.98, 0.10), SIMD3(5.05, 1.98, 0.10)
            ],
            camera: emissiveCamera,
            width: width,
            height: height,
            insetPixels: 4
        )
        let emissiveDiff = ArchVizImageCodecAndAnalysis.compare(imgEmissiveOff, imgEmissiveOn, in: emissiveMask, distanceThreshold: 0.03)
        let surroundingDiff = ArchVizImageCodecAndAnalysis.compare(imgEmissiveOff, imgEmissiveOn, in: surroundingWallMask, distanceThreshold: 0.03)
        let surroundLumOff = ArchVizImageCodecAndAnalysis.meanLinearLuminance(imgEmissiveOff, in: surroundingWallMask)
        let surroundLumOn = ArchVizImageCodecAndAnalysis.meanLinearLuminance(imgEmissiveOn, in: surroundingWallMask)

        XCTAssertGreaterThan(emissiveMask.pixelCount, 400)
        XCTAssertGreaterThanOrEqual(
            emissiveDiff.fractionExceedingDistanceThreshold,
            0.05,
            "Emissive OFF vs ON must change >=5% of emissive mask by >0.03 RGB distance (got \(emissiveDiff.fractionExceedingDistanceThreshold))"
        )
        XCTAssertGreaterThan(surroundingWallMask.pixelCount, 400)
        XCTAssertGreaterThan(
            surroundLumOn,
            surroundLumOff + 0.015,
            "Surrounding wall luminance must increase measurably when emissive fixture is ON (off=\(surroundLumOff), on=\(surroundLumOn))"
        )
        XCTAssertGreaterThanOrEqual(
            surroundingDiff.fractionExceedingDistanceThreshold,
            0.05,
            "Changed emissive radiance must be visible around the fixture (got \(surroundingDiff.fractionExceedingDistanceThreshold))"
        )

        attachPNG(outEmissiveOff.pngData, named: "VAL-RENDER-009-emissive-off")
        attachPNG(outEmissiveOn.pngData, named: "VAL-RENDER-009-emissive-on")
        attachJSONReport([
            "assertion": "VAL-RENDER-009",
            "transmissionExceedingFraction": transDiff.fractionExceedingDistanceThreshold,
            "emissiveExceedingFraction": emissiveDiff.fractionExceedingDistanceThreshold,
            "surroundingWallExceedingFraction": surroundingDiff.fractionExceedingDistanceThreshold,
            "surroundingWallLumOff": surroundLumOff,
            "surroundingWallLumOn": surroundLumOn
        ], named: "VAL-RENDER-009-metrics")
    }

    // MARK: - VAL-RENDER-010: IBL, Directional Shadows, and Tone Mapping Affect Real Pixels

    func testVAL_RENDER_010_IBLShadowsAndToneMappingAffectRealPixels() throws {
        let renderer = try makeRenderer()
        let width = 512
        let height = 384

        // Open-ceiling pharmacy room so HDRI IBL reflections and directional sunlight/shadows hit floor & metallic fixtures clearly
        let scene = try makeCalibratedPharmacyScene(
            storefrontTransmission: 1.0,
            emissiveSignNits: 600.0,
            hdri: .morning,
            sunAzimuth: 195.0,
            sunElevation: 48.0,
            includeACTCeilingAndTroffers: false,
            includeFixtures: true
        )
        let camera = try ArchVizRenderCamera(
            position: SIMD3(2.9, 1.75, 4.45),
            target: SIMD3(3.1, 1.05, 0.90),
            focalLengthMillimeters: 24,
            verticalCorrection: .twoPoint
        )
        let fullMask = ArchVizPixelMask(name: "full-frame", minX: 0, minY: 0, maxX: width, maxY: height)

        // 1. No-change repeatability control (MAE <= 0.005)
        let baseSnap = try ArchVizRenderSnapshotBuilder.makeSnapshot(
            from: scene,
            headRevisionID: "rev-010",
            purpose: .viewport,
            camera: camera,
            toneMapping: .agx,
            sunEnabled: true
        )
        let outBase1 = try renderer.renderOffscreen(baseSnap, width: width, height: height)
        let outBase2 = try renderer.renderOffscreen(baseSnap, width: width, height: height)
        let imgBase1 = try ArchVizImageCodecAndAnalysis.decodeImage(outBase1.pngData)
        let imgBase2 = try ArchVizImageCodecAndAnalysis.decodeImage(outBase2.pngData)
        let repeatDiff = ArchVizImageCodecAndAnalysis.compare(imgBase1, imgBase2, in: fullMask)
        XCTAssertLessThanOrEqual(repeatDiff.meanAbsoluteRGBDifference, 0.005, "No-change control MAE must be <= 0.005")

        // 2. IBL HDRI variant (Morning vs Golden Hour rotated) affects environment-lit & reflective surfaces
        let hdriVariantSnap = baseSnap.withTransientControls(
            sunEnabled: false,
            environmentRotationRadians: 0.0,
            environmentOverride: .morning
        )
        let hdriAltSnap = baseSnap.withTransientControls(
            sunEnabled: false,
            environmentRotationRadians: Float.pi * 0.75,
            environmentOverride: .eveningInteriorShowcase
        )
        let outIBL1 = try renderer.renderOffscreen(hdriVariantSnap, width: width, height: height)
        let outIBL2 = try renderer.renderOffscreen(hdriAltSnap, width: width, height: height)
        let imgIBL1 = try ArchVizImageCodecAndAnalysis.decodeImage(outIBL1.pngData)
        let imgIBL2 = try ArchVizImageCodecAndAnalysis.decodeImage(outIBL2.pngData)
        let iblDiff = ArchVizImageCodecAndAnalysis.compare(imgIBL1, imgIBL2, in: fullMask, distanceThreshold: 0.03)
        XCTAssertGreaterThanOrEqual(
            iblDiff.fractionExceedingDistanceThreshold,
            0.05,
            "Changing HDRI/rotation must change >=5% of pixels by >0.03 RGB distance (got \(iblDiff.fractionExceedingDistanceThreshold))"
        )

        // 3. Directional sun shadow ON vs OFF measurably changes the shadow/sunlit receiver region
        let sunOffSnap = baseSnap.withTransientControls(sunEnabled: false)
        let outSunOff = try renderer.renderOffscreen(sunOffSnap, width: width, height: height)
        let imgSunOff = try ArchVizImageCodecAndAnalysis.decodeImage(outSunOff.pngData)
        let floorShadowMask = ArchVizPixelMask(name: "floor-sun-shadow", minX: 40, minY: 220, maxX: width - 40, maxY: height - 20)
        let sunDiff = ArchVizImageCodecAndAnalysis.compare(imgBase1, imgSunOff, in: floorShadowMask, distanceThreshold: 0.03)
        XCTAssertGreaterThanOrEqual(
            sunDiff.fractionExceedingDistanceThreshold,
            0.05,
            "Disabling shadow-casting sun must change >=5% of floor/shadow mask by >0.03 RGB distance (got \(sunDiff.fractionExceedingDistanceThreshold))"
        )

        // 4. Tone mapping AgX vs ACES produces distinct finite responses with no clipped whole-frame black/white
        let acesSnap = baseSnap.withTransientControls(toneMapping: .aces)
        let outACES = try renderer.renderOffscreen(acesSnap, width: width, height: height)
        let imgACES = try ArchVizImageCodecAndAnalysis.decodeImage(outACES.pngData)
        let agxMetrics = ArchVizImageCodecAndAnalysis.computeMetrics(imgBase1)
        let acesMetrics = ArchVizImageCodecAndAnalysis.computeMetrics(imgACES)
        let tmDiff = ArchVizImageCodecAndAnalysis.compare(imgBase1, imgACES, in: fullMask, distanceThreshold: 0.03)

        XCTAssertEqual(agxMetrics.validFiniteRatio, 1.0, accuracy: 1e-6)
        XCTAssertEqual(acesMetrics.validFiniteRatio, 1.0, accuracy: 1e-6)
        XCTAssertLessThan(agxMetrics.clippedBlackRatio, 0.25)
        XCTAssertLessThan(agxMetrics.clippedWhiteRatio, 0.25)
        XCTAssertLessThan(acesMetrics.clippedBlackRatio, 0.25)
        XCTAssertLessThan(acesMetrics.clippedWhiteRatio, 0.25)
        XCTAssertGreaterThanOrEqual(
            tmDiff.fractionExceedingDistanceThreshold,
            0.05,
            "AgX vs ACES tone mapping must differ in >=5% of pixels by >0.03 RGB distance (got \(tmDiff.fractionExceedingDistanceThreshold))"
        )

        attachPNG(outBase1.pngData, named: "VAL-RENDER-010-base-agx-sun-on")
        attachPNG(outSunOff.pngData, named: "VAL-RENDER-010-sun-off")
        attachPNG(outIBL2.pngData, named: "VAL-RENDER-010-ibl-evening-rotated")
        attachPNG(outACES.pngData, named: "VAL-RENDER-010-aces")
        attachJSONReport([
            "assertion": "VAL-RENDER-010",
            "repeatMAE": repeatDiff.meanAbsoluteRGBDifference,
            "iblExceedingFraction": iblDiff.fractionExceedingDistanceThreshold,
            "sunExceedingFraction": sunDiff.fractionExceedingDistanceThreshold,
            "agxVsAcesExceedingFraction": tmDiff.fractionExceedingDistanceThreshold
        ], named: "VAL-RENDER-010-metrics")
    }

    // MARK: - VAL-RENDER-011: Two-Point Correction Preserves Architectural Verticals

    func testVAL_RENDER_011_TwoPointCorrectionPreservesArchitecturalVerticals() throws {
        let renderer = try makeRenderer()
        let width = 640
        let height = 800

        // Build a clean architectural room with high-contrast dark structural columns against a bright white back wall
        // so decoded image vertical edge extraction measures exact architectural verticals with sub-pixel accuracy.
        let roomWidth = 6.0
        let roomDepth = 6.0
        let roomHeight = 3.6
        let thickness = try RoomArchitecturalWallThickness.interior.meters()

        let brightWallMat = try makeMaterial(
            "mat.tp.white",
            name: "Bright White Wall",
            albedoResource: "builtin.paint.white",
            tint: RoomPBRColor(red: 0.98, green: 0.98, blue: 0.98),
            roughness: 0.90
        )
        let darkColumnMat = try makeMaterial(
            "mat.tp.darkcol",
            name: "Dark Charcoal Column",
            albedoResource: "builtin.fixture.gondola-steel",
            tint: RoomPBRColor(red: 0.08, green: 0.09, blue: 0.11),
            roughness: 0.80
        )
        let floorMat = try makeMaterial(
            "mat.tp.floor",
            name: "Floor",
            albedoResource: "builtin.floor.porcelain-gray-24",
            roughness: 0.80
        )
        let materials = [brightWallMat, darkColumnMat, floorMat] + (try RoomArchitecturalMaterialCompatibility.canonicalMaterials())

        let corners: [(String, Double, Double)] = [
            ("node.sw", 0, 0), ("node.se", roomWidth, 0),
            ("node.ne", roomWidth, roomDepth), ("node.nw", 0, roomDepth)
        ]
        let nodes = try corners.map {
            RoomArchitecturalFloorNode(id: try id($0.0), position: RoomArchitecturalPlanPoint(x: $0.1, z: $0.2))
        }
        let walls = try [
            ("wall.south", "node.sw", "node.se"),
            ("wall.east", "node.se", "node.ne"),
            ("wall.north", "node.ne", "node.nw"),
            ("wall.west", "node.nw", "node.sw"),
        ].map {
            RoomArchitecturalWall(
                id: try id($0.0),
                startNodeID: try id($0.1),
                endNodeID: try id($0.2),
                baseElevationMeters: 0,
                heightMeters: roomHeight,
                thicknessMeters: thickness,
                startJoin: .miter,
                endJoin: .miter,
                leftFaceMaterialID: brightWallMat.id,
                rightFaceMaterialID: brightWallMat.id,
                coveBase: nil
            )
        }
        let footprint = RoomArchitecturalFootprint(
            polygonCorners: corners.map { RoomArchitecturalPlanPoint(x: $0.1, z: $0.2) },
            holes: []
        )
        let slab = try RoomArchitecturalSlab(
            id: try id("slab.tp"),
            footprint: footprint,
            elevationMeters: 0,
            thicknessMeters: 0.15,
            materialID: floorMat.id
        )

        // Two tall vertical rectangular columns placed symmetrically off-center (x = 1.65 and x = 4.35, z = 1.30)
        // so nonzero camera pitch produces large keystone tilt when uncorrected and 0 drift when two-point corrected.
        let leftColumn = RoomArchitecturalColumn(
            id: try id("col.left"),
            section: .rectangular(RoomArchitecturalRectangularSection(widthMeters: 0.36, depthMeters: 0.36, rotationRadians: 0)),
            center: RoomArchitecturalPlanPoint(x: 1.65, z: 1.30),
            baseElevationMeters: 0,
            heightMeters: roomHeight,
            materialID: darkColumnMat.id
        )
        let rightColumn = RoomArchitecturalColumn(
            id: try id("col.right"),
            section: .rectangular(RoomArchitecturalRectangularSection(widthMeters: 0.36, depthMeters: 0.36, rotationRadians: 0)),
            center: RoomArchitecturalPlanPoint(x: 4.35, z: 1.30),
            baseElevationMeters: 0,
            heightMeters: roomHeight,
            materialID: darkColumnMat.id
        )

        let scene = try RoomArchitecturalScene(
            sceneID: try id("scene.twopoint.verticals"),
            planning: RoomArchitecturalPlanningMetadata(authoringSource: .dimensions, note: "Two-point vertical test"),
            materials: materials,
            floorNodes: nodes,
            walls: walls,
            wallOpenings: [],
            slabs: [slab],
            ceilings: [],
            soffits: [],
            columns: [leftColumn, rightColumn],
            chases: [],
            lightingRig: RoomLightingRig(
                daylight: RoomDaylightSettings(hdri: .overcastSoft, sunAzimuthDegrees: 180, sunElevationDegrees: 65),
                troffers: [],
                strips: [],
                pendants: []
            )
        )

        // Deliberate upward camera pitch (~18 degrees) with identical eye position and target
        let eye = SIMD3<Double>(3.0, 0.95, 5.10)
        let target = SIMD3<Double>(3.0, 2.25, 1.30)
        let uncorrectedCam = try ArchVizRenderCamera(
            position: eye,
            target: target,
            focalLengthMillimeters: 24,
            verticalCorrection: .none
        )
        let correctedCam = try uncorrectedCam.withVerticalCorrection(.twoPoint)

        let uncorrectedSnap = try ArchVizRenderSnapshotBuilder.makeSnapshot(
            from: scene,
            headRevisionID: "rev-011",
            purpose: .viewport,
            camera: uncorrectedCam,
            sunEnabled: false,
            environmentIntensity: 1.1
        )
        let correctedSnap = uncorrectedSnap.withTransientControls(camera: correctedCam)

        // Camera position, target, and scene/head identity remain unchanged.
        XCTAssertEqual(correctedSnap.camera.position, uncorrectedSnap.camera.position)
        XCTAssertEqual(correctedSnap.camera.target, uncorrectedSnap.camera.target)
        XCTAssertEqual(correctedSnap.identity, uncorrectedSnap.identity)

        let outUncorrected = try renderer.renderOffscreen(uncorrectedSnap, width: width, height: height)
        let outCorrected = try renderer.renderOffscreen(correctedSnap, width: width, height: height)
        let imgUncorrected = try ArchVizImageCodecAndAnalysis.decodeImage(outUncorrected.pngData)
        let imgCorrected = try ArchVizImageCodecAndAnalysis.decodeImage(outCorrected.pngData)

        attachPNG(outUncorrected.pngData, named: "VAL-RENDER-011-uncorrected")
        attachPNG(outCorrected.pngData, named: "VAL-RENDER-011-twopoint-corrected")

        // Measure the inner vertical silhouette edges (column vs bright back wall) directly on the decoded images
        let edgeSpecs: [(label: String, worldX: Double, worldZ: Double)] = [
            ("left-col-inner-edge", 1.83, 1.12),
            ("right-col-inner-edge", 4.17, 1.12),
        ]

        var reportEdges: [[String: Any]] = []
        for spec in edgeSpecs {
            let corrTop = correctedCam.projectWorldPoint(SIMD3(spec.worldX, 3.0, spec.worldZ), width: width, height: height)
            let corrBot = correctedCam.projectWorldPoint(SIMD3(spec.worldX, 0.5, spec.worldZ), width: width, height: height)
            let uncorrTop = uncorrectedCam.projectWorldPoint(SIMD3(spec.worldX, 3.0, spec.worldZ), width: width, height: height)
            let uncorrBot = uncorrectedCam.projectWorldPoint(SIMD3(spec.worldX, 0.5, spec.worldZ), width: width, height: height)

            let corrYStart = max(20, Int(min(corrTop.y, corrBot.y)) + 20)
            let corrYEnd = min(height - 20, Int(max(corrTop.y, corrBot.y)) - 20)
            let corrExpectedX = Int(corrTop.x.rounded())
            let measuredCorrected = try XCTUnwrap(
                ArchVizImageCodecAndAnalysis.measureVerticalEdge(
                    in: imgCorrected,
                    label: "\(spec.label)-corrected",
                    yStart: corrYStart,
                    yEnd: corrYEnd,
                    searchXRange: (corrExpectedX - 14)...(corrExpectedX + 14)
                ),
                "Failed to extract corrected vertical edge \(spec.label)"
            )

            let uncorrYStart = max(20, Int(min(uncorrTop.y, uncorrBot.y)) + 20)
            let uncorrYEnd = min(height - 20, Int(max(uncorrTop.y, uncorrBot.y)) - 20)
            let uncorrMinX = Int(min(uncorrTop.x, uncorrBot.x).rounded(.down)) - 14
            let uncorrMaxX = Int(max(uncorrTop.x, uncorrBot.x).rounded(.up)) + 14
            let measuredUncorrected = try XCTUnwrap(
                ArchVizImageCodecAndAnalysis.measureVerticalEdge(
                    in: imgUncorrected,
                    label: "\(spec.label)-uncorrected",
                    yStart: uncorrYStart,
                    yEnd: uncorrYEnd,
                    searchXRange: uncorrMinX...uncorrMaxX
                ),
                "Failed to extract uncorrected vertical edge \(spec.label)"
            )

            XCTAssertLessThanOrEqual(
                measuredCorrected.driftPer1000HeightPixels,
                1.0,
                "Two-point corrected edge \(spec.label) drift \(measuredCorrected.driftPer1000HeightPixels) px/1000px exceeds 1.0"
            )
            XCTAssertGreaterThan(
                measuredUncorrected.driftPer1000HeightPixels,
                15.0,
                "Uncorrected pitched control edge \(spec.label) should show strong keystone convergence (got \(measuredUncorrected.driftPer1000HeightPixels))"
            )

            reportEdges.append([
                "label": spec.label,
                "correctedDriftPer1000": measuredCorrected.driftPer1000HeightPixels,
                "uncorrectedDriftPer1000": measuredUncorrected.driftPer1000HeightPixels,
                "correctedTopX": measuredCorrected.topX,
                "correctedBottomX": measuredCorrected.bottomX
            ])
        }

        let fullDiff = ArchVizImageCodecAndAnalysis.compare(
            imgUncorrected,
            imgCorrected,
            in: ArchVizPixelMask(name: "full", minX: 0, minY: 0, maxX: width, maxY: height)
        )
        XCTAssertGreaterThan(fullDiff.meanAbsoluteRGBDifference, 0.015, "Corrected image must differ measurably from uncorrected control")

        attachJSONReport([
            "assertion": "VAL-RENDER-011",
            "headRevisionID": outCorrected.snapshotIdentity.headRevisionID,
            "sceneDigest": outCorrected.snapshotIdentity.sceneDigest,
            "edges": reportEdges,
            "fullFrameMAE": fullDiff.meanAbsoluteRGBDifference
        ], named: "VAL-RENDER-011-metrics")
    }

    // MARK: - VAL-RENDER-012: Ghost Underlay Opacity Is Visible, Controllable, and Excluded From Final Renders

    func testVAL_RENDER_012_GhostUnderlayOpacityAndFinalRenderExclusion() throws {
        let renderer = try makeRenderer()
        let width = 512
        let height = 384

        let scene = try makeCalibratedPharmacyScene(includeACTCeilingAndTroffers: false, includeFixtures: true)
        let camera = try ArchVizRenderCamera(
            position: SIMD3(3.0, 1.50, 4.35),
            target: SIMD3(3.0, 1.25, 0.80),
            focalLengthMillimeters: 28,
            verticalCorrection: .twoPoint
        )

        // Synthetic colored LiDAR capture ghost mesh: vivid cyan-orange scan quad hovering at z = 2.15 in front of background
        let ghostMesh = RoomMeshPLYMesh(
            vertices: [
                SIMD3<Float>(2.40, 0.70, 2.15),
                SIMD3<Float>(3.60, 0.70, 2.15),
                SIMD3<Float>(3.60, 1.80, 2.15),
                SIMD3<Float>(2.40, 1.80, 2.15),
            ],
            normals: [
                SIMD3<Float>(0, 0, 1), SIMD3<Float>(0, 0, 1),
                SIMD3<Float>(0, 0, 1), SIMD3<Float>(0, 0, 1),
            ],
            colors: [
                SIMD3<UInt8>(15, 225, 245),
                SIMD3<UInt8>(250, 95, 25),
                SIMD3<UInt8>(250, 95, 25),
                SIMD3<UInt8>(15, 225, 245),
            ],
            faces: [0, 1, 2, 0, 2, 3]
        )

        // Reject out-of-range visible opacity (< 0.15 or > 1.00)
        XCTAssertThrowsError(try ArchVizGhostUnderlaySettings(isVisible: true, opacity: 0.10, mesh: ghostMesh)) { error in
            guard case .invalidRenderParameters? = error as? ArchVizRenderFault else {
                XCTFail("Expected invalidRenderParameters, got \(error)")
                return
            }
        }
        XCTAssertThrowsError(try ArchVizGhostUnderlaySettings(isVisible: true, opacity: 1.15, mesh: ghostMesh)) { error in
            guard case .invalidRenderParameters? = error as? ArchVizRenderFault else {
                XCTFail("Expected invalidRenderParameters, got \(error)")
                return
            }
        }

        let baseSnap = try ArchVizRenderSnapshotBuilder.makeSnapshot(
            from: scene,
            headRevisionID: "rev-012",
            purpose: .viewport,
            camera: camera,
            ghostUnderlay: nil
        )
        let hiddenSnap = baseSnap.withTransientControls(
            ghostUnderlay: try ArchVizGhostUnderlaySettings(isVisible: false, opacity: 0.50, mesh: ghostMesh)
        )
        let op15Snap = baseSnap.withTransientControls(
            ghostUnderlay: try ArchVizGhostUnderlaySettings(isVisible: true, opacity: 0.15, mesh: ghostMesh)
        )
        let op50Snap = baseSnap.withTransientControls(
            ghostUnderlay: try ArchVizGhostUnderlaySettings(isVisible: true, opacity: 0.50, mesh: ghostMesh)
        )
        let op100Snap = baseSnap.withTransientControls(
            ghostUnderlay: try ArchVizGhostUnderlaySettings(isVisible: true, opacity: 1.00, mesh: ghostMesh)
        )
        let finalRenderSnap = op100Snap.forOfflineFinalRender()

        // Changing ghost controls or final-render purpose NEVER alters scene/head identity digest
        for variant in [hiddenSnap, op15Snap, op50Snap, op100Snap, finalRenderSnap] {
            XCTAssertEqual(variant.identity, baseSnap.identity)
        }

        let outBase = try renderer.renderOffscreen(baseSnap, width: width, height: height)
        let outHidden = try renderer.renderOffscreen(hiddenSnap, width: width, height: height)
        let out15 = try renderer.renderOffscreen(op15Snap, width: width, height: height)
        let out50 = try renderer.renderOffscreen(op50Snap, width: width, height: height)
        let out100 = try renderer.renderOffscreen(op100Snap, width: width, height: height)
        let outFinal = try renderer.renderOffscreen(finalRenderSnap, width: width, height: height)

        let imgBase = try ArchVizImageCodecAndAnalysis.decodeImage(outBase.pngData)
        let imgHidden = try ArchVizImageCodecAndAnalysis.decodeImage(outHidden.pngData)
        let img15 = try ArchVizImageCodecAndAnalysis.decodeImage(out15.pngData)
        let img50 = try ArchVizImageCodecAndAnalysis.decodeImage(out50.pngData)
        let img100 = try ArchVizImageCodecAndAnalysis.decodeImage(out100.pngData)
        let imgFinal = try ArchVizImageCodecAndAnalysis.decodeImage(outFinal.pngData)

        let captureMask = projectedMask(
            name: "capture-ghost-only",
            worldPoints: [
                SIMD3(2.45, 0.75, 2.15), SIMD3(3.55, 0.75, 2.15),
                SIMD3(2.45, 1.75, 2.15), SIMD3(3.55, 1.75, 2.15)
            ],
            camera: camera,
            width: width,
            height: height,
            insetPixels: 6
        )
        // Non-ghost corner region to confirm ghost only affects capture underlay pixels
        let outsideMask = ArchVizPixelMask(name: "outside-ghost", minX: 10, minY: 10, maxX: 90, maxY: 90)

        let hiddenVsBase = ArchVizImageCodecAndAnalysis.compare(imgHidden, imgBase, in: captureMask)
        let finalVsBase = ArchVizImageCodecAndAnalysis.compare(imgFinal, imgBase, in: captureMask)
        let op15VsBase = ArchVizImageCodecAndAnalysis.compare(img15, imgBase, in: captureMask)
        let op50VsBase = ArchVizImageCodecAndAnalysis.compare(img50, imgBase, in: captureMask)
        let op100VsBase = ArchVizImageCodecAndAnalysis.compare(img100, imgBase, in: captureMask)
        let op15Vs100 = ArchVizImageCodecAndAnalysis.compare(img15, img100, in: captureMask)
        let outsideDiff = ArchVizImageCodecAndAnalysis.compare(img100, imgBase, in: outsideMask)

        XCTAssertGreaterThan(captureMask.pixelCount, 1000)
        XCTAssertLessThanOrEqual(hiddenVsBase.meanAbsoluteRGBDifference, 0.005, "Hidden ghost must not contribute to capture mask")
        XCTAssertLessThanOrEqual(finalVsBase.meanAbsoluteRGBDifference, 0.005, "Final render must exclude ghost underlay")
        XCTAssertFalse(outFinal.ghostVisible)
        XCTAssertGreaterThanOrEqual(op15Vs100.meanAbsoluteRGBDifference, 0.02, "MAE between 0.15 and 1.00 opacity must be >= 0.02")
        XCTAssertGreaterThan(op15VsBase.meanAbsoluteRGBDifference, 0.015)
        XCTAssertGreaterThan(op50VsBase.meanAbsoluteRGBDifference, op15VsBase.meanAbsoluteRGBDifference)
        XCTAssertGreaterThan(op100VsBase.meanAbsoluteRGBDifference, op50VsBase.meanAbsoluteRGBDifference)
        XCTAssertLessThanOrEqual(outsideDiff.meanAbsoluteRGBDifference, 0.005, "Ghost must affect only capture underlay pixels")

        attachPNG(outHidden.pngData, named: "VAL-RENDER-012-ghost-hidden")
        attachPNG(out15.pngData, named: "VAL-RENDER-012-ghost-015")
        attachPNG(out50.pngData, named: "VAL-RENDER-012-ghost-050")
        attachPNG(out100.pngData, named: "VAL-RENDER-012-ghost-100")
        attachPNG(outFinal.pngData, named: "VAL-RENDER-012-final-render-excluded")
        attachJSONReport([
            "assertion": "VAL-RENDER-012",
            "headRevisionID": baseSnap.identity.headRevisionID,
            "sceneDigest": baseSnap.identity.sceneDigest,
            "hiddenVsBaseMAE": hiddenVsBase.meanAbsoluteRGBDifference,
            "finalVsBaseMAE": finalVsBase.meanAbsoluteRGBDifference,
            "op15VsBaseMAE": op15VsBase.meanAbsoluteRGBDifference,
            "op50VsBaseMAE": op50VsBase.meanAbsoluteRGBDifference,
            "op100VsBaseMAE": op100VsBase.meanAbsoluteRGBDifference,
            "op15Vs100MAE": op15Vs100.meanAbsoluteRGBDifference,
            "outsideMaskMAE": outsideDiff.meanAbsoluteRGBDifference
        ], named: "VAL-RENDER-012-metrics")
    }

    // MARK: - VAL-RENDER-035: Area Troffers Produce Controlled Illumination and Soft Nonbinary Shadows

    func testVAL_RENDER_035_AreaTrofferIlluminationAndSoftNonbinaryPenumbra() throws {
        let renderer = try makeRenderer()
        let width = 512
        let height = 384

        // Calibrated room: light matte floor, 2x4 ACT ceiling at 2.7432 m, one centered 2x4 recessed LED troffer,
        // and a suspended horizontal soffit occluder at y = 1.25..1.40 m directly under the troffer to cast a clear
        // soft-shadow umbra + nonbinary penumbra across the floor receiver.
        let roomW = 4.8768 // 16 ft
        let roomD = 4.8768 // 16 ft
        let ceilH = 2.7432 // 9 ft
        let thickness = try RoomArchitecturalWallThickness.interior.meters()

        let floorMat = try makeMaterial(
            "mat.troffer.floor",
            name: "Matte Light Floor",
            albedoResource: "builtin.paint.white",
            tint: RoomPBRColor(red: 0.85, green: 0.86, blue: 0.88),
            roughness: 0.90
        )
        let wallMat = try makeMaterial(
            "mat.troffer.wall",
            name: "Neutral Wall",
            albedoResource: "builtin.paint.greige",
            roughness: 0.90
        )
        let occluderMat = try makeMaterial(
            "mat.troffer.occluder",
            name: "Suspended Shadow Occluder",
            albedoResource: "builtin.fixture.gondola-steel",
            tint: RoomPBRColor(red: 0.30, green: 0.32, blue: 0.35),
            roughness: 0.70
        )
        let materials = [floorMat, wallMat, occluderMat] + (try RoomArchitecturalMaterialCompatibility.canonicalMaterials())

        let corners: [(String, Double, Double)] = [
            ("node.sw", 0, 0), ("node.se", roomW, 0),
            ("node.ne", roomW, roomD), ("node.nw", 0, roomD)
        ]
        let nodes = try corners.map {
            RoomArchitecturalFloorNode(id: try id($0.0), position: RoomArchitecturalPlanPoint(x: $0.1, z: $0.2))
        }
        let walls = try [
            ("wall.south", "node.sw", "node.se"),
            ("wall.east", "node.se", "node.ne"),
            ("wall.north", "node.ne", "node.nw"),
            ("wall.west", "node.nw", "node.sw"),
        ].map {
            RoomArchitecturalWall(
                id: try id($0.0),
                startNodeID: try id($0.1),
                endNodeID: try id($0.2),
                baseElevationMeters: 0,
                heightMeters: ceilH,
                thicknessMeters: thickness,
                startJoin: .miter,
                endJoin: .miter,
                leftFaceMaterialID: wallMat.id,
                rightFaceMaterialID: wallMat.id,
                coveBase: nil
            )
        }
        let footprint = RoomArchitecturalFootprint(
            polygonCorners: corners.map { RoomArchitecturalPlanPoint(x: $0.1, z: $0.2) },
            holes: []
        )
        let slab = try RoomArchitecturalSlab(
            id: try id("slab.receiver"),
            footprint: footprint,
            elevationMeters: 0,
            thicknessMeters: 0.15,
            materialID: floorMat.id
        )
        let ceiling = RoomArchitecturalCeiling(
            id: try id("ceiling.act"),
            variant: .actTwoByFour,
            footprint: footprint,
            elevationMeters: ceilH,
            gridPitch: .twoByFour,
            materialID: wallMat.id
        )
        // Floating soffit / canopy baffle centered at x=2.44, z=1.80, bottom at y=1.25 m, top at y=1.35 m
        let occluderFootprint = RoomArchitecturalFootprint(
            polygonCorners: [
                RoomArchitecturalPlanPoint(x: 1.95, z: 1.45),
                RoomArchitecturalPlanPoint(x: 2.93, z: 1.45),
                RoomArchitecturalPlanPoint(x: 2.93, z: 2.15),
                RoomArchitecturalPlanPoint(x: 1.95, z: 2.15),
            ],
            holes: []
        )
        let occluderSoffit = RoomArchitecturalSoffit(
            id: try id("soffit.occluder"),
            kind: .loweredSoffit,
            footprint: occluderFootprint,
            bottomElevationMeters: 1.25,
            topElevationMeters: 1.38,
            materialID: occluderMat.id
        )

        // Single 2'x4' recessed area troffer centered at grid (row=1, col=3) -> x=2.1336, z=1.8288
        let troffer = try RoomLightingTroffer(
            id: try id("troffer.rx.center"),
            ceilingID: ceiling.id,
            gridRow: 1,
            gridColumn: 3,
            size: .twoByFour,
            center: RoomArchitecturalPlanPoint(x: 2.1336, z: 1.8288),
            elevationMeters: ceilH,
            rotationRadians: 0,
            colorTemperatureKelvin: 4000,
            targetLux: RoomLightingTargetLux(minimumLux: 500, maximumLux: 750)
        )

        let daylight = RoomDaylightSettings(hdri: .eveningInteriorShowcase, sunAzimuthDegrees: 180, sunElevationDegrees: 45)
        let sceneOff = try RoomArchitecturalScene(
            sceneID: try id("scene.troffer.penumbra"),
            planning: RoomArchitecturalPlanningMetadata(authoringSource: .dimensions, note: "Area troffer soft shadow test"),
            materials: materials,
            floorNodes: nodes,
            walls: walls,
            wallOpenings: [],
            slabs: [slab],
            ceilings: [ceiling],
            soffits: [occluderSoffit],
            columns: [],
            chases: [],
            lightingRig: RoomLightingRig(daylight: daylight, troffers: [], strips: [], pendants: [])
        )
        let sceneOn = try sceneOff.replacingLightingRig(
            RoomLightingRig(daylight: daylight, troffers: [troffer], strips: [], pendants: [])
        )

        // Camera looking down at the floor beneath and around the occluder baffle so both lit receiver and soft shadow edge are in frame
        let camera = try ArchVizRenderCamera(
            position: SIMD3(2.44, 1.15, 4.15),
            target: SIMD3(2.44, 0.0, 1.85),
            focalLengthMillimeters: 24,
            verticalCorrection: .none
        )

        let snapOff = try ArchVizRenderSnapshotBuilder.makeSnapshot(
            from: sceneOff,
            headRevisionID: "rev-035-off",
            purpose: .viewport,
            camera: camera,
            sunEnabled: false,
            environmentIntensity: 0.06
        )
        let snapOn = try ArchVizRenderSnapshotBuilder.makeSnapshot(
            from: sceneOn,
            headRevisionID: "rev-035-on",
            purpose: .viewport,
            camera: camera,
            sunEnabled: false,
            environmentIntensity: 0.06
        )

        let outOff = try renderer.renderOffscreen(snapOff, width: width, height: height)
        let outOn = try renderer.renderOffscreen(snapOn, width: width, height: height)
        let imgOff = try ArchVizImageCodecAndAnalysis.decodeImage(outOff.pngData)
        let imgOn = try ArchVizImageCodecAndAnalysis.decodeImage(outOn.pngData)

        // Declared unoccluded lit floor receiver mask (to the left/front of the occluder)
        let litReceiverMask = projectedMask(
            name: "troffer-lit-receiver",
            worldPoints: [
                SIMD3(0.95, 0.0, 1.50), SIMD3(1.50, 0.0, 1.50),
                SIMD3(0.95, 0.0, 2.30), SIMD3(1.50, 0.0, 2.30)
            ],
            camera: camera,
            width: width,
            height: height,
            insetPixels: 2
        )
        // Declared shadow mask spanning from under the occluder across its projected soft shadow edge on the floor
        let shadowMask = projectedMask(
            name: "troffer-soft-shadow-penumbra",
            worldPoints: [
                SIMD3(1.75, 0.0, 1.30), SIMD3(3.20, 0.0, 1.30),
                SIMD3(1.75, 0.0, 2.60), SIMD3(3.20, 0.0, 2.60)
            ],
            camera: camera,
            width: width,
            height: height,
            insetPixels: 2
        )

        let receiverDiff = ArchVizImageCodecAndAnalysis.compare(imgOff, imgOn, in: litReceiverMask, distanceThreshold: 0.03)
        let receiverLumOff = ArchVizImageCodecAndAnalysis.meanLinearLuminance(imgOff, in: litReceiverMask)
        let receiverLumOn = ArchVizImageCodecAndAnalysis.meanLinearLuminance(imgOn, in: litReceiverMask)
        let penumbra = ArchVizImageCodecAndAnalysis.analyzeTrofferPenumbra(
            trofferOff: imgOff,
            trofferOn: imgOn,
            shadowMask: shadowMask,
            litReceiverMask: litReceiverMask
        )

        attachPNG(outOff.pngData, named: "VAL-RENDER-035-troffer-off")
        attachPNG(outOn.pngData, named: "VAL-RENDER-035-troffer-on")
        attachJSONReport([
            "assertion": "VAL-RENDER-035",
            "note": "Simulator Metal visual/correctness verification only; no physical-device performance claim.",
            "headRevisionIDOff": snapOff.identity.headRevisionID,
            "headRevisionIDOn": snapOn.identity.headRevisionID,
            "receiverLumOff": receiverLumOff,
            "receiverLumOn": receiverLumOn,
            "receiverExceedingFraction": receiverDiff.fractionExceedingDistanceThreshold,
            "shadowPixelCount": penumbra.pixelCount,
            "shadowMinRatio": penumbra.minLuminanceRatio,
            "shadowMaxRatio": penumbra.maxLuminanceRatio,
            "penumbraIntermediatePixelCount": penumbra.intermediatePixelCount,
            "penumbraIntermediateFraction": penumbra.intermediatePixelFraction,
            "penumbraDistinctIntermediateLevels": penumbra.distinctIntermediateLevels
        ], named: "VAL-RENDER-035-metrics")

        XCTAssertGreaterThan(litReceiverMask.pixelCount, 400)
        XCTAssertGreaterThan(receiverLumOn, receiverLumOff + 0.06, "Area troffer ON must clearly illuminate receiver mask")
        XCTAssertGreaterThanOrEqual(receiverDiff.fractionExceedingDistanceThreshold, 0.50)

        XCTAssertGreaterThan(shadowMask.pixelCount, 1000)
        XCTAssertLessThan(penumbra.minLuminanceRatio, 0.45, "Shadow mask must contain an occluded umbra/dark region")
        XCTAssertGreaterThan(penumbra.maxLuminanceRatio, 0.65, "Shadow mask must span into lit floor across the shadow edge")
        XCTAssertGreaterThanOrEqual(penumbra.intermediatePixelCount, 30, "Soft shadow must contain nonbinary intermediate penumbra pixels")
        XCTAssertGreaterThanOrEqual(penumbra.distinctIntermediateLevels, 4, "Penumbra must exhibit multiple nonbinary intermediate radiance levels")
    }

    // MARK: - Typed Fault Translation Without False Success

    func testRendererTranslatesAllFaultClassesWithoutFalseSuccess() throws {
        let scene = try makeCalibratedPharmacyScene(includeACTCeilingAndTroffers: false, includeFixtures: false)
        let camera = try ArchVizRenderCamera(
            position: SIMD3(3.0, 1.5, 4.0),
            target: SIMD3(3.0, 1.3, 0.5)
        )
        let snapshot = try ArchVizRenderSnapshotBuilder.makeSnapshot(
            from: scene,
            headRevisionID: "rev-faults",
            purpose: .viewport,
            camera: camera
        )

        // Init-time faults: device, shader, pipeline
        XCTAssertThrowsError(try RoomArchVizRenderer(faultInjection: .metalDeviceUnavailable)) { error in
            XCTAssertEqual(error as? ArchVizRenderFault, .metalDeviceUnavailable)
        }
        XCTAssertThrowsError(
            try RoomArchVizRenderer(faultInjection: .shaderCompilationFailed(function: "archviz_pbr_fragment", reason: "syntax"))
        ) { error in
            XCTAssertEqual(
                error as? ArchVizRenderFault,
                .shaderCompilationFailed(function: "archviz_pbr_fragment", reason: "syntax")
            )
        }
        XCTAssertThrowsError(
            try RoomArchVizRenderer(faultInjection: .pipelineCreationFailed(pipeline: "archviz-opaque-pbr", reason: "format"))
        ) { error in
            XCTAssertEqual(
                error as? ArchVizRenderFault,
                .pipelineCreationFailed(pipeline: "archviz-opaque-pbr", reason: "format")
            )
        }

        // Render-time faults: texture, acceleration-structure, allocation, command-buffer, writer, cancellation
        let renderFaultCases: [(RoomArchVizRenderer.InjectedFault, ArchVizRenderFault)] = [
            (
                .textureCreationFailed(resourceID: "*", reason: "corrupt PNG"),
                .textureCreationFailed(resourceID: "*", reason: "corrupt PNG")
            ),
            (
                .accelerationStructureFailed(reason: "BLAS build unsupported"),
                .accelerationStructureFailed(reason: "BLAS build unsupported")
            ),
            (
                .allocationFailed(resource: "hdr-color", byteCount: 33_554_432),
                .allocationFailed(resource: "hdr-color", byteCount: 33_554_432)
            ),
            (
                .commandBufferFailed(stage: "offscreen-commit", reason: "GPU timeout"),
                .commandBufferFailed(stage: "offscreen-commit", reason: "GPU timeout")
            ),
            (
                .imageWriterFailed(format: "png", reason: "disk full"),
                .imageWriterFailed(format: "png", reason: "disk full")
            ),
            (
                .cancelled(operation: "offscreen-render"),
                .cancelled(operation: "offscreen-render")
            ),
        ]

        for (injected, expected) in renderFaultCases {
            let faultRenderer = try RoomArchVizRenderer(faultInjection: injected)
            if case .accelerationStructureFailed = injected {
                XCTAssertThrowsError(try faultRenderer.validateAccelerationStructureSupport()) { error in
                    XCTAssertEqual(error as? ArchVizRenderFault, expected)
                }
            }
            XCTAssertThrowsError(try faultRenderer.renderOffscreen(snapshot, width: 128, height: 128)) { error in
                XCTAssertEqual(error as? ArchVizRenderFault, expected, "Unexpected fault for \(injected)")
            }
        }
    }
}
