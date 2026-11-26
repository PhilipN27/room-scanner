import Foundation

/// A convex plan piece of wall trim between two absolute heights, in world plan (x, z) meters. Meshes are built from
/// these rounded doubles. The decisions that cut trim are made on exact pieces (`RoomTrimExactPiece`) before rounding.
struct RoomTrimPrism: Equatable {
    let plan: [SIMD2<Double>]
    let bottom: Double
    let top: Double
}

/// Closed trim solids for exact trim pieces.
enum RoomTrimGeometry {
    /// The world prism of an exact piece cut in a wall's frame. Each corner is rounded once from its exact coordinates.
    /// Corners that round within the scene's plan tolerance of their predecessor are merged, because the scene validator
    /// reads them as one vertex. A sliver narrower than that tolerance therefore has no closed solid.
    static func prism(_ piece: RoomTrimExactPiece, in placement: RoomWallPlacement) -> RoomTrimPrism {
        let rounded = piece.plan.map { corner in
            worldPlan(
                placement,
                u: RoomWallExactSign.roundedQuotient(corner.x, corner.w),
                v: RoomWallExactSign.roundedQuotient(corner.z, corner.w)
            )
        }
        return RoomTrimPrism(
            plan: withoutNearRepeats(rounded),
            bottom: RoomClearanceExactArithmetic.rounded(piece.bottom),
            top: RoomClearanceExactArithmetic.rounded(piece.top)
        )
    }

    /// True when the prism is a closed solid the scene validator accepts: at least three corners, positive height, and a
    /// plan area above the plan area tolerance.
    static func isMeshable(_ prism: RoomTrimPrism) -> Bool {
        let plan = prism.plan.map { RoomArchitecturalPlanPoint(x: $0.x, z: $0.y) }
        return plan.count >= 3
            && prism.top > prism.bottom
            && abs(RoomArchitecturalPlanGeometry.doubledSignedArea(plan)) > RoomArchitecturalPlanGeometry.areaTolerance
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

    /// Drops each corner within the plan tolerance of the corner before it, around the closed ring.
    private static func withoutNearRepeats(_ ring: [SIMD2<Double>]) -> [SIMD2<Double>] {
        var kept: [SIMD2<Double>] = []
        for point in ring where !(kept.last.map { sameCorner($0, point) } ?? false) {
            kept.append(point)
        }
        while kept.count > 1, let first = kept.first, let last = kept.last, sameCorner(first, last) {
            kept.removeLast()
        }
        return kept
    }

    private static func sameCorner(_ lhs: SIMD2<Double>, _ rhs: SIMD2<Double>) -> Bool {
        RoomArchitecturalPlanGeometry.samePoint(
            RoomArchitecturalPlanPoint(x: lhs.x, z: lhs.y),
            RoomArchitecturalPlanPoint(x: rhs.x, z: rhs.y)
        )
    }

    private static func worldPlan(_ placement: RoomWallPlacement, u: Double, v: Double) -> SIMD2<Double> {
        let point = placement.point(u: u, v: v, h: 0)
        return SIMD2<Double>(point.x, point.z)
    }
}
