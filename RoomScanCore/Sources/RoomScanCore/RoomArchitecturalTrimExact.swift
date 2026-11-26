import Foundation

/// A convex trim piece in exact arithmetic. `plan` holds counterclockwise corners in the `(u, v)` plane of the wall it is cut
/// in, and `bottom` and `top` are absolute heights above the scene's zero, all exact. Each decision that cuts trim is the sign
/// of an exact polynomial, so no tolerance decides whether trim enters a neighboring solid or only touches it.
struct RoomTrimExactPiece: Equatable {
    typealias Expansion = RoomClearanceExactArithmetic.Expansion

    let plan: [RoomWallExactPoint]
    let bottom: Expansion
    let top: Expansion
}

/// Convex trim arithmetic on exact pieces. A cut keeps convex pieces, and a piece that meets an obstacle only along a
/// boundary stays whole. Each cell lives in a `RoomWallArrangement`, so a new corner is the exact crossing of two stored
/// lines, and nothing is rounded before the decision it feeds.
enum RoomTrimExact {
    typealias Exact = RoomClearanceExactArithmetic
    typealias Expansion = Exact.Expansion
    private typealias Cell = RoomWallArrangement.Cell

    static func exact(_ value: Double) -> Expansion {
        Exact.expansion(value)
    }

    /// The strip between two lateral offsets of a wall, bounded by its resolved end cuts. Each cut is the exact line
    /// `u = offset + slope * v`. Where the two cuts cross inside the strip, the strip ends at the crossing and stays convex.
    static func strip(
        of placement: RoomWallPlacement,
        near: Double,
        far: Double,
        bottom: Expansion,
        top: Expansion
    ) -> RoomTrimExactPiece {
        let start = placement.startCut
        let end = placement.endCut
        // A bound on every cut across the band, so the starting rectangle contains the whole strip.
        let reach = 1 + abs(start.offset) + abs(end.offset) + (abs(start.slope) + abs(end.slope)) * max(abs(near), abs(far))
        var arrangement = RoomWallArrangement()
        guard let rectangle = arrangement.cell([
            RoomWallExactPoint(u: -reach, v: near),
            RoomWallExactPoint(u: reach, v: near),
            RoomWallExactPoint(u: reach, v: far),
            RoomWallExactPoint(u: -reach, v: far)
        ]) else {
            return RoomTrimExactPiece(plan: [], bottom: bottom, top: top)
        }
        // The start cut keeps u >= start(v), which is the left side of the line from its far end to its near end. The end cut
        // keeps u <= end(v), which is the left side of the line from its near end to its far end.
        guard let afterStart = keepLeft(&arrangement, rectangle, from: cutPoint(start, far), to: cutPoint(start, near)),
              let kept = keepLeft(&arrangement, afterStart, from: cutPoint(end, near), to: cutPoint(end, far))
        else {
            return RoomTrimExactPiece(plan: [], bottom: bottom, top: top)
        }
        return RoomTrimExactPiece(plan: corners(of: kept, in: arrangement), bottom: bottom, top: top)
    }

    /// The box between `u0` and `u1` along the wall and `v0` and `v1` across it, with heights `h0` and `h1` above the base.
    static func rectangle(
        in placement: RoomWallPlacement,
        u0: Expansion,
        u1: Expansion,
        v0: Expansion,
        v1: Expansion,
        h0: Expansion,
        h1: Expansion
    ) -> RoomTrimExactPiece {
        let base = Exact.expansion(placement.origin.y)
        return RoomTrimExactPiece(
            plan: [
                RoomWallExactPoint(x: u0, z: v0),
                RoomWallExactPoint(x: u1, z: v0),
                RoomWallExactPoint(x: u1, z: v1),
                RoomWallExactPoint(x: u0, z: v1)
            ],
            bottom: Exact.sum(base, h0),
            top: Exact.sum(base, h1)
        )
    }

    /// The exact solid of a void's cut in a wall's frame, with heights above the base of that wall.
    static func piece(from cut: RoomWallVolumeCut, in placement: RoomWallPlacement) -> RoomTrimExactPiece {
        let base = Exact.expansion(placement.origin.y)
        return RoomTrimExactPiece(plan: cut.plan, bottom: Exact.sum(base, cut.h0), top: Exact.sum(base, cut.h1))
    }

    /// The same piece expressed in another wall's frame. Heights are absolute, so only the plan changes. Each corner is the
    /// exact image of the source frame's point in the target frame, with the source denominator carried through.
    static func transform(
        _ piece: RoomTrimExactPiece,
        from source: RoomWallPlacement,
        to target: RoomWallPlacement
    ) -> RoomTrimExactPiece {
        func e(_ value: Double) -> Expansion {
            Exact.expansion(value)
        }
        let ax = e(target.along.x)
        let az = e(target.along.z)
        let lx = e(target.left.x)
        let lz = e(target.left.z)
        let determinant = Exact.difference(Exact.product(ax, lz), Exact.product(lx, az))
        let plan = piece.plan.map { point -> RoomWallExactPoint in
            // The world position scaled by the point's denominator w: origin + along * u + left * v, with u = x / w and v = z / w.
            let scaledX = Exact.sum(
                Exact.sum(Exact.product(point.w, e(source.origin.x)), Exact.product(point.x, e(source.along.x))),
                Exact.product(point.z, e(source.left.x))
            )
            let scaledZ = Exact.sum(
                Exact.sum(Exact.product(point.w, e(source.origin.z)), Exact.product(point.x, e(source.along.z))),
                Exact.product(point.z, e(source.left.z))
            )
            let dx = Exact.difference(scaledX, Exact.product(point.w, e(target.origin.x)))
            let dz = Exact.difference(scaledZ, Exact.product(point.w, e(target.origin.z)))
            return RoomWallExactPoint(
                x: Exact.difference(Exact.product(dx, lz), Exact.product(lx, dz)),
                z: Exact.difference(Exact.product(ax, dz), Exact.product(az, dx)),
                w: Exact.product(point.w, determinant)
            )
        }
        return RoomTrimExactPiece(plan: plan, bottom: piece.bottom, top: piece.top)
    }

    /// The parts of each piece outside the obstacle, with each piece keeping the heights the obstacle does not reach.
    static func subtract(_ pieces: [RoomTrimExactPiece], by obstacle: RoomTrimExactPiece) -> [RoomTrimExactPiece] {
        pieces.flatMap { subtract($0, by: obstacle) }
    }

    /// The parts of one piece outside the obstacle. The result is convex pieces with disjoint interiors. A piece that shares
    /// no positive volume with the obstacle comes back unchanged, so a touching obstacle cuts nothing.
    static func subtract(_ piece: RoomTrimExactPiece, by obstacle: RoomTrimExactPiece) -> [RoomTrimExactPiece] {
        guard piece.plan.count >= 3, RoomWallExactSign.hasPositiveArea(piece.plan) else {
            return []
        }
        guard obstacle.plan.count >= 3,
              RoomWallExactSign.hasPositiveArea(obstacle.plan),
              RoomWallExactSign.compare(lower(piece.top, obstacle.top), upper(piece.bottom, obstacle.bottom)) > 0
        else {
            return [piece]
        }
        var arrangement = RoomWallArrangement()
        guard let base = arrangement.cell(piece.plan), let clipper = arrangement.cell(obstacle.plan) else {
            return [piece]
        }
        // Each clip edge leaves its outside part, and the part inside every edge is the overlap. The outside parts are disjoint.
        var rest: Cell? = base
        var outside: [Cell] = []
        for edge in clipper.edges {
            guard let current = rest else {
                return [piece]
            }
            let parts = arrangement.partition(current, by: edge)
            if let beyond = parts.right {
                outside.append(beyond)
            }
            rest = parts.left
        }
        guard let overlap = rest else {
            return [piece]
        }
        var pieces = outside.map { RoomTrimExactPiece(plan: corners(of: $0, in: arrangement), bottom: piece.bottom, top: piece.top) }
        let overlapPlan = corners(of: overlap, in: arrangement)
        // The overlap survives only below and above the obstacle's heights.
        if RoomWallExactSign.compare(obstacle.bottom, piece.bottom) > 0 {
            pieces.append(RoomTrimExactPiece(plan: overlapPlan, bottom: piece.bottom, top: obstacle.bottom))
        }
        if RoomWallExactSign.compare(piece.top, obstacle.top) > 0 {
            pieces.append(RoomTrimExactPiece(plan: overlapPlan, bottom: obstacle.top, top: piece.top))
        }
        return pieces
    }

    /// The part of a piece inside a convex plan. A piece wholly inside comes back unchanged, and a piece wholly outside leaves nothing.
    static func intersect(_ piece: RoomTrimExactPiece, with convex: [RoomWallExactPoint]) -> [RoomTrimExactPiece] {
        guard piece.plan.count >= 3, RoomWallExactSign.hasPositiveArea(piece.plan),
              convex.count >= 3, RoomWallExactSign.hasPositiveArea(convex)
        else {
            return []
        }
        var arrangement = RoomWallArrangement()
        guard let base = arrangement.cell(piece.plan), let clipper = arrangement.cell(convex) else {
            return []
        }
        var rest = base
        var changed = false
        for edge in clipper.edges {
            let parts = arrangement.partition(rest, by: edge)
            if parts.right != nil {
                changed = true
            }
            guard let inside = parts.left else {
                return []
            }
            rest = inside
        }
        guard changed else {
            return [piece]
        }
        return [RoomTrimExactPiece(plan: corners(of: rest, in: arrangement), bottom: piece.bottom, top: piece.top)]
    }

    private static func lower(_ lhs: Expansion, _ rhs: Expansion) -> Expansion {
        RoomWallExactSign.compare(lhs, rhs) <= 0 ? lhs : rhs
    }

    private static func upper(_ lhs: Expansion, _ rhs: Expansion) -> Expansion {
        RoomWallExactSign.compare(lhs, rhs) >= 0 ? lhs : rhs
    }

    /// The part of a convex cell on the left of the directed line from `from` to `to`, or nil when it has no positive area.
    private static func keepLeft(
        _ arrangement: inout RoomWallArrangement,
        _ cell: Cell,
        from: RoomWallExactPoint,
        to: RoomWallExactPoint
    ) -> Cell? {
        let first = arrangement.corner(from)
        let second = arrangement.corner(to)
        guard let line = arrangement.line(from: first, to: second) else {
            return nil
        }
        return arrangement.partition(cell, by: line).left
    }

    private static func cutPoint(_ cut: RoomWallEndCut, _ v: Double) -> RoomWallExactPoint {
        let u = Exact.sum(Exact.expansion(cut.offset), Exact.product(Exact.expansion(cut.slope), Exact.expansion(v)))
        return RoomWallExactPoint(x: u, z: Exact.expansion(v))
    }

    /// The corners of a cell in order. A corner that lies exactly on the segment between its neighbors is dropped.
    private static func corners(of cell: Cell, in arrangement: RoomWallArrangement) -> [RoomWallExactPoint] {
        var plan = cell.vertices.map { arrangement.points[$0] }
        var index = 0
        while plan.count > 3, index < plan.count {
            let count = plan.count
            let previous = plan[(index + count - 1) % count]
            let next = plan[(index + 1) % count]
            if RoomWallExactSign.orientation(previous, plan[index], next) == 0 {
                plan.remove(at: index)
                index = 0
            } else {
                index += 1
            }
        }
        return plan
    }
}
