import Foundation

/// Route contact with obstruction boundaries.
///
/// A route touches an obstruction when one of its legs meets the obstruction's boundary within the geometric
/// topology tolerance, `RoomArchitecturalPlanGeometry.lengthTolerance`. A waypoint on a boundary counts, because a
/// waypoint is an end of a leg. A leg that enters an obstruction is penetration, which
/// `RoomClearanceCrosscut.blockingOwners` reports. A touching route has no clear width to measure, so the validator
/// reports it as not evaluated, never as green and never as a measured zero width. Three kinds of touch count:
/// - circle tangency, when the leg's closest point to the center lies on the circle;
/// - flush contact, when the leg lies on the line of a polygon edge and the two overlap or meet;
/// - vertex and edge contact, when any other leg comes within the tolerance of an edge.
/// A gap above the tolerance is positive separation. Separated routes are measured.
enum RoomClearanceRouteContact {
    typealias Point = RoomArchitecturalPlanPoint
    typealias Geometry = RoomClearanceGeometry

    private static let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance

    /// The sorted owners of every obstruction boundary that a route leg touches. Empty when every leg keeps
    /// positive separation from every boundary.
    static func touchingOwners(
        legs: [RoomClearanceCrosscut.Leg],
        shapes: [RoomClearanceShape]
    ) -> [RoomClearanceObstructionID] {
        var owners = Set<RoomClearanceObstructionID>()
        for leg in legs {
            let end = Geometry.add(leg.origin, Geometry.scale(leg.direction, leg.length))
            for shape in shapes {
                switch shape {
                case let .polygon(corners, edgeOwners, _):
                    for (index, edge) in Geometry.edges(of: corners).enumerated() where Geometry.distance(edge.0, edge.1) > tolerance {
                        if touchesEdge(leg, end: end, start: edge.0, finish: edge.1) {
                            owners.insert(edgeOwners[index])
                        }
                    }
                case let .circle(center, radius, owner):
                    if touchesCircle(leg, end: end, center: center, radius: radius) {
                        owners.insert(owner)
                    }
                }
            }
        }
        return owners.sorted()
    }

    /// Circle tangency. The leg's closest point to the center lies on the circle within the tolerance. A leg that
    /// enters the disk is penetration, and a leg that stays outside by more than the tolerance is separated.
    private static func touchesCircle(
        _ leg: RoomClearanceCrosscut.Leg,
        end: Point,
        center: Point,
        radius: Double
    ) -> Bool {
        let closest = Geometry.closestPointOnSegment(center, leg.origin, end)
        return abs(Geometry.distance(center, closest) - radius) <= tolerance
    }

    /// Flush or vertex/edge contact with one polygon edge.
    ///
    /// When both edge endpoints lie on the leg's line within the tolerance, the edge is flush with the leg. Flush
    /// contact needs the two to overlap or meet along the line. Any other leg touches the edge when the two
    /// segments come within the tolerance. That covers a vertex, an edge interior, and a leg end on the edge.
    private static func touchesEdge(
        _ leg: RoomClearanceCrosscut.Leg,
        end: Point,
        start: Point,
        finish: Point
    ) -> Bool {
        let direction = leg.direction
        let startOffset = Geometry.cross(direction, Geometry.subtract(start, leg.origin))
        let finishOffset = Geometry.cross(direction, Geometry.subtract(finish, leg.origin))
        if abs(startOffset) <= tolerance, abs(finishOffset) <= tolerance {
            let startAlong = Geometry.dot(Geometry.subtract(start, leg.origin), direction)
            let finishAlong = Geometry.dot(Geometry.subtract(finish, leg.origin), direction)
            return max(startAlong, finishAlong) >= -tolerance && min(startAlong, finishAlong) <= leg.length + tolerance
        }
        return segmentDistance(leg.origin, end, start, finish) <= tolerance
    }

    /// The distance between two closed segments. It is zero when they cross, and otherwise the smallest distance
    /// from an endpoint of one segment to the other.
    static func segmentDistance(_ a: Point, _ b: Point, _ c: Point, _ d: Point) -> Double {
        let ab = Geometry.subtract(b, a)
        let cd = Geometry.subtract(d, c)
        let cSide = Geometry.cross(ab, Geometry.subtract(c, a))
        let dSide = Geometry.cross(ab, Geometry.subtract(d, a))
        let aSide = Geometry.cross(cd, Geometry.subtract(a, c))
        let bSide = Geometry.cross(cd, Geometry.subtract(b, c))
        if cSide * dSide < 0, aSide * bSide < 0 {
            return 0
        }
        return min(
            Geometry.distance(a, Geometry.closestPointOnSegment(a, c, d)),
            Geometry.distance(b, Geometry.closestPointOnSegment(b, c, d)),
            Geometry.distance(c, Geometry.closestPointOnSegment(c, a, b)),
            Geometry.distance(d, Geometry.closestPointOnSegment(d, a, b))
        )
    }
}
