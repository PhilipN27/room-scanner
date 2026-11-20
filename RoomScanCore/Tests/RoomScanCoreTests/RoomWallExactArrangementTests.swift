import XCTest
@testable import RoomScanCore

/// Exact arrangement behavior that the wall solids depend on. Containment is decided from exact vertices, so a cell
/// that lies inside a cut is never rejected by a rounded centroid. Concurrent cuts share one vertex for every order.
final class RoomWallExactArrangementTests: XCTestCase {
    private typealias Point = RoomWallExactPoint

    private func point(_ x: Double, _ z: Double) -> Point {
        Point(u: x, v: z)
    }

    /// A cell with two vertices on the slanted cut (1, 0) to (0, 1) and one vertex strictly inside it. The third vertex is
    /// inside by exactly 2^-53, and the rounded centroid of the three lies outside the cut. The exact test must keep it.
    func testContainmentUsesExactVerticesNotTheRoundedCentroid() throws {
        var arrangement = RoomWallArrangement()
        let outer = try XCTUnwrap(arrangement.cell([point(0, 0), point(1, 0), point(0, 1)]))
        let inside = try XCTUnwrap(arrangement.cell([
            point(0.5, 0.5),
            point(0.25, 0.75),
            point(0.375 - 0x1p-48, 0.625 + 31 * 0x1p-53)
        ]))
        XCTAssertTrue(arrangement.contains(inside, polygon: outer.vertices))

        // The same cell moved outward by 2^-52 is outside the cut, and must not be kept.
        let outside = try XCTUnwrap(arrangement.cell([
            point(0.5, 0.5),
            point(0.25, 0.75),
            point(0.375 - 0x1p-48, 0.625 + 33 * 0x1p-53)
        ]))
        XCTAssertFalse(arrangement.contains(outside, polygon: outer.vertices))
    }

    /// The hull orders points by their plane coordinates, not by their numerators. The unit square is written with the
    /// denominators 2, -3, 2, and 4, and the interior point (0.5, 0.5) is written with 4. Only the four corners remain.
    func testConvexHullOrdersHomogeneousPointsByTheirPlaneCoordinates() {
        func homogeneous(_ x: Double, _ z: Double, _ w: Double) -> Point {
            Point(
                x: RoomClearanceExactArithmetic.expansion(x),
                z: RoomClearanceExactArithmetic.expansion(z),
                w: RoomClearanceExactArithmetic.expansion(w)
            )
        }
        let corners = [
            homogeneous(0, 0, 2),
            homogeneous(-3, 0, -3),
            homogeneous(2, 2, 2),
            homogeneous(0, 4, 4)
        ]
        let center = homogeneous(2, 2, 4)
        let hull = RoomWallExactSign.convexHull(corners + [center])
        XCTAssertEqual(hull.count, 4)
        XCTAssertTrue(RoomWallExactSign.hasPositiveArea(hull))
        for corner in corners {
            XCTAssertTrue(hull.contains { RoomWallExactSign.coincides($0, corner) }, "every corner stays on the hull")
        }
        XCTAssertFalse(hull.contains { RoomWallExactSign.coincides($0, center) }, "the interior point is not a hull corner")
    }

    /// Three lines through (0.5, 0.5) meet at one vertex. For every order of cuts, the square makes six cells, the center
    /// is one interned vertex, and cutting again by any line changes nothing. Each order gives the same cell sizes.
    func testTripleConcurrenceSharesOneVertexForEveryCutOrder() throws {
        let square = [point(0, 0), point(1, 0), point(1, 1), point(0, 1)]
        let lines = [
            (point(0, 0.5), point(1, 0.5)),
            (point(0.5, 0), point(0.5, 1)),
            (point(0, 0), point(1, 1))
        ]
        let center = point(0.5, 0.5)
        var reference: [Int]?
        for order in [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]] {
            var arrangement = RoomWallArrangement()
            let root = try XCTUnwrap(arrangement.cell(square))
            var ids: [Int] = []
            for line in lines {
                let start = arrangement.corner(line.0)
                let end = arrangement.corner(line.1)
                ids.append(try XCTUnwrap(arrangement.line(from: start, to: end)))
            }
            var cells = [root]
            for index in order {
                cells = cells.flatMap { arrangement.split($0, by: ids[index]) }
            }
            for id in ids {
                cells = cells.flatMap { arrangement.split($0, by: id) }
            }
            XCTAssertEqual(cells.count, 6, "order \(order)")
            XCTAssertEqual(
                arrangement.points.filter { RoomWallExactSign.coincides($0, center) }.count,
                1,
                "the concurrence must be one vertex for order \(order)"
            )
            let sizes = cells.map { $0.vertices.count }.sorted()
            if let reference {
                XCTAssertEqual(sizes, reference, "order \(order) changes the cells")
            } else {
                reference = sizes
            }
        }
    }
}
