import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-005 and the ceiling/soffit half of VAL-CORE-004: every opening kind stays hosted
/// through split and move edits, invalid placements fail closed, and BIM families edit by ID.
final class RoomArchitecturalOpeningEditingTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures
    private typealias Editor = RoomArchitecturalSceneEditor

    private func id(_ value: String) throws -> RoomArchitecturalIdentifier {
        try Fixtures.identifier(value)
    }

    private func door(_ name: String, host: String = "wall.long", offset: Double, width: Double = 36) throws -> RoomWallOpening {
        try Fixtures.opening(
            name,
            host: host,
            offsetInches: offset,
            widthInches: width,
            kind: .singleSwingDoor(
                RoomDoorSpecification(
                    frame: .hollowMetal,
                    swing: RoomDoorSwing(side: .leftHand, direction: .intoRoom, arcDegrees: 90)
                )
            )
        )
    }

    /// A 40 ft north wall, 8 ft high, carrying the supplied openings.
    private func longWallScene(openings: [RoomWallOpening] = []) throws -> RoomArchitecturalScene {
        try Fixtures.makeScene(
            floorNodes: [Fixtures.node("node.w", 0, 0), Fixtures.node("node.e", 480, 0)],
            walls: [
                Fixtures.wall(
                    "wall.long",
                    from: "node.w",
                    to: "node.e",
                    heightInches: 96,
                    thicknessInches: 4.75,
                    coveBase: Fixtures.coveBase()
                ),
            ],
            wallOpenings: openings
        )
    }

    /// One opening of each declared kind, placed without overlap on the 40 ft wall.
    private func everyOpeningKind() throws -> [RoomWallOpening] {
        [
            try Fixtures.opening(
                "opening.single",
                host: "wall.long",
                offsetInches: 0,
                widthInches: 36,
                headInches: 84,
                kind: .singleSwingDoor(
                    RoomDoorSpecification(
                        frame: .hollowMetal,
                        swing: RoomDoorSwing(side: .leftHand, direction: .intoRoom, arcDegrees: 90)
                    )
                )
            ),
            try Fixtures.opening(
                "opening.double",
                host: "wall.long",
                offsetInches: 48,
                widthInches: 60,
                headInches: 84,
                kind: .doubleSwingDoor(
                    RoomDoorSpecification(
                        frame: .wood,
                        swing: RoomDoorSwing(side: .doubleLeaf, direction: .outOfRoom, arcDegrees: 90)
                    )
                )
            ),
            try Fixtures.opening(
                "opening.storefront",
                host: "wall.long",
                offsetInches: 120,
                widthInches: 120,
                headInches: 96,
                ledgeInches: 2,
                kind: .storefront(
                    RoomStorefrontSpecification(
                        frame: .aluminumStorefront,
                        glazing: .security,
                        mullionSpacingMeters: try Fixtures.inches(36),
                        transomHeightMeters: try Fixtures.inches(72)
                    )
                )
            ),
            try Fixtures.opening(
                "opening.rx",
                host: "wall.long",
                offsetInches: 252,
                widthInches: 36,
                sillInches: 36,
                headInches: 60,
                ledgeInches: 4,
                kind: .rxPassThrough(RoomRxPassThroughSpecification(role: .counseling, glazing: .frosted))
            ),
            try Fixtures.opening(
                "opening.drive",
                host: "wall.long",
                offsetInches: 300,
                widthInches: 36,
                sillInches: 36,
                headInches: 72,
                kind: .driveThruWindow(RoomDriveThruWindowSpecification(glazing: .clear))
            ),
            try Fixtures.opening(
                "opening.portal",
                host: "wall.long",
                offsetInches: 348,
                widthInches: 24,
                headInches: 84,
                kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: try Fixtures.inches(4)))
            ),
        ]
    }

    // MARK: Parameter matrix

    func testEveryOpeningKindRoundTripsItsParametersThroughTheSceneCodec() throws {
        let openings = try everyOpeningKind()
        let scene = try longWallScene(openings: openings)
        let encoded = try RoomArchitecturalSceneCodec.encode(scene)
        let decoded = try RoomArchitecturalSceneCodec.decode(encoded)
        XCTAssertEqual(decoded, scene)
        XCTAssertEqual(try RoomArchitecturalSceneCodec.encode(decoded), encoded)
        XCTAssertEqual(decoded.wallOpenings.count, 6)
        for opening in decoded.wallOpenings {
            print(
                "OPENING id=\(opening.id.rawValue) host=\(opening.hostWallID.rawValue) "
                    + "offset=\(opening.startOffsetMeters) width=\(opening.widthMeters) "
                    + "sill=\(opening.sillHeightMeters) head=\(opening.headHeightMeters) ledge=\(opening.ledgeDepthMeters)"
            )
        }
        let storefront = try XCTUnwrap(decoded.wallOpenings.first { $0.id.rawValue == "opening.storefront" })
        guard case let .storefront(specification) = storefront.kind else {
            return XCTFail("Storefront kind did not survive the round trip.")
        }
        XCTAssertEqual(specification.glazing, .security)
        XCTAssertEqual(specification.mullionSpacingMeters, try Fixtures.inches(36))
        XCTAssertEqual(specification.transomHeightMeters, try Fixtures.inches(72))
        let rx = try XCTUnwrap(decoded.wallOpenings.first { $0.id.rawValue == "opening.rx" })
        guard case let .rxPassThrough(rxSpecification) = rx.kind else {
            return XCTFail("Rx kind did not survive the round trip.")
        }
        XCTAssertEqual(rxSpecification.role, .counseling)
        XCTAssertEqual(rxSpecification.glazing, .frosted)
        XCTAssertEqual(rx.sillHeightMeters, try Fixtures.inches(36))
        XCTAssertEqual(rx.ledgeDepthMeters, try Fixtures.inches(4))
    }

    // MARK: Hosting through split and move

    func testEveryHostedOpeningFollowsItsWallThroughSplitAndMoveEdits() throws {
        let scene = try longWallScene(openings: try everyOpeningKind())
        let split = try Editor.splitWall(
            id: id("wall.long"),
            atFraction: 0.5,
            newNodeID: id("node.mid"),
            newWallID: id("wall.long.east"),
            in: scene
        )
        // The cut is at 240 inches. The storefront ends exactly at the cut and stays west.
        let expectedHosts: [String: (host: String, offset: Double)] = [
            "opening.single": ("wall.long", 0),
            "opening.double": ("wall.long", 48),
            "opening.storefront": ("wall.long", 120),
            "opening.rx": ("wall.long.east", 12),
            "opening.drive": ("wall.long.east", 60),
            "opening.portal": ("wall.long.east", 108),
        ]
        for opening in split.wallOpenings {
            let expected = try XCTUnwrap(expectedHosts[opening.id.rawValue])
            XCTAssertEqual(opening.hostWallID.rawValue, expected.host, opening.id.rawValue)
            XCTAssertEqual(opening.startOffsetMeters, try Fixtures.inches(expected.offset), accuracy: 1e-12, opening.id.rawValue)
        }
        print(
            "SPLIT_HOSTS "
                + split.wallOpenings.map { "\($0.id.rawValue)->\($0.hostWallID.rawValue)@\($0.startOffsetMeters)" }
                    .joined(separator: " ")
        )

        // Moving the far end changes the host length but keeps every opening on the same wall.
        let moved = try Editor.moveFloorNode(id: id("node.e"), to: Fixtures.point(500, 0), in: scene)
        XCTAssertEqual(moved.wallOpenings, scene.wallOpenings, "Hosted openings keep their identity and offsets.")
    }

    func testOpeningsCannotOutliveOrStraddleTheirHostOrCrossOtherOpenings() throws {
        let base = try longWallScene(openings: [door("door.one", offset: 0)])

        // Orphan: the host wall does not exist.
        XCTAssertThrowsError(try Editor.setOpening(door("door.orphan", host: "wall.missing", offset: 100), in: base))

        // Out of host: the opening runs past the 40 ft wall.
        expectReason(.openingOutsideHost) {
            try Editor.setOpening(door("door.long", offset: 470), in: base)
        }
        // Negative offset: the opening starts before the first node.
        expectReason(.openingOutsideHost) {
            try Editor.setOpening(door("door.negative", offset: -1), in: base)
        }
        // Overlap with the existing door on the same wall.
        expectReason(.openingOverlapsOpening) {
            try Editor.setOpening(door("door.overlap", offset: 24), in: base)
        }
        // Overlap is about vertical span too: stacked openings may share a horizontal span.
        let stacked = try Fixtures.opening(
            "window.stacked",
            host: "wall.long",
            offsetInches: 0,
            widthInches: 36,
            sillInches: 84,
            headInches: 96,
            kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: 0))
        )
        XCTAssertNoThrow(try Editor.setOpening(stacked, in: base))
    }

    func testOpeningHeightsAndKindRulesFailClosed() throws {
        let base = try longWallScene()
        expectReason(.openingHeadInvalid) {
            // Inverted: the head is below the sill.
            try Editor.setOpening(
                try Fixtures.opening(
                    "window.inverted",
                    host: "wall.long",
                    offsetInches: 0,
                    widthInches: 36,
                    sillInches: 60,
                    headInches: 36,
                    kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: 0))
                ),
                in: base
            )
        }
        expectReason(.openingHeadInvalid) {
            // The head is above the 8 ft wall.
            try Editor.setOpening(
                try Fixtures.opening(
                    "window.tall",
                    host: "wall.long",
                    offsetInches: 0,
                    widthInches: 36,
                    sillInches: 36,
                    headInches: 120,
                    kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: 0))
                ),
                in: base
            )
        }
        expectReason(.doorSillNotAtFloor) {
            try Editor.setOpening(
                try Fixtures.opening(
                    "door.raised",
                    host: "wall.long",
                    offsetInches: 0,
                    widthInches: 36,
                    sillInches: 6,
                    headInches: 84,
                    kind: .singleSwingDoor(
                        RoomDoorSpecification(
                            frame: .hollowMetal,
                            swing: RoomDoorSwing(side: .leftHand, direction: .intoRoom, arcDegrees: 90)
                        )
                    )
                ),
                in: base
            )
        }
        expectReason(.frameNotAllowed) {
            try Editor.setOpening(
                try Fixtures.opening(
                    "storefront.wood",
                    host: "wall.long",
                    offsetInches: 0,
                    widthInches: 96,
                    headInches: 84,
                    kind: .storefront(
                        RoomStorefrontSpecification(
                            frame: .wood,
                            glazing: .clear,
                            mullionSpacingMeters: try Fixtures.inches(24),
                            transomHeightMeters: nil
                        )
                    )
                ),
                in: base
            )
        }
        expectReason(.doorSwingInvalid) {
            try Editor.setOpening(
                try Fixtures.opening(
                    "door.swing",
                    host: "wall.long",
                    offsetInches: 0,
                    widthInches: 36,
                    headInches: 84,
                    kind: .singleSwingDoor(
                        RoomDoorSpecification(
                            frame: .hollowMetal,
                            swing: RoomDoorSwing(side: .leftHand, direction: .intoRoom, arcDegrees: 180)
                        )
                    )
                ),
                in: base
            )
        }
        expectReason(.storefrontMullionInvalid) {
            try Editor.setOpening(
                try Fixtures.opening(
                    "storefront.mullion",
                    host: "wall.long",
                    offsetInches: 0,
                    widthInches: 48,
                    headInches: 84,
                    kind: .storefront(
                        RoomStorefrontSpecification(
                            frame: .aluminumStorefront,
                            glazing: .clear,
                            mullionSpacingMeters: try Fixtures.inches(60),
                            transomHeightMeters: nil
                        )
                    )
                ),
                in: base
            )
        }
        expectReason(.transomOutOfRange) {
            try Editor.setOpening(
                try Fixtures.opening(
                    "storefront.transom",
                    host: "wall.long",
                    offsetInches: 0,
                    widthInches: 96,
                    headInches: 84,
                    kind: .storefront(
                        RoomStorefrontSpecification(
                            frame: .aluminumStorefront,
                            glazing: .clear,
                            mullionSpacingMeters: try Fixtures.inches(24),
                            transomHeightMeters: try Fixtures.inches(84)
                        )
                    )
                ),
                in: base
            )
        }
    }

    func testOpeningAddMoveResizeAndDeleteEditByIdentifier() throws {
        var scene = try longWallScene()
        scene = try Editor.setOpening(try door("door.main", offset: 12), in: scene)
        XCTAssertEqual(scene.wallOpenings.map(\.id.rawValue), ["door.main"])

        scene = try Editor.setOpening(try door("door.main", offset: 96), in: scene)
        XCTAssertEqual(scene.wallOpenings.count, 1, "Setting an existing identifier replaces it.")
        XCTAssertEqual(scene.wallOpenings[0].startOffsetMeters, try Fixtures.inches(96))

        scene = try Editor.setOpening(try door("door.main", offset: 96, width: 48), in: scene)
        XCTAssertEqual(scene.wallOpenings[0].widthMeters, try Fixtures.inches(48))

        scene = try Editor.removeOpening(id: id("door.main"), in: scene)
        XCTAssertEqual(scene.wallOpenings, [])
        expectSceneError(.danglingReference(path: "wallOpenings", identifier: "door.main")) {
            try Editor.removeOpening(id: id("door.main"), in: scene)
        }
    }

    // MARK: Ceilings and soffits

    func testCeilingEditsValidateExactActPitchAndElevation() throws {
        let scene = try longWallScene()
        let footprint = RoomArchitecturalFootprint(polygonCorners: try Fixtures.rectangle(widthInches: 480, depthInches: 120))
        let act = try RoomArchitecturalCeiling(
            id: id("ceiling.act"),
            variant: .actTwoByFour,
            footprint: footprint,
            elevationMeters: try Fixtures.inches(96),
            gridPitch: .twoByFour,
            materialID: id(Fixtures.finishMaterial)
        )
        let withAct = try Editor.setCeiling(act, in: scene)
        XCTAssertEqual(withAct.ceilings.map(\.id.rawValue), ["ceiling.act"])
        XCTAssertEqual(withAct.ceilings[0].gridPitch, RoomArchitecturalCeilingGridPitch.twoByFour)

        expectReason(.ceilingPitchMismatch) {
            try Editor.setCeiling(
                try RoomArchitecturalCeiling(
                    id: self.id("ceiling.bad"),
                    variant: .actTwoByFour,
                    footprint: footprint,
                    elevationMeters: try Fixtures.inches(96),
                    gridPitch: .twoByTwo,
                    materialID: self.id(Fixtures.finishMaterial)
                ),
                in: scene
            )
        }
        expectReason(.ceilingPitchMismatch) {
            try Editor.setCeiling(
                try RoomArchitecturalCeiling(
                    id: self.id("ceiling.drywall"),
                    variant: .flatDrywall,
                    footprint: footprint,
                    elevationMeters: try Fixtures.inches(96),
                    gridPitch: .twoByTwo,
                    materialID: self.id(Fixtures.finishMaterial)
                ),
                in: scene
            )
        }
        expectReason(.nonPositiveValue) {
            try Editor.setCeiling(
                try RoomArchitecturalCeiling(
                    id: self.id("ceiling.ground"),
                    variant: .flatDrywall,
                    footprint: footprint,
                    elevationMeters: 0,
                    gridPitch: nil,
                    materialID: self.id(Fixtures.finishMaterial)
                ),
                in: scene
            )
        }
        // A symmetric bowtie has zero area and reports as degenerate, so this figure has real area
        // and crosses itself between its first and third edges.
        let selfIntersecting = RoomArchitecturalFootprint(
            polygonCorners: try Fixtures.points([(0, 0), (480, 120), (480, 0), (0, 60)])
        )
        expectReason(.polygonSelfIntersecting) {
            try Editor.setCeiling(
                try RoomArchitecturalCeiling(
                    id: self.id("ceiling.bowtie"),
                    variant: .flatDrywall,
                    footprint: selfIntersecting,
                    elevationMeters: try Fixtures.inches(96),
                    gridPitch: nil,
                    materialID: self.id(Fixtures.finishMaterial)
                ),
                in: scene
            )
        }

        // Resize by replacing the footprint; the exact pitch and identifier survive.
        let resized = try Editor.setCeiling(
            try RoomArchitecturalCeiling(
                id: id("ceiling.act"),
                variant: .actTwoByFour,
                footprint: RoomArchitecturalFootprint(polygonCorners: try Fixtures.rectangle(widthInches: 240, depthInches: 120)),
                elevationMeters: try Fixtures.inches(96),
                gridPitch: .twoByFour,
                materialID: id(Fixtures.finishMaterial)
            ),
            in: withAct
        )
        XCTAssertEqual(resized.ceilings.count, 1)
        XCTAssertEqual(resized.ceilings[0].footprint.polygonCorners.count, 4)

        let removed = try Editor.removeCeiling(id: id("ceiling.act"), in: resized)
        XCTAssertEqual(removed.ceilings, [])
    }

    func testSoffitEditsRejectInvertedElevationsAndRoundTrip() throws {
        let scene = try longWallScene()
        let footprint = RoomArchitecturalFootprint(polygonCorners: try Fixtures.rectangle(widthInches: 120, depthInches: 36))
        let soffit = try RoomArchitecturalSoffit(
            id: id("soffit.bulkhead"),
            kind: .bulkhead,
            footprint: footprint,
            bottomElevationMeters: try Fixtures.inches(84),
            topElevationMeters: try Fixtures.inches(96),
            materialID: id(Fixtures.finishMaterial)
        )
        let withSoffit = try Editor.setSoffit(soffit, in: scene)
        let encoded = try RoomArchitecturalSceneCodec.encode(withSoffit)
        XCTAssertEqual(try RoomArchitecturalSceneCodec.decode(encoded), withSoffit)
        XCTAssertEqual(withSoffit.soffits.first?.topElevationMeters, try Fixtures.inches(96))

        expectReason(.invertedElevation) {
            try Editor.setSoffit(
                try RoomArchitecturalSoffit(
                    id: self.id("soffit.inverted"),
                    kind: .loweredSoffit,
                    footprint: footprint,
                    bottomElevationMeters: try Fixtures.inches(96),
                    topElevationMeters: try Fixtures.inches(84),
                    materialID: self.id(Fixtures.finishMaterial)
                ),
                in: scene
            )
        }
        expectReason(.invertedElevation) {
            try Editor.setSoffit(
                try RoomArchitecturalSoffit(
                    id: self.id("soffit.flat"),
                    kind: .loweredSoffit,
                    footprint: footprint,
                    bottomElevationMeters: try Fixtures.inches(90),
                    topElevationMeters: try Fixtures.inches(90),
                    materialID: self.id(Fixtures.finishMaterial)
                ),
                in: scene
            )
        }

        let lowered = try Editor.setSoffit(
            try RoomArchitecturalSoffit(
                id: id("soffit.bulkhead"),
                kind: .loweredSoffit,
                footprint: footprint,
                bottomElevationMeters: try Fixtures.inches(80),
                topElevationMeters: try Fixtures.inches(96),
                materialID: id(Fixtures.finishMaterial)
            ),
            in: withSoffit
        )
        XCTAssertEqual(lowered.soffits.map(\.kind), [.loweredSoffit])
        XCTAssertEqual(lowered.soffits[0].bottomElevationMeters, try Fixtures.inches(80))

        let removed = try Editor.removeSoffit(id: id("soffit.bulkhead"), in: lowered)
        XCTAssertEqual(removed.soffits, [])
    }
}
