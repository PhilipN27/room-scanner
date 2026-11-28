import Foundation
import XCTest
@testable import RoomScanCore

/// Round-9 B02 closure for two openings on adjacent walls that touch at one exact corner. The step wall runs from node.p to
/// node.q, the north wall runs from node.p up the plan, and the south wall runs from node.q down it. The north aperture's head
/// and the south aperture's sill fall on one level. In the shared and positive-gap cases that level is 0.3 m above the floor,
/// which no double represents, so each role rounds conservatively and the two voids overlap in a one-ulp band. In the exact
/// case the level is 0.5 m, a double, so the two voids meet with no band at all. Each wall must still be a closed two-manifold,
/// with both apertures open and the adjacent wall solid.
///
/// The oracles never call production placement, miter, lattice, or validator code. Closedness welds exact positions, counts
/// directed edges, and requires one fan of faces around each welded vertex. Occupancy compares the generated triangles with
/// `RoomWallAuthoredVoidOracle`, which decides containment exactly from the scene's own inputs, at deterministic sample points.
final class RoomArchitecturalWallCornerTopologyTests: XCTestCase {
    private typealias Scenes = RoomWallCornerScenes
    private typealias Oracle = RoomWallAuthoredVoidOracle

    /// One corner scene, in meters above the floor. The origin moves the whole scene in plan. The defaults are the shared
    /// level: the step and north walls stand on 0.1, the north head rises 0.2 above that, and the south wall stands on 0.1
    /// with its sill 0.2 and its head 0.4 above that.
    private struct Case {
        let origin: SIMD2<Double>
        var baseElevation = 0.1
        var northHead = 0.2
        var southBase = 0.1
        var southSill = 0.2
        var southHead = 0.4
    }

    /// A wall in world plan coordinates, as the exact oracle reads it.
    private struct WallFrame {
        let name: String
        let start: RoomArchitecturalPlanPoint
        let end: RoomArchitecturalPlanPoint
        let base: Double
    }

    /// An opening with the frame of its host wall.
    private struct OpeningFrame {
        let opening: RoomWallOpening
        let host: WallFrame
    }

    private let wallNames = ["wall.step", "wall.north", "wall.south"]
    private let farOrigin = SIMD2<Double>(32768, 32768)
    private let baseElevation = 0.1
    private let thickness = 0.25
    private let wallHeight = 3.0

    private var originCase: Case {
        Case(origin: .zero)
    }

    private var farCase: Case {
        Case(origin: farOrigin)
    }

    // MARK: Scene and generated walls

    private func scene(_ c: Case) throws -> RoomArchitecturalScene {
        let o = c.origin
        return try Scenes.scene(
            nodes: [
                try Scenes.node("node.p", o.x, o.y),
                try Scenes.node("node.q", o.x + 0.25, o.y),
                try Scenes.node("node.n", o.x, o.y + 3),
                try Scenes.node("node.s", o.x + 0.25, o.y - 3)
            ],
            walls: [
                try Scenes.wall(
                    "wall.step", from: "node.p", to: "node.q", thickness: thickness, baseElevation: c.baseElevation,
                    startJoin: .butt, endJoin: .butt
                ),
                try Scenes.wall(
                    "wall.north", from: "node.p", to: "node.n", thickness: thickness, baseElevation: c.baseElevation,
                    startJoin: .butt, endJoin: .butt
                ),
                try Scenes.wall(
                    "wall.south", from: "node.q", to: "node.s", thickness: thickness, baseElevation: c.southBase,
                    startJoin: .butt, endJoin: .butt
                )
            ],
            openings: [try northOpening(head: c.northHead), try southOpening(sill: c.southSill, head: c.southHead)]
        )
    }

    private func northOpening(head: Double) throws -> RoomWallOpening {
        try Scenes.portal("portal.north", host: "wall.north", offset: 0, sill: 0, head: head)
    }

    private func southOpening(sill: Double, head: Double) throws -> RoomWallOpening {
        try Scenes.portal("portal.south", host: "wall.south", offset: 0, sill: sill, head: head)
    }

    /// The three walls in world plan coordinates, in scene order.
    private func frames(_ c: Case) -> [WallFrame] {
        let o = c.origin
        let p = RoomArchitecturalPlanPoint(x: o.x, z: o.y)
        let q = RoomArchitecturalPlanPoint(x: o.x + 0.25, z: o.y)
        let n = RoomArchitecturalPlanPoint(x: o.x, z: o.y + 3)
        let s = RoomArchitecturalPlanPoint(x: o.x + 0.25, z: o.y - 3)
        return [
            WallFrame(name: "wall.step", start: p, end: q, base: c.baseElevation),
            WallFrame(name: "wall.north", start: p, end: n, base: c.baseElevation),
            WallFrame(name: "wall.south", start: q, end: s, base: c.southBase)
        ]
    }

    /// The triangles of each wall, moved by `-shift` into the scene's own frame. The move is exact for these origins, and each
    /// moved coordinate is checked to add back to its generated coordinate exactly.
    private func generatedWalls(
        _ c: Case,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> [String: [[SIMD3<Double>]]] {
        let output = try RoomNeutralSceneGenerator.generate(try scene(c))
        let shift = SIMD3<Double>(c.origin.x, 0, c.origin.y)
        var walls: [String: [[SIMD3<Double>]]] = [:]
        for item in output.meshes where item.kind == .wall {
            let world = Self.triangles(of: item.mesh)
            let local = world.map { $0.map { $0 - shift } }
            for (moved, original) in zip(local.flatMap { $0 }, world.flatMap { $0 }) {
                XCTAssertEqual(moved + shift, original, "a local coordinate is not exact", file: file, line: line)
            }
            walls[item.mesh.name] = local
        }
        XCTAssertEqual(Set(walls.keys), Set(wallNames), file: file, line: line)
        return walls
    }

    private static func triangles(of mesh: RoomNeutralMesh) -> [[SIMD3<Double>]] {
        stride(from: 0, to: mesh.indices.count, by: 3).map { first in
            (0..<3).map { mesh.positions[Int(mesh.indices[first + $0])] }
        }
    }

    // MARK: Closedness and orientation

    /// A position welded by exact bits, with negative zero folded into zero.
    private struct WeldKey: Hashable {
        let x: UInt64
        let y: UInt64
        let z: UInt64

        init(_ p: SIMD3<Double>) {
            x = (p.x == 0 ? 0 : p.x).bitPattern
            y = (p.y == 0 ? 0 : p.y).bitPattern
            z = (p.z == 0 ? 0 : p.z).bitPattern
        }
    }

    private struct DirectedEdge: Hashable {
        let from: WeldKey
        let to: WeldKey
    }

    /// Each wall is a closed two-manifold with outward winding. Every directed edge appears once, its reverse appears once, and
    /// the faces around each welded vertex form one fan. A pinch where two patches meet at one point fails the fan check.
    private func assertClosedTwoManifolds(
        _ walls: [String: [[SIMD3<Double>]]],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        for name in wallNames {
            guard let triangles = walls[name] else {
                XCTFail("\(name) was not generated", file: file, line: line)
                continue
            }
            var edges: [DirectedEdge: Int] = [:]
            var fans: [WeldKey: [WeldKey: WeldKey]] = [:]
            var volume = 0.0
            for corners in triangles {
                let keys = corners.map { WeldKey($0) }
                for index in 0..<3 {
                    let a = keys[index]
                    let b = keys[(index + 1) % 3]
                    let c = keys[(index + 2) % 3]
                    edges[DirectedEdge(from: a, to: b), default: 0] += 1
                    // Around vertex a, this face runs from neighbor b to neighbor c.
                    fans[a, default: [:]][b] = c
                }
                volume += Self.dot(corners[0], Self.cross(corners[1], corners[2])) / 6
            }
            XCTAssertFalse(edges.isEmpty, "\(name) has no faces", file: file, line: line)
            for (edge, count) in edges {
                XCTAssertEqual(count, 1, "\(name) uses one directed edge \(count) times", file: file, line: line)
                let reverse = edges[DirectedEdge(from: edge.to, to: edge.from)]
                XCTAssertEqual(reverse, 1, "\(name) has a directed edge without one reverse", file: file, line: line)
            }
            for (_, fan) in fans {
                XCTAssertEqual(Set(fan.values).count, fan.count, "\(name) reuses a neighbor in one fan", file: file, line: line)
                guard let start = fan.keys.first else { continue }
                var current = start
                var steps = 0
                repeat {
                    guard let next = fan[current] else {
                        XCTFail("\(name) has an open fan", file: file, line: line)
                        break
                    }
                    current = next
                    steps += 1
                } while current != start && steps <= fan.count
                XCTAssertEqual(
                    steps,
                    fan.count,
                    "\(name) has a vertex where more than one fan of faces meets",
                    file: file,
                    line: line
                )
            }
            XCTAssertGreaterThan(volume, 0, "\(name) is not outward oriented", file: file, line: line)
        }
    }

    private static func dot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double {
        (a * b).sum()
    }

    private static func cross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
        SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
    }

    // MARK: Occupancy

    /// Whether the closed triangles enclose `point`. The count of faces above the point is odd exactly when it lies inside.
    private static func occupied(_ triangles: [[SIMD3<Double>]], at point: SIMD3<Double>) -> Bool {
        var above = 0
        for corners in triangles {
            let a = corners[0]
            let b = corners[1]
            let c = corners[2]
            let determinant = (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
            guard determinant != 0 else { continue }
            let offset = point - a
            let s = (offset.x * (c.z - a.z) - (c.x - a.x) * offset.z) / determinant
            let t = ((b.x - a.x) * offset.z - offset.x * (b.z - a.z)) / determinant
            guard s > 0, t > 0, s + t < 1 else { continue }
            if a.y + s * (b.y - a.y) + t * (c.y - a.y) > point.y {
                above += 1
            }
        }
        return above % 2 == 1
    }

    /// The exact answer. A point is solid when some wall's uncut solid contains it and no opening's box contains it, because an
    /// opening removes its box from every wall it reaches. Both tests use the scene's inputs in world coordinates.
    private func expectedSolid(_ point: SIMD3<Double>, walls: [WallFrame], openings: [OpeningFrame]) -> Bool {
        let inWall = walls.contains { wall in
            Oracle.strictlyInsideWall(
                point,
                start: wall.start,
                end: wall.end,
                baseElevation: wall.base,
                height: wallHeight,
                thickness: thickness
            )
        }
        let voided = openings.contains { entry in
            Oracle.strictlyInsideOpening(
                point,
                opening: entry.opening,
                start: entry.host.start,
                end: entry.host.end,
                baseElevation: entry.host.base,
                thickness: thickness
            )
        }
        return inWall && !voided
    }

    private func openingFrames(_ c: Case) throws -> [OpeningFrame] {
        let all = frames(c)
        return [
            OpeningFrame(opening: try northOpening(head: c.northHead), host: all[1]),
            OpeningFrame(opening: try southOpening(sill: c.southSill, head: c.southHead), host: all[2])
        ]
    }

    /// Points in the scene's own frame as (x, height, z). The dense box covers the corner where the apertures meet.
    private func samplePoints() -> [SIMD3<Double>] {
        var random = SplitMix(state: 0xB02_C0DE)
        var points: [SIMD3<Double>] = []
        for _ in 0..<1200 {
            points.append(SIMD3(random.unit(-0.3, 0.5), random.unit(0, 0.7), random.unit(-1.4, 1.4)))
        }
        for _ in 0..<400 {
            points.append(SIMD3(random.unit(0.02, 0.22), random.unit(0.05, 0.6), random.unit(-0.22, 0.22)))
        }
        return points
    }

    /// Compares the generated solid with the exact oracle at every sample point, for the given case.
    private func assertOccupancyMatchesAuthoredScene(
        _ c: Case,
        _ walls: [String: [[SIMD3<Double>]]],
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let wallFrames = frames(c)
        let openings = try openingFrames(c)
        var mismatches = 0
        var examples: [String] = []
        for local in samplePoints() {
            let world = SIMD3<Double>(c.origin.x + local.x, local.y, c.origin.y + local.z)
            let shifted = SIMD3<Double>(world.x - c.origin.x, world.y, world.z - c.origin.y)
            let expected = expectedSolid(world, walls: wallFrames, openings: openings)
            let actual = walls.values.contains { Self.occupied($0, at: shifted) }
            if expected != actual {
                mismatches += 1
                if examples.count < 5 {
                    examples.append("world \(world): expected solid \(expected), generated solid \(actual)")
                }
            }
        }
        XCTAssertEqual(
            mismatches,
            0,
            "occupancy differs from the authored scene at \(mismatches) points: \(examples.joined(separator: "; "))",
            file: file,
            line: line
        )
    }

    /// Probes that every reader of the scene agrees on, in the scene's own frame. Voids lie inside an authored aperture and
    /// outside the step wall, or inside the corner where an aperture cuts the step wall. Solids lie beside or above an aperture.
    private func assertAuthoredProbes(
        _ walls: [String: [[SIMD3<Double>]]],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let voids: [SIMD3<Double>] = [
            SIMD3(-0.06, 0.2, 0.5), SIMD3(0.06, 0.25, 0.8), SIMD3(0.3, 0.4, -0.5), SIMD3(0.2, 0.35, -0.8),
            SIMD3(0.03, 0.2, 0.03), SIMD3(0.19, 0.4, -0.03)
        ]
        let solids: [SIMD3<Double>] = [
            SIMD3(0.19, 0.2, 0.06), SIMD3(0.03, 0.2, -0.09), SIMD3(-0.06, 0.2, 1.5), SIMD3(0.06, 0.4, 0.5),
            SIMD3(0.3, 0.2, -0.5), SIMD3(0.25, 0.4, -1.5)
        ]
        for point in voids {
            XCTAssertFalse(walls.values.contains { Self.occupied($0, at: point) }, "\(point) is solid", file: file, line: line)
        }
        for point in solids {
            XCTAssertTrue(walls.values.contains { Self.occupied($0, at: point) }, "\(point) is void", file: file, line: line)
        }
    }

    /// Whether some triangle lies in the plane `z = zPlane` with every corner inside the closed x and height ranges.
    private static func hasFace(
        _ triangles: [[SIMD3<Double>]],
        zPlane: Double,
        x: ClosedRange<Double>,
        y: ClosedRange<Double>
    ) -> Bool {
        let tolerance = 1e-9
        return triangles.contains { corners in
            corners.allSatisfy { corner in
                abs(corner.z - zPlane) <= tolerance
                    && corner.x >= x.lowerBound - tolerance && corner.x <= x.upperBound + tolerance
                    && corner.y >= y.lowerBound - tolerance && corner.y <= y.upperBound + tolerance
            }
        }
    }

    /// Each aperture's far reveal is a face of its host in the plane of the aperture's far end, spanning its width and its
    /// realized sill and head. The north reveal is at z = 1, and the south reveal at z = -1, in the scene's own frame.
    private func assertRevealFaces(
        _ walls: [String: [[SIMD3<Double>]]],
        _ c: Case,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertTrue(
            Self.hasFace(
                walls["wall.north"] ?? [],
                zPlane: 1,
                x: -0.125 ... 0.125,
                y: c.baseElevation ... (c.baseElevation + c.northHead)
            ),
            "the north reveal at z = 1 is missing",
            file: file,
            line: line
        )
        XCTAssertTrue(
            Self.hasFace(
                walls["wall.south"] ?? [],
                zPlane: -1,
                x: 0.125 ... 0.375,
                y: (c.southBase + c.southSill) ... (c.southBase + c.southHead)
            ),
            "the south reveal at z = -1 is missing",
            file: file,
            line: line
        )
    }

    /// SplitMix64, so every run samples the same points.
    private struct SplitMix {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }

        /// A value in [low, high) from the top 53 bits.
        mutating func unit(_ low: Double, _ high: Double) -> Double {
            let fraction = Double(next() >> 11) / Double(UInt64(1) << 53)
            return low + (high - low) * fraction
        }
    }

    // MARK: Tests

    func testSharedLevelCornerWallsAreClosedTwoManifoldsAtOrigin() throws {
        assertClosedTwoManifolds(try generatedWalls(originCase))
    }

    func testSharedLevelCornerWallsAreClosedTwoManifoldsAtFarTranslation() throws {
        assertClosedTwoManifolds(try generatedWalls(farCase))
    }

    func testSharedLevelCornerKeepsAuthoredOccupancyAtOriginAndFarTranslation() throws {
        for c in [originCase, farCase] {
            let walls = try generatedWalls(c)
            assertClosedTwoManifolds(walls)
            assertAuthoredProbes(walls)
            try assertOccupancyMatchesAuthoredScene(c, walls)
            assertRevealFaces(walls, c)
        }
    }

    func testPositiveGapCornerKeepsAuthoredOccupancyAtOriginAndFarTranslation() throws {
        for origin in [SIMD2<Double>.zero, farOrigin] {
            let c = Case(origin: origin, southBase: Double(0.1).nextUp, southSill: 0.2)
            let walls = try generatedWalls(c)
            assertClosedTwoManifolds(walls)
            assertAuthoredProbes(walls)
            try assertOccupancyMatchesAuthoredScene(c, walls)
            assertRevealFaces(walls, c)
        }
    }

    /// The exact coincident level: the north head and the south sill both rise 0.25 m above a 0.25 m base, so the north top and
    /// the south bottom are one double at 0.5 m. The north top lifts one ulp, which gives the corner a band to split.
    func testExactCoincidentCornerWallsAreClosedAndKeepAuthoredOccupancy() throws {
        for origin in [SIMD2<Double>.zero, farOrigin] {
            let c = Case(
                origin: origin,
                baseElevation: 0.25,
                northHead: 0.25,
                southBase: 0.25,
                southSill: 0.25,
                southHead: 0.5
            )
            let walls = try generatedWalls(c)
            assertClosedTwoManifolds(walls)
            try assertOccupancyMatchesAuthoredScene(c, walls)
            assertRevealFaces(walls, c)
        }
    }

    /// Two apertures that overlap by 0.1 m at the corner leave a pinch that no one-ulp band can hold. The wall must fail closed
    /// with a verification error, not emit a surface where one vertex has two fans.
    func testTallerCornerOverlapFailsClosedInsteadOfPinching() throws {
        for origin in [SIMD2<Double>.zero, farOrigin] {
            XCTAssertThrowsError(try generatedWalls(Case(origin: origin, southSill: 0.1))) { error in
                XCTAssertTrue("\(error)".contains("solidVerificationFailed"), "unexpected error: \(error)")
            }
        }
    }

    /// The wide-gap control stays green: the south sill sits 1 mm above the north head, far beyond rounding.
    func testWideGapCornerControlKeepsThreeWallsAndAuthoredOccupancy() throws {
        for origin in [SIMD2<Double>.zero, farOrigin] {
            let c = Case(origin: origin, southBase: 0.1, southSill: 0.201)
            let walls = try generatedWalls(c)
            XCTAssertEqual(walls.count, 3)
            assertClosedTwoManifolds(walls)
            try assertOccupancyMatchesAuthoredScene(c, walls)
            assertRevealFaces(walls, c)
        }
    }
}
