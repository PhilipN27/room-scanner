import Foundation
import XCTest
@testable import RoomScanCore

/// Cove at joins. The expected coverage comes from the wall planes and the declared openings, not from
/// the production cuts. A face strip ends at the miter plane through its node, and a point is uncovered
/// when it lies inside another wall, a declared opening, or an earlier wall's cove.
final class RoomArchitecturalCoveJoinClearanceTests: XCTestCase {
    private typealias Scenes = RoomArchitecturalSceneFixtures

    private let thickness = 0.12065
    private let wallHeight = 2.4384
    private let projection = RoomArchitecturalShellMeshes.coveProjectionMeters
    private let coveHeight = RoomArchitecturalCoveBase.nominalHeightMeters
    private let sectionY = 0.0508

    /// One wall as the oracle sees it. Points are plan (x, z) in meters.
    private struct Run {
        let id: RoomArchitecturalIdentifier
        let start: SIMD2<Double>
        let end: SIMD2<Double>
        let base: Double
        let height: Double
        let thickness: Double
        let coveHeight: Double?
        /// Inward normal of the miter plane at the start node, or nil for a square end.
        let startMiter: SIMD2<Double>?
        /// Inward normal of the miter plane at the end node, or nil for a square end.
        let endMiter: SIMD2<Double>?

        var length: Double { planNorm(end - start) }
        var direction: SIMD2<Double> { (end - start) / length }
    }

    func testRightAngleMiterJoinCoveFollowsBothFacesWithoutOverlap() throws {
        let scene = try corner(.miter, second: (3, 3), cove: try Scenes.coveBase())
        try assertCoveSection(scene, xs: grid(2.80, 3.13, 0.006), zs: grid(-0.12, 0.12, 0.006))
    }

    func testRightAngleMiterJoinCoversTheOuterCornerReturn() throws {
        let scene = try corner(.miter, second: (3, 3), cove: try Scenes.coveBase())
        let coves = try coveComponents(scene)
        XCTAssertEqual(coverage(SIMD3(3.04, sectionY, -0.066675), coves), 1)
    }

    func testAcuteMiterJoinCoveFollowsTheBisectorWithoutOverlap() throws {
        let scene = try corner(.miter, second: (1.5, 2.598076), cove: try Scenes.coveBase())
        try assertCoveSection(scene, xs: grid(2.70, 3.08, 0.0065), zs: grid(-0.10, 0.25, 0.0065))
    }

    func testObtuseMiterJoinCoveFollowsTheBisectorWithoutOverlap() throws {
        let scene = try corner(.miter, second: (4.5, 2.598076), cove: try Scenes.coveBase())
        try assertCoveSection(scene, xs: grid(2.90, 3.25, 0.0065), zs: grid(-0.12, 0.25, 0.0065))
    }

    func testButtJoinCoveEndsSquareAtTheNodeWithoutOverlap() throws {
        let scene = try corner(.butt, second: (3, 3), cove: try Scenes.coveBase())
        try assertCoveSection(scene, xs: grid(2.80, 3.13, 0.006), zs: grid(-0.12, 0.12, 0.006))
    }

    func testPortalNearTheJoinKeepsItsClearVolumeFreeOfCove() throws {
        let portal = try opening("portal.near", host: "wall.a", offset: 2.05, width: 0.9, head: 2.1)
        let scene = try corner(.miter, second: (3, 3), cove: try Scenes.coveBase(), openings: [portal])
        let coves = try coveComponents(scene)
        // Inside the portal's clear volume and inside the second wall's left cove before the miter fix.
        XCTAssertEqual(coverage(SIMD3(2.933325, sectionY, 0.0301625), coves), 0)
        try assertCoveSection(scene, xs: grid(2.80, 3.13, 0.006), zs: grid(-0.12, 0.12, 0.006))
    }

    func testPortalReachingTheCornerKeepsItsClearVolumeFreeOfCove() throws {
        let portal = try opening("portal.corner", host: "wall.a", offset: 2.4, width: 0.6, head: 2.1)
        let scene = try corner(.miter, second: (3, 3), cove: try Scenes.coveBase(), openings: [portal])
        let coves = try coveComponents(scene)
        // Both faces of wall.a, inside the clear volume that runs to the node.
        XCTAssertEqual(coverage(SIMD3(2.92, sectionY, 0.065), coves), 0)
        XCTAssertEqual(coverage(SIMD3(2.92, sectionY, -0.065), coves), 0)
        try assertCoveSection(scene, xs: grid(2.80, 3.13, 0.006), zs: grid(-0.12, 0.12, 0.006))
    }

    func testHighSillPortalAtTheJointLeavesTheCoveContinuous() throws {
        let portal = try opening("portal.high", host: "wall.a", offset: 2.4, width: 0.6, sill: 0.3, head: 2.1)
        let scene = try corner(.miter, second: (3, 3), cove: try Scenes.coveBase(), openings: [portal])
        let coves = try coveComponents(scene)
        // The sill clears the 4 in cove, so the cove runs unbroken beneath the opening at the joint.
        XCTAssertEqual(coverage(SIMD3(2.92, sectionY, 0.065), coves), 1)
        XCTAssertEqual(coverage(SIMD3(2.92, sectionY, -0.065), coves), 1)
        try assertCoveSection(scene, xs: grid(2.80, 3.13, 0.006), zs: grid(-0.12, 0.12, 0.006))
    }

    func testAcuteJoinCoveStaysOutOfAnAdjacentPortal() throws {
        let portal = try opening("portal.near", host: "wall.b", offset: 0.05, width: 0.6, head: 2.1)
        let scene = try corner(.miter, second: (1.5, 2.598076), cove: try Scenes.coveBase(), openings: [portal])
        try assertCoveSection(scene, xs: grid(2.70, 3.08, 0.0065), zs: grid(-0.10, 0.25, 0.0065))
    }

    func testCoveHeightStaysExactAwayFromCutsAtAJoint() throws {
        let scene = try corner(.miter, second: (3, 3), cove: try Scenes.coveBase())
        let coves = try coveComponents(scene)
        XCTAssertEqual(coves.count, 4)
        for cove in coves {
            let box = bounds(cove.mesh)
            XCTAssertEqual(box.min.y, 0, accuracy: 0)
            XCTAssertEqual(box.max.y, coveHeight, accuracy: 1e-12)
        }
    }

    func testUndeclaredCoveAddsNothingAtAJoint() throws {
        let scene = try corner(.miter, second: (3, 3), cove: nil)
        XCTAssertTrue(try coveComponents(scene).isEmpty)
    }

    // MARK: - Scenes

    /// Two walls that meet at node "n.b", with the first wall running from (0, 0) to (3, 0) m.
    private func corner(
        _ joins: RoomArchitecturalWallJoin,
        second: (Double, Double),
        cove: RoomArchitecturalCoveBase?,
        openings: [RoomWallOpening] = []
    ) throws -> RoomArchitecturalScene {
        try Scenes.makeScene(
            floorNodes: [
                node("n.a", 0, 0),
                node("n.b", 3, 0),
                node("n.c", second.0, second.1)
            ],
            walls: [
                try wall("wall.a", "n.a", "n.b", joins, cove),
                try wall("wall.b", "n.b", "n.c", joins, cove)
            ],
            wallOpenings: openings
        )
    }

    private func node(_ name: String, _ x: Double, _ z: Double) throws -> RoomArchitecturalFloorNode {
        RoomArchitecturalFloorNode(id: try Scenes.identifier(name), position: RoomArchitecturalPlanPoint(x: x, z: z))
    }

    private func wall(
        _ name: String,
        _ start: String,
        _ end: String,
        _ joins: RoomArchitecturalWallJoin,
        _ cove: RoomArchitecturalCoveBase?
    ) throws -> RoomArchitecturalWall {
        RoomArchitecturalWall(
            id: try Scenes.identifier(name),
            startNodeID: try Scenes.identifier(start),
            endNodeID: try Scenes.identifier(end),
            baseElevationMeters: 0,
            heightMeters: wallHeight,
            thicknessMeters: thickness,
            startJoin: joins,
            endJoin: joins,
            leftFaceMaterialID: try Scenes.identifier(Scenes.finishMaterial),
            rightFaceMaterialID: try Scenes.identifier(Scenes.finishMaterial),
            coveBase: cove
        )
    }

    /// A portal with no casing. Offsets and heights are meters, and the sill defaults to the floor.
    private func opening(_ name: String, host: String, offset: Double, width: Double, sill: Double = 0, head: Double) throws -> RoomWallOpening {
        RoomWallOpening(
            id: try Scenes.identifier(name),
            hostWallID: try Scenes.identifier(host),
            startOffsetMeters: offset,
            widthMeters: width,
            sillHeightMeters: sill,
            headHeightMeters: head,
            ledgeDepthMeters: 0,
            kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: 0))
        )
    }

    // MARK: - Occupancy

    private func coveComponents(_ scene: RoomArchitecturalScene) throws -> [RoomArchitecturalShellComponent] {
        try RoomArchitecturalShellMeshes.components(for: scene).filter { $0.kind == .coveBase }
    }

    /// How many cove solids contain the point, or nil when the probe cannot decide.
    private func coverage(_ point: SIMD3<Double>, _ coves: [RoomArchitecturalShellComponent]) -> Int? {
        var count = 0
        for cove in coves {
            guard let inside = RoomWallVolumeProbes.occupancy(point, in: cove.mesh) else { return nil }
            if inside { count += 1 }
        }
        return count
    }

    private func bounds(_ mesh: RoomNeutralMesh) -> (min: SIMD3<Double>, max: SIMD3<Double>) {
        var lower = mesh.positions[0]
        var upper = mesh.positions[0]
        for position in mesh.positions {
            lower = pointwiseMin(lower, position)
            upper = pointwiseMax(upper, position)
        }
        return (lower, upper)
    }

    /// Sample positions offset so no sample lies on a wall or miter plane.
    private func grid(_ from: Double, _ to: Double, _ step: Double) -> [Double] {
        var values: [Double] = []
        var value = from
        while value <= to {
            values.append(value + 0.00137)
            value += step
        }
        return values
    }

    // MARK: - Oracle

    private func runs(_ scene: RoomArchitecturalScene) throws -> [Run] {
        let positions = Dictionary(
            uniqueKeysWithValues: scene.floorNodes.map { ($0.id, SIMD2<Double>($0.position.x, $0.position.z)) }
        )
        var incident: [RoomArchitecturalIdentifier: [(wall: RoomArchitecturalWall, isStart: Bool)]] = [:]
        for wall in scene.walls {
            incident[wall.startNodeID, default: []].append((wall, true))
            incident[wall.endNodeID, default: []].append((wall, false))
        }
        func join(_ end: (wall: RoomArchitecturalWall, isStart: Bool)) -> RoomArchitecturalWallJoin {
            end.isStart ? end.wall.startJoin : end.wall.endJoin
        }
        func nodeID(_ end: (wall: RoomArchitecturalWall, isStart: Bool)) -> RoomArchitecturalIdentifier {
            end.isStart ? end.wall.startNodeID : end.wall.endNodeID
        }
        func farPoint(_ end: (wall: RoomArchitecturalWall, isStart: Bool)) throws -> SIMD2<Double> {
            guard let point = positions[end.isStart ? end.wall.endNodeID : end.wall.startNodeID] else {
                throw XCTSkip("missing node")
            }
            return point
        }
        // A miter plane through a node with exactly two walls, both mitered there. Its inward normal
        // is the unit difference of the two wall directions leaving the node.
        func miterNormal(_ end: (wall: RoomArchitecturalWall, isStart: Bool)) throws -> SIMD2<Double>? {
            guard let ends = incident[nodeID(end)], ends.count == 2 else { return nil }
            let other = ends[0].wall.id == end.wall.id && ends[0].isStart == end.isStart ? ends[1] : ends[0]
            guard join(end) == .miter, join(other) == .miter, let node = positions[nodeID(end)] else { return nil }
            let own = planNormalize(try farPoint(end) - node)
            let far = planNormalize(try farPoint(other) - node)
            return planNormalize(own - far)
        }
        return try scene.walls.map { wall in
            guard let start = positions[wall.startNodeID], let end = positions[wall.endNodeID] else {
                throw XCTSkip("missing node")
            }
            return Run(
                id: wall.id,
                start: start,
                end: end,
                base: wall.baseElevationMeters,
                height: wall.heightMeters,
                thickness: wall.thicknessMeters,
                coveHeight: wall.coveBase?.heightMeters,
                startMiter: try miterNormal((wall, true)),
                endMiter: try miterNormal((wall, false))
            )
        }
    }

    /// Along and across coordinates of a plan point in a run's frame. Across is positive toward the left face.
    private func local(_ run: Run, _ point: SIMD2<Double>) -> (along: Double, across: Double) {
        let direction = run.direction
        let left = SIMD2<Double>(-direction.y, direction.x)
        let offset = point - run.start
        return (planDot(offset, direction), planDot(offset, left))
    }

    /// The strip between the two ends of a run, at lateral offsets up to `reach` from the centerline.
    private func inStrip(_ run: Run, _ point: SIMD2<Double>, reach: (Double) -> Bool) -> Bool {
        let (along, across) = local(run, point)
        guard reach(across) else { return false }
        if let normal = run.startMiter {
            guard planDot(normal, point - run.start) >= 0 else { return false }
        } else {
            guard along >= 0 else { return false }
        }
        if let normal = run.endMiter {
            guard planDot(normal, point - run.end) >= 0 else { return false }
        } else {
            guard along <= run.length else { return false }
        }
        return true
    }

    private func onCoveFace(_ run: Run, _ point: SIMD2<Double>) -> Bool {
        let half = run.thickness / 2
        return inStrip(run, point) { across in
            (across >= half && across <= half + self.projection) || (across <= -half && across >= -half - self.projection)
        }
    }

    private func insideWall(_ run: Run, _ point: SIMD2<Double>) -> Bool {
        let half = run.thickness / 2
        return inStrip(run, point) { across in abs(across) <= half }
    }

    private func expectedCove(
        _ runs: [Run],
        _ openings: [RoomWallOpening],
        index: Int,
        _ point: SIMD2<Double>,
        _ y: Double
    ) -> Bool {
        let run = runs[index]
        guard let height = run.coveHeight, y >= run.base, y < run.base + height else { return false }
        guard onCoveFace(run, point) else { return false }
        let (along, _) = local(run, point)
        // A declared opening on this wall removes the cove across its width where its height reaches the cove.
        for opening in openings where opening.hostWallID == run.id {
            let inWidth = along >= opening.startOffsetMeters && along <= opening.startOffsetMeters + opening.widthMeters
            if inWidth, y >= run.base + opening.sillHeightMeters, y < run.base + opening.headHeightMeters {
                return false
            }
        }
        // A declared opening on another wall keeps its clear volume free of cove.
        for opening in openings where opening.hostWallID != run.id {
            guard let host = runs.first(where: { $0.id == opening.hostWallID }) else { continue }
            let (hostAlong, hostAcross) = local(host, point)
            let inWidth = hostAlong >= opening.startOffsetMeters && hostAlong <= opening.startOffsetMeters + opening.widthMeters
            let inHeight = y >= host.base + opening.sillHeightMeters && y < host.base + opening.headHeightMeters
            if inWidth, inHeight, abs(hostAcross) <= host.thickness / 2 {
                return false
            }
        }
        // No cove sits inside another wall.
        for (other, candidate) in runs.enumerated() where other != index {
            if y >= candidate.base, y < candidate.base + candidate.height, insideWall(candidate, point) {
                return false
            }
        }
        // Earlier walls keep their cove where the two overlap.
        for earlier in 0..<index where expectedCove(runs, openings, index: earlier, point, y) {
            return false
        }
        return true
    }

    /// Compares every sampled point at `sectionY` with the oracle, and fails on any overlap of two cove solids.
    private func assertCoveSection(
        _ scene: RoomArchitecturalScene,
        xs: [Double],
        zs: [Double],
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let runs = try runs(scene)
        let coves = try coveComponents(scene)
        var mismatches: [String] = []
        var overlaps: [String] = []
        for x in xs {
            for z in zs {
                let plan = SIMD2<Double>(x, z)
                let expected = runs.indices.filter {
                    expectedCove(runs, scene.wallOpenings, index: $0, plan, sectionY)
                }.count
                XCTAssertLessThanOrEqual(expected, 1, "oracle overlap at \(x), \(z)", file: file, line: line)
                guard let count = coverage(SIMD3(x, sectionY, z), coves) else {
                    mismatches.append("undecided at (\(x), \(z))")
                    continue
                }
                if count > 1 { overlaps.append("(\(x), \(z)) covered \(count) times") }
                if count != expected {
                    mismatches.append("(\(x), \(z)) covered \(count), expected \(expected)")
                }
            }
        }
        XCTAssertTrue(
            overlaps.isEmpty,
            "cove solids overlap at \(overlaps.count) samples, first: \(overlaps.prefix(5))",
            file: file,
            line: line
        )
        XCTAssertTrue(
            mismatches.isEmpty,
            "cove differs from the joint model at \(mismatches.count) samples, first: \(mismatches.prefix(5))",
            file: file,
            line: line
        )
    }
}

private func planNorm(_ value: SIMD2<Double>) -> Double {
    (value.x * value.x + value.y * value.y).squareRoot()
}

private func planNormalize(_ value: SIMD2<Double>) -> SIMD2<Double> {
    value / planNorm(value)
}

private func planDot(_ lhs: SIMD2<Double>, _ rhs: SIMD2<Double>) -> Double {
    lhs.x * rhs.x + lhs.y * rhs.y
}
