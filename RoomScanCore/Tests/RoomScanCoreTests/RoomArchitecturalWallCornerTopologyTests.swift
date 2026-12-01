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

    // MARK: Exact output

    /// Coordinates as integers in units of 2^-58 m. Every stored coordinate in these scenes is a multiple of that unit, and the
    /// conversion fails rather than rounds when one is not, so every comparison below is exact integer arithmetic.
    private static let unitScale = 0x1p58

    private struct UnitPoint: Hashable {
        let x: Int64
        let y: Int64
        let z: Int64
    }

    /// A plan position in units.
    private struct UnitPlan {
        let x: Int64
        let z: Int64
    }

    private enum FacePlane {
        case horizontal
        case constantX
        case constantZ
    }

    private struct UnitTriangle {
        let corners: [UnitPoint]
        let plane: FacePlane
    }

    /// One horizontal face above a plan point. `upward` is the sign of its normal, so a closed outward solid alternates
    /// between a downward face where it starts and an upward face where it ends.
    private struct Crossing {
        let height: Int64
        let upward: Bool
    }

    /// An open interval of units.
    private struct UnitInterval {
        let low: Int64
        let high: Int64

        func strictlyContains(_ value: Int64) -> Bool {
            low < value && value < high
        }
    }

    private struct UnitBox {
        let x: UnitInterval
        let y: UnitInterval
        let z: UnitInterval

        func strictlyContains(_ plan: UnitPlan, height: Int64) -> Bool {
            x.strictlyContains(plan.x) && z.strictlyContains(plan.z) && y.strictlyContains(height)
        }
    }

    private static func units(_ value: Double) -> Int64? {
        let scaled = value * unitScale
        guard scaled == scaled.rounded(), abs(scaled) < 0x1p62 else {
            return nil
        }
        return Int64(scaled)
    }

    private static func requiredUnits(_ value: Double) throws -> Int64 {
        try XCTUnwrap(units(value), "\(value) is not a multiple of 2^-58 m")
    }

    /// The exact sign of a * b - c * d, from full-width products.
    private static func signOfDifference(_ a: Int64, _ b: Int64, _ c: Int64, _ d: Int64) -> Int {
        let left = a.multipliedFullWidth(by: b)
        let right = c.multipliedFullWidth(by: d)
        if left.high != right.high {
            return left.high < right.high ? -1 : 1
        }
        if left.low != right.low {
            return left.low < right.low ? -1 : 1
        }
        return 0
    }

    /// The exact sign of the plan turn from `a` to `b` to `c` in (x, z).
    private static func planTurn(_ a: UnitPlan, _ b: UnitPlan, _ c: UnitPlan) -> Int {
        signOfDifference(b.x - a.x, c.z - a.z, b.z - a.z, c.x - a.x)
    }

    /// The exact sign of the turn from `a` to `b` to `c` in the (x, height) plane.
    private static func elevationTurn(_ a: UnitPoint, _ b: UnitPoint, _ c: (x: Int64, y: Int64)) -> Int {
        signOfDifference(b.x - a.x, c.y - a.y, b.y - a.y, c.x - a.x)
    }

    /// Where `point` lies against a triangle given by its turn function: 1 strictly inside, 0 on its boundary, -1 outside.
    private static func placement(_ turns: [Int], area: Int) -> Int {
        if turns.contains(-area) {
            return -1
        }
        return turns.contains(0) ? 0 : 1
    }

    /// Each wall's faces in units, classified by axis plane. A face in no axis plane, or a coordinate off the unit grid, fails.
    private func unitWalls(
        _ walls: [String: [[SIMD3<Double>]]],
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> [String: [UnitTriangle]]? {
        var result: [String: [UnitTriangle]] = [:]
        for (name, triangles) in walls {
            var converted: [UnitTriangle] = []
            for corners in triangles {
                let points = corners.compactMap { corner -> UnitPoint? in
                    guard let x = Self.units(corner.x), let y = Self.units(corner.y), let z = Self.units(corner.z) else {
                        return nil
                    }
                    return UnitPoint(x: x, y: y, z: z)
                }
                guard points.count == 3 else {
                    XCTFail("\(name) has a coordinate off the 2^-58 m grid in \(corners)", file: file, line: line)
                    return nil
                }
                let plane: FacePlane
                if points.allSatisfy({ $0.y == points[0].y }) {
                    plane = .horizontal
                } else if points.allSatisfy({ $0.x == points[0].x }) {
                    plane = .constantX
                } else if points.allSatisfy({ $0.z == points[0].z }) {
                    plane = .constantZ
                } else {
                    XCTFail("\(name) has a face in no axis plane: \(corners)", file: file, line: line)
                    return nil
                }
                converted.append(UnitTriangle(corners: points, plane: plane))
            }
            result[name] = converted
        }
        return result
    }

    /// The horizontal faces whose plan strictly contains `plan`, sorted by height. Returns nil when `plan` lies on the plan
    /// boundary of a horizontal face, where the vertical line through it would graze a face.
    private static func crossings(_ triangles: [UnitTriangle], at plan: UnitPlan) -> [Crossing]? {
        var result: [Crossing] = []
        for triangle in triangles where triangle.plane == .horizontal {
            let corners = triangle.corners.map { UnitPlan(x: $0.x, z: $0.z) }
            let area = planTurn(corners[0], corners[1], corners[2])
            guard area != 0 else {
                continue
            }
            let turns = (0..<3).map { planTurn(corners[$0], corners[($0 + 1) % 3], plan) }
            switch placement(turns, area: area) {
            case 1:
                // The y component of the face normal is the negated plan turn in (x, z).
                result.append(Crossing(height: triangle.corners[0].y, upward: area < 0))
            case 0:
                return nil
            default:
                continue
            }
        }
        return result.sorted { $0.height < $1.height }
    }

    /// The opening and wall boxes of the scene in its own frame, from the declared nodes, thickness, base, and opening inputs.
    private func authoredBoxes(_ c: Case) throws -> (walls: [UnitBox], openings: [UnitBox]) {
        let local = Case(
            origin: .zero,
            baseElevation: c.baseElevation,
            northHead: c.northHead,
            southBase: c.southBase,
            southSill: c.southSill,
            southHead: c.southHead
        )
        let walls = frames(local)
        let half = try Self.requiredUnits(thickness / 2)
        func across(_ center: Double) throws -> UnitInterval {
            let value = try Self.requiredUnits(center)
            return UnitInterval(low: value - half, high: value + half)
        }
        func span(_ wall: WallFrame, from near: Double, to far: Double) throws -> (x: UnitInterval, z: UnitInterval) {
            let alongX = wall.start.z == wall.end.z
            let start = try Self.requiredUnits(alongX ? wall.start.x : wall.start.z)
            let end = try Self.requiredUnits(alongX ? wall.end.x : wall.end.z)
            let direction: Int64 = end > start ? 1 : -1
            let a = start + direction * (try Self.requiredUnits(near))
            let b = start + direction * (try Self.requiredUnits(far))
            let along = UnitInterval(low: min(a, b), high: max(a, b))
            return alongX ? (along, try across(wall.start.z)) : (try across(wall.start.x), along)
        }
        func heights(_ base: Double, _ low: Double, _ high: Double) throws -> UnitInterval {
            let b = try Self.requiredUnits(base)
            return UnitInterval(low: b + (try Self.requiredUnits(low)), high: b + (try Self.requiredUnits(high)))
        }
        var wallBoxes: [UnitBox] = []
        for wall in walls {
            let length = abs(wall.start.z == wall.end.z ? wall.end.x - wall.start.x : wall.end.z - wall.start.z)
            let plan = try span(wall, from: 0, to: length)
            wallBoxes.append(UnitBox(x: plan.x, y: try heights(wall.base, 0, wallHeight), z: plan.z))
        }
        let openings = try openingFrames(local)
        let openingBoxes = try openings.map { entry -> UnitBox in
            let offset = entry.opening.startOffsetMeters
            let plan = try span(entry.host, from: offset, to: offset + entry.opening.widthMeters)
            let y = try heights(entry.host.base, entry.opening.sillHeightMeters, entry.opening.headHeightMeters)
            return UnitBox(x: plan.x, y: y, z: plan.z)
        }
        return (wallBoxes, openingBoxes)
    }

    /// The exact level `base + offset` in units, and the doubles that round it down and up.
    private struct AuthoredLevel {
        let exact: Int64
        let down: Double
        let up: Double
    }

    private static func level(_ base: Double, _ offset: Double) throws -> AuthoredLevel {
        let exact = try requiredUnits(base) + (try requiredUnits(offset))
        let nearest = base + offset
        let nearestUnits = try requiredUnits(nearest)
        return AuthoredLevel(
            exact: exact,
            down: nearestUnits <= exact ? nearest : nearest.nextDown,
            up: nearestUnits >= exact ? nearest : nearest.nextUp
        )
    }

    private static func steppedDouble(_ value: Double, _ steps: Int) -> Double {
        var result = value
        for _ in 0..<abs(steps) {
            result = steps > 0 ? result.nextUp : result.nextDown
        }
        return result
    }

    /// Plan probes in the scene's own frame, as unit-grid doubles off every cut line: the four quarters of the step wall at the
    /// corner, points beside the corner, both aperture interiors, and solid wall past each aperture.
    private var exactPlanProbes: [(name: String, x: Double, z: Double)] {
        let k = 1.0 / 1024
        return [
            ("corner north reach", 37 * k, 81 * k),
            ("corner south reach", 0.125 + 53 * k, -71 * k),
            ("corner north-east quarter", 0.125 + 19 * k, 43 * k),
            ("corner south-west quarter", 89 * k, -23 * k),
            ("corner north reach next to the node", 0.125 - 3 * k / 4, 5 * k / 4),
            ("corner south reach next to the node", 0.125 + 5 * k / 4, -3 * k / 4),
            ("corner north-east next to the node", 0.125 + 3 * k / 4, 7 * k / 4),
            ("corner south-west next to the node", 0.125 - 7 * k / 4, -5 * k / 4),
            ("north wall beside the corner", -50 * k, 33 * k),
            ("north aperture", -61 * k, 0.5 + 13 * k),
            ("north aperture near its far reveal", 47 * k, 0.75 + 3 * k),
            ("north wall past the aperture", -61 * k, 1.5 + 7 * k),
            ("south aperture", 0.3 + 11 * k, -0.5 - 9 * k),
            ("south aperture near its far reveal", 0.2 + 5 * k, -0.8 + 3 * k),
            ("south wall past the aperture", 0.25 + 17 * k, -1.5 - 5 * k)
        ]
    }

    /// The expected realized void bounds at the corner: the north top and the south bottom.
    private struct CornerLevels {
        let northTop: Double
        let southBottom: Double
    }

    /// Exact emitted output against exact authored bounds, in the scene's own frame.
    ///
    /// Each wall is read along vertical lines through the plan probes. Along each line the horizontal faces must alternate
    /// between downward and upward with no two at one height, which checks orientation and closedness along the line. The
    /// occupancy at a height is the parity of the faces below it. Heights are every double, and every odd unit between
    /// doubles, within three representable steps of each authored aperture level, plus coarse heights away from every level.
    /// An odd unit is never a stored double or an authored level, so it reads the band interiors that no double reaches.
    ///
    /// Generated solid must be authored solid everywhere, so no aperture is refilled and no void moves inward. Generated void
    /// may exceed the authored void only strictly within one representable step beyond the directed rounding of an authored
    /// level, which is the least void a realized level can add. At coarse heights the two must agree exactly.
    private func assertExactOutput(
        _ c: Case,
        _ walls: [String: [[SIMD3<Double>]]],
        corner: CornerLevels,
        label: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        guard let exactWalls = unitWalls(walls, file: file, line: line) else {
            return
        }
        let boxes = try authoredBoxes(c)
        let levels = [
            try Self.level(c.baseElevation, 0),
            try Self.level(c.baseElevation, c.northHead),
            try Self.level(c.southBase, c.southSill),
            try Self.level(c.southBase, c.southHead)
        ]
        var windowHeights = Set<Int64>()
        for level in levels {
            let low = try Self.requiredUnits(Self.steppedDouble(level.down, -3))
            let high = try Self.requiredUnits(Self.steppedDouble(level.up, 3))
            var double = Self.steppedDouble(level.down, -3)
            while try Self.requiredUnits(double) <= high {
                windowHeights.insert(try Self.requiredUnits(double))
                double = double.nextUp
            }
            for value in stride(from: low | 1, to: high, by: 2) {
                windowHeights.insert(value)
            }
        }
        let coarseHeights = try [0.15, 0.2, 0.27, 0.35, 0.45, 0.6, 1.2, 2.5].map { try Self.requiredUnits($0) + 1 }
        // The doubles just outside each realized band. Those of the corner band are never a face level. A neighbour of another
        // level can be a face level, such as the base of a wall one ulp higher, and is then read as a face instead.
        let faceLevels = Set(exactWalls.values.flatMap { $0 }.filter { $0.plane == .horizontal }.map(\.corners[0].y))
        let cornerNeighbours = [corner.southBottom.nextDown, corner.northTop.nextUp]
        for neighbour in cornerNeighbours {
            XCTAssertFalse(
                faceLevels.contains(try Self.requiredUnits(neighbour)),
                "\(label): the corner band neighbour \(neighbour) is a face level",
                file: file,
                line: line
            )
        }
        var neighbours: [Double] = []
        for value in cornerNeighbours + levels.flatMap({ [$0.down.nextDown, $0.up.nextUp] }) {
            if !neighbours.contains(value), !faceLevels.contains(try Self.requiredUnits(value)) {
                neighbours.append(value)
            }
        }

        func authoredSolid(_ plan: UnitPlan, _ height: Int64) -> Bool {
            boxes.walls.contains { $0.strictlyContains(plan, height: height) }
                && !boxes.openings.contains { $0.strictlyContains(plan, height: height) }
        }
        func withinOneStep(_ height: Int64) -> Bool {
            levels.contains { level in
                let low = Self.units(Self.steppedDouble(level.down, -1)) ?? .max
                let high = Self.units(Self.steppedDouble(level.up, 1)) ?? .min
                return low < height && height < high
            }
        }

        var intrusions: [String] = []
        var excess: [String] = []
        var coarseMismatches: [String] = []
        var enlarged = 0
        var readings = 0
        var neighbourReadings = 0
        for probe in exactPlanProbes {
            let plan = UnitPlan(x: try Self.requiredUnits(probe.x), z: try Self.requiredUnits(probe.z))
            var columns: [[Crossing]] = []
            for name in wallNames {
                guard let column = Self.crossings(exactWalls[name] ?? [], at: plan) else {
                    XCTFail("\(label): \(probe.name) lies on a face boundary of \(name)", file: file, line: line)
                    return
                }
                for (index, crossing) in column.enumerated() {
                    XCTAssertEqual(
                        crossing.upward,
                        index % 2 == 1,
                        "\(label): \(name) faces over \(probe.name) do not alternate in orientation",
                        file: file,
                        line: line
                    )
                    if index > 0 {
                        XCTAssertLessThan(
                            column[index - 1].height,
                            crossing.height,
                            "\(label): \(name) has coincident faces over \(probe.name)",
                            file: file,
                            line: line
                        )
                    }
                }
                XCTAssertEqual(column.count % 2, 0, "\(label): \(name) is open over \(probe.name)", file: file, line: line)
                columns.append(column)
            }
            /// Generated occupancy at `height`, or nil when a face lies at exactly that height over the probe.
            func generatedSolid(_ height: Int64) -> Bool? {
                var solid = false
                for column in columns {
                    if column.contains(where: { $0.height == height }) {
                        return nil
                    }
                    if column.filter({ $0.height < height }).count % 2 == 1 {
                        solid = true
                    }
                }
                return solid
            }
            for height in windowHeights.sorted() {
                guard let generated = generatedSolid(height) else {
                    continue
                }
                readings += 1
                let expected = authoredSolid(plan, height)
                let at = "\(probe.name) at \(Double(height) / Self.unitScale) + \(height) units"
                if generated, !expected {
                    intrusions.append(at)
                } else if !generated, expected {
                    enlarged += 1
                    if !withinOneStep(height) {
                        excess.append(at)
                    }
                }
            }
            for neighbour in neighbours {
                let height = try Self.requiredUnits(neighbour)
                guard let generated = generatedSolid(height) else {
                    XCTFail("\(label): a face lies at the band neighbour \(neighbour) over \(probe.name)", file: file, line: line)
                    continue
                }
                neighbourReadings += 1
                if generated != authoredSolid(plan, height) {
                    coarseMismatches.append("\(probe.name) at the band neighbour \(neighbour)")
                }
            }
            for height in coarseHeights {
                guard let generated = generatedSolid(height) else {
                    XCTFail("\(label): a face lies at a coarse height over \(probe.name)", file: file, line: line)
                    continue
                }
                readings += 1
                if generated != authoredSolid(plan, height) {
                    coarseMismatches.append("\(probe.name) at \(Double(height) / Self.unitScale)")
                }
            }
        }
        XCTAssertTrue(intrusions.isEmpty, "\(label): generated solid inside an authored void at \(intrusions.count) readings, first \(intrusions.prefix(3))", file: file, line: line)
        XCTAssertTrue(excess.isEmpty, "\(label): void beyond one representable step of every authored level at \(excess.count) readings, first \(excess.prefix(3))", file: file, line: line)
        XCTAssertTrue(coarseMismatches.isEmpty, "\(label): occupancy differs at \(coarseMismatches.count) exact readings, first \(coarseMismatches.prefix(3))", file: file, line: line)
        XCTAssertEqual(neighbourReadings, exactPlanProbes.count * neighbours.count, file: file, line: line)
        print("B02 exact output \(label): \(readings) window and coarse readings, \(neighbourReadings) band-neighbour readings, \(enlarged) conservative enlargement readings, \(intrusions.count) intrusions, \(excess.count) readings past one step")

        try assertCornerLevels(exactWalls, corner: corner, label: label, file: file, line: line)
        try assertRevealFace(
            exactWalls["wall.north"] ?? [],
            plane: 1,
            x: (-0.125, 0.125),
            y: (c.baseElevation, try Self.level(c.baseElevation, c.northHead).up),
            normalTowardPositiveZ: false,
            label: "\(label) north reveal",
            file: file,
            line: line
        )
        try assertRevealFace(
            exactWalls["wall.south"] ?? [],
            plane: -1,
            x: (0.125, 0.375),
            y: (corner.southBottom, try Self.level(c.southBase, c.southHead).up),
            normalTowardPositiveZ: true,
            label: "\(label) south reveal",
            file: file,
            line: line
        )
    }

    /// The realized levels near the corner are exactly the expected north top and south bottom, and no other horizontal face
    /// lies within three representable steps of either.
    private func assertCornerLevels(
        _ walls: [String: [UnitTriangle]],
        corner: CornerLevels,
        label: String,
        file: StaticString,
        line: UInt
    ) throws {
        var windows: [(Int64, Int64)] = []
        for value in [corner.northTop, corner.southBottom] {
            windows.append((
                try Self.requiredUnits(Self.steppedDouble(value, -3)),
                try Self.requiredUnits(Self.steppedDouble(value, 3))
            ))
        }
        let found = Set(walls.values.flatMap { $0 }.filter { $0.plane == .horizontal }.map(\.corners[0].y).filter { height in
            windows.contains { $0.0 <= height && height <= $0.1 }
        })
        let expected = Set([try Self.requiredUnits(corner.northTop), try Self.requiredUnits(corner.southBottom)])
        XCTAssertEqual(
            found,
            expected,
            "\(label): realized corner levels \(found.sorted().map { Double($0) / Self.unitScale }) differ from \(expected.sorted().map { Double($0) / Self.unitScale })",
            file: file,
            line: line
        )
    }

    /// An aperture's far reveal is exactly the rectangle in the plane `z = plane` with the given x and height bounds. Every face
    /// of that plane lies in the rectangle and faces into the aperture, the four corners are emitted vertices, and points inside
    /// it, including one unit from each height bound, are covered by exactly one face while one unit past each bound is not.
    private func assertRevealFace(
        _ triangles: [UnitTriangle],
        plane: Double,
        x: (Double, Double),
        y: (Double, Double),
        normalTowardPositiveZ: Bool,
        label: String,
        file: StaticString,
        line: UInt
    ) throws {
        let z = try Self.requiredUnits(plane)
        let x0 = try Self.requiredUnits(x.0)
        let x1 = try Self.requiredUnits(x.1)
        let y0 = try Self.requiredUnits(y.0)
        let y1 = try Self.requiredUnits(y.1)
        let faces = triangles.filter { $0.plane == .constantZ && $0.corners[0].z == z }
        XCTAssertFalse(faces.isEmpty, "\(label): no face lies in the reveal plane", file: file, line: line)
        var vertices = Set<UnitPoint>()
        for face in faces {
            for corner in face.corners {
                vertices.insert(corner)
                XCTAssertTrue(
                    x0 <= corner.x && corner.x <= x1 && y0 <= corner.y && corner.y <= y1,
                    "\(label): a reveal corner lies outside the expected rectangle at height \(Double(corner.y) / Self.unitScale)",
                    file: file,
                    line: line
                )
            }
            // The z component of the face normal is the turn in (x, height).
            let turn = Self.elevationTurn(face.corners[0], face.corners[1], (face.corners[2].x, face.corners[2].y))
            XCTAssertEqual(turn > 0, normalTowardPositiveZ, "\(label): a reveal face points away from the aperture", file: file, line: line)
        }
        for cornerX in [x0, x1] {
            for cornerY in [y0, y1] {
                XCTAssertTrue(
                    vertices.contains(UnitPoint(x: cornerX, y: cornerY, z: z)),
                    "\(label): the corner (\(Double(cornerX) / Self.unitScale), \(Double(cornerY) / Self.unitScale)) is not an emitted vertex",
                    file: file,
                    line: line
                )
            }
        }
        func coverCount(_ px: Int64, _ py: Int64) -> Int? {
            var count = 0
            for face in faces {
                let a = face.corners
                let area = Self.elevationTurn(a[0], a[1], (a[2].x, a[2].y))
                guard area != 0 else { continue }
                let turns = (0..<3).map { Self.elevationTurn(a[$0], a[($0 + 1) % 3], (px, py)) }
                switch Self.placement(turns, area: area) {
                case 1:
                    count += 1
                case 0:
                    return nil
                default:
                    continue
                }
            }
            return count
        }
        let width = x1 - x0
        let xs = [x0 + width / 7 + 1, x0 + width / 2 + 3, x1 - width / 5 - 1]
        let middle = y0 + (y1 - y0) / 2 + 1
        for px in xs {
            for (py, expected) in [(y0 + 1, 1), (middle, 1), (y1 - 1, 1), (y0 - 1, 0), (y1 + 1, 0)] {
                guard let count = coverCount(px, py) else {
                    XCTFail("\(label): a reveal probe lies on a face edge", file: file, line: line)
                    continue
                }
                XCTAssertEqual(
                    count,
                    expected,
                    "\(label): the reveal point (\(Double(px) / Self.unitScale), \(Double(py) / Self.unitScale)) is covered \(count) times",
                    file: file,
                    line: line
                )
            }
        }
    }

    /// The expected corner levels from test-owned directed rounding of the authored levels. A lift moves the north top one
    /// representable step up, which is the band the exact coincident level needs.
    private func cornerLevels(_ c: Case, lift: Bool) throws -> CornerLevels {
        let northTop = try Self.level(c.baseElevation, c.northHead).up
        return CornerLevels(
            northTop: lift ? northTop.nextUp : northTop,
            southBottom: try Self.level(c.southBase, c.southSill).down
        )
    }

    func testSharedLevelCornerExactOutputMatchesAuthoredBoundsAtOriginAndFarTranslation() throws {
        for c in [originCase, farCase] {
            let corner = try cornerLevels(c, lift: false)
            XCTAssertEqual(corner.southBottom, 0x1.3333333333333p-2)
            XCTAssertEqual(corner.northTop, 0x1.3333333333334p-2)
            let walls = try generatedWalls(c)
            assertClosedTwoManifolds(walls)
            try assertExactOutput(c, walls, corner: corner, label: "shared level at \(c.origin)")
        }
    }

    func testPositiveGapCornerExactOutputMatchesAuthoredBoundsAtOriginAndFarTranslation() throws {
        for origin in [SIMD2<Double>.zero, farOrigin] {
            let c = Case(origin: origin, southBase: Double(0.1).nextUp, southSill: 0.2)
            let gap = try Self.level(c.southBase, c.southSill).exact - (try Self.level(c.baseElevation, c.northHead).exact)
            XCTAssertEqual(Double(gap) / Self.unitScale, 0x1p-56, "the authored gap is not 2^-56 m")
            let corner = try cornerLevels(c, lift: false)
            XCTAssertEqual(corner.southBottom, 0x1.3333333333333p-2)
            XCTAssertEqual(corner.northTop, 0x1.3333333333334p-2)
            let walls = try generatedWalls(c)
            assertClosedTwoManifolds(walls)
            try assertExactOutput(c, walls, corner: corner, label: "positive gap at \(origin)")
        }
    }

    func testExactCoincidentCornerExactOutputMatchesAuthoredBoundsAtOriginAndFarTranslation() throws {
        for origin in [SIMD2<Double>.zero, farOrigin] {
            let c = Case(origin: origin, baseElevation: 0.25, northHead: 0.25, southBase: 0.25, southSill: 0.25, southHead: 0.5)
            let corner = try cornerLevels(c, lift: true)
            XCTAssertEqual(corner.southBottom, 0.5)
            XCTAssertEqual(corner.northTop, Double(0.5).nextUp)
            let walls = try generatedWalls(c)
            assertClosedTwoManifolds(walls)
            try assertExactOutput(c, walls, corner: corner, label: "exact coincident at \(origin)")
        }
    }

    func testWideGapCornerExactOutputMatchesAuthoredBoundsAtOriginAndFarTranslation() throws {
        for origin in [SIMD2<Double>.zero, farOrigin] {
            let c = Case(origin: origin, southBase: 0.1, southSill: 0.201)
            let corner = try cornerLevels(c, lift: false)
            XCTAssertGreaterThan(corner.southBottom, Self.steppedDouble(corner.northTop, 3))
            let walls = try generatedWalls(c)
            assertClosedTwoManifolds(walls)
            try assertExactOutput(c, walls, corner: corner, label: "wide gap at \(origin)")
        }
    }
}
