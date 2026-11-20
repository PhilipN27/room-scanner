import Foundation

/// Checked derived-work bounds of one wall's lattice, computed from the cut counts before the arrangement is split.
///
/// The plan-cell bound counts cut edges only. Lines in general position split a convex region into at most
/// `1 + n + n(n - 1) / 2` cells, and the outline's own edges never split a cell. The height-band bound counts the levels
/// that the wall base, the wall top, and two bounds per cut can produce. Every product and sum is checked, so an
/// overflowing count fails with a typed error instead of wrapping into a small number that passes a limit.
struct RoomWallLatticeBudget: Equatable {
    /// Upper bound on plan cells: `1 + n + n(n - 1) / 2` for `n` cut edges.
    let planCells: Int
    /// Upper bound on height bands: `2c + 1` for `c` cuts, since the base, the top, and two bounds per cut give at most
    /// `2c + 2` distinct levels.
    let heightBands: Int

    /// The bounds of a wall whose cuts have the given numbers of plan edges.
    init(cutEdgeCounts: [Int], wall: String) throws {
        var lines = 0
        for count in cutEdgeCounts {
            lines = try Self.checkedSum(lines, count, wall: wall, resource: .planCells)
        }
        let pairs = try Self.checkedProduct(lines, lines - 1, wall: wall, resource: .planCells) / 2
        let regions = try Self.checkedSum(1, lines, wall: wall, resource: .planCells)
        planCells = try Self.checkedSum(regions, pairs, wall: wall, resource: .planCells)
        let doubled = try Self.checkedProduct(2, cutEdgeCounts.count, wall: wall, resource: .heightBands)
        heightBands = try Self.checkedSum(doubled, 1, wall: wall, resource: .heightBands)
    }

    /// `a * b`, or a derived-work overflow error.
    static func checkedProduct(_ a: Int, _ b: Int, wall: String, resource: RoomGeometryResource) throws -> Int {
        let (product, overflow) = a.multipliedReportingOverflow(by: b)
        guard !overflow else {
            throw RoomWallVolumeError.derivedWorkOverflow(wall: wall, resource: resource)
        }
        return product
    }

    /// `a + b`, or a derived-work overflow error.
    static func checkedSum(_ a: Int, _ b: Int, wall: String, resource: RoomGeometryResource) throws -> Int {
        let (sum, overflow) = a.addingReportingOverflow(b)
        guard !overflow else {
            throw RoomWallVolumeError.derivedWorkOverflow(wall: wall, resource: resource)
        }
        return sum
    }

    /// True when every vertex index of a mesh with `vertexCount` vertices fits in a UInt32.
    static func indicesFit(vertexCount: Int) -> Bool {
        vertexCount - 1 <= Int(UInt32.max)
    }
}
