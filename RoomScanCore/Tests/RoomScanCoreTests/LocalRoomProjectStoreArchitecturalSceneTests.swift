import Foundation
import XCTest
@testable import RoomScanCore

/// Store-level contract for the optional revision-owned `architectural-scene.json`.
/// Every scene mutation is an immutable expected-head child; legacy and evidence bytes stay fixed.
final class LocalRoomProjectStoreArchitecturalSceneTests: XCTestCase {
    private let date = Date(timeIntervalSince1970: 1_704_067_200)
    private let sceneFileName = "architectural-scene.json"

    // MARK: VAL-CORE-010 legacy absence and explicit initialization

    func testLegacyRevisionLoadsWithoutSceneAndInitializationIsExplicit() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root, revisionIDs: ["revision-001", "revision-002"])
        let saved = try await saveLegacyProject(store)
        let projectDirectory = root.appendingPathComponent(saved.projectID, isDirectory: true)
        let projectBytes = try byteSnapshot(at: projectDirectory)
        let parentBytes = try byteSnapshot(at: revisionURL(root, saved.projectID, "revision-001"))

        let legacy = try await store.load(projectID: saved.projectID)
        XCTAssertNil(legacy.revisions[0].architecturalScene)
        XCTAssertEqual(try byteSnapshot(at: projectDirectory), projectBytes, "Loading a legacy package must not write.")
        XCTAssertFalse(pathExists(sceneURL(root, saved.projectID, "revision-001")))

        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        let child = try await store.commitArchitecturalSceneRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-001",
            scene: scene,
            newRevisionID: "revision-002"
        )
        XCTAssertEqual(child.parentRevisionID, "revision-001")
        XCTAssertEqual(child.reason, .edit)
        XCTAssertEqual(try byteSnapshot(at: revisionURL(root, saved.projectID, "revision-001")), parentBytes)
        XCTAssertEqual(
            try Data(contentsOf: sceneURL(root, saved.projectID, "revision-002")),
            try RoomArchitecturalSceneCodec.encode(scene)
        )

        let reloaded = try await store.load(projectID: saved.projectID)
        XCTAssertEqual(reloaded.manifest.headRevisionID, "revision-002")
        XCTAssertEqual(reloaded.revisions[1].architecturalScene, scene)
        XCTAssertNil(reloaded.revisions[0].architecturalScene)
        XCTAssertNil(reloaded.revisions[1].manifest.captureEvidence, "A scene must never fabricate capture evidence.")
        XCTAssertEqual(
            reloaded.revisions[1].payload.semanticSnapshot.structuralElements,
            reloaded.revisions[0].payload.semanticSnapshot.structuralElements
        )
        XCTAssertEqual(
            reloaded.revisions[1].payload.semanticSnapshot.objectElements,
            reloaded.revisions[0].payload.semanticSnapshot.objectElements
        )
    }

    // MARK: M2-B13 literal pre-endcap-slot package compatibility

    func testLiteralFiveSlotEndcapPackageLoadsWithoutRewriteAndGenerates() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root, revisionIDs: ["revision-001", "revision-002"])
        let saved = try await saveLegacyProject(store)
        let fixture = try RoomArchitecturalSceneFixtures.bayPlaced(
            .gondolaEndcap,
            name: "fixture.endcap.historical",
            x: 20,
            z: 30
        )
        _ = try await store.commitArchitecturalSceneRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-001",
            scene: try RoomArchitecturalSceneFixtures.pharmacyBay(fixtures: [fixture]),
            newRevisionID: "revision-002"
        )

        let historical = try RoomPharmacyEndcapCompatibilityTestSupport.sceneData(productProxies: false)
        let location = sceneURL(root, saved.projectID, "revision-002")
        try historical.write(to: location)
        let projectDirectory = root.appendingPathComponent(saved.projectID, isDirectory: true)
        let before = try byteSnapshot(at: projectDirectory)

        let loaded = try await store.load(projectID: saved.projectID)
        let scene = try XCTUnwrap(loaded.revisions.last?.architecturalScene)
        let loadedFixture = try XCTUnwrap(scene.fixtures.first)
        XCTAssertEqual(
            loadedFixture.materialAssignments.map(\.slot),
            RoomPharmacyEndcapCompatibilityTestSupport.historicalSlots
        )
        XCTAssertEqual(try RoomArchitecturalSceneCodec.encode(scene), historical)
        XCTAssertEqual(try byteSnapshot(at: projectDirectory), before, "The real store load must not rewrite history.")
        let output = try RoomNeutralSceneGenerator.generate(scene)
        let proxyMeshes = output.meshes.filter { mesh in
            guard case let .fixture(_, component) = mesh.kind else { return false }
            return component == .productProxies
        }
        XCTAssertTrue(proxyMeshes.isEmpty, "The era default leaves the endcap unstocked without inventing proxy geometry.")
        XCTAssertEqual(try Data(contentsOf: location), historical)
    }

    // MARK: M2-B14 literal pre-emissive-slot package compatibility

    func testLiteralPreSlotRefrigeratorPackageLoadsWithoutRewriteAndGenerates() async throws {
        try await assertLiteralClinicalPackageLoadsWithoutRewrite(for: .rxRefrigerator)
    }

    func testLiteralPreSlotCompoundingPackageLoadsWithoutRewriteAndGenerates() async throws {
        try await assertLiteralClinicalPackageLoadsWithoutRewrite(for: .rxCompounding)
    }

    private func assertLiteralClinicalPackageLoadsWithoutRewrite(for id: RoomPharmacyFixtureID) async throws {
        typealias Support = RoomPharmacyClinicalCompatibilityTestSupport
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root, revisionIDs: ["revision-001", "revision-002"])
        let saved = try await saveLegacyProject(store)
        let currentFixture = try Support.currentFixture(for: id)
        _ = try await store.commitArchitecturalSceneRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-001",
            scene: try RoomArchitecturalSceneFixtures.pharmacyBay(fixtures: [currentFixture]),
            newRevisionID: "revision-002"
        )

        let historical = try Support.sceneData(for: id)
        let location = sceneURL(root, saved.projectID, "revision-002")
        try historical.write(to: location)
        let projectDirectory = root.appendingPathComponent(saved.projectID, isDirectory: true)
        let before = try byteSnapshot(at: projectDirectory)

        let loaded = try await store.load(projectID: saved.projectID)
        let scene = try XCTUnwrap(loaded.revisions.last?.architecturalScene)
        let fixture = try XCTUnwrap(scene.fixtures.first)
        XCTAssertEqual(fixture.materialAssignments.map(\.slot), Support.historicalSlots(for: id))
        XCTAssertEqual(try RoomArchitecturalSceneCodec.encode(scene), historical)
        XCTAssertEqual(try byteSnapshot(at: projectDirectory), before, "The real store load must not rewrite history.")

        let output = try RoomNeutralSceneGenerator.generate(scene)
        let expected = try XCTUnwrap(
            fixture.materialAssignments.first { $0.slot == Support.predecessorSlot(for: id) }?.materialID
        )
        let component = Support.emissiveComponent(for: id)
        var resolved = Set<RoomArchitecturalIdentifier>()
        for mesh in output.meshes {
            guard case let .fixture(fixtureID, actualComponent) = mesh.kind,
                  fixtureID == fixture.id,
                  actualComponent == component
            else { continue }
            for material in mesh.submeshMaterialIDs {
                if let material { resolved.insert(material) }
            }
        }
        XCTAssertEqual(resolved, [expected])
        XCTAssertEqual(fixture.materialAssignments.map(\.slot), Support.historicalSlots(for: id))
        XCTAssertEqual(try Data(contentsOf: location), historical)
    }

    // MARK: VAL-CORE-011 malformed present scenes fail closed

    func testMalformedPresentSceneFailsClosedWithoutHeadOrByteChange() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root, revisionIDs: ["revision-001", "revision-002", "revision-003"])
        let saved = try await saveLegacyProject(store)
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        _ = try await store.commitArchitecturalSceneRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-001",
            scene: scene,
            newRevisionID: "revision-002"
        )
        let loaded = try await store.load(projectID: saved.projectID)
        let editPayload = try XCTUnwrap(loaded.revisions.last).payload

        let sceneLocation = sceneURL(root, saved.projectID, "revision-002")
        let original = try Data(contentsOf: sceneLocation)
        let text = String(decoding: original, as: UTF8.self)
        let prettyPrinted = try JSONSerialization.data(
            withJSONObject: JSONSerialization.jsonObject(with: original),
            options: [.prettyPrinted, .sortedKeys]
        )
        let corruptions: [(label: String, bytes: Data)] = [
            ("truncated", original.prefix(original.count - 24)),
            ("unsupported schema", Data(text.replacingOccurrences(of: "roomscan-arch-scene-v1", with: "roomscan-arch-scene-v2").utf8)),
            ("disclaimer mismatch", Data(text.replacingOccurrences(of: "Planning assistance only.", with: "Planning help only.").utf8)),
            ("noncanonical bytes", prettyPrinted),
        ]
        let projectDirectory = root.appendingPathComponent(saved.projectID, isDirectory: true)
        for corruption in corruptions {
            try corruption.bytes.write(to: sceneLocation)
            let before = try byteSnapshot(at: projectDirectory)

            do {
                _ = try await store.load(projectID: saved.projectID)
                XCTFail("Expected the \(corruption.label) scene to fail closed on load.")
            } catch let error as RoomProjectStoreError {
                guard case .invalidArchitecturalScene = error else {
                    return XCTFail("Unexpected \(corruption.label) load error: \(error)")
                }
            }
            do {
                _ = try await store.commitEditRevision(
                    projectID: saved.projectID,
                    expectedHeadRevisionID: "revision-002",
                    payload: editPayload,
                    newRevisionID: "revision-003"
                )
                XCTFail("Expected an edit over the \(corruption.label) scene to fail closed.")
            } catch let error as RoomProjectStoreError {
                guard case .invalidArchitecturalScene = error else {
                    return XCTFail("Unexpected \(corruption.label) edit error: \(error)")
                }
            }
            XCTAssertEqual(try byteSnapshot(at: projectDirectory), before, corruption.label)
            XCTAssertFalse(pathExists(revisionURL(root, saved.projectID, "revision-003")), corruption.label)
            try original.write(to: sceneLocation)
        }
        let restored = try await store.load(projectID: saved.projectID)
        XCTAssertEqual(restored.revisions[1].architecturalScene, scene)
    }

    // MARK: VAL-CORE-011 reserved filename cannot be an input asset

    func testReservedSceneFilenameIsRejectedAsAssetInputWithoutPromotion() async throws {
        let root = temporaryRoot()
        let sources = temporaryRoot()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: sources)
        }
        try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
        let store = makeStore(root: root, revisionIDs: ["revision-001", "revision-002", "revision-003", "revision-004"])
        let saved = try await saveLegacyProject(store)
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        _ = try await store.commitArchitecturalSceneRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-001",
            scene: scene,
            newRevisionID: "revision-002"
        )
        let head = try await store.load(projectID: saved.projectID)
        let payload = try XCTUnwrap(head.revisions.last).payload
        let projectDirectory = root.appendingPathComponent(saved.projectID, isDirectory: true)
        let before = try byteSnapshot(at: projectDirectory)

        for name in [sceneFileName, "Architectural-Scene.json"] {
            let source = sources.appendingPathComponent("input-\(name)")
            try Data("not a scene".utf8).write(to: source)
            do {
                _ = try await store.appendEditRevision(
                    projectID: saved.projectID,
                    payload: payload,
                    newRevisionID: "revision-003",
                    assets: [
                        RoomAssetInput(sourceURL: source, destination: try RoomRelativePath(name), scope: .revision),
                    ]
                )
                XCTFail("Expected \(name) to be reserved.")
            } catch let error as RoomProjectStoreError {
                XCTAssertEqual(error, .invalidRelativePath(name))
            }
            XCTAssertEqual(try byteSnapshot(at: projectDirectory), before, name)
            XCTAssertFalse(pathExists(revisionURL(root, saved.projectID, "revision-003")), name)
        }

        // Nested paths are ordinary attachments; only the top-level scene name is reserved.
        let nested = sources.appendingPathComponent("nested-attachment.bin")
        try Data("attachment".utf8).write(to: nested)
        let edit = try await store.appendEditRevision(
            projectID: saved.projectID,
            payload: payload,
            newRevisionID: "revision-004",
            assets: [
                RoomAssetInput(
                    sourceURL: nested,
                    destination: try RoomRelativePath("attachments/\(sceneFileName)"),
                    scope: .revision
                ),
            ]
        )
        XCTAssertEqual(edit.parentRevisionID, "revision-002")
        XCTAssertEqual(
            try Data(contentsOf: sceneURL(root, saved.projectID, "revision-004")),
            try RoomArchitecturalSceneCodec.encode(scene),
            "The top-level scene is carried exactly into an ordinary edit."
        )
    }

    // MARK: VAL-CORE-012 immutable expected-head CAS

    func testStaleSceneCommitIsRejectedBeforeStagingAndParentStaysIdentical() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root, revisionIDs: ["revision-001", "revision-002", "revision-003"])
        let saved = try await saveLegacyProject(store)
        _ = try await store.commitArchitecturalSceneRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-001",
            scene: try RoomArchitecturalSceneFixtures.pharmacyBay(),
            newRevisionID: "revision-002"
        )
        let projectDirectory = root.appendingPathComponent(saved.projectID, isDirectory: true)
        let bytesBefore = try byteSnapshot(at: projectDirectory)
        let entriesBefore = try FileManager.default.contentsOfDirectory(atPath: projectDirectory.path).sorted()

        do {
            _ = try await store.commitArchitecturalSceneRevision(
                projectID: saved.projectID,
                expectedHeadRevisionID: "revision-001",
                scene: try RoomArchitecturalSceneFixtures.makeScene(),
                newRevisionID: "revision-003"
            )
            XCTFail("Expected a stale scene commit to be rejected.")
        } catch let error as RoomProjectStoreError {
            XCTAssertEqual(
                error,
                .parentDoesNotMatchHead(projectID: saved.projectID, expected: "revision-002", actual: "revision-001")
            )
        }
        XCTAssertEqual(try byteSnapshot(at: projectDirectory), bytesBefore)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: projectDirectory.path).sorted(), entriesBefore)
        XCTAssertFalse(pathExists(revisionURL(root, saved.projectID, "revision-003")))
    }

    // MARK: VAL-CORE-013 injected staging, promotion, and manifest faults

    func testSceneCommitFaultMatrixLeavesTruthfulRecoverableState() async throws {
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        let points: [RoomProjectStoreFaultPoint] = [
            .afterRevisionStagingBeforeValidation,
            .afterRevisionStagingBeforeMarker,
            .afterRevisionPromotionBeforeManifest,
            .afterRevisionManifestBeforeMarkerRemoval,
        ]
        for point in points {
            let root = temporaryRoot()
            defer { try? FileManager.default.removeItem(at: root) }
            let setup = makeStore(root: root, revisionIDs: ["revision-001"])
            let saved = try await saveLegacyProject(setup)
            let projectDirectory = root.appendingPathComponent(saved.projectID, isDirectory: true)

            let injected = makeStore(
                root: root,
                revisionIDs: [],
                faultInjector: FailingRoomProjectStoreFaultInjector(point: point)
            )
            do {
                _ = try await injected.commitArchitecturalSceneRevision(
                    projectID: saved.projectID,
                    expectedHeadRevisionID: "revision-001",
                    scene: scene,
                    newRevisionID: "revision-002"
                )
                XCTFail("Expected an injected failure at \(point.rawValue).")
            } catch let error as RoomProjectStoreError {
                XCTAssertEqual(error, .injectedFailure(point), point.rawValue)
            }

            XCTAssertFalse(pathExists(projectDirectory.appendingPathComponent(".pending-revision.json")), point.rawValue)
            XCTAssertEqual(try stagingEntries(in: projectDirectory), [], point.rawValue)
            let reloaded = try await setup.load(projectID: saved.projectID)
            if point == .afterRevisionManifestBeforeMarkerRemoval {
                // The manifest already names the child, so recovery keeps it and never rolls it back.
                XCTAssertEqual(reloaded.manifest.headRevisionID, "revision-002", point.rawValue)
                XCTAssertEqual(reloaded.revisions[1].architecturalScene, scene, point.rawValue)
                do {
                    _ = try await setup.commitArchitecturalSceneRevision(
                        projectID: saved.projectID,
                        expectedHeadRevisionID: "revision-001",
                        scene: scene,
                        newRevisionID: "revision-003"
                    )
                    XCTFail("A retry after a committed head must not duplicate the child.")
                } catch let error as RoomProjectStoreError {
                    XCTAssertEqual(
                        error,
                        .parentDoesNotMatchHead(projectID: saved.projectID, expected: "revision-002", actual: "revision-001")
                    )
                }
                let afterRetry = try await setup.load(projectID: saved.projectID)
                XCTAssertEqual(afterRetry.manifest.revisionIDs, ["revision-001", "revision-002"], point.rawValue)
            } else {
                XCTAssertEqual(reloaded.manifest.headRevisionID, "revision-001", point.rawValue)
                XCTAssertEqual(reloaded.manifest.revisionIDs, ["revision-001"], point.rawValue)
                XCTAssertFalse(pathExists(revisionURL(root, saved.projectID, "revision-002")), point.rawValue)
                let retry = try await setup.commitArchitecturalSceneRevision(
                    projectID: saved.projectID,
                    expectedHeadRevisionID: "revision-001",
                    scene: scene,
                    newRevisionID: "revision-002"
                )
                XCTAssertEqual(retry.revisionID, "revision-002", point.rawValue)
                let afterRetry = try await setup.load(projectID: saved.projectID)
                XCTAssertEqual(afterRetry.revisions[1].architecturalScene, scene, point.rawValue)
            }
        }
    }

    // MARK: VAL-CORE-014 copy, duplicate, revert, and lineage

    func testDuplicateRevertAndEditCarryExactSceneBytesWithAppendOnlyLineage() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(
            root: root,
            revisionIDs: ["revision-001", "revision-dup-001"],
            projectIDs: ["project-001", "project-dup-001"]
        )
        let saved = try await saveLegacyProject(store)
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        _ = try await store.commitArchitecturalSceneRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-001",
            scene: scene,
            newRevisionID: "revision-002"
        )
        let sceneBytes = try RoomArchitecturalSceneCodec.encode(scene)
        let sceneRevisionBytes = try byteSnapshot(at: revisionURL(root, saved.projectID, "revision-002"))

        let beforeEdit = try await store.load(projectID: saved.projectID)
        let headPayload = try XCTUnwrap(beforeEdit.revisions.last).payload
        let edit = try await store.commitEditRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-002",
            payload: headPayload,
            newRevisionID: "revision-003"
        )
        XCTAssertEqual(edit.parentRevisionID, "revision-002")
        XCTAssertEqual(try Data(contentsOf: sceneURL(root, saved.projectID, "revision-003")), sceneBytes)

        let revertLegacy = try await store.restoreAsNewRevision(
            projectID: saved.projectID,
            sourceRevisionID: "revision-001",
            newRevisionID: "revision-004"
        )
        XCTAssertEqual(revertLegacy.reason, .revert)
        XCTAssertEqual(revertLegacy.restoredFromRevisionID, "revision-001")
        XCTAssertFalse(pathExists(sceneURL(root, saved.projectID, "revision-004")), "Reverting to a legacy state is scene-free.")

        let revertScene = try await store.restoreAsNewRevision(
            projectID: saved.projectID,
            sourceRevisionID: "revision-002",
            newRevisionID: "revision-005"
        )
        XCTAssertEqual(revertScene.parentRevisionID, "revision-004")
        XCTAssertEqual(revertScene.restoredFromRevisionID, "revision-002")
        XCTAssertEqual(try Data(contentsOf: sceneURL(root, saved.projectID, "revision-005")), sceneBytes)
        XCTAssertEqual(try byteSnapshot(at: revisionURL(root, saved.projectID, "revision-002")), sceneRevisionBytes)

        let copy = try await store.duplicate(projectID: saved.projectID)
        XCTAssertEqual(copy.projectID, "project-dup-001")
        let copied = try await store.load(projectID: copy.projectID)
        XCTAssertEqual(copied.manifest.revisionIDs, ["revision-dup-001"])
        XCTAssertEqual(copied.revisions[0].manifest.reason, .duplicate)
        XCTAssertEqual(copied.revisions[0].architecturalScene, scene)
        XCTAssertEqual(try Data(contentsOf: sceneURL(root, copy.projectID, "revision-dup-001")), sceneBytes)
        let source = try await store.load(projectID: saved.projectID)
        XCTAssertEqual(source.manifest.headRevisionID, "revision-005", "Duplication must not move the source head.")
    }

    func testLegacyDuplicateAndRestoreStaySceneFree() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(
            root: root,
            revisionIDs: ["revision-001", "revision-002", "revision-003"],
            projectIDs: ["project-001", "project-002"]
        )
        let saved = try await saveLegacyProject(store)
        let copy = try await store.duplicate(projectID: saved.projectID)
        let copied = try await store.load(projectID: copy.projectID)
        XCTAssertNil(copied.revisions[0].architecturalScene)
        XCTAssertFalse(pathExists(sceneURL(root, copy.projectID, "revision-002")))

        let restored = try await store.restoreAsNewRevision(
            projectID: saved.projectID,
            sourceRevisionID: "revision-001",
            newRevisionID: "revision-003"
        )
        XCTAssertEqual(restored.reason, .revert)
        XCTAssertFalse(pathExists(sceneURL(root, saved.projectID, "revision-003")))
        let reloaded = try await store.load(projectID: saved.projectID)
        XCTAssertNil(reloaded.revisions.last?.architecturalScene)
    }

    // MARK: VAL-CORE-014 recovery retains scene bytes and lineage

    func testBackupRecoveryRetainsExactSceneBytesAndLineage() async throws {
        let sourceRoot = temporaryRoot()
        let backupWorkspace = temporaryRoot()
        let targetRoot = temporaryRoot()
        let recoveryWorkspace = temporaryRoot()
        defer {
            for url in [sourceRoot, backupWorkspace, targetRoot, recoveryWorkspace] {
                try? FileManager.default.removeItem(at: url)
            }
        }
        try FileManager.default.createDirectory(at: recoveryWorkspace, withIntermediateDirectories: true)
        let source = makeStore(root: sourceRoot, revisionIDs: ["revision-001"])
        let saved = try await saveLegacyProject(source)
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        _ = try await source.commitArchitecturalSceneRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-001",
            scene: scene,
            newRevisionID: "revision-002"
        )
        let sourceSceneBytes = try Data(contentsOf: sceneURL(sourceRoot, saved.projectID, "revision-002"))

        let materialization = try await source.materializeBackupSnapshot(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-002",
            into: backupWorkspace
        )
        let snapshot = try await RoomProjectBackupArchive.build(
            materialization: materialization,
            archiveURL: backupWorkspace.appendingPathComponent("snapshot.zip")
        )

        let target = LocalRoomProjectStore(
            rootURL: targetRoot,
            clock: FixedRoomProjectClock(date: date),
            idGenerator: DeterministicRoomProjectIDGenerator(projectIDs: ["recovered-copy-001"], revisionIDs: [])
        )
        let preparation = try await target.prepareRecovery(
            archiveURL: snapshot.archiveURL,
            expectedCloudDescriptor: snapshot.descriptor,
            into: recoveryWorkspace.appendingPathComponent("exact", isDirectory: true)
        )
        let restored = try await target.commitPreparedRecovery(preparation, conflictPolicy: .failIfDivergent)
        guard case .restored = restored else {
            return XCTFail("Expected an exact restore of the scene-bearing backup.")
        }
        let restoredPackage = try await target.load(projectID: saved.projectID)
        XCTAssertEqual(restoredPackage.revisions[1].architecturalScene, scene)
        XCTAssertEqual(try Data(contentsOf: sceneURL(targetRoot, saved.projectID, "revision-002")), sourceSceneBytes)
        XCTAssertNil(restoredPackage.revisions[0].architecturalScene)

        // Diverge the restored original so the same archive recovers as a copy.
        let divergent = makeStore(root: targetRoot, revisionIDs: ["revision-003"])
        let divergentHead = try XCTUnwrap(restoredPackage.revisions.last)
        _ = try await divergent.commitEditRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-002",
            payload: divergentHead.payload,
            newRevisionID: "revision-003"
        )
        let copyPreparation = try await target.prepareRecovery(
            archiveURL: snapshot.archiveURL,
            expectedCloudDescriptor: snapshot.descriptor,
            into: recoveryWorkspace.appendingPathComponent("copy", isDirectory: true)
        )
        let copyResult = try await target.commitPreparedRecovery(copyPreparation, conflictPolicy: .recoverAsCopy)
        guard case .recoveredCopy = copyResult else {
            return XCTFail("Expected the divergent original to recover as a copy.")
        }
        let copied = try await target.load(projectID: "recovered-copy-001")
        XCTAssertEqual(copied.revisions[1].architecturalScene, scene)
        XCTAssertEqual(
            try Data(contentsOf: sceneURL(targetRoot, "recovered-copy-001", "revision-002")),
            sourceSceneBytes
        )
        XCTAssertEqual(try Data(contentsOf: sceneURL(targetRoot, saved.projectID, "revision-002")), sourceSceneBytes)
    }

    func testGenericRevertAppendCarriesTheRestoredSourceSceneNotTheHead() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root, revisionIDs: ["revision-001"])
        let saved = try await saveLegacyProject(store)
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        _ = try await store.commitArchitecturalSceneRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-001",
            scene: scene,
            newRevisionID: "revision-002"
        )
        let package = try await store.load(projectID: saved.projectID)
        let legacyPayload = try XCTUnwrap(package.revisions.first).payload
        let scenePayload = try XCTUnwrap(package.revisions.last).payload

        let toLegacy = try await store.appendRevision(
            projectID: saved.projectID,
            revisionID: "revision-003",
            parentRevisionID: "revision-002",
            reason: .revert,
            payload: legacyPayload,
            restoredFromRevisionID: "revision-001"
        )
        XCTAssertEqual(toLegacy.restoredFromRevisionID, "revision-001")
        XCTAssertFalse(
            pathExists(sceneURL(root, saved.projectID, "revision-003")),
            "A generic revert to a legacy source must be scene-free even though the head has a scene."
        )

        let toScene = try await store.appendRevision(
            projectID: saved.projectID,
            revisionID: "revision-004",
            parentRevisionID: "revision-003",
            reason: .revert,
            payload: scenePayload,
            restoredFromRevisionID: "revision-002"
        )
        XCTAssertEqual(toScene.restoredFromRevisionID, "revision-002")
        XCTAssertEqual(
            try Data(contentsOf: sceneURL(root, saved.projectID, "revision-004")),
            try RoomArchitecturalSceneCodec.encode(scene)
        )
        let reloaded = try await store.load(projectID: saved.projectID)
        XCTAssertEqual(reloaded.manifest.revisionIDs, ["revision-001", "revision-002", "revision-003", "revision-004"])
        XCTAssertEqual(reloaded.revisions[3].architecturalScene, scene)
    }

    // MARK: VAL-CORE-015 completion callbacks are idempotent and reads create no revision

    func testRepeatedReadsAndDuplicateCompletionCallbacksCreateOneChild() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root, revisionIDs: ["revision-001", "revision-002", "revision-003"])
        let saved = try await saveLegacyProject(store)
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        _ = try await store.commitArchitecturalSceneRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-001",
            scene: scene,
            newRevisionID: "revision-002"
        )
        let projectDirectory = root.appendingPathComponent(saved.projectID, isDirectory: true)
        let stableBytes = try byteSnapshot(at: projectDirectory)
        for _ in 0..<3 {
            _ = try await store.load(projectID: saved.projectID)
        }
        XCTAssertEqual(try byteSnapshot(at: projectDirectory), stableBytes, "Reads must not create a revision.")

        for _ in 0..<2 {
            do {
                _ = try await store.commitArchitecturalSceneRevision(
                    projectID: saved.projectID,
                    expectedHeadRevisionID: "revision-001",
                    scene: scene,
                    newRevisionID: "revision-003"
                )
                XCTFail("A repeated completion for an already-applied head must not create a child.")
            } catch let error as RoomProjectStoreError {
                XCTAssertEqual(
                    error,
                    .parentDoesNotMatchHead(projectID: saved.projectID, expected: "revision-002", actual: "revision-001")
                )
            }
        }
        XCTAssertEqual(try byteSnapshot(at: projectDirectory), stableBytes)
        let reloaded = try await store.load(projectID: saved.projectID)
        XCTAssertEqual(reloaded.manifest.revisionIDs, ["revision-001", "revision-002"])
    }

    // MARK: VAL-CORE-016 raw evidence and compatibility payloads

    func testSceneCommitPreservesRawEvidenceBytesAndCompatibilityPayload() async throws {
        let root = temporaryRoot()
        let sources = temporaryRoot()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: sources)
        }
        try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
        let rawData = Data("{\"capturedRoomData\":\"raw\"}".utf8)
        let processedData = Data("{\"capturedRoom\":\"processed\"}".utf8)
        let nativeData = Data([0x50, 0x4B, 0x03, 0x04, 0x00, 0x01, 0x02, 0x03])
        let evidenceFiles: [(path: String, bytes: Data)] = [
            ("evidence/roomplan/captured-room-data.json", rawData),
            ("evidence/roomplan/captured-room.json", processedData),
            ("evidence/native/RoomScan.usdz", nativeData),
        ]
        var assets: [RoomAssetInput] = []
        for file in evidenceFiles {
            let source = sources.appendingPathComponent(file.path.replacingOccurrences(of: "/", with: "-"))
            try file.bytes.write(to: source)
            assets.append(RoomAssetInput(
                sourceURL: source,
                destination: try RoomRelativePath(file.path),
                scope: .revision
            ))
        }
        let evidence = makeRoomPlanEvidence(raw: rawData, processed: processedData, native: nativeData)

        let store = makeStore(root: root, revisionIDs: ["revision-001", "revision-002"])
        let initial = try await store.commitInitialCapture(
            RoomInitialCaptureCommit(draft: makeRoomPlanDraft(), evidence: evidence, assets: assets),
            decision: .save
        )
        let projectID = try XCTUnwrap(initial).projectID
        let parentEvidenceBytes = try byteSnapshot(
            at: revisionURL(root, projectID, "revision-001").appendingPathComponent("evidence", isDirectory: true)
        )

        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        _ = try await store.commitArchitecturalSceneRevision(
            projectID: projectID,
            expectedHeadRevisionID: "revision-001",
            scene: scene,
            newRevisionID: "revision-002"
        )
        let reloaded = try await store.load(projectID: projectID)
        XCTAssertEqual(reloaded.revisions[1].manifest.captureEvidence, evidence)
        XCTAssertEqual(
            try byteSnapshot(at: revisionURL(root, projectID, "revision-002").appendingPathComponent("evidence", isDirectory: true)),
            parentEvidenceBytes,
            "Raw evidence bytes must be unchanged."
        )
        for file in evidenceFiles {
            XCTAssertEqual(
                try Data(contentsOf: revisionURL(root, projectID, "revision-002").appendingPathComponent(file.path)),
                file.bytes
            )
        }
        XCTAssertEqual(
            reloaded.revisions[1].payload.semanticSnapshot.structuralElements,
            reloaded.revisions[0].payload.semanticSnapshot.structuralElements
        )
        XCTAssertEqual(reloaded.revisions[1].payload.annotations, reloaded.revisions[0].payload.annotations)
        XCTAssertEqual(reloaded.revisions[1].payload.measurements, reloaded.revisions[0].payload.measurements)
        XCTAssertEqual(reloaded.revisions[1].payload.photos, reloaded.revisions[0].payload.photos)
        XCTAssertEqual(reloaded.revisions[1].architecturalScene, scene)
    }

    // MARK: VAL-CORE-012/015 racing writers and duplicate completions

    func testConcurrentCompletionsForOneAppliedHeadCreateExactlyOneChild() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root, revisionIDs: ["revision-001"])
        let saved = try await saveLegacyProject(store)
        let projectID = saved.projectID
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        let candidates = ["revision-002", "revision-003", "revision-004", "revision-005"]

        let outcomes: [(String, RoomProjectStoreError?)] = await withTaskGroup(
            of: (String, RoomProjectStoreError?).self
        ) { group in
            for revisionID in candidates {
                group.addTask {
                    do {
                        _ = try await store.commitArchitecturalSceneRevision(
                            projectID: projectID,
                            expectedHeadRevisionID: "revision-001",
                            scene: scene,
                            newRevisionID: revisionID
                        )
                        return (revisionID, nil)
                    } catch let error as RoomProjectStoreError {
                        return (revisionID, error)
                    } catch {
                        return (revisionID, .storageFailure("Unexpected error type."))
                    }
                }
            }
            var collected: [(String, RoomProjectStoreError?)] = []
            for await outcome in group {
                collected.append(outcome)
            }
            return collected
        }

        let winners = outcomes.filter { $0.1 == nil }
        XCTAssertEqual(winners.count, 1, "Exactly one completion may apply the expected head.")
        guard let winner = winners.first?.0 else {
            return XCTFail("No completion applied the expected head.")
        }
        for loser in outcomes where loser.0 != winner {
            XCTAssertEqual(
                loser.1,
                RoomProjectStoreError.parentDoesNotMatchHead(
                    projectID: projectID,
                    expected: winner,
                    actual: "revision-001"
                ),
                loser.0
            )
        }

        let projectDirectory = root.appendingPathComponent(projectID, isDirectory: true)
        let reloaded = try await store.load(projectID: projectID)
        XCTAssertEqual(reloaded.manifest.headRevisionID, winner)
        XCTAssertEqual(reloaded.manifest.revisionIDs, ["revision-001", winner])
        XCTAssertEqual(try Data(contentsOf: sceneURL(root, projectID, winner)), try RoomArchitecturalSceneCodec.encode(scene))
        XCTAssertEqual(try stagingEntries(in: projectDirectory), [], "A lost race must leave no staging residue.")
    }

    // MARK: VAL-CORE-014 recovery validates the archived scene

    func testBackupRecoveryFailsClosedForMalformedSceneInArchive() async throws {
        let sourceRoot = temporaryRoot()
        let backupWorkspace = temporaryRoot()
        let targetRoot = temporaryRoot()
        let recoveryWorkspace = temporaryRoot()
        defer {
            for url in [sourceRoot, backupWorkspace, targetRoot, recoveryWorkspace] {
                try? FileManager.default.removeItem(at: url)
            }
        }
        try FileManager.default.createDirectory(at: recoveryWorkspace, withIntermediateDirectories: true)
        let source = makeStore(root: sourceRoot, revisionIDs: ["revision-001"])
        let saved = try await saveLegacyProject(source)
        _ = try await source.commitArchitecturalSceneRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-001",
            scene: try RoomArchitecturalSceneFixtures.pharmacyBay(),
            newRevisionID: "revision-002"
        )

        let materialization = try await source.materializeBackupSnapshot(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-002",
            into: backupWorkspace
        )
        // Truncate only the staged copy so the archive digests describe the corrupt document.
        let sceneEntry = try XCTUnwrap(materialization.entries.first {
            $0.packageRelativePath.value == "revisions/revision-002/architectural-scene.json"
        })
        let stagedScene = materialization.workspaceURL.appendingPathComponent(
            sceneEntry.workspaceRelativePath.value
        )
        let canonical = try Data(contentsOf: stagedScene)
        try Data(canonical.prefix(canonical.count - 24)).write(to: stagedScene)
        let snapshot = try await RoomProjectBackupArchive.build(
            materialization: materialization,
            archiveURL: backupWorkspace.appendingPathComponent("snapshot.zip")
        )

        let target = LocalRoomProjectStore(
            rootURL: targetRoot,
            clock: FixedRoomProjectClock(date: date),
            idGenerator: DeterministicRoomProjectIDGenerator(projectIDs: [saved.projectID], revisionIDs: [])
        )
        do {
            let preparation = try await target.prepareRecovery(
                archiveURL: snapshot.archiveURL,
                expectedCloudDescriptor: snapshot.descriptor,
                into: recoveryWorkspace.appendingPathComponent("exact", isDirectory: true)
            )
            _ = try await target.commitPreparedRecovery(preparation, conflictPolicy: .failIfDivergent)
            XCTFail("A recovery with a truncated archived scene must not promote a package.")
        } catch {
            XCTAssertTrue(
                String(describing: error).contains("invalidArchitecturalScene"),
                "Recovery must report the typed scene failure, got \(error)."
            )
        }
        XCTAssertFalse(
            pathExists(targetRoot.appendingPathComponent(saved.projectID, isDirectory: true)),
            "No recovered package may be promoted from a malformed scene."
        )
    }

    // MARK: Helpers

    // MARK: VAL-CORE-016 read-only projection rejects semantic writes before staging

    func testSemanticWritesOnSceneBearingHeadFailBeforeStagingWithTypedError() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root, revisionIDs: ["revision-001", "revision-002", "revision-003"])
        let saved = try await saveLegacyProject(store)
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        _ = try await store.commitArchitecturalSceneRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-001",
            scene: scene,
            newRevisionID: "revision-002"
        )
        let loaded = try await store.load(projectID: saved.projectID)
        let head = try XCTUnwrap(loaded.revisions.last)
        let projectDirectory = root.appendingPathComponent(saved.projectID, isDirectory: true)
        let before = try byteSnapshot(at: projectDirectory)
        let expectedError = RoomProjectStoreError.readOnlyArchitecturalProjection(revisionID: "revision-002")

        // Persisting the unchanged derived view is a projection write, not a nonsemantic edit.
        var derivedPayload = head.payload
        derivedPayload.semanticSnapshot = head.compatibilitySemanticSnapshot
        // Removing or relabeling any raw semantic element is equally forbidden.
        var removedObject = head.payload
        removedObject.semanticSnapshot.objectElements = []
        var relabeled = head.payload
        relabeled.semanticSnapshot.structuralElements[0].label = "Relabeled"

        for (name, payload) in [
            ("derived projection", derivedPayload),
            ("removed object", removedObject),
            ("relabeled structure", relabeled),
        ] {
            do {
                _ = try await store.commitEditRevision(
                    projectID: saved.projectID,
                    expectedHeadRevisionID: "revision-002",
                    payload: payload,
                    newRevisionID: "revision-003"
                )
                XCTFail("Expected the \(name) edit to fail as a read-only projection.")
            } catch let error as RoomProjectStoreError {
                XCTAssertEqual(error, expectedError, name)
            }
            XCTAssertEqual(try byteSnapshot(at: projectDirectory), before, name)
            XCTAssertEqual(try stagingEntries(in: projectDirectory), [], name)
        }

        do {
            _ = try await store.appendEditRevision(
                projectID: saved.projectID,
                payload: derivedPayload,
                newRevisionID: "revision-003"
            )
            XCTFail("Expected the append-edit path to reject the derived projection.")
        } catch let error as RoomProjectStoreError {
            XCTAssertEqual(error, expectedError)
        }

        do {
            _ = try await store.appendRevision(
                projectID: saved.projectID,
                revisionID: "revision-003",
                parentRevisionID: "revision-002",
                reason: .edit,
                payload: derivedPayload,
                restoredFromRevisionID: nil
            )
            XCTFail("Expected the generic append to reject the derived projection.")
        } catch let error as RoomProjectStoreError {
            XCTAssertEqual(error, expectedError)
        }

        // A revert supplies its own raw payload. Changing it still changes the restored semantics.
        do {
            _ = try await store.appendRevision(
                projectID: saved.projectID,
                revisionID: "revision-003",
                parentRevisionID: "revision-002",
                reason: .revert,
                payload: removedObject,
                restoredFromRevisionID: "revision-002"
            )
            XCTFail("Expected a revert with changed semantics to be rejected.")
        } catch let error as RoomProjectStoreError {
            XCTAssertEqual(error, expectedError)
        }

        XCTAssertEqual(try byteSnapshot(at: projectDirectory), before, "Rejected writes must leave every byte unchanged.")
        XCTAssertFalse(pathExists(revisionURL(root, saved.projectID, "revision-003")))
        let reloaded = try await store.load(projectID: saved.projectID)
        XCTAssertEqual(reloaded.manifest.headRevisionID, "revision-002")
        XCTAssertEqual(reloaded.manifest.revisionIDs, ["revision-001", "revision-002"])
    }

    func testFixtureRescanCannotChangeSemanticsOfSceneBearingHeadAndStagesNothing() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root, revisionIDs: ["revision-001", "revision-002", "revision-003"])
        let saved = try await saveLegacyProject(store)
        _ = try await store.commitArchitecturalSceneRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-001",
            scene: try RoomArchitecturalSceneFixtures.pharmacyBay(),
            newRevisionID: "revision-002"
        )
        let loaded = try await store.load(projectID: saved.projectID)
        let head = try XCTUnwrap(loaded.revisions.last)
        let projectDirectory = root.appendingPathComponent(saved.projectID, isDirectory: true)
        let before = try byteSnapshot(at: projectDirectory)
        let proposal = try rescanProposal(base: head.payload, baseRevisionID: "revision-002")

        do {
            _ = try await store.acceptFixtureRescan(
                projectID: saved.projectID,
                expectedHeadRevisionID: "revision-002",
                proposal: proposal,
                newRevisionID: "revision-003"
            )
            XCTFail("A rescan may not replace the semantics of a scene-bearing head.")
        } catch let error as RoomProjectStoreError {
            XCTAssertEqual(error, .readOnlyArchitecturalProjection(revisionID: "revision-002"))
        }
        XCTAssertEqual(try byteSnapshot(at: projectDirectory), before, "A rejected rescan must leave every byte unchanged.")
        XCTAssertEqual(try stagingEntries(in: projectDirectory), [])
        XCTAssertFalse(pathExists(revisionURL(root, saved.projectID, "revision-003")))
    }

    func testFixtureRescanOnSceneFreeHeadKeepsUnrestrictedLegacySemantics() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root, revisionIDs: ["revision-001", "revision-002"])
        let saved = try await saveLegacyProject(store)
        let loaded = try await store.load(projectID: saved.projectID)
        let base = try XCTUnwrap(loaded.revisions.last)
        let proposal = try rescanProposal(base: base.payload, baseRevisionID: "revision-001")

        _ = try await store.acceptFixtureRescan(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-001",
            proposal: proposal,
            newRevisionID: "revision-002"
        )
        let reloaded = try await store.load(projectID: saved.projectID)
        XCTAssertNil(reloaded.revisions[1].architecturalScene)
        XCTAssertEqual(reloaded.revisions[1].payload.semanticSnapshot.objectElements.map(\.id), ["object-001"])
        XCTAssertEqual(reloaded.revisions[1].payload.semanticSnapshot.objectElements.first?.dimensionsMeters.width, 1.5)
    }

    func testNonsemanticEditAndArchitecturalCommitRemainSupportedOnSceneBearingHead() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root, revisionIDs: ["revision-001", "revision-002", "revision-003", "revision-004"])
        let saved = try await saveLegacyProject(store)
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        _ = try await store.commitArchitecturalSceneRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-001",
            scene: scene,
            newRevisionID: "revision-002"
        )
        let loaded = try await store.load(projectID: saved.projectID)
        let head = try XCTUnwrap(loaded.revisions.last)
        let parentBytes = try byteSnapshot(at: revisionURL(root, saved.projectID, "revision-002"))

        var annotated = head.payload
        annotated.annotations = [
            RoomAnnotation(id: "annotation-001", createdAt: date, text: "Confirm counter height.")
        ]
        _ = try await store.commitEditRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-002",
            payload: annotated,
            newRevisionID: "revision-003"
        )
        var expectedSemantics = head.payload.semanticSnapshot
        expectedSemantics.revisionID = "revision-003"
        let afterEdit = try await store.load(projectID: saved.projectID)
        XCTAssertEqual(afterEdit.revisions[2].payload.annotations, annotated.annotations)
        XCTAssertEqual(afterEdit.revisions[2].payload.semanticSnapshot, expectedSemantics)
        XCTAssertEqual(afterEdit.revisions[2].architecturalScene, scene)
        XCTAssertEqual(try byteSnapshot(at: revisionURL(root, saved.projectID, "revision-002")), parentBytes)

        // An expected-head architectural commit replaces only the scene and keeps raw semantics.
        let revisedScene = try RoomArchitecturalSceneFixtures.makeScene(
            planning: RoomArchitecturalSceneFixtures.planning(note: "Second pass.")
        )
        _ = try await store.commitArchitecturalSceneRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-003",
            scene: revisedScene,
            newRevisionID: "revision-004"
        )
        let afterScene = try await store.load(projectID: saved.projectID)
        var expectedRawAfterScene = afterEdit.revisions[2].payload.semanticSnapshot
        expectedRawAfterScene.revisionID = "revision-004"
        XCTAssertEqual(afterScene.revisions[3].architecturalScene, revisedScene)
        XCTAssertEqual(afterScene.revisions[3].payload.semanticSnapshot, expectedRawAfterScene)
        XCTAssertTrue(afterScene.revisions[3].compatibilitySemanticSnapshot.structuralElements.isEmpty)
    }

    func testSceneFreeHeadKeepsUnrestrictedSemanticEditsAndStaysSceneFree() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root, revisionIDs: ["revision-001", "revision-002"])
        let saved = try await saveLegacyProject(store)
        let loaded = try await store.load(projectID: saved.projectID)
        let legacy = try XCTUnwrap(loaded.revisions.last)

        var edited = legacy.payload
        edited.semanticSnapshot.objectElements = []
        edited.semanticSnapshot.structuralElements.append(
            RoomSemanticElement(
                id: "legacy-added-wall",
                kind: "wall",
                label: "Added legacy wall",
                dimensionsMeters: RoomDimensions(width: 2, height: 2.4, depth: 0.15),
                mobility: .structural
            )
        )
        _ = try await store.commitEditRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-001",
            payload: edited,
            newRevisionID: "revision-002"
        )
        let reloaded = try await store.load(projectID: saved.projectID)
        XCTAssertNil(reloaded.revisions[1].architecturalScene)
        XCTAssertFalse(pathExists(sceneURL(root, saved.projectID, "revision-002")))
        XCTAssertEqual(reloaded.revisions[1].compatibilitySemanticSnapshot, reloaded.revisions[1].payload.semanticSnapshot)
        XCTAssertEqual(reloaded.revisions[1].payload.semanticSnapshot.objectElements, [])
    }

    func testProjectionGeometryPassesTheStoreSemanticRulesWithoutIdentifierRewriting() async throws {
        // The projected `arch-` SHA-256 identifiers already satisfy the legacy semantic grammar
        // (`[A-Za-z0-9_-]`), so the projection persists directly through the unmodified store.
        // No dot-to-dash rewrite is involved. The raw dotted architectural identifier stays a
        // rejected control, which proves the grammar was not relaxed.
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root, revisionIDs: ["revision-001", "revision-002", "revision-003"])
        let saved = try await saveLegacyProject(store)
        let projected = RoomArchitecturalSemanticProjection.structuralSnapshot(
            scene: try RoomArchitecturalSceneFixtures.pharmacyBay(),
            projectID: saved.projectID,
            revisionID: "revision-002",
            captureEvidence: nil
        )
        XCTAssertTrue(projected.structuralElements.allSatisfy { RoomPathValidation.isSafeStableIdentifier($0.id) })

        var rawDotted = projected
        rawDotted.structuralElements[0].id = "wall.east"
        do {
            _ = try await store.appendRevision(
                projectID: saved.projectID,
                revisionID: "revision-002",
                parentRevisionID: "revision-001",
                reason: .edit,
                payload: RoomRevisionPayload(
                    semanticSnapshot: rawDotted,
                    annotations: [],
                    measurements: [],
                    photos: []
                ),
                restoredFromRevisionID: nil
            )
            XCTFail("A raw dotted architectural identifier must not persist through the legacy semantic grammar.")
        } catch let error as RoomProjectStoreError {
            XCTAssertEqual(error, .invalidIdentifier("wall.east"))
        }

        _ = try await store.appendRevision(
            projectID: saved.projectID,
            revisionID: "revision-002",
            parentRevisionID: "revision-001",
            reason: .edit,
            payload: RoomRevisionPayload(
                semanticSnapshot: projected,
                annotations: [],
                measurements: [],
                photos: []
            ),
            restoredFromRevisionID: nil
        )
        let reloaded = try await store.load(projectID: saved.projectID)
        XCTAssertEqual(reloaded.revisions[1].payload.semanticSnapshot, projected)
    }

    // MARK: VAL-CORE-016 derived view leaves persisted bytes alone

    func testSceneChildStoresRawSemanticsAndReadingTheViewWritesNothing() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root, revisionIDs: ["revision-001", "revision-002"])
        let saved = try await saveLegacyProject(store)
        let parentLoaded = try await store.load(projectID: saved.projectID)
        let parent = try XCTUnwrap(parentLoaded.revisions.last)
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        _ = try await store.commitArchitecturalSceneRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-001",
            scene: scene,
            newRevisionID: "revision-002"
        )
        let projectDirectory = root.appendingPathComponent(saved.projectID, isDirectory: true)
        let loaded = try await store.load(projectID: saved.projectID)
        let child = try XCTUnwrap(loaded.revisions.last)
        let before = try byteSnapshot(at: projectDirectory)

        let view = child.compatibilitySemanticSnapshot
        XCTAssertEqual(view, RoomArchitecturalSemanticProjection.structuralSnapshot(
            scene: scene,
            projectID: saved.projectID,
            revisionID: "revision-002",
            captureEvidence: nil
        ))
        XCTAssertEqual(try byteSnapshot(at: projectDirectory), before, "Reading the view must not write.")

        let storedSemantics = try JSONDecoder().decode(
            RoomSemanticSnapshot.self,
            from: Data(contentsOf: revisionURL(root, saved.projectID, "revision-002").appendingPathComponent("semantic-model.json"))
        )
        var expectedRaw = parent.payload.semanticSnapshot
        expectedRaw.revisionID = "revision-002"
        XCTAssertEqual(storedSemantics, expectedRaw, "semantic-model.json keeps the raw inherited snapshot.")
        XCTAssertNotEqual(storedSemantics, view, "The derived view is never written as semantic-model.json.")
    }

    // MARK: VAL-CORE-012 concurrent readers during staged promotion

    func testConcurrentReaderDuringStagedPromotionObservesOnlyCompleteChild() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let setup = makeStore(root: root, revisionIDs: ["revision-001"])
        let saved = try await saveLegacyProject(setup)
        let projectDirectory = root.appendingPathComponent(saved.projectID, isDirectory: true)
        let parentManifestBytes = try Data(contentsOf: projectDirectory.appendingPathComponent("manifest.json"))
        let parentBytes = try byteSnapshot(at: revisionURL(root, saved.projectID, "revision-001"))
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()

        let pause = PausingRoomProjectStoreFaultInjector(pausingAt: .afterRevisionPromotionBeforeManifest)
        defer { pause.resume.signal() }
        let writer = makeStore(root: root, revisionIDs: [], faultInjector: pause)
        let commit = Task.detached {
            try await writer.commitArchitecturalSceneRevision(
                projectID: saved.projectID,
                expectedHeadRevisionID: "revision-001",
                scene: scene,
                newRevisionID: "revision-002"
            )
        }
        let paused = await waitForSignal(pause.reached)
        XCTAssertTrue(paused, "The commit must reach the staged-promotion pause.")

        // The child is promoted on disk, but the manifest still names the parent.
        XCTAssertTrue(pathExists(revisionURL(root, saved.projectID, "revision-002")))
        XCTAssertEqual(
            try Data(contentsOf: projectDirectory.appendingPathComponent("manifest.json")),
            parentManifestBytes,
            "Before the manifest update, the head must still name the parent."
        )

        let readerBox = ResultBox<RoomProjectPackage>()
        let readerDone = DispatchSemaphore(value: 0)
        let reader = Task.detached {
            do {
                readerBox.store(.success(try await setup.load(projectID: saved.projectID)))
            } catch {
                readerBox.store(.failure(error))
            }
            readerDone.signal()
        }
        let readerFinishedDuringPause = await waitForSignal(readerDone, timeout: 0.5)
        XCTAssertFalse(readerFinishedDuringPause, "A reader must wait for the locked commit instead of seeing a mixed state.")

        pause.resume.signal()
        let readerFinished = await waitForSignal(readerDone)
        XCTAssertTrue(readerFinished, "The reader must finish once the commit releases the lock.")
        await reader.value
        let committed = try await commit.value
        XCTAssertEqual(committed.revisionID, "revision-002")

        let observed = try XCTUnwrap(readerBox.value).get()
        XCTAssertEqual(observed.manifest.headRevisionID, "revision-002")
        XCTAssertEqual(observed.manifest.revisionIDs, ["revision-001", "revision-002"])
        XCTAssertEqual(observed.revisions[1].manifest.parentRevisionID, "revision-001")
        XCTAssertEqual(observed.revisions[1].architecturalScene, scene)
        XCTAssertEqual(
            try Data(contentsOf: sceneURL(root, saved.projectID, "revision-002")),
            try RoomArchitecturalSceneCodec.encode(scene)
        )
        XCTAssertEqual(
            observed.revisions[1].compatibilitySemanticSnapshot,
            RoomArchitecturalSemanticProjection.structuralSnapshot(
                scene: scene,
                projectID: saved.projectID,
                revisionID: "revision-002",
                captureEvidence: nil
            )
        )
        XCTAssertEqual(
            try byteSnapshot(at: revisionURL(root, saved.projectID, "revision-001")),
            parentBytes,
            "The parent revision stays byte-identical."
        )
        XCTAssertEqual(try stagingEntries(in: projectDirectory), [])
    }

    // MARK: VAL-CORE-021 lighting is one expected-head revision per preset edit

    func testLightingPresetIsOneExpectedHeadRevisionAndSurvivesReload() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root, revisionIDs: ["revision-001", "revision-002", "revision-003", "revision-004"])
        let saved = try await saveLegacyProject(store)
        let station = try RoomArchitecturalSceneFixtures.bayPlaced(.rxWorkstation, name: "fixture.rx.workstation")
        _ = try await store.commitArchitecturalSceneRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-001",
            scene: try RoomArchitecturalSceneFixtures.pharmacyBay(fixtures: [station]),
            newRevisionID: "revision-002"
        )
        let projectDirectory = root.appendingPathComponent(saved.projectID, isDirectory: true)
        let loadedBase = try await store.load(projectID: saved.projectID)
        let headScene = try XCTUnwrap(loadedBase.revisions[1].architecturalScene)
        let parentBytes = try byteSnapshot(at: revisionURL(root, saved.projectID, "revision-002"))

        let lit = try RoomLightingAutoLayout.applyingPreset(.rxClinical, to: headScene)
        let child = try await store.commitArchitecturalSceneRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-002",
            scene: lit,
            newRevisionID: "revision-003"
        )
        XCTAssertEqual(child.parentRevisionID, "revision-002")
        XCTAssertEqual(child.reason, .edit)
        XCTAssertEqual(try byteSnapshot(at: revisionURL(root, saved.projectID, "revision-002")), parentBytes)

        let reloaded = try await store.load(projectID: saved.projectID)
        XCTAssertEqual(reloaded.manifest.headRevisionID, "revision-003")
        XCTAssertEqual(reloaded.revisions.count, loadedBase.revisions.count + 1, "One preset edit adds exactly one revision.")
        XCTAssertEqual(reloaded.revisions[2].architecturalScene, lit)
        let rig = try XCTUnwrap(reloaded.revisions[2].architecturalScene?.lightingRig)
        XCTAssertFalse(rig.troffers.isEmpty)
        XCTAssertTrue(rig.troffers.allSatisfy {
            $0.colorTemperatureKelvin == RoomLightingPreset.rxClinical.colorTemperatureKelvin
                && $0.targetLux == RoomLightingPreset.rxClinical.targetLux
        })
        XCTAssertEqual(rig.daylight, RoomLightingRules.defaultDaylight)
        XCTAssertNil(reloaded.revisions[2].manifest.captureEvidence)

        // A second preset edit that still names the parent is stale. It must create nothing.
        let retail = try RoomLightingAutoLayout.applyingPreset(.retailSales, to: headScene)
        let beforeStale = try byteSnapshot(at: projectDirectory)
        do {
            _ = try await store.commitArchitecturalSceneRevision(
                projectID: saved.projectID,
                expectedHeadRevisionID: "revision-002",
                scene: retail,
                newRevisionID: "revision-004"
            )
            XCTFail("Expected a stale preset edit to be rejected.")
        } catch let error as RoomProjectStoreError {
            XCTAssertEqual(
                error,
                .parentDoesNotMatchHead(projectID: saved.projectID, expected: "revision-003", actual: "revision-002")
            )
        }
        XCTAssertEqual(try byteSnapshot(at: projectDirectory), beforeStale)
        XCTAssertFalse(pathExists(revisionURL(root, saved.projectID, "revision-004")))
    }

    func testMalformedLightingAndDaylightFailClosedOnLoadWithoutByteChange() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root, revisionIDs: ["revision-001", "revision-002"])
        let saved = try await saveLegacyProject(store)
        let station = try RoomArchitecturalSceneFixtures.bayPlaced(.rxWorkstation, name: "fixture.rx.workstation")
        let lit = try RoomLightingAutoLayout.applyingPreset(
            .rxClinical,
            to: RoomArchitecturalSceneFixtures.pharmacyBay(fixtures: [station])
        )
        _ = try await store.commitArchitecturalSceneRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-001",
            scene: lit,
            newRevisionID: "revision-002"
        )

        let sceneLocation = sceneURL(root, saved.projectID, "revision-002")
        let original = try Data(contentsOf: sceneLocation)
        let text = String(decoding: original, as: UTF8.self)
        let corruptions: [(label: String, text: String)] = [
            (
                "sun elevation above the zenith",
                text.replacingOccurrences(of: "\"sunElevationDegrees\":60", with: "\"sunElevationDegrees\":95")
            ),
            (
                "unknown HDRI",
                text.replacingOccurrences(of: "\"hdri\":\"midday-clear\"", with: "\"hdri\":\"noon-studio\"")
            ),
            (
                "zero minimum target lux",
                text.replacingOccurrences(of: "\"minimumLux\":500", with: "\"minimumLux\":0")
            ),
        ]
        let projectDirectory = root.appendingPathComponent(saved.projectID, isDirectory: true)
        for corruption in corruptions {
            let corrupted = Data(corruption.text.utf8)
            XCTAssertNotEqual(corrupted, original, "\(corruption.label) must change the stored scene bytes.")
            try corrupted.write(to: sceneLocation)
            let before = try byteSnapshot(at: projectDirectory)

            do {
                _ = try await store.load(projectID: saved.projectID)
                XCTFail("Expected the \(corruption.label) scene to fail closed on load.")
            } catch let error as RoomProjectStoreError {
                guard case .invalidArchitecturalScene = error else {
                    return XCTFail("Unexpected \(corruption.label) load error: \(error)")
                }
            }
            XCTAssertEqual(try byteSnapshot(at: projectDirectory), before, corruption.label)
            try original.write(to: sceneLocation)
        }
        let restored = try await store.load(projectID: saved.projectID)
        XCTAssertEqual(restored.revisions[1].architecturalScene, lit)
    }

    // MARK: VAL-CORE-022 saved cameras are explicit revisions and navigation is transient

    func testSavedCamerasAndSightlineSurviveReloadAsOneExplicitRevision() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = makeStore(root: root, revisionIDs: ["revision-001", "revision-002", "revision-003"])
        let saved = try await saveLegacyProject(store)
        let station = try RoomArchitecturalSceneFixtures.bayPlaced(.rxWorkstation, name: "fixture.rx.workstation")
        _ = try await store.commitArchitecturalSceneRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-001",
            scene: try RoomArchitecturalSceneFixtures.pharmacyBay(fixtures: [station]),
            newRevisionID: "revision-002"
        )
        let loadedBase = try await store.load(projectID: saved.projectID)
        let headScene = try XCTUnwrap(loadedBase.revisions[1].architecturalScene)
        guard case let .ready(sightline) = RoomPharmacistSightline.derive(from: headScene) else {
            return XCTFail("The bay with one primary station must derive a ready sightline.")
        }

        let eyeLevelPose = RoomArchitecturalCameraPose(
            position: RoomArchitecturalCameraPoint(x: 1, y: 1.62, z: 1),
            target: RoomArchitecturalCameraPoint(x: 3, y: 1.62, z: 1)
        )
        // Saved cameras are stored in identifier order, as the scene requires.
        let cameras = try [
            RoomArchitecturalCamera(
                id: RoomArchitecturalSceneFixtures.identifier("cam.detail-35"),
                displayName: "Detail 35 mm",
                focalLength: .millimeters35,
                composition: .free,
                verticalCorrection: RoomCameraVerticalCorrection.none,
                pose: eyeLevelPose
            ),
            RoomArchitecturalCamera(
                id: RoomArchitecturalSceneFixtures.identifier("cam.natural-28"),
                displayName: "Natural 28 mm",
                focalLength: .millimeters28,
                composition: .eyeLevel,
                pose: eyeLevelPose
            ),
            sightline.savedCamera(
                id: RoomArchitecturalSceneFixtures.identifier("cam.sightline"),
                displayName: "Pharmacist sightline"
            ),
            RoomArchitecturalCamera(
                id: RoomArchitecturalSceneFixtures.identifier("cam.wide-24"),
                displayName: "Wide 24 mm",
                focalLength: .millimeters24,
                composition: .render,
                verticalLensShift: 0.25,
                pose: eyeLevelPose
            ),
        ]
        let withCameras = try headScene.replacingSavedCameras(cameras)
        let child = try await store.commitArchitecturalSceneRevision(
            projectID: saved.projectID,
            expectedHeadRevisionID: "revision-002",
            scene: withCameras,
            newRevisionID: "revision-003"
        )
        XCTAssertEqual(child.parentRevisionID, "revision-002")
        XCTAssertEqual(child.reason, .edit)

        let reloaded = try await store.load(projectID: saved.projectID)
        XCTAssertEqual(reloaded.manifest.headRevisionID, "revision-003")
        let reloadedScene = try XCTUnwrap(reloaded.revisions[2].architecturalScene)
        XCTAssertEqual(reloadedScene.savedCameras, cameras, "Every lens and correction field survives persistence.")
        let restoredSightline = try XCTUnwrap(reloadedScene.savedCameras.first { $0.id.rawValue == "cam.sightline" })
        XCTAssertEqual(restoredSightline.pose.position.y, 1.62)
        XCTAssertEqual(restoredSightline.pose, sightline.pose)
        XCTAssertEqual(RoomPharmacistSightline.derive(from: reloadedScene), .ready(sightline))

        // Navigation changes only a transient pose. The store head and its bytes stay put.
        let headBytes = try byteSnapshot(at: revisionURL(root, saved.projectID, "revision-003"))
        var navigation = RoomCameraNavigationState(pose: restoredSightline.pose)
        navigation = try navigation.translated(deltaX: 0.5, deltaZ: 0)
        navigation = try navigation.turned(byRadians: .pi / 8)
        XCTAssertNotEqual(navigation.pose, restoredSightline.pose)
        let afterNavigation = try await store.load(projectID: saved.projectID)
        XCTAssertEqual(afterNavigation.manifest.headRevisionID, "revision-003")
        XCTAssertEqual(afterNavigation.revisions.count, reloaded.revisions.count)
        XCTAssertEqual(afterNavigation.revisions[2].architecturalScene, reloadedScene)
        XCTAssertEqual(try byteSnapshot(at: revisionURL(root, saved.projectID, "revision-003")), headBytes)
    }

    /// A deterministic fixture rescan that replaces the legacy floor and desk, widening the desk.
    private func rescanProposal(
        base: RoomRevisionPayload,
        baseRevisionID: String
    ) throws -> RoomFixtureRescanProposal {
        let candidate = RoomSemanticSnapshot(
            projectID: "project-001",
            revisionID: "candidate-revision-v1",
            units: "meters",
            accuracyDisclaimer: "Simulated candidate values remain estimates and are not survey-grade measurements.",
            structuralElements: [
                RoomSemanticElement(
                    id: "candidate-floor-001",
                    kind: "floor",
                    label: "Floor",
                    dimensionsMeters: RoomDimensions(width: 5, height: 0, depth: 4),
                    transform: identityTransform(),
                    provenance: RoomElementProvenance(
                        framework: "deterministic-fixture",
                        sourceIdentifier: "candidate-surface-floor-001",
                        classificationConfidence: .unknown
                    ),
                    mobility: .structural,
                    origin: .deterministicFixture
                ),
            ],
            objectElements: [
                RoomSemanticElement(
                    id: "candidate-desk-001",
                    kind: "desk",
                    label: "Desk",
                    dimensionsMeters: RoomDimensions(width: 1.5, height: 1, depth: 1),
                    transform: identityTransform(),
                    provenance: RoomElementProvenance(
                        framework: "deterministic-fixture",
                        sourceIdentifier: "candidate-object-desk-001",
                        classificationConfidence: .unknown
                    ),
                    mobility: .fixed,
                    origin: .deterministicFixture
                ),
            ]
        )
        return try RoomRescanEngine.makeFixtureProposal(
            basePayload: base,
            expectedHeadRevisionID: baseRevisionID,
            registrationProof: RoomDeterministicRescanRegistrationProof(
                fixtureID: RoomDeterministicRescanRegistrationProof.fixtureV1ID,
                projectID: "project-001",
                baseRevisionID: baseRevisionID,
                coordinateFrameID: RoomDeterministicRescanRegistrationProof.fixtureV1FrameID,
                proofToken: RoomDeterministicRescanRegistrationProof.fixtureV1ProofToken
            ),
            candidateSnapshot: candidate,
            matches: [
                RoomRescanElementMatch(
                    baseElementID: "floor-001",
                    candidateElementID: "candidate-floor-001",
                    baseLayer: .structural,
                    candidateLayer: .structural,
                    baseKind: "floor",
                    candidateKind: "floor"
                ),
                RoomRescanElementMatch(
                    baseElementID: "object-001",
                    candidateElementID: "candidate-desk-001",
                    baseLayer: .object,
                    candidateLayer: .object,
                    baseKind: "desk",
                    candidateKind: "desk"
                ),
            ]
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

    private func saveLegacyProject(_ store: LocalRoomProjectStore) async throws -> RoomProjectSummary {
        let result = try await store.saveDraft(makeLegacyDraft(), decision: .save)
        return try XCTUnwrap(result)
    }

    private func makeLegacyDraft() -> RoomDraft {
        RoomDraft(
            metadata: RoomMetadata(
                projectID: "draft-project",
                customName: "Architectural scene room",
                captureDate: date,
                lastRevisedDate: date,
                manualLocation: "Fixture Lab",
                optionalGPS: nil,
                notes: "",
                tags: ["scene"],
                thumbnailRelativePath: nil,
                archived: false
            ),
            revision: RoomRevisionPayload(
                semanticSnapshot: RoomSemanticSnapshot(
                    projectID: "draft-project",
                    revisionID: "draft-revision",
                    units: "meters",
                    accuracyDisclaimer: "Measurements are estimates, not survey-grade evidence.",
                    structuralElements: [
                        RoomSemanticElement(
                            id: "floor-001",
                            kind: "floor",
                            label: "Floor",
                            dimensionsMeters: RoomDimensions(width: 5, height: 0, depth: 4),
                            transform: identityTransform(),
                            mobility: .structural
                        ),
                    ],
                    objectElements: [
                        RoomSemanticElement(
                            id: "object-001",
                            kind: "desk",
                            label: "Desk",
                            dimensionsMeters: RoomDimensions(width: 1, height: 1, depth: 1),
                            transform: identityTransform(),
                            mobility: .fixed
                        ),
                    ]
                ),
                annotations: [],
                measurements: [],
                photos: []
            )
        )
    }

    private func makeRoomPlanDraft() -> RoomDraft {
        var draft = makeLegacyDraft()
        draft.revision.semanticSnapshot.structuralElements[0].origin = .roomPlan
        draft.revision.semanticSnapshot.structuralElements[0].provenance = RoomElementProvenance(
            framework: "RoomPlan",
            sourceIdentifier: "source-001",
            classificationConfidence: .medium,
            captureAttemptID: "attempt-001",
            coordinateSpaceEpochID: "epoch-001"
        )
        draft.revision.semanticSnapshot.objectElements[0].origin = .roomPlan
        draft.revision.semanticSnapshot.objectElements[0].provenance = RoomElementProvenance(
            framework: "RoomPlan",
            sourceIdentifier: "source-002",
            classificationConfidence: .medium,
            captureAttemptID: "attempt-001",
            coordinateSpaceEpochID: "epoch-001"
        )
        return draft
    }

    private func makeRoomPlanEvidence(raw: Data, processed: Data, native: Data) -> RoomRevisionEvidencePlan {
        let unavailable = [RoomEvidenceArtifactKind.rawMesh, .worldMap, .provenance].map { kind in
            RoomEvidenceArtifact(
                kind: kind,
                status: .notRequested,
                relativePath: nil,
                byteCount: nil,
                mediaType: nil,
                omissionReason: "Not requested.",
                sha256Hex: nil
            )
        }
        let present = [
            RoomEvidenceArtifact(
                kind: .capturedRoomDataJSON,
                status: .present,
                relativePath: try! RoomRelativePath("evidence/roomplan/captured-room-data.json"),
                byteCount: raw.count,
                mediaType: "application/json",
                omissionReason: nil,
                sha256Hex: RoomSHA256.hexDigest(of: raw)
            ),
            RoomEvidenceArtifact(
                kind: .capturedRoomJSON,
                status: .present,
                relativePath: try! RoomRelativePath("evidence/roomplan/captured-room.json"),
                byteCount: processed.count,
                mediaType: "application/json",
                omissionReason: nil,
                sha256Hex: RoomSHA256.hexDigest(of: processed)
            ),
            RoomEvidenceArtifact(
                kind: .nativeUSDZ,
                status: .present,
                relativePath: try! RoomRelativePath("evidence/native/RoomScan.usdz"),
                byteCount: native.count,
                mediaType: "model/vnd.usdz+zip",
                omissionReason: nil,
                sha256Hex: RoomSHA256.hexDigest(of: native)
            ),
        ]
        return RoomRevisionEvidencePlan(
            source: .roomPlan,
            artifacts: unavailable + present,
            captureAttemptID: "attempt-001",
            coordinateSpaceEpochID: "epoch-001"
        )
    }

    private func identityTransform() -> RoomTransform4x4 {
        RoomTransform4x4(columnMajorValues: [
            1, 0, 0, 0,
            0, 1, 0, 0,
            0, 0, 1, 0,
            0, 0, 0, 1,
        ])
    }

    private func temporaryRoot() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(
            "RoomScanCoreArchitecturalSceneTests-\(UUID().uuidString)",
            isDirectory: true
        )
    }

    private func revisionURL(_ root: URL, _ projectID: String, _ revisionID: String) -> URL {
        root
            .appendingPathComponent(projectID, isDirectory: true)
            .appendingPathComponent("revisions", isDirectory: true)
            .appendingPathComponent(revisionID, isDirectory: true)
    }

    private func sceneURL(_ root: URL, _ projectID: String, _ revisionID: String) -> URL {
        revisionURL(root, projectID, revisionID).appendingPathComponent(sceneFileName)
    }

    private func pathExists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    private func stagingEntries(in projectDirectory: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: projectDirectory.path)
            .filter { $0.hasPrefix(".staging-") }
            .sorted()
    }

    private func byteSnapshot(at directory: URL) throws -> [String: Data] {
        let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: []
        )
        var bytes: [String: Data] = [:]
        while let fileURL = enumerator?.nextObject() as? URL {
            let values = try fileURL.resourceValues(forKeys: [.isRegularFileKey])
            guard values.isRegularFile == true else { continue }
            let relative = fileURL.path.replacingOccurrences(of: directory.path + "/", with: "")
            bytes[relative] = try Data(contentsOf: fileURL)
        }
        return bytes
    }

    /// Waits off the cooperative pool so a blocked commit cannot starve the test runtime.
    private func waitForSignal(_ semaphore: DispatchSemaphore, timeout: TimeInterval = 10) async -> Bool {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(returning: semaphore.wait(timeout: .now() + timeout) == .success)
            }
        }
    }
}

/// Holds one commit at a named fault point until the test releases it. Test-only instrumentation.
private final class PausingRoomProjectStoreFaultInjector: RoomProjectStoreFaultInjecting, @unchecked Sendable {
    let pausingPoint: RoomProjectStoreFaultPoint
    /// Signaled once the commit reaches the pause, before it blocks.
    let reached = DispatchSemaphore(value: 0)
    /// Signaled by the test to let the commit continue.
    let resume = DispatchSemaphore(value: 0)

    init(pausingAt point: RoomProjectStoreFaultPoint) {
        pausingPoint = point
    }

    func throwIfNeeded(at point: RoomProjectStoreFaultPoint) throws {
        guard point == pausingPoint else {
            return
        }
        reached.signal()
        resume.wait()
    }
}

/// Carries a reader's result across threads without sharing unsynchronized state.
private final class ResultBox<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Result<Value, Error>?

    func store(_ result: Result<Value, Error>) {
        lock.lock()
        stored = result
        lock.unlock()
    }

    var value: Result<Value, Error>? {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }
}
