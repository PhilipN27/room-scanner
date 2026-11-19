import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-MESH-004 oracles. Hosted openings subtract real wall volume, and every reveal, sill, and
/// header sits where the declared dimensions put it. Probes compare occupancy with declared geometry,
/// pin a few values to independent inch conversions, and check that no declared opening stays filled.
final class RoomArchitecturalWallVolumeTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures
    private typealias Probe = RoomWallVolumeProbes

    private func inches(_ value: Double) throws -> Double {
        try Fixtures.inches(value)
    }

    /// "wall.a" runs from (0, 0) to (120, 0) inches, 96 inches high and 6 inches thick. Both ends are
    /// free, so no corner extension applies.
    private func singleWallScene(_ openings: [RoomWallOpening] = []) throws -> RoomArchitecturalScene {
        let nodes = [try Fixtures.node("node.a", 0, 0), try Fixtures.node("node.b", 120, 0)]
        return try Fixtures.makeScene(
            floorNodes: nodes,
            walls: [try Fixtures.wall("wall.a", from: "node.a", to: "node.b")],
            wallOpenings: openings
        )
    }

    private func hosted(
        _ id: String,
        host: String = "wall.a",
        offset: Double,
        width: Double,
        sill: Double = 0,
        head: Double = 84,
        kind: RoomWallOpeningKind
    ) throws -> RoomWallOpening {
        try Fixtures.opening(
            id,
            host: host,
            offsetInches: offset,
            widthInches: width,
            sillInches: sill,
            headInches: head,
            kind: kind
        )
    }

    private func declared(_ opening: RoomWallOpening) -> Probe.Opening {
        Probe.Opening(
            offset: opening.startOffsetMeters,
            width: opening.widthMeters,
            sill: opening.sillHeightMeters,
            head: opening.headHeightMeters
        )
    }

    private func doorKind() -> RoomWallOpeningKind {
        .singleSwingDoor(
            RoomDoorSpecification(
                frame: .hollowMetal,
                swing: RoomDoorSwing(side: .leftHand, direction: .intoRoom, arcDegrees: 90)
            )
        )
    }

    private func doubleDoorKind() -> RoomWallOpeningKind {
        .doubleSwingDoor(
            RoomDoorSpecification(
                frame: .hollowMetal,
                swing: RoomDoorSwing(side: .doubleLeaf, direction: .intoRoom, arcDegrees: 90)
            )
        )
    }

    private func storefrontKind() throws -> RoomWallOpeningKind {
        .storefront(
            RoomStorefrontSpecification(
                frame: .aluminumStorefront,
                glazing: .clear,
                mullionSpacingMeters: try inches(36),
                transomHeightMeters: nil
            )
        )
    }

    private func passThroughKind() -> RoomWallOpeningKind {
        .rxPassThrough(RoomRxPassThroughSpecification(role: .pickUp, glazing: .security))
    }

    private func driveThruKind() -> RoomWallOpeningKind {
        .driveThruWindow(RoomDriveThruWindowSpecification(glazing: .frosted))
    }

    private func portalKind(casingInches: Double = 3.5) throws -> RoomWallOpeningKind {
        .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: try inches(casingInches)))
    }

    /// The probe frame of a wall in a scene, with the declared miter plane at each shared node.
    private func wallFrame(_ name: String, in scene: RoomArchitecturalScene) throws -> Probe.Frame {
        let wall = try XCTUnwrap(scene.walls.first { $0.id.rawValue == name })
        let positions = Dictionary(uniqueKeysWithValues: scene.floorNodes.map { ($0.id, $0.position) })
        let start = try XCTUnwrap(positions[wall.startNodeID])
        let end = try XCTUnwrap(positions[wall.endNodeID])
        return Probe.Frame(
            start: start,
            end: end,
            baseElevation: wall.baseElevationMeters,
            height: wall.heightMeters,
            thickness: wall.thicknessMeters,
            startKeep: try miterKeep(of: wall, atStart: true, in: scene),
            endKeep: try miterKeep(of: wall, atStart: false, in: scene)
        )
    }

    /// The declared miter plane at one end of `wall`, as the normal that the wall's own body points
    /// along. A miter needs exactly two walls at the node, both declaring a miter there. The normal is
    /// the difference between the two body directions, so the plane bisects the angle between them.
    private func miterKeep(
        of wall: RoomArchitecturalWall,
        atStart: Bool,
        in scene: RoomArchitecturalScene
    ) throws -> SIMD3<Double>? {
        let node = atStart ? wall.startNodeID : wall.endNodeID
        var ends: [(wall: RoomArchitecturalWall, isStart: Bool)] = []
        for other in scene.walls {
            if other.startNodeID == node { ends.append((other, true)) }
            if other.endNodeID == node { ends.append((other, false)) }
        }
        guard ends.count == 2,
              ends.allSatisfy({ $0.isStart ? $0.wall.startJoin == .miter : $0.wall.endJoin == .miter })
        else { return nil }
        let center = try planPosition(node, in: scene)
        func bodyDirection(_ end: (wall: RoomArchitecturalWall, isStart: Bool)) throws -> SIMD3<Double> {
            let far = try planPosition(end.isStart ? end.wall.endNodeID : end.wall.startNodeID, in: scene)
            let dx = far.x - center.x
            let dz = far.z - center.z
            let length = (dx * dx + dz * dz).squareRoot()
            return SIMD3<Double>(dx / length, 0, dz / length)
        }
        let own = try bodyDirection(try XCTUnwrap(ends.first { $0.wall.id == wall.id && $0.isStart == atStart }))
        let other = try bodyDirection(try XCTUnwrap(ends.first { !($0.wall.id == wall.id && $0.isStart == atStart) }))
        let difference = own - other
        return difference / (difference * difference).sum().squareRoot()
    }

    private func planPosition(_ id: RoomArchitecturalIdentifier, in scene: RoomArchitecturalScene) throws -> RoomArchitecturalPlanPoint {
        try XCTUnwrap(scene.floorNodes.first { $0.id == id }?.position)
    }

    private func generate(_ scene: RoomArchitecturalScene, wall name: String) throws -> RoomArchitecturalWallVolume {
        let volumes = try RoomArchitecturalWallVolumes.volumes(for: scene)
        return try XCTUnwrap(volumes.first { $0.wallID.rawValue == name })
    }

    /// The boxes that bound `wall`'s solid, as declared: its own openings, and each neighbor's opening
    /// that reaches the wall, measured in the wall's frame.
    private func declaredBoxes(for wall: RoomArchitecturalWall, in scene: RoomArchitecturalScene) throws -> [Probe.Box] {
        let frame = try wallFrame(wall.id.rawValue, in: scene)
        return try scene.wallOpenings.map { opening -> Probe.Box in
            if opening.hostWallID == wall.id {
                return Probe.Box.hosted(declared(opening), thickness: frame.thickness)
            }
            let host = try wallFrame(opening.hostWallID.rawValue, in: scene)
            return Probe.Box.projected(declared(opening), host: host, into: frame)
        }
    }

    /// Every wall's volume must match its declared box minus the declared cuts, with measured reveals.
    private func assertWallsMatchDeclaredGeometry(
        _ scene: RoomArchitecturalScene,
        volumes: [RoomArchitecturalWallVolume],
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        XCTAssertEqual(volumes.map(\.wallID), scene.walls.map(\.id), file: file, line: line)
        for wall in scene.walls {
            let volume = try XCTUnwrap(volumes.first { $0.wallID == wall.id }, file: file, line: line)
            let frame = try wallFrame(wall.id.rawValue, in: scene)
            let boxes = try declaredBoxes(for: wall, in: scene)
            assertDeclaredWallVolume(volume, frame: frame, boxes: boxes, file: file, line: line)
            assertMeasuredOpenings(volume.mesh, frame: frame, boxes: boxes, file: file, line: line)
        }
    }

    /// Every declared opening must stay empty in the union of all wall volumes, not only in its host.
    /// Samples sit near both jambs as well as across the cut, because a neighbor's corner reaches the
    /// jamb first.
    private func assertOpeningsStayEmpty(
        in scene: RoomArchitecturalScene,
        volumes: [RoomArchitecturalWallVolume],
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        var violations: [String] = []
        for opening in scene.wallOpenings {
            let host = try wallFrame(opening.hostWallID.rawValue, in: scene)
            let probe = declared(opening)
            let half = host.thickness / 2
            var us = (0..<6).map { probe.offset + (Double($0) + 0.5137) / 6 * probe.width }
            us += [probe.offset + 1e-4, probe.offset + probe.width - 1e-4]
            for u in us {
                for j in 0..<6 {
                    let h = probe.sill + (Double(j) + 0.4127) / 6 * (probe.head - probe.sill)
                    for v in [-half + 0.0002, 0.0001234, half - 0.0002] {
                        let world = host.point(u: u, v: v, h: h)
                        for volume in volumes where Probe.occupancy(world, in: volume.mesh) != false {
                            violations.append("\(opening.id.rawValue) at u \(u), h \(h): \(volume.wallID.rawValue)")
                        }
                    }
                }
            }
        }
        XCTAssertTrue(
            violations.isEmpty,
            "\(violations.count) probes inside openings are occupied, first: \(violations.prefix(5))",
            file: file,
            line: line
        )
    }

    /// Generates the single wall around one opening, then runs the declared-geometry checks on it.
    private func assertSingleWallCut(
        _ kind: RoomWallOpeningKind,
        offset: Double = 24,
        width: Double,
        sill: Double = 0,
        head: Double = 84,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let opening = try hosted("opening.test", offset: offset, width: width, sill: sill, head: head, kind: kind)
        let scene = try singleWallScene([opening])
        let volume = try generate(scene, wall: "wall.a")
        let frame = try wallFrame("wall.a", in: scene)
        let boxes = [Probe.Box.hosted(declared(opening), thickness: frame.thickness)]
        assertDeclaredWallVolume(volume, frame: frame, boxes: boxes, file: file, line: line)
        assertMeasuredOpenings(volume.mesh, frame: frame, boxes: boxes, file: file, line: line)
        let finish = try Fixtures.identifier(Fixtures.finishMaterial)
        XCTAssertEqual(volume.slotMaterialIDs, [finish, finish, finish], file: file, line: line)
    }

    // MARK: Every supported opening kind

    /// A 36 in by 84 in door in a 120 in by 96 in by 6 in wall, with values pinned from inches.
    func testSingleSwingDoorSubtractsWallVolumeWithFullDepthReveals() throws {
        let opening = try hosted("opening.door", offset: 24, width: 36, head: 84, kind: doorKind())
        let scene = try singleWallScene([opening])
        let volume = try generate(scene, wall: "wall.a")
        let frame = try wallFrame("wall.a", in: scene)
        let boxes = [Probe.Box.hosted(declared(opening), thickness: frame.thickness)]
        assertDeclaredWallVolume(volume, frame: frame, boxes: boxes)
        assertMeasuredOpenings(volume.mesh, frame: frame, boxes: boxes)

        // Independent pins: 120 in = 3.048 m, 96 in = 2.4384 m, 6 in = 0.1524 m, 36 in = 0.9144 m,
        // 84 in = 2.1336 m, 24 in = 0.6096 m, 60 in = 1.524 m, 3 in = 0.0762 m, 42 in = 1.0668 m.
        let report = RoomNeutralMeshValidator.closedSolidReport(volume.mesh)
        XCTAssertEqual(report.signedVolume, 3.048 * 0.1524 * 2.4384 - 0.9144 * 0.1524 * 2.1336, accuracy: 1e-9)
        let jambs = Probe.lineTransitions(from: -0.05, to: 3.098, at: { u in frame.point(u: u, v: 0, h: 1.0668) }, in: volume.mesh)
        assertCoordinates(jambs, [0, 0.6096, 1.524, 3.048], "pinned jambs")
        let headers = Probe.lineTransitions(from: -0.05, to: 2.5, at: { h in frame.point(u: 1.0668, v: 0, h: h) }, in: volume.mesh)
        assertCoordinates(headers, [2.1336, 2.4384], "pinned header and top")
        let thickness = Probe.lineTransitions(from: -0.2, to: 0.2, at: { v in frame.point(u: 0.3048, v: v, h: 1.2) }, in: volume.mesh)
        assertCoordinates(thickness, [-0.0762, 0.0762], "pinned thickness")
    }

    func testDoubleSwingDoorSubtractsWallVolume() throws {
        try assertSingleWallCut(doubleDoorKind(), width: 72)
    }

    func testStorefrontSubtractsGlazedBayWithHeader() throws {
        try assertSingleWallCut(try storefrontKind(), offset: 12, width: 96, head: 84)
    }

    func testRxPassThroughSubtractsSillToHeadOpening() throws {
        try assertSingleWallCut(passThroughKind(), width: 36, sill: 42, head: 84)
    }

    func testDriveThruWindowSubtractsCounterOpening() throws {
        try assertSingleWallCut(driveThruKind(), width: 36, sill: 36, head: 84)
    }

    /// The casing is trim outside the cut, so the wall loses only the 36 in opening.
    func testCasedPortalSubtractsOpeningWithoutCasingVolume() throws {
        try assertSingleWallCut(try portalKind(casingInches: 3.5), width: 36, head: 84)
    }

    // MARK: Placement and joins

    /// An opening that starts at a free wall end has no jamb on that end, and its cut stays flush.
    func testFlushWallEndOpeningHasNoJambOnThatEnd() throws {
        let opening = try hosted("opening.portal", offset: 0, width: 36, head: 84, kind: portalKind())
        let scene = try singleWallScene([opening])
        let volume = try generate(scene, wall: "wall.a")
        let frame = try wallFrame("wall.a", in: scene)
        let boxes = [Probe.Box.hosted(declared(opening), thickness: frame.thickness)]
        assertDeclaredWallVolume(volume, frame: frame, boxes: boxes)
        assertMeasuredOpenings(volume.mesh, frame: frame, boxes: boxes)
        let jambs = Probe.lineTransitions(from: -0.05, to: 3.098, at: { u in frame.point(u: u, v: 0, h: 1.0668) }, in: volume.mesh)
        assertCoordinates(jambs, [0.9144, 3.048], "flush end has only the far jamb")
    }

    /// A full-length window leaves a strip below and a strip above. Each strip is a closed island.
    func testFullLengthRibbonWindowSplitsWallIntoTwoClosedIslands() throws {
        let opening = try hosted("opening.ribbon", offset: 0, width: 120, sill: 36, head: 84, kind: portalKind(casingInches: 0))
        let scene = try singleWallScene([opening])
        let volume = try generate(scene, wall: "wall.a")
        let frame = try wallFrame("wall.a", in: scene)
        let boxes = [Probe.Box.hosted(declared(opening), thickness: frame.thickness)]
        assertDeclaredWallVolume(volume, frame: frame, boxes: boxes)
        let report = RoomNeutralMeshValidator.closedSolidReport(volume.mesh)
        XCTAssertEqual(report.signedVolume, 3.048 * 0.1524 * (2.4384 - 1.2192), accuracy: 1e-9)
        // Outer top and bottom at 0 m and 2.4384 m, then the strip edges at 0.9144 m and 2.1336 m.
        let strips = Probe.lineTransitions(from: -0.05, to: 2.5, at: { h in frame.point(u: 1.5, v: 0, h: h) }, in: volume.mesh)
        assertCoordinates(strips, [0, 0.9144, 2.1336, 2.4384], "two strips, each closed at top and bottom")
    }

    /// Two openings that share a jamb at 48 in leave no wall between them, so the only transitions
    /// are the outer edges of the two cuts.
    func testSideBySideOpeningsShareAJambWithoutResidualSlab() throws {
        let left = try hosted("opening.a.left", offset: 12, width: 36, head: 84, kind: doorKind())
        let right = try hosted("opening.b.right", offset: 48, width: 36, head: 84, kind: portalKind())
        let scene = try singleWallScene([left, right])
        let volume = try generate(scene, wall: "wall.a")
        let frame = try wallFrame("wall.a", in: scene)
        let boxes = [Probe.Box.hosted(declared(left), thickness: frame.thickness), Probe.Box.hosted(declared(right), thickness: frame.thickness)]
        assertDeclaredWallVolume(volume, frame: frame, boxes: boxes)
        assertMeasuredOpenings(volume.mesh, frame: frame, boxes: boxes)
        let jambs = Probe.lineTransitions(from: -0.05, to: 3.098, at: { u in frame.point(u: u, v: 0, h: 1.0668) }, in: volume.mesh)
        // 12 in = 0.3048 m, 84 in = 2.1336 m, and the wall runs to 120 in = 3.048 m.
        assertCoordinates(jambs, [0, 0.3048, 2.1336, 3.048], "shared jamb leaves no slab")
    }

    /// The pharmacy bay has five openings on four host walls. Each wall must close around its cuts,
    /// including the corner notch its portal cuts into the joining west wall.
    func testPharmacyBayClosesEveryWallAroundEveryOpeningKind() throws {
        let scene = try Fixtures.pharmacyBay()
        let volumes = try RoomArchitecturalWallVolumes.volumes(for: scene)
        XCTAssertEqual(scene.wallOpenings.count, 5)
        try assertWallsMatchDeclaredGeometry(scene, volumes: volumes)
    }

    /// Every bay opening must stay empty in the union of all wall volumes, not only its own host.
    func testPharmacyBayOpeningsStayEmptyAcrossEveryWall() throws {
        let scene = try Fixtures.pharmacyBay()
        let volumes = try RoomArchitecturalWallVolumes.volumes(for: scene)
        try assertOpeningsStayEmpty(in: scene, volumes: volumes)
    }

    /// A portal flush with a corner sits at a joined node. Its void reaches the neighboring wall's
    /// miter, so that wall loses the overlap, and no solid fills the portal from either side.
    func testCornerOpeningRemovesTheJoiningWallWhereItsVoidReaches() throws {
        let nodes = [
            try Fixtures.node("node.a", 0, 0),
            try Fixtures.node("node.b", 120, 0),
            try Fixtures.node("node.c", 120, 96)
        ]
        let walls = [
            try Fixtures.wall("wall.ab", from: "node.a", to: "node.b"),
            try Fixtures.wall("wall.bc", from: "node.b", to: "node.c")
        ]
        let portal = try hosted("opening.corner", host: "wall.bc", offset: 0, width: 36, head: 84, kind: portalKind())
        let scene = try Fixtures.makeScene(floorNodes: nodes, walls: walls, wallOpenings: [portal])
        let volumes = try RoomArchitecturalWallVolumes.volumes(for: scene)
        try assertWallsMatchDeclaredGeometry(scene, volumes: volumes)
        try assertOpeningsStayEmpty(in: scene, volumes: volumes)
    }

    /// Two walls that meet at node "b" at `interiorDegrees`. Wall "a" runs from the origin to "b", and
    /// wall "d" leaves "b" at that angle from the return direction of "a". Each corner-reaching opening
    /// sits flush with the shared node, so its void crosses the miter of the neighbor wall.
    private func obliqueCornerScene(
        interiorDegrees: Double,
        dJoin: RoomArchitecturalWallJoin = .miter,
        openings: Bool = true
    ) throws -> RoomArchitecturalScene {
        let radians = interiorDegrees * Double.pi / 180
        let nodes = [
            try Fixtures.node("node.a", 0, 0),
            try Fixtures.node("node.b", 120, 0),
            try Fixtures.node("node.d", 120 - 96 * cos(radians), 96 * sin(radians))
        ]
        let wallA = try Fixtures.wall("wall.a", from: "node.a", to: "node.b")
        let wallD = try Fixtures.wall("wall.d", from: "node.b", to: "node.d")
        let walls = [
            wallA,
            RoomArchitecturalWall(
                id: wallD.id,
                startNodeID: wallD.startNodeID,
                endNodeID: wallD.endNodeID,
                baseElevationMeters: wallD.baseElevationMeters,
                heightMeters: wallD.heightMeters,
                thicknessMeters: wallD.thicknessMeters,
                startJoin: dJoin,
                endJoin: wallD.endJoin,
                leftFaceMaterialID: wallD.leftFaceMaterialID,
                rightFaceMaterialID: wallD.rightFaceMaterialID,
                coveBase: nil
            )
        ]
        let wallOpenings = openings ? [
            try hosted("opening.a.door", host: "wall.a", offset: 84, width: 36, head: 84, kind: doorKind()),
            try hosted("opening.d.portal", host: "wall.d", offset: 0, width: 36, head: 84, kind: portalKind())
        ] : []
        return try Fixtures.makeScene(floorNodes: nodes, walls: walls, wallOpenings: wallOpenings)
    }

    /// Every wall closes around its own cuts and around the true void of each neighbor opening, and no
    /// declared opening stays filled in the union of all walls.
    private func assertObliqueCornerClosesEveryWall(interiorDegrees: Double) throws {
        let scene = try obliqueCornerScene(interiorDegrees: interiorDegrees)
        let volumes = try RoomArchitecturalWallVolumes.volumes(for: scene)
        XCTAssertEqual(volumes.count, 2)
        try assertWallsMatchDeclaredGeometry(scene, volumes: volumes)
        try assertOpeningsStayEmpty(in: scene, volumes: volumes)
        assertMiterEndsShareOnePlane(volumes, interiorDegrees: interiorDegrees)
    }

    /// The end faces of both walls at a shared miter lie on one plane through the node. Its normal is
    /// the difference of the two body directions, which bisects the angle between the walls.
    private func assertMiterEndsShareOnePlane(
        _ volumes: [RoomArchitecturalWallVolume],
        interiorDegrees: Double,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let radians = interiorDegrees * Double.pi / 180
        let node = SIMD3<Double>(try! inches(120), 0, 0)
        let bodyA = SIMD3<Double>(-1, 0, 0)
        let bodyD = SIMD3<Double>(-cos(radians), 0, sin(radians))
        let difference = bodyA - bodyD
        let normal = difference / (difference * difference).sum().squareRoot()
        var miterFaces = 0
        for volume in volumes {
            let mesh = volume.mesh
            for index in mesh.indices.map(Int.init) {
                let vertex = mesh.normals[index]
                guard abs(vertex.y) < 1e-9, abs(abs((vertex * normal).sum()) - 1) < 1e-9 else { continue }
                miterFaces += 1
                let offset = (mesh.positions[index] - node) * normal
                XCTAssertEqual((offset.sum()), 0, accuracy: 1e-9, "miter end off the shared plane in \(mesh.name)", file: file, line: line)
            }
        }
        XCTAssertGreaterThan(miterFaces, 0, "no miter end faces were generated", file: file, line: line)
    }

    /// An opening on an acute neighbor reaches its corner, so its void cuts the miter of the other wall.
    func testOpeningOnAcuteNeighborSubtractsTrueVoidAtCorner() throws {
        try assertObliqueCornerClosesEveryWall(interiorDegrees: 60)
    }

    /// The same corner at an obtuse interior angle, where the miter overlaps the other wall's end.
    func testOpeningOnObtuseNeighborSubtractsTrueVoidAtCorner() throws {
        try assertObliqueCornerClosesEveryWall(interiorDegrees: 120)
    }

    /// The shared miter removes each wall end flush with the other, so no wall covers the other's
    /// corner twice. Unit-length corner walls at 90 degrees keep their right-angle geometry.
    func testAcuteAndObtuseCornersWithoutOpeningsCloseEveryWall() throws {
        for degrees in [60.0, 90.0, 120.0] {
            let scene = try obliqueCornerScene(interiorDegrees: degrees, openings: false)
            let volumes = try RoomArchitecturalWallVolumes.volumes(for: scene)
            try assertWallsMatchDeclaredGeometry(scene, volumes: volumes)
            assertMiterEndsShareOnePlane(volumes, interiorDegrees: degrees)
        }
    }

    /// A butt join declares square ends. Neither wall gets a shared plane, so each end stays
    /// perpendicular to its own centerline even at an acute corner.
    func testButtJoinAtAcuteCornerKeepsSquareEnds() throws {
        let scene = try obliqueCornerScene(interiorDegrees: 60, dJoin: .butt)
        let volumes = try RoomArchitecturalWallVolumes.volumes(for: scene)
        try assertWallsMatchDeclaredGeometry(scene, volumes: volumes)
        try assertOpeningsStayEmpty(in: scene, volumes: volumes)
        let wallA = try wallFrame("wall.a", in: scene)
        let wallD = try wallFrame("wall.d", in: scene)
        XCTAssertNil(try miterKeep(of: try XCTUnwrap(scene.walls.first { $0.id.rawValue == "wall.a" }), atStart: false, in: scene))
        XCTAssertNil(try miterKeep(of: try XCTUnwrap(scene.walls.first { $0.id.rawValue == "wall.d" }), atStart: true, in: scene))
        XCTAssertEqual(wallA.uRange.upper, try inches(120), accuracy: 1e-12)
        XCTAssertEqual(wallD.uRange.lower, 0, accuracy: 1e-12)
    }

    // MARK: Host moves, determinism, and corners

    /// Moving the host's two nodes moves its cut and reveals with it. The unrelated wall stays identical.
    func testMovingHostWallMovesCompleteCutoutAndLeavesUnrelatedWallUnchanged() throws {
        let hostOpening = try hosted("opening.host", offset: 24, width: 36, head: 84, kind: doorKind())
        let otherOpening = try Fixtures.opening(
            "opening.other",
            host: "wall.c",
            offsetInches: 24,
            widthInches: 36,
            sillInches: 0,
            headInches: 84,
            kind: doorKind()
        )
        let nodes = [
            try Fixtures.node("node.a", 0, 0),
            try Fixtures.node("node.b", 120, 0),
            try Fixtures.node("node.c", 0, 240),
            try Fixtures.node("node.d", 120, 240)
        ]
        let walls = [
            try Fixtures.wall("wall.a", from: "node.a", to: "node.b"),
            try Fixtures.wall("wall.c", from: "node.c", to: "node.d")
        ]
        let scene = try Fixtures.makeScene(floorNodes: nodes, walls: walls, wallOpenings: [hostOpening, otherOpening])
        let before = try RoomArchitecturalWallVolumes.volumes(for: scene)

        let stepped = try RoomArchitecturalSceneEditor.moveFloorNode(
            id: Fixtures.identifier("node.a"),
            to: Fixtures.point(24, 12),
            in: scene
        )
        let moved = try RoomArchitecturalSceneEditor.moveFloorNode(
            id: Fixtures.identifier("node.b"),
            to: Fixtures.point(144, 12),
            in: stepped
        )
        let after = try RoomArchitecturalWallVolumes.volumes(for: moved)

        let hostBefore = try XCTUnwrap(before.first { $0.wallID.rawValue == "wall.a" })
        let hostAfter = try XCTUnwrap(after.first { $0.wallID.rawValue == "wall.a" })
        let otherBefore = try XCTUnwrap(before.first { $0.wallID.rawValue == "wall.c" })
        let otherAfter = try XCTUnwrap(after.first { $0.wallID.rawValue == "wall.c" })
        XCTAssertEqual(otherAfter, otherBefore, "the unrelated wall must not change")

        let dx = try inches(24)
        let dz = try inches(12)
        XCTAssertEqual(hostAfter.mesh.indices, hostBefore.mesh.indices)
        XCTAssertEqual(hostAfter.mesh.positions.count, hostBefore.mesh.positions.count)
        for (old, new) in zip(hostBefore.mesh.positions, hostAfter.mesh.positions) {
            XCTAssertEqual(new.x, old.x + dx, accuracy: 1e-12)
            XCTAssertEqual(new.y, old.y, accuracy: 1e-12)
            XCTAssertEqual(new.z, old.z + dz, accuracy: 1e-12)
        }

        let frame = try wallFrame("wall.a", in: moved)
        let boxes = [Probe.Box.hosted(declared(hostOpening), thickness: frame.thickness)]
        assertDeclaredWallVolume(hostAfter, frame: frame, boxes: boxes)
        assertMeasuredOpenings(hostAfter.mesh, frame: frame, boxes: boxes)
    }

    func testRepeatedAndReorderedGenerationIsIdentical() throws {
        let door = try hosted("opening.a.door", offset: 6, width: 36, head: 84, kind: doorKind())
        let passThrough = try hosted("opening.b.rx", offset: 60, width: 36, sill: 42, head: 84, kind: passThroughKind())
        let scene = try singleWallScene([door, passThrough])
        let first = try RoomArchitecturalWallVolumes.volumes(for: scene)
        let second = try RoomArchitecturalWallVolumes.volumes(for: scene)
        XCTAssertEqual(first, second)

        let wall = try XCTUnwrap(scene.walls.first)
        let start = try Fixtures.point(0, 0)
        let end = try Fixtures.point(120, 0)
        let forward = try RoomArchitecturalWallVolumes.volume(
            wall: wall,
            start: start,
            end: end,
            openings: [door, passThrough],
            startExtension: 0,
            endExtension: 0
        )
        let reversed = try RoomArchitecturalWallVolumes.volume(
            wall: wall,
            start: start,
            end: end,
            openings: [passThrough, door],
            startExtension: 0,
            endExtension: 0
        )
        XCTAssertEqual(forward, reversed)
        XCTAssertEqual(forward, try XCTUnwrap(first.first))
    }

    /// Two walls meeting at a shared node at right angles extend by half the thickness at that end.
    func testMiterCornerExtendsEachWallEndByHalfThickness() throws {
        let nodes = [
            try Fixtures.node("node.a", 0, 0),
            try Fixtures.node("node.b", 120, 0),
            try Fixtures.node("node.c", 120, 96)
        ]
        let walls = [
            try Fixtures.wall("wall.ab", from: "node.a", to: "node.b"),
            try Fixtures.wall("wall.bc", from: "node.b", to: "node.c")
        ]
        let scene = try Fixtures.makeScene(floorNodes: nodes, walls: walls)
        let volumes = try RoomArchitecturalWallVolumes.volumes(for: scene)
        let ab = try XCTUnwrap(volumes.first { $0.wallID.rawValue == "wall.ab" })
        let bc = try XCTUnwrap(volumes.first { $0.wallID.rawValue == "wall.bc" })
        let abFrame = try wallFrame("wall.ab", in: scene)
        let bcFrame = try wallFrame("wall.bc", in: scene)
        assertDeclaredWallVolume(ab, frame: abFrame, boxes: [])
        assertDeclaredWallVolume(bc, frame: bcFrame, boxes: [])
        let abExtents = Probe.localExtents(of: ab.mesh, frame: abFrame)
        let bcExtents = Probe.localExtents(of: bc.mesh, frame: bcFrame)
        let halfThickness = try inches(3)
        let abEnd = try inches(120) + halfThickness
        let bcStart = try inches(96)
        XCTAssertEqual(abExtents.uMax, abEnd, accuracy: 1e-12)
        XCTAssertEqual(abExtents.uMin, 0, accuracy: 1e-12)
        XCTAssertEqual(bcExtents.uMin, -halfThickness, accuracy: 1e-12)
        XCTAssertEqual(bcExtents.uMax, bcStart, accuracy: 1e-12)
    }

    // MARK: Typed errors

    /// The typed error a single-wall generation throws for these openings, or nil when it succeeds.
    private func generationError(_ openings: [RoomWallOpening]) throws -> RoomWallVolumeError? {
        let wall = try Fixtures.wall("wall.a", from: "node.a", to: "node.b")
        let start = try Fixtures.point(0, 0)
        let end = try Fixtures.point(120, 0)
        do {
            _ = try RoomArchitecturalWallVolumes.volume(
                wall: wall,
                start: start,
                end: end,
                openings: openings,
                startExtension: 0,
                endExtension: 0
            )
            return nil
        } catch let error as RoomWallVolumeError {
            return error
        }
    }

    private func assertGenerationFails(
        _ openings: [RoomWallOpening],
        _ expected: RoomWallVolumeError,
        _ label: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let actual = try generationError(openings)
        XCTAssertEqual(actual, expected, label, file: file, line: line)
    }

    /// An opening built from meters directly, so a test can pass a non-finite value.
    private func rawOpening(
        _ id: String,
        host: String = "wall.a",
        offset: Double,
        width: Double,
        sill: Double,
        head: Double
    ) throws -> RoomWallOpening {
        RoomWallOpening(
            id: try Fixtures.identifier(id),
            hostWallID: try Fixtures.identifier(host),
            startOffsetMeters: offset,
            widthMeters: width,
            sillHeightMeters: sill,
            headHeightMeters: head,
            ledgeDepthMeters: 0,
            kind: doorKind()
        )
    }

    /// Invalid openings fail the call with the matching typed error, so no wall volume is returned.
    func testInvalidOpeningsReturnTypedErrorsWithoutPartialOutput() throws {
        let width36 = try inches(36)
        let head84 = try inches(84)
        let wallLength = try inches(120)
        let wallHeight = try inches(96)

        try assertGenerationFails(
            [try rawOpening("opening.bad", offset: .nan, width: width36, sill: 0, head: head84)],
            .nonFiniteValue(wall: "wall.a", path: "opening[opening.bad]"),
            "non-finite offset"
        )
        try assertGenerationFails(
            [try hosted("opening.test", offset: 24, width: 0, kind: doorKind())],
            .degenerateOpening(wall: "wall.a", opening: "opening.test"),
            "zero width"
        )
        try assertGenerationFails(
            [try hosted("opening.test", offset: 24, width: 36, sill: 36, head: 36, kind: doorKind())],
            .degenerateOpening(wall: "wall.a", opening: "opening.test"),
            "head equal to sill"
        )
        try assertGenerationFails(
            [try hosted("opening.test", offset: 100, width: 36, kind: doorKind())],
            .openingOutsideHost(wall: "wall.a", opening: "opening.test"),
            "opening past the far end"
        )
        try assertGenerationFails(
            [try hosted("opening.test", offset: -6, width: 36, kind: doorKind())],
            .openingOutsideHost(wall: "wall.a", opening: "opening.test"),
            "opening before the start"
        )
        try assertGenerationFails(
            [try hosted("opening.test", offset: 24, width: 36, head: 120, kind: doorKind())],
            .openingOutsideHeight(wall: "wall.a", opening: "opening.test"),
            "head above the wall"
        )
        try assertGenerationFails(
            [try hosted("opening.test", offset: 24, width: 36, sill: -6, head: 84, kind: doorKind())],
            .openingOutsideHeight(wall: "wall.a", opening: "opening.test"),
            "negative sill"
        )
        try assertGenerationFails(
            [try Fixtures.opening(
                "opening.test",
                host: "wall.a",
                offsetInches: 24,
                widthInches: 36,
                sillInches: 0,
                headInches: 84,
                ledgeInches: -1,
                kind: doorKind()
            )],
            .openingDepthInvalid(wall: "wall.a", opening: "opening.test"),
            "negative ledge depth"
        )
        try assertGenerationFails(
            [
                try hosted("opening.a", offset: 24, width: 36, head: 84, kind: doorKind()),
                try hosted("opening.b", offset: 40, width: 36, head: 84, kind: doorKind())
            ],
            .openingsOverlap(wall: "wall.a", first: "opening.a", second: "opening.b"),
            "overlapping openings"
        )
        // The two openings meet only at the corner point (24 in, 36 in), which pinches the surface.
        try assertGenerationFails(
            [
                try hosted("opening.a", offset: 0, width: 24, sill: 0, head: 36, kind: doorKind()),
                try hosted("opening.b", offset: 24, width: 24, sill: 36, head: 84, kind: doorKind())
            ],
            .openingsTouchAtCorner(wall: "wall.a", first: "opening.a", second: "opening.b"),
            "openings touching at a corner"
        )
        try assertGenerationFails(
            [try rawOpening("opening.full", offset: 0, width: wallLength, sill: 0, head: wallHeight)],
            .wallConsumedByOpenings(wall: "wall.a"),
            "opening that consumes the whole wall"
        )
        try assertGenerationFails(
            [try hosted("opening.test", host: "wall.other", offset: 24, width: 36, kind: doorKind())],
            .openingHostMismatch(wall: "wall.a", opening: "opening.test"),
            "opening hosted by another wall"
        )

        // Touching openings that share a jamb are valid, which keeps the corner check honest.
        let sharedJamb = try generationError([
            try hosted("opening.a", offset: 0, width: 24, sill: 0, head: 84, kind: doorKind()),
            try hosted("opening.b", offset: 24, width: 24, sill: 0, head: 84, kind: doorKind())
        ])
        XCTAssertNil(sharedJamb)
    }

    func testZeroLengthWallReturnsTypedErrorWithoutVolume() throws {
        let wall = try Fixtures.wall("wall.a", from: "node.a", to: "node.a")
        let point = try Fixtures.point(0, 0)
        XCTAssertThrowsError(
            try RoomArchitecturalWallVolumes.volume(
                wall: wall,
                start: point,
                end: point,
                openings: [],
                startExtension: 0,
                endExtension: 0
            )
        ) { error in
            XCTAssertEqual(error as? RoomWallVolumeError, .degenerateWall(wall: "wall.a"))
        }
    }

    // MARK: Negative controls

    /// The uncut wall must fail the declared-occupancy probes and the reveal transitions.
    func testNoCutoutControlFailsOccupancyAndRevealProbes() throws {
        let opening = try hosted("opening.door", offset: 24, width: 36, head: 84, kind: doorKind())
        let scene = try singleWallScene([])
        let volume = try generate(scene, wall: "wall.a")
        let frame = try wallFrame("wall.a", in: scene)
        let boxes = [Probe.Box.hosted(declared(opening), thickness: frame.thickness)]
        let mismatches = Probe.declaredOccupancyMismatches(frame: frame, boxes: boxes, mesh: volume.mesh)
        XCTAssertFalse(mismatches.isEmpty, "the no-cutout wall must fail the occupancy probes")
        let jambs = Probe.lineTransitions(from: -0.05, to: 3.098, at: { u in frame.point(u: u, v: 0, h: 1.0668) }, in: volume.mesh)
        XCTAssertNotEqual(jambs.coordinates, [0.6096, 1.524], "the no-cutout wall has no jamb transitions")
    }

    /// A painted quad over an uncut wall adds a single surface. It must fail closed-solid topology and
    /// occupancy inside the opening.
    func testPaintedQuadControlFailsTopologyAndOccupancy() throws {
        let opening = try hosted("opening.door", offset: 24, width: 36, head: 84, kind: doorKind())
        let scene = try singleWallScene([])
        let volume = try generate(scene, wall: "wall.a")
        let frame = try wallFrame("wall.a", in: scene)
        let probe = declared(opening)
        let half = frame.thickness / 2
        let corners = [
            frame.point(u: probe.offset, v: half, h: probe.sill),
            frame.point(u: probe.offset + probe.width, v: half, h: probe.sill),
            frame.point(u: probe.offset + probe.width, v: half, h: probe.head),
            frame.point(u: probe.offset, v: half, h: probe.head)
        ]
        let painted = try appendingQuad(to: volume.mesh, corners: corners, normal: frame.left)
        let report = RoomNeutralMeshValidator.closedSolidReport(painted)
        XCTAssertFalse(report.isClosedManifold, "a painted quad must leave open or non-manifold edges")
        let mismatches = Probe.declaredOccupancyMismatches(
            frame: frame,
            boxes: [Probe.Box.hosted(probe, thickness: frame.thickness)],
            mesh: painted
        )
        XCTAssertFalse(mismatches.isEmpty, "a painted quad must fail the occupancy probes")
    }

    private func appendingQuad(
        to mesh: RoomNeutralMesh,
        corners: [SIMD3<Double>],
        normal: SIMD3<Double>
    ) throws -> RoomNeutralMesh {
        let base = UInt32(mesh.positions.count)
        return try RoomNeutralMesh(
            name: mesh.name,
            positions: mesh.positions + corners,
            normals: mesh.normals + Array(repeating: normal, count: 4),
            tangents: mesh.tangents + Array(repeating: SIMD4<Double>(1, 0, 0, 1), count: 4),
            uv0: mesh.uv0 + Array(repeating: SIMD2<Double>(0, 0), count: 4),
            indices: mesh.indices + [base, base + 1, base + 2, base, base + 2, base + 3],
            submeshes: mesh.submeshes + [
                RoomNeutralSubmesh(materialSlot: 0, indexStart: mesh.indices.count, indexCount: 6)
            ]
        )
    }
}
