import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-024 store contract: a registration is saved and read only against the exact current room heads
/// and scene digests. Room packages are never written by registration.
final class LocalRoomPropertySpatialGraphStoreTests: XCTestCase {
    private typealias Support = RoomPropertySpatialGraphTestSupport
    private let date = Date(timeIntervalSince1970: 1_786_492_800)
    private let propertyID = "property-001"

    private struct Fixture {
        let root: URL
        let roomStore: LocalRoomProjectStore
        let propertyStore: LocalRoomPropertyStore
        let sceneA: RoomArchitecturalScene
        let sceneB: RoomArchitecturalScene
        let worldMap: Data
    }

    // MARK: Verified save and read

    func testSavedRegistrationVerifiesExactHeadAndDigestAndLeavesRoomBytesUnchanged() async throws {
        let fixture = try await makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let roomBytesBefore = try byteSnapshot(at: fixture.root.appendingPathComponent("rooms"))
        let graph = try await registeredGraph(fixture)

        let saved = try await fixture.propertyStore.saveSpatialGraph(graph, propertyID: propertyID, roomStore: fixture.roomStore)
        XCTAssertEqual(saved.spatialGraph, graph)

        let verifiedOptional = try await fixture.propertyStore.verifiedSpatialGraph(
            propertyID: propertyID,
            roomStore: fixture.roomStore
        )
        let verified = try XCTUnwrap(verifiedOptional)
        XCTAssertEqual(verified, graph)
        XCTAssertEqual(verified.rooms.first(where: { $0.roomProjectID == "project-a" })?.worldMap?.payload, fixture.worldMap)
        XCTAssertNil(verified.rooms.first(where: { $0.roomProjectID == "project-b" })?.worldMap)

        let listedProperties = try await fixture.propertyStore.list()
        let listed = try XCTUnwrap(listedProperties.first)
        XCTAssertEqual(listed.propertyID, propertyID)
        XCTAssertEqual(listed.displayName, "Maple Street")
        XCTAssertEqual(listed.roomProjectIDs, ["project-a", "project-b"])
        XCTAssertEqual(listed.spatialGraph, graph)

        // Portal-only composition: A's door point maps onto B's door point through the stored graph.
        let aToB = try XCTUnwrap(try verified.traversalTransform(from: "project-a", to: "project-b"))
        let doorA = Support.apply(Support.identity, to: (try Support.Fixtures.inches(144), 0, try Support.Fixtures.inches(30)))
        let doorInB = Support.apply(aToB, to: doorA)
        XCTAssertEqual(doorInB.x, 0, accuracy: 1e-9)
        XCTAssertEqual(doorInB.z, try Support.Fixtures.inches(90), accuracy: 1e-9)

        XCTAssertEqual(
            try byteSnapshot(at: fixture.root.appendingPathComponent("rooms")),
            roomBytesBefore,
            "Registration must not write room packages."
        )
    }

    func testLegacyPropertyWithoutGraphReadsAndAuthorizesNoTraversal() async throws {
        let fixture = try await makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let legacy = try await fixture.propertyStore.list().first

        XCTAssertNil(legacy?.spatialGraph)
        XCTAssertEqual(legacy?.roomProjectIDs, ["project-a", "project-b"])
        let verified = try await fixture.propertyStore.verifiedSpatialGraph(propertyID: propertyID, roomStore: fixture.roomStore)
        XCTAssertNil(verified)
    }

    // MARK: Stale heads and digests

    func testNewRoomHeadInvalidatesRegistrationExplicitly() async throws {
        let fixture = try await makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let graph = try await registeredGraph(fixture)
        _ = try await fixture.propertyStore.saveSpatialGraph(graph, propertyID: propertyID, roomStore: fixture.roomStore)

        let revised = try Support.roomScene(
            sceneID: "scene.room-a",
            openings: [("opening.a", "wall.east"), ("opening.extra", "wall.north")]
        )
        _ = try await fixture.roomStore.commitArchitecturalSceneRevision(
            projectID: "project-a",
            expectedHeadRevisionID: "revision-a2",
            scene: revised,
            newRevisionID: "revision-a3"
        )

        await expectSpatialError(.staleHead(roomProjectID: "project-a", expected: "revision-a2", actual: "revision-a3")) {
            _ = try await fixture.propertyStore.verifiedSpatialGraph(propertyID: propertyID, roomStore: fixture.roomStore)
        }
        // The stored registration is still readable for audit, but it no longer authorizes traversal.
        let listed = try await fixture.propertyStore.list().first
        XCTAssertEqual(listed?.spatialGraph, graph)
    }

    func testWrongSceneDigestIsRejectedBeforeAnyPropertyWrite() async throws {
        let fixture = try await makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let propertyFile = fixture.root.appendingPathComponent("properties/\(propertyID).json")
        let before = try Data(contentsOf: propertyFile)

        var graph = try await registeredGraph(fixture)
        let otherSceneDigest = try Support.sceneSHA256(fixture.sceneB)
        graph.rooms = graph.rooms.map { registration in
            var copy = registration
            if registration.roomProjectID == "project-a" {
                copy.sceneSHA256 = otherSceneDigest
            }
            return copy
        }

        await expectSpatialError(.staleSceneDigest(roomProjectID: "project-a")) {
            _ = try await fixture.propertyStore.saveSpatialGraph(graph, propertyID: propertyID, roomStore: fixture.roomStore)
        }
        XCTAssertEqual(try Data(contentsOf: propertyFile), before)
        let listed = try await fixture.propertyStore.list().first
        XCTAssertNil(listed?.spatialGraph)
    }

    // MARK: Orphans and detach

    func testMemberRoomWithoutStoredProjectFailsAsOrphanRegistration() async throws {
        let fixture = try await makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let ghostProperty = RoomPropertyContainerV1(
            propertyID: "property-ghost",
            displayName: "Ghost",
            roomProjectIDs: ["project-ghost"],
            createdAt: date,
            updatedAt: date
        )
        try await fixture.propertyStore.save(ghostProperty)
        let ghostFile = fixture.root.appendingPathComponent("properties/property-ghost.json")
        let before = try Data(contentsOf: ghostFile)

        let graph = RoomPropertySpatialGraphV1(
            rooms: [
                RoomPropertyRoomRegistration(
                    roomProjectID: "project-ghost",
                    headRevisionID: "revision-ghost",
                    sceneSHA256: Support.digestPlaceholder,
                    roomToProperty: Support.identity
                ),
            ],
            portals: []
        )
        await expectSpatialError(.orphanRegistration(roomProjectID: "project-ghost")) {
            _ = try await fixture.propertyStore.saveSpatialGraph(graph, propertyID: "property-ghost", roomStore: fixture.roomStore)
        }
        XCTAssertEqual(try Data(contentsOf: ghostFile), before)
    }

    func testDetachPrunesRegistrationsAndPortalsAndDropsAnEmptyGraph() async throws {
        let fixture = try await makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        _ = try await fixture.propertyStore.saveSpatialGraph(
            try await registeredGraph(fixture),
            propertyID: propertyID,
            roomStore: fixture.roomStore
        )

        let detachedB = try await fixture.propertyStore.detach(projectID: "project-b")
        XCTAssertEqual(detachedB, [propertyID])
        let propertiesAfterB = try await fixture.propertyStore.list()
        let afterB = try XCTUnwrap(propertiesAfterB.first)
        XCTAssertEqual(afterB.roomProjectIDs, ["project-a"])
        XCTAssertEqual(afterB.spatialGraph?.rooms.map(\.roomProjectID), ["project-a"])
        XCTAssertEqual(afterB.spatialGraph?.portals, [])
        let stillVerified = try await fixture.propertyStore.verifiedSpatialGraph(propertyID: propertyID, roomStore: fixture.roomStore)
        XCTAssertNotNil(stillVerified)

        _ = try await fixture.propertyStore.detach(projectID: "project-a")
        let file = fixture.root.appendingPathComponent("properties/\(propertyID).json")
        let finalText = String(decoding: try Data(contentsOf: file), as: UTF8.self)
        XCTAssertFalse(finalText.contains("spatialGraph"), "An empty graph must leave no member behind.")
        let finalProperties = try await fixture.propertyStore.list()
        let finalProperty = try XCTUnwrap(finalProperties.first)
        XCTAssertNil(finalProperty.spatialGraph)
        XCTAssertEqual(finalProperty.roomProjectIDs, [])
    }

    // MARK: Fixture

    private func registeredGraph(_ fixture: Fixture) async throws -> RoomPropertySpatialGraphV1 {
        let snapped = try RoomPropertyPortalSnapper.snapTarget(
            sourceRoomProjectID: "project-a",
            sourceRoomToProperty: Support.identity,
            sourceScene: fixture.sceneA,
            sourceOpeningID: Support.identifier("opening.a"),
            targetScene: fixture.sceneB,
            targetOpeningID: Support.identifier("opening.b")
        )
        return RoomPropertySpatialGraphV1(
            rooms: [
                RoomPropertyRoomRegistration(
                    roomProjectID: "project-a",
                    headRevisionID: "revision-a2",
                    sceneSHA256: try Support.sceneSHA256(fixture.sceneA),
                    roomToProperty: Support.identity,
                    worldMap: RoomPropertyOpaqueWorldMap(payload: fixture.worldMap)
                ),
                RoomPropertyRoomRegistration(
                    roomProjectID: "project-b",
                    headRevisionID: "revision-b2",
                    sceneSHA256: try Support.sceneSHA256(fixture.sceneB),
                    roomToProperty: snapped
                ),
            ],
            portals: [
                RoomPropertyPortalRecord(
                    id: "portal-ab",
                    firstRoomProjectID: "project-a",
                    firstOpeningID: try Support.identifier("opening.a"),
                    secondRoomProjectID: "project-b",
                    secondOpeningID: try Support.identifier("opening.b")
                ),
            ]
        )
    }

    private func makeFixture() async throws -> Fixture {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "RoomScanCoreSpatialGraphStoreTests-\(UUID().uuidString)",
            isDirectory: true
        )
        let roomStore = LocalRoomProjectStore(
            rootURL: root.appendingPathComponent("rooms", isDirectory: true),
            clock: FixedRoomProjectClock(date: date),
            idGenerator: DeterministicRoomProjectIDGenerator(
                projectIDs: ["project-a", "project-b"],
                revisionIDs: ["revision-a1", "revision-b1"]
            ),
            faultInjector: NoRoomProjectStoreFaultInjector()
        )
        let savedA = try await roomStore.saveDraft(makeDraft(), decision: .save)
        let projectA = try XCTUnwrap(savedA)
        let savedB = try await roomStore.saveDraft(makeDraft(), decision: .save)
        let projectB = try XCTUnwrap(savedB)
        XCTAssertEqual(projectA.projectID, "project-a")
        XCTAssertEqual(projectB.projectID, "project-b")

        let sceneA = try Support.roomScene(sceneID: "scene.room-a", openings: [("opening.a", "wall.east")])
        let sceneB = try Support.roomScene(sceneID: "scene.room-b", openings: [("opening.b", "wall.west")])
        _ = try await roomStore.commitArchitecturalSceneRevision(
            projectID: "project-a",
            expectedHeadRevisionID: "revision-a1",
            scene: sceneA,
            newRevisionID: "revision-a2"
        )
        _ = try await roomStore.commitArchitecturalSceneRevision(
            projectID: "project-b",
            expectedHeadRevisionID: "revision-b1",
            scene: sceneB,
            newRevisionID: "revision-b2"
        )

        let propertyStore = LocalRoomPropertyStore(rootURL: root.appendingPathComponent("properties", isDirectory: true))
        try await propertyStore.save(RoomPropertyContainerV1(
            propertyID: propertyID,
            displayName: "Maple Street",
            roomProjectIDs: ["project-a", "project-b"],
            createdAt: date,
            updatedAt: date
        ))

        var worldMap = Data("bplist00".utf8)
        worldMap.append(contentsOf: [0xFF, 0x00, 0xFE, 0x80, 0x0A, 0x7B, 0x22, 0xC3])
        return Fixture(
            root: root,
            roomStore: roomStore,
            propertyStore: propertyStore,
            sceneA: sceneA,
            sceneB: sceneB,
            worldMap: worldMap
        )
    }

    private func makeDraft() -> RoomDraft {
        RoomDraft(
            metadata: RoomMetadata(
                projectID: "draft-project",
                customName: "Spatial graph room",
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
                            transform: Support.identity,
                            mobility: .structural
                        ),
                    ],
                    objectElements: [
                        RoomSemanticElement(
                            id: "object-001",
                            kind: "desk",
                            label: "Desk",
                            dimensionsMeters: RoomDimensions(width: 1, height: 1, depth: 1),
                            transform: Support.identity,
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

    private func expectSpatialError(
        _ expected: RoomPropertySpatialGraphError,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ operation: () async throws -> Void
    ) async {
        do {
            try await operation()
            XCTFail("Expected \(expected).", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? RoomPropertySpatialGraphError, expected, file: file, line: line)
        }
    }

    private func byteSnapshot(at directory: URL) throws -> [String: Data] {
        let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: [.isRegularFileKey], options: [])
        var bytes: [String: Data] = [:]
        while let fileURL = enumerator?.nextObject() as? URL {
            let values = try fileURL.resourceValues(forKeys: [.isRegularFileKey])
            guard values.isRegularFile == true else { continue }
            let relative = fileURL.path.replacingOccurrences(of: directory.path + "/", with: "")
            bytes[relative] = try Data(contentsOf: fileURL)
        }
        return bytes
    }
}
