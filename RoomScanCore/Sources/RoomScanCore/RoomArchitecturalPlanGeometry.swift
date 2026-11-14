import Foundation

/// Plane geometry on the scene's X/Z floor, in canonical meters.
///
/// Tolerances only absorb binary rounding. `lengthTolerance` is one nanometer and
/// `areaTolerance` is far below any architectural measurement, so they never admit a real gap
/// or overlap.
enum RoomArchitecturalPlanGeometry {
    static let lengthTolerance = 1e-9
    static let areaTolerance = 1e-12

    typealias Point = RoomArchitecturalPlanPoint

    /// Twice the signed area of triangle `origin`, `a`, `b`. Positive when `b` lies counterclockwise of `a`.
    static func cross(_ origin: Point, _ a: Point, _ b: Point) -> Double {
        (a.x - origin.x) * (b.z - origin.z) - (a.z - origin.z) * (b.x - origin.x)
    }

    static func distance(_ a: Point, _ b: Point) -> Double {
        hypot(a.x - b.x, a.z - b.z)
    }

    static func samePoint(_ a: Point, _ b: Point) -> Bool {
        distance(a, b) <= lengthTolerance
    }

    /// Twice the signed area of a closed ring. Coordinates are measured from the first corner, so
    /// large offsets do not lose precision in the sum.
    static func doubledSignedArea(_ corners: [Point]) -> Double {
        guard let origin = corners.first else {
            return 0
        }
        var sum = 0.0
        for index in corners.indices {
            let current = corners[index]
            let next = corners[(index + 1) % corners.count]
            let ax = current.x - origin.x
            let az = current.z - origin.z
            let bx = next.x - origin.x
            let bz = next.z - origin.z
            sum += ax * bz - bx * az
        }
        return sum
    }

    /// True when the segments share at least one point, including a touch at an endpoint.
    static func segmentsTouchOrCross(_ p1: Point, _ p2: Point, _ q1: Point, _ q2: Point) -> Bool {
        let d1 = cross(q1, q2, p1)
        let d2 = cross(q1, q2, p2)
        let d3 = cross(p1, p2, q1)
        let d4 = cross(p1, p2, q2)

        if strictlyOpposite(d1, d2) && strictlyOpposite(d3, d4) {
            return true
        }
        return (abs(d1) <= areaTolerance && isWithinBounds(p1, q1, q2))
            || (abs(d2) <= areaTolerance && isWithinBounds(p2, q1, q2))
            || (abs(d3) <= areaTolerance && isWithinBounds(q1, p1, p2))
            || (abs(d4) <= areaTolerance && isWithinBounds(q2, p1, p2))
    }

    /// True when the point lies strictly inside the ring. Callers must have excluded boundary points.
    static func containsStrictly(_ point: Point, in ring: [Point]) -> Bool {
        var inside = false
        guard var previous = ring.last else {
            return false
        }
        for current in ring {
            if (current.z > point.z) != (previous.z > point.z) {
                let crossingX = (previous.x - current.x) * (point.z - current.z) / (previous.z - current.z) + current.x
                if point.x < crossingX {
                    inside.toggle()
                }
            }
            previous = current
        }
        return inside
    }

    /// True when any edge of `first` touches or crosses any edge of `second`.
    static func anyEdgesTouch(_ first: [Point], _ second: [Point]) -> Bool {
        for (a1, a2) in edges(of: first) {
            for (b1, b2) in edges(of: second) where segmentsTouchOrCross(a1, a2, b1, b2) {
                return true
            }
        }
        return false
    }

    static func edges(of ring: [Point]) -> [(Point, Point)] {
        ring.indices.map { (ring[$0], ring[($0 + 1) % ring.count]) }
    }

    private static func strictlyOpposite(_ a: Double, _ b: Double) -> Bool {
        (a > areaTolerance && b < -areaTolerance) || (a < -areaTolerance && b > areaTolerance)
    }

    private static func isWithinBounds(_ point: Point, _ a: Point, _ b: Point) -> Bool {
        point.x >= min(a.x, b.x) - lengthTolerance
            && point.x <= max(a.x, b.x) + lengthTolerance
            && point.z >= min(a.z, b.z) - lengthTolerance
            && point.z <= max(a.z, b.z) + lengthTolerance
    }
}
