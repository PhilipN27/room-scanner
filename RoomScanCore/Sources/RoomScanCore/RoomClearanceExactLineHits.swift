import Foundation

/// Exact boundary hits of one line with one polygon edge, shared by the supporting-line, anchored, and flat-family
/// witnesses (m1-route-stored-endpoint-classification-fix).
///
/// The side of each stored endpoint is the exact sign of `exactDirection` over the stored doubles, so no rounding band
/// decides it. An endpoint within a few ulps of the line that is not exactly on it keeps its nonzero sign. The rule is:
/// - an edge whose endpoints are strictly on one side of the line contributes nothing, however close it passes;
/// - an endpoint exactly on the line contributes its stored coordinates bit for bit, with `.storedVertex` provenance;
/// - an edge with strictly opposite endpoints contributes its exact rational crossing, with `.exact` provenance.
///
/// Classification and construction use the same `exactDirection`, so the crossing lies on the line whose sides decided
/// it. The rounded `direction` only orders hits and reports parameters. A computed fallback with `.computed` provenance
/// exists for a caller that cannot build the exact crossing, and it keeps its rounding bound.
enum RoomClearanceExactLineHits {
    typealias Point = RoomArchitecturalPlanPoint
    typealias Geometry = RoomClearanceGeometry
    typealias Exact = RoomClearanceExactArithmetic
    typealias ExactDirection = RoomClearanceCrosscut.ExactDirection

    /// Polygon edges no longer than this are skipped, as in `RoomClearanceCrosscut`.
    private static let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance

    /// A boundary hit of a line, sorted by its parameter along the rounded direction.
    struct Hit {
        let parameter: Double
        let endpoint: RoomClearanceEndpoint
    }

    /// The exact direction of a stored double direction, so the line it describes is the one its doubles describe.
    static func exactDirection(of direction: Point) -> ExactDirection {
        (x: Exact.expansion(direction.x), z: Exact.expansion(direction.z))
    }

    /// The parameter `t` of `point` on the line `origin + t * direction`, for a unit or unnormalised direction.
    static func parameter(of point: Point, origin: Point, direction: Point) -> Double {
        Geometry.dot(Geometry.subtract(point, origin), direction) / Geometry.dot(direction, direction)
    }

    /// The endpoints where the edge `start`-`end` meets the line through `origin`, with their provenance. Every end is
    /// classified by the exact sign of `exactDirection`, and a crossing is constructed on the same `exactDirection`, so a
    /// classification and its crossing always describe one line. `direction` is the rounded direction of that line. It
    /// is not used for any side decision. See the type comment.
    static func edgeEndpoints(
        start: Point,
        end: Point,
        origin: Point,
        direction: Point,
        exactDirection: ExactDirection
    ) -> [RoomClearanceEndpoint] {
        let startSide = Exact.sign(RoomClearanceRationalPoint.side(of: start, origin: origin, direction: exactDirection))
        let endSide = Exact.sign(RoomClearanceRationalPoint.side(of: end, origin: origin, direction: exactDirection))
        if startSide * endSide > 0 {
            return []
        }
        if startSide == 0, endSide == 0 {
            return [.stored(start), .stored(end)]
        }
        if startSide == 0 {
            return [.stored(start)]
        }
        if endSide == 0 {
            return [.stored(end)]
        }
        if let crossing = RoomClearanceRationalPoint.lineEdgeCrossing(
            origin: origin,
            direction: exactDirection,
            start: start,
            end: end
        ) {
            return [RoomClearanceEndpoint(point: crossing.rounded, provenance: .exact(crossing))]
        }
        // Unreachable for strictly opposite exact sides on one direction. If a caller ever reaches it, the rounded
        // sides of the same exact direction keep their opposite signs, so their ratio still places the crossing inside
        // the edge. The result keeps `.computed` provenance and its rounding bound.
        let startValue = Exact.rounded(RoomClearanceRationalPoint.side(of: start, origin: origin, direction: exactDirection))
        let endValue = Exact.rounded(RoomClearanceRationalPoint.side(of: end, origin: origin, direction: exactDirection))
        let fraction = startValue / (startValue - endValue)
        return [.computed(Geometry.add(start, Geometry.scale(Geometry.subtract(end, start), fraction)))]
    }

    /// Every polygon-edge hit of the line through `origin`, sorted by parameter. Each edge no longer than the topology
    /// tolerance is skipped. `exactDirection` describes the line exactly, as in `edgeEndpoints`.
    static func polygonHits(
        origin: Point,
        direction: Point,
        exactDirection: ExactDirection,
        corners: [Point]
    ) -> [Hit] {
        var hits: [Hit] = []
        for (start, end) in Geometry.edges(of: corners) where Geometry.distance(start, end) > tolerance {
            for endpoint in edgeEndpoints(
                start: start,
                end: end,
                origin: origin,
                direction: direction,
                exactDirection: exactDirection
            ) {
                hits.append(Hit(
                    parameter: parameter(of: endpoint.point, origin: origin, direction: direction),
                    endpoint: endpoint
                ))
            }
        }
        return hits.sorted { $0.parameter < $1.parameter }
    }
}
