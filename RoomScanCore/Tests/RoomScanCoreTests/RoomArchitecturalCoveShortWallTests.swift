import Foundation
import XCTest
@testable import RoomScanCore

/// Round-7 M2-B08.1. A short miter end can cross the miter inside a cove strip's projection. The generated cove
/// must then end at the crossing and stay one simple closed solid. Coverage comes from the joint geometry, not from
/// the production strip: a point is covered when it lies in the cove band of a face, on wall A's side of the miter,
/// and before A's square end.
final class RoomArchitecturalCoveShortWallTests: XCTestCase {
    private typealias Scenes = RoomArchitecturalSceneFixtures
    private typealias Probe = RoomWallVolumeProbes

    private let projection = RoomArchitecturalShellMeshes.coveProjectionMeters
    private let sectionY = 0.0508
    /// Half of the 0.25 m right-angle witness wall.
    private let rightAngleHalf = 0.125
    /// Half of the 0.125 m acute witness wall.
    private let acuteHalf = 0.0625

    func testRightAngleShortWallCoveRingIsSimpleAndClosed() throws {
        let end = 17.0 / 128.0
        let scene = try cornerScene(aEnd: (end, 0), bEnd: (0, 2), thickness: 0.25)
        try assertCoveMatchesJoint(
            scene,
            slope: 1,
            end: end,
            half: rightAngleHalf,
            xs: samples(0.100, 0.146, 0.00271),
            zs: samples(-0.142, 0.142, 0.00297),
            label: "right-angle short wall"
        )
    }

    /// The control. The same right-angle joint with A extended to 0.5 m has no crossing, so its cove is the plain band.
    func testRightAngleLongerWallCoveIsTheOrdinaryBandControl() throws {
        let scene = try cornerScene(aEnd: (0.5, 0), bEnd: (0, 2), thickness: 0.25)
        try assertCoveMatchesJoint(
            scene,
            slope: 1,
            end: 0.5,
            half: rightAngleHalf,
            xs: samples(0.100, 0.520, 0.0131),
            zs: samples(-0.142, 0.142, 0.00297),
            label: "right-angle longer wall"
        )
    }

    /// Wall A runs to (0.5625, 0) m, and wall B runs from the origin in the 63/65, 16/65 direction. The miter is
    /// x = 8 z, and A's left band crosses it inside the end cut at z = 0.0703125 m.
    func testAcuteShortWallCoveRingIsSimpleAndClosed() throws {
        let scene = try cornerScene(aEnd: (0.5625, 0), bEnd: (63.0 / 65.0, 16.0 / 65.0), thickness: 0.125)
        try assertCoveMatchesJoint(
            scene,
            slope: 8,
            end: 0.5625,
            half: acuteHalf,
            xs: samples(0.440, 0.585, 0.00211),
            zs: samples(-0.0905, 0.0905, 0.00113),
            label: "acute short wall"
        )
    }

    /// The acute control with A extended to 1 m. Its band reaches the end cut before the miter, so no crossing occurs.
    func testAcuteLongerWallCoveIsTheOrdinaryBandControl() throws {
        let scene = try cornerScene(aEnd: (1.0, 0), bEnd: (63.0 / 65.0, 16.0 / 65.0), thickness: 0.125)
        try assertCoveMatchesJoint(
            scene,
            slope: 8,
            end: 1.0,
            half: acuteHalf,
            xs: samples(0.440, 1.000, 0.0113),
            zs: samples(-0.0905, 0.0905, 0.00113),
            label: "acute longer wall"
        )
    }

    // MARK: - Scenes

    /// Wall A runs from the origin to `aEnd`, and wall B runs from the origin to `bEnd`. Both are mitered at the origin and
    /// have square free ends. Only A carries a cove, at 4 in.
    private func cornerScene(aEnd: (Double, Double), bEnd: (Double, Double), thickness: Double) throws -> RoomArchitecturalScene {
        try Scenes.makeScene(
            floorNodes: [
                try node("node.origin", 0, 0),
                try node("node.a", aEnd.0, aEnd.1),
                try node("node.b", bEnd.0, bEnd.1)
            ],
            walls: [
                try wall("wall.a", to: "node.a", thickness: thickness, cove: try Scenes.coveBase()),
                try wall("wall.b", to: "node.b", thickness: thickness, cove: nil)
            ]
        )
    }

    private func node(_ name: String, _ x: Double, _ z: Double) throws -> RoomArchitecturalFloorNode {
        RoomArchitecturalFloorNode(id: try Scenes.identifier(name), position: RoomArchitecturalPlanPoint(x: x, z: z))
    }

    /// A 2.5 m wall from the origin node. Its origin end is a miter, and its free end is square.
    private func wall(
        _ name: String,
        to end: String,
        thickness: Double,
        cove: RoomArchitecturalCoveBase?
    ) throws -> RoomArchitecturalWall {
        RoomArchitecturalWall(
            id: try Scenes.identifier(name),
            startNodeID: try Scenes.identifier("node.origin"),
            endNodeID: try Scenes.identifier(end),
            baseElevationMeters: 0,
            heightMeters: 2.5,
            thicknessMeters: thickness,
            startJoin: .miter,
            endJoin: .butt,
            leftFaceMaterialID: try Scenes.identifier(Scenes.finishMaterial),
            rightFaceMaterialID: try Scenes.identifier(Scenes.finishMaterial),
            coveBase: cove
        )
    }

    // MARK: - Joint oracle

    /// Covered when the point lies in a cove band on either face, on A's side of the miter x = slope * z, and before A's end.
    private func jointCovers(_ point: SIMD2<Double>, slope: Double, end: Double, half: Double, tolerance: Double) -> Bool {
        let across = abs(point.y)
        return across >= half - tolerance
            && across <= half + projection + tolerance
            && point.x - slope * point.y >= -tolerance
            && point.x <= end + tolerance
    }

    /// True when the point lies within 1e-4 of any boundary of the joint oracle, so it is not a fair sample.
    private func nearBoundary(_ point: SIMD2<Double>, slope: Double, end: Double, half: Double) -> Bool {
        let across = abs(point.y)
        let margin = 1e-4
        return abs(point.x - slope * point.y) < margin
            || abs(point.x - end) < margin
            || abs(across - half) < margin
            || abs(across - (half + projection)) < margin
    }

    // MARK: - Assertions

    private func assertCoveMatchesJoint(
        _ scene: RoomArchitecturalScene,
        slope: Double,
        end: Double,
        half: Double,
        xs: [Double],
        zs: [Double],
        label: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let coves = try coveMeshes(scene)
        XCTAssertFalse(coves.isEmpty, "\(label): cove solids are generated", file: file, line: line)
        for mesh in coves {
            assertClosed(mesh, file: file, line: line)
            let ring = bottomRing(of: mesh)
            XCTAssertGreaterThanOrEqual(ring.count, 3, "\(label): \(mesh.name) has a degenerate ring", file: file, line: line)
            XCTAssertTrue(isConvexRing(ring), "\(label): \(mesh.name) bottom ring is not a simple convex polygon", file: file, line: line)
            for corner in ring {
                XCTAssertTrue(
                    jointCovers(corner, slope: slope, end: end, half: half, tolerance: 1e-12),
                    "\(label): \(mesh.name) reaches \(corner) outside the joint",
                    file: file,
                    line: line
                )
            }
        }

        var checked = 0
        var mismatches: [String] = []
        for x in xs {
            for z in zs {
                let plan = SIMD2<Double>(x, z)
                guard !nearBoundary(plan, slope: slope, end: end, half: half) else { continue }
                checked += 1
                let expected = jointCovers(plan, slope: slope, end: end, half: half, tolerance: 0) ? 1 : 0
                var count = 0
                var undecided = false
                for mesh in coves {
                    guard let inside = Probe.occupancy(SIMD3(x, sectionY, z), in: mesh) else {
                        undecided = true
                        continue
                    }
                    if inside { count += 1 }
                }
                if undecided || count != expected {
                    mismatches.append("(\(x), \(z)) covered \(count), expected \(expected)\(undecided ? ", undecided" : "")")
                }
            }
        }
        XCTAssertGreaterThan(checked, 400, "\(label): enough samples away from the boundaries", file: file, line: line)
        XCTAssertTrue(
            mismatches.isEmpty,
            "\(label): \(mismatches.count) samples differ from the joint, first: \(mismatches.prefix(5))",
            file: file,
            line: line
        )
    }

    private func coveMeshes(_ scene: RoomArchitecturalScene) throws -> [RoomNeutralMesh] {
        let output = try RoomNeutralSceneGenerator.generate(scene)
        return output.meshes.filter { $0.kind == .shell(.coveBase) }.map(\.mesh)
    }

    private func assertClosed(_ mesh: RoomNeutralMesh, file: StaticString = #filePath, line: UInt = #line) {
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        XCTAssertEqual(report.boundaryEdgeCount, 0, "open edges in \(mesh.name)", file: file, line: line)
        XCTAssertEqual(report.nonManifoldEdgeCount, 0, "non-manifold edges in \(mesh.name)", file: file, line: line)
        XCTAssertTrue(report.isOutwardOriented, "inward winding in \(mesh.name)", file: file, line: line)
    }

    /// The distinct plan corners at the solid's base.
    private func bottomRing(of mesh: RoomNeutralMesh) -> [SIMD2<Double>] {
        guard let floor = mesh.positions.map(\.y).min() else { return [] }
        var ring: [SIMD2<Double>] = []
        for position in mesh.positions where position.y == floor {
            let corner = SIMD2<Double>(position.x, position.z)
            if !ring.contains(where: { abs($0.x - corner.x) < 1e-12 && abs($0.y - corner.y) < 1e-12 }) {
                ring.append(corner)
            }
        }
        return ring
    }

    /// A convex ring has one turning direction at every corner once its corners are ordered by angle about the centroid.
    private func isConvexRing(_ ring: [SIMD2<Double>]) -> Bool {
        guard ring.count >= 3 else { return false }
        let centroid = ring.reduce(SIMD2<Double>(0, 0)) { $0 + $1 } / Double(ring.count)
        let ordered = ring.sorted {
            atan2($0.y - centroid.y, $0.x - centroid.x) < atan2($1.y - centroid.y, $1.x - centroid.x)
        }
        var signs: Set<Int> = []
        for index in ordered.indices {
            let a = ordered[index]
            let b = ordered[(index + 1) % ordered.count]
            let c = ordered[(index + 2) % ordered.count]
            let cross = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x)
            if abs(cross) > 1e-14 { signs.insert(cross > 0 ? 1 : -1) }
        }
        return signs.count == 1
    }

    private func samples(_ from: Double, _ to: Double, _ step: Double) -> [Double] {
        var values: [Double] = []
        var value = from
        while value <= to {
            values.append(value + 0.000713)
            value += step
        }
        return values
    }
}
