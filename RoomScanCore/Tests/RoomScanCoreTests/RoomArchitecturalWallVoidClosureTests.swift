import Foundation
import XCTest
@testable import RoomScanCore

/// Round-7 closure of positive-area voids. The public generator must never occupy a representable point inside an authored
/// aperture, including at a legal far-field translation, and a zero-area acute contact must stay valid.
///
/// Expected containment comes from `RoomWallAuthoredVoidOracle`, which decides world-space containment exactly from the
/// node and opening inputs. It never reads production placement and never transposes a frame. A translated scene is probed
/// in a rebased frame: each mesh coordinate is a double near the translation, so subtracting the exact translation is exact
/// and every probe point stays representable.
final class RoomArchitecturalWallVoidClosureTests: XCTestCase {
    private typealias Probe = RoomWallVolumeProbes
    private typealias Oracle = RoomWallAuthoredVoidOracle
    private typealias Stored = RoomWallStoredOverlap
    private typealias Scenes = RoomWallCornerScenes

    /// Half of the 0.25 m thickness of every right-angle witness. It is also the miter offset of the joint.
    private let half = 0.125
    /// The shortfalls of the positive-overlap matrix. Each is a power of two, so every offset is exact in binary.
    private let shortfallMatrix: [Double] = [0x1p-20, 0x1p-30, 0x1p-33, 0x1p-34, 0x1p-35, 0x1p-36, 0x1p-40]
    /// A legal far-field translation of the right-angle witness, in meters. One ulp at this magnitude is 2^-37 m, so the
    /// shortfall 2^-40 m is below one ulp and the realized corners must round to distinct positions or not at all.
    private let farOrigin = SIMD2<Double>(32768, 32768)
    /// The stored unit direction of "wall.pb" from (0, 0) to (3, 4), as the generator stores it: 3 / 5 and 4 / 5, each rounded once.
    private let unitX = 3.0 / 5.0
    private let unitZ = 4.0 / 5.0
    /// Half thickness of "wall.pb" in the acute contact. It is a power of two, so the face is exact in binary.
    private let contactHalfB = 0.5
    /// Half thickness of the void host "wall.pa" in the acute contact.
    private let contactHalfA = 0.125
    /// One step of the acute contact. A positive step drives the portal into "wall.pb", and a negative step leaves it clear.
    private let oneStep = 0x1p-17

    // MARK: Helpers

    /// The neutral mesh of every wall of `scene`, from the public generator. A failed solid throws rather than skipping a wall.
    private func generatedWalls(_ scene: RoomArchitecturalScene) throws -> [RoomNeutralMesh] {
        let output = try RoomNeutralSceneGenerator.generate(scene)
        return output.meshes.filter { $0.kind == .wall }.map(\.mesh)
    }

    /// The neutral mesh of one wall, from the public generator.
    private func generatedWall(_ scene: RoomArchitecturalScene, _ name: String) throws -> RoomNeutralMesh {
        let walls = try generatedWalls(scene)
        return try XCTUnwrap(walls.first { $0.name == name })
    }

    private func assertClosed(_ mesh: RoomNeutralMesh, file: StaticString = #filePath, line: UInt = #line) {
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        XCTAssertEqual(report.boundaryEdgeCount, 0, "open edges in \(mesh.name)", file: file, line: line)
        XCTAssertEqual(report.nonManifoldEdgeCount, 0, "non-manifold edges in \(mesh.name)", file: file, line: line)
        XCTAssertTrue(report.isOutwardOriented, "inward winding in \(mesh.name)", file: file, line: line)
    }

    /// The mesh with every position moved by `-origin`. The translation is exact here: each coordinate lies within a factor
    /// of two of the origin, so the difference is representable. The test checks that the shift adds back exactly.
    private func rebased(_ mesh: RoomNeutralMesh, by origin: SIMD2<Double>, file: StaticString = #filePath, line: UInt = #line) -> RoomNeutralMesh {
        let shift = SIMD3<Double>(origin.x, 0, origin.y)
        var copy = mesh
        copy.positions = mesh.positions.map { $0 - shift }
        for (local, world) in zip(copy.positions, mesh.positions) {
            XCTAssertEqual(local + shift, world, "the rebased coordinate is not exact", file: file, line: line)
        }
        return copy
    }

    /// The right-angle witness at `origin`: "wall.pa" runs 3 m along +x to `origin + (3, 0)`, and "wall.pb" runs 3 m along +z.
    /// The portal on "wall.pa" starts `offset` from the node, so its void reaches into "wall.pb" by the shortfall.
    private func translatedRightAngleScene(origin: SIMD2<Double>, offset: Double) throws -> RoomArchitecturalScene {
        try Scenes.scene(
            nodes: [
                try Scenes.node("node.p", origin.x, origin.y),
                try Scenes.node("node.a", origin.x + 3, origin.y),
                try Scenes.node("node.b", origin.x, origin.y + 3)
            ],
            walls: [
                try Scenes.wall("wall.pa", from: "node.p", to: "node.a", thickness: 0.25),
                try Scenes.wall("wall.pb", from: "node.p", to: "node.b", thickness: 0.25)
            ],
            openings: [try Scenes.portal("opening.pa.void", host: "wall.pa", offset: offset)]
        )
    }

    /// Points strictly inside the aperture of the right-angle witness, in the rebased frame of "wall.pa". The grid spans the
    /// sliver between the jamb and the miter tip, and the oracle keeps only points that are inside the aperture.
    private func apertureSamples(shortfall d: Double, opening: RoomWallOpening) -> [SIMD3<Double>] {
        let us = [half - d / 2, half - d / 4, half - 3 * d / 4, half - d / 8, half]
        let vs = [-half / 2, 0, half / 4, half - d / 4, half - d / 2]
        let hs = [0.5, 1, 1.5]
        var points: [SIMD3<Double>] = []
        for u in us {
            for v in vs {
                for h in hs {
                    points.append(SIMD3<Double>(u, h, v))
                }
            }
        }
        return points.filter {
            Oracle.strictlyInsideOpening(
                $0,
                opening: opening,
                start: RoomArchitecturalPlanPoint(x: 0, z: 0),
                end: RoomArchitecturalPlanPoint(x: 3, z: 0),
                baseElevation: 0,
                thickness: 0.25
            )
        }
    }

    /// The binary-exact acute contact. "wall.pb" runs from (0, 0) toward (3, 4) with half thickness 1/2, so its left face
    /// is the line through (-unitZ / 2, unitX / 2) exactly. "wall.pa" runs along -x from the node (-unitZ / 2 + shift,
    /// unitX / 2 + 1/8), and its portal starts at that node. The portal corner on the left face of "wall.pa" is then the
    /// corner of "wall.pb" on its left face, so the contact has zero area and one corner. A positive shift drives the
    /// portal into "wall.pb". A negative shift leaves it clear. Without the portal, "wall.pb" is the baseline.
    private func acuteContactScene(shift: Double, opening: Bool) throws -> RoomArchitecturalScene {
        let startX = -unitZ / 2 + shift
        let startZ = unitX / 2 + contactHalfA
        let openings = try opening ? [Scenes.portal("opening.pa.void", host: "wall.pa", offset: 0)] : []
        return try Scenes.scene(
            nodes: [
                try Scenes.node("node.p", 0, 0),
                try Scenes.node("node.b", 3, 4),
                try Scenes.node("node.a0", startX, startZ),
                try Scenes.node("node.a1", startX - 3, startZ)
            ],
            walls: [
                try Scenes.wall("wall.pb", from: "node.p", to: "node.b", thickness: 2 * contactHalfB),
                try Scenes.wall("wall.pa", from: "node.a0", to: "node.a1", thickness: 2 * contactHalfA)
            ],
            openings: openings
        )
    }

    // MARK: Sibling wall

    /// The sibling-wall witness. "wall.pa" runs 4 m along +x from the node at (-1/8, 0), and its portal starts 1/8 m along it,
    /// so the left jamb of the aperture is the plane x = 0. "wall.pb" leaves the same node 5 m long toward (0.6, 0.8), and both
    /// walls end square at that node. The jamb crosses "wall.pb", so the aperture must stay empty in "wall.pb" even where the
    /// realized solid of "wall.pb" would have reached it by a few units in the last place.
    func testSiblingWallStaysEmptyInsideAuthoredApertureThroughPublicGenerator() throws {
        let scene = try Scenes.scene(
            nodes: [
                try Scenes.node("node.p", -0.125, 0),
                try Scenes.node("node.a", 3.875, 0),
                try Scenes.node("node.b", 2.875, 4)
            ],
            walls: [
                try Scenes.wall("wall.pa", from: "node.p", to: "node.a", thickness: 0.25, startJoin: .butt),
                try Scenes.wall("wall.pb", from: "node.p", to: "node.b", thickness: 0.25, startJoin: .butt)
            ],
            openings: [try Scenes.portal("opening.pa.void", host: "wall.pa", offset: 0.125)]
        )
        let aperture = try XCTUnwrap(scene.wallOpenings.first)
        let neighbor = try generatedWall(scene, "wall.pb")
        assertClosed(neighbor)

        let start = RoomArchitecturalPlanPoint(x: -0.125, z: 0)
        let hostEnd = RoomArchitecturalPlanPoint(x: 3.875, z: 0)
        let neighborEnd = RoomArchitecturalPlanPoint(x: 2.875, z: 4)
        var inside: [SIMD3<Double>] = []
        for x in [0x1p-58, 0x1p-54, 0x1p-50, 0x1p-40, 0x1p-30, 0x1p-20, 1.0 / 64] {
            for z in [-1.0 / 32, 1.0 / 16, 3.0 / 32] {
                for y in [0.5, 1.0, 1.5] {
                    let point = SIMD3<Double>(x, y, z)
                    let inAperture = Oracle.strictlyInsideOpening(
                        point,
                        opening: aperture,
                        start: start,
                        end: hostEnd,
                        baseElevation: 0,
                        thickness: 0.25
                    )
                    let inNeighbor = Oracle.strictlyInsideWall(
                        point,
                        start: start,
                        end: neighborEnd,
                        baseElevation: 0,
                        height: 3,
                        thickness: 0.25
                    )
                    if inAperture && inNeighbor {
                        inside.append(point)
                    }
                }
            }
        }
        XCTAssertTrue(inside.contains(SIMD3<Double>(0x1p-58, 1, 1.0 / 16)), "the witness must be inside the aperture and wall.pb")
        XCTAssertGreaterThan(inside.count, 1)
        for point in inside {
            XCTAssertEqual(Probe.occupancy(point, in: neighbor), false, "wall.pb is solid inside the aperture at \(point)")
        }
    }

    // MARK: Legal far-field translation

    /// The right-angle witness at (32768, 32768), a legal translation, for every shortfall of the matrix. Both walls generate
    /// closed through the public generator. The aperture samples are probed in the rebased frame, and every sample is
    /// empty in both walls, because the void reaches "wall.pa" through its own opening and "wall.pb" through the neighbor cut.
    func testLegalTranslatedRightAngleVoidStaysEmptyThroughPublicGeneratorAcrossShortfallMatrix() throws {
        for d in shortfallMatrix {
            let scene = try translatedRightAngleScene(origin: farOrigin, offset: half - d)
            let opening = try XCTUnwrap(scene.wallOpenings.first)
            let walls = try generatedWalls(scene)
            XCTAssertEqual(walls.map(\.name).sorted(), ["wall.pa", "wall.pb"], "d = \(d)")
            let samples = apertureSamples(shortfall: d, opening: opening)
            XCTAssertTrue(
                samples.contains(SIMD3<Double>(half - d / 2, 1, half - d / 4)),
                "the analytic witness must be an aperture sample at d = \(d)"
            )
            for mesh in walls {
                assertClosed(mesh)
                let local = rebased(mesh, by: farOrigin)
                for point in samples {
                    XCTAssertEqual(
                        Probe.occupancy(point, in: local),
                        false,
                        "\(mesh.name) is solid inside the aperture at \(point) with d = \(d)"
                    )
                }
            }
        }
    }

    // MARK: Binary-exact acute contact

    /// The binary-exact acute contact. The portal corner of "wall.pa" lies exactly on the left face of "wall.pb", and the
    /// other portal corners lie beyond that face, so the contact has zero area and one nonempty corner. The neighbor must
    /// stay bit-identical to its no-opening mesh and closed.
    func testBinaryExactAcuteContactLeavesNeighborBitIdenticalToNoOpening() throws {
        let contact = try acuteContactScene(shift: 0, opening: true)
        let baseline = try acuteContactScene(shift: 0, opening: false)

        // The exact oracle decides the contact before any production overlap is used. The face of "wall.pb" is its left face,
        // at v = +1/2. The portal corners are (u, v) = (0, +1/8), (0, -1/8), (1, +1/8), and (1, -1/8) of "wall.pa", and the
        // corner at u = 0, v = +1/8 must be the only one on the face.
        let face = Oracle.Frame(
            start: RoomArchitecturalPlanPoint(x: 0, z: 0),
            end: RoomArchitecturalPlanPoint(x: 3, z: 4),
            baseElevation: 0
        )
        let startX = -unitZ / 2
        let startZ = unitX / 2 + contactHalfA
        let voidCorners = [(0.0, contactHalfA), (0.0, -contactHalfA), (1.0, contactHalfA), (1.0, -contactHalfA)].map { u, v in
            SIMD3<Double>(startX - u, 0, startZ - v)
        }
        let signs = voidCorners.map { face.signAcross($0, minus: contactHalfB) }
        XCTAssertEqual(signs.filter { $0 == 0 }.count, 1, "exactly one void corner lies on the face: \(signs)")
        XCTAssertEqual(signs[0], 0, "the corner (u 0, v +1/8) must lie on the face exactly")
        XCTAssertTrue(signs.dropFirst().allSatisfy { $0 > 0 }, "the other corners lie beyond the face: \(signs)")

        let corners = try Stored.exactOverlapCorners(of: "opening.pa.void", inWall: "wall.pb", in: contact)
        XCTAssertFalse(corners.isEmpty, "the exact contact must be nonempty")
        XCTAssertFalse(Stored.hasPositiveArea(corners), "the exact contact has zero area")

        let neighbor = try generatedWall(contact, "wall.pb")
        XCTAssertEqual(neighbor, try generatedWall(baseline, "wall.pb"), "zero-area contact must not cut wall.pb")
        assertClosed(neighbor)
        assertClosed(try generatedWall(contact, "wall.pa"))
    }

    /// One step past the contact, the portal enters "wall.pb" by 2^-17 m, so the overlap has positive area and must cut the
    /// neighbor. The stored witness must be empty in "wall.pb".
    func testBinaryExactAcuteOverlapOneStepPastContactCutsNeighbor() throws {
        let overlapping = try acuteContactScene(shift: oneStep, opening: true)
        let baseline = try acuteContactScene(shift: 0, opening: false)
        let corners = try Stored.exactOverlapCorners(of: "opening.pa.void", inWall: "wall.pb", in: overlapping)
        XCTAssertTrue(Stored.hasPositiveArea(corners), "one step past contact is a positive overlap")
        let witness = try Stored.overlap(of: "opening.pa.void", inWall: "wall.pb", in: overlapping)
        let neighbor = try generatedWall(overlapping, "wall.pb")
        XCTAssertNotEqual(neighbor, try generatedWall(baseline, "wall.pb"), "a positive overlap must cut wall.pb")
        assertClosed(neighbor)
        XCTAssertEqual(Probe.occupancy(witness.point, in: neighbor), false)
    }

    /// One step clear of the contact, the portal stands 2^-17 m off "wall.pb", so the neighbor keeps its no-opening mesh.
    /// This separated control stays distinct from the zero-area contact above.
    func testBinaryExactAcuteSeparatedOneStepPastContactLeavesNeighborBitIdenticalToNoOpening() throws {
        let separated = try acuteContactScene(shift: -oneStep, opening: true)
        let baseline = try acuteContactScene(shift: 0, opening: false)
        let corners = try Stored.exactOverlapCorners(of: "opening.pa.void", inWall: "wall.pb", in: separated)
        XCTAssertFalse(Stored.hasPositiveArea(corners), "the separated void has no overlap")
        let neighbor = try generatedWall(separated, "wall.pb")
        XCTAssertEqual(neighbor, try generatedWall(baseline, "wall.pb"), "a separated void must not cut wall.pb")
        assertClosed(neighbor)
    }

    // MARK: World-to-plan inverse

    /// The stored frame of "wall.pa" is rounded, so its world-to-plan map must be the correctly rounded inverse of the frame
    /// matrix. The expected coordinates come from the test-owned oracle, which reads only the stored origin and axes.
    func testStoredFrameMapsWorldToPlanAsCorrectlyRoundedInverse() throws {
        let scene = try Scenes.scene(
            nodes: [try Scenes.node("node.p", 0.3, -0.7), try Scenes.node("node.a", 2.7, 1.1)],
            walls: [try Scenes.wall("wall.pa", from: "node.p", to: "node.a", thickness: 0.25)]
        )
        let placement = try Stored.placement(named: "wall.pa", in: scene)
        for i in 0...60 {
            for j in 0...20 {
                let u = Double(i) * 0.05
                let v = -0.125 + Double(j) * 0.0125
                let world = placement.point(u: u, v: v, h: 0.5)
                let local = placement.local(world)
                let expected = Oracle.roundedPlanCoordinates(world, origin: placement.origin, along: placement.along, left: placement.left)
                XCTAssertEqual(local.x, expected.x, "along at u = \(u), v = \(v)")
                XCTAssertEqual(local.y, expected.y, "across at u = \(u), v = \(v)")
                XCTAssertEqual(local.z, 0.5, "height at u = \(u), v = \(v)")
            }
        }
    }

    // MARK: Realized void levels

    /// The base 0.1 m plus the sill 0.2 m rounds up under round to nearest, and the base plus the head 0.4 m rounds down. Each
    /// realized vertex at a void level must lie on the outward side of the authored level, decided exactly: a sill at or below
    /// it and a head at or above it. The realized void then contains the authored aperture.
    func testRealizedVoidSillAndHeadStayOutsideTheAuthoredAperture() throws {
        typealias Exact = RoomClearanceExactArithmetic
        let scene = try Scenes.scene(
            nodes: [try Scenes.node("node.p", 0, 0), try Scenes.node("node.a", 3, 0)],
            walls: [try Scenes.wall("wall.pa", from: "node.p", to: "node.a", thickness: 0.25, baseElevation: 0.1)],
            openings: [try Scenes.portal("opening.pa.void", host: "wall.pa", offset: 0.5, sill: 0.2, head: 0.4)]
        )
        let mesh = try generatedWall(scene, "wall.pa")
        assertClosed(mesh)
        let sill = Exact.sum(Exact.expansion(0.1), Exact.expansion(0.2))
        let head = Exact.sum(Exact.expansion(0.1), Exact.expansion(0.4))
        let nearSill = mesh.positions.map(\.y).filter { abs($0 - 0.3) < 1e-9 }
        let nearHead = mesh.positions.map(\.y).filter { abs($0 - 0.5) < 1e-9 }
        XCTAssertFalse(nearSill.isEmpty, "the sill level must be realized")
        XCTAssertFalse(nearHead.isEmpty, "the head level must be realized")
        for y in nearSill {
            XCTAssertLessThanOrEqual(Exact.sign(Exact.difference(Exact.expansion(y), sill)), 0, "a realized sill at \(y) moved into the aperture")
        }
        for y in nearHead {
            XCTAssertGreaterThanOrEqual(Exact.sign(Exact.difference(Exact.expansion(y), head)), 0, "a realized head at \(y) moved into the aperture")
        }
    }
}
