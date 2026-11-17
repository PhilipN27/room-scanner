import Foundation
import XCTest
@testable import RoomScanCore

/// The calibrated hosted-opening portion of VAL-CORE-009, through existing Core/store APIs.
/// This is not an app importer, a media decoder, or a simulated no-LiDAR capability fixture.
final class RoomArchitecturalTracedOpeningContractTests: XCTestCase {
    func testCalibratedOpeningCommitsOneChildWithKnownMeterGeometryAndPreservesRejectedDrafts() async throws {
        let manager = FileManager.default
        let workspace = manager.temporaryDirectory.appendingPathComponent(
            "RoomArchitecturalTracedOpeningContractTests-\(UUID().uuidString)",
            isDirectory: true
        )
        defer { try? manager.removeItem(at: workspace) }
        let scratch = workspace.appendingPathComponent("scratch", isDirectory: true)
        let root = workspace.appendingPathComponent("projects", isDirectory: true)
        try manager.createDirectory(at: scratch, withIntermediateDirectories: true)

        // Opaque Core resource identity/staging input only. These bytes are not a PNG fixture.
        let sourceBytes = Data("Core-only synthetic calibrated opening underlay; not decoded media".utf8)
        let sourceURL = scratch.appendingPathComponent("traced-opening.png")
        try sourceBytes.write(to: sourceURL)
        let resourcePath = "underlays/traced-opening.png"
        let assets = [
            RoomAssetInput(
                sourceURL: sourceURL,
                destination: try RoomRelativePath(resourcePath),
                scope: .revision
            ),
        ]

        let calibration = try RoomArchitecturalUnderlayCalibration(
            firstSourcePoint: RoomArchitecturalSourcePoint(x: 100, y: 200),
            secondSourcePoint: RoomArchitecturalSourcePoint(x: 500, y: 200),
            realLengthMeters: 3.6576,
            anchorMeters: RoomArchitecturalPlanPoint(x: 1.2192, z: 0.6096),
            directionRadians: .pi / 2
        )
        let underlay = try RoomArchitecturalUnderlay(
            id: identifier("underlay.traced"),
            source: RoomArchitecturalUnderlaySource(
                kind: .png,
                resourcePath: resourcePath,
                byteCount: sourceBytes.count,
                sha256Hex: RoomSHA256.hexDigest(of: sourceBytes)
            ),
            calibration: calibration,
            opacity: 0.5
        )

        // Independent meter oracles are literal known coordinates, not a second call to the
        // calibration formula. Assert the raw map before snapping so snapping cannot hide drift.
        let wallSourcePoints = [
            RoomArchitecturalSourcePoint(x: 100, y: 200),
            RoomArchitecturalSourcePoint(x: 500, y: 200),
            RoomArchitecturalSourcePoint(x: 500, y: 600),
        ]
        let knownWallMeters = [(1.2192, 0.6096), (1.2192, 4.2672), (-2.4384, 4.2672)]
        let mappedWalls = wallSourcePoints.map { calibration.planPoint(forSourcePoint: $0) }
        for (actual, expected) in zip(mappedWalls, knownWallMeters) {
            assertPoint(actual, x: expected.0, z: expected.1)
        }
        let wallPoints = try mappedWalls.map { try RoomArchitecturalGridSnap.snap($0) }
        for (actual, expected) in zip(wallPoints, knownWallMeters) {
            assertPoint(actual, x: expected.0, z: expected.1)
        }

        // There is no test-only tracer/controller: use the actual map, grid snap, addWall,
        // setUnderlay, setOpening, and expected-head store operations directly.
        let nodeA = try identifier("node.traced.a")
        let nodeB = try identifier("node.traced.b")
        let nodeC = try identifier("node.traced.c")
        let hostID = try identifier("wall.traced.first")
        let paint = try identifier(RoomArchitecturalRoomFactory.Palette.paintMaterialID)
        var traced = try RoomArchitecturalRoomFactory.emptyScene(sceneID: "scene.traced.opening")
        traced = try RoomArchitecturalSceneEditor.setUnderlay(underlay, in: traced)
        traced = try RoomArchitecturalSceneEditor.addWall(
            RoomArchitecturalWallSpecification(
                id: hostID,
                start: .new(RoomArchitecturalFloorNode(id: nodeA, position: wallPoints[0])),
                end: .new(RoomArchitecturalFloorNode(id: nodeB, position: wallPoints[1])),
                heightMeters: 2.4384,
                leftFaceMaterialID: paint,
                rightFaceMaterialID: paint
            ),
            to: traced
        )
        traced = try RoomArchitecturalSceneEditor.addWall(
            RoomArchitecturalWallSpecification(
                id: identifier("wall.traced.return"),
                start: .existing(nodeB),
                end: .new(RoomArchitecturalFloorNode(id: nodeC, position: wallPoints[2])),
                heightMeters: 2.4384,
                leftFaceMaterialID: paint,
                rightFaceMaterialID: paint
            ),
            to: traced
        )

        let openingSourcePoints = [
            RoomArchitecturalSourcePoint(x: 200, y: 200),
            RoomArchitecturalSourcePoint(x: 300, y: 200),
        ]
        let knownOpeningMeters = [(1.2192, 1.524), (1.2192, 2.4384)]
        let mappedOpening = openingSourcePoints.map { calibration.planPoint(forSourcePoint: $0) }
        for (actual, expected) in zip(mappedOpening, knownOpeningMeters) {
            assertPoint(actual, x: expected.0, z: expected.1)
        }
        let openingPoints = try mappedOpening.map { try RoomArchitecturalGridSnap.snap($0) }
        let wallDX = wallPoints[1].x - wallPoints[0].x
        let wallDZ = wallPoints[1].z - wallPoints[0].z
        let hostLength = hypot(wallDX, wallDZ)
        XCTAssertEqual(hostLength, 3.6576, accuracy: 1e-12)
        let unitX = wallDX / hostLength
        let unitZ = wallDZ / hostLength
        let offset = (openingPoints[0].x - wallPoints[0].x) * unitX
            + (openingPoints[0].z - wallPoints[0].z) * unitZ
        let width = hypot(
            openingPoints[1].x - openingPoints[0].x,
            openingPoints[1].z - openingPoints[0].z
        )
        XCTAssertEqual(offset, 0.9144, accuracy: 1e-12)
        XCTAssertEqual(width, 0.9144, accuracy: 1e-12)
        let kind = RoomWallOpeningKind.singleSwingDoor(
            RoomDoorSpecification(
                frame: .hollowMetal,
                swing: RoomDoorSwing(side: .leftHand, direction: .intoRoom, arcDegrees: 90)
            )
        )
        let opening = RoomWallOpening(
            id: try identifier("opening.traced.door"),
            hostWallID: hostID,
            startOffsetMeters: offset,
            widthMeters: width,
            sillHeightMeters: 0,
            headHeightMeters: 2.1336,
            ledgeDepthMeters: 0,
            kind: kind
        )
        let openingDraft = try RoomArchitecturalSceneEditor.setOpening(opening, in: traced)

        let projectID = "project-traced-opening"
        let parentID = "revision-traced-001"
        let childID = "revision-traced-002"
        let date = Date(timeIntervalSince1970: 1_704_067_200)
        let metadata = RoomMetadata(
            projectID: "draft-traced-opening",
            customName: "Calibrated opening",
            captureDate: date,
            lastRevisedDate: date,
            manualLocation: "Synthetic lease plan",
            optionalGPS: nil,
            notes: "",
            tags: [],
            thumbnailRelativePath: nil,
            archived: false
        )
        let store = LocalRoomProjectStore(
            rootURL: root,
            clock: FixedRoomProjectClock(date: date),
            idGenerator: DeterministicRoomProjectIDGenerator(
                projectIDs: [projectID],
                revisionIDs: [parentID]
            )
        )

        // This is the real blueprint-draft discard API, not an invented opening-edit cancel API.
        let discardedBeforeCreation = try await store.saveBlueprintDraft(
            RoomBlueprintDraft(metadata: metadata, scene: openingDraft, assets: assets),
            decision: .discard
        )
        XCTAssertNil(discardedBeforeCreation)
        XCTAssertFalse(manager.fileExists(atPath: root.path))
        print("TRACED_OPENING_CANCEL beforeCreation=true rootExists=\(manager.fileExists(atPath: root.path))")

        let saved = try await store.saveBlueprintDraft(
            RoomBlueprintDraft(metadata: metadata, scene: traced, assets: assets),
            decision: .save
        )
        XCTAssertEqual(try XCTUnwrap(saved).headRevisionID, parentID)
        let initialPackage = try await store.load(projectID: projectID)
        XCTAssertEqual(initialPackage.manifest.headRevisionID, parentID)
        XCTAssertEqual(initialPackage.revisions.count, 1)
        let parent = try XCTUnwrap(initialPackage.revisions.first)
        let parentScene = try XCTUnwrap(parent.architecturalScene)
        XCTAssertEqual(parentScene, traced)
        XCTAssertEqual(parentScene.underlays, [underlay])
        XCTAssertEqual(parentScene.wallOpenings, [])
        XCTAssertNil(parent.manifest.captureEvidence)

        let projectDirectory = root.appendingPathComponent(projectID, isDirectory: true)
        let parentDirectory = projectDirectory
            .appendingPathComponent("revisions", isDirectory: true)
            .appendingPathComponent(parentID, isDirectory: true)
        let parentBefore = try fileBytes(in: parentDirectory)
        let packageBeforeRejections = try fileBytes(in: root)
        let edited = try RoomArchitecturalSceneEditor.setOpening(opening, in: parentScene)

        // Endpoints beyond the real calibrated host must fail in the existing editor.
        let invalidStart = calibration.planPoint(
            forSourcePoint: RoomArchitecturalSourcePoint(x: 450, y: 200)
        )
        let invalidEnd = calibration.planPoint(
            forSourcePoint: RoomArchitecturalSourcePoint(x: 550, y: 200)
        )
        let invalidOffset = (invalidStart.x - wallPoints[0].x) * unitX
            + (invalidStart.z - wallPoints[0].z) * unitZ
        let invalidOpening = RoomWallOpening(
            id: try identifier("opening.traced.outside"),
            hostWallID: hostID,
            startOffsetMeters: invalidOffset,
            widthMeters: hypot(invalidEnd.x - invalidStart.x, invalidEnd.z - invalidStart.z),
            sillHeightMeters: 0,
            headHeightMeters: 2.1336,
            ledgeDepthMeters: 0,
            kind: kind
        )
        var invalidReason: String?
        XCTAssertThrowsError(try RoomArchitecturalSceneEditor.setOpening(invalidOpening, in: parentScene)) { error in
            guard case let .invalid(_, reason)? = error as? RoomArchitecturalSceneError else {
                return XCTFail("Expected typed scene validation failure, got \(error)")
            }
            XCTAssertEqual(reason, .openingOutsideHost)
            invalidReason = String(describing: reason)
        }
        XCTAssertEqual(invalidReason, "openingOutsideHost")

        let discardedWithExistingHead = try await store.saveBlueprintDraft(
            RoomBlueprintDraft(metadata: metadata, scene: edited, assets: assets),
            decision: .discard
        )
        XCTAssertNil(discardedWithExistingHead)
        let afterRejections = try await store.load(projectID: projectID)
        let rejectedPackageUnchanged = try fileBytes(in: root) == packageBeforeRejections
        XCTAssertEqual(afterRejections.manifest.headRevisionID, parentID)
        XCTAssertEqual(afterRejections.revisions.count, 1)
        XCTAssertTrue(rejectedPackageUnchanged)
        print(
            "TRACED_OPENING_REJECT reason=\(try XCTUnwrap(invalidReason)) "
                + "head=\(afterRejections.manifest.headRevisionID) revisions=\(afterRejections.revisions.count) "
                + "discardReturnedNil=\(discardedWithExistingHead == nil) packageUnchanged=\(rejectedPackageUnchanged)"
        )

        let committed = try await store.commitArchitecturalSceneRevision(
            projectID: projectID,
            expectedHeadRevisionID: parentID,
            scene: edited,
            newRevisionID: childID
        )
        XCTAssertEqual(committed.parentRevisionID, parentID)
        XCTAssertEqual(committed.reason, .edit)
        let reloaded = try await store.load(projectID: projectID)
        XCTAssertEqual(reloaded.manifest.headRevisionID, childID)
        XCTAssertEqual(reloaded.revisions.map(\.manifest.revisionID), [parentID, childID])
        let child = try XCTUnwrap(reloaded.revisions.last)
        let childScene = try XCTUnwrap(child.architecturalScene)
        XCTAssertEqual(childScene, edited)
        XCTAssertEqual(childScene.wallOpenings, [opening])
        XCTAssertEqual(childScene.underlays, [underlay])
        XCTAssertTrue(reloaded.revisions.allSatisfy { $0.manifest.captureEvidence == nil })
        let reloadedParent = try XCTUnwrap(reloaded.revisions.first?.architecturalScene)
        XCTAssertEqual(reloadedParent, parentScene)
        XCTAssertEqual(reloadedParent.wallOpenings, [])
        let parentUnchanged = try fileBytes(in: parentDirectory) == parentBefore
        XCTAssertTrue(parentUnchanged, "Every parent revision file, including the underlay, stays byte-identical.")

        // Reconstruct world endpoints from the persisted host/offset/width and compare to the
        // independent meter literals, rather than only comparing a scene to its own draft.
        let loadedOpening = try XCTUnwrap(childScene.wallOpenings.first)
        let loadedHost = try XCTUnwrap(childScene.walls.first { $0.id == loadedOpening.hostWallID })
        let loadedStart = try XCTUnwrap(childScene.floorNodes.first { $0.id == loadedHost.startNodeID }).position
        let loadedEnd = try XCTUnwrap(childScene.floorNodes.first { $0.id == loadedHost.endNodeID }).position
        assertPoint(loadedStart, x: 1.2192, z: 0.6096)
        assertPoint(loadedEnd, x: 1.2192, z: 4.2672)
        XCTAssertEqual(loadedOpening.hostWallID.rawValue, "wall.traced.first")
        XCTAssertEqual(loadedOpening.startOffsetMeters, 0.9144, accuracy: 1e-12)
        XCTAssertEqual(loadedOpening.widthMeters, 0.9144, accuracy: 1e-12)
        let loadedLength = hypot(loadedEnd.x - loadedStart.x, loadedEnd.z - loadedStart.z)
        let loadedUnitX = (loadedEnd.x - loadedStart.x) / loadedLength
        let loadedUnitZ = (loadedEnd.z - loadedStart.z) / loadedLength
        let persistedOpeningStart = RoomArchitecturalPlanPoint(
            x: loadedStart.x + loadedUnitX * loadedOpening.startOffsetMeters,
            z: loadedStart.z + loadedUnitZ * loadedOpening.startOffsetMeters
        )
        let persistedOpeningEnd = RoomArchitecturalPlanPoint(
            x: persistedOpeningStart.x + loadedUnitX * loadedOpening.widthMeters,
            z: persistedOpeningStart.z + loadedUnitZ * loadedOpening.widthMeters
        )
        assertPoint(persistedOpeningStart, x: 1.2192, z: 1.524)
        assertPoint(persistedOpeningEnd, x: 1.2192, z: 2.4384)

        let childResource = projectDirectory
            .appendingPathComponent("revisions/\(childID)/\(resourcePath)")
        XCTAssertEqual(try Data(contentsOf: childResource), sourceBytes)
        let inventory = try fileBytes(in: projectDirectory).keys.sorted()
        XCTAssertFalse(inventory.contains { $0.contains("/evidence/") || $0.lowercased().hasSuffix(".usdz") })
        let parentSceneDigest = try RoomArchitecturalSceneCodec.sha256(of: parentScene)
        let childSceneDigest = try RoomArchitecturalSceneCodec.sha256(of: childScene)
        XCTAssertNotEqual(parentSceneDigest, childSceneDigest)
        print(
            "TRACED_OPENING_GEOMETRY wallStart=(\(loadedStart.x),\(loadedStart.z)) "
                + "wallEnd=(\(loadedEnd.x),\(loadedEnd.z)) "
                + "openingStart=(\(persistedOpeningStart.x),\(persistedOpeningStart.z)) "
                + "openingEnd=(\(persistedOpeningEnd.x),\(persistedOpeningEnd.z)) "
                + "host=\(loadedOpening.hostWallID.rawValue) "
                + "offset=\(loadedOpening.startOffsetMeters) width=\(loadedOpening.widthMeters)"
        )
        print(
            "TRACED_OPENING_COMMIT parent=\(parentID) head=\(reloaded.manifest.headRevisionID) "
                + "revisions=\(reloaded.revisions.count) parentFiles=\(parentBefore.count) "
                + "parentBytesUnchanged=\(parentUnchanged) "
                + "parentSceneSHA256=\(parentSceneDigest) childSceneSHA256=\(childSceneDigest)"
        )
        print("TRACED_OPENING_PACKAGE_FILES \(inventory)")

        let packageBeforeStale = try fileBytes(in: root)
        var staleRejected = false
        do {
            _ = try await store.commitArchitecturalSceneRevision(
                projectID: projectID,
                expectedHeadRevisionID: parentID,
                scene: edited,
                newRevisionID: "revision-traced-stale"
            )
            XCTFail("A second completion against the old head must not create another child.")
        } catch let error as RoomProjectStoreError {
            guard case .parentDoesNotMatchHead = error else {
                return XCTFail("Expected parentDoesNotMatchHead, got \(error)")
            }
            staleRejected = true
        }
        let finalPackage = try await store.load(projectID: projectID)
        let stalePackageUnchanged = try fileBytes(in: root) == packageBeforeStale
        XCTAssertTrue(staleRejected)
        XCTAssertTrue(stalePackageUnchanged)
        XCTAssertEqual(finalPackage.manifest.headRevisionID, childID)
        XCTAssertEqual(finalPackage.revisions.count, 2)
        XCTAssertEqual(try fileBytes(in: parentDirectory), parentBefore)
        print(
            "TRACED_OPENING_STALE rejected=\(staleRejected) head=\(finalPackage.manifest.headRevisionID) "
                + "revisions=\(finalPackage.revisions.count) packageUnchanged=\(stalePackageUnchanged)"
        )
    }

    private func identifier(_ value: String) throws -> RoomArchitecturalIdentifier {
        try RoomArchitecturalIdentifier(validating: value)
    }

    private func assertPoint(
        _ point: RoomArchitecturalPlanPoint,
        x: Double,
        z: Double,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(point.x, x, accuracy: 1e-12, file: file, line: line)
        XCTAssertEqual(point.z, z, accuracy: 1e-12, file: file, line: line)
    }

    private func fileBytes(in directory: URL) throws -> [String: Data] {
        let manager = FileManager.default
        guard manager.fileExists(atPath: directory.path) else { return [:] }
        let base = directory.resolvingSymlinksInPath().path + "/"
        let enumerator = try XCTUnwrap(manager.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: []
        ))
        var result: [String: Data] = [:]
        while let file = enumerator.nextObject() as? URL {
            guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
            let resolved = file.resolvingSymlinksInPath().path
            XCTAssertTrue(resolved.hasPrefix(base))
            result[String(resolved.dropFirst(base.count))] = try Data(contentsOf: file)
        }
        return result
    }
}
