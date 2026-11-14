import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-016 head-ZIP evidence. Projection access and rejected projection writes must leave
/// the legacy head export byte-identical. The scene child's export is a different archive from
/// its parent, so the two are never compared as equal.
///
/// Head exports only materialize the current head, and rejected projection writes only occur on a
/// scene-bearing child. The legacy head therefore lives in its own project inside the same store,
/// and the scene chain lives in a second project. Each export uses a fresh workspace and archive.
final class RoomArchitecturalProjectionZIPEvidenceTests: XCTestCase {
    private let date = Date(timeIntervalSince1970: 1_704_067_200)
    private let legacyProjectID = "project-legacy-001"
    private let sceneProjectID = "project-scene-001"
    private let legacyRevisionID = "revision-legacy-001"
    private let sceneParentRevisionID = "revision-scene-001"
    private let sceneChildRevisionID = "revision-scene-002"
    private let rejectedRevisionID = "revision-scene-003"
    private let nativeEntryPath = "native/RoomScan.usdz"

    func testLegacyHeadZIPIsByteIdenticalAroundProjectionAccessAndRejectedProjectionWrites() async throws {
        let fixture = try await makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.base) }
        let store = fixture.store

        // Legacy head export before any projection work. Its digests are the reference.
        let legacyBefore = try await exportHead(
            store,
            projectID: legacyProjectID,
            headRevisionID: legacyRevisionID,
            base: fixture.base,
            label: "legacy-before"
        )
        XCTAssertEqual(legacyBefore.nativeSHA256, RoomSHA256.hexDigest(of: fixture.nativeBytes))

        // Scene parent export, captured while the scene project's head is still the legacy parent.
        let sceneParent = try await exportHead(
            store,
            projectID: sceneProjectID,
            headRevisionID: sceneParentRevisionID,
            base: fixture.base,
            label: "scene-parent"
        )

        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        _ = try await store.commitArchitecturalSceneRevision(
            projectID: sceneProjectID,
            expectedHeadRevisionID: sceneParentRevisionID,
            scene: scene,
            newRevisionID: sceneChildRevisionID
        )

        let legacyRoot = fixture.root.appendingPathComponent(legacyProjectID, isDirectory: true)
        let sceneRoot = fixture.root.appendingPathComponent(sceneProjectID, isDirectory: true)
        let storeBefore = try byteSnapshot(at: fixture.root)

        // Projection access on both heads. Reads must not write.
        let legacyLoaded = try await store.load(projectID: legacyProjectID)
        let legacyHead = try XCTUnwrap(legacyLoaded.revisions.last)
        XCTAssertEqual(legacyHead.compatibilitySemanticSnapshot, legacyHead.payload.semanticSnapshot)

        let sceneLoaded = try await store.load(projectID: sceneProjectID)
        let sceneChild = try XCTUnwrap(sceneLoaded.revisions.last)
        let view = sceneChild.compatibilitySemanticSnapshot
        XCTAssertEqual(
            view,
            RoomArchitecturalSemanticProjection.structuralSnapshot(
                scene: scene,
                projectID: sceneProjectID,
                revisionID: sceneChildRevisionID,
                captureEvidence: sceneChild.manifest.captureEvidence
            ),
            "The head view must regenerate from the authoritative scene."
        )
        XCTAssertEqual(sceneChild.compatibilitySemanticSnapshot, view, "Repeated access is deterministic.")
        XCTAssertEqual(
            try byteSnapshot(at: fixture.root),
            storeBefore,
            "Reading the projection must not write to any project."
        )

        // Rejected projection-write attempts through every write path that could persist the view.
        let expectedError = RoomProjectStoreError.readOnlyArchitecturalProjection(
            revisionID: sceneChildRevisionID
        )
        var derivedPayload = sceneChild.payload
        derivedPayload.semanticSnapshot = view
        var removedObject = sceneChild.payload
        removedObject.semanticSnapshot.objectElements = []
        var relabeled = sceneChild.payload
        relabeled.semanticSnapshot.structuralElements[0].label = "Relabeled"

        for (name, payload) in [
            ("derived projection", derivedPayload),
            ("removed object", removedObject),
            ("relabeled structure", relabeled),
        ] {
            do {
                _ = try await store.commitEditRevision(
                    projectID: sceneProjectID,
                    expectedHeadRevisionID: sceneChildRevisionID,
                    payload: payload,
                    newRevisionID: rejectedRevisionID
                )
                XCTFail("Expected the \(name) commit to fail as a read-only projection.")
            } catch let error as RoomProjectStoreError {
                XCTAssertEqual(error, expectedError, name)
            }
        }
        do {
            _ = try await store.appendEditRevision(
                projectID: sceneProjectID,
                payload: derivedPayload,
                newRevisionID: rejectedRevisionID
            )
            XCTFail("Expected the append-edit path to reject the derived projection.")
        } catch let error as RoomProjectStoreError {
            XCTAssertEqual(error, expectedError)
        }
        do {
            _ = try await store.appendRevision(
                projectID: sceneProjectID,
                revisionID: rejectedRevisionID,
                parentRevisionID: sceneChildRevisionID,
                reason: .edit,
                payload: derivedPayload,
                restoredFromRevisionID: nil
            )
            XCTFail("Expected the generic append path to reject the derived projection.")
        } catch let error as RoomProjectStoreError {
            XCTAssertEqual(error, expectedError)
        }

        XCTAssertEqual(try byteSnapshot(at: fixture.root), storeBefore, "Rejected writes must leave every byte unchanged.")
        XCTAssertEqual(try stagingEntries(in: sceneRoot), [])
        XCTAssertEqual(try stagingEntries(in: legacyRoot), [])

        // The same legacy head, exported again after projection access and rejected writes.
        let legacyAfter = try await exportHead(
            store,
            projectID: legacyProjectID,
            headRevisionID: legacyRevisionID,
            base: fixture.base,
            label: "legacy-after"
        )
        XCTAssertEqual(legacyAfter.archiveBytes, legacyBefore.archiveBytes, "Legacy head ZIP bytes must not change.")
        XCTAssertEqual(
            legacyAfter.receipt.archiveSHA256,
            legacyBefore.receipt.archiveSHA256,
            "Legacy head ZIP SHA-256 must not change."
        )
        XCTAssertEqual(
            RoomSHA256.hexDigest(of: legacyAfter.archiveBytes),
            legacyBefore.receipt.archiveSHA256,
            "The receipt must name the exact archive bytes."
        )
        XCTAssertEqual(legacyAfter.receipt.archiveByteCount, legacyBefore.receipt.archiveByteCount)
        XCTAssertEqual(legacyAfter.receipt.manifestSHA256, legacyBefore.receipt.manifestSHA256)
        XCTAssertEqual(legacyAfter.entries, legacyBefore.entries, "Legacy head entry set and digests must not change.")
        XCTAssertEqual(legacyAfter.nativeSHA256, legacyBefore.nativeSHA256)
        XCTAssertEqual(legacyAfter.nativeSHA256, RoomSHA256.hexDigest(of: fixture.nativeBytes))
        XCTAssertFalse(legacyAfter.entries.contains { $0.path == "architectural-scene.json" })

        // The scene child is a different revision. Its archive must not match its parent.
        let sceneChildExport = try await exportHead(
            store,
            projectID: sceneProjectID,
            headRevisionID: sceneChildRevisionID,
            base: fixture.base,
            label: "scene-child"
        )
        XCTAssertEqual(sceneChildExport.receipt.headRevisionID, sceneChildRevisionID)
        XCTAssertNotEqual(sceneChildExport.receipt.archiveSHA256, sceneParent.receipt.archiveSHA256)
        XCTAssertNotEqual(sceneChildExport.receipt.manifestSHA256, sceneParent.receipt.manifestSHA256)
        XCTAssertEqual(
            sceneChildExport.nativeSHA256,
            sceneParent.nativeSHA256,
            "Raw native evidence is the same bytes before and after the scene commit."
        )
        XCTAssertEqual(sceneChildExport.nativeSHA256, RoomSHA256.hexDigest(of: fixture.nativeBytes))

        // The exported semantic document is the stored raw payload, never the derived projection.
        let storedRawSemantics = try RoomSHA256.hexDigest(
            ofFile: revisionURL(root: fixture.root, projectID: sceneProjectID, revisionID: sceneChildRevisionID)
                .appendingPathComponent("semantic-model.json")
        )
        let exportedSemantics = try XCTUnwrap(
            sceneChildExport.entries.first { $0.path == "revision/semantic-model.json" }
        )
        XCTAssertEqual(exportedSemantics.sha256Hex, storedRawSemantics)
    }

    // MARK: Fixture

    private struct Fixture {
        let base: URL
        let root: URL
        let store: LocalRoomProjectStore
        let nativeBytes: Data
    }

    private struct HeadExport {
        let archiveBytes: Data
        let receipt: RoomExportReceipt
        let entries: [RoomExportManifestEntry]

        var nativeSHA256: String? {
            entries.first { $0.path == "native/RoomScan.usdz" }?.sha256Hex
        }
    }

    /// Two RoomPlan captures with identical native evidence. The store assigns the legacy project
    /// the first queued project and revision IDs, and the scene project the next ones.
    private func makeFixture() async throws -> Fixture {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(
            "RoomArchitecturalProjectionZIP-\(UUID().uuidString)",
            isDirectory: true
        )
        let source = base.appendingPathComponent("source", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let nativeBytes = Data("native-usdz-projection-proof".utf8)
        let rawBytes = Data("captured-room-data".utf8)
        let processedBytes = Data("captured-room".utf8)
        let rawSource = source.appendingPathComponent("captured-room-data.json")
        let processedSource = source.appendingPathComponent("captured-room.json")
        let nativeSource = source.appendingPathComponent("RoomScan.usdz")
        try rawBytes.write(to: rawSource)
        try processedBytes.write(to: processedSource)
        try nativeBytes.write(to: nativeSource)

        let root = base.appendingPathComponent("store", isDirectory: true)
        let store = LocalRoomProjectStore(
            rootURL: root,
            clock: FixedRoomProjectClock(date: date),
            idGenerator: DeterministicRoomProjectIDGenerator(
                projectIDs: [legacyProjectID, sceneProjectID],
                revisionIDs: [legacyRevisionID, sceneParentRevisionID]
            )
        )

        let legacy = try await commitCapture(
            store,
            rawSource: rawSource,
            processedSource: processedSource,
            nativeSource: nativeSource,
            rawBytes: rawBytes,
            processedBytes: processedBytes,
            nativeBytes: nativeBytes
        )
        XCTAssertEqual(legacy.projectID, legacyProjectID)
        XCTAssertEqual(legacy.headRevisionID, legacyRevisionID)

        let scene = try await commitCapture(
            store,
            rawSource: rawSource,
            processedSource: processedSource,
            nativeSource: nativeSource,
            rawBytes: rawBytes,
            processedBytes: processedBytes,
            nativeBytes: nativeBytes
        )
        XCTAssertEqual(scene.projectID, sceneProjectID)
        XCTAssertEqual(scene.headRevisionID, sceneParentRevisionID)

        return Fixture(base: base, root: root, store: store, nativeBytes: nativeBytes)
    }

    private func commitCapture(
        _ store: LocalRoomProjectStore,
        rawSource: URL,
        processedSource: URL,
        nativeSource: URL,
        rawBytes: Data,
        processedBytes: Data,
        nativeBytes: Data
    ) async throws -> RoomProjectSummary {
        let result = try await store.commitInitialCapture(
            RoomInitialCaptureCommit(
                draft: makeRoomPlanDraft(),
                evidence: makeRoomPlanEvidence(
                    rawBytes: rawBytes,
                    processedBytes: processedBytes,
                    nativeBytes: nativeBytes
                ),
                assets: [
                    RoomAssetInput(
                        sourceURL: rawSource,
                        destination: try RoomRelativePath("evidence/roomplan/captured-room-data.json"),
                        scope: .revision
                    ),
                    RoomAssetInput(
                        sourceURL: processedSource,
                        destination: try RoomRelativePath("evidence/roomplan/captured-room.json"),
                        scope: .revision
                    ),
                    RoomAssetInput(
                        sourceURL: nativeSource,
                        destination: try RoomRelativePath("evidence/native/RoomScan.usdz"),
                        scope: .revision
                    ),
                ]
            ),
            decision: .save
        )
        return try XCTUnwrap(result)
    }

    /// Materializes the current head into a fresh workspace and builds its ZIP at a fresh path.
    private func exportHead(
        _ store: LocalRoomProjectStore,
        projectID: String,
        headRevisionID: String,
        base: URL,
        label: String
    ) async throws -> HeadExport {
        let workspace = base.appendingPathComponent("workspace-\(label)", isDirectory: true)
        let archive = base.appendingPathComponent("archive-\(label).zip")
        let materialized = try await store.materializeHeadForExport(
            projectID: projectID,
            expectedHeadRevisionID: headRevisionID,
            into: workspace
        )
        let result = try await RoomHeadExportBuilder.build(
            materialization: materialized,
            derivedArtifacts: [
                try makeDerivedArtifact(
                    root: materialized.workspaceURL,
                    path: "derived/floor-plan.png",
                    bytes: minimalPNGHeader(),
                    mediaType: "image/png",
                    output: .floorPlanPNG
                ),
                try makeDerivedArtifact(
                    root: materialized.workspaceURL,
                    path: "derived/summary.pdf",
                    bytes: Data("%PDF-1.4\n".utf8),
                    mediaType: "application/pdf",
                    output: .pdfSummary,
                    pageCount: 1
                ),
            ],
            archiveURL: archive
        )
        XCTAssertEqual(result.receipt.headRevisionID, headRevisionID)
        return HeadExport(
            archiveBytes: try Data(contentsOf: result.archiveURL),
            receipt: result.receipt,
            entries: result.manifest.entries
        )
    }

    // MARK: Fixture data

    private func makeDraft() -> RoomDraft {
        RoomDraft(
            metadata: RoomMetadata(
                projectID: "draft-project",
                customName: "Projection evidence room",
                captureDate: date,
                lastRevisedDate: date,
                manualLocation: "Fixture Lab",
                optionalGPS: nil,
                notes: "",
                tags: ["projection"],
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
                        )
                    ],
                    objectElements: [
                        RoomSemanticElement(
                            id: "object-001",
                            kind: "desk",
                            label: "Desk",
                            dimensionsMeters: RoomDimensions(width: 1, height: 1, depth: 1),
                            transform: identityTransform(),
                            mobility: .fixed
                        )
                    ]
                ),
                annotations: [],
                measurements: [],
                photos: []
            )
        )
    }

    private func makeRoomPlanDraft() -> RoomDraft {
        var draft = makeDraft()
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

    private func makeRoomPlanEvidence(
        rawBytes: Data,
        processedBytes: Data,
        nativeBytes: Data
    ) -> RoomRevisionEvidencePlan {
        let unavailable: [RoomEvidenceArtifact] = [
            .init(kind: .rawMesh, status: .unavailable, relativePath: nil, byteCount: nil, mediaType: nil, omissionReason: "Raw mesh is not collected in V1.", sha256Hex: nil),
            .init(kind: .worldMap, status: .notRequested, relativePath: nil, byteCount: nil, mediaType: nil, omissionReason: "Not requested.", sha256Hex: nil),
            .init(kind: .provenance, status: .notRequested, relativePath: nil, byteCount: nil, mediaType: nil, omissionReason: "Not requested.", sha256Hex: nil),
        ]
        return RoomRevisionEvidencePlan(
            source: .roomPlan,
            artifacts: unavailable + [
                RoomEvidenceArtifact(
                    kind: .capturedRoomDataJSON,
                    status: .present,
                    relativePath: try! RoomRelativePath("evidence/roomplan/captured-room-data.json"),
                    byteCount: rawBytes.count,
                    mediaType: "application/json",
                    omissionReason: nil,
                    sha256Hex: RoomSHA256.hexDigest(of: rawBytes)
                ),
                RoomEvidenceArtifact(
                    kind: .capturedRoomJSON,
                    status: .present,
                    relativePath: try! RoomRelativePath("evidence/roomplan/captured-room.json"),
                    byteCount: processedBytes.count,
                    mediaType: "application/json",
                    omissionReason: nil,
                    sha256Hex: RoomSHA256.hexDigest(of: processedBytes)
                ),
                RoomEvidenceArtifact(
                    kind: .nativeUSDZ,
                    status: .present,
                    relativePath: try! RoomRelativePath("evidence/native/RoomScan.usdz"),
                    byteCount: nativeBytes.count,
                    mediaType: "model/vnd.usdz+zip",
                    omissionReason: nil,
                    sha256Hex: RoomSHA256.hexDigest(of: nativeBytes)
                ),
            ],
            captureAttemptID: "attempt-001",
            coordinateSpaceEpochID: "epoch-001"
        )
    }

    private func makeDerivedArtifact(
        root: URL,
        path: String,
        bytes: Data,
        mediaType: String,
        output: RoomExportOutput,
        pageCount: Int? = nil
    ) throws -> RoomDerivedExportArtifact {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try bytes.write(to: url)
        return RoomDerivedExportArtifact(
            sourceURL: url,
            entryPath: try RoomExportEntryPath(path),
            mediaType: mediaType,
            output: output,
            pageCount: pageCount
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

    private func minimalPNGHeader() -> Data {
        Data([
            137, 80, 78, 71, 13, 10, 26, 10,
            0, 0, 0, 13, 73, 72, 68, 82,
            0, 0, 0, 1, 0, 0, 0, 1,
        ])
    }

    // MARK: Store inspection

    private func temporaryBase() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(
            "RoomArchitecturalProjectionZIP-\(UUID().uuidString)",
            isDirectory: true
        )
    }

    private func revisionURL(root: URL, projectID: String, revisionID: String) -> URL {
        root
            .appendingPathComponent(projectID, isDirectory: true)
            .appendingPathComponent("revisions", isDirectory: true)
            .appendingPathComponent(revisionID, isDirectory: true)
    }

    private func stagingEntries(in projectDirectory: URL) throws -> [String] {
        guard FileManager.default.fileExists(atPath: projectDirectory.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(atPath: projectDirectory.path)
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
            guard try fileURL.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                continue
            }
            let relative = String(fileURL.path.dropFirst(directory.path.count + 1))
            bytes[relative] = try Data(contentsOf: fileURL)
        }
        return bytes
    }
}
