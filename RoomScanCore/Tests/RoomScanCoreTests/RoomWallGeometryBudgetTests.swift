import Foundation
import XCTest
@testable import RoomScanCore

/// Derived-work budget of the wall lattice (M2-B06). Expected counts are derived by hand from the geometry of the
/// one-opening oracle wall, not read back from the implementation.
///
/// The oracle wall is 120 inches long, 6 inches thick, and 96 inches high. Its one 36-inch opening runs from 24 to 60
/// inches, with its sill at 24 inches and its head at 60 inches, so the opening's cut has four edges.
/// - Plan-cell bound: 1 + 4 + C(4, 2) = 11. The arrangement holds 3 cells: left of the opening, the opening, and right.
/// - Height bands: the levels 0, 24, 60, and 96 inches give 3 bands.
/// - Cell-band flags: 3 cells times 3 bands = 9. The opening's middle band is removed in its middle cell only.
/// - Realized edge uses: 4 per cell, so 12.
/// - Mesh: 8 cap polygons of 4 corners (32 vertices, 48 indices) and 24 side quads (96 vertices, 144 indices).
///   That is 128 vertices and 192 indices.
final class RoomWallGeometryBudgetTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures

    private enum Oracle {
        static let wallName = "wall.ab"
        /// Each resource with its exact requirement for the oracle wall, in the order the build reserves them.
        static let boundaries: [(RoomGeometryResource, Int)] = [
            (.planCells, 11),
            (.heightBands, 3),
            (.cellBands, 9),
            (.edges, 12),
            (.vertices, 128),
            (.indices, 192)
        ]
        /// The 4,096-opening wall has 16,384 cut edges, so its bound is 1 + L + L(L - 1) / 2 with L = 16,384.
        static let fourThousandOpeningPlanCells = 134_225_921
        /// The shipped plan-cell ceiling, written out so the test pins the value.
        static let standardPlanCellLimit = 1 << 20
    }

    /// One reservation request, in the order the lattice made it.
    private struct Reservation: Equatable {
        let resource: RoomGeometryResource
        let count: Int

        init(_ resource: RoomGeometryResource, _ count: Int) {
            self.resource = resource
            self.count = count
        }
    }

    /// Records every reservation request, and refuses the resources it was given to inject buffer failures.
    private final class ReservationRecorder: @unchecked Sendable {
        private(set) var requests: [Reservation] = []
        private let refused: Set<RoomGeometryResource>

        init(refusing refused: Set<RoomGeometryResource> = []) {
            self.refused = refused
        }

        func allocate(_ resource: RoomGeometryResource, _ count: Int) -> Bool {
            requests.append(Reservation(resource, count))
            return !refused.contains(resource)
        }
    }

    /// A straight wall of `lengthInches` from `node.a`, with the canonical opening materials declared.
    private func wallScene(lengthInches: Double, openings: [RoomWallOpening]) throws -> RoomArchitecturalScene {
        try Fixtures.makeScene(
            materials: Fixtures.standardMaterials() + RoomOpeningMaterialBindings.canonicalMaterials(),
            floorNodes: [try Fixtures.node("node.a", 0, 0), try Fixtures.node("node.b", lengthInches, 0)],
            walls: [try Fixtures.wall(Oracle.wallName, from: "node.a", to: "node.b")],
            wallOpenings: openings
        )
    }

    /// The 120-inch oracle wall with its one opening.
    private func oneOpeningScene() throws -> RoomArchitecturalScene {
        try wallScene(lengthInches: 120, openings: [
            try opening("opening.a", offsetInches: 24, widthInches: 36, sillInches: 24, headInches: 60)
        ])
    }

    private func opening(
        _ name: String,
        offsetInches: Double,
        widthInches: Double,
        sillInches: Double = 0,
        headInches: Double = 84
    ) throws -> RoomWallOpening {
        try Fixtures.opening(
            name,
            host: Oracle.wallName,
            offsetInches: offsetInches,
            widthInches: widthInches,
            sillInches: sillInches,
            headInches: headInches,
            kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: 0))
        )
    }

    /// The typed error of a build that must fail. Reports a test failure when the build succeeds.
    private func volumeError(
        _ scene: RoomArchitecturalScene,
        _ resources: RoomGeometryResources,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> RoomWallVolumeError? {
        do {
            _ = try RoomArchitecturalWallVolumes.volumes(for: scene, resources: resources)
            XCTFail("expected the wall build to fail", file: file, line: line)
            return nil
        } catch {
            return error as? RoomWallVolumeError
        }
    }

    // MARK: The oracle wall builds under the standard budget with its hand-derived counts

    func testOracleWallBuildsWithHandDerivedCountsUnderStandardBudget() throws {
        let built = try RoomArchitecturalWallVolumes.volumes(for: try oneOpeningScene(), resources: .standard)
        XCTAssertEqual(built.count, 1)
        XCTAssertEqual(built[0].mesh.positions.count, 128)
        XCTAssertEqual(built[0].mesh.indices.count, 192)
    }

    func testPlanCellAndHeightBandBoundsMatchTheHandDerivedOracle() throws {
        let oneCut = try RoomWallLatticeBudget(cutEdgeCounts: [4], wall: Oracle.wallName)
        XCTAssertEqual(oneCut.planCells, 11)
        XCTAssertEqual(oneCut.heightBands, 3)
        let fourThousand = try RoomWallLatticeBudget(
            cutEdgeCounts: Array(repeating: 4, count: 4096),
            wall: Oracle.wallName
        )
        XCTAssertEqual(fourThousand.planCells, Oracle.fourThousandOpeningPlanCells)
        XCTAssertEqual(fourThousand.heightBands, 8193)
    }

    // MARK: Each resource passes at its bound and fails one below it

    func testEachResourceBoundaryPassesAtTheBoundAndRefusesOneBelow() throws {
        let scene = try oneOpeningScene()
        for (resource, bound) in Oracle.boundaries {
            let atBound = try RoomArchitecturalWallVolumes.volumes(
                for: scene,
                resources: RoomGeometryResources(limits: [resource: bound])
            )
            XCTAssertEqual(atBound.first?.mesh.indices.count, 192, "\(resource) at its bound")
            let error = volumeError(scene, RoomGeometryResources(limits: [resource: bound - 1]))
            XCTAssertEqual(
                error,
                RoomWallVolumeError.resourceBudgetExceeded(
                    wall: Oracle.wallName,
                    resource: resource,
                    required: bound,
                    limit: bound - 1
                ),
                "\(resource) one below its bound"
            )
        }
    }

    // MARK: Preflight refuses before any array is reserved

    func testPreflightRefusesBeforeAnyPlanCellOrBandIsReserved() throws {
        let scene = try oneOpeningScene()

        let planRecorder = ReservationRecorder()
        let planError = volumeError(
            scene,
            RoomGeometryResources(limits: [.planCells: 10], allocator: planRecorder.allocate)
        )
        XCTAssertEqual(
            planError,
            RoomWallVolumeError.resourceBudgetExceeded(wall: Oracle.wallName, resource: .planCells, required: 11, limit: 10)
        )
        XCTAssertEqual(planRecorder.requests, [], "the plan-cell bound refuses before any reservation")

        let bandRecorder = ReservationRecorder()
        let bandError = volumeError(
            scene,
            RoomGeometryResources(limits: [.heightBands: 2], allocator: bandRecorder.allocate)
        )
        XCTAssertEqual(
            bandError,
            RoomWallVolumeError.resourceBudgetExceeded(wall: Oracle.wallName, resource: .heightBands, required: 3, limit: 2)
        )
        XCTAssertEqual(bandRecorder.requests, [], "the height-band bound refuses before any reservation")
    }

    func testFourThousandOpeningWallIsRefusedByPreflightWithoutSplittingOrAllocating() throws {
        let placement = try RoomWallPlacement(
            wall: try Fixtures.wall(Oracle.wallName, from: "node.a", to: "node.b"),
            start: RoomArchitecturalPlanPoint(x: 0, z: 0),
            end: RoomArchitecturalPlanPoint(x: 8192, z: 0),
            startExtension: 0,
            endExtension: 0
        )
        let openings = try (0..<4096).map { index in
            RoomWallOpening(
                id: try Fixtures.identifier("opening.\(index)"),
                hostWallID: try Fixtures.identifier(Oracle.wallName),
                startOffsetMeters: Double(2 * index) + 0.25,
                widthMeters: 0.5,
                sillHeightMeters: 0.25 + Double(index) / 8192,
                headHeightMeters: 1.75 + Double(index) / 8192,
                ledgeDepthMeters: 0,
                kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: 0))
            )
        }
        let cuts = openings.map { RoomWallVoid.ownCut($0, in: placement) }
        let recorder = ReservationRecorder()
        let lattice = RoomArchitecturalWallLattice(
            name: Oracle.wallName,
            placement: placement,
            resources: RoomGeometryResources(allocator: recorder.allocate)
        )
        XCTAssertThrowsError(try lattice.build(cuts: cuts)) { error in
            XCTAssertEqual(
                error as? RoomWallVolumeError,
                RoomWallVolumeError.resourceBudgetExceeded(
                    wall: Oracle.wallName,
                    resource: .planCells,
                    required: Oracle.fourThousandOpeningPlanCells,
                    limit: Oracle.standardPlanCellLimit
                )
            )
        }
        XCTAssertEqual(recorder.requests, [], "the 4,096-opening wall is never split or reserved")
    }

    // MARK: Reservations happen before growth, and an injected refusal is typed at its own boundary

    func testSuccessfulBuildReservesEachResourceBeforeItsArrayGrows() throws {
        let recorder = ReservationRecorder()
        _ = try RoomArchitecturalWallVolumes.volumes(
            for: try oneOpeningScene(),
            resources: RoomGeometryResources(allocator: recorder.allocate)
        )
        XCTAssertEqual(recorder.requests, Oracle.boundaries.map { Reservation($0.0, $0.1) })
    }

    func testInjectedRefusalAtEachBufferBoundaryReturnsItsTypedReservationError() throws {
        let scene = try oneOpeningScene()
        for (resource, count) in Oracle.boundaries {
            let recorder = ReservationRecorder(refusing: [resource])
            let error = volumeError(scene, RoomGeometryResources(allocator: recorder.allocate))
            XCTAssertEqual(
                error,
                RoomWallVolumeError.reservationFailed(wall: Oracle.wallName, resource: resource, count: count),
                "\(resource) refused"
            )
            XCTAssertEqual(recorder.requests.last, Reservation(resource, count), "\(resource) refused at its own boundary")
        }
    }

    // MARK: Checked arithmetic and the UInt32 index range fail closed instead of wrapping

    func testDerivedCountsOverflowAndIndexRangeAreCheckedNotWrapped() throws {
        XCTAssertThrowsError(try RoomWallLatticeBudget(cutEdgeCounts: [Int.max], wall: Oracle.wallName)) { error in
            XCTAssertEqual(
                error as? RoomWallVolumeError,
                RoomWallVolumeError.derivedWorkOverflow(wall: Oracle.wallName, resource: .planCells)
            )
        }
        XCTAssertThrowsError(
            try RoomWallLatticeBudget.checkedProduct(Int.max, 2, wall: Oracle.wallName, resource: .cellBands)
        ) { error in
            XCTAssertEqual(
                error as? RoomWallVolumeError,
                RoomWallVolumeError.derivedWorkOverflow(wall: Oracle.wallName, resource: .cellBands)
            )
        }
        XCTAssertEqual(
            try RoomWallLatticeBudget.checkedProduct(3, 3, wall: Oracle.wallName, resource: .cellBands),
            9
        )
        XCTAssertTrue(RoomWallLatticeBudget.indicesFit(vertexCount: Int(UInt32.max) + 1), "UInt32.max is the last index")
        XCTAssertFalse(
            RoomWallLatticeBudget.indicesFit(vertexCount: Int(UInt32.max) + 2),
            "one vertex past UInt32.max has no index"
        )
    }

    // MARK: The generator reports a wall's refusal as a typed error with no output

    func testGeneratorRefusesAnOverBudgetWallWithTypedErrorAndKeepsTheExactBoundary() throws {
        let scene = try oneOpeningScene()
        _ = try RoomNeutralSceneGenerator.generate(scene, resources: .standard)
        XCTAssertThrowsError(
            try RoomNeutralSceneGenerator.generate(scene, resources: RoomGeometryResources(limits: [.planCells: 10]))
        ) { error in
            XCTAssertEqual(
                error as? RoomNeutralSceneError,
                RoomNeutralSceneError.wallVolumes(
                    .resourceBudgetExceeded(wall: Oracle.wallName, resource: .planCells, required: 11, limit: 10)
                )
            )
        }
        XCTAssertThrowsError(
            try RoomNeutralSceneGenerator.generate(
                scene,
                resources: RoomGeometryResources(allocator: { resource, _ in resource != .cellBands })
            )
        ) { error in
            XCTAssertEqual(
                error as? RoomNeutralSceneError,
                RoomNeutralSceneError.wallVolumes(
                    .reservationFailed(wall: Oracle.wallName, resource: .cellBands, count: 9)
                )
            )
        }
        _ = try RoomNeutralSceneGenerator.generate(scene, resources: RoomGeometryResources(limits: [.planCells: 11]))
    }

    // MARK: A realistic multi-opening wall builds under the standard budget

    func testRealisticMultiOpeningWallBuildsUnderStandardBudget() throws {
        // Eight 30-inch openings on a 300-inch wall, six inches apart, with sills alternating at 12 and 24 inches.
        let openings = try (0..<8).map { index in
            try opening(
                "opening.\(index)",
                offsetInches: Double(index) * 36 + 3,
                widthInches: 30,
                sillInches: index % 2 == 0 ? 12 : 24,
                headInches: 84
            )
        }
        let built = try RoomArchitecturalWallVolumes.volumes(
            for: try wallScene(lengthInches: 300, openings: openings),
            resources: .standard
        )
        XCTAssertEqual(built.count, 1)
        XCTAssertEqual(built[0].mesh.submeshes.count, 3)
    }
}
