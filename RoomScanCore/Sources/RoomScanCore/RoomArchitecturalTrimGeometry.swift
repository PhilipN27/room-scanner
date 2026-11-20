import Foundation

/// A convex plan piece of wall trim between two absolute heights. The plan is world (x, z) in meters.
struct RoomTrimPrism: Equatable {
    let plan: [SIMD2<Double>]
    let bottom: Double
    let top: Double
}

/// Convex plan arithmetic for wall trim. Trim is cut against every solid and declared opening it would
/// enter. A cut keeps convex pieces, and a piece that meets an obstacle only along a boundary stays whole.
enum RoomTrimGeometry {
    /// Smallest plan area kept as a piece, in square meters.
    static let areaTolerance = 1e-12
    /// Smallest height range kept as a piece, in meters.
    static let heightTolerance = 1e-12
    /// Distance under which two consecutive plan points are one point, in meters.
    private static let pointTolerance = 1e-12
    /// How far outside a clip edge a vertex may lie and still count as inside, in meters.
    private static let sideTolerance = 1e-12

    /// The plan strip between two lateral offsets of a wall, bounded by its resolved end cuts.
    static func strip(
        of placement: RoomWallPlacement,
        near: Double,
        far: Double,
        bottom: Double,
        top: Double
    ) -> RoomTrimPrism {
        RoomTrimPrism(
            plan: [
                worldPlan(placement, u: placement.startCut.u(atV: near), v: near),
                worldPlan(placement, u: placement.endCut.u(atV: near), v: near),
                worldPlan(placement, u: placement.endCut.u(atV: far), v: far),
                worldPlan(placement, u: placement.startCut.u(atV: far), v: far)
            ],
            bottom: bottom,
            top: top
        )
    }

    /// A rectangle in a wall's frame. Heights are measured above the wall's base.
    static func box(
        in placement: RoomWallPlacement,
        u0: Double,
        u1: Double,
        v0: Double,
        v1: Double,
        h0: Double,
        h1: Double
    ) -> RoomTrimPrism {
        let base = placement.origin.y
        return RoomTrimPrism(
            plan: [
                worldPlan(placement, u: u0, v: v0),
                worldPlan(placement, u: u1, v: v0),
                worldPlan(placement, u: u1, v: v1),
                worldPlan(placement, u: u0, v: v1)
            ],
            bottom: base + h0,
            top: base + h1
        )
    }

    /// An exact convex wall cut, converted to world plan and absolute heights.
    static func prism(from cut: RoomWallVolumeCut, in placement: RoomWallPlacement) -> RoomTrimPrism {
        let plan = cut.plan.map { point in
            worldPlan(
                placement,
                u: RoomWallExactSign.roundedQuotient(point.x, point.w),
                v: RoomWallExactSign.roundedQuotient(point.z, point.w)
            )
        }
        let base = placement.origin.y
        return RoomTrimPrism(
            plan: plan,
            bottom: base + RoomClearanceExactArithmetic.rounded(cut.h0),
            top: base + RoomClearanceExactArithmetic.rounded(cut.h1)
        )
    }

    /// The parts of each piece outside the obstacle. A piece keeps the heights the obstacle does not reach.
    static func subtract(_ pieces: [RoomTrimPrism], by obstacle: RoomTrimPrism) -> [RoomTrimPrism] {
        pieces.flatMap { subtract($0, by: obstacle) }
    }

    /// The parts of one piece outside the obstacle. The result is convex pieces with disjoint interiors.
    static func subtract(_ piece: RoomTrimPrism, by obstacle: RoomTrimPrism) -> [RoomTrimPrism] {
        guard min(piece.top, obstacle.top) - max(piece.bottom, obstacle.bottom) > heightTolerance else {
            return [piece]
        }
        let base = counterclockwise(piece.plan)
        let clipper = counterclockwise(obstacle.plan)
        guard area(clipper) > areaTolerance else {
            return [piece]
        }
        let edges = clipper.indices.map { (from: clipper[$0], to: clipper[($0 + 1) % clipper.count]) }
        var overlap = base
        for edge in edges {
            overlap = clip(overlap, edge.from, edge.to, keepLeft: true)
        }
        guard area(overlap) > areaTolerance else {
            return [piece]
        }
        var pieces: [RoomTrimPrism] = []
        var rest = base
        for edge in edges {
            let outside = clip(rest, edge.from, edge.to, keepLeft: false)
            if area(outside) > areaTolerance {
                pieces.append(RoomTrimPrism(plan: outside, bottom: piece.bottom, top: piece.top))
            }
            rest = clip(rest, edge.from, edge.to, keepLeft: true)
        }
        // The overlapping footprint survives only below and above the obstacle's heights.
        if obstacle.bottom - piece.bottom > heightTolerance {
            pieces.append(RoomTrimPrism(plan: overlap, bottom: piece.bottom, top: obstacle.bottom))
        }
        if piece.top - obstacle.top > heightTolerance {
            pieces.append(RoomTrimPrism(plan: overlap, bottom: obstacle.top, top: piece.top))
        }
        return pieces
    }

    /// The part of a piece inside a convex plan. A piece wholly inside comes back unchanged, and a piece
    /// wholly outside leaves nothing.
    static func intersect(_ piece: RoomTrimPrism, with convex: [SIMD2<Double>]) -> [RoomTrimPrism] {
        let base = counterclockwise(piece.plan)
        let clipper = counterclockwise(convex)
        guard area(clipper) > areaTolerance else {
            return []
        }
        let edges = clipper.indices.map { (from: clipper[$0], to: clipper[($0 + 1) % clipper.count]) }
        let inside = edges.allSatisfy { edge in
            base.allSatisfy { signedSide(edge.from, edge.to, $0) >= -sideTolerance }
        }
        if inside {
            return [piece]
        }
        var overlap = base
        for edge in edges {
            overlap = clip(overlap, edge.from, edge.to, keepLeft: true)
        }
        guard area(overlap) > areaTolerance else {
            return []
        }
        return [RoomTrimPrism(plan: overlap, bottom: piece.bottom, top: piece.top)]
    }

    /// A closed solid for one piece, with every face in the given material slot.
    static func mesh(name: String, prism: RoomTrimPrism, slot: Int) throws -> RoomNeutralMesh {
        try RoomNeutralPolygonExtrusion.extrude(
            name: name,
            footprint: RoomArchitecturalFootprint(
                polygonCorners: prism.plan.map { RoomArchitecturalPlanPoint(x: $0.x, z: $0.y) }
            ),
            bottomElevationMeters: prism.bottom,
            heightMeters: prism.top - prism.bottom,
            materialSlots: RoomNeutralPolygonMaterialSlots(top: slot, bottom: slot, wall: slot, reveal: slot)
        )
    }

    /// Distance along the wall from its start node to the centroid of a piece.
    static func along(_ prism: RoomTrimPrism, in placement: RoomWallPlacement) -> Double {
        let sum = prism.plan.reduce(SIMD2<Double>(0, 0)) { $0 + $1 }
        let centroid = sum / Double(prism.plan.count)
        return placement.local(SIMD3<Double>(centroid.x, placement.origin.y, centroid.y)).x
    }

    private static func worldPlan(_ placement: RoomWallPlacement, u: Double, v: Double) -> SIMD2<Double> {
        let point = placement.point(u: u, v: v, h: 0)
        return SIMD2<Double>(point.x, point.z)
    }

    private static func counterclockwise(_ plan: [SIMD2<Double>]) -> [SIMD2<Double>] {
        let unique = withoutRepeats(plan)
        return signedArea(unique) < 0 ? Array(unique.reversed()) : unique
    }

    private static func signedArea(_ plan: [SIMD2<Double>]) -> Double {
        guard plan.count >= 3 else {
            return 0
        }
        var sum = 0.0
        for index in plan.indices {
            let current = plan[index]
            let next = plan[(index + 1) % plan.count]
            sum += current.x * next.y - next.x * current.y
        }
        return sum / 2
    }

    private static func area(_ plan: [SIMD2<Double>]) -> Double {
        abs(signedArea(plan))
    }

    /// Positive on the left of the directed line from `from` to `to`.
    private static func signedSide(_ from: SIMD2<Double>, _ to: SIMD2<Double>, _ point: SIMD2<Double>) -> Double {
        let direction = to - from
        let offset = point - from
        return direction.x * offset.y - direction.y * offset.x
    }

    /// Sutherland-Hodgman clip of a convex plan by the line from `from` to `to`. The kept side is the left
    /// side when `keepLeft` is true, and the right side otherwise.
    private static func clip(
        _ plan: [SIMD2<Double>],
        _ from: SIMD2<Double>,
        _ to: SIMD2<Double>,
        keepLeft: Bool
    ) -> [SIMD2<Double>] {
        guard plan.count >= 3 else {
            return []
        }
        let sign: Double = keepLeft ? 1 : -1
        var result: [SIMD2<Double>] = []
        for index in plan.indices {
            let current = plan[index]
            let next = plan[(index + 1) % plan.count]
            let currentSide = sign * signedSide(from, to, current)
            let nextSide = sign * signedSide(from, to, next)
            if currentSide >= 0 {
                result.append(current)
            }
            if (currentSide >= 0) != (nextSide >= 0) {
                let parameter = currentSide / (currentSide - nextSide)
                result.append(current + (next - current) * parameter)
            }
        }
        return withoutRepeats(result)
    }

    private static func withoutRepeats(_ plan: [SIMD2<Double>]) -> [SIMD2<Double>] {
        var result: [SIMD2<Double>] = []
        for point in plan where !(result.last.map { same($0, point) } ?? false) {
            result.append(point)
        }
        while result.count > 1, let first = result.first, let last = result.last, same(first, last) {
            result.removeLast()
        }
        return result
    }

    private static func same(_ lhs: SIMD2<Double>, _ rhs: SIMD2<Double>) -> Bool {
        abs(lhs.x - rhs.x) <= pointTolerance && abs(lhs.y - rhs.y) <= pointTolerance
    }
}
