import Foundation
import XCTest
@testable import RoomScanCore

/// Dense lattice-aligned footprints with 29 to 51 holes. Each layout comes from a fixed seed, so every
/// case reproduces exactly. The indices below are the seed-20241118 cases with 29 to 51 holes that the
/// rounded-sign triangulator rejected. The generator and its draw order are part of the fixture.
final class RoomNeutralPolygonDenseHoleTests: XCTestCase {
    typealias Point = RoomArchitecturalPlanPoint

    private static let formerlyRejectedIndices: [Int] = [
        100, 127, 159, 223, 280, 332, 433, 477, 501, 506, 550, 625, 637, 766, 768,
        812, 819, 855, 1040, 1086, 1104, 1130, 1146, 1245, 1254, 1299, 1316, 1332, 1348, 1438,
        1462, 1484, 1521, 1529, 1571, 1737, 1813, 1869, 1910, 2060, 2075, 2168, 2173, 2193, 2271,
        2279, 2283, 2292, 2377, 2386, 2387, 2447, 2577, 2610, 2683, 2830, 2903, 2926, 2984
    ]

    struct Layout {
        let columns: Int
        let rows: Int
        let holes: [[Point]]

        var outer: [Point] {
            [Point(x: 0, z: 0), Point(x: Double(columns), z: 0),
             Point(x: Double(columns), z: Double(rows)), Point(x: 0, z: Double(rows))]
        }
    }

    /// Replays the generator for cases 0...last. Each case draws its grid, its cell order, its hole
    /// count, and then one shape and rotation per hole.
    static func layouts(seed: UInt64, through last: Int) -> [Int: Layout] {
        var rng = LatticeRandom(state: seed)
        var result: [Int: Layout] = [:]
        for index in 0...last {
            let columns = 6 + rng.int(12)
            let rows = 3 + rng.int(4)
            var order = Array(0..<(columns * rows))
            for i in stride(from: order.count - 1, to: 0, by: -1) {
                order.swapAt(i, rng.int(i + 1))
            }
            let count = min(order.count, 29 + rng.int(23))
            var holes: [[Point]] = []
            for cell in order.prefix(count) {
                let column = cell % columns
                let row = cell / columns
                holes.append(hole(rng.int(9), cx: Double(column) + 0.5, cz: Double(row) + 0.5, rotation: rng.int(4)))
            }
            result[index] = Layout(columns: columns, rows: rows, holes: holes)
        }
        return result
    }

    /// A lattice-aligned hole: square, diamond, or triangle, at one of three radii, rotated in quarter turns.
    /// Holes come back clockwise, as footprints require.
    static func hole(_ kind: Int, cx: Double, cz: Double, rotation: Int) -> [Point] {
        let h = [0.2, 0.25, 0.3][kind % 3]
        var ring: [Point]
        switch (kind / 3) % 3 {
        case 0:
            ring = [Point(x: cx - h, z: cz - h), Point(x: cx + h, z: cz - h),
                    Point(x: cx + h, z: cz + h), Point(x: cx - h, z: cz + h)]
        case 1:
            ring = [Point(x: cx + h, z: cz), Point(x: cx, z: cz + h),
                    Point(x: cx - h, z: cz), Point(x: cx, z: cz - h)]
        default:
            ring = [Point(x: cx - h, z: cz - h), Point(x: cx + h, z: cz - h), Point(x: cx, z: cz + h)]
        }
        for _ in 0..<rotation {
            ring = ring.map { Point(x: cx - ($0.z - cz), z: cz + ($0.x - cx)) }
        }
        return doubledArea(ring) > 0 ? Array(ring.reversed()) : ring
    }

    func testFormerlyRejectedDenseLayoutsTriangulateAndExtrudeAsClosedPrisms() throws {
        XCTAssertEqual(Self.formerlyRejectedIndices.count, 59)
        let cases = Self.layouts(seed: 20_241_118, through: Self.formerlyRejectedIndices.max() ?? 0)
        for index in Self.formerlyRejectedIndices {
            let layout = try XCTUnwrap(cases[index])
            XCTAssertTrue((29...51).contains(layout.holes.count), "case \(index) has \(layout.holes.count) holes")
            try assertExtrudesExactly(layout, label: "seed 20241118 case \(index)")
        }
    }

    func testDenseLayoutSampleFromSecondSeedTriangulatesAndExtrudes() throws {
        let cases = Self.layouts(seed: 7_777_777, through: 199)
        for index in 0...199 {
            try assertExtrudesExactly(try XCTUnwrap(cases[index]), label: "seed 7777777 case \(index)")
        }
    }

    func testExplicitSeventeenByTwoDiamondLayoutWithThirtyOneHolesExtrudes() throws {
        var holes: [[Point]] = []
        for column in 0..<17 where holes.count < 31 {
            holes.append(Self.hole(3, cx: Double(column) + 0.5, cz: 0.5, rotation: 0))
        }
        for column in 0..<14 where holes.count < 31 {
            holes.append(Self.hole(3, cx: Double(column) + 0.5, cz: 1.5, rotation: 0))
        }
        XCTAssertEqual(holes.count, 31)
        try assertExtrudesExactly(Layout(columns: 17, rows: 2, holes: holes), label: "diamond 17x2")
    }

    /// Extrudes through the public path and checks the result against an independent oracle: the shoelace
    /// area of the contour minus every hole, a closed watertight prism, and the top cap's projected area.
    private func assertExtrudesExactly(_ layout: Layout, label: String) throws {
        let footprint = try NeutralPolygonFixtures.footprint(
            layout.outer,
            holes: layout.holes.enumerated().map { (id: "hole.\($0.offset)", corners: $0.element) }
        )
        let mesh = try NeutralPolygonFixtures.extrude(footprint, heightMeters: 2.5)
        let expected = NeutralPolygonFixtures.expectedArea(footprint)
        NeutralPolygonFixtures.assertClosedPrism(mesh, area: expected, height: 2.5)
        let topCaps = NeutralPolygonFixtures.allTriangles(mesh).filter {
            NeutralPolygonFixtures.faceNormal(mesh, $0).y > 0.5
        }
        XCTAssertFalse(topCaps.isEmpty, label)
        XCTAssertEqual(
            NeutralPolygonFixtures.projectedArea(mesh, topCaps),
            expected,
            accuracy: 1e-9 * max(1, expected),
            label
        )
    }

    private static func doubledArea(_ ring: [Point]) -> Double {
        var sum = 0.0
        for index in ring.indices {
            let current = ring[index]
            let next = ring[(index + 1) % ring.count]
            sum += current.x * next.z - next.x * current.z
        }
        return sum
    }
}

/// Draws matching the generator that produced the rejected cases.
private struct LatticeRandom {
    var state: UInt64

    mutating func int(_ n: Int) -> Int {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Int((state >> 11) % UInt64(n))
    }
}
