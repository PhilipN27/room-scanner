import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-015 validation-only controls for current, callable Core APIs.
/// Each action is followed by a real store reload, head/history comparison and byte inventory.
/// These tests do not invent Studio selection, ghost, laser, or gesture-cancellation controllers.
final class RoomArchitecturalTransientContractTests: XCTestCase {
    private let date = Date(timeIntervalSince1970: 1_704_067_200)
    private let projectID = "project-transient-001"
    private let revisionID = "revision-transient-001"

    func testActualDisplayUnitModesPreserveAuthoredPackageHeadCountAndBytes() async throws {
        let fixture = try await makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.base) }
        let baseline = try await snapshot(fixture)
        let package = try await fixture.store.load(projectID: projectID)
        let scene = try XCTUnwrap(package.revisions.last?.architecturalScene)
        let wall = try XCTUnwrap(scene.walls.first)
        XCTAssertEqual(wall.heightMeters, 2.4384)
        XCTAssertEqual(wall.thicknessMeters, 0.12065)
        let modes: [(RoomDisplayUnit, [String])] = [
            (.usArchitecturalFractionalInches, ["8'-0\"", "0'-4 3/4\""]),
            (.usArchitecturalDecimalInches, ["8'-0.00\"", "0'-4.75\""]),
            (.metricMeters, ["2.438 m", "0.121 m"]),
            (.metricCentimeters, ["243.8 cm", "12.1 cm"]),
        ]
        XCTAssertEqual(modes.map(\.0), RoomDisplayUnit.allCases)
        for cycle in 0..<2 {
            for (unit, expectedLabels) in modes {
                let formatter = RoomUnitFormatter(unit: unit)
                XCTAssertEqual(
                    try [wall.heightMeters, wall.thicknessMeters].map { try formatter.label(forMeters: $0) },
                    expectedLabels
                )
                XCTAssertEqual(try formatter.parse("4.75\""), wall.thicknessMeters)
                try await assertUnchanged(
                    fixture, baseline, action: "unit-\(cycle)-\(unit.rawValue)"
                )
            }
        }
        XCTAssertThrowsError(try RoomUnitFormatter(unit: .metricMeters).parse("not-a-dimension"))
        XCTAssertThrowsError(try RoomUnitFormatter(unit: .metricMeters).label(forMeters: .nan))
        try await assertUnchanged(fixture, baseline, action: "invalid-unit-input")
    }

    func testActualViewerVisibilityActionsPreserveAuthoredPackageHeadCountAndBytes() async throws {
        let fixture = try await makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.base) }
        let baseline = try await snapshot(fixture)
        let package = try await fixture.store.load(projectID: projectID)
        let revision = try XCTUnwrap(package.revisions.last)
        let viewPayload = RoomRevisionPayload(
            semanticSnapshot: revision.compatibilitySemanticSnapshot,
            annotations: revision.payload.annotations,
            measurements: revision.payload.measurements,
            photos: revision.payload.photos
        )
        let plan = RoomViewerScenePlan(payload: viewPayload)
        XCTAssertEqual(plan.structuralElements.count, 4, "Exercise a populated, scene-derived consumer.")
        var visibility = RoomViewerVisibility()
        for root in RoomViewerRoot.allCases {
            XCTAssertTrue(plan.visibilityState(for: root, visibility: visibility))
            visibility.setVisible(false, for: root)
            XCTAssertFalse(visibility.isVisible(root))
            XCTAssertFalse(plan.visibilityState(for: root, visibility: visibility))
            try await assertUnchanged(fixture, baseline, action: "viewer-hide-\(root.rawValue)")
            visibility.setVisible(true, for: root)
            XCTAssertTrue(plan.visibilityState(for: root, visibility: visibility))
            try await assertUnchanged(fixture, baseline, action: "viewer-show-\(root.rawValue)")
        }
        // These are the existing semantic viewer's layer APIs, not unimplemented ghost controls.
    }

    func testActualCameraNavigationAndExplicitSaveHaveDifferentRevisionGranularity() async throws {
        let fixture = try await makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.base) }
        let baseline = try await snapshot(fixture)
        let package = try await fixture.store.load(projectID: projectID)
        let scene = try XCTUnwrap(package.revisions.last?.architecturalScene)
        let saved = try XCTUnwrap(scene.savedCameras.first)
        var navigation = RoomCameraNavigationState(pose: saved.pose)
        navigation = try navigation.translated(deltaX: 0.5, deltaZ: -0.25)
        XCTAssertNotEqual(navigation.pose, saved.pose)
        XCTAssertEqual(navigation.pose.position.y, 1.62)
        try await assertUnchanged(fixture, baseline, action: "architectural-camera-translate")
        let translated = navigation
        navigation = try navigation.turned(byRadians: .pi / 8)
        XCTAssertEqual(navigation.pose.position, translated.pose.position)
        XCTAssertNotEqual(navigation.pose.target, translated.pose.target)
        try await assertUnchanged(fixture, baseline, action: "architectural-camera-turn")

        var viewer = RoomViewerCamera.defaultState
        let actions: [(String, RoomViewerCameraAction)] = [
            ("orbit", .orbit(yawDeltaRadians: 0.25, pitchDeltaRadians: 0.1)),
            ("zoom", .zoom(deltaMeters: -0.25)),
            ("pan", .pan(delta: RoomPoint3D(x: 0.1, y: 0, z: 0.2))),
            ("first-person", .firstPerson),
            ("walk-tick", .move(localX: 0.5, localZ: 1, deltaTime: 1.0 / 60)),
            ("orbit-mode", .orbitMode),
            ("top", .top),
            ("front", .front),
            ("side", .side),
            ("reset", .reset),
        ]
        for (name, action) in actions {
            let previous = viewer
            viewer = try RoomViewerCameraReducer.reduce(viewer, action: action)
            XCTAssertNotEqual(viewer, previous, name)
            try await assertUnchanged(fixture, baseline, action: "semantic-viewer-\(name)")
        }
        XCTAssertThrowsError(try navigation.translated(deltaX: .nan, deltaZ: 0))
        XCTAssertThrowsError(
            try RoomViewerCameraReducer.reduce(viewer, action: .orbit(yawDeltaRadians: .infinity, pitchDeltaRadians: 0))
        )
        try await assertUnchanged(fixture, baseline, action: "invalid-navigation-input")

        // Positive control: explicitly saving the actual navigated pose is a real scene operation.
        let changed = try scene.replacingSavedCameras([
            try camera(pose: navigation.pose, focalLength: .millimeters35)
        ])
        let childID = "revision-transient-002"
        let childManifest = try await fixture.store.commitArchitecturalSceneRevision(
            projectID: projectID,
            expectedHeadRevisionID: revisionID,
            scene: changed,
            newRevisionID: childID
        )
        XCTAssertEqual(childManifest.parentRevisionID, revisionID)
        let child = try await snapshot(fixture)
        XCTAssertEqual(child.head, childID)
        XCTAssertEqual(child.revisionIDs, [revisionID, childID])
        XCTAssertNotEqual(child.sceneBytes, baseline.sceneBytes)
        let parentPrefix = "\(projectID)/revisions/\(revisionID)/"
        XCTAssertEqual(
            child.files.filter { $0.key.hasPrefix(parentPrefix) },
            baseline.files.filter { $0.key.hasPrefix(parentPrefix) }
        )
        print(
            "TRANSIENT_APPLIED action=explicit-camera-save parent=\(revisionID) head=\(child.head)"
            + " countBefore=1 countAfter=\(child.revisionIDs.count)"
            + " sceneBefore=\(baseline.sceneDigest) sceneAfter=\(child.sceneDigest)"
        )
        for callback in 0..<2 {
            do {
                _ = try await fixture.store.commitArchitecturalSceneRevision(
                    projectID: projectID,
                    expectedHeadRevisionID: revisionID,
                    scene: changed,
                    newRevisionID: "revision-transient-003"
                )
                XCTFail("An old-head duplicate completion must not create a second child.")
            } catch let error as RoomProjectStoreError {
                XCTAssertEqual(
                    error,
                    .parentDoesNotMatchHead(projectID: projectID, expected: childID, actual: revisionID)
                )
            }
            try await assertUnchanged(fixture, child, action: "duplicate-camera-save-\(callback)")
        }
    }

    func testActualBlueprintAndUnderlayDiscardAPIsLeaveAuthoredPackageUnchanged() async throws {
        let fixture = try await makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.base) }
        let baseline = try await snapshot(fixture)
        let dimensionScene = try RoomArchitecturalRoomFactory.scene(
            for: .rectangular(widthInches: 192, depthInches: 120, ceilingHeightInches: 96),
            sceneID: "scene.transient.discard"
        )
        let dimensionDraft = RoomBlueprintDraft(metadata: metadata(), scene: dimensionScene)
        let discarded = try await fixture.store.saveBlueprintDraft(dimensionDraft, decision: .discard)
        XCTAssertNil(discarded)
        try await assertUnchanged(fixture, baseline, action: "discard-dimension-draft")

        // Core treats this as an opaque resource; this is not app image-decoder evidence.
        let sourceBytes = Data("synthetic-underlay-discard-carrier".utf8)
        let source = fixture.base.appendingPathComponent("pending-plan.png")
        try sourceBytes.write(to: source)
        let underlay = try RoomArchitecturalUnderlay(
            id: RoomArchitecturalIdentifier(validating: "underlay.transient"),
            source: RoomArchitecturalUnderlaySource(
                kind: .png,
                resourcePath: "underlays/pending-plan.png",
                byteCount: sourceBytes.count,
                sha256Hex: RoomSHA256.hexDigest(of: sourceBytes)
            ),
            calibration: RoomArchitecturalUnderlayCalibration(
                firstSourcePoint: RoomArchitecturalSourcePoint(x: 0, y: 0),
                secondSourcePoint: RoomArchitecturalSourcePoint(x: 100, y: 0),
                realLengthMeters: 3.6576,
                anchorMeters: RoomArchitecturalPlanPoint(x: 0, z: 0),
                directionRadians: 0
            ),
            opacity: 0.5
        )
        let underlayScene = try RoomArchitecturalSceneEditor.setUnderlay(underlay, in: dimensionScene)
        let underlayDraft = RoomBlueprintDraft(
            metadata: metadata(),
            scene: underlayScene,
            assets: [
                RoomAssetInput(
                    sourceURL: source,
                    destination: try RoomRelativePath("underlays/pending-plan.png"),
                    scope: .revision
                )
            ]
        )
        let discardedImport = try await fixture.store.saveBlueprintDraft(underlayDraft, decision: .discard)
        XCTAssertNil(discardedImport)
        XCTAssertEqual(try Data(contentsOf: source), sourceBytes)
        try await assertUnchanged(fixture, baseline, action: "discard-underlay-import-draft")

        // Discards must not consume the queued identities or block a later explicit Save.
        let saveResult = try await fixture.store.saveBlueprintDraft(dimensionDraft, decision: .save)
        let saved = try XCTUnwrap(saveResult)
        XCTAssertEqual(saved.projectID, "project-transient-next")
        XCTAssertEqual(saved.headRevisionID, "revision-transient-next")
        let newPackage = try await fixture.store.load(projectID: saved.projectID)
        XCTAssertEqual(newPackage.revisions.count, 1)
        XCTAssertEqual(newPackage.revisions[0].architecturalScene, dimensionScene)
        let original = try await snapshot(fixture)
        XCTAssertEqual(original.head, baseline.head)
        XCTAssertEqual(original.revisionIDs, baseline.revisionIDs)
        XCTAssertEqual(original.sceneBytes, baseline.sceneBytes)
        XCTAssertEqual(
            original.files.filter { $0.key.hasPrefix("\(projectID)/") },
            baseline.files.filter { $0.key.hasPrefix("\(projectID)/") }
        )
        print(
            "TRANSIENT_APPLIED action=explicit-blueprint-save project=\(saved.projectID)"
            + " head=\(saved.headRevisionID) newProjectRevisionCount=\(newPackage.revisions.count)"
            + " originalHead=\(original.head) originalCount=\(original.revisionIDs.count)"
            + " originalScene=\(original.sceneDigest)"
        )
    }

    private struct Fixture {
        let base: URL
        let root: URL
        let store: LocalRoomProjectStore
    }

    private struct Snapshot {
        let head: String
        let revisionIDs: [String]
        let sceneBytes: Data
        let files: [String: Data]
        let entries: [String]
        var sceneDigest: String { RoomSHA256.hexDigest(of: sceneBytes) }
    }

    private func makeFixture() async throws -> Fixture {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(
            "RoomArchitecturalTransientContract-\(UUID().uuidString)", isDirectory: true
        )
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        let root = base.appendingPathComponent("store", isDirectory: true)
        let store = LocalRoomProjectStore(
            rootURL: root,
            clock: FixedRoomProjectClock(date: date),
            idGenerator: DeterministicRoomProjectIDGenerator(
                projectIDs: [projectID, "project-transient-next"],
                revisionIDs: [revisionID, "revision-transient-next"]
            )
        )
        let initialPose = RoomArchitecturalCameraPose(
            position: RoomArchitecturalCameraPoint(x: 1, y: 1.62, z: 1),
            target: RoomArchitecturalCameraPoint(x: 3, y: 1.62, z: 1)
        )
        let scene = try RoomArchitecturalRoomFactory.scene(
            for: .rectangular(widthInches: 144, depthInches: 120, ceilingHeightInches: 96),
            sceneID: "scene.transient.contract"
        ).replacingSavedCameras([try camera(pose: initialPose, focalLength: .millimeters28)])
        let result = try await store.saveBlueprintDraft(
            RoomBlueprintDraft(metadata: metadata(), scene: scene), decision: .save
        )
        XCTAssertEqual(try XCTUnwrap(result).projectID, projectID)
        let fixture = Fixture(base: base, root: root, store: store)
        let initial = try await snapshot(fixture)
        XCTAssertEqual(initial.head, revisionID)
        XCTAssertEqual(initial.revisionIDs, [revisionID])
        return fixture
    }

    private func camera(
        pose: RoomArchitecturalCameraPose,
        focalLength: RoomCameraFocalLength
    ) throws -> RoomArchitecturalCamera {
        RoomArchitecturalCamera(
            id: try RoomArchitecturalIdentifier(validating: "camera.transient"),
            displayName: "Transient contract camera",
            focalLength: focalLength,
            composition: .eyeLevel,
            pose: pose
        )
    }

    private func metadata() -> RoomMetadata {
        RoomMetadata(
            projectID: "draft-transient",
            customName: "Synthetic transient contract",
            captureDate: date,
            lastRevisedDate: date,
            manualLocation: "Fixture Lab",
            optionalGPS: nil,
            notes: "",
            tags: [],
            thumbnailRelativePath: nil,
            archived: false
        )
    }

    private func snapshot(_ fixture: Fixture) async throws -> Snapshot {
        let package = try await fixture.store.load(projectID: projectID)
        let revision = try XCTUnwrap(package.revisions.last)
        let scene = try XCTUnwrap(revision.architecturalScene)
        XCTAssertEqual(package.manifest.headRevisionID, revision.manifest.revisionID)
        XCTAssertEqual(package.revisions.count, package.manifest.revisionIDs.count)
        let sceneURL = fixture.root.appendingPathComponent(
            "\(projectID)/revisions/\(revision.manifest.revisionID)/architectural-scene.json"
        )
        let sceneBytes = try Data(contentsOf: sceneURL)
        XCTAssertEqual(sceneBytes, try RoomArchitecturalSceneCodec.encode(scene))
        let inventory = try fileInventory(at: fixture.root)
        return Snapshot(
            head: package.manifest.headRevisionID,
            revisionIDs: package.manifest.revisionIDs,
            sceneBytes: sceneBytes,
            files: inventory.files,
            entries: inventory.entries
        )
    }

    // DirectoryEnumerator iteration is synchronous, including under Swift 6 concurrency checks.
    private func fileInventory(at root: URL) throws -> (files: [String: Data], entries: [String]) {
        let enumerator = try XCTUnwrap(FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: [.isRegularFileKey]
        ))
        var files: [String: Data] = [:]
        var entries: [String] = []
        for case let url as URL in enumerator {
            let relative = String(url.path.dropFirst(root.path.count + 1))
            entries.append(relative)
            if try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true {
                files[relative] = try Data(contentsOf: url)
            }
        }
        return (files, entries.sorted())
    }

    private func assertUnchanged(
        _ fixture: Fixture,
        _ expected: Snapshot,
        action: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async throws {
        let actual = try await snapshot(fixture)
        XCTAssertEqual(actual.head, expected.head, action, file: file, line: line)
        XCTAssertEqual(actual.revisionIDs, expected.revisionIDs, action, file: file, line: line)
        XCTAssertEqual(actual.sceneBytes, expected.sceneBytes, action, file: file, line: line)
        XCTAssertEqual(actual.files, expected.files, action, file: file, line: line)
        XCTAssertEqual(actual.entries, expected.entries, action, file: file, line: line)
        print(
            "TRANSIENT_CONTRACT action=\(action) expectedHead=\(expected.head) actualHead=\(actual.head)"
            + " expectedCount=\(expected.revisionIDs.count) actualCount=\(actual.revisionIDs.count)"
            + " expectedScene=\(expected.sceneDigest) actualScene=\(actual.sceneDigest)"
            + " expectedFiles=\(expected.files.count) actualFiles=\(actual.files.count)"
        )
    }
}
