import Foundation
import XCTest
@testable import RoomScanCore

/// Opening-assembly oracles. Expected extents come from the inch values of each opening and the profile
/// sizes in the feature, not from the generator's output. The host wall runs along +X from the origin,
/// so its local u, v, and h are world X, Z, and Y.
final class RoomArchitecturalOpeningAssemblyTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures
    private let inch = 0.0254
    private let wallHost = "wall.south"

    // MARK: Fixtures and helpers

    private func scene(_ openings: [RoomWallOpening] = [], heightInches: Double = 120) throws -> RoomArchitecturalScene {
        try Fixtures.makeScene(
            floorNodes: [try Fixtures.node("node.a", 0, 0), try Fixtures.node("node.b", 240, 0)],
            walls: [try Fixtures.wall(wallHost, from: "node.a", to: "node.b", heightInches: heightInches)],
            wallOpenings: openings
        )
    }

    private func opening(
        _ name: String,
        offset: Double = 24,
        width: Double = 36,
        sill: Double = 0,
        head: Double = 84,
        ledge: Double = 0,
        kind: RoomWallOpeningKind
    ) throws -> RoomWallOpening {
        try Fixtures.opening(
            name,
            host: wallHost,
            offsetInches: offset,
            widthInches: width,
            sillInches: sill,
            headInches: head,
            ledgeInches: ledge,
            kind: kind
        )
    }

    /// An opening built from raw inch values, so a test can pass NaN or infinity through the meters.
    private func raw(
        _ name: String,
        host: String? = nil,
        offset: Double = 24,
        width: Double = 36,
        sill: Double = 0,
        head: Double = 84,
        ledge: Double = 0,
        kind: RoomWallOpeningKind
    ) throws -> RoomWallOpening {
        RoomWallOpening(
            id: try Fixtures.identifier(name),
            hostWallID: try Fixtures.identifier(host ?? wallHost),
            startOffsetMeters: offset * inch,
            widthMeters: width * inch,
            sillHeightMeters: sill * inch,
            headHeightMeters: head * inch,
            ledgeDepthMeters: ledge * inch,
            kind: kind
        )
    }

    private func swing(_ side: RoomDoorSwingSide, arc: Double = 90) -> RoomDoorSwing {
        RoomDoorSwing(side: side, direction: .intoRoom, arcDegrees: arc)
    }

    private func door(
        _ frame: RoomOpeningFrame = .hollowMetal,
        side: RoomDoorSwingSide = .leftHand,
        arc: Double = 90
    ) -> RoomWallOpeningKind {
        .singleSwingDoor(RoomDoorSpecification(frame: frame, swing: swing(side, arc: arc)))
    }

    private func doubleDoor(_ frame: RoomOpeningFrame = .hollowMetal, arc: Double = 90) -> RoomWallOpeningKind {
        .doubleSwingDoor(RoomDoorSpecification(frame: frame, swing: swing(.doubleLeaf, arc: arc)))
    }

    private func storefront(
        spacing: Double = 36,
        transom: Double? = 72,
        glazing: RoomOpeningGlazing = .clear
    ) -> RoomWallOpeningKind {
        .storefront(RoomStorefrontSpecification(
            frame: .aluminumStorefront,
            glazing: glazing,
            mullionSpacingMeters: spacing * inch,
            transomHeightMeters: transom.map { $0 * inch }
        ))
    }

    private func passThrough(_ role: RoomRxPassThroughRole = .pickUp, glazing: RoomOpeningGlazing = .clear) -> RoomWallOpeningKind {
        .rxPassThrough(RoomRxPassThroughSpecification(role: role, glazing: glazing))
    }

    private func only(_ openings: [RoomWallOpening]) throws -> RoomOpeningAssembly {
        let result = try RoomOpeningAssemblies.assemblies(for: scene(openings))
        XCTAssertEqual(result.count, openings.count)
        return try XCTUnwrap(result.first)
    }

    private func kinds(_ assembly: RoomOpeningAssembly) -> [RoomOpeningComponentKind] {
        assembly.components.map(\.kind)
    }

    private func slots(_ assembly: RoomOpeningAssembly) -> [RoomOpeningMaterialSlot] {
        assembly.components.map(\.materialSlot)
    }

    /// The component whose mesh is named `<opening>.<label>`.
    private func component(_ assembly: RoomOpeningAssembly, _ label: String) throws -> RoomOpeningAssemblyComponent {
        try XCTUnwrap(
            assembly.components.first { $0.mesh.name == "\(assembly.openingID.rawValue).\(label)" },
            "missing component \(label)"
        )
    }

    private func extent(_ mesh: RoomNeutralMesh) -> (min: SIMD3<Double>, max: SIMD3<Double>) {
        var low = SIMD3<Double>(repeating: .infinity)
        var high = SIMD3<Double>(repeating: -.infinity)
        for point in mesh.positions {
            low = pointwiseMin(low, point)
            high = pointwiseMax(high, point)
        }
        return (low, high)
    }

    /// Checks world extents in inches against the mesh bounds.
    private func assertExtent(
        _ mesh: RoomNeutralMesh,
        x: (Double, Double),
        y: (Double, Double),
        z: (Double, Double),
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let box = extent(mesh)
        let expected = [x, y, z]
        let low = [box.min.x, box.min.y, box.min.z]
        let high = [box.max.x, box.max.y, box.max.z]
        for axis in 0..<3 {
            XCTAssertEqual(low[axis], expected[axis].0 * inch, accuracy: 1e-9, "\(mesh.name) min axis \(axis)", file: file, line: line)
            XCTAssertEqual(high[axis], expected[axis].1 * inch, accuracy: 1e-9, "\(mesh.name) max axis \(axis)", file: file, line: line)
        }
    }

    /// Each component is one closed solid: manifold after positional welding, outward, and enclosing exactly
    /// its bounding box. Its submeshes carry its own material slot, and every normal is unit length.
    private func assertClosedIsland(_ component: RoomOpeningAssemblyComponent, file: StaticString = #filePath, line: UInt = #line) {
        let mesh = component.mesh
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        XCTAssertTrue(report.isClosedManifold, "\(mesh.name) has open or shared edges", file: file, line: line)
        XCTAssertTrue(report.isOutwardOriented, "\(mesh.name) is not outward oriented", file: file, line: line)
        let box = extent(mesh)
        let size = box.max - box.min
        let volume = size.x * size.y * size.z
        XCTAssertEqual(report.signedVolume, volume, accuracy: 1e-9 * max(1, volume), "\(mesh.name) volume", file: file, line: line)
        XCTAssertTrue(
            mesh.submeshes.allSatisfy { $0.materialSlot == component.materialSlot.rawValue },
            "\(mesh.name) submesh slot", file: file, line: line
        )
        XCTAssertTrue(
            mesh.normals.allSatisfy { abs(($0 * $0).sum().squareRoot() - 1) < 1e-12 },
            "\(mesh.name) normals", file: file, line: line
        )
    }

    // MARK: Doors

    func testSingleDoorHasDistinctFrameAndOneClosedLeaf() throws {
        let assembly = try only([opening("door.lobby", kind: door())])
        XCTAssertEqual(assembly.family, .singleSwingDoor)
        XCTAssertEqual(assembly.swing, swing(.leftHand))
        XCTAssertEqual(assembly.frame, .hollowMetal)
        XCTAssertNil(assembly.glazing)
        XCTAssertNil(assembly.passThroughRole)
        XCTAssertEqual(kinds(assembly), [.jamb, .jamb, .header, .leaf])
        XCTAssertEqual(slots(assembly), [.frame, .frame, .frame, .metalLeaf])

        // Jambs are 2 in wide on each side of the 36 in opening, and run from the floor to the 84 in head.
        assertExtent(try component(assembly, "jamb-left").mesh, x: (24, 26), y: (0, 84), z: (-3, 3))
        assertExtent(try component(assembly, "jamb-right").mesh, x: (58, 60), y: (0, 84), z: (-3, 3))
        // The header spans between the jambs, and the leaf closes the clear opening less 1/8 in clearance.
        assertExtent(try component(assembly, "header").mesh, x: (26, 58), y: (82, 84), z: (-3, 3))
        assertExtent(try component(assembly, "leaf-1").mesh, x: (26.125, 57.875), y: (0.5, 81.875), z: (-0.875, 0.875))
        XCTAssertEqual(Set(assembly.components.map { $0.mesh.digest }).count, assembly.components.count)
        for component in assembly.components { assertClosedIsland(component) }
    }

    func testDoubleDoorHasTwoClosedLeavesSplitAtTheCenter() throws {
        let assembly = try only([opening("door.pair", width: 48, kind: doubleDoor(.wood))])
        XCTAssertEqual(assembly.family, .doubleSwingDoor)
        XCTAssertEqual(assembly.swing, swing(.doubleLeaf))
        XCTAssertEqual(assembly.frame, .wood)
        XCTAssertEqual(kinds(assembly), [.jamb, .jamb, .header, .leaf, .leaf])
        XCTAssertEqual(slots(assembly), [.woodFrame, .woodFrame, .woodFrame, .leaf, .leaf])
        // Wood jambs are 2-1/2 in wide, so the clear opening runs from 26.5 to 69.5 in around center 48.
        assertExtent(try component(assembly, "jamb-left").mesh, x: (24, 26.5), y: (0, 84), z: (-3, 3))
        assertExtent(try component(assembly, "leaf-1").mesh, x: (26.625, 47.875), y: (0.5, 81.375), z: (-0.875, 0.875))
        assertExtent(try component(assembly, "leaf-2").mesh, x: (48.125, 69.375), y: (0.5, 81.375), z: (-0.875, 0.875))
        for component in assembly.components { assertClosedIsland(component) }
    }

    func testGlassFrameDoorDrawsItsLeafInTheGlazingSlot() throws {
        let assembly = try only([opening("door.glass", kind: door(.glass))])
        XCTAssertEqual(assembly.frame, .glass)
        XCTAssertEqual(try component(assembly, "leaf-1").materialSlot, .glazing)
        XCTAssertEqual(try component(assembly, "jamb-left").materialSlot, .glazing, "glass fins draw clear glass")
        // A 1 in glass-frame jamb is narrower than the hollow-metal jamb.
        assertExtent(try component(assembly, "jamb-left").mesh, x: (24, 25), y: (0, 84), z: (-3, 3))
    }

    func testDoorFrameEditChangesJambGeometryAndDigest() throws {
        let hollow = try only([opening("door.edit", kind: door(.hollowMetal))])
        let wood = try only([opening("door.edit", kind: door(.wood))])
        XCTAssertNotEqual(hollow.digest, wood.digest)
        XCTAssertNotEqual(
            try component(hollow, "jamb-left").mesh.digest,
            try component(wood, "jamb-left").mesh.digest
        )
        assertExtent(try component(hollow, "jamb-left").mesh, x: (24, 26), y: (0, 84), z: (-3, 3))
        assertExtent(try component(wood, "jamb-left").mesh, x: (24, 26.5), y: (0, 84), z: (-3, 3))
        // Rebuilding the same opening reproduces the assembly exactly.
        XCTAssertEqual(try only([opening("door.edit", kind: door(.wood))]), wood)
    }

    // MARK: Storefronts

    func testStorefrontCountsMullionsAndPanesFromSpacingAndTransom() throws {
        let assembly = try only([opening("store.main", width: 120, head: 90, kind: storefront())])
        XCTAssertEqual(assembly.family, .storefront)
        XCTAssertEqual(assembly.frame, .aluminumStorefront)
        XCTAssertEqual(assembly.glazing, .clear)
        // 120 in at 36 in pitch gives ceil(120 / 36) = 4 bays: three full bays and a 12 in remainder.
        XCTAssertEqual(assembly.components(of: .mullion).count, 3)
        XCTAssertEqual(assembly.components(of: .transom).count, 4)
        XCTAssertEqual(assembly.components(of: .glazing).count, 8)
        XCTAssertEqual(assembly.components(of: .jamb).count, 2)
        XCTAssertEqual(assembly.components(of: .sill).count, 1)
        XCTAssertEqual(assembly.components(of: .header).count, 1)
        XCTAssertEqual(assembly.components.count, 19)
        // Every frame member draws the storefront record. Only the panes draw glazing.
        XCTAssertEqual(
            Set(assembly.components.filter { $0.kind != .glazing }.map(\.materialSlot)),
            [.storefrontFrame]
        )

        // Mullions stand on 36 in stations from the 24 in start, at 60, 96, and 132 in, between sill and header.
        assertExtent(try component(assembly, "mullion-1").mesh, x: (59, 61), y: (2, 88), z: (-2.25, 2.25))
        assertExtent(try component(assembly, "mullion-2").mesh, x: (95, 97), y: (2, 88), z: (-2.25, 2.25))
        assertExtent(try component(assembly, "mullion-3").mesh, x: (131, 133), y: (2, 88), z: (-2.25, 2.25))
        // The transom is centered at 72 in. It divides at the mullion faces, so each segment spans one bay.
        assertExtent(try component(assembly, "transom-1").mesh, x: (26, 59), y: (71, 73), z: (-2.25, 2.25))
        assertExtent(try component(assembly, "transom-2").mesh, x: (61, 95), y: (71, 73), z: (-2.25, 2.25))
        assertExtent(try component(assembly, "transom-3").mesh, x: (97, 131), y: (71, 73), z: (-2.25, 2.25))
        assertExtent(try component(assembly, "transom-4").mesh, x: (133, 142), y: (71, 73), z: (-2.25, 2.25))
        assertExtent(try component(assembly, "sill").mesh, x: (26, 142), y: (0, 2), z: (-2.25, 2.25))
        assertExtent(try component(assembly, "header").mesh, x: (26, 142), y: (88, 90), z: (-2.25, 2.25))
        // Panes fill the bays between mullion faces, below and above the transom.
        assertExtent(try component(assembly, "pane-lower-1").mesh, x: (26, 59), y: (2, 71), z: (-0.125, 0.125))
        assertExtent(try component(assembly, "pane-lower-4").mesh, x: (133, 142), y: (2, 71), z: (-0.125, 0.125))
        assertExtent(try component(assembly, "pane-upper-2").mesh, x: (61, 95), y: (73, 88), z: (-0.125, 0.125))
        for component in assembly.components { assertClosedIsland(component) }
    }

    func testMullionSpacingEditMovesAndAddsMullions() throws {
        let base = try only([opening("store.main", width: 120, head: 90, kind: storefront(spacing: 36))])
        let tighter = try only([opening("store.main", width: 120, head: 90, kind: storefront(spacing: 24))])
        // 120 / 24 gives 5 bays, so 4 mullions at 24 in pitch.
        XCTAssertEqual(tighter.components(of: .mullion).count, 4)
        assertExtent(try component(tighter, "mullion-1").mesh, x: (47, 49), y: (2, 88), z: (-2.25, 2.25))
        assertExtent(try component(tighter, "mullion-4").mesh, x: (119, 121), y: (2, 88), z: (-2.25, 2.25))
        XCTAssertNotEqual(base.digest, tighter.digest)
    }

    func testTransomEditMovesTheTransomAndTheGlazingRows() throws {
        let high = try only([opening("store.main", width: 120, head: 90, kind: storefront(transom: 72))])
        let low = try only([opening("store.main", width: 120, head: 90, kind: storefront(transom: 60))])
        assertExtent(try component(low, "transom-1").mesh, x: (26, 59), y: (59, 61), z: (-2.25, 2.25))
        assertExtent(try component(low, "pane-lower-1").mesh, x: (26, 59), y: (2, 59), z: (-0.125, 0.125))
        assertExtent(try component(low, "pane-upper-1").mesh, x: (26, 59), y: (61, 88), z: (-0.125, 0.125))
        XCTAssertNotEqual(high.digest, low.digest)
        XCTAssertNotEqual(
            try component(high, "transom-1").mesh.digest,
            try component(low, "transom-1").mesh.digest
        )
    }

    func testStorefrontWithoutTransomHasOnlyFullHeightPanes() throws {
        let assembly = try only([opening("store.open", width: 120, head: 90, kind: storefront(transom: nil))])
        XCTAssertEqual(assembly.components(of: .transom).count, 0)
        XCTAssertEqual(assembly.components(of: .glazing).count, 4)
        assertExtent(try component(assembly, "pane-1").mesh, x: (26, 59), y: (2, 88), z: (-0.125, 0.125))
    }

    func testGlazingEditChangesPaneThicknessAndDigest() throws {
        let clear = try only([opening("store.main", width: 120, head: 90, kind: storefront(glazing: .clear))])
        let security = try only([opening("store.main", width: 120, head: 90, kind: storefront(glazing: .security))])
        assertExtent(try component(security, "pane-lower-1").mesh, x: (26, 59), y: (2, 71), z: (-0.25, 0.25))
        XCTAssertNotEqual(clear.digest, security.digest)
        XCTAssertEqual(clear.components(of: .glazing).count, security.components(of: .glazing).count)
    }

    /// Each glazing finish draws its own pane slot in storefronts and windows, so no two finishes share a record.
    func testEachGlazingFinishDrawsItsOwnPaneSlot() throws {
        let finishes: [(RoomOpeningGlazing, RoomOpeningMaterialSlot)] = [
            (.clear, .glazing),
            (.frosted, .frostedGlazing),
            (.security, .securityGlazing)
        ]
        for (glazing, slot) in finishes {
            let store = try only([opening("store.main", width: 120, head: 90, kind: storefront(glazing: glazing))])
            let storePanes = store.components(of: .glazing)
            XCTAssertFalse(storePanes.isEmpty, "storefront \(glazing) has panes")
            XCTAssertEqual(storePanes.map(\.materialSlot), Array(repeating: slot, count: storePanes.count), "storefront \(glazing)")
            let window = try only([
                opening("rx.pickup", width: 36, sill: 36, head: 72, ledge: 12, kind: passThrough(.pickUp, glazing: glazing))
            ])
            XCTAssertEqual(window.components(of: .glazing).map(\.materialSlot), [slot], "pass-through \(glazing)")
        }
    }

    // MARK: Pass-throughs and drive-thru windows

    func testRxPassThroughHasGlazingSillHeaderAndLedge() throws {
        let assembly = try only([opening("rx.pickup", width: 36, sill: 36, head: 72, ledge: 12,
                                         kind: passThrough(.pickUp, glazing: .frosted))])
        XCTAssertEqual(assembly.family, .rxPassThrough)
        XCTAssertEqual(assembly.passThroughRole, .pickUp)
        XCTAssertNil(assembly.frame)
        XCTAssertEqual(assembly.glazing, .frosted)
        XCTAssertEqual(kinds(assembly), [.jamb, .jamb, .sill, .header, .ledge, .glazing])
        XCTAssertEqual(slots(assembly), [.storefrontFrame, .storefrontFrame, .storefrontFrame, .storefrontFrame, .ledge, .frostedGlazing])
        assertExtent(try component(assembly, "sill").mesh, x: (26, 58), y: (36, 38), z: (-2.25, 2.25))
        assertExtent(try component(assembly, "header").mesh, x: (26, 58), y: (70, 72), z: (-2.25, 2.25))
        // The ledge ends at the jamb inner faces, projects 12 in beyond each wall face, and is 1-1/2 in thick.
        assertExtent(try component(assembly, "ledge").mesh, x: (26, 58), y: (38, 39.5), z: (-15, 15))
        // The frosted pane sits on the ledge, 3/8 in thick.
        assertExtent(try component(assembly, "glazing").mesh, x: (26, 58), y: (39.5, 70), z: (-0.1875, 0.1875))
        for component in assembly.components { assertClosedIsland(component) }
    }

    func testRxRoleChangeKeepsFamilyAndGeometry() throws {
        let pickUp = try only([opening("rx.window", width: 36, sill: 36, head: 72, ledge: 12, kind: passThrough(.pickUp))])
        let dropOff = try only([opening("rx.window", width: 36, sill: 36, head: 72, ledge: 12, kind: passThrough(.dropOff))])
        XCTAssertEqual(dropOff.family, .rxPassThrough)
        XCTAssertEqual(dropOff.passThroughRole, .dropOff)
        XCTAssertNotEqual(pickUp.digest, dropOff.digest)
        XCTAssertEqual(pickUp.components.map(\.mesh.digest), dropOff.components.map(\.mesh.digest))
    }

    func testPassThroughWithoutLedgeDepthOmitsOnlyTheLedge() throws {
        let assembly = try only([opening("rx.flat", width: 36, sill: 36, head: 72, ledge: 0,
                                         kind: passThrough(.counseling))])
        XCTAssertEqual(kinds(assembly), [.jamb, .jamb, .sill, .header, .glazing])
        // With no ledge, the pane rises from the top of the sill rail.
        assertExtent(try component(assembly, "glazing").mesh, x: (26, 58), y: (38, 70), z: (-0.125, 0.125))
    }

    func testDriveThruWindowHasGlazingSillHeaderAndOptionalLedge() throws {
        let plain = try only([opening("drive.window", width: 36, sill: 30, head: 80,
                                      kind: .driveThruWindow(RoomDriveThruWindowSpecification(glazing: .security)))])
        XCTAssertEqual(plain.family, .driveThruWindow)
        XCTAssertNil(plain.frame)
        XCTAssertNil(plain.passThroughRole)
        XCTAssertEqual(kinds(plain), [.jamb, .jamb, .sill, .header, .glazing])
        assertExtent(try component(plain, "glazing").mesh, x: (26, 58), y: (32, 78), z: (-0.25, 0.25))

        let ledged = try only([opening("drive.window", width: 36, sill: 30, head: 80, ledge: 6,
                                       kind: .driveThruWindow(RoomDriveThruWindowSpecification(glazing: .security)))])
        XCTAssertEqual(kinds(ledged), [.jamb, .jamb, .sill, .header, .ledge, .glazing])
        assertExtent(try component(ledged, "ledge").mesh, x: (26, 58), y: (32, 33.5), z: (-9, 9))
        assertExtent(try component(ledged, "glazing").mesh, x: (26, 58), y: (33.5, 78), z: (-0.25, 0.25))
        for component in ledged.components { assertClosedIsland(component) }
    }

    // MARK: Cased portals

    func testCasedPortalEmitsCasingWithoutLeafOrGlazing() throws {
        let assembly = try only([
            opening("portal.main", kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: 4 * inch)))
        ])
        XCTAssertEqual(assembly.family, .casedPortal)
        XCTAssertNil(assembly.swing)
        XCTAssertNil(assembly.frame)
        XCTAssertNil(assembly.glazing)
        XCTAssertEqual(kinds(assembly), [.casing, .casing, .casing])
        XCTAssertEqual(slots(assembly), [.casing, .casing, .casing])
        // Trim stands 4 in beyond each side and 4 in above the head, and projects 3/4 in past both faces.
        assertExtent(try component(assembly, "casing-left").mesh, x: (20, 24), y: (0, 84), z: (-3.75, 3.75))
        assertExtent(try component(assembly, "casing-right").mesh, x: (60, 64), y: (0, 84), z: (-3.75, 3.75))
        assertExtent(try component(assembly, "casing-head").mesh, x: (20, 64), y: (84, 88), z: (-3.75, 3.75))
        for component in assembly.components { assertClosedIsland(component) }
    }

    func testCasingWidthEditMovesTheTrimAndZeroWidthEmitsNone() throws {
        let wide = try only([
            opening("portal.main", kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: 6 * inch)))
        ])
        assertExtent(try component(wide, "casing-left").mesh, x: (18, 24), y: (0, 84), z: (-3.75, 3.75))
        let none = try only([
            opening("portal.main", kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: 0)))
        ])
        XCTAssertEqual(none.components, [])
    }

    // MARK: Whole-scene behavior

    func testEveryFamilyIsSeparateClosedSolidsWithDistinctComponents() throws {
        let openings = [
            try opening("door.single", kind: door()),
            try opening("door.double", width: 48, kind: doubleDoor()),
            try opening("store.main", width: 120, head: 90, kind: storefront()),
            try opening("rx.pickup", width: 36, sill: 36, head: 72, ledge: 12, kind: passThrough()),
            try opening("drive.window", width: 36, sill: 30, head: 80, ledge: 6,
                        kind: .driveThruWindow(RoomDriveThruWindowSpecification(glazing: .frosted))),
            try opening("portal.main", kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: 4 * inch)))
        ]
        var families: Set<RoomOpeningAssemblyFamily> = []
        for candidate in openings {
            let assembly = try only([candidate])
            families.insert(assembly.family)
            XCTAssertEqual(
                Set(assembly.components.map { $0.mesh.digest }).count,
                assembly.components.count,
                "\(assembly.openingID.rawValue) has aliased components"
            )
            if assembly.family != .casedPortal {
                XCTAssertGreaterThanOrEqual(Set(kinds(assembly)).count, 3, assembly.openingID.rawValue)
            }
            for component in assembly.components { assertClosedIsland(component) }
        }
        XCTAssertEqual(families, Set(RoomOpeningAssemblyFamily.allCases))
    }

    func testAssembliesFollowIdentifierOrderAndRebuildDeterministically() throws {
        let window = try opening("window.b", offset: 120, width: 36, sill: 36, head: 72, kind: passThrough(.dropOff))
        let door = try opening("door.a", offset: 12, kind: door())
        let forward = try RoomOpeningAssemblies.assemblies(for: scene([door, window]))
        let reversed = try RoomOpeningAssemblies.assemblies(for: scene([window, door]))
        XCTAssertEqual(forward.map(\.openingID.rawValue), ["door.a", "window.b"])
        XCTAssertEqual(forward, reversed)
        XCTAssertEqual(forward, try RoomOpeningAssemblies.assemblies(for: scene([door, window])))
    }

    // MARK: Oblique walls

    /// The member's extents in its host wall's frame: along the wall, across it, and above the base.
    private func wallFrameExtent(_ mesh: RoomNeutralMesh, along: SIMD2<Double>) -> (low: SIMD3<Double>, high: SIMD3<Double>) {
        let left = SIMD2(-along.y, along.x)
        var low = SIMD3<Double>(repeating: .infinity)
        var high = SIMD3<Double>(repeating: -.infinity)
        for point in mesh.positions {
            let planar = SIMD2(point.x, point.z)
            let local = SIMD3((planar * along).sum(), (planar * left).sum(), point.y)
            low = pointwiseMin(low, local)
            high = pointwiseMax(high, local)
        }
        return (low, high)
    }

    private func assertWallFrame(
        _ component: RoomOpeningAssemblyComponent,
        along: SIMD2<Double>,
        s: (Double, Double),
        t: (Double, Double),
        h: (Double, Double),
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let box = wallFrameExtent(component.mesh, along: along)
        let expected = [s, t, h]
        for axis in 0..<3 {
            XCTAssertEqual(box.low[axis], expected[axis].0 * inch, accuracy: 1e-9, "\(component.mesh.name) min \(axis)", file: file, line: line)
            XCTAssertEqual(box.high[axis], expected[axis].1 * inch, accuracy: 1e-9, "\(component.mesh.name) max \(axis)", file: file, line: line)
        }
        assertWallFrameIsland(component, along: along, file: file, line: line)
    }

    /// The island is closed and outward, and its signed volume equals its extent in the wall frame.
    private func assertWallFrameIsland(
        _ component: RoomOpeningAssemblyComponent,
        along: SIMD2<Double>,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let box = wallFrameExtent(component.mesh, along: along)
        let report = RoomNeutralMeshValidator.closedSolidReport(component.mesh)
        let size = box.high - box.low
        let volume = size.x * size.y * size.z
        XCTAssertTrue(report.isClosedManifold, "\(component.mesh.name) open edges", file: file, line: line)
        XCTAssertTrue(report.isOutwardOriented, "\(component.mesh.name) inward", file: file, line: line)
        XCTAssertEqual(report.signedVolume, volume, accuracy: 1e-9 * max(1, volume), file: file, line: line)
    }

    func testObliqueWallPlacesEveryMemberInsideItsWallFrame() throws {
        // A 240 in by 120 in diagonal wall, whose mirrored placement frame must not flip any member.
        let diagonal = try Fixtures.makeScene(
            floorNodes: [try Fixtures.node("node.a", 0, 0), try Fixtures.node("node.b", 240, 120)],
            walls: [try Fixtures.wall(wallHost, from: "node.a", to: "node.b", heightInches: 120)],
            wallOpenings: [try opening("store.diag", width: 120, head: 90, kind: storefront())]
        )
        let assembly = try XCTUnwrap(RoomOpeningAssemblies.assemblies(for: diagonal).first)
        let along = SIMD2(240.0, 120.0) / (240.0 * 240.0 + 120.0 * 120.0).squareRoot()
        XCTAssertEqual(assembly.components.count, 19)
        assertWallFrame(try component(assembly, "jamb-left"), along: along, s: (24, 26), t: (-2.25, 2.25), h: (0, 90))
        assertWallFrame(try component(assembly, "mullion-1"), along: along, s: (59, 61), t: (-2.25, 2.25), h: (2, 88))
        assertWallFrame(try component(assembly, "transom-1"), along: along, s: (26, 59), t: (-2.25, 2.25), h: (71, 73))
        assertWallFrame(try component(assembly, "pane-upper-4"), along: along, s: (133, 142), t: (-0.125, 0.125), h: (73, 88))
        for component in assembly.components {
            assertWallFrameIsland(component, along: along)
        }
    }

    // MARK: Malformed parameters

    func testMalformedParametersFailWithTypedErrors() throws {
        let host = try scene()
        let cases: [(RoomWallOpening, RoomOpeningAssemblyError)] = [
            (try raw("door.nan", width: .nan, kind: door()),
             .nonFiniteValue(opening: "door.nan", path: "widthMeters")),
            (try raw("door.inf", sill: .infinity, kind: door()),
             .nonFiniteValue(opening: "door.inf", path: "sillHeightMeters")),
            (try raw("door.noWidth", width: 0, kind: door()),
             .invalidParameter(opening: "door.noWidth", path: "widthMeters")),
            (try raw("door.sillBelowFloor", sill: -1, kind: door()),
             .invalidParameter(opening: "door.sillBelowFloor", path: "sillHeightMeters")),
            (try raw("door.headAtSill", sill: 84, head: 84, kind: door()),
             .invalidParameter(opening: "door.headAtSill", path: "headHeightMeters")),
            (try raw("door.beyondWall", offset: 230, kind: door()),
             .memberDoesNotFit(opening: "door.beyondWall", member: "opening")),
            (try raw("door.tooNarrow", width: 4, kind: door()),
             .memberDoesNotFit(opening: "door.tooNarrow", member: "header")),
            (try raw("door.glassStorefront", kind: .singleSwingDoor(RoomDoorSpecification(
                frame: .aluminumStorefront, swing: swing(.leftHand)))),
             .invalidParameter(opening: "door.glassStorefront", path: "frame")),
            (try raw("door.sideMismatch", kind: door(side: .doubleLeaf)),
             .invalidParameter(opening: "door.sideMismatch", path: "swing.side")),
            (try raw("door.doubleSide", kind: .doubleSwingDoor(RoomDoorSpecification(
                frame: .hollowMetal, swing: swing(.leftHand)))),
             .invalidParameter(opening: "door.doubleSide", path: "swing.side")),
            (try raw("door.swing45", kind: door(arc: 45)),
             .invalidParameter(opening: "door.swing45", path: "swing.arcDegrees")),
            (try raw("door.swingNaN", kind: door(arc: .nan)),
             .nonFiniteValue(opening: "door.swingNaN", path: "swing.arcDegrees")),
            (try raw("door.swingInf", kind: door(arc: .infinity)),
             .nonFiniteValue(opening: "door.swingInf", path: "swing.arcDegrees")),
            (try raw("pair.swing45", kind: doubleDoor(arc: 45)),
             .invalidParameter(opening: "pair.swing45", path: "swing.arcDegrees")),
            (try raw("pair.swingNaN", kind: doubleDoor(arc: .nan)),
             .nonFiniteValue(opening: "pair.swingNaN", path: "swing.arcDegrees")),
            (try raw("store.spacingZero", width: 120, head: 90, kind: storefront(spacing: 0)),
             .invalidParameter(opening: "store.spacingZero", path: "mullionSpacingMeters")),
            (try raw("store.spacingNaN", width: 120, head: 90, kind: storefront(spacing: .nan)),
             .nonFiniteValue(opening: "store.spacingNaN", path: "mullionSpacingMeters")),
            (try raw("store.spacingTiny", width: 120, head: 90, kind: storefront(spacing: 0.001)),
             .limitExceeded(opening: "store.spacingTiny", member: "mullion")),
            (try raw("store.transomAtSill", width: 120, head: 90, kind: storefront(transom: 0)),
             .invalidParameter(opening: "store.transomAtSill", path: "transomHeightMeters")),
            (try raw("store.transomAtHead", width: 120, head: 90, kind: storefront(transom: 90)),
             .invalidParameter(opening: "store.transomAtHead", path: "transomHeightMeters")),
            (try raw("store.transomNaN", width: 120, head: 90, kind: storefront(transom: .nan)),
             .nonFiniteValue(opening: "store.transomNaN", path: "transomHeightMeters")),
            (try raw("store.transomInHeader", width: 120, head: 90, kind: storefront(transom: 89)),
             .memberDoesNotFit(opening: "store.transomInHeader", member: "transom")),
            (try raw("rx.ledgeNegative", sill: 36, head: 72, ledge: -2, kind: passThrough()),
             .invalidParameter(opening: "rx.ledgeNegative", path: "ledgeDepthMeters")),
            (try raw("rx.ledgeNaN", sill: 36, head: 72, ledge: .nan, kind: passThrough()),
             .nonFiniteValue(opening: "rx.ledgeNaN", path: "ledgeDepthMeters")),
            (try raw("portal.wide", kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: 60 * inch))),
             .memberDoesNotFit(opening: "portal.wide", member: "casing")),
            (try raw("portal.tall", head: 118, kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: 4 * inch))),
             .memberDoesNotFit(opening: "portal.tall", member: "casing")),
            (try raw("portal.nan", kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: .nan))),
             .nonFiniteValue(opening: "portal.nan", path: "casingWidthMeters")),
            (try raw("portal.negative", kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: -1 * inch))),
             .invalidParameter(opening: "portal.negative", path: "casingWidthMeters")),
            (try raw("door.noHost", host: "wall.missing", kind: door()),
             .hostWallMissing(opening: "door.noHost"))
        ]
        for (candidate, expected) in cases {
            XCTAssertThrowsError(try RoomOpeningAssemblies.assembly(for: candidate, in: host), candidate.id.rawValue) { error in
                XCTAssertEqual(error as? RoomOpeningAssemblyError, expected, candidate.id.rawValue)
            }
        }
    }

    /// Standalone and scene validation accept the same door arcs. Only exact 90 degrees passes either path.
    func testStandaloneAndSceneSwingValidationAcceptTheSameArcs() throws {
        let host = try scene()
        for arc in [45.0, 89.5, 90.000001, 0, -90, 180, Double.nan, Double.infinity, -Double.infinity] {
            let candidate = try raw("door.arc", kind: door(arc: arc))
            let standalone = (try? RoomOpeningAssemblies.assembly(for: candidate, in: host)) != nil
            let sceneOpening = try opening("door.arc", kind: door(arc: arc))
            let integrated = (try? scene([sceneOpening])) != nil
            XCTAssertEqual(standalone, arc == 90, "standalone arc \(arc)")
            XCTAssertEqual(integrated, arc == 90, "scene arc \(arc)")
        }
    }

    /// Exact 90-degree left, right, and double-leaf swings keep their metadata, members, and digest.
    func testExactNinetyDegreeSwingsKeepMetadataMembersAndDigest() throws {
        let host = try scene()
        for side in [RoomDoorSwingSide.leftHand, .rightHand] {
            let candidate = try raw("door.\(side.rawValue)", kind: door(side: side))
            let first = try RoomOpeningAssemblies.assembly(for: candidate, in: host)
            let second = try RoomOpeningAssemblies.assembly(for: candidate, in: host)
            XCTAssertEqual(first.swing, RoomDoorSwing(side: side, direction: .intoRoom, arcDegrees: 90))
            XCTAssertEqual(kinds(first), [.jamb, .jamb, .header, .leaf])
            XCTAssertEqual(first.digest, second.digest)
        }
        let pair = try raw("door.pair", kind: doubleDoor())
        let assembly = try RoomOpeningAssemblies.assembly(for: pair, in: host)
        let repeated = try RoomOpeningAssemblies.assembly(for: pair, in: host)
        XCTAssertEqual(assembly.swing, RoomDoorSwing(side: .doubleLeaf, direction: .intoRoom, arcDegrees: 90))
        XCTAssertEqual(kinds(assembly), [.jamb, .jamb, .header, .leaf, .leaf])
        XCTAssertEqual(assembly.digest, repeated.digest)
    }

    // MARK: Standalone V1 family rules

    /// An opening placed in meters, so a sill or pitch can sit exactly on a V1 boundary.
    private func exact(
        _ name: String,
        widthMeters: Double,
        sillMeters: Double = 0,
        headInches: Double,
        kind: RoomWallOpeningKind
    ) throws -> RoomWallOpening {
        RoomWallOpening(
            id: try Fixtures.identifier(name),
            hostWallID: try Fixtures.identifier(wallHost),
            startOffsetMeters: 24 * inch,
            widthMeters: widthMeters,
            sillHeightMeters: sillMeters,
            headHeightMeters: headInches * inch,
            ledgeDepthMeters: 0,
            kind: kind
        )
    }

    /// Scene validation keeps doors and storefronts on the finished floor, so their sill must be exactly zero.
    /// Each standalone entry point rejects a nonzero sill with a typed error and returns no assembly.
    func testStandaloneDoorsAndStorefrontRejectNonzeroSillLikeSceneValidation() throws {
        let host = try scene()
        let witnesses = [
            try exact("door.sill12", widthMeters: 36 * inch, sillMeters: 12 * inch, headInches: 84, kind: door()),
            try exact("door.sillTiny", widthMeters: 36 * inch, sillMeters: 1e-12, headInches: 84, kind: door()),
            try exact("pair.sill12", widthMeters: 48 * inch, sillMeters: 12 * inch, headInches: 84, kind: doubleDoor()),
            try exact("store.sill12", widthMeters: 120 * inch, sillMeters: 12 * inch, headInches: 90, kind: storefront())
        ]
        for candidate in witnesses {
            let name = candidate.id.rawValue
            XCTAssertThrowsError(try RoomOpeningAssemblies.assembly(for: candidate, in: host), name) { error in
                XCTAssertEqual(
                    error as? RoomOpeningAssemblyError,
                    .invalidParameter(opening: name, path: "sillHeightMeters"),
                    name
                )
            }
            XCTAssertNil(try? scene([candidate]), "\(name) is also rejected by scene validation")
        }
        // A window keeps its sill, so the floor rule reaches only doors and storefronts.
        let window = try exact("rx.sill12", widthMeters: 36 * inch, sillMeters: 12 * inch, headInches: 72, kind: passThrough())
        XCTAssertEqual(try RoomOpeningAssemblies.assembly(for: window, in: host).family, .rxPassThrough)
    }

    /// A storefront pitch lies in (0, width + tolerance], the interval scene validation enforces. A 121 in pitch
    /// on a 120 in storefront fails at both entry points, while a pitch equal to the width, or to the width plus
    /// tolerance, stays valid.
    func testStandaloneStorefrontPitchMatchesTheV1IntervalAtEveryBoundary() throws {
        let host = try scene()
        let width = 120 * inch
        let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance
        let rejected: [(label: String, pitch: Double)] = [
            ("121 in", 121 * inch),
            ("width plus two tolerances", width + 2 * tolerance),
            ("zero", 0)
        ]
        let accepted: [(label: String, pitch: Double)] = [
            ("width plus tolerance", width + tolerance),
            ("equal to width", width),
            ("60 in", 60 * inch)
        ]
        func pitchCandidate(_ pitch: Double) throws -> RoomWallOpening {
            try exact(
                "store.pitch",
                widthMeters: width,
                headInches: 90,
                kind: .storefront(RoomStorefrontSpecification(
                    frame: .aluminumStorefront,
                    glazing: .clear,
                    mullionSpacingMeters: pitch,
                    transomHeightMeters: nil
                ))
            )
        }
        for testCase in rejected {
            let candidate = try pitchCandidate(testCase.pitch)
            XCTAssertThrowsError(try RoomOpeningAssemblies.assembly(for: candidate, in: host), testCase.label) { error in
                XCTAssertEqual(
                    error as? RoomOpeningAssemblyError,
                    .invalidParameter(opening: "store.pitch", path: "mullionSpacingMeters"),
                    testCase.label
                )
            }
            XCTAssertNil(try? scene([candidate]), "scene rejects pitch \(testCase.label)")
        }
        for testCase in accepted {
            let candidate = try pitchCandidate(testCase.pitch)
            XCTAssertNoThrow(try RoomOpeningAssemblies.assembly(for: candidate, in: host), testCase.label)
            XCTAssertNotNil(try? scene([candidate]), "scene accepts pitch \(testCase.label)")
        }
    }
}
