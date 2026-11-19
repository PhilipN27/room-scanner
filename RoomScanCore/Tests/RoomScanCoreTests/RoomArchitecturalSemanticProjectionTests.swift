import Foundation
import XCTest
@testable import RoomScanCore

/// Golden and invariant checks for the read-only semantic compatibility projection.
/// Expected values come from the inch-defined fixture geometry, not from the projection code.
/// Each projected identifier is a golden value computed outside Swift with
/// `printf '%s' '<architectural identifier>' | shasum -a 256`, so the digest rule is checked
/// independently of `RoomSHA256`.
final class RoomArchitecturalSemanticProjectionTests: XCTestCase {
    private let tolerance = 1e-12
    private let projectID = "project-001"
    private let revisionID = "revision-002"
    private let date = Date(timeIntervalSince1970: 1_704_067_200)

    /// Architectural identifier mapped to `arch-` plus the lowercase SHA-256 of its UTF-8 bytes.
    /// The omitted and punctuation or case variants are included so tests can prove they never
    /// appear under a relabeled identifier or alias another element.
    private let goldenSemanticIDs: [String: String] = [
        "wall.east": "arch-d1c3c9fb2a1e9f8b12174b9d6e50924469e24961a6e10ccef8b40e050fd10d1a",
        "wall.north.east": "arch-eec9afcc2f7b511cdeaff2eb65e8d2c5cb6454da611702b7421a349f82ef5222",
        "wall.north.west": "arch-0c2bd053439424003f78c3b68f6865d854d326ba24448920df7b888c1bdc7656",
        "wall.partition": "arch-a04da0898f9eb4425c9e584e961c88a4abb2690416e3ee9fbbfbfc517e189bc1",
        "wall.south.east": "arch-2a424c4802ef2b18cf386ccbdc4bdc0af90c83afc852299905ca26a95c462aaa",
        "wall.south.west": "arch-49ad68b0e7b7ef35b9ab7f78e545714e1417b83ef7380437a166e0761079903a",
        "wall.west": "arch-cd3fc661b924a1583450f17dbc8cadfa1ebf3e572de399ce4c0a28c015eb37f5",
        "opening.door.bay-a": "arch-d3cfb005d6087e8817274008cb8d86a4480892017b1615c84002eaba4397d2ee",
        "opening.drive-thru": "arch-2fbbe60e7c8a628f259e17e1116685f735cb551b448a9caf7ec417de9054f87e",
        "opening.portal": "arch-63710c3d10e7b1bfc5209cdd64e0086a667f681100837123e32882a4a55dd8aa",
        "opening.rx.pickup": "arch-0ae76407e36651efcc68039c06895500c41b48de4a478eaf89d614f66b17a844",
        "opening.storefront.east": "arch-a8cad89c43b58214d1394b843571ec1cd2b0621a60286347ae63a413d2b20c07",
        "slab.floor": "arch-60232061609538924bfaf4b84207469212d4e87333d46868e6ab3d7c5872fca7",
        "ceiling.act.bay-a": "arch-cd1d916b47d085c6aab6232428564e722f7f5030e177b94c9da8318bfc665e0c",
        "ceiling.drywall.bay-b": "arch-205e28893dbcb61b6d5b32d5532e3bd20e45e68c8abfafb3a31f1e84600add55",
        "column.rect.center": "arch-2b404e5c5ef877d72371aa5ab6c8ba8e54348b9b94b4aee236ace3ccbe68f3dc",
        "column.round.corner": "arch-c77efc3179c1a6bba68648ceae05a2a46b61708cd1b7d3ae37ba9ef41ef4f1f4",
        "wall.raised": "arch-8963822ab333819fbb30e7a3dff9baf5771be604ae3b52ec383cf8751d3bba39",
        "opening.raised": "arch-f4ebd4bd9f3b57c6435c63a71901915299be9fd38cd361535acf3248bed9f1c9",
        "soffit.bulkhead.partition": "arch-535e0a585d491c33aa0be72a1d3b3ba120467b2c26e20cd09df42ce5cf87384e",
        "chase.wet-wall.sw": "arch-adfcb07b3c9f552904a1daf79f650a6dcd27f5b8d03bf6f09b4705c715dec0cd",
        "hole.shaft": "arch-12b6543c792d924775bd09f64faaa05edec91765b66495d8d59a96ad869c7e34",
        "wall-east": "arch-4818a0001cb7547b1b9d04217bc495272666d8c9cd34b3fa47c6ea61761ca0bf",
        "wall_east": "arch-23e86be384e98f284ce0682cba45ec6c6b2690cd005fa820f208f1b54ec56ec1",
        "Wall.east": "arch-f4ec5f67f31c50e5e58a932d940e7caedcd9dd9c016c909b2326e85f8ebb48d7",
        "wall.east.": "arch-e01e0520d7e962dd191064ad9045dbe77051c12156a25b3ecc8e96894dcfb95f",
        "wall..east": "arch-03276c0913fd0a8d33f2907c2ec3a418ec73e47efc9003cd13f24e3f422eded2",
        "wall.east.0": "arch-1f30f96b6dc51ad3f48daa2b4072d3488fa6ff5880c1b2aa035c8df8cfaf25f8",
        "wall.a": "arch-c0a7124954cd981f656d2648e94b9d2db78de5fe33d38a7a15121c3da2b39efe",
        "wall-a": "arch-a103e1bcb650249adb29882db73137db9d9b63bbe2321a31d7f3ee854430c56c",
        "wall_a": "arch-4bb5cdde2dde3a8d9777370024b21e497cffb2bf99407598874420a6c75b4053",
    ]

    // MARK: VAL-CORE-016 structural mapping and omissions

    func testPharmacyBayMapsEachSupportedFamilyToItsStructuralKindAndOmitsTheRest() throws {
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        let snapshot = project(scene)

        let rawKinds: [String: String] = [
            "wall.east": "wall",
            "wall.north.east": "wall",
            "wall.north.west": "wall",
            "wall.partition": "wall",
            "wall.south.east": "wall",
            "wall.south.west": "wall",
            "wall.west": "wall",
            "opening.door.bay-a": "door",
            "opening.drive-thru": "window",
            "opening.portal": "opening",
            "opening.rx.pickup": "opening",
            "opening.storefront.east": "window",
            "slab.floor": "floor",
            "ceiling.act.bay-a": "ceiling",
            "ceiling.drywall.bay-b": "ceiling",
            "column.rect.center": "column",
            "column.round.corner": "column",
        ]
        var expectedKinds: [String: String] = [:]
        for (architecturalID, kind) in rawKinds {
            expectedKinds[try semanticID(architecturalID)] = kind
        }
        XCTAssertEqual(
            Dictionary(uniqueKeysWithValues: snapshot.structuralElements.map { ($0.id, $0.kind) }),
            expectedKinds
        )
        XCTAssertEqual(
            snapshot.structuralElements.map(\.id),
            expectedKinds.keys.sorted(),
            "Elements must be sorted by mapped semantic identifier."
        )
        XCTAssertTrue(snapshot.objectElements.isEmpty, "Architectural projection never fabricates objects.")
        XCTAssertEqual(snapshot.units, "meters")
        XCTAssertEqual(snapshot.accuracyDisclaimer, scene.planning.disclaimer)
        XCTAssertEqual(snapshot.projectID, projectID)
        XCTAssertEqual(snapshot.revisionID, revisionID)

        // Soffits, chases, and the void hole have no structural kind here, so neither their raw
        // identifiers nor their mapped identifiers may appear under any label or polygon.
        let encoded = try String(decoding: JSONEncoder().encode(snapshot), as: UTF8.self)
        for omitted in ["soffit.bulkhead.partition", "chase.wet-wall.sw", "hole.shaft"] {
            XCTAssertFalse(encoded.contains(omitted), "\(omitted) must be omitted from the compatibility view.")
            XCTAssertFalse(encoded.contains(try semanticID(omitted)), "The mapped \(omitted) must be omitted too.")
        }
        XCTAssertEqual(snapshot.structuralElements.count, expectedKinds.count)
    }

    func testEveryProjectedElementCarriesManualArchitecturalProvenanceWithoutCaptureClaims() throws {
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        let snapshot = project(scene)
        let hostWalls: [String: String] = [
            "opening.door.bay-a": "wall.south.west",
            "opening.drive-thru": "wall.north.east",
            "opening.portal": "wall.north.west",
            "opening.rx.pickup": "wall.partition",
            "opening.storefront.east": "wall.east",
        ]
        let architecturalByID = architecturalIdentifiersBySemanticID()

        for element in snapshot.structuralElements {
            let source = try XCTUnwrap(architecturalByID[element.id], element.id)
            XCTAssertNotEqual(element.id, source, "The projected identifier is never the raw identifier.")
            XCTAssertEqual(element.origin, .manual, element.id)
            XCTAssertEqual(element.mobility, .structural, element.id)
            let provenance = try XCTUnwrap(element.provenance, element.id)
            XCTAssertEqual(provenance.framework, "RoomArchitecturalScene", element.id)
            XCTAssertEqual(
                provenance.sourceIdentifier,
                source,
                "The exact original architectural identifier stays in provenance."
            )
            XCTAssertEqual(provenance.classificationConfidence, .unknown, element.id)
            XCTAssertEqual(provenance.flattenedAttributeIdentifiers, [], element.id)
            XCTAssertNil(provenance.captureAttemptID, "A capture-free scene must not fabricate capture provenance.")
            XCTAssertNil(provenance.coordinateSpaceEpochID, "A capture-free scene must not fabricate coordinate provenance.")
            XCTAssertNotEqual(provenance.framework, "RoomPlan", element.id)
            XCTAssertEqual(
                provenance.parentSourceIdentifier,
                hostWalls[source] ?? scene.sceneID.rawValue,
                "Openings name their exact host wall. Other elements name the exact scene."
            )
        }
    }

    // MARK: VAL-CORE-016 mapped identifiers against independent digests

    func testProjectedIdentifiersMatchIndependentSHA256GoldensAndPassTheStoreGrammar() throws {
        let snapshot = try pharmacySnapshot()
        let architecturalByID = architecturalIdentifiersBySemanticID()
        XCTAssertEqual(Set(snapshot.structuralElements.map(\.id)).count, snapshot.structuralElements.count)

        for element in snapshot.structuralElements {
            let source = try XCTUnwrap(architecturalByID[element.id], element.id)
            XCTAssertEqual(element.id, goldenSemanticIDs[source], "Mapped identifier for \(source).")
            XCTAssertEqual(element.id.count, 69, element.id)
            XCTAssertTrue(element.id.hasPrefix("arch-"), element.id)
            let digest = element.id.dropFirst(5)
            XCTAssertEqual(digest.count, 64, element.id)
            XCTAssertTrue(digest.allSatisfy { $0.isHexDigit && !$0.isUppercase }, element.id)
            XCTAssertTrue(RoomPathValidation.isSafeStableIdentifier(element.id), element.id)
        }
    }

    func testPunctuationWallVariantsInOneSceneProjectToDistinctElementsWithExactSources() throws {
        // Three walls whose identifiers differ only by punctuation. A dot-to-dash rewrite would
        // alias the first two, so each must keep its own mapped identifier and exact provenance.
        let nodes = [
            try RoomArchitecturalSceneFixtures.node("node.a", 0, 0),
            try RoomArchitecturalSceneFixtures.node("node.b", 96, 0),
            try RoomArchitecturalSceneFixtures.node("node.c", 0, 48),
            try RoomArchitecturalSceneFixtures.node("node.d", 96, 48),
            try RoomArchitecturalSceneFixtures.node("node.e", 0, 96),
            try RoomArchitecturalSceneFixtures.node("node.f", 96, 96),
        ]
        let walls = [
            try RoomArchitecturalSceneFixtures.wall("wall.a", from: "node.a", to: "node.b"),
            try RoomArchitecturalSceneFixtures.wall("wall-a", from: "node.c", to: "node.d"),
            try RoomArchitecturalSceneFixtures.wall("wall_a", from: "node.e", to: "node.f"),
        ]
        let scene = try RoomArchitecturalSceneFixtures.makeScene(floorNodes: nodes, walls: walls)
        let snapshot = project(scene)

        let sources = ["wall.a", "wall-a", "wall_a"]
        XCTAssertEqual(snapshot.structuralElements.count, 3)
        XCTAssertEqual(
            snapshot.structuralElements.map(\.id),
            try sources.map { try semanticID($0) }.sorted()
        )
        for source in sources {
            let projected = try element(source, in: snapshot)
            XCTAssertEqual(projected.kind, "wall")
            XCTAssertEqual(projected.provenance?.sourceIdentifier, source)
            XCTAssertEqual(projected.provenance?.parentSourceIdentifier, scene.sceneID.rawValue)
        }
    }

    // MARK: VAL-CORE-016 center-based right-handed transforms

    func testWallsSpanStartToEndWithMidpointElevationAndRightHandedBasis() throws {
        let snapshot = try pharmacySnapshot()

        // Horizontal run (0,0) to (96,0) inches, 96 inches tall, 6 inches thick.
        let northWest = try element("wall.north.west", in: snapshot)
        XCTAssertEqual(northWest.dimensionsMeters.width, try m(96), accuracy: tolerance)
        XCTAssertEqual(northWest.dimensionsMeters.height, try m(96), accuracy: tolerance)
        XCTAssertEqual(northWest.dimensionsMeters.depth, try m(6), accuracy: tolerance)
        try assertFrame(northWest, origin: (try m(48), try m(48), 0), xAxis: (1, 0))

        // Partition (96,0) to (96,120) inches, 4.75 inches thick. Its local X follows +Z.
        let partition = try element("wall.partition", in: snapshot)
        XCTAssertEqual(partition.dimensionsMeters.width, try m(120), accuracy: tolerance)
        XCTAssertEqual(partition.dimensionsMeters.depth, try m(4.75), accuracy: tolerance)
        try assertFrame(partition, origin: (try m(96), try m(48), try m(60)), xAxis: (0, 1))
    }

    func testOpeningsSitOnTheirHostCenterlineAtSillHeadMidpoint() throws {
        let snapshot = try pharmacySnapshot()

        // Host runs (96,120) to (0,120). Center is 12 + 18 = 30 inches along it.
        let door = try element("opening.door.bay-a", in: snapshot)
        XCTAssertEqual(door.kind, "door")
        XCTAssertEqual(door.dimensionsMeters.width, try m(36), accuracy: tolerance)
        XCTAssertEqual(door.dimensionsMeters.height, try m(84), accuracy: tolerance)
        XCTAssertEqual(door.dimensionsMeters.depth, try m(6), accuracy: tolerance)
        try assertFrame(door, origin: (try m(66), try m(42), try m(120)), xAxis: (-1, 0))

        // Pass-through in the partition: sill 42, head 84 inches, midpoint 63 inches.
        let pickup = try element("opening.rx.pickup", in: snapshot)
        XCTAssertEqual(pickup.kind, "opening")
        XCTAssertEqual(pickup.dimensionsMeters.height, try m(42), accuracy: tolerance)
        XCTAssertEqual(pickup.dimensionsMeters.depth, try m(4.75), accuracy: tolerance)
        try assertFrame(pickup, origin: (try m(96), try m(63), try m(66)), xAxis: (0, 1))

        let storefront = try element("opening.storefront.east", in: snapshot)
        XCTAssertEqual(storefront.kind, "window")
        try assertFrame(storefront, origin: (try m(144), try m(48), try m(60)), xAxis: (0, 1))

        let driveThru = try element("opening.drive-thru", in: snapshot)
        XCTAssertEqual(driveThru.kind, "window")
        XCTAssertEqual(driveThru.dimensionsMeters.height, try m(48), accuracy: tolerance)
        try assertFrame(driveThru, origin: (try m(120), try m(60), 0), xAxis: (1, 0))

        let portal = try element("opening.portal", in: snapshot)
        XCTAssertEqual(portal.kind, "opening")
        // The portal spans 12 to 48 in on wall.north.west, so its centerline sits at 30 in.
        try assertFrame(portal, origin: (try m(30), try m(42), 0), xAxis: (1, 0))
    }

    func testHostBaseElevationRaisesWallAndOpeningTogether() throws {
        let nodes = [
            try RoomArchitecturalSceneFixtures.node("node.a", 0, 0),
            try RoomArchitecturalSceneFixtures.node("node.b", 96, 0),
        ]
        let wall = RoomArchitecturalWall(
            id: try RoomArchitecturalSceneFixtures.identifier("wall.raised"),
            startNodeID: try RoomArchitecturalSceneFixtures.identifier("node.a"),
            endNodeID: try RoomArchitecturalSceneFixtures.identifier("node.b"),
            baseElevationMeters: try m(12),
            heightMeters: try m(96),
            thicknessMeters: try m(6),
            startJoin: .miter,
            endJoin: .miter,
            leftFaceMaterialID: try RoomArchitecturalSceneFixtures.identifier(RoomArchitecturalSceneFixtures.finishMaterial),
            rightFaceMaterialID: try RoomArchitecturalSceneFixtures.identifier(RoomArchitecturalSceneFixtures.finishMaterial),
            coveBase: nil
        )
        let window = try RoomArchitecturalSceneFixtures.opening(
            "opening.raised",
            host: "wall.raised",
            offsetInches: 12,
            widthInches: 36,
            sillInches: 36,
            headInches: 84,
            kind: .rxPassThrough(RoomRxPassThroughSpecification(role: .pickUp, glazing: .security))
        )
        let scene = try RoomArchitecturalSceneFixtures.makeScene(
            floorNodes: nodes,
            walls: [wall],
            wallOpenings: [window]
        )
        let snapshot = project(scene)

        // Wall center: base 12 in plus half of 96 in. Opening center: base 12 in plus 60 in.
        try assertFrame(try element("wall.raised", in: snapshot), origin: (try m(48), try m(60), 0), xAxis: (1, 0))
        try assertFrame(try element("opening.raised", in: snapshot), origin: (try m(30), try m(72), 0), xAxis: (1, 0))
    }

    // MARK: VAL-CORE-016 slab and ceiling contours

    func testSlabTopSurfaceAndCeilingContoursMapBackToTheirFootprints() throws {
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        let snapshot = project(scene)

        // Slab footprint 144 by 120 inches with its top at elevation 0 and 6 inches thick.
        let floor = try element("slab.floor", in: snapshot)
        XCTAssertEqual(floor.dimensionsMeters.width, try m(144), accuracy: tolerance)
        XCTAssertEqual(floor.dimensionsMeters.height, try m(6), accuracy: tolerance)
        XCTAssertEqual(floor.dimensionsMeters.depth, try m(120), accuracy: tolerance)
        try assertFrame(floor, origin: (try m(72), try m(-3), try m(60)), xAxis: (1, 0))
        let floorContour = try XCTUnwrap(floor.polygonCorners)
        XCTAssertEqual(floorContour.count, 4, "The hole is not part of the compatibility contour.")
        try assertContourMapsTo(
            floor,
            footprint: [(0, 0), (144, 0), (144, 120), (0, 120)],
            elevation: 0
        )

        // Ceiling at 108 inches over the ACT bay, and the drywall bay beside it.
        let act = try element("ceiling.act.bay-a", in: snapshot)
        XCTAssertEqual(act.dimensionsMeters.width, try m(96), accuracy: tolerance)
        XCTAssertEqual(act.dimensionsMeters.height, 0, "A ceiling is a zero-height plane.")
        XCTAssertEqual(act.dimensionsMeters.depth, try m(120), accuracy: tolerance)
        try assertFrame(act, origin: (try m(48), try m(108), try m(60)), xAxis: (1, 0))
        try assertContourMapsTo(act, footprint: [(0, 0), (96, 0), (96, 120), (0, 120)], elevation: 108)

        let drywall = try element("ceiling.drywall.bay-b", in: snapshot)
        try assertContourMapsTo(
            drywall,
            footprint: [(96, 0), (144, 0), (144, 120), (96, 120)],
            elevation: 108
        )
    }

    // MARK: VAL-CORE-016 columns

    func testColumnsKeepDeclaredRotationAndUseDiameterForRoundSections() throws {
        let snapshot = try pharmacySnapshot()

        // Rectangular 8 by 8 inch column rotated 0.5 rad about +Y, centered at (48, 60) inches.
        let rectangular = try element("column.rect.center", in: snapshot)
        XCTAssertEqual(rectangular.dimensionsMeters.width, try m(8), accuracy: tolerance)
        XCTAssertEqual(rectangular.dimensionsMeters.height, try m(108), accuracy: tolerance)
        XCTAssertEqual(rectangular.dimensionsMeters.depth, try m(8), accuracy: tolerance)
        try assertFrame(
            rectangular,
            origin: (try m(48), try m(54), try m(60)),
            xAxis: (cos(0.5), -sin(0.5))
        )

        // Round 10 inch column uses its diameter for both plan dimensions and has no turn.
        let round = try element("column.round.corner", in: snapshot)
        XCTAssertEqual(round.dimensionsMeters.width, try m(10), accuracy: tolerance)
        XCTAssertEqual(round.dimensionsMeters.depth, try m(10), accuracy: tolerance)
        try assertFrame(round, origin: (try m(132), try m(54), try m(108)), xAxis: (1, 0))
    }

    // MARK: VAL-CORE-016 determinism and derivation

    func testProjectionIsDeterministicAndIdenticalAfterCanonicalRoundTrip() throws {
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        let first = project(scene)
        XCTAssertEqual(project(scene), first)

        let roundTripped = try RoomArchitecturalSceneCodec.decode(
            try RoomArchitecturalSceneCodec.encode(scene)
        )
        XCTAssertEqual(project(roundTripped), first, "Bytes that decode to the same scene must project identically.")
        // Default JSONEncoder key order follows a per-process hash seed, so compare sorted-key bytes.
        let canonical = JSONEncoder()
        canonical.outputFormatting = [.sortedKeys]
        XCTAssertEqual(try canonical.encode(project(roundTripped)), try canonical.encode(first))
    }

    func testEmptySceneProjectsNoElementsAndFabricatesNothing() throws {
        let snapshot = project(try RoomArchitecturalSceneFixtures.makeScene())
        XCTAssertTrue(snapshot.structuralElements.isEmpty)
        XCTAssertTrue(snapshot.objectElements.isEmpty)
        XCTAssertFalse(snapshot.accuracyDisclaimer.isEmpty, "Every semantic snapshot must keep a disclaimer.")
    }

    // MARK: VAL-CORE-016 capture provenance binding

    func testCaptureProvenanceIsCopiedOnlyWhenTheRevisionBindsBothIdentifiers() throws {
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        let bound = RoomRevisionEvidencePlan(
            source: .roomPlan,
            artifacts: [],
            captureAttemptID: "attempt-001",
            coordinateSpaceEpochID: "epoch-001"
        )
        let boundSnapshot = RoomArchitecturalSemanticProjection.structuralSnapshot(
            scene: scene,
            projectID: projectID,
            revisionID: revisionID,
            captureEvidence: bound
        )
        for element in boundSnapshot.structuralElements {
            XCTAssertEqual(element.provenance?.captureAttemptID, "attempt-001", element.id)
            XCTAssertEqual(element.provenance?.coordinateSpaceEpochID, "epoch-001", element.id)
        }

        let halfBound = RoomRevisionEvidencePlan(
            source: .roomPlan,
            artifacts: [],
            captureAttemptID: "attempt-001",
            coordinateSpaceEpochID: nil
        )
        let fixture = RoomRevisionEvidencePlan(source: .deterministicFixture, artifacts: [])
        for evidence in [halfBound, fixture] {
            let snapshot = RoomArchitecturalSemanticProjection.structuralSnapshot(
                scene: scene,
                projectID: projectID,
                revisionID: revisionID,
                captureEvidence: evidence
            )
            for element in snapshot.structuralElements {
                XCTAssertNil(element.provenance?.captureAttemptID, element.id)
                XCTAssertNil(element.provenance?.coordinateSpaceEpochID, element.id)
            }
        }
    }

    // MARK: VAL-CORE-016 revision-level compatibility accessor

    func testSceneFreeRevisionReturnsItsStoredSemanticSnapshotExactly() throws {
        let stored = RoomSemanticSnapshot(
            projectID: projectID,
            revisionID: revisionID,
            units: "meters",
            accuracyDisclaimer: "Legacy estimate.",
            structuralElements: [
                RoomSemanticElement(
                    id: "legacy-wall",
                    kind: "wall",
                    label: "Legacy wall",
                    dimensionsMeters: RoomDimensions(width: 3, height: 2.4, depth: 0.2),
                    transform: identityTransform(),
                    mobility: .structural,
                    origin: .legacyUnknown
                ),
            ],
            objectElements: [
                RoomSemanticElement(
                    id: "legacy-desk",
                    kind: "desk",
                    label: "Desk",
                    dimensionsMeters: RoomDimensions(width: 1, height: 1, depth: 1),
                    transform: identityTransform(),
                    mobility: .fixed
                ),
            ]
        )
        let revision = makeRevision(semanticSnapshot: stored, scene: nil, captureEvidence: nil)
        XCTAssertEqual(revision.compatibilitySemanticSnapshot, stored)
    }

    func testSceneBearingRevisionRegeneratesTheProjectionAndNeverChangesItsRawPayload() throws {
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        let raw = RoomSemanticSnapshot(
            projectID: projectID,
            revisionID: revisionID,
            units: "meters",
            accuracyDisclaimer: "Raw capture estimate.",
            structuralElements: [
                RoomSemanticElement(
                    id: "raw-capture-wall",
                    kind: "wall",
                    label: "Raw capture wall",
                    dimensionsMeters: RoomDimensions(width: 5, height: 2.5, depth: 0.1),
                    mobility: .structural,
                    origin: .roomPlan
                ),
            ],
            objectElements: []
        )
        let revision = makeRevision(semanticSnapshot: raw, scene: scene, captureEvidence: nil)
        let before = revision

        let compatibility = revision.compatibilitySemanticSnapshot
        XCTAssertEqual(compatibility, project(scene), "The view is regenerated from the scene.")
        XCTAssertNotEqual(compatibility, raw, "A scene-bearing revision must not expose the stale raw elements.")
        XCTAssertEqual(revision.compatibilitySemanticSnapshot, compatibility, "Repeated access is deterministic.")
        XCTAssertEqual(revision, before, "Reading the view must not mutate the revision.")
        XCTAssertEqual(revision.payload.semanticSnapshot, raw)
    }

    func testSceneBearingRevisionCopiesOnlyItsBoundCaptureIdentifiers() throws {
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        let evidence = RoomRevisionEvidencePlan(
            source: .roomPlan,
            artifacts: [],
            captureAttemptID: "attempt-001",
            coordinateSpaceEpochID: "epoch-001"
        )
        let revision = makeRevision(
            semanticSnapshot: project(scene),
            scene: scene,
            captureEvidence: evidence
        )
        for element in revision.compatibilitySemanticSnapshot.structuralElements {
            XCTAssertEqual(element.provenance?.captureAttemptID, "attempt-001", element.id)
            XCTAssertEqual(element.provenance?.coordinateSpaceEpochID, "epoch-001", element.id)
        }
    }

    // MARK: VAL-CORE-016 consumers accept the projection directly

    func testUnmodifiedRevisionEditorAcceptsTheProjectionAndEditsItByMappedIdentifier() throws {
        let snapshot = try pharmacySnapshot()
        let wallID = try semanticID("wall.north.west")
        let doorID = try semanticID("opening.door.bay-a")

        var editor = try RoomRevisionEditor(
            payload: RoomRevisionPayload(semanticSnapshot: snapshot, annotations: [], measurements: [], photos: [])
        )
        try editor.renameElement(id: wallID, label: "North west wall")
        try editor.updateDimensions(
            id: wallID,
            dimensions: RoomDimensions(width: 2.4384, height: 2.4384, depth: 0.1524)
        )
        try editor.addSpatialAnnotation(
            id: "annotation-001",
            text: "Confirm the door finish.",
            createdAt: date,
            point: nil,
            attachedElementID: doorID
        )
        let edited = editor.payload.semanticSnapshot
        XCTAssertEqual(edited.structuralElements.first { $0.id == wallID }?.label, "North west wall")
        XCTAssertEqual(editor.payload.annotations.first?.attachedElementID, doorID)
        XCTAssertEqual(edited.structuralElements.count, snapshot.structuralElements.count)

        // The unmodified editor still rejects the raw dotted architectural identifier.
        var dotted = snapshot
        dotted.structuralElements[0].id = "wall.north.west"
        XCTAssertThrowsError(
            try RoomRevisionEditor(
                payload: RoomRevisionPayload(semanticSnapshot: dotted, annotations: [], measurements: [], photos: [])
            )
        ) { error in
            XCTAssertEqual(error as? RoomRevisionEditorError, .invalidIdentifier("wall.north.west"))
        }

        // The floor-plan consumer reads the same mapped identifiers and edited label.
        let plan = try RoomFloorPlanProjection.make(from: edited)
        XCTAssertEqual(Set(plan.items.map(\.id)), Set(snapshot.structuralElements.map(\.id)))
        XCTAssertEqual(plan.items.first { $0.id == wallID }?.label, "North west wall")
    }

    // MARK: Helpers

    private func project(_ scene: RoomArchitecturalScene) -> RoomSemanticSnapshot {
        RoomArchitecturalSemanticProjection.structuralSnapshot(
            scene: scene,
            projectID: projectID,
            revisionID: revisionID,
            captureEvidence: nil
        )
    }

    private func pharmacySnapshot() throws -> RoomSemanticSnapshot {
        project(try RoomArchitecturalSceneFixtures.pharmacyBay())
    }

    private func semanticID(_ architecturalID: String) throws -> String {
        try XCTUnwrap(goldenSemanticIDs[architecturalID], "No golden digest for \(architecturalID).")
    }

    private func architecturalIdentifiersBySemanticID() -> [String: String] {
        Dictionary(uniqueKeysWithValues: goldenSemanticIDs.map { ($0.value, $0.key) })
    }

    private func makeRevision(
        semanticSnapshot: RoomSemanticSnapshot,
        scene: RoomArchitecturalScene?,
        captureEvidence: RoomRevisionEvidencePlan?
    ) -> RoomRevisionPackage {
        RoomRevisionPackage(
            manifest: RoomRevisionManifest(
                revisionID: revisionID,
                projectID: projectID,
                parentRevisionID: "revision-001",
                reason: .edit,
                createdAt: Date(timeIntervalSince1970: 1_704_067_200),
                immutable: true,
                restoredFromRevisionID: nil,
                captureEvidence: captureEvidence,
                evidenceCompatibility: .strict
            ),
            payload: RoomRevisionPayload(
                semanticSnapshot: semanticSnapshot,
                annotations: [],
                measurements: [],
                photos: []
            ),
            architecturalScene: scene
        )
    }

    /// Looks up an element by its original architectural identifier.
    private func element(_ architecturalID: String, in snapshot: RoomSemanticSnapshot) throws -> RoomSemanticElement {
        let id = try semanticID(architecturalID)
        return try XCTUnwrap(snapshot.structuralElements.first { $0.id == id }, "Missing \(architecturalID).")
    }

    private func m(_ inches: Double) throws -> Double {
        try RoomArchitecturalUnits.meters(fromInches: inches)
    }

    /// Checks the column-major transform against an independently written frame. Local X is the
    /// plan direction, local Y is up, and local Z is `Y x X` in a right-handed Y-up system.
    private func assertFrame(
        _ element: RoomSemanticElement,
        origin: (Double, Double, Double),
        xAxis: (Double, Double),
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let values: [Double] = try XCTUnwrap(
            element.transform?.columnMajorValues,
            element.id,
            file: file,
            line: line
        )
        XCTAssertEqual(values.count, 16, element.id, file: file, line: line)
        let expected: [Double] = [
            xAxis.0, 0, xAxis.1, 0,
            0, 1, 0, 0,
            -xAxis.1, 0, xAxis.0, 0,
            origin.0, origin.1, origin.2, 1,
        ]
        for (actual, want) in zip(values, expected) {
            XCTAssertEqual(actual, want, accuracy: tolerance, element.id, file: file, line: line)
        }

        let x = Array(values[0..<3])
        let y = Array(values[4..<7])
        let z = Array(values[8..<11])
        let crossXY = [
            x[1] * y[2] - x[2] * y[1],
            x[2] * y[0] - x[0] * y[2],
            x[0] * y[1] - x[1] * y[0],
        ]
        for axis in 0..<3 {
            XCTAssertEqual(crossXY[axis], z[axis], accuracy: tolerance, "\(element.id) must be right-handed.", file: file, line: line)
        }
    }

    /// Each contour point, transformed by the element frame, must land on the footprint corner
    /// at the top-surface elevation.
    private func assertContourMapsTo(
        _ element: RoomSemanticElement,
        footprint: [(Double, Double)],
        elevation: Double,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let contour = try XCTUnwrap(element.polygonCorners, element.id, file: file, line: line)
        let values: [Double] = try XCTUnwrap(
            element.transform?.columnMajorValues,
            element.id,
            file: file,
            line: line
        )
        XCTAssertEqual(contour.count, footprint.count, element.id, file: file, line: line)
        for (local, corner) in zip(contour, footprint) {
            // Column-major transform applied to a point: T * (x, y, z, 1).
            let worldX: Double = values[0] * local.x + values[4] * local.y + values[8] * local.z + values[12]
            let worldY: Double = values[1] * local.x + values[5] * local.y + values[9] * local.z + values[13]
            let worldZ: Double = values[2] * local.x + values[6] * local.y + values[10] * local.z + values[14]
            XCTAssertEqual(worldX, try m(corner.0), accuracy: tolerance, element.id, file: file, line: line)
            XCTAssertEqual(worldY, try m(elevation), accuracy: tolerance, element.id, file: file, line: line)
            XCTAssertEqual(worldZ, try m(corner.1), accuracy: tolerance, element.id, file: file, line: line)
        }
    }

    private func identityTransform() -> RoomTransform4x4 {
        RoomTransform4x4(columnMajorValues: [
            1, 0, 0, 0,
            0, 1, 0, 0,
            0, 0, 1, 0,
            0, 0, 0, 1,
        ])
    }
}
