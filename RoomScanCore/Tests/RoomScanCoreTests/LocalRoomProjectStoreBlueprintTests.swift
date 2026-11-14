import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-007, VAL-CORE-008, VAL-CORE-009 at the store boundary. Dimension, template, freehand,
/// and calibrated-underlay rooms commit through the same staged, validated package path as
/// captures, with no capture evidence. Rejected input and discarded drafts leave the root
/// byte-identical, and each committed edit is one immutable child of the expected head.
final class LocalRoomProjectStoreBlueprintTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures
    private typealias Editor = RoomArchitecturalSceneEditor

    private let date = Date(timeIntervalSince1970: 1_704_067_200)
    private let sceneFileName = "architectural-scene.json"
    private let projectID = "project-001"
    private let firstRevisionID = "revision-001"

    // MARK: VAL-CORE-008: dimension and template creation

    func testDimensionRoomCommitsOneInitialRevisionWithoutCaptureEvidence() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root)
        let scene = try bayScene()

        let result = try await store.saveBlueprintDraft(
            RoomBlueprintDraft(metadata: metadata(), scene: scene),
            decision: .save
        )
        let summary = try XCTUnwrap(result)
        XCTAssertEqual(summary.headRevisionID, firstRevisionID)

        let package = try await store.load(projectID: projectID)
        XCTAssertEqual(package.manifest.headRevisionID, firstRevisionID)
        XCTAssertEqual(package.revisions.count, 1, "One initial head, no extra revisions.")
        let revision = try XCTUnwrap(package.revisions.first)
        XCTAssertEqual(revision.manifest.reason, .initial)
        XCTAssertNil(revision.manifest.captureEvidence, "Dimension authoring fabricates no capture evidence.")
        XCTAssertEqual(revision.architecturalScene, scene)
        XCTAssertEqual(
            try RoomArchitecturalSceneCodec.encode(try XCTUnwrap(revision.architecturalScene)),
            try RoomArchitecturalSceneCodec.encode(scene)
        )

        let files = try relativeFiles(under: projectDirectory(root))
        print("BLUEPRINT_PACKAGE_FILES \(files)")
        XCTAssertEqual(
            files.sorted(),
            canonicalCaptureFreePackageFiles(revisionID: firstRevisionID),
            "A capture-free room has only canonical documents: no evidence, USDZ, world map, mesh, or photos."
        )
    }

    func testTemplateRoomCommitsAndReloadsWithItsExactDimensions() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root)
        let scene = try RoomArchitecturalRoomFactory.scene(
            for: .rectangular(widthInches: 144, depthInches: 120, ceilingHeightInches: 96),
            sceneID: "scene.room.template"
        )
        _ = try await store.saveBlueprintDraft(RoomBlueprintDraft(metadata: metadata(), scene: scene), decision: .save)

        let package = try await store.load(projectID: projectID)
        let loaded = try XCTUnwrap(package.revisions.first?.architecturalScene)
        XCTAssertEqual(loaded.walls.count, 4)
        XCTAssertEqual(loaded.walls.map(\.heightMeters), Array(repeating: try Fixtures.inches(96), count: 4))
        XCTAssertEqual(loaded.walls.map(\.thicknessMeters), Array(repeating: 0.12065, count: 4))
    }

    func testInvalidDimensionsAndCanceledDraftsLeaveTheHeadAndPackageUnchanged() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root, revisionIDs: ["revision-001", "revision-002"], projectIDs: ["project-001", "project-002"])
        _ = try await store.saveBlueprintDraft(RoomBlueprintDraft(metadata: metadata(), scene: try bayScene()), decision: .save)
        let before = try byteSnapshot(at: root)

        let invalidTemplates: [(Double, Double, Double)] = [
            (0, 120, 96),
            (144, -120, 96),
            (.nan, 120, 96),
            (144, .infinity, 96),
            (144, 120, 0),
            (144, 120, -96),
            (1e9, 120, 96),
        ]
        for (width, depth, height) in invalidTemplates {
            XCTAssertThrowsError(
                try RoomArchitecturalRoomFactory.scene(
                    for: .rectangular(widthInches: width, depthInches: depth, ceilingHeightInches: height),
                    sceneID: "scene.invalid"
                ),
                "\(width) x \(depth) x \(height)"
            )
        }

        // A discarded draft returns before any identifier, root, or asset work.
        let discarded = try await store.saveBlueprintDraft(
            RoomBlueprintDraft(metadata: metadata("draft-two"), scene: try bayScene()),
            decision: .discard
        )
        XCTAssertNil(discarded)

        XCTAssertEqual(try byteSnapshot(at: root), before, "Rejected or discarded input changes no package byte.")
        let package = try await store.load(projectID: projectID)
        XCTAssertEqual(package.manifest.headRevisionID, firstRevisionID)
        XCTAssertFalse(pathExists(projectDirectory(root, projectID: "project-002")))
    }

    // MARK: VAL-CORE-007: calibrated underlay persistence

    func testCalibratedUnderlayRoomStoresResourceAndReloadsCalibrationByteForByte() async throws {
        let root = temporaryRoot()
        let scratch = temporaryRoot()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: scratch)
        }
        let store = makeStore(root: root)
        let bytes = Data("synthetic lease plan raster".utf8)
        let source = try writeScratch("lease-plan.png", bytes, in: scratch)
        let underlay = try calibratedUnderlay(id: "underlay.lease", path: "underlays/lease-plan.png", bytes: bytes)
        let scene = try Fixtures.makeScene(underlays: [underlay])
        let assets = [
            RoomAssetInput(sourceURL: source, destination: try RoomRelativePath("underlays/lease-plan.png"), scope: .revision),
        ]

        let result = try await store.saveBlueprintDraft(
            RoomBlueprintDraft(metadata: metadata(), scene: scene, assets: assets),
            decision: .save
        )
        XCTAssertNotNil(result)

        let package = try await store.load(projectID: projectID)
        let revision = try XCTUnwrap(package.revisions.first)
        let loaded = try XCTUnwrap(revision.architecturalScene)
        XCTAssertEqual(loaded.underlays, [underlay])
        XCTAssertEqual(
            try RoomArchitecturalSceneCodec.encode(loaded),
            try RoomArchitecturalSceneCodec.encode(scene),
            "Calibration survives persistence byte for byte."
        )
        let committedResource = revisionDirectory(root).appendingPathComponent("underlays/lease-plan.png")
        XCTAssertEqual(try Data(contentsOf: committedResource), bytes)

        let calibration = loaded.underlays[0].calibration
        let first = calibration.planPoint(forSourcePoint: calibration.firstSourcePoint)
        let second = calibration.planPoint(forSourcePoint: calibration.secondSourcePoint)
        XCTAssertEqual(hypot(second.x - first.x, second.z - first.z), 3.6576, accuracy: 1e-12)
    }

    func testMissingMismatchedUndeclaredAndUnsafeUnderlayResourcesAreRejectedWithoutWriting() async throws {
        let root = temporaryRoot()
        let scratch = temporaryRoot()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: scratch)
        }
        let store = makeStore(
            root: root,
            revisionIDs: ["revision-001", "revision-002", "revision-003", "revision-004", "revision-005"],
            projectIDs: ["project-001", "project-002", "project-003", "project-004", "project-005"]
        )
        _ = try await store.saveBlueprintDraft(RoomBlueprintDraft(metadata: metadata(), scene: try bayScene()), decision: .save)
        let before = try byteSnapshot(at: root)

        let bytes = Data("synthetic plan A".utf8)
        let otherBytes = Data("synthetic plan B".utf8)
        let source = try writeScratch("plan.png", bytes, in: scratch)
        let other = try writeScratch("other.png", otherBytes, in: scratch)
        let underlay = try calibratedUnderlay(id: "underlay.plan", path: "underlays/plan.png", bytes: bytes)
        let sceneWith = { (value: RoomArchitecturalUnderlay) in try Fixtures.makeScene(underlays: [value]) }
        let planAsset = RoomAssetInput(sourceURL: source, destination: try RoomRelativePath("underlays/plan.png"), scope: .revision)

        // Missing: the scene names a resource that no input stages.
        await expectStoreFailure(isAssetNotStaged) {
            _ = try await store.saveBlueprintDraft(
                RoomBlueprintDraft(metadata: metadata("draft-a"), scene: try sceneWith(underlay), assets: []),
                decision: .save
            )
        }
        // Mismatched: the scene records plan A's digest, but the staged bytes are plan B.
        await expectStoreFailure(isAssetNotStaged) {
            _ = try await store.saveBlueprintDraft(
                RoomBlueprintDraft(
                    metadata: metadata("draft-b"),
                    scene: try sceneWith(underlay),
                    assets: [RoomAssetInput(sourceURL: other, destination: try RoomRelativePath("underlays/plan.png"), scope: .revision)]
                ),
                decision: .save
            )
        }
        // Undeclared: a staged underlay file that no scene underlay names.
        await expectStoreFailure(isInvalidPackage) {
            _ = try await store.saveBlueprintDraft(
                RoomBlueprintDraft(
                    metadata: metadata("draft-c"),
                    scene: try sceneWith(underlay),
                    assets: [
                        planAsset,
                        RoomAssetInput(sourceURL: other, destination: try RoomRelativePath("underlays/extra.png"), scope: .revision),
                    ]
                ),
                decision: .save
            )
        }
        // Unsafe: a resource outside underlays/ cannot satisfy an underlay.
        await expectStoreFailure(isInvalidRelativePath) {
            _ = try await store.saveBlueprintDraft(
                RoomBlueprintDraft(
                    metadata: metadata("draft-d"),
                    scene: try sceneWith(underlay),
                    assets: [RoomAssetInput(sourceURL: source, destination: try RoomRelativePath("photos/plan.png"), scope: .revision)]
                ),
                decision: .save
            )
        }
        // Duplicate: two inputs claim one destination.
        await expectStoreFailure(isDuplicateDestination) {
            _ = try await store.saveBlueprintDraft(
                RoomBlueprintDraft(metadata: metadata("draft-e"), scene: try sceneWith(underlay), assets: [planAsset, planAsset]),
                decision: .save
            )
        }

        XCTAssertEqual(try byteSnapshot(at: root), before, "Every rejected creation leaves the existing package unchanged.")
        XCTAssertEqual(try stagingEntries(in: projectDirectory(root)), [])
        XCTAssertFalse(pathExists(projectDirectory(root, projectID: "project-002")))
    }

    func testStagedFaultRollsBackTheWholeCreation() async throws {
        let root = temporaryRoot()
        let scratch = temporaryRoot()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: scratch)
        }
        let bytes = Data("synthetic fault plan".utf8)
        let source = try writeScratch("plan.png", bytes, in: scratch)
        let underlay = try calibratedUnderlay(id: "underlay.plan", path: "underlays/plan.png", bytes: bytes)
        let store = makeStore(
            root: root,
            faultInjector: FailingRoomProjectStoreFaultInjector(point: .beforeInitialPackagePromotion)
        )

        await expectStoreFailure({ error in
            if case .injectedFailure(.beforeInitialPackagePromotion) = error { return true }
            return false
        }) {
            _ = try await store.saveBlueprintDraft(
                RoomBlueprintDraft(
                    metadata: metadata(),
                    scene: try Fixtures.makeScene(underlays: [underlay]),
                    assets: [RoomAssetInput(sourceURL: source, destination: try RoomRelativePath("underlays/plan.png"), scope: .revision)]
                ),
                decision: .save
            )
        }
        XCTAssertFalse(pathExists(projectDirectory(root)), "A failed promotion publishes no project.")
        XCTAssertEqual(try stagingEntries(in: root), [])
    }

    func testTamperedOrMissingCommittedUnderlayFailsClosedOnLoad() async throws {
        let bytes = Data("synthetic committed plan".utf8)
        for mode in ["tampered", "missing", "undeclared"] {
            let root = temporaryRoot()
            let scratch = temporaryRoot()
            defer {
                try? FileManager.default.removeItem(at: root)
                try? FileManager.default.removeItem(at: scratch)
            }
            let store = makeStore(root: root)
            let source = try writeScratch("plan.png", bytes, in: scratch)
            let underlay = try calibratedUnderlay(id: "underlay.plan", path: "underlays/plan.png", bytes: bytes)
            _ = try await store.saveBlueprintDraft(
                RoomBlueprintDraft(
                    metadata: metadata(),
                    scene: try Fixtures.makeScene(underlays: [underlay]),
                    assets: [RoomAssetInput(sourceURL: source, destination: try RoomRelativePath("underlays/plan.png"), scope: .revision)]
                ),
                decision: .save
            )
            let resource = revisionDirectory(root).appendingPathComponent("underlays/plan.png")
            switch mode {
            case "tampered":
                try Data("synthetic committed plaN".utf8).write(to: resource)
            case "missing":
                try FileManager.default.removeItem(at: resource)
            default:
                try Data("stray".utf8).write(to: resource.deletingLastPathComponent().appendingPathComponent("stray.png"))
            }

            let expected: (RoomProjectStoreError) -> Bool = mode == "undeclared" ? isInvalidPackage : isAssetNotStaged
            await expectStoreFailure(expected) {
                _ = try await store.load(projectID: projectID)
            }
        }
    }

    // MARK: VAL-CORE-009: freehand snapped walls and calibrated tracing

    func testFreehandSnappedWallsCreateAValidSceneWithoutCapture() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root)

        // Raw freehand strokes in inches, snapped to the three-inch grid before any wall is created.
        let raw: [(Double, Double)] = [(0.4, 0.2), (143.6, 1.1), (144.8, 118.7), (-0.9, 120.6)]
        let corners = try raw.map { point -> RoomArchitecturalPlanPoint in
            try RoomArchitecturalGridSnap.snap(
                RoomArchitecturalPlanPoint(
                    x: try RoomArchitecturalUnits.meters(fromInches: point.0),
                    z: try RoomArchitecturalUnits.meters(fromInches: point.1)
                )
            )
        }
        let scene = try traceClosedRoom(corners: corners)

        _ = try await store.saveBlueprintDraft(RoomBlueprintDraft(metadata: metadata(), scene: scene), decision: .save)
        let package = try await store.load(projectID: projectID)
        let loaded = try XCTUnwrap(package.revisions.first?.architecturalScene)
        XCTAssertEqual(loaded.walls.count, 4)
        XCTAssertEqual(
            loaded.floorNodes.map(\.position.x).sorted(),
            [0, 0, try Fixtures.inches(144), try Fixtures.inches(144)].sorted(),
            "Snapped corners land on exact canonical inch values."
        )
        XCTAssertEqual(loaded, scene)
        XCTAssertNil(package.revisions.first?.manifest.captureEvidence, "Freehand walls need no capture evidence.")
        XCTAssertEqual(
            try relativeFiles(under: projectDirectory(root)).sorted(),
            canonicalCaptureFreePackageFiles(revisionID: firstRevisionID)
        )
    }

    func testCalibratedUnderlayTracingCreatesMeterSceneAndCanceledTracingCreatesNoRevision() async throws {
        let root = temporaryRoot()
        let scratch = temporaryRoot()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: scratch)
        }
        let store = makeStore(root: root)
        let bytes = Data("synthetic lease plan for tracing".utf8)
        let source = try writeScratch("lease-plan.png", bytes, in: scratch)
        // Two raster points 300 px apart are a 12 ft (144 in) run.
        let calibration = try RoomArchitecturalUnderlayCalibration(
            firstSourcePoint: RoomArchitecturalSourcePoint(x: 100, y: 100),
            secondSourcePoint: RoomArchitecturalSourcePoint(x: 400, y: 100),
            realLengthMeters: 3.6576,
            anchorMeters: RoomArchitecturalPlanPoint(x: 0, z: 0),
            directionRadians: 0
        )
        let underlay = try RoomArchitecturalUnderlay(
            id: Fixtures.identifier("underlay.lease"),
            source: RoomArchitecturalUnderlaySource(
                kind: .png,
                resourcePath: "underlays/lease-plan.png",
                byteCount: bytes.count,
                sha256Hex: RoomSHA256.hexDigest(of: bytes)
            ),
            calibration: calibration,
            opacity: 0.5
        )

        // Trace three raster points through the calibration, then snap them to the grid.
        let rasterCorners = [
            RoomArchitecturalSourcePoint(x: 100, y: 100),
            RoomArchitecturalSourcePoint(x: 400, y: 100),
            RoomArchitecturalSourcePoint(x: 400, y: 400),
        ]
        let traced = try rasterCorners.map { point in
            try RoomArchitecturalGridSnap.snap(calibration.planPoint(forSourcePoint: point))
        }
        let scene = try Fixtures.makeScene(
            floorNodes: [],
            walls: [],
            underlays: [underlay]
        )
        let tracedScene = try traceOpenRun(corners: traced, underlays: scene.underlays)

        // Canceling the tracing draft returns before any revision is created.
        let canceled = try await store.saveBlueprintDraft(
            RoomBlueprintDraft(
                metadata: metadata("draft-trace"),
                scene: tracedScene,
                assets: [RoomAssetInput(sourceURL: source, destination: try RoomRelativePath("underlays/lease-plan.png"), scope: .revision)]
            ),
            decision: .discard
        )
        XCTAssertNil(canceled)
        XCTAssertFalse(pathExists(root))

        _ = try await store.saveBlueprintDraft(
            RoomBlueprintDraft(
                metadata: metadata(),
                scene: tracedScene,
                assets: [RoomAssetInput(sourceURL: source, destination: try RoomRelativePath("underlays/lease-plan.png"), scope: .revision)]
            ),
            decision: .save
        )
        let package = try await store.load(projectID: projectID)
        let loaded = try XCTUnwrap(package.revisions.first?.architecturalScene)
        XCTAssertEqual(loaded.walls.count, 2)
        for wall in loaded.walls {
            XCTAssertEqual(
                try planLength(of: wall, in: loaded),
                try Fixtures.inches(144),
                accuracy: 1e-12,
                "Traced walls keep calibrated meter lengths."
            )
        }
        XCTAssertEqual(loaded.underlays, [underlay])
        XCTAssertNil(package.revisions.first?.manifest.captureEvidence, "Tracing needs no capture evidence.")
        XCTAssertEqual(
            try relativeFiles(under: projectDirectory(root)).sorted(),
            canonicalCaptureFreePackageFiles(
                revisionID: firstRevisionID,
                extra: ["revisions/\(firstRevisionID)/underlays/lease-plan.png"]
            ),
            "The only non-canonical entry is the calibrated underlay resource the scene names."
        )
    }

    // MARK: Edits and revision granularity

    func testEachBlueprintEditCommitsOneChildAndKeepsEveryParentByteIdentical() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(
            root: root,
            revisionIDs: ["revision-001", "revision-002", "revision-003", "revision-004", "revision-005"]
        )
        _ = try await store.saveBlueprintDraft(RoomBlueprintDraft(metadata: metadata(), scene: try bayScene()), decision: .save)

        // Add a free-standing partition. Its endpoints touch no other wall.
        let base = try await store.load(projectID: projectID).revisions[0].architecturalScene!
        let partition = try Editor.addWall(
            RoomArchitecturalWallSpecification(
                id: Fixtures.identifier("wall.partition"),
                start: .new(Fixtures.node("node.p1", 48, 60)),
                end: .new(Fixtures.node("node.p2", 96, 60)),
                heightMeters: Fixtures.inches(96),
                thickness: .interior,
                leftFaceMaterialID: Fixtures.identifier(RoomArchitecturalRoomFactory.Palette.paintMaterialID),
                rightFaceMaterialID: Fixtures.identifier(RoomArchitecturalRoomFactory.Palette.paintMaterialID)
            ),
            to: base
        )
        try await commitAndAssertChild(
            store: store,
            root: root,
            parentRevisionID: firstRevisionID,
            childRevisionID: "revision-002",
            scene: partition
        )

        // Split the south wall at its midpoint.
        let split = try Editor.splitWall(
            id: Fixtures.identifier("wall.south"),
            atFraction: 0.5,
            newNodeID: Fixtures.identifier("node.south.mid"),
            newWallID: Fixtures.identifier("wall.south.east"),
            in: partition
        )
        try await commitAndAssertChild(
            store: store,
            root: root,
            parentRevisionID: "revision-002",
            childRevisionID: "revision-003",
            scene: split
        )

        // Move the north-east corner. Both connected walls recompute from the moved node.
        let moved = try Editor.moveFloorNode(
            id: Fixtures.identifier("node.ne"),
            to: Fixtures.point(144, 132),
            in: split
        )
        try await commitAndAssertChild(
            store: store,
            root: root,
            parentRevisionID: "revision-003",
            childRevisionID: "revision-004",
            scene: moved
        )

        // A stale expected head creates no revision and changes no bytes.
        let before = try byteSnapshot(at: root)
        await expectStoreFailure(isParentMismatch) {
            _ = try await store.commitArchitecturalSceneRevision(
                projectID: projectID,
                expectedHeadRevisionID: firstRevisionID,
                scene: split,
                newRevisionID: "revision-005"
            )
        }
        XCTAssertEqual(try byteSnapshot(at: root), before)
        let package = try await store.load(projectID: projectID)
        XCTAssertEqual(package.revisions.count, 4)

        // An invalid edit fails before any commit, so the head stays at revision-004.
        XCTAssertThrowsError(
            try Editor.moveFloorNode(id: Fixtures.identifier("node.ne"), to: Fixtures.point(0, 0), in: moved)
        )
        let headAfterRejection = try await store.load(projectID: projectID).manifest.headRevisionID
        XCTAssertEqual(headAfterRejection, "revision-004")
    }

    func testHostedOpeningAddAndRemoveCommitChildrenAndKeepEveryParentByteIdentical() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root, revisionIDs: ["revision-001", "revision-002", "revision-003"])
        _ = try await store.saveBlueprintDraft(RoomBlueprintDraft(metadata: metadata(), scene: try bayScene()), decision: .save)
        let base = try await store.load(projectID: projectID).revisions[0].architecturalScene!

        let door = try Fixtures.opening(
            "opening.south.door",
            host: "wall.south",
            offsetInches: 24,
            widthInches: 36,
            kind: .singleSwingDoor(
                RoomDoorSpecification(
                    frame: .hollowMetal,
                    swing: RoomDoorSwing(side: .leftHand, direction: .intoRoom, arcDegrees: 90)
                )
            )
        )
        let withDoor = try Editor.setOpening(door, in: base)
        try await commitAndAssertChild(
            store: store,
            root: root,
            parentRevisionID: firstRevisionID,
            childRevisionID: "revision-002",
            scene: withDoor
        )

        // Removing the opening is one child. The door-bearing parent keeps every byte.
        let removed = try Editor.removeOpening(id: door.id, in: withDoor)
        try await commitAndAssertChild(
            store: store,
            root: root,
            parentRevisionID: "revision-002",
            childRevisionID: "revision-003",
            scene: removed
        )
        let package = try await store.load(projectID: projectID)
        XCTAssertEqual(
            try XCTUnwrap(package.revisions.first { $0.manifest.revisionID == "revision-002" }?.architecturalScene).wallOpenings,
            [door]
        )
        XCTAssertEqual(
            try XCTUnwrap(package.revisions.first { $0.manifest.revisionID == "revision-003" }?.architecturalScene).wallOpenings,
            []
        )
    }

    func testDeletingAHostedWallRemovesItsOpeningAndOrphanedNodesOnlyInTheChild() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root, revisionIDs: ["revision-001", "revision-002", "revision-003"])
        _ = try await store.saveBlueprintDraft(RoomBlueprintDraft(metadata: metadata(), scene: try bayScene()), decision: .save)
        let base = try await store.load(projectID: projectID).revisions[0].architecturalScene!
        let paint = try Fixtures.identifier(RoomArchitecturalRoomFactory.Palette.paintMaterialID)

        // A free-standing partition has two endpoints no room wall uses, plus a hosted door.
        let partition = try Editor.addWall(
            RoomArchitecturalWallSpecification(
                id: Fixtures.identifier("wall.partition"),
                start: .new(Fixtures.node("node.p1", 48, 60)),
                end: .new(Fixtures.node("node.p2", 96, 60)),
                heightMeters: Fixtures.inches(96),
                thickness: .interior,
                leftFaceMaterialID: paint,
                rightFaceMaterialID: paint
            ),
            to: base
        )
        let partitionDoor = try Fixtures.opening(
            "opening.partition.door",
            host: "wall.partition",
            offsetInches: 12,
            widthInches: 30,
            kind: .singleSwingDoor(
                RoomDoorSpecification(
                    frame: .hollowMetal,
                    swing: RoomDoorSwing(side: .leftHand, direction: .intoRoom, arcDegrees: 90)
                )
            )
        )
        let partitioned = try Editor.setOpening(partitionDoor, in: partition)
        try await commitAndAssertChild(
            store: store,
            root: root,
            parentRevisionID: firstRevisionID,
            childRevisionID: "revision-002",
            scene: partitioned
        )
        let parentBefore = try byteSnapshot(at: revisionDirectory(root, revisionID: "revision-002"))

        let deleted = try Editor.deleteWall(id: Fixtures.identifier("wall.partition"), in: partitioned)
        XCTAssertEqual(deleted.walls, base.walls, "Room walls keep their identity and geometry.")
        XCTAssertEqual(deleted.floorNodes, base.floorNodes, "Only the partition's orphaned endpoints are removed.")
        XCTAssertEqual(deleted.wallOpenings, [], "The hosted door is removed with its wall.")
        try await commitAndAssertChild(
            store: store,
            root: root,
            parentRevisionID: "revision-002",
            childRevisionID: "revision-003",
            scene: deleted
        )
        XCTAssertEqual(
            try byteSnapshot(at: revisionDirectory(root, revisionID: "revision-002")),
            parentBefore,
            "The parent keeps the partition, its door, and its endpoints."
        )
        let package = try await store.load(projectID: projectID)
        let parent = try XCTUnwrap(package.revisions.first { $0.manifest.revisionID == "revision-002" }?.architecturalScene)
        XCTAssertEqual(parent.wallOpenings, [partitionDoor])
        XCTAssertTrue(parent.floorNodes.contains { $0.id.rawValue == "node.p1" })
    }

    func testUnderlayRecalibrationAddAndRemoveCommitAsChildrenWithCorrectResources() async throws {
        let root = temporaryRoot()
        let scratch = temporaryRoot()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: scratch)
        }
        let store = makeStore(
            root: root,
            revisionIDs: ["revision-001", "revision-002", "revision-003", "revision-004"]
        )
        let planBytes = Data("synthetic plan one".utf8)
        let secondBytes = Data("synthetic plan two".utf8)
        let planSource = try writeScratch("plan.png", planBytes, in: scratch)
        let secondSource = try writeScratch("second.jpg", secondBytes, in: scratch)
        let plan = try calibratedUnderlay(id: "underlay.plan", path: "underlays/plan.png", bytes: planBytes)
        _ = try await store.saveBlueprintDraft(
            RoomBlueprintDraft(
                metadata: metadata(),
                scene: try Fixtures.makeScene(underlays: [plan]),
                assets: [RoomAssetInput(sourceURL: planSource, destination: try RoomRelativePath("underlays/plan.png"), scope: .revision)]
            ),
            decision: .save
        )
        let loadedFirst = try await store.load(projectID: projectID)
        let base = try XCTUnwrap(loadedFirst.revisions[0].architecturalScene)

        // Recalibration changes only the calibration; the resource bytes are carried unchanged.
        let recalibrated = try calibration(realLengthMeters: 4.2672)
        let rescaled = try Editor.setUnderlay(
            RoomArchitecturalUnderlay(
                id: plan.id,
                source: plan.source,
                calibration: recalibrated,
                opacity: plan.opacity
            ),
            in: base
        )
        try await commitAndAssertChild(
            store: store,
            root: root,
            parentRevisionID: firstRevisionID,
            childRevisionID: "revision-002",
            scene: rescaled
        )
        XCTAssertEqual(
            try Data(contentsOf: revisionDirectory(root, revisionID: "revision-002").appendingPathComponent("underlays/plan.png")),
            planBytes
        )

        // Adding a second underlay needs its resource, which the commit stages in the child.
        let second = try RoomArchitecturalUnderlay(
            id: Fixtures.identifier("underlay.second"),
            source: RoomArchitecturalUnderlaySource(
                kind: .jpeg,
                resourcePath: "underlays/second.jpg",
                byteCount: secondBytes.count,
                sha256Hex: RoomSHA256.hexDigest(of: secondBytes)
            ),
            calibration: try calibration(realLengthMeters: 3.6576),
            opacity: 0.25
        )
        let withSecond = try Editor.setUnderlay(second, in: rescaled)
        let addedRevision = try await store.commitArchitecturalSceneRevision(
            projectID: projectID,
            expectedHeadRevisionID: "revision-002",
            scene: withSecond,
            newRevisionID: "revision-003",
            assets: [RoomAssetInput(sourceURL: secondSource, destination: try RoomRelativePath("underlays/second.jpg"), scope: .revision)]
        )
        XCTAssertEqual(addedRevision.parentRevisionID, "revision-002")
        XCTAssertEqual(
            try Data(contentsOf: revisionDirectory(root, revisionID: "revision-003").appendingPathComponent("underlays/second.jpg")),
            secondBytes
        )

        // Removing the first underlay drops its resource from the child. The parent keeps it.
        let parentBefore = try byteSnapshot(at: revisionDirectory(root, revisionID: "revision-003"))
        let removed = try Editor.removeUnderlay(id: plan.id, in: withSecond)
        _ = try await store.commitArchitecturalSceneRevision(
            projectID: projectID,
            expectedHeadRevisionID: "revision-003",
            scene: removed,
            newRevisionID: "revision-004"
        )
        XCTAssertFalse(pathExists(revisionDirectory(root, revisionID: "revision-004").appendingPathComponent("underlays/plan.png")))
        XCTAssertTrue(pathExists(revisionDirectory(root, revisionID: "revision-004").appendingPathComponent("underlays/second.jpg")))
        XCTAssertEqual(try byteSnapshot(at: revisionDirectory(root, revisionID: "revision-003")), parentBefore)

        let head = try await store.load(projectID: projectID)
        XCTAssertEqual(head.manifest.headRevisionID, "revision-004")
        XCTAssertEqual(head.revisions.last?.architecturalScene?.underlays.map(\.id.rawValue), ["underlay.second"])
    }

    func testSuppliedUnderlayReplacesOnlyTheChildCopyAndRejectsUnstagedResourcesBeforeWriting() async throws {
        let root = temporaryRoot()
        let scratch = temporaryRoot()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: scratch)
        }
        let store = makeStore(
            root: root,
            revisionIDs: ["revision-001", "revision-002", "revision-003"]
        )
        let originalBytes = Data("synthetic plan original".utf8)
        let replacementBytes = Data("synthetic plan replaced".utf8)
        let originalSource = try writeScratch("plan.png", originalBytes, in: scratch)
        let replacementSource = try writeScratch("plan-v2.png", replacementBytes, in: scratch)
        let original = try calibratedUnderlay(id: "underlay.plan", path: "underlays/plan.png", bytes: originalBytes)
        _ = try await store.saveBlueprintDraft(
            RoomBlueprintDraft(
                metadata: metadata(),
                scene: try Fixtures.makeScene(underlays: [original]),
                assets: [RoomAssetInput(sourceURL: originalSource, destination: try RoomRelativePath("underlays/plan.png"), scope: .revision)]
            ),
            decision: .save
        )
        let parentBefore = try byteSnapshot(at: revisionDirectory(root, revisionID: firstRevisionID))

        // A supplied input replaces the parent's file at the same declared path, in the child only.
        let replacement = try calibratedUnderlay(id: "underlay.plan", path: "underlays/plan.png", bytes: replacementBytes)
        _ = try await store.commitArchitecturalSceneRevision(
            projectID: projectID,
            expectedHeadRevisionID: firstRevisionID,
            scene: try Fixtures.makeScene(underlays: [replacement]),
            newRevisionID: "revision-002",
            assets: [RoomAssetInput(sourceURL: replacementSource, destination: try RoomRelativePath("underlays/plan.png"), scope: .revision)]
        )
        XCTAssertEqual(
            try Data(contentsOf: revisionDirectory(root, revisionID: "revision-002").appendingPathComponent("underlays/plan.png")),
            replacementBytes
        )
        XCTAssertEqual(
            try byteSnapshot(at: revisionDirectory(root, revisionID: firstRevisionID)),
            parentBefore,
            "The parent keeps its original resource bytes."
        )
        let headBefore = try byteSnapshot(at: root)

        // A declared underlay needs a staged input or a carried parent file.
        let unstaged = try calibratedUnderlay(id: "underlay.second", path: "underlays/second.png", bytes: replacementBytes)
        await expectStoreFailure(isAssetNotStaged) {
            _ = try await store.commitArchitecturalSceneRevision(
                projectID: projectID,
                expectedHeadRevisionID: "revision-002",
                scene: try Fixtures.makeScene(underlays: [replacement, unstaged]),
                newRevisionID: "revision-003"
            )
        }
        // An input that the scene does not name is rejected.
        await expectStoreFailure(isInvalidPackage) {
            _ = try await store.commitArchitecturalSceneRevision(
                projectID: projectID,
                expectedHeadRevisionID: "revision-002",
                scene: try Fixtures.makeScene(underlays: [replacement]),
                newRevisionID: "revision-003",
                assets: [RoomAssetInput(sourceURL: replacementSource, destination: try RoomRelativePath("underlays/stray.png"), scope: .revision)]
            )
        }
        // An input whose bytes differ from the scene's recorded digest is rejected.
        await expectStoreFailure(isAssetNotStaged) {
            _ = try await store.commitArchitecturalSceneRevision(
                projectID: projectID,
                expectedHeadRevisionID: "revision-002",
                scene: try Fixtures.makeScene(underlays: [original]),
                newRevisionID: "revision-003",
                assets: [RoomAssetInput(sourceURL: replacementSource, destination: try RoomRelativePath("underlays/plan.png"), scope: .revision)]
            )
        }

        XCTAssertEqual(try byteSnapshot(at: root), headBefore, "Rejected child commits change no package byte.")
        let package = try await store.load(projectID: projectID)
        XCTAssertEqual(package.manifest.headRevisionID, "revision-002")
        XCTAssertEqual(package.revisions.count, 2)
    }

    // MARK: Helpers

    /// Every file a capture-free revision may hold: the package manifest and metadata plus the
    /// canonical revision documents. `extra` lists resources a scene legitimately carries.
    private func canonicalCaptureFreePackageFiles(revisionID: String, extra: [String] = []) -> [String] {
        ([
            "manifest.json",
            "metadata.json",
            "revisions/\(revisionID)/.roomscan-ownership.json",
            "revisions/\(revisionID)/annotations.json",
            "revisions/\(revisionID)/\(sceneFileName)",
            "revisions/\(revisionID)/measurements.json",
            "revisions/\(revisionID)/photos.json",
            "revisions/\(revisionID)/revision.json",
            "revisions/\(revisionID)/semantic-model.json",
        ] + extra).sorted()
    }

    private func bayScene() throws -> RoomArchitecturalScene {
        try RoomArchitecturalRoomFactory.scene(
            for: .rectangular(widthInches: 144, depthInches: 120, ceilingHeightInches: 96),
            sceneID: "scene.room.bay"
        )
    }

    private func calibration(realLengthMeters: Double) throws -> RoomArchitecturalUnderlayCalibration {
        try RoomArchitecturalUnderlayCalibration(
            firstSourcePoint: RoomArchitecturalSourcePoint(x: 100, y: 200),
            secondSourcePoint: RoomArchitecturalSourcePoint(x: 500, y: 200),
            realLengthMeters: realLengthMeters,
            anchorMeters: RoomArchitecturalPlanPoint(x: 0, z: 0),
            directionRadians: 0
        )
    }

    private func calibratedUnderlay(
        id: String,
        path: String,
        bytes: Data
    ) throws -> RoomArchitecturalUnderlay {
        try RoomArchitecturalUnderlay(
            id: Fixtures.identifier(id),
            source: RoomArchitecturalUnderlaySource(
                kind: .png,
                resourcePath: path,
                byteCount: bytes.count,
                sha256Hex: RoomSHA256.hexDigest(of: bytes)
            ),
            calibration: calibration(realLengthMeters: 3.6576),
            opacity: 0.5
        )
    }

    /// Builds a closed four-wall loop from corners in order, reusing the first node to close it.
    private func traceClosedRoom(corners: [RoomArchitecturalPlanPoint]) throws -> RoomArchitecturalScene {
        var scene = try RoomArchitecturalRoomFactory.emptyScene(sceneID: "scene.freehand")
        let ids = try corners.indices.map { try Fixtures.identifier("node.c\($0)") }
        for index in corners.indices {
            let next = (index + 1) % corners.count
            let start: RoomArchitecturalNodeReference = index == 0
                ? .new(RoomArchitecturalFloorNode(id: ids[index], position: corners[index]))
                : .existing(ids[index])
            let end: RoomArchitecturalNodeReference = next == 0
                ? .existing(ids[next])
                : .new(RoomArchitecturalFloorNode(id: ids[next], position: corners[next]))
            scene = try Editor.addWall(
                RoomArchitecturalWallSpecification(
                    id: Fixtures.identifier("wall.trace.\(index)"),
                    start: start,
                    end: end,
                    heightMeters: Fixtures.inches(96),
                    leftFaceMaterialID: Fixtures.identifier(RoomArchitecturalRoomFactory.Palette.paintMaterialID),
                    rightFaceMaterialID: Fixtures.identifier(RoomArchitecturalRoomFactory.Palette.paintMaterialID)
                ),
                to: scene
            )
        }
        return scene
    }

    /// Builds the traced run as two walls in order, sharing the middle node.
    private func traceOpenRun(
        corners: [RoomArchitecturalPlanPoint],
        underlays: [RoomArchitecturalUnderlay]
    ) throws -> RoomArchitecturalScene {
        var scene = try RoomArchitecturalRoomFactory.emptyScene(sceneID: "scene.traced")
        let ids = try corners.indices.map { try Fixtures.identifier("node.t\($0)") }
        for index in 0..<(corners.count - 1) {
            let start: RoomArchitecturalNodeReference = index == 0
                ? .new(RoomArchitecturalFloorNode(id: ids[index], position: corners[index]))
                : .existing(ids[index])
            scene = try Editor.addWall(
                RoomArchitecturalWallSpecification(
                    id: Fixtures.identifier("wall.trace.\(index)"),
                    start: start,
                    end: .new(RoomArchitecturalFloorNode(id: ids[index + 1], position: corners[index + 1])),
                    heightMeters: Fixtures.inches(96),
                    leftFaceMaterialID: Fixtures.identifier(RoomArchitecturalRoomFactory.Palette.paintMaterialID),
                    rightFaceMaterialID: Fixtures.identifier(RoomArchitecturalRoomFactory.Palette.paintMaterialID)
                ),
                to: scene
            )
        }
        return try RoomArchitecturalScene(
            sceneID: scene.sceneID,
            planning: scene.planning,
            materials: scene.materials,
            floorNodes: scene.floorNodes,
            walls: scene.walls,
            wallOpenings: [],
            slabs: [],
            ceilings: [],
            soffits: [],
            columns: [],
            chases: [],
            underlays: underlays
        )
    }

    /// Plan distance between a wall's two floor nodes, in meters.
    private func planLength(of wall: RoomArchitecturalWall, in scene: RoomArchitecturalScene) throws -> Double {
        let start = try XCTUnwrap(scene.floorNodes.first { $0.id == wall.startNodeID }).position
        let end = try XCTUnwrap(scene.floorNodes.first { $0.id == wall.endNodeID }).position
        return hypot(end.x - start.x, end.z - start.z)
    }

    private func commitAndAssertChild(
        store: LocalRoomProjectStore,
        root: URL,
        parentRevisionID: String,
        childRevisionID: String,
        scene: RoomArchitecturalScene
    ) async throws {
        let parentBefore = try byteSnapshot(at: revisionDirectory(root, revisionID: parentRevisionID))
        let manifest = try await store.commitArchitecturalSceneRevision(
            projectID: projectID,
            expectedHeadRevisionID: parentRevisionID,
            scene: scene,
            newRevisionID: childRevisionID
        )
        XCTAssertEqual(manifest.parentRevisionID, parentRevisionID)
        XCTAssertEqual(manifest.reason, .edit)
        let package = try await store.load(projectID: projectID)
        XCTAssertEqual(package.manifest.headRevisionID, childRevisionID)
        XCTAssertEqual(package.revisions.last?.architecturalScene, scene)
        XCTAssertEqual(
            try byteSnapshot(at: revisionDirectory(root, revisionID: parentRevisionID)),
            parentBefore,
            "The parent revision keeps every byte."
        )
    }

    private func makeStore(
        root: URL,
        revisionIDs: [String] = ["revision-001"],
        projectIDs: [String] = ["project-001"],
        faultInjector: any RoomProjectStoreFaultInjecting = NoRoomProjectStoreFaultInjector()
    ) -> LocalRoomProjectStore {
        LocalRoomProjectStore(
            rootURL: root,
            clock: FixedRoomProjectClock(date: date),
            idGenerator: DeterministicRoomProjectIDGenerator(
                projectIDs: projectIDs,
                revisionIDs: revisionIDs
            ),
            faultInjector: faultInjector
        )
    }

    private func metadata(_ projectID: String = "draft-room") -> RoomMetadata {
        RoomMetadata(
            projectID: projectID,
            customName: "Blueprint room",
            captureDate: date,
            lastRevisedDate: date,
            manualLocation: "Lease plan",
            optionalGPS: nil,
            notes: "",
            tags: ["blueprint"],
            thumbnailRelativePath: nil,
            archived: false
        )
    }

    private func writeScratch(_ name: String, _ bytes: Data, in directory: URL) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(name)
        try bytes.write(to: url)
        return url
    }

    private func temporaryRoot() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(
            "RoomScanCoreBlueprintTests-\(UUID().uuidString)",
            isDirectory: true
        )
    }

    private func projectDirectory(_ root: URL, projectID: String = "project-001") -> URL {
        root.appendingPathComponent(projectID, isDirectory: true)
    }

    private func revisionDirectory(_ root: URL, revisionID: String = "revision-001") -> URL {
        projectDirectory(root)
            .appendingPathComponent("revisions", isDirectory: true)
            .appendingPathComponent(revisionID, isDirectory: true)
    }

    private func pathExists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    private func stagingEntries(in directory: URL) throws -> [String] {
        guard pathExists(directory) else {
            return []
        }
        return try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasPrefix(".staging-") }
            .sorted()
    }

    /// Sorted regular-file paths relative to `directory`, including dot files.
    private func relativeFiles(under directory: URL) throws -> [String] {
        try byteSnapshot(at: directory).keys.sorted()
    }

    private func byteSnapshot(at directory: URL) throws -> [String: Data] {
        guard pathExists(directory) else {
            return [:]
        }
        // The enumerator reports resolved paths (/private/var on macOS), so the prefix is resolved too.
        let base = directory.resolvingSymlinksInPath().path + "/"
        let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: []
        )
        var bytes: [String: Data] = [:]
        while let fileURL = enumerator?.nextObject() as? URL {
            let values = try fileURL.resourceValues(forKeys: [.isRegularFileKey])
            guard values.isRegularFile == true else { continue }
            let resolved = fileURL.resolvingSymlinksInPath().path
            XCTAssertTrue(resolved.hasPrefix(base), "Enumerated file escaped its directory.")
            bytes[String(resolved.dropFirst(base.count))] = try Data(contentsOf: fileURL)
        }
        return bytes
    }

    private func expectStoreFailure(
        _ matches: (RoomProjectStoreError) -> Bool,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ block: () async throws -> Void
    ) async {
        do {
            try await block()
            XCTFail("Expected a store error.", file: file, line: line)
        } catch let error as RoomProjectStoreError {
            XCTAssertTrue(matches(error), "Unexpected store error \(error).", file: file, line: line)
        } catch {
            XCTFail("Expected a store error, got \(error).", file: file, line: line)
        }
    }

    private func isAssetNotStaged(_ error: RoomProjectStoreError) -> Bool {
        if case .assetReferenceNotStaged = error { return true }
        return false
    }

    private func isInvalidPackage(_ error: RoomProjectStoreError) -> Bool {
        if case .invalidPackage = error { return true }
        return false
    }

    private func isInvalidRelativePath(_ error: RoomProjectStoreError) -> Bool {
        if case .invalidRelativePath = error { return true }
        return false
    }

    private func isDuplicateDestination(_ error: RoomProjectStoreError) -> Bool {
        if case .duplicateAssetDestination = error { return true }
        return false
    }

    private func isParentMismatch(_ error: RoomProjectStoreError) -> Bool {
        if case .parentDoesNotMatchHead = error { return true }
        return false
    }
}
