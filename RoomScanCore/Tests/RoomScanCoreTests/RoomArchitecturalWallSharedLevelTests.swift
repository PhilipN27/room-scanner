import Foundation
import XCTest
@testable import RoomScanCore

/// Round-8 B02 closure of one level that is both an aperture's head and another aperture's sill. The level, a 0.1 m base plus
/// 0.2 m, is not one double, so no single rounded height is conservative for both roles. A head rounds up and a sill rounds
/// down. The one-ulp band between the two heights is void in both aperture columns and solid in the pier between them.
///
/// The public-generator and far-translation tests take vertex containment from `RoomWallAuthoredVoidOracle` and triangle
/// containment from `OpenBoxFaceTest`. The pinched-head test takes both from `OpenBoxFaceTest`. Both oracles decide exactly
/// from the authored scene inputs, neither reads production placement, and neither uses a height tolerance. Occupancy probes
/// run in a rebased frame, where every probe point is exact.
final class RoomArchitecturalWallSharedLevelTests: XCTestCase {
    private typealias Probe = RoomWallVolumeProbes
    private typealias Oracle = RoomWallAuthoredVoidOracle
    private typealias Scenes = RoomWallCornerScenes
    private typealias Exact = RoomClearanceExactArithmetic
    private typealias Expansion = Exact.Expansion

    /// The base of the wall in meters. Its sum with the shared level's 0.2 m is the level that no double represents.
    private let baseElevation = 0.1
    /// Half of the 0.25 m thickness of the wall.
    private let half = 0.125
    /// A legal far-field translation of the scene in plan, in meters. Every coordinate of the translated scene is exact.
    private let farOrigin = SIMD2<Double>(32768, 32768)
    /// The plan columns of the lower aperture, the pier, and the upper aperture, in the rebased frame.
    private let lowerColumn = (lower: 0.5, upper: 1.5)
    private let pierColumn = (lower: 1.5, upper: 1.75)
    private let upperColumn = (lower: 1.75, upper: 2.75)

    // MARK: Scene and helpers

    /// One 3 m wall that runs along +x from `origin`, with two apertures that are apart. "opening.lower" spans 0.5 to 1.5 m, and
    /// its head is 0.2 m above the base. "opening.upper" spans 1.75 to 2.75 m, and its sill is 0.2 m above the base.
    private func sharedLevelScene(origin: SIMD2<Double>) throws -> RoomArchitecturalScene {
        try Scenes.scene(
            nodes: [
                try Scenes.node("node.p", origin.x, origin.y),
                try Scenes.node("node.a", origin.x + 3, origin.y)
            ],
            walls: [
                try Scenes.wall("wall.pa", from: "node.p", to: "node.a", thickness: 2 * half, baseElevation: baseElevation)
            ],
            openings: [
                try Scenes.portal("opening.lower", host: "wall.pa", offset: 0.5, sill: 0, head: 0.2),
                try Scenes.portal("opening.upper", host: "wall.pa", offset: 1.75, sill: 0.2, head: 0.4)
            ]
        )
    }

    /// The neutral mesh of one wall, from the public generator. A failed solid throws rather than skipping the wall.
    private func generatedWall(_ scene: RoomArchitecturalScene, _ name: String) throws -> RoomNeutralMesh {
        let output = try RoomNeutralSceneGenerator.generate(scene)
        return try XCTUnwrap(output.meshes.filter { $0.kind == .wall }.map(\.mesh).first { $0.name == name })
    }

    private func assertClosed(_ mesh: RoomNeutralMesh, file: StaticString = #filePath, line: UInt = #line) {
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        XCTAssertEqual(report.boundaryEdgeCount, 0, "open edges in \(mesh.name)", file: file, line: line)
        XCTAssertEqual(report.nonManifoldEdgeCount, 0, "non-manifold edges in \(mesh.name)", file: file, line: line)
        XCTAssertTrue(report.isOutwardOriented, "inward winding in \(mesh.name)", file: file, line: line)
    }

    /// The mesh with every position moved by `-origin`. The shift is exact for these origins, and the test checks that it adds
    /// back exactly.
    private func rebased(_ mesh: RoomNeutralMesh, by origin: SIMD2<Double>, file: StaticString = #filePath, line: UInt = #line) -> RoomNeutralMesh {
        let shift = SIMD3<Double>(origin.x, 0, origin.y)
        var copy = mesh
        copy.positions = mesh.positions.map { $0 - shift }
        for (local, world) in zip(copy.positions, mesh.positions) {
            XCTAssertEqual(local + shift, world, "the rebased coordinate is not exact", file: file, line: line)
        }
        return copy
    }

    /// The corners of every triangle of `mesh`, in index order.
    private func triangles(of mesh: RoomNeutralMesh) -> [[SIMD3<Double>]] {
        stride(from: 0, to: mesh.indices.count, by: 3).map { first in
            (0..<3).map { mesh.positions[Int(mesh.indices[first + $0])] }
        }
    }

    /// The largest double at or below an exact value and the smallest at or above it, found by exact comparison.
    private func bracket(_ value: Expansion) throws -> (below: Double, above: Double) {
        let nearest = Exact.rounded(value)
        var candidates = [nearest]
        var low = nearest
        var high = nearest
        for _ in 0..<3 {
            low = low.nextDown
            high = high.nextUp
            candidates += [low, high]
        }
        func order(_ candidate: Double) -> Int {
            Exact.sign(Exact.difference(Exact.expansion(candidate), value))
        }
        let below = try XCTUnwrap(candidates.filter { order($0) <= 0 }.max())
        let above = try XCTUnwrap(candidates.filter { order($0) >= 0 }.min())
        return (below, above)
    }

    /// The number of horizontal triangles at `height` whose corners all lie in the closed plan range `columns`.
    private func faceCount(_ triangles: [[SIMD3<Double>]], height: Double, columns: (lower: Double, upper: Double)) -> Int {
        triangles.filter { corners in
            corners.allSatisfy { $0.y == height && $0.x >= columns.lower && $0.x <= columns.upper }
        }.count
    }

    /// Checks the shared-level wall of `origin`. Every realized vertex and every realized triangle must lie outside both authored
    /// apertures, decided exactly in world coordinates. The band between the rounded-down sill and the rounded-up head must be
    /// void in the two aperture columns and solid in the pier, and occupancy in the rebased frame must match the authored
    /// volume at heights away from every face.
    private func assertSharedLevelWallStaysOutsideApertures(origin: SIMD2<Double>, file: StaticString = #filePath, line: UInt = #line) throws {
        let scene = try sharedLevelScene(origin: origin)
        let openings = scene.wallOpenings
        XCTAssertEqual(openings.count, 2, file: file, line: line)
        let mesh = try generatedWall(scene, "wall.pa")
        assertClosed(mesh, file: file, line: line)

        // Exact containment in world coordinates, from the authored centerline alone.
        let start = RoomArchitecturalPlanPoint(x: origin.x, z: origin.y)
        let end = RoomArchitecturalPlanPoint(x: origin.x + 3, z: origin.y)
        for point in mesh.positions {
            for opening in openings {
                XCTAssertFalse(
                    Oracle.strictlyInsideOpening(point, opening: opening, start: start, end: end, baseElevation: baseElevation, thickness: 2 * half),
                    "vertex \(point) lies strictly inside an aperture of wall.pa",
                    file: file,
                    line: line
                )
            }
        }
        // A triangle can cross an aperture with every corner outside it, so each triangle is tested against each box as well.
        let worldTriangles = triangles(of: mesh)
        for opening in openings {
            let box = OpenBoxFaceTest.authored(opening, origin: origin, baseElevation: baseElevation, half: half)
            for triangle in worldTriangles {
                XCTAssertTrue(box.separates(triangle), "triangle \(triangle) meets the open aperture \(opening.id.rawValue) of wall.pa", file: file, line: line)
            }
        }

        // The shared level is 0.1 + 0.2 exactly. Its two doubles bracket it one ulp apart, and the band between them is the one
        // the lattice must realize in two roles.
        let level = Exact.sum(Exact.expansion(baseElevation), Exact.expansion(0.2))
        let band = try bracket(level)
        XCTAssertLessThan(band.below, band.above, "the shared level must not be one double", file: file, line: line)
        XCTAssertEqual(band.below.nextUp, band.above, "the band must be one ulp", file: file, line: line)

        let local = rebased(mesh, by: origin, file: file, line: line)
        let localTriangles = triangles(of: local)
        XCTAssertGreaterThan(
            faceCount(localTriangles, height: band.above, columns: lowerColumn), 0,
            "opening.lower must realize its lintel at the rounded-up head height", file: file, line: line
        )
        XCTAssertEqual(
            faceCount(localTriangles, height: band.below, columns: lowerColumn), 0,
            "opening.lower must stay void through the band", file: file, line: line
        )
        XCTAssertGreaterThan(
            faceCount(localTriangles, height: band.below, columns: upperColumn), 0,
            "opening.upper must realize its sill at the rounded-down height", file: file, line: line
        )
        XCTAssertEqual(
            faceCount(localTriangles, height: band.above, columns: upperColumn), 0,
            "opening.upper must stay void through the band", file: file, line: line
        )
        XCTAssertEqual(
            faceCount(localTriangles, height: band.below, columns: pierColumn)
                + faceCount(localTriangles, height: band.above, columns: pierColumn),
            0,
            "the pier must stay solid through the band", file: file, line: line
        )

        // Occupancy in the rebased frame, at heights away from every face. A point is used only when the oracle places it inside
        // an aperture or inside solid wall outside both, so every expectation is authored.
        var voidProbes = 0
        var solidProbes = 0
        let localStart = RoomArchitecturalPlanPoint(x: 0, z: 0)
        let localEnd = RoomArchitecturalPlanPoint(x: 3, z: 0)
        for x in [0.2, 0.6, 1.0, 1.4, 1.6, 1.7, 1.8, 2.2, 2.7, 2.9] {
            for y in [0.15, 0.2, 0.25, 0.35, 0.4, 0.45, 0.6, 0.9, 2.5] {
                for z in [-0.05, 0.0, 0.05] {
                    let point = SIMD3<Double>(x, y, z)
                    let inAperture = openings.contains {
                        Oracle.strictlyInsideOpening(point, opening: $0, start: localStart, end: localEnd, baseElevation: baseElevation, thickness: 2 * half)
                    }
                    let inWall = Oracle.strictlyInsideWall(point, start: localStart, end: localEnd, baseElevation: baseElevation, height: 3, thickness: 2 * half)
                    if inAperture {
                        voidProbes += 1
                        XCTAssertEqual(Probe.occupancy(point, in: local), false, "wall.pa is solid inside an aperture at \(point)", file: file, line: line)
                    } else if inWall {
                        solidProbes += 1
                        XCTAssertEqual(Probe.occupancy(point, in: local), true, "wall.pa is void in its solid at \(point)", file: file, line: line)
                    }
                }
            }
        }
        XCTAssertGreaterThan(voidProbes, 0, file: file, line: line)
        XCTAssertGreaterThan(solidProbes, 0, file: file, line: line)
    }

    // MARK: Public generator

    /// The shared-level wall at the origin. Its head and sill sit one ulp apart, and each aperture stays empty in exact world
    /// coordinates, with the one-ulp band void in both columns and solid in the pier.
    func testSharedHeadAndSillLevelStaysOutsideBothAperturesThroughPublicGenerator() throws {
        try assertSharedLevelWallStaysOutsideApertures(origin: SIMD2<Double>(0, 0))
    }

    /// The same scene translated to (32768, 32768) m. The heights do not change under the translation, and the plan coordinates
    /// stay exact, so the same exact containment must hold.
    func testSharedHeadAndSillLevelStaysOutsideBothAperturesAtFarTranslation() throws {
        try assertSharedLevelWallStaysOutsideApertures(origin: farOrigin)
    }

    // MARK: Height bands and budget count the band between two heights of one level

    /// The lower portal's sill and the upper portal's head share one level, 0.2 m above the base, and the upper sill is 0.1 m.
    /// The wall's levels are 0, 0.1, the shared 0.2, 0.4, and the top. The shared level realizes to two heights, so the wall
    /// has six distinct heights: the base, the upper sill, the two shared heights, the lower head, and the top. Two cuts
    /// budget five height bands, which the realized wall uses exactly.
    private func tightBudgetScene() throws -> RoomArchitecturalScene {
        try Scenes.scene(
            nodes: [try Scenes.node("node.p", 0, 0), try Scenes.node("node.a", 3, 0)],
            walls: [try Scenes.wall("wall.pa", from: "node.p", to: "node.a", thickness: 2 * half, baseElevation: baseElevation)],
            openings: [
                try Scenes.portal("opening.lower", host: "wall.pa", offset: 0.5, sill: 0.2, head: 0.4),
                try Scenes.portal("opening.upper", host: "wall.pa", offset: 1.75, sill: 0.1, head: 0.2)
            ]
        )
    }

    func testSharedLevelBandsFillTheTwoCutHeightBandBudget() throws {
        XCTAssertEqual(try RoomWallLatticeBudget(cutEdgeCounts: [4, 4], wall: "wall.pa").heightBands, 5)
        let scene = try tightBudgetScene()
        let built = try RoomArchitecturalWallVolumes.volumes(
            for: scene,
            resources: RoomGeometryResources(limits: [.heightBands: 5])
        )
        XCTAssertEqual(built.count, 1)
        let wall = try XCTUnwrap(built.first)
        XCTAssertEqual(Set(wall.mesh.positions.map(\.y)).count, 6, "base, upper sill, two shared heights, lower head, and top")
        XCTAssertThrowsError(
            try RoomArchitecturalWallVolumes.volumes(for: scene, resources: RoomGeometryResources(limits: [.heightBands: 4]))
        ) { error in
            XCTAssertEqual(
                error as? RoomWallVolumeError,
                RoomWallVolumeError.resourceBudgetExceeded(wall: "wall.pa", resource: .heightBands, required: 5, limit: 4)
            )
        }
    }

    /// The upper head sits 2^-60 m below the shared level, where the lower sill stands. The two levels round into one bracket of
    /// doubles, so the realized ranges of the two apertures overlap by one ulp. The wall builds, the one-ulp band is void in both
    /// columns, and no realized vertex or triangle lies strictly inside either authored aperture.
    func testPinchedHeadBelowSharedSillRealizesOverlappingRangesConservatively() throws {
        let placement = try RoomWallPlacement(
            wall: try Scenes.wall("wall.pa", from: "node.p", to: "node.a", thickness: 2 * half, baseElevation: baseElevation),
            start: RoomArchitecturalPlanPoint(x: 0, z: 0),
            end: RoomArchitecturalPlanPoint(x: 3, z: 0),
            startExtension: 0,
            endExtension: 0
        )
        let lattice = RoomArchitecturalWallLattice(name: "wall.pa", placement: placement)
        let lower = RoomWallVolumeCut(name: "lower", plan: rectangle(0.5, 1.5), h0: Exact.expansion(0.2), h1: Exact.expansion(0.4))
        let sharedUpper = RoomWallVolumeCut(
            name: "upper", plan: rectangle(1.75, 2.75), h0: Exact.expansion(0), h1: Exact.expansion(0.2)
        )
        XCTAssertNoThrow(try lattice.build(cuts: [lower, sharedUpper]), "control: the exact shared level builds")

        let pinched = Exact.difference(Exact.expansion(0.2), Exact.expansion(pow(2, -60)))
        let upper = RoomWallVolumeCut(name: "upper", plan: rectangle(1.75, 2.75), h0: Exact.expansion(0), h1: pinched)
        let solid = try lattice.build(cuts: [lower, upper])
        let report = RoomNeutralMeshValidator.closedSolidReport(solid.mesh)
        XCTAssertEqual(report.boundaryEdgeCount, 0, "open edges")
        XCTAssertEqual(report.nonManifoldEdgeCount, 0, "non-manifold edges")
        XCTAssertTrue(report.isOutwardOriented, "inward winding")

        // The authored apertures as exact boxes in world coordinates. The wall runs along +x on the plane z = 0.
        let base = Exact.expansion(baseElevation)
        let depth = (Exact.expansion(-half), Exact.expansion(half))
        let lowerBox = OpenBoxFaceTest(
            x: (Exact.expansion(0.5), Exact.expansion(1.5)),
            y: (Exact.sum(base, Exact.expansion(0.2)), Exact.sum(base, Exact.expansion(0.4))),
            z: depth
        )
        let upperBox = OpenBoxFaceTest(
            x: (Exact.expansion(1.75), Exact.expansion(2.75)),
            y: (base, Exact.sum(base, pinched)),
            z: depth
        )
        for point in solid.mesh.positions {
            XCTAssertFalse(
                lowerBox.strictlyContains(point) || upperBox.strictlyContains(point),
                "vertex \(point) lies strictly inside an aperture"
            )
        }
        let worldTriangles = triangles(of: solid.mesh)
        for box in [lowerBox, upperBox] {
            for triangle in worldTriangles {
                XCTAssertTrue(box.separates(triangle), "triangle \(triangle) meets an open aperture")
            }
        }

        // The shared level brackets one ulp. The lower sill stands at the rounded-down height, the upper head at the rounded-up
        // height, and the band between them is void in both columns and solid in the pier.
        let band = try bracket(Exact.sum(base, Exact.expansion(0.2)))
        XCTAssertEqual(band.below.nextUp, band.above, "the shared level must straddle one ulp")
        XCTAssertGreaterThan(faceCount(worldTriangles, height: band.below, columns: lowerColumn), 0, "the lower sill must stand at the rounded-down height")
        XCTAssertEqual(faceCount(worldTriangles, height: band.below, columns: upperColumn), 0, "the upper void must stay open through the band")
        XCTAssertGreaterThan(faceCount(worldTriangles, height: band.above, columns: upperColumn), 0, "the upper head must stand at the rounded-up height")
        XCTAssertEqual(faceCount(worldTriangles, height: band.above, columns: lowerColumn), 0, "the lower void must stay open through the band")
        XCTAssertEqual(
            faceCount(worldTriangles, height: band.below, columns: pierColumn) + faceCount(worldTriangles, height: band.above, columns: pierColumn),
            0,
            "the pier must stay solid through the band"
        )

        // Occupancy at heights away from every face: inside each aperture, and in the solid beside and above them.
        let probes: [(point: SIMD3<Double>, solid: Bool)] = [
            (SIMD3(1.0, 0.4, 0), false),
            (SIMD3(2.25, 0.2, 0), false),
            (SIMD3(1.6, 0.2, 0), true),
            (SIMD3(1.0, 0.2, 0), true),
            (SIMD3(2.25, 0.35, 0), true)
        ]
        for probe in probes {
            XCTAssertEqual(Probe.occupancy(probe.point, in: solid.mesh), probe.solid, "occupancy at \(probe.point)")
        }
    }

    /// The counterclockwise plan rectangle from `u0` to `u1` across the full thickness of the wall.
    private func rectangle(_ u0: Double, _ u1: Double) -> [RoomWallExactPoint] {
        [
            RoomWallExactPoint(u: u0, v: -half),
            RoomWallExactPoint(u: u1, v: -half),
            RoomWallExactPoint(u: u1, v: half),
            RoomWallExactPoint(u: u0, v: half)
        ]
    }

    // MARK: Test oracle self-check

    /// The triangle oracle must separate known cases exactly, including triangles that touch an open face and one that crosses a
    /// box with every corner outside it.
    func testOpenBoxFaceTestSeparatesKnownTrianglesExactly() {
        let box = OpenBoxFaceTest(
            x: (Exact.expansion(0.5), Exact.expansion(1.5)),
            y: (Exact.expansion(0.25), Exact.expansion(0.5)),
            z: (Exact.expansion(-0.125), Exact.expansion(0.125))
        )
        XCTAssertFalse(box.separates([SIMD3<Double>(0.6, 0.3, 0), SIMD3<Double>(0.9, 0.3, 0), SIMD3<Double>(0.7, 0.4, 0.1)]), "inside")
        XCTAssertTrue(box.separates([SIMD3<Double>(1.6, 0.3, 0), SIMD3<Double>(1.7, 0.3, 0), SIMD3<Double>(1.6, 0.4, 0.1)]), "beside")
        XCTAssertTrue(box.separates([SIMD3<Double>(0.5, 0.3, 0), SIMD3<Double>(0.5, 0.3, 0.1), SIMD3<Double>(0.5, 0.4, 0.1)]), "on the low x face")
        XCTAssertTrue(box.separates([SIMD3<Double>(0.6, 0.5, 0), SIMD3<Double>(0.9, 0.5, 0), SIMD3<Double>(0.7, 0.5, 0.1)]), "on the top face")
        XCTAssertFalse(box.separates([SIMD3<Double>(0, 0.3, 0), SIMD3<Double>(2, 0.3, 0), SIMD3<Double>(1, 0.3, 0.5)]), "crossing")
    }
}

/// Decides exactly whether a triangle misses the open box of one authored aperture. The box is axis-aligned in the coordinates
/// it is given. A triangle misses the open box when one candidate axis puts the triangle's closed projection at or beyond the
/// open projection of the box. The candidates are the three box normals, the triangle normal, and the cross product of each
/// triangle edge with each box normal, which is the complete set for a triangle and a box.
private struct OpenBoxFaceTest {
    typealias Exact = RoomClearanceExactArithmetic
    typealias Expansion = Exact.Expansion

    let x: (Expansion, Expansion)
    let y: (Expansion, Expansion)
    let z: (Expansion, Expansion)

    /// The open box of `opening` on a wall that runs along +x from `origin`, with its centerline at `z = origin.y`. Every bound
    /// is an exact sum of stored doubles.
    static func authored(_ opening: RoomWallOpening, origin: SIMD2<Double>, baseElevation: Double, half: Double) -> OpenBoxFaceTest {
        let near = Exact.sum(Exact.expansion(origin.x), Exact.expansion(opening.startOffsetMeters))
        let far = Exact.sum(near, Exact.expansion(opening.widthMeters))
        let floor = Exact.sum(Exact.expansion(baseElevation), Exact.expansion(opening.sillHeightMeters))
        let ceiling = Exact.sum(Exact.expansion(baseElevation), Exact.expansion(opening.headHeightMeters))
        let front = Exact.sum(Exact.expansion(origin.y), Exact.expansion(-half))
        let back = Exact.sum(Exact.expansion(origin.y), Exact.expansion(half))
        return OpenBoxFaceTest(x: (near, far), y: (floor, ceiling), z: (front, back))
    }

    /// True when no point of the triangle with these corners lies strictly inside the box.
    func separates(_ triangle: [SIMD3<Double>]) -> Bool {
        let corners = triangle.map(OpenBoxExactVector.init)
        let edges = corners.indices.map { corners[($0 + 1) % corners.count] - corners[$0] }
        let normals = [OpenBoxExactVector.unitX, OpenBoxExactVector.unitY, OpenBoxExactVector.unitZ]
        var axes = normals + [edges[0].cross(edges[1])]
        for edge in edges {
            for normal in normals {
                axes.append(edge.cross(normal))
            }
        }
        let boxCorners = [x.0, x.1].flatMap { cx in
            [y.0, y.1].flatMap { cy in
                [z.0, z.1].map { cz in OpenBoxExactVector(x: cx, y: cy, z: cz) }
            }
        }
        for axis in axes where !axis.isZero {
            let triangleRange = Self.range(corners.map { axis.dot($0) })
            let boxRange = Self.range(boxCorners.map { axis.dot($0) })
            // The triangle is closed and the box is open, so a shared boundary value separates them.
            if Exact.sign(Exact.difference(triangleRange.high, boxRange.low)) <= 0
                || Exact.sign(Exact.difference(triangleRange.low, boxRange.high)) >= 0 {
                return true
            }
        }
        return false
    }

    /// True when `point` lies strictly inside the open box on all three axes, decided exactly.
    func strictlyContains(_ point: SIMD3<Double>) -> Bool {
        let corner = OpenBoxExactVector(point)
        let axes = [(corner.x, x), (corner.y, y), (corner.z, z)]
        return axes.allSatisfy { axis in
            Exact.sign(Exact.difference(axis.0, axis.1.0)) > 0 && Exact.sign(Exact.difference(axis.1.1, axis.0)) > 0
        }
    }

    private static func range(_ values: [Expansion]) -> (low: Expansion, high: Expansion) {
        var low = values[0]
        var high = values[0]
        for value in values.dropFirst() {
            if Exact.sign(Exact.difference(value, low)) < 0 {
                low = value
            }
            if Exact.sign(Exact.difference(value, high)) > 0 {
                high = value
            }
        }
        return (low, high)
    }
}

/// Exact three-vectors for `OpenBoxFaceTest`. Every coordinate is an expansion of stored doubles or of their exact sums.
private struct OpenBoxExactVector {
    typealias Exact = RoomClearanceExactArithmetic

    let x: Exact.Expansion
    let y: Exact.Expansion
    let z: Exact.Expansion

    static let unitX = OpenBoxExactVector(x: Exact.expansion(1), y: Exact.expansion(0), z: Exact.expansion(0))
    static let unitY = OpenBoxExactVector(x: Exact.expansion(0), y: Exact.expansion(1), z: Exact.expansion(0))
    static let unitZ = OpenBoxExactVector(x: Exact.expansion(0), y: Exact.expansion(0), z: Exact.expansion(1))

    init(x: Exact.Expansion, y: Exact.Expansion, z: Exact.Expansion) {
        self.x = x
        self.y = y
        self.z = z
    }

    init(_ point: SIMD3<Double>) {
        x = Exact.expansion(point.x)
        y = Exact.expansion(point.y)
        z = Exact.expansion(point.z)
    }

    static func - (lhs: OpenBoxExactVector, rhs: OpenBoxExactVector) -> OpenBoxExactVector {
        OpenBoxExactVector(
            x: Exact.difference(lhs.x, rhs.x),
            y: Exact.difference(lhs.y, rhs.y),
            z: Exact.difference(lhs.z, rhs.z)
        )
    }

    func cross(_ other: OpenBoxExactVector) -> OpenBoxExactVector {
        OpenBoxExactVector(
            x: Exact.difference(Exact.product(y, other.z), Exact.product(z, other.y)),
            y: Exact.difference(Exact.product(z, other.x), Exact.product(x, other.z)),
            z: Exact.difference(Exact.product(x, other.y), Exact.product(y, other.x))
        )
    }

    func dot(_ other: OpenBoxExactVector) -> Exact.Expansion {
        Exact.sum(Exact.sum(Exact.product(x, other.x), Exact.product(y, other.y)), Exact.product(z, other.z))
    }

    var isZero: Bool {
        [x, y, z].allSatisfy { Exact.sign($0) == 0 }
    }
}
