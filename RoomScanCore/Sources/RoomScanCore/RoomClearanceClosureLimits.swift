import Foundation

/// Closure-limit crosscuts on a leg's supporting line.
///
/// An ordinary crosscut has endpoints strictly on opposite sides of a leg, so a segment that lies on the leg's
/// supporting line is never ordinary. Public-route width is an infimum, though, and the infimum can be such a
/// segment when valid crosscuts with endpoints strictly on opposite sides approach it arbitrarily closely.
/// This file only proposes those limit segments. `RoomClearanceCrosscut.minimum` measures them with the same
/// resolved-axis, uncertainty, sorting, tie, and owner pipeline as ordinary candidates.
///
/// For each leg, the boundary hits on its supporting line are sorted and deduplicated, and both endpoints of each
/// collinear polygon edge are added. Only consecutive hits form candidates, so nonconsecutive and disjoint pairs are
/// never proposed. A candidate is accepted when:
/// - its length is positive and its interval overlaps the leg's extent in a closed interval of positive length;
/// - its open interior is free and inside the room, under the ordinary free-crosscut rules;
/// - each endpoint is approached from both sides. Boundary witnesses leave each endpoint along each boundary
///   direction through it. Some pair of witnesses on strictly opposite sides must form a free crosscut that crosses
///   the leg inside its extent.
enum RoomClearanceClosureLimits {
    typealias Point = RoomArchitecturalPlanPoint
    typealias Geometry = RoomClearanceGeometry

    /// A proposed limit segment and the index of the leg whose supporting line contains it.
    struct Candidate: Equatable {
        let first: Point
        let second: Point
        let leg: Int
    }

    /// The largest distance from a limit endpoint at which witness chords start. It is far above the geometric
    /// topology tolerance and far below the features of a plausible room, so a witness that is free at this offset is
    /// free in the arbitrarily small neighborhood the limit needs.
    static let witnessOffsetMeters = 1e-7

    private static let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance
    /// Witness pairs whose offsets differ by more than this ratio are not used. Their chord would then be far from one
    /// endpoint compared with the other, so it would not approach the limit at a common scale.
    private static let maximumOffsetRatio = 1e3
    /// A witness whose side of the leg's line changes slower than this is collinear with the line, not a side.
    private static let slopeFloor = 1e-12

    /// Limit segments for every leg, in leg order and then station order.
    static func candidates(
        legs: [RoomClearanceCrosscut.Leg],
        shapes: [RoomClearanceShape],
        isInRoom: (Point) -> Bool
    ) -> [Candidate] {
        var result: [Candidate] = []
        for (index, leg) in legs.enumerated() {
            let hits = supportingHits(of: leg, shapes: shapes)
            for (first, second) in zip(hits, hits.dropFirst()) {
                guard isLimit(first, second, leg: leg, shapes: shapes, isInRoom: isInRoom) else {
                    continue
                }
                result.append(Candidate(first: first.point, second: second.point, leg: index))
            }
        }
        return result
    }

    private struct Hit {
        /// The station of the point along the leg's direction, measured from the leg's origin.
        let along: Double
        let point: Point
    }

    /// The boundary points on the leg's supporting line, sorted by station with duplicates removed. A line that runs
    /// along a polygon edge does not hit it, so both endpoints of each collinear edge are added explicitly.
    private static func supportingHits(of leg: RoomClearanceCrosscut.Leg, shapes: [RoomClearanceShape]) -> [Hit] {
        var points = RoomClearanceCrosscut.lineHits(origin: leg.origin, direction: leg.direction, shapes: shapes).map(\.point)
        for shape in shapes {
            guard case let .polygon(corners, _, _) = shape else {
                continue
            }
            for (start, end) in Geometry.edges(of: corners) where Geometry.distance(start, end) > tolerance {
                if isOnSupportingLine(start, leg), isOnSupportingLine(end, leg) {
                    points += [start, end]
                }
            }
        }
        let hits = points
            .map { Hit(along: Geometry.dot(Geometry.subtract($0, leg.origin), leg.direction), point: $0) }
            .sorted { $0.along < $1.along }
        var unique: [Hit] = []
        for hit in hits {
            if let last = unique.last, Geometry.distance(last.point, hit.point) <= tolerance {
                continue
            }
            unique.append(hit)
        }
        return unique
    }

    private static func isOnSupportingLine(_ point: Point, _ leg: RoomClearanceCrosscut.Leg) -> Bool {
        abs(Geometry.cross(leg.direction, Geometry.subtract(point, leg.origin))) <= tolerance
    }

    private static func isLimit(
        _ first: Hit,
        _ second: Hit,
        leg: RoomClearanceCrosscut.Leg,
        shapes: [RoomClearanceShape],
        isInRoom: (Point) -> Bool
    ) -> Bool {
        guard second.along - first.along > tolerance,
              second.along >= -tolerance,
              first.along <= leg.length + tolerance,
              RoomClearanceCrosscut.isFreeCrosscut(first.point, second.point, shapes: shapes, isInRoom: isInRoom)
        else {
            return false
        }
        return isApproachable(first, second, leg: leg, shapes: shapes, isInRoom: isInRoom)
    }

    // MARK: Approach

    /// A boundary direction through a limit endpoint. `point(offset)` is the boundary point that lies `offset`
    /// meters away along that direction. `slope` is how fast that point moves off the leg's supporting line per
    /// meter of offset, so its sign is the side it approaches from.
    private struct Witness {
        let point: (Double) -> Point
        let slope: Double
    }

    /// True when some pair of witnesses on opposite sides forms a free crosscut that crosses the leg inside its extent.
    ///
    /// The overlap of the limit with the leg is `low...high`. A chord whose endpoints recede from the limit by
    /// offsets `s` and `e` crosses the supporting line at a fraction `s * a / (s * a - e * b)` of the way along,
    /// where `a` and `b` are the endpoints' slopes. The offset ratio alone sets that fraction, so each pair is
    /// solved for the ratio that crosses at the middle of the overlap. Its chord is then checked by the ordinary
    /// free-crosscut rules, so the test never assumes that a crossing exists.
    private static func isApproachable(
        _ first: Hit,
        _ second: Hit,
        leg: RoomClearanceCrosscut.Leg,
        shapes: [RoomClearanceShape],
        isInRoom: (Point) -> Bool
    ) -> Bool {
        let low = max(first.along, 0)
        let high = min(second.along, leg.length)
        guard high - low > tolerance else {
            return false
        }
        let target = ((low + high) / 2 - first.along) / (second.along - first.along)
        let firstWitnesses = witnesses(at: first.point, leg: leg, shapes: shapes)
        let secondWitnesses = witnesses(at: second.point, leg: leg, shapes: shapes)
        for start in firstWitnesses {
            for end in secondWitnesses where start.slope * end.slope < 0 {
                let ratio = -target * end.slope / (start.slope * (1 - target))
                guard ratio.isFinite, ratio > 0, ratio <= maximumOffsetRatio, 1 / ratio <= maximumOffsetRatio else {
                    continue
                }
                let startOffset = ratio <= 1 ? witnessOffsetMeters * ratio : witnessOffsetMeters
                let endOffset = ratio <= 1 ? witnessOffsetMeters : witnessOffsetMeters / ratio
                let startPoint = start.point(startOffset)
                let endPoint = end.point(endOffset)
                guard crossesLeg(startPoint, endPoint, leg: leg),
                      RoomClearanceCrosscut.isFreeCrosscut(startPoint, endPoint, shapes: shapes, isInRoom: isInRoom)
                else {
                    continue
                }
                return true
            }
        }
        return false
    }

    /// True when the chord's endpoints lie strictly on opposite sides of the leg's line and the crossing lies within
    /// the leg's extent.
    private static func crossesLeg(_ start: Point, _ end: Point, leg: RoomClearanceCrosscut.Leg) -> Bool {
        let startSide = side(of: start, leg: leg)
        let endSide = side(of: end, leg: leg)
        guard startSide * endSide < 0 else {
            return false
        }
        let fraction = startSide / (startSide - endSide)
        let crossing = Geometry.add(start, Geometry.scale(Geometry.subtract(end, start), fraction))
        let along = Geometry.dot(Geometry.subtract(crossing, leg.origin), leg.direction)
        return along >= -tolerance && along <= leg.length + tolerance
    }

    private static func side(of point: Point, leg: RoomClearanceCrosscut.Leg) -> Double {
        Geometry.cross(leg.direction, Geometry.subtract(point, leg.origin))
    }

    /// The boundary directions through `point`. A polygon edge that ends at the point contributes the direction into
    /// the edge. An edge that passes through the point contributes both directions. A circle through the point
    /// contributes both tangent directions, and its witnesses are projected back onto the circle.
    private static func witnesses(at point: Point, leg: RoomClearanceCrosscut.Leg, shapes: [RoomClearanceShape]) -> [Witness] {
        var result: [Witness] = []
        func appendLinear(_ direction: Point) {
            let slope = Geometry.cross(leg.direction, direction)
            guard abs(slope) > slopeFloor else {
                return
            }
            result.append(Witness(point: { offset in Geometry.add(point, Geometry.scale(direction, offset)) }, slope: slope))
        }
        func appendCircular(_ direction: Point, center: Point, radius: Double) {
            let slope = Geometry.cross(leg.direction, direction)
            guard abs(slope) > slopeFloor else {
                return
            }
            result.append(Witness(point: { offset in
                let moved = Geometry.subtract(Geometry.add(point, Geometry.scale(direction, offset)), center)
                return Geometry.add(center, Geometry.scale(moved, radius / Geometry.length(moved)))
            }, slope: slope))
        }
        for shape in shapes {
            switch shape {
            case let .polygon(corners, _, _):
                for (start, end) in Geometry.edges(of: corners) {
                    let span = Geometry.subtract(end, start)
                    let length = Geometry.length(span)
                    guard length > tolerance,
                          Geometry.distance(point, Geometry.closestPointOnSegment(point, start, end)) <= tolerance
                    else {
                        continue
                    }
                    let direction = Geometry.scale(span, 1 / length)
                    if Geometry.distance(point, start) <= tolerance {
                        appendLinear(direction)
                    } else if Geometry.distance(point, end) <= tolerance {
                        appendLinear(Geometry.scale(direction, -1))
                    } else {
                        appendLinear(direction)
                        appendLinear(Geometry.scale(direction, -1))
                    }
                }
            case let .circle(center, radius, _):
                guard radius > 0, abs(Geometry.distance(point, center) - radius) <= tolerance else {
                    continue
                }
                let radial = Geometry.subtract(point, center)
                let tangent = Point(x: -radial.z / radius, z: radial.x / radius)
                appendCircular(tangent, center: center, radius: radius)
                appendCircular(Geometry.scale(tangent, -1), center: center, radius: radius)
            }
        }
        return result
    }
}
