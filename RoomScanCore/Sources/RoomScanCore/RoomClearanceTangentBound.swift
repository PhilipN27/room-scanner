import Foundation

/// The global lower-bound proof for uncertain circle chords (m1-route-exact-equal-global-lower-bound-fix).
///
/// A certified face is a chord whose endpoints share one coordinate exactly, whose length enclosure is a point, and
/// whose endpoints are not circle roots. Its heights along `axis` are the stored doubles `lower < upper`, and its
/// certified length does not exceed their exact gap `upper - lower`.
///
/// An uncertain candidate joins a circle root to a point whose exact height along the face axis is `lower`. That point is
/// either a stored vertex, whose stored coordinate is exact, or a point on a polygon edge that is constant along the face
/// axis. The candidate is no shorter than the face when the circle's exact lowest point along that axis is at or above
/// `upper`. The proof is:
///
/// - The root's exact point lies on the circle, so its height is at least the circle's lowest point, `center - radius`.
/// - The other point's exact height is `lower`, from its stored coordinate or its edge's constant height.
/// - Euclidean length is at least the height gap, so the candidate is at least `upper - lower`, which is at least the
///   face's certified length.
///
/// The comparison `center - radius >= upper` is exact. It evaluates on the stored doubles by expansion arithmetic, so it
/// never rounds. A circle that protrudes below `upper` by any exact amount never qualifies. Round four is that case.
///
/// The proof only removes a candidate from global selection. It never narrows a candidate's coordinate hull, endpoints,
/// or order, and it never alters the candidate that remains. Only a chord with a circle-root endpoint can be excluded, and
/// a face has none, so every face stays selected and the minimum over the remaining candidates is at most each face.
enum RoomClearanceTangentBound {
    /// A certified face: a chord along `axis` between the stored heights `lower < upper`, with certified length `length`.
    struct Face: Equatable {
        let axis: PlanAxis
        let lower: Double
        let upper: Double
        let length: Double
    }

    /// The certified face of a chord, or nil. The chord must share one coordinate exactly, its length enclosure must be
    /// a point, and neither endpoint may be a circle root. The certified length must not exceed the exact gap between
    /// the stored heights, which is the exact length of the chord itself.
    static func face(
        first: RoomArchitecturalPlanPoint,
        second: RoomArchitecturalPlanPoint,
        firstProvenance: RoomClearanceEndpointProvenance,
        secondProvenance: RoomClearanceEndpointProvenance,
        lengths: (lower: Double, upper: Double)
    ) -> Face? {
        guard lengths.lower == lengths.upper,
              !isCircleRoot(firstProvenance),
              !isCircleRoot(secondProvenance)
        else {
            return nil
        }
        let fixed: PlanAxis = first.x == second.x ? .x : .z
        guard coordinate(first, along: fixed) == coordinate(second, along: fixed) else {
            return nil
        }
        let axis = fixed.other
        let lower = min(coordinate(first, along: axis), coordinate(second, along: axis))
        let upper = max(coordinate(first, along: axis), coordinate(second, along: axis))
        guard lower < upper else {
            return nil
        }
        let gap = RoomClearanceExactArithmetic.difference(
            RoomClearanceExactArithmetic.expansion(upper),
            RoomClearanceExactArithmetic.expansion(lower)
        )
        let shortfall = RoomClearanceExactArithmetic.difference(gap, RoomClearanceExactArithmetic.expansion(lengths.lower))
        guard RoomClearanceExactArithmetic.sign(shortfall) >= 0 else {
            return nil
        }
        return Face(axis: axis, lower: lower, upper: upper, length: lengths.lower)
    }

    /// True when every exact point that `connector` represents is at least `face.length` long. The connector needs one
    /// circle-root endpoint whose circle lies at or above `face.upper`, and one endpoint whose exact height along the face
    /// axis is `face.lower`. The endpoints may appear in either order.
    static func isNoShorter(_ connector: RoomClearanceCrosscut.Connector, than face: Face) -> Bool {
        guard face.lower < face.upper else {
            return false
        }
        return isTangentCrosscut(
            circle: connector.first,
            circleProvenance: connector.firstProvenance,
            other: connector.second,
            otherProvenance: connector.secondProvenance,
            face: face
        ) || isTangentCrosscut(
            circle: connector.second,
            circleProvenance: connector.secondProvenance,
            other: connector.first,
            otherProvenance: connector.firstProvenance,
            face: face
        )
    }

    /// The circle root at `circle` joins a point at exact height `face.lower`. The root's height is at least the circle's
    /// lowest point, so the chord spans at least `face.upper - face.lower` along the face axis.
    private static func isTangentCrosscut(
        circle: RoomArchitecturalPlanPoint,
        circleProvenance: RoomClearanceEndpointProvenance,
        other: RoomArchitecturalPlanPoint,
        otherProvenance: RoomClearanceEndpointProvenance,
        face: Face
    ) -> Bool {
        guard case let .circleRoot(center, radius) = circleProvenance,
              radius > 0,
              exactHeight(of: other, otherProvenance, along: face.axis) == face.lower
        else {
            return false
        }
        let lowest = RoomClearanceExactArithmetic.difference(
            RoomClearanceExactArithmetic.expansion(coordinate(center, along: face.axis)),
            RoomClearanceExactArithmetic.expansion(radius)
        )
        let margin = RoomClearanceExactArithmetic.difference(
            lowest,
            RoomClearanceExactArithmetic.expansion(face.upper)
        )
        return RoomClearanceExactArithmetic.sign(margin) >= 0
    }

    /// The exact height of an endpoint along `axis`, or nil when it is not known. A stored vertex has its stored
    /// coordinate exactly. A planar edge point has its edge's constant height along the same axis. An exact crossing has
    /// its height when that exact coordinate is a double, as a crossing of a constant edge or line is.
    private static func exactHeight(
        of point: RoomArchitecturalPlanPoint,
        _ provenance: RoomClearanceEndpointProvenance,
        along axis: PlanAxis
    ) -> Double? {
        switch provenance {
        case .storedVertex:
            return coordinate(point, along: axis)
        case let .planarEdge(edgeAxis, height):
            return edgeAxis == axis ? height : nil
        case let .exact(rational):
            return rational.exactCoordinate(along: axis)
        case .circleRoot, .computed:
            return nil
        }
    }

    private static func isCircleRoot(_ provenance: RoomClearanceEndpointProvenance) -> Bool {
        if case .circleRoot = provenance {
            return true
        }
        return false
    }

    private static func coordinate(_ point: RoomArchitecturalPlanPoint, along axis: PlanAxis) -> Double {
        axis == .x ? point.x : point.z
    }
}
