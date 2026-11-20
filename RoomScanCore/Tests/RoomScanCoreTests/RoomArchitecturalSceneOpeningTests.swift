import Foundation
import XCTest
@testable import RoomScanCore

final class RoomArchitecturalSceneOpeningTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures

    // MARK: - Parameter preservation

    func testEveryOpeningKindRoundTripsItsParameters() throws {
        let cases: [(name: String, width: Double, sill: Double, head: Double, ledge: Double, kind: RoomWallOpeningKind)] = [
            ("opening.single", 36, 0, 84, 0, try singleDoor(frame: .wood, side: .rightHand, direction: .outOfRoom)),
            ("opening.double", 72, 0, 84, 0, try doubleDoor(frame: .glass)),
            ("opening.storefront", 96, 0, 96, 0, try storefront(glazing: .frosted, mullionInches: 36, transomInches: 84)),
            ("opening.rx.counseling", 36, 42, 84, 1, try rxPassThrough(role: .counseling, glazing: .clear)),
            ("opening.rx.drop-off", 36, 42, 84, 1, try rxPassThrough(role: .dropOff, glazing: .security)),
            ("opening.drive-thru", 36, 36, 84, 0, try driveThru(glazing: .security)),
            ("opening.portal", 36, 0, 84, 0, try portal(casingInches: 3.5))
        ]

        for item in cases {
            let opening = try Fixtures.opening(
                item.name,
                host: "wall.host",
                offsetInches: 12,
                widthInches: item.width,
                sillInches: item.sill,
                headInches: item.head,
                ledgeInches: item.ledge,
                kind: item.kind
            )
            let scene = try hostScene(openings: [opening])
            let decoded = try RoomArchitecturalSceneCodec.decode(RoomArchitecturalSceneCodec.encode(scene))

            XCTAssertEqual(decoded.wallOpenings, [opening], item.name)
            XCTAssertEqual(decoded.wallOpenings.first?.kind, item.kind, item.name)
            XCTAssertEqual(decoded.wallOpenings.first?.startOffsetMeters, try Fixtures.inches(12), item.name)
            XCTAssertEqual(decoded.wallOpenings.first?.ledgeDepthMeters, try Fixtures.inches(item.ledge), item.name)
        }
    }

    func testStorefrontAndRxParametersSurviveTheirExactValues() throws {
        let storefront = try Fixtures.opening(
            "opening.storefront",
            host: "wall.host",
            offsetInches: 12,
            widthInches: 96,
            headInches: 96,
            kind: try self.storefront(glazing: .security, mullionInches: 36, transomInches: 84)
        )
        let decoded = try RoomArchitecturalSceneCodec.decode(
            RoomArchitecturalSceneCodec.encode(hostScene(openings: [storefront]))
        )
        guard case let .storefront(parameters) = try XCTUnwrap(decoded.wallOpenings.first).kind else {
            return XCTFail("storefront kind was not preserved")
        }
        XCTAssertEqual(parameters.mullionSpacingMeters, 0.9144)
        XCTAssertEqual(parameters.transomHeightMeters, try Fixtures.inches(84))
        XCTAssertEqual(parameters.glazing, .security)
        XCTAssertEqual(parameters.frame, .aluminumStorefront)
    }

    // MARK: - Hosting across wall edits

    func testOpeningsStayHostedWhenTheWallMovesAndRejectWhenShortenedPastTheOpening() throws {
        let door = try Fixtures.opening(
            "opening.door",
            host: "wall.host",
            offsetInches: 12,
            widthInches: 36,
            headInches: 84,
            kind: try singleDoor()
        )
        let original = try hostScene(lengthInches: 144, openings: [door])
        let moved = try hostScene(lengthInches: 168, openings: [door])

        XCTAssertEqual(moved.wallOpenings.first?.hostWallID, original.wallOpenings.first?.hostWallID)
        XCTAssertEqual(moved.wallOpenings.first?.startOffsetMeters, original.wallOpenings.first?.startOffsetMeters)
        XCTAssertEqual(moved.wallOpenings.first?.widthMeters, original.wallOpenings.first?.widthMeters)

        expectInvalid("wallOpenings[opening.door]", .openingOutsideHost) {
            try hostScene(lengthInches: 40, openings: [door])
        }
    }

    func testOpeningThatCrossesASplitPointIsRejectedUntilItIsRehosted() throws {
        // A 144 in wall split at 60 in leaves a 60 in piece. A door at 40 in that is 36 in wide
        // now runs past the end of the piece it still references.
        let staleDoor = try Fixtures.opening(
            "opening.door",
            host: "wall.host.a",
            offsetInches: 40,
            widthInches: 36,
            kind: try singleDoor()
        )
        let nodes = try [
            Fixtures.node("node.a", 0, 0),
            Fixtures.node("node.mid", 60, 0),
            Fixtures.node("node.b", 144, 0)
        ]
        let walls = try [
            Fixtures.wall("wall.host.a", from: "node.a", to: "node.mid"),
            Fixtures.wall("wall.host.b", from: "node.mid", to: "node.b")
        ]
        expectInvalid("wallOpenings[opening.door]", .openingOutsideHost) {
            try Fixtures.makeScene(floorNodes: nodes, walls: walls, wallOpenings: [staleDoor])
        }

        let rehosted = try Fixtures.opening(
            "opening.door",
            host: "wall.host.b",
            offsetInches: 12,
            widthInches: 36,
            kind: try singleDoor()
        )
        XCTAssertNoThrow(try Fixtures.makeScene(floorNodes: nodes, walls: walls, wallOpenings: [rehosted]))
    }

    // MARK: - Invalid hosts

    func testMissingHostFailsClosedAsDanglingReference() throws {
        let orphan = try Fixtures.opening(
            "opening.orphan",
            host: "wall.missing",
            offsetInches: 12,
            widthInches: 36,
            kind: try singleDoor()
        )
        expectSceneError(.danglingReference(path: "wallOpenings[opening.orphan].hostWallID", identifier: "wall.missing")) {
            try hostScene(openings: [orphan])
        }
    }

    func testHostThatIsNotAWallFailsClosedAsWrongReferenceKind() throws {
        let nodeHost = try Fixtures.opening(
            "opening.node-host",
            host: "node.a",
            offsetInches: 12,
            widthInches: 36,
            kind: try singleDoor()
        )
        expectSceneError(.wrongReferenceKind(path: "wallOpenings[opening.node-host].hostWallID", identifier: "node.a")) {
            try hostScene(openings: [nodeHost])
        }

        let slabHost = try Fixtures.opening(
            "opening.slab-host",
            host: "slab.floor",
            offsetInches: 12,
            widthInches: 36,
            kind: try singleDoor()
        )
        let slab = try Fixtures.slab(
            "slab.floor",
            footprint: RoomArchitecturalFootprint(polygonCorners: Fixtures.rectangle(widthInches: 144, depthInches: 120))
        )
        expectSceneError(.wrongReferenceKind(path: "wallOpenings[opening.slab-host].hostWallID", identifier: "slab.floor")) {
            try hostScene(openings: [slabHost], extraSlabs: [slab])
        }
    }

    // MARK: - Invalid placement and parameters

    func testOutOfHostAndInvertedPlacementsFailClosed() throws {
        let door = try singleDoor()

        expectInvalid("wallOpenings[opening.bad]", .openingOutsideHost) {
            try hostScene(openings: [try Fixtures.opening("opening.bad", host: "wall.host", offsetInches: -6, widthInches: 36, kind: door)])
        }
        expectInvalid("wallOpenings[opening.bad]", .openingOutsideHost) {
            try hostScene(openings: [try Fixtures.opening("opening.bad", host: "wall.host", offsetInches: 120, widthInches: 36, kind: door)])
        }
        expectInvalid("wallOpenings[opening.bad].widthMeters", .nonPositiveValue) {
            try hostScene(openings: [try Fixtures.opening("opening.bad", host: "wall.host", offsetInches: 12, widthInches: 0, kind: door)])
        }
        expectInvalid("wallOpenings[opening.bad].sillHeightMeters", .openingSillInvalid) {
            try hostScene(openings: [try Fixtures.opening("opening.bad", host: "wall.host", offsetInches: 12, widthInches: 36, sillInches: 36, headInches: 84, kind: try storefront(transomInches: nil))])
        }
        expectInvalid("wallOpenings[opening.bad].sillHeightMeters", .openingSillInvalid) {
            try hostScene(openings: [try Fixtures.opening("opening.bad", host: "wall.host", offsetInches: 12, widthInches: 96, sillInches: -6, headInches: 96, kind: try storefront(transomInches: nil))])
        }
        expectInvalid("wallOpenings[opening.bad].headHeightMeters", .openingHeadInvalid) {
            try hostScene(openings: [try Fixtures.opening("opening.bad", host: "wall.host", offsetInches: 12, widthInches: 36, sillInches: 36, headInches: 36, kind: try rxPassThrough(role: .pickUp, glazing: .clear))])
        }
        expectInvalid("wallOpenings[opening.bad].headHeightMeters", .openingHeadInvalid) {
            try hostScene(openings: [try Fixtures.opening("opening.bad", host: "wall.host", offsetInches: 12, widthInches: 36, headInches: 100, kind: door)])
        }
        expectInvalid("wallOpenings[opening.bad].ledgeDepthMeters", .negativeValue) {
            try hostScene(openings: [try Fixtures.opening("opening.bad", host: "wall.host", offsetInches: 12, widthInches: 36, ledgeInches: -1, kind: door)])
        }
    }

    func testNonFiniteOpeningPlacementFailsClosed() throws {
        let opening = RoomWallOpening(
            id: try Fixtures.identifier("opening.nan"),
            hostWallID: try Fixtures.identifier("wall.host"),
            startOffsetMeters: .nan,
            widthMeters: try Fixtures.inches(36),
            sillHeightMeters: 0,
            headHeightMeters: try Fixtures.inches(84),
            ledgeDepthMeters: 0,
            kind: try singleDoor()
        )
        expectInvalid("wallOpenings[opening.nan].startOffsetMeters", .nonFiniteValue) {
            try hostScene(openings: [opening])
        }
    }

    func testDoorsSitOnTheFloorAndUseExactNinetyDegreeSwings() throws {
        expectInvalid("wallOpenings[opening.door].sillHeightMeters", .doorSillNotAtFloor) {
            try hostScene(openings: [try Fixtures.opening("opening.door", host: "wall.host", offsetInches: 12, widthInches: 36, sillInches: 6, kind: try singleDoor())])
        }
        expectInvalid("wallOpenings[opening.door].kind.swing", .doorSwingInvalid) {
            try hostScene(openings: [try Fixtures.opening("opening.door", host: "wall.host", offsetInches: 12, widthInches: 36, kind: try singleDoor(side: .doubleLeaf))])
        }
        expectInvalid("wallOpenings[opening.door].kind.swing", .doorSwingInvalid) {
            try hostScene(openings: [try Fixtures.opening("opening.door", host: "wall.host", offsetInches: 12, widthInches: 36, kind: try singleDoor(arc: 45))])
        }
        expectInvalid("wallOpenings[opening.door].kind.swing.arcDegrees", .nonFiniteValue) {
            try hostScene(openings: [try Fixtures.opening("opening.door", host: "wall.host", offsetInches: 12, widthInches: 36, kind: try singleDoor(arc: .nan))])
        }
        expectInvalid("wallOpenings[opening.door].kind.swing.arcDegrees", .nonFiniteValue) {
            try hostScene(openings: [try Fixtures.opening("opening.door", host: "wall.host", offsetInches: 12, widthInches: 36, kind: try singleDoor(arc: .infinity))])
        }
        expectInvalid("wallOpenings[opening.door].kind.frame", .frameNotAllowed) {
            try hostScene(openings: [try Fixtures.opening("opening.door", host: "wall.host", offsetInches: 12, widthInches: 36, kind: try singleDoor(frame: .aluminumStorefront))])
        }

        expectInvalid("wallOpenings[opening.pair].kind.swing", .doorSwingInvalid) {
            try hostScene(openings: [try Fixtures.opening("opening.pair", host: "wall.host", offsetInches: 12, widthInches: 72, kind: try doubleDoor(side: .leftHand))])
        }
        expectInvalid("wallOpenings[opening.pair].sillHeightMeters", .doorSillNotAtFloor) {
            try hostScene(openings: [try Fixtures.opening("opening.pair", host: "wall.host", offsetInches: 12, widthInches: 72, sillInches: 6, kind: try doubleDoor())])
        }
    }

    func testStorefrontMullionsAndTransomsStayInsideTheGlazing() throws {
        expectInvalid("wallOpenings[opening.glass].kind.frame", .frameNotAllowed) {
            try hostScene(openings: [try Fixtures.opening("opening.glass", host: "wall.host", offsetInches: 12, widthInches: 96, headInches: 96, kind: try storefront(frame: .hollowMetal, transomInches: nil))])
        }
        expectInvalid("wallOpenings[opening.glass].kind.mullionSpacingMeters", .storefrontMullionInvalid) {
            try hostScene(openings: [try Fixtures.opening("opening.glass", host: "wall.host", offsetInches: 12, widthInches: 96, headInches: 96, kind: try storefront(mullionInches: 0, transomInches: nil))])
        }
        expectInvalid("wallOpenings[opening.glass].kind.mullionSpacingMeters", .storefrontMullionInvalid) {
            try hostScene(openings: [try Fixtures.opening("opening.glass", host: "wall.host", offsetInches: 12, widthInches: 96, headInches: 96, kind: try storefront(mullionInches: 120, transomInches: nil))])
        }
        expectInvalid("wallOpenings[opening.glass].kind.transomHeightMeters", .transomOutOfRange) {
            try hostScene(openings: [try Fixtures.opening("opening.glass", host: "wall.host", offsetInches: 12, widthInches: 96, headInches: 96, kind: try storefront(transomInches: 0))])
        }
        expectInvalid("wallOpenings[opening.glass].kind.transomHeightMeters", .transomOutOfRange) {
            try hostScene(openings: [try Fixtures.opening("opening.glass", host: "wall.host", offsetInches: 12, widthInches: 96, headInches: 96, kind: try storefront(transomInches: 96))])
        }
    }

    func testCasedPortalCasingCannotBeNegative() throws {
        expectInvalid("wallOpenings[opening.portal].kind.casingWidthMeters", .negativeValue) {
            try hostScene(openings: [try Fixtures.opening("opening.portal", host: "wall.host", offsetInches: 12, widthInches: 36, kind: try portal(casingInches: -1))])
        }
    }

    // MARK: - Overlap

    func testOpeningsThatOverlapInBothDirectionsFailClosed() throws {
        let first = try Fixtures.opening("opening.a", host: "wall.host", offsetInches: 12, widthInches: 36, kind: try singleDoor())
        let second = try Fixtures.opening("opening.b", host: "wall.host", offsetInches: 36, widthInches: 36, headInches: 84, kind: try singleDoor())
        expectInvalid("wallOpenings[opening.b]", .openingOverlapsOpening) {
            try hostScene(openings: [first, second])
        }
    }

    func testStackedAndSideBySideOpeningsOnOneWallAreAccepted() throws {
        let door = try Fixtures.opening("opening.door", host: "wall.host", offsetInches: 12, widthInches: 36, headInches: 84, kind: try singleDoor())
        let transom = try Fixtures.opening(
            "opening.transom",
            host: "wall.host",
            offsetInches: 12,
            widthInches: 36,
            sillInches: 84,
            headInches: 96,
            kind: try rxPassThrough(role: .counseling, glazing: .clear)
        )
        let sideBySide = try Fixtures.opening(
            "opening.window",
            host: "wall.host",
            offsetInches: 60,
            widthInches: 36,
            sillInches: 36,
            headInches: 84,
            kind: try driveThru(glazing: .clear)
        )
        let scene = try hostScene(openings: [door, transom, sideBySide])
        XCTAssertEqual(scene.wallOpenings.map(\.id.rawValue), ["opening.door", "opening.transom", "opening.window"])
    }

    // MARK: - Helpers

    private func singleDoor(
        frame: RoomOpeningFrame = .hollowMetal,
        side: RoomDoorSwingSide = .leftHand,
        direction: RoomDoorSwingDirection = .intoRoom,
        arc: Double = 90
    ) throws -> RoomWallOpeningKind {
        .singleSwingDoor(
            RoomDoorSpecification(
                frame: frame,
                swing: RoomDoorSwing(side: side, direction: direction, arcDegrees: arc)
            )
        )
    }

    private func doubleDoor(
        frame: RoomOpeningFrame = .hollowMetal,
        side: RoomDoorSwingSide = .doubleLeaf
    ) throws -> RoomWallOpeningKind {
        .doubleSwingDoor(
            RoomDoorSpecification(
                frame: frame,
                swing: RoomDoorSwing(side: side, direction: .intoRoom, arcDegrees: 90)
            )
        )
    }

    private func storefront(
        frame: RoomOpeningFrame = .aluminumStorefront,
        glazing: RoomOpeningGlazing = .clear,
        mullionInches: Double = 36,
        transomInches: Double? = 84
    ) throws -> RoomWallOpeningKind {
        .storefront(
            RoomStorefrontSpecification(
                frame: frame,
                glazing: glazing,
                mullionSpacingMeters: try Fixtures.inches(mullionInches),
                transomHeightMeters: try transomInches.map { try Fixtures.inches($0) }
            )
        )
    }

    private func rxPassThrough(role: RoomRxPassThroughRole, glazing: RoomOpeningGlazing) throws -> RoomWallOpeningKind {
        .rxPassThrough(RoomRxPassThroughSpecification(role: role, glazing: glazing))
    }

    private func driveThru(glazing: RoomOpeningGlazing) throws -> RoomWallOpeningKind {
        .driveThruWindow(RoomDriveThruWindowSpecification(glazing: glazing))
    }

    private func portal(casingInches: Double) throws -> RoomWallOpeningKind {
        .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: try Fixtures.inches(casingInches)))
    }

    /// A single 144 in wall from `node.a` to `node.b` named `wall.host`, optionally extended.
    private func hostScene(
        lengthInches: Double = 144,
        heightInches: Double = 96,
        openings: [RoomWallOpening],
        extraSlabs: [RoomArchitecturalSlab] = []
    ) throws -> RoomArchitecturalScene {
        try Fixtures.makeScene(
            floorNodes: [
                Fixtures.node("node.a", 0, 0),
                Fixtures.node("node.b", lengthInches, 0)
            ],
            walls: [
                Fixtures.wall("wall.host", from: "node.a", to: "node.b", heightInches: heightInches)
            ],
            wallOpenings: openings,
            slabs: extraSlabs
        )
    }
}
