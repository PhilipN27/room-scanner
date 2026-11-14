import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-023 and VAL-CORE-024: deterministic multi-room composition and local, head-bound registration.
final class RoomPropertySpatialGraphTests: XCTestCase {
    private typealias Support = RoomPropertySpatialGraphTestSupport
    private let date = Date(timeIntervalSince1970: 1_786_492_800)
    private let accuracy = 1e-9
    private let point: Support.Point = (0.7, 0.25, 1.9)

    private let transformA = Support.rigid(yaw: 0.3, x: 1.0, z: -0.5)
    private let transformB = Support.rigid(yaw: -1.1, x: 4.0, z: 2.0)
    private let transformC = Support.rigid(yaw: 2.2, x: -3.0, z: 6.5)

    // MARK: VAL-CORE-023 composition, inverses, and cycles

    func testThreeRoomChainComposesToTheDirectTransformAndInvertsToOriginalCoordinates() throws {
        let graph = try chainGraph()
        let aToC = try XCTUnwrap(graph.traversalTransform(from: "room-a", to: "room-c"))
        let expected = Support.apply(Support.inverseRigid(transformC), to: Support.apply(transformA, to: point))
        assertPoint(Support.apply(aToC, to: point), expected)

        let cToA = try XCTUnwrap(graph.traversalTransform(from: "room-c", to: "room-a"))
        assertPoint(Support.apply(cToA, to: Support.apply(aToC, to: point)), point)
    }

    func testRegistrationOrderAndRepeatedCompositionAreBitIdentical() throws {
        let canonical = try chainGraph()
        let portalBC = try portal("portal-bc", "room-b", "room-c")
        let portalAB = try portal("portal-ab", "room-a", "room-b")
        let shuffled = RoomPropertySpatialGraphV1(
            rooms: [registration("room-c", transformC), registration("room-a", transformA), registration("room-b", transformB)],
            portals: [portalBC, portalAB]
        )
        XCTAssertEqual(shuffled, canonical)
        XCTAssertEqual(try shuffled.traversalTransforms(from: "room-a"), try canonical.traversalTransforms(from: "room-a"))

        let first = try canonical.traversalTransforms(from: "room-c")
        let second = try canonical.traversalTransforms(from: "room-c")
        XCTAssertEqual(first, second, "Repeated composition must return identical values.")
    }

    func testCycleClosesOnceAndEveryRoomComposesExactlyOnce() throws {
        let graph = try chainGraph(cycle: true)
        let transforms = try graph.traversalTransforms(from: "room-a")
        XCTAssertEqual(Set(transforms.keys), ["room-a", "room-b", "room-c"])
        XCTAssertEqual(transforms["room-a"]?.columnMajorValues, Support.identityValues)

        // The closing portal C -> A must not apply the cycle a second time.
        let expected = Support.apply(Support.inverseRigid(transformC), to: Support.apply(transformA, to: point))
        assertPoint(Support.apply(try XCTUnwrap(transforms["room-c"]), to: point), expected)

        let fromB = try graph.traversalTransforms(from: "room-b")
        XCTAssertEqual(Set(fromB.keys), ["room-a", "room-b", "room-c"])
    }

    func testMalformedAndOrphanRegistrationsFailValidationExplicitly() throws {
        let members = ["room-a", "room-b", "room-c"]

        var nonFinite = Support.identityValues
        nonFinite[5] = .nan
        try expectGraphError(
            .nonFiniteTransform(roomProjectID: "room-b"),
            rooms: [registration("room-a", transformA), registration("room-b", RoomTransform4x4(columnMajorValues: nonFinite))],
            members: members
        )

        let zeroLinear = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1].map { Double($0) }
        try expectGraphError(
            .singularTransform(roomProjectID: "room-b"),
            rooms: [registration("room-b", RoomTransform4x4(columnMajorValues: zeroLinear))],
            members: members
        )

        try expectGraphError(
            .orphanRegistration(roomProjectID: "room-d"),
            rooms: [registration("room-a", transformA), registration("room-d", transformB)],
            members: members
        )

        let orphanPortal = try portal("portal-ad", "room-a", "room-d")
        try expectGraphError(
            .orphanPortal(id: "portal-ad"),
            rooms: [registration("room-a", transformA)],
            portals: [orphanPortal],
            members: members
        )

        var farTranslation = Support.identityValues
        farTranslation[12] = 1e6
        XCTAssertThrowsError(
            try RoomPropertySpatialGraphV1(rooms: [registration("room-a", RoomTransform4x4(columnMajorValues: farTranslation))], portals: [])
                .validate(memberRoomProjectIDs: members)
        ) { error in
            XCTAssertInvalidValue(error)
        }

        var nonAffine = Support.identityValues
        nonAffine[15] = 2
        XCTAssertThrowsError(
            try RoomPropertySpatialGraphV1(rooms: [registration("room-a", RoomTransform4x4(columnMajorValues: nonAffine))], portals: [])
                .validate(memberRoomProjectIDs: members)
        ) { error in
            XCTAssertInvalidValue(error)
        }

        var truncated = Support.identityValues
        truncated.removeLast()
        XCTAssertThrowsError(
            try RoomPropertySpatialGraphV1(rooms: [registration("room-a", RoomTransform4x4(columnMajorValues: truncated))], portals: [])
                .validate(memberRoomProjectIDs: members)
        ) { error in
            XCTAssertInvalidValue(error)
        }

        var duplicated = try chainGraph()
        duplicated.rooms.append(registration("room-a", transformA))
        XCTAssertThrowsError(try duplicated.validate(memberRoomProjectIDs: members)) { error in
            XCTAssertInvalidValue(error)
        }
    }

    // MARK: VAL-CORE-024 legacy, unregistered, and opaque carriage

    func testLegacyPropertyWithoutGraphStaysReadableAndAuthorizesNoTraversal() throws {
        let legacy = RoomPropertyContainerV1(
            propertyID: "property-legacy",
            displayName: "Maple Street",
            roomProjectIDs: ["room-a", "room-b"],
            createdAt: date,
            updatedAt: date
        )
        let legacyBytes = try RoomRedesignCanonicalJSON.encode(legacy)
        XCTAssertFalse(String(decoding: legacyBytes, as: UTF8.self).contains("spatialGraph"))

        let decoded = try RoomJSONCoding.makeDecoder().decode(RoomPropertyContainerV1.self, from: legacyBytes)
        XCTAssertNil(decoded.spatialGraph)
        XCTAssertEqual(decoded.propertyID, "property-legacy")
        XCTAssertEqual(decoded.displayName, "Maple Street")
        XCTAssertEqual(decoded.roomProjectIDs, ["room-a", "room-b"])
        XCTAssertNoThrow(try decoded.validate())
        XCTAssertEqual(try RoomRedesignCanonicalJSON.encode(decoded), legacyBytes)
    }

    func testUnregisteredRoomsAndPortalsProduceNoTraversalTransform() throws {
        // room-c is a member with no registration, so its portal to room-b must not authorize traversal.
        let graph = RoomPropertySpatialGraphV1(
            rooms: [registration("room-a", transformA), registration("room-b", transformB)],
            portals: [try portal("portal-ab", "room-a", "room-b"), try portal("portal-bc", "room-b", "room-c")]
        )
        try graph.validate(memberRoomProjectIDs: ["room-a", "room-b", "room-c"])

        XCTAssertEqual(Set(try graph.traversalTransforms(from: "room-a").keys), ["room-a", "room-b"])
        XCTAssertNil(try graph.traversalTransform(from: "room-a", to: "room-c"))
        XCTAssertNil(graph.registeredTransform(for: "room-c"))
        XCTAssertThrowsError(try graph.traversalTransforms(from: "room-c")) { error in
            XCTAssertEqual(error as? RoomPropertySpatialGraphError, .unregisteredRoom(roomProjectID: "room-c"))
        }
    }

    func testOpaqueWorldMapBytesRoundTripUnchangedAndAreNeverParsed() throws {
        // An ARWorldMap-like header followed by bytes that are neither valid UTF-8 nor a valid archive.
        var sentinel = Data("bplist00".utf8)
        sentinel.append(contentsOf: [0xFF, 0x00, 0xFE, 0x80, 0x0A, 0x7B, 0x22, 0xC3])
        let generated = Data((0..<4_096).map { UInt8(truncatingIfNeeded: $0 &* 131 &+ 7) })

        for payload in [sentinel, generated] {
            let graph = RoomPropertySpatialGraphV1(
                rooms: [
                    RoomPropertyRoomRegistration(
                        roomProjectID: "room-a",
                        headRevisionID: "revision-a",
                        sceneSHA256: Support.digestPlaceholder,
                        roomToProperty: transformA,
                        worldMap: RoomPropertyOpaqueWorldMap(payload: payload)
                    ),
                ],
                portals: []
            )
            let property = RoomPropertyContainerV1(
                propertyID: "property-map",
                displayName: "Map carriage",
                roomProjectIDs: ["room-a"],
                createdAt: date,
                updatedAt: date,
                spatialGraph: graph
            )
            let bytes = try RoomRedesignCanonicalJSON.encode(property)
            let decoded = try RoomJSONCoding.makeDecoder().decode(RoomPropertyContainerV1.self, from: bytes)
            let carrier = try XCTUnwrap(decoded.spatialGraph?.rooms.first?.worldMap)
            XCTAssertEqual(carrier.payload, payload)
            XCTAssertEqual(carrier.payloadSHA256, RoomSHA256.hexDigest(of: payload))
            XCTAssertNoThrow(try decoded.validate())
            XCTAssertEqual(try RoomRedesignCanonicalJSON.encode(decoded), bytes)
        }

        var tampered = RoomPropertyOpaqueWorldMap(payload: sentinel)
        tampered.payloadSHA256 = String(repeating: "0", count: 64)
        let tamperedGraph = RoomPropertySpatialGraphV1(
            rooms: [
                RoomPropertyRoomRegistration(
                    roomProjectID: "room-a",
                    headRevisionID: "revision-a",
                    sceneSHA256: Support.digestPlaceholder,
                    roomToProperty: transformA,
                    worldMap: tampered
                ),
            ],
            portals: []
        )
        XCTAssertThrowsError(try tamperedGraph.validate(memberRoomProjectIDs: ["room-a"])) { error in
            XCTAssertInvalidValue(error)
        }
        XCTAssertThrowsError(try RoomPropertyOpaqueWorldMap(payload: Data()).validate()) { error in
            XCTAssertInvalidValue(error)
        }

        // Registration without any world map is complete and valid.
        let mapless = RoomPropertySpatialGraphV1(
            rooms: [registration("room-a", transformA)],
            portals: []
        )
        XCTAssertNoThrow(try mapless.validate(memberRoomProjectIDs: ["room-a"]))
        XCTAssertNil(mapless.rooms.first?.worldMap)
    }

    // MARK: VAL-CORE-024 portal-only local snapping

    func testPortalSnapPlacesFacingOpeningsOnOppositeSidesWithoutAnyWorldMap() throws {
        let sceneA = try Support.roomScene(sceneID: "scene.room-a", openings: [("opening.a", "wall.east")])
        let sceneB = try Support.roomScene(sceneID: "scene.room-b", openings: [("opening.b", "wall.west")])
        let snapped = try RoomPropertyPortalSnapper.snapTarget(
            sourceRoomProjectID: "room-a",
            sourceRoomToProperty: Support.identity,
            sourceScene: sceneA,
            sourceOpeningID: Support.identifier("opening.a"),
            targetScene: sceneB,
            targetOpeningID: Support.identifier("opening.b")
        )

        // Oracle in inches. A's east door is centered at (144, 30). B's west door is centered at
        // (0, 90) in B's own plan, so B's origin must land at (144, -60) for the doors to coincide.
        let m = snapped.columnMajorValues
        XCTAssertEqual(m[0], 1, accuracy: accuracy)
        XCTAssertEqual(m[2], 0, accuracy: accuracy)
        XCTAssertEqual(m[8], 0, accuracy: accuracy)
        XCTAssertEqual(m[10], 1, accuracy: accuracy)
        XCTAssertEqual(m[12], try Support.Fixtures.inches(144), accuracy: accuracy)
        XCTAssertEqual(m[13], 0, accuracy: accuracy)
        XCTAssertEqual(m[14], try Support.Fixtures.inches(-60), accuracy: accuracy)
        XCTAssertEqual(m[15], 1, accuracy: accuracy)

        let doorA = Support.apply(Support.identity, to: (try Support.Fixtures.inches(144), 0, try Support.Fixtures.inches(30)))
        let doorB = Support.apply(snapped, to: (0, 0, try Support.Fixtures.inches(90)))
        assertPoint(doorB, doorA)

        // B's interior lies beyond the shared wall at x = 144 in, while A's interior lies before it.
        let interiorB = Support.apply(snapped, to: (try Support.Fixtures.inches(72), 0, try Support.Fixtures.inches(60)))
        XCTAssertGreaterThan(interiorB.x, try Support.Fixtures.inches(144))
        XCTAssertLessThan(try Support.Fixtures.inches(72), try Support.Fixtures.inches(144))
    }

    func testRegisteredPortalMustCoincideAndFaceAcrossTheSharedOpening() throws {
        let sceneA = try Support.roomScene(sceneID: "scene.room-a", openings: [("opening.a", "wall.east")])
        let sceneB = try Support.roomScene(sceneID: "scene.room-b", openings: [("opening.b", "wall.west")])
        let snapped = try snap(sceneA: sceneA, sceneB: sceneB)
        let portal = try portal("portal-ab", "room-a", "room-b", openings: ("opening.a", "opening.b"))
        let scenes = ["room-a": sceneA, "room-b": sceneB]

        let coherent = RoomPropertySpatialGraphV1(
            rooms: [registration("room-a", Support.identity), registration("room-b", snapped)],
            portals: [portal]
        )
        XCTAssertNoThrow(try RoomPropertySpatialBinding.requireCoherentPortals(coherent, scenes: scenes))

        // A 2 cm shift breaks coincidence.
        var shiftedValues = snapped.columnMajorValues
        shiftedValues[12] += 0.02
        let shifted = RoomPropertySpatialGraphV1(
            rooms: [registration("room-a", Support.identity), registration("room-b", RoomTransform4x4(columnMajorValues: shiftedValues))],
            portals: [portal]
        )
        XCTAssertThrowsError(try RoomPropertySpatialBinding.requireCoherentPortals(shifted, scenes: scenes)) { error in
            XCTAssertEqual(error as? RoomPropertySpatialGraphError, .nonCoincidentPortal(id: "portal-ab"))
        }

        // Rotating B by 180 degrees about the door keeps the openings coincident but puts B on A's side.
        let sameSide = RoomTransform4x4(columnMajorValues: [
            -1, 0, 0, 0,
            0, 1, 0, 0,
            0, 0, -1, 0,
            try Support.Fixtures.inches(144), 0, try Support.Fixtures.inches(120), 1,
        ])
        let overlapping = RoomPropertySpatialGraphV1(
            rooms: [registration("room-a", Support.identity), registration("room-b", sameSide)],
            portals: [portal]
        )
        XCTAssertThrowsError(try RoomPropertySpatialBinding.requireCoherentPortals(overlapping, scenes: scenes)) { error in
            XCTAssertEqual(error as? RoomPropertySpatialGraphError, .nonCoincidentPortal(id: "portal-ab"))
        }

        // A portal whose far room has no scene is an orphan, even when that room is unregistered.
        XCTAssertThrowsError(try RoomPropertySpatialBinding.requireCoherentPortals(coherent, scenes: ["room-a": sceneA])) { error in
            XCTAssertEqual(error as? RoomPropertySpatialGraphError, .orphanPortal(id: "portal-ab"))
        }
    }

    func testSnapRejectsMissingOpeningsAndSingularSourceTransforms() throws {
        let sceneA = try Support.roomScene(sceneID: "scene.room-a", openings: [("opening.a", "wall.east")])
        let sceneB = try Support.roomScene(sceneID: "scene.room-b", openings: [("opening.b", "wall.west")])

        XCTAssertThrowsError(try RoomPropertyPortalSnapper.snapTarget(
            sourceRoomProjectID: "room-a",
            sourceRoomToProperty: Support.identity,
            sourceScene: sceneA,
            sourceOpeningID: Support.identifier("opening.a"),
            targetScene: sceneB,
            targetOpeningID: Support.identifier("opening.missing")
        )) { error in
            XCTAssertEqual(error as? RoomPropertySpatialGraphError, .missingOpening(openingID: "opening.missing"))
        }

        XCTAssertThrowsError(try RoomPropertyPortalSnapper.snapTarget(
            sourceRoomProjectID: "room-a",
            sourceRoomToProperty: RoomTransform4x4(columnMajorValues: [Double](repeating: 0, count: 15) + [1]),
            sourceScene: sceneA,
            sourceOpeningID: Support.identifier("opening.a"),
            targetScene: sceneB,
            targetOpeningID: Support.identifier("opening.b")
        )) { error in
            XCTAssertEqual(error as? RoomPropertySpatialGraphError, .singularTransform(roomProjectID: "room-a"))
        }
    }

    // MARK: Helpers

    private func registration(
        _ roomProjectID: String,
        _ transform: RoomTransform4x4
    ) -> RoomPropertyRoomRegistration {
        RoomPropertyRoomRegistration(
            roomProjectID: roomProjectID,
            headRevisionID: "revision-\(roomProjectID)",
            sceneSHA256: Support.digestPlaceholder,
            roomToProperty: transform
        )
    }

    private func portal(
        _ id: String,
        _ first: String,
        _ second: String,
        openings: (String, String) = ("", "")
    ) throws -> RoomPropertyPortalRecord {
        let firstOpening = openings.0.isEmpty ? "opening.\(id).first" : openings.0
        let secondOpening = openings.1.isEmpty ? "opening.\(id).second" : openings.1
        return RoomPropertyPortalRecord(
            id: id,
            firstRoomProjectID: first,
            firstOpeningID: try Support.identifier(firstOpening),
            secondRoomProjectID: second,
            secondOpeningID: try Support.identifier(secondOpening)
        )
    }

    private func chainGraph(cycle: Bool = false) throws -> RoomPropertySpatialGraphV1 {
        var portals = [try portal("portal-ab", "room-a", "room-b"), try portal("portal-bc", "room-b", "room-c")]
        if cycle {
            portals.append(try portal("portal-ca", "room-c", "room-a"))
        }
        return RoomPropertySpatialGraphV1(
            rooms: [
                registration("room-a", transformA),
                registration("room-b", transformB),
                registration("room-c", transformC),
            ],
            portals: portals
        )
    }

    private func snap(sceneA: RoomArchitecturalScene, sceneB: RoomArchitecturalScene) throws -> RoomTransform4x4 {
        try RoomPropertyPortalSnapper.snapTarget(
            sourceRoomProjectID: "room-a",
            sourceRoomToProperty: Support.identity,
            sourceScene: sceneA,
            sourceOpeningID: Support.identifier("opening.a"),
            targetScene: sceneB,
            targetOpeningID: Support.identifier("opening.b")
        )
    }

    private func expectGraphError(
        _ expected: RoomPropertySpatialGraphError,
        rooms: [RoomPropertyRoomRegistration],
        portals: [RoomPropertyPortalRecord] = [],
        members: [String],
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let graph = RoomPropertySpatialGraphV1(rooms: rooms, portals: portals)
        XCTAssertThrowsError(try graph.validate(memberRoomProjectIDs: members), file: file, line: line) { error in
            XCTAssertEqual(error as? RoomPropertySpatialGraphError, expected, file: file, line: line)
        }
    }

    private func XCTAssertInvalidValue(_ error: Error, file: StaticString = #filePath, line: UInt = #line) {
        guard case .invalidValue = error as? RoomPropertySpatialGraphError else {
            return XCTFail("Expected invalidValue, got \(error).", file: file, line: line)
        }
    }

    private func assertPoint(
        _ actual: Support.Point,
        _ expected: Support.Point,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(actual.x, expected.x, accuracy: accuracy, file: file, line: line)
        XCTAssertEqual(actual.y, expected.y, accuracy: accuracy, file: file, line: line)
        XCTAssertEqual(actual.z, expected.z, accuracy: accuracy, file: file, line: line)
    }
}
