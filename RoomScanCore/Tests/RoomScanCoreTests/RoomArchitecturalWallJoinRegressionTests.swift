import Foundation
import XCTest
@testable import RoomScanCore

/// Regression coverage for neighbor voids that overlap a wall by a positive area, and for miter joins
/// with unequal thicknesses. Scenes use public inputs and the public generators. Expected values come
/// from the analytic witnesses, from `RoomWallVolumeOracle`, which derives every miter from wall faces, and from
/// `RoomWallStoredOverlap`, which clips the stored Double geometry in decimal arithmetic.
final class RoomArchitecturalWallJoinRegressionTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures
    private typealias Probe = RoomWallVolumeProbes
    private typealias Oracle = RoomWallVolumeOracle
    private typealias Stored = RoomWallStoredOverlap

    /// Wall height of every witness, in meters. Every opening is below it.
    private let wallHeight = 3.0
    /// Half of the 0.25 m witness thickness. It is also the miter offset h of the witness.
    private let half = 0.125
    /// The disclosed shortfall d = 2^-17 m. A void that starts at h - d overlaps by d^2 / 2 = 2^-35 m^2.
    private let shortfall = 0x1p-17
    /// The sub-tolerance shortfall d = 2^-20 m. A void that starts at h - d overlaps by d^2 / 2 = 2^-41 m^2, which is
    /// below the former 1e-12 m^2 area cutoff.
    private let subToleranceShortfall = 0x1p-20
    /// The shortfalls of the positive-overlap matrix. Each is a power of two, so d and d^2 / 2 are exact in binary.
    private let shortfallMatrix: [Double] = [0x1p-20, 0x1p-30, 0x1p-33, 0x1p-34, 0x1p-35, 0x1p-36, 0x1p-40]
    /// The 6 inch thickness of the equal-thickness controls, in meters.
    private let sixInches = 0.1524
    private let root3 = 3.0.squareRoot()

    /// A plan node at a position in meters.
    private func node(_ name: String, _ x: Double, _ z: Double) throws -> RoomArchitecturalFloorNode {
        RoomArchitecturalFloorNode(id: try Fixtures.identifier(name), position: RoomArchitecturalPlanPoint(x: x, z: z))
    }

    /// A wall of the witness height. Its end at `end` is a miter, and its start uses `startJoin`.
    private func wall(
        _ name: String,
        from start: String,
        to end: String,
        thickness: Double,
        startJoin: RoomArchitecturalWallJoin = .miter
    ) throws -> RoomArchitecturalWall {
        RoomArchitecturalWall(
            id: try Fixtures.identifier(name),
            startNodeID: try Fixtures.identifier(start),
            endNodeID: try Fixtures.identifier(end),
            baseElevationMeters: 0,
            heightMeters: wallHeight,
            thicknessMeters: thickness,
            startJoin: startJoin,
            endJoin: .miter,
            leftFaceMaterialID: try Fixtures.identifier(Fixtures.finishMaterial),
            rightFaceMaterialID: try Fixtures.identifier(Fixtures.finishMaterial),
            coveBase: nil
        )
    }

    /// A portal with no casing, so its opening is only its void. It is 1 m wide and 2 m high from the floor.
    private func portal(_ name: String, host: String, offset: Double) throws -> RoomWallOpening {
        RoomWallOpening(
            id: try Fixtures.identifier(name),
            hostWallID: try Fixtures.identifier(host),
            startOffsetMeters: offset,
            widthMeters: 1,
            sillHeightMeters: 0,
            headHeightMeters: 2,
            ledgeDepthMeters: 0,
            kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: 0))
        )
    }

    /// A scene that declares the standard and canonical opening materials, so the neutral generator
    /// accepts any opening in it.
    private func scene(
        nodes: [RoomArchitecturalFloorNode],
        walls: [RoomArchitecturalWall],
        openings: [RoomWallOpening] = []
    ) throws -> RoomArchitecturalScene {
        try Fixtures.makeScene(
            materials: try Fixtures.standardMaterials() + RoomOpeningMaterialBindings.canonicalMaterials(),
            floorNodes: nodes,
            walls: walls,
            wallOpenings: openings
        )
    }

    /// Two walls leaving "node.p". "wall.pa" runs 3 m along +x to "node.a". "wall.pb" runs 3 m to `b`,
    /// so its interior angle with "wall.pa" is the angle of `b` from +x.
    private func cornerScene(
        toB b: (Double, Double),
        thicknessA: Double,
        thicknessB: Double,
        startJoinB: RoomArchitecturalWallJoin = .miter,
        openings: [RoomWallOpening] = []
    ) throws -> RoomArchitecturalScene {
        try scene(
            nodes: [try node("node.p", 0, 0), try node("node.a", 3, 0), try node("node.b", b.0, b.1)],
            walls: [
                try wall("wall.pa", from: "node.p", to: "node.a", thickness: thicknessA),
                try wall("wall.pb", from: "node.p", to: "node.b", thickness: thicknessB, startJoin: startJoinB)
            ],
            openings: openings
        )
    }

    /// The right-angle witness: "wall.pb" runs north from the node, and the portal on "wall.pa" sits at
    /// `offset` from the node. Both walls are 0.25 m thick.
    private func rightAngleScene(offset: Double?) throws -> RoomArchitecturalScene {
        try cornerScene(
            toB: (0, 3),
            thicknessA: 0.25,
            thicknessB: 0.25,
            openings: try offset.map { [try portal("opening.pa.void", host: "wall.pa", offset: $0)] } ?? []
        )
    }

    /// The ideal area of the acute overlap: the part of the void's corner triangle on the wall side of the miter. It is
    /// the exact value for ideal 60 degree geometry. The stored geometry differs from it by the input rounding bounded below.
    private func acuteOverlapArea(_ shortfall: Double) -> Double {
        shortfall * shortfall / (2 * 3.0.squareRoot())
    }

    /// The relative error that the stored acute area may carry against the ideal formula. The node positions, the frame
    /// directions, and the offset are doubles with rounding of at most 2^-52 each, and a perturbation of size e moves the
    /// overlap corner by about e. Dividing by the shortfall d gives a relative area error of order 2^-52 / d. The factor 16
    /// covers the geometry constants, and the wrong-factor check is far above it: an overlap off by sqrt(3) fails.
    private func acuteAreaBound(_ shortfall: Double) -> Double {
        16 * 0x1p-52 / shortfall
    }

    /// The acute 60 degree joint. "wall.pa" carries a portal whose void starts `shortfall` before the inner corner.
    private func acuteScene(shortfall: Double) throws -> RoomArchitecturalScene {
        try cornerScene(
            toB: (1.5, 1.5 * root3),
            thicknessA: 0.25,
            thicknessB: 0.25,
            openings: [try portal("opening.pa.void", host: "wall.pa", offset: half * root3 - shortfall)]
        )
    }

    private func wallNamed(_ name: String, in scene: RoomArchitecturalScene) throws -> RoomArchitecturalWall {
        try XCTUnwrap(scene.walls.first { $0.id.rawValue == name })
    }

    private func wallVolume(_ scene: RoomArchitecturalScene, _ name: String) throws -> RoomArchitecturalWallVolume {
        let volumes = try RoomArchitecturalWallVolumes.volumes(for: scene)
        return try XCTUnwrap(volumes.first { $0.wallID.rawValue == name })
    }

    /// The neutral mesh of one wall, produced by the public generator.
    private func generatedWall(_ scene: RoomArchitecturalScene, _ name: String) throws -> RoomNeutralMesh {
        let output = try RoomNeutralSceneGenerator.generate(scene)
        return try XCTUnwrap(output.meshes.first { $0.kind == .wall && $0.mesh.name == name }).mesh
    }

    /// Every wall mesh of a scene, from the public generator. A failed solid throws, so the test fails rather than
    /// skipping a wall.
    private func generatedWalls(_ scene: RoomArchitecturalScene) throws -> [RoomNeutralMesh] {
        let output = try RoomNeutralSceneGenerator.generate(scene)
        return output.meshes.filter { $0.kind == .wall }.map(\.mesh)
    }

    private func assertClosed(_ mesh: RoomNeutralMesh, file: StaticString = #filePath, line: UInt = #line) {
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        XCTAssertEqual(report.boundaryEdgeCount, 0, "open edges in \(mesh.name)", file: file, line: line)
        XCTAssertEqual(report.nonManifoldEdgeCount, 0, "non-manifold edges in \(mesh.name)", file: file, line: line)
        XCTAssertTrue(report.isOutwardOriented, "inward winding in \(mesh.name)", file: file, line: line)
    }

    /// The point must be outside every listed solid, with unambiguous probes.
    private func assertUnoccupied(
        _ point: SIMD3<Double>,
        in volumes: [RoomArchitecturalWallVolume],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        for volume in volumes {
            XCTAssertEqual(
                Probe.occupancy(point, in: volume.mesh),
                false,
                "\(volume.wallID.rawValue) is solid at \(point)",
                file: file,
                line: line
            )
        }
    }

    /// One matrix case. Both walls of the scene generate as closed solids from the public generator, and every witness
    /// point is outside both of them, so the void stays empty in each wall.
    private func assertMatrixCase(
        _ scene: RoomArchitecturalScene,
        witnesses: [SIMD3<Double>],
        label: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let walls = try generatedWalls(scene)
        XCTAssertEqual(walls.map(\.name).sorted(), ["wall.pa", "wall.pb"], label, file: file, line: line)
        for mesh in walls {
            assertClosed(mesh, file: file, line: line)
            for point in witnesses {
                XCTAssertEqual(
                    Probe.occupancy(point, in: mesh),
                    false,
                    "\(mesh.name) is solid at \(point) (\(label))",
                    file: file,
                    line: line
                )
            }
        }
    }

    /// The stored-geometry acute area must be positive, and within the input-rounding bound of the ideal formula.
    private func assertStoredAcuteArea(
        _ stored: Stored.Result,
        shortfall d: Double,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertGreaterThan(stored.area, 0, "the acute overlap at d = \(d) must have positive area", file: file, line: line)
        let ratio = Stored.double(stored.area / Stored.decimal(acuteOverlapArea(d)))
        XCTAssertLessThanOrEqual(
            abs(ratio - 1),
            acuteAreaBound(d),
            "stored acute area ratio \(ratio) at d = \(d) exceeds the input-rounding bound",
            file: file,
            line: line
        )
    }

    /// The analytic overlap of an opening's void with a neighbor wall. The area is the exact plan area of
    /// the intersection, and the point is the centroid of that intersection at mid-height of the overlap.
    private struct NeighborOverlap {
        let area: Double
        let point: SIMD3<Double>
    }

    private func overlap(
        of openingName: String,
        inWall neighbor: String,
        in scene: RoomArchitecturalScene
    ) throws -> NeighborOverlap {
        let opening = try XCTUnwrap(scene.wallOpenings.first { $0.id.rawValue == openingName })
        let host = try Oracle.frame(named: opening.hostWallID.rawValue, in: scene)
        let frame = try Oracle.frame(named: neighbor, in: scene)
        let box = Probe.Box.projected(Oracle.declared(opening), host: host, into: frame)
        let polygon = Probe.intersection(frame.outline, box.plan)
        let area = Probe.area(polygon)
        let low = max(box.h0, 0)
        let high = min(box.h1, frame.height)
        guard polygon.count >= 3, high > low else {
            return NeighborOverlap(area: area, point: .zero)
        }
        let center = polygon.reduce(SIMD2<Double>.zero, +) / Double(polygon.count)
        return NeighborOverlap(area: area, point: frame.point(u: center.x, v: center.y, h: (low + high) / 2))
    }

    // MARK: Positive overlaps

    /// The disclosed witness. The void of "wall.pa" starts at h - d, so its corner pokes d into "wall.pb".
    /// The solids share a triangle of area d^2 / 2 = 2^-35 m^2 at the joint, and that triangle is void.
    func testPositiveOverlapOfTwoToMinus35SquareMetersLeavesNeighborEmpty() throws {
        let scene = try rightAngleScene(offset: half - shortfall)
        let volumes = try RoomArchitecturalWallVolumes.volumes(for: scene)
        let corners = try Stored.exactOverlapCorners(of: "opening.pa.void", inWall: "wall.pb", in: scene)
        XCTAssertTrue(Stored.exactlyHalfSquare(corners, shortfall: shortfall), "the right-angle overlap is exactly d^2 / 2")
        let witness = try Stored.overlap(of: "opening.pa.void", inWall: "wall.pb", in: scene)
        assertUnoccupied(witness.point, in: volumes)
        // The exact point of the derivation: inside wall.pb, inside the void, and clear of both faces.
        assertUnoccupied(SIMD3<Double>(half - shortfall / 2, 1, half - shortfall / 4), in: volumes)
        try assertWallsMatchDeclaredGeometry(scene, volumes: volumes)
        try assertOpeningsStayEmpty(in: scene, volumes: volumes)
    }

    /// The same witness through the public neutral generator: the neighbor is closed and empty in the void.
    func testPositiveOverlapThroughPublicGeneratorLeavesNeighborClosedAndEmpty() throws {
        let scene = try rightAngleScene(offset: half - shortfall)
        let witness = try overlap(of: "opening.pa.void", inWall: "wall.pb", in: scene)
        let neighbor = try generatedWall(scene, "wall.pb")
        assertClosed(neighbor)
        XCTAssertEqual(Probe.occupancy(witness.point, in: neighbor), false)
    }

    /// The acute variant: at a 60 degree joint, the void of "wall.pa" starts a shortfall d before the inner
    /// corner, so its corner cuts a thin sliver of "wall.pb". That sliver is void.
    func testPositiveOverlapAtAcuteJointLeavesNeighborEmpty() throws {
        let scene = try acuteScene(shortfall: shortfall)
        let volumes = try RoomArchitecturalWallVolumes.volumes(for: scene)
        let stored = try Stored.overlap(of: "opening.pa.void", inWall: "wall.pb", in: scene)
        XCTAssertGreaterThan(Stored.double(stored.area), 1e-12, "the acute overlap must exceed the former plan area tolerance")
        XCTAssertLessThan(Stored.double(stored.area), 1e-9, "the acute overlap is a sliver")
        assertUnoccupied(stored.point, in: volumes)
        try assertWallsMatchDeclaredGeometry(scene, volumes: volumes)
        try assertOpeningsStayEmpty(in: scene, volumes: volumes)
    }

    /// The sub-tolerance witness through the public generator. Its overlap is d^2 / 2 = 2^-41 m^2, below the
    /// former cutoff, so the classification must decide it exactly. The neighbor stays closed, and the analytic
    /// point (h - d/2, 1, h - d/4) lies strictly inside both the void and the neighbor, so it must be empty.
    func testSubToleranceOverlapThroughPublicGeneratorCutsNeighborExactly() throws {
        let d = subToleranceShortfall
        let scene = try rightAngleScene(offset: half - d)
        let corners = try Stored.exactOverlapCorners(of: "opening.pa.void", inWall: "wall.pb", in: scene)
        XCTAssertTrue(Stored.exactlyHalfSquare(corners, shortfall: d), "the right-angle overlap is exactly d^2 / 2 = 2^-41 m^2")
        let witness = try Stored.overlap(of: "opening.pa.void", inWall: "wall.pb", in: scene)

        let analytic = SIMD3<Double>(half - d / 2, 1, half - d / 4)
        let neighbor = try generatedWall(scene, "wall.pb")
        assertClosed(neighbor)
        XCTAssertEqual(Probe.occupancy(analytic, in: neighbor), false)
        XCTAssertEqual(Probe.occupancy(witness.point, in: neighbor), false)

        let volumes = try RoomArchitecturalWallVolumes.volumes(for: scene)
        assertUnoccupied(analytic, in: volumes)
        try assertWallsMatchDeclaredGeometry(scene, volumes: volumes)
        try assertOpeningsStayEmpty(in: scene, volumes: volumes)
    }

    /// The acute witness through the public generator. The miter plane through the inner corner clips the
    /// overlap triangle, which leaves a right triangle with legs d and d / sqrt(3). Its area is
    /// d^2 / (2 sqrt(3)) = 2^-35 / sqrt(3) m^2 for the shortfall d = 2^-17. The stored geometry is clipped in decimal
    /// arithmetic, and it must agree with that ideal within the input-rounding bound. The neighbor must stay closed and
    /// empty at its stored witness.
    func testAcuteOverlapThroughPublicGeneratorLeavesNeighborClosedAndEmpty() throws {
        let scene = try acuteScene(shortfall: shortfall)
        let stored = try Stored.overlap(of: "opening.pa.void", inWall: "wall.pb", in: scene)
        assertStoredAcuteArea(stored, shortfall: shortfall)
        let neighbor = try generatedWall(scene, "wall.pb")
        assertClosed(neighbor)
        XCTAssertEqual(Probe.occupancy(stored.point, in: neighbor), false)
    }

    /// The acute sub-tolerance control, d = 2^-20 m. Its overlap is 2^-41 / sqrt(3) m^2, below the former cutoff.
    /// The stored geometry is clipped in decimal arithmetic, so the area is checked against the ideal formula with the
    /// input-rounding bound, not with a fixed tolerance.
    func testSubToleranceAcuteOverlapThroughPublicGeneratorLeavesNeighborClosedAndEmpty() throws {
        let scene = try acuteScene(shortfall: subToleranceShortfall)
        let stored = try Stored.overlap(of: "opening.pa.void", inWall: "wall.pb", in: scene)
        XCTAssertLessThan(Stored.double(stored.area), 1e-12, "the acute witness must sit below the former area tolerance")
        assertStoredAcuteArea(stored, shortfall: subToleranceShortfall)
        let neighbor = try generatedWall(scene, "wall.pb")
        assertClosed(neighbor)
        XCTAssertEqual(Probe.occupancy(stored.point, in: neighbor), false)
    }

    // MARK: Positive-overlap matrix

    /// Right angle, every shortfall in the matrix. Both walls generate closed through the public generator, which must
    /// not throw, and the overlap is empty in both. The area is exactly d^2 / 2.
    func testRightAnglePositiveOverlapMatrixGeneratesClosedWallsEmptyInTheVoid() throws {
        for d in shortfallMatrix {
            let scene = try rightAngleScene(offset: half - d)
            let corners = try Stored.exactOverlapCorners(of: "opening.pa.void", inWall: "wall.pb", in: scene)
            XCTAssertTrue(Stored.exactlyHalfSquare(corners, shortfall: d), "the right-angle overlap at d = \(d) is exactly d^2 / 2")
            let witness = try Stored.overlap(of: "opening.pa.void", inWall: "wall.pb", in: scene)
            let analytic = SIMD3<Double>(half - d / 2, 1, half - d / 4)
            try assertMatrixCase(scene, witnesses: [analytic, witness.point], label: "right angle, d = \(d)")
        }
    }

    /// Acute angle, every shortfall in the matrix. The stored-geometry area agrees with the ideal formula within the
    /// input-rounding bound, both walls generate closed, and the overlap is empty in both.
    func testAcutePositiveOverlapMatrixGeneratesClosedWallsEmptyInTheVoid() throws {
        for d in shortfallMatrix {
            let scene = try acuteScene(shortfall: d)
            let stored = try Stored.overlap(of: "opening.pa.void", inWall: "wall.pb", in: scene)
            assertStoredAcuteArea(stored, shortfall: d)
            try assertMatrixCase(scene, witnesses: [stored.point], label: "acute, d = \(d)")
        }
    }

    // MARK: Exact positive-area classification

    /// `RoomWallExactSign.overlaps` decides positive area exactly. A 2^-41 m^2 sliver counts, and so does a contained
    /// triangle or sliver. A shared edge, a shared corner, a 2^-41 m gap, a contained point, and a contained segment do
    /// not. The answer does not depend on argument order.
    func testOverlapClassificationIsExactForSubToleranceSliversAndZeroAreaContact() {
        func polygon(_ corners: [(Double, Double)]) -> [RoomWallExactPoint] {
            corners.map { RoomWallExactPoint(u: $0.0, v: $0.1) }
        }
        let unit: [(Double, Double)] = [(0, 0), (1, 0), (1, 1), (0, 1)]
        func shifted(_ dx: Double, _ dy: Double) -> [RoomWallExactPoint] {
            polygon(unit.map { ($0.0 + dx, $0.1 + dy) })
        }
        let square = polygon(unit)
        XCTAssertTrue(RoomWallExactSign.overlaps(square, shifted(1 - 0x1p-41, 0)), "a 2^-41 m^2 sliver is positive area")
        XCTAssertTrue(RoomWallExactSign.overlaps(shifted(1 - 0x1p-41, 0), square), "the sliver is symmetric")
        XCTAssertTrue(RoomWallExactSign.overlaps(square, shifted(0.25, 0.25)), "a contained overlap is positive area")
        XCTAssertTrue(
            RoomWallExactSign.overlaps(square, polygon([(0.25, 0.25), (0.5, 0.25), (0.25, 0.5)])),
            "a contained triangle is positive area"
        )
        XCTAssertTrue(
            RoomWallExactSign.overlaps(square, polygon([(0, 0), (0x1p-20, 0), (0, 0x1p-20)])),
            "a contained sliver at a corner is positive area"
        )
        XCTAssertFalse(RoomWallExactSign.overlaps(square, shifted(1, 0)), "a shared edge has zero area")
        XCTAssertFalse(RoomWallExactSign.overlaps(square, shifted(1, 1)), "a shared corner has zero area")
        XCTAssertFalse(RoomWallExactSign.overlaps(square, shifted(1 + 0x1p-41, 0)), "a gap is not an overlap")
        XCTAssertFalse(
            RoomWallExactSign.overlaps(square, polygon([(0.25, 0.25), (0.25, 0.25), (0.25, 0.25)])),
            "a contained point has zero area"
        )
        XCTAssertFalse(
            RoomWallExactSign.overlaps(square, polygon([(0.25, 0.5), (0.75, 0.5), (0.5, 0.5)])),
            "a contained line segment has zero area"
        )
    }

    // MARK: Near-miter offsets

    /// Offsets h - d, h, and h + d through both public paths. Only the positive overlap cuts the neighbor.
    /// Tangent contact at h and clear separation at h + d leave its mesh bit-identical to the no-opening scene.
    func testNearMissOffsetsCutOnlyThePositiveOverlapThroughPublicGenerator() throws {
        let plain = try rightAngleScene(offset: nil)
        let baselineMesh = try generatedWall(plain, "wall.pb")
        let baselineVolume = try wallVolume(plain, "wall.pb")
        assertClosed(baselineMesh)

        let overlapping = try rightAngleScene(offset: half - shortfall)
        let cut = try generatedWall(overlapping, "wall.pb")
        XCTAssertNotEqual(cut, baselineMesh, "h - d overlaps wall.pb and must cut it")
        assertClosed(cut)
        let witness = try overlap(of: "opening.pa.void", inWall: "wall.pb", in: overlapping)
        XCTAssertEqual(Probe.occupancy(witness.point, in: cut), false)

        for (label, offset) in [("h", half), ("h + d", half + shortfall)] {
            let scene = try rightAngleScene(offset: offset)
            let mesh = try generatedWall(scene, "wall.pb")
            XCTAssertEqual(mesh, baselineMesh, "offset \(label) touches or clears wall.pb and must not cut it")
            let volume = try wallVolume(scene, "wall.pb")
            XCTAssertEqual(volume, baselineVolume, "offset \(label) changes the volume of wall.pb")
        }
    }

    // MARK: Unequal thickness joins

    /// The 0.25 m and 0.50 m obtuse witness. Its interior angle is about 126.9 degrees. The inner corner is
    /// P + (7/32, 1/8) and the outer corner is P - (7/32, 1/8), in meters. The joint meets there, not on the
    /// centerline bisector, which would leave an exposed shoulder on the thick wall.
    func testUnequalThicknessObtuseJointMeetsMatchingFaceIntersections() throws {
        let joint = try XCTUnwrap(Oracle.corners(
            Oracle.Leg(direction: SIMD2<Double>(1, 0), halfThickness: 0.125),
            Oracle.Leg(direction: SIMD2<Double>(-0.6, 0.8), halfThickness: 0.25)
        ))
        XCTAssertEqual(joint.inner.x, 7.0 / 32, accuracy: 1e-12)
        XCTAssertEqual(joint.inner.y, 1.0 / 8, accuracy: 1e-12)
        XCTAssertEqual(joint.outer.x, -7.0 / 32, accuracy: 1e-12)
        XCTAssertEqual(joint.outer.y, -1.0 / 8, accuracy: 1e-12)

        let scene = try cornerScene(toB: (-1.8, 2.4), thicknessA: 0.25, thicknessB: 0.5)
        let volumes = try RoomArchitecturalWallVolumes.volumes(for: scene)
        try assertWallsMatchDeclaredGeometry(scene, volumes: volumes)
        try assertMiterCapsMeetFaceCorners(scene, volumes: volumes, node: "node.p")
        try assertCornerUnionMatchesFaces(scene, volumes: volumes, node: "node.p")
    }

    /// An acute control with the same unequal thicknesses. Its caps meet the matching-face corners too.
    func testUnequalThicknessAcuteControlMeetsMatchingFaceIntersections() throws {
        let scene = try cornerScene(toB: (1.5, 1.5 * root3), thicknessA: 0.25, thicknessB: 0.5)
        let volumes = try RoomArchitecturalWallVolumes.volumes(for: scene)
        try assertWallsMatchDeclaredGeometry(scene, volumes: volumes)
        try assertMiterCapsMeetFaceCorners(scene, volumes: volumes, node: "node.p")
        try assertCornerUnionMatchesFaces(scene, volumes: volumes, node: "node.p")
    }

    /// Equal-thickness right, acute, and obtuse controls. At a right angle the inner corner is the
    /// half-thickness diagonal, so each cap spans half a thickness past the node.
    func testEqualThicknessRightAcuteObtuseControlsMeetMatchingFaceIntersections() throws {
        let halfSix = sixInches / 2
        let right = try XCTUnwrap(Oracle.corners(
            Oracle.Leg(direction: SIMD2<Double>(1, 0), halfThickness: halfSix),
            Oracle.Leg(direction: SIMD2<Double>(0, 1), halfThickness: halfSix)
        ))
        XCTAssertEqual(right.inner.x, halfSix, accuracy: 1e-12)
        XCTAssertEqual(right.inner.y, halfSix, accuracy: 1e-12)

        let controls: [(name: String, b: (Double, Double))] = [
            ("right", (0, 3)),
            ("acute", (1.5, 1.5 * root3)),
            ("obtuse", (-1.5, 1.5 * root3))
        ]
        for control in controls {
            let scene = try cornerScene(toB: control.b, thicknessA: sixInches, thicknessB: sixInches)
            let volumes = try RoomArchitecturalWallVolumes.volumes(for: scene)
            try assertWallsMatchDeclaredGeometry(scene, volumes: volumes)
            try assertMiterCapsMeetFaceCorners(scene, volumes: volumes, node: "node.p")
            try assertCornerUnionMatchesFaces(scene, volumes: volumes, node: "node.p")
        }
    }

    // MARK: Butt joins

    /// A butt join declares square ends. At an obtuse corner with unequal thicknesses, neither wall is
    /// mitered. "wall.pa" ends on x = 0 across its full thickness, and "wall.pb" ends perpendicular to its
    /// own centerline.
    func testButtJoinAtObtuseUnequalCornerKeepsSquareEnds() throws {
        let scene = try cornerScene(toB: (-1.8, 2.4), thicknessA: 0.25, thicknessB: 0.5, startJoinB: .butt)
        let volumes = try RoomArchitecturalWallVolumes.volumes(for: scene)
        try assertWallsMatchDeclaredGeometry(scene, volumes: volumes)
        XCTAssertNil(try Oracle.keep(of: try wallNamed("wall.pa", in: scene), atStart: true, in: scene))
        XCTAssertNil(try Oracle.keep(of: try wallNamed("wall.pb", in: scene), atStart: true, in: scene))

        let origin = SIMD2<Double>(0, 0)
        let paFrame = try Oracle.frame(named: "wall.pa", in: scene)
        let paAlong = SIMD2<Double>(paFrame.along.x, paFrame.along.z)
        let paCap = Oracle.capPlanPoints(
            of: try XCTUnwrap(volumes.first { $0.wallID.rawValue == "wall.pa" }).mesh,
            normal: paAlong,
            origin: origin
        )
        XCTAssertFalse(paCap.isEmpty, "wall.pa has no square end at the node")
        for point in paCap {
            XCTAssertEqual(Oracle.dot(point, paAlong), 0, accuracy: 1e-9)
        }
        XCTAssertEqual(paCap.map { $0.y }.min() ?? .nan, -0.125, accuracy: 1e-9)
        XCTAssertEqual(paCap.map { $0.y }.max() ?? .nan, 0.125, accuracy: 1e-9)

        let pbFrame = try Oracle.frame(named: "wall.pb", in: scene)
        let pbAlong = SIMD2<Double>(pbFrame.along.x, pbFrame.along.z)
        let pbLeft = Oracle.leftNormal(pbAlong)
        let pbCap = Oracle.capPlanPoints(
            of: try XCTUnwrap(volumes.first { $0.wallID.rawValue == "wall.pb" }).mesh,
            normal: pbAlong,
            origin: origin
        )
        XCTAssertFalse(pbCap.isEmpty, "wall.pb has no square end at the node")
        for point in pbCap {
            XCTAssertEqual(Oracle.dot(point, pbAlong), 0, accuracy: 1e-9)
        }
        XCTAssertEqual(pbCap.map { Oracle.dot($0, pbLeft) }.min() ?? .nan, -0.25, accuracy: 1e-9)
        XCTAssertEqual(pbCap.map { Oracle.dot($0, pbLeft) }.max() ?? .nan, 0.25, accuracy: 1e-9)
    }
}
