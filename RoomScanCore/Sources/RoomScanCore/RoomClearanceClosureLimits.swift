import Foundation

/// Closure-limit crosscuts on a leg's supporting line.
///
/// An ordinary crosscut has endpoints strictly on opposite sides of a leg, so a segment that lies on the leg's
/// supporting line is never ordinary. Public-route width is an infimum, though, and the infimum can be such a
/// segment when valid crosscuts with endpoints strictly on opposite sides approach it arbitrarily closely.
/// This file only proposes those limit segments. `RoomClearanceCrosscut.minimum` measures them with the same
/// resolved-axis, uncertainty, sorting, tie, and owner pipeline as ordinary candidates.
///
/// Two sources propose limits, and both use the same approach test:
/// - For each leg, the boundary hits on its supporting line are sorted and deduplicated, and both endpoints of each
///   collinear polygon edge are added. Only consecutive hits form candidates, so nonconsecutive and disjoint pairs
///   are never proposed.
/// - A free boundary connector that ordinary crossing rejects is offered unchanged. Its endpoints stay where they are,
///   and they are never projected onto a leg or another boundary. The connector is a limit only when it has positive
///   projected overlap with the leg and passes the approach test.
///
/// A candidate is accepted when:
/// - its length is positive and its interval overlaps the leg's extent in a closed interval of positive length;
/// - its open interior is free and inside the room, under the ordinary free-crosscut rules;
/// - each endpoint is approached from both sides. Boundary witnesses leave each endpoint along each boundary
///   direction through it: linear witnesses stay on their edge and circular witnesses stay on their circle. Some
///   pair of witnesses on strictly opposite sides must form a free crosscut that crosses the leg inside its extent.
///   The offsets are solved from the crossing relation within `witnessOffsetMeters`, and no ratio between them is capped.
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

    /// The first leg that a free connector approaches as a closure limit, or nil.
    ///
    /// The connector must not be an ordinary crosscut of that leg, and the caller has already checked that it is
    /// free. This function only asks whether its own endpoints are approached from opposite sides of the leg, with
    /// positive projected overlap. The endpoints are used as given, so an endpoint that lies within the tolerance band
    /// of the leg's line still qualifies when the approach is real.
    static func approachLeg(
        _ first: Point,
        _ second: Point,
        legs: [RoomClearanceCrosscut.Leg],
        shapes: [RoomClearanceShape],
        isInRoom: (Point) -> Bool
    ) -> Int? {
        for (index, leg) in legs.enumerated() {
            let alongFirst = Geometry.dot(Geometry.subtract(first, leg.origin), leg.direction)
            let alongSecond = Geometry.dot(Geometry.subtract(second, leg.origin), leg.direction)
            if isApproachable(
                first,
                second,
                alongFirst: alongFirst,
                alongSecond: alongSecond,
                leg: leg,
                shapes: shapes,
                isInRoom: isInRoom
            ) {
                return index
            }
        }
        return nil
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
        return isApproachable(
            first.point,
            second.point,
            alongFirst: first.along,
            alongSecond: second.along,
            leg: leg,
            shapes: shapes,
            isInRoom: isInRoom
        )
    }

    // MARK: Approach

    /// A boundary direction through a limit endpoint. `point(offset)` is the boundary point that lies `offset`
    /// meters away along that edge or circle. `side(offset)` and `along(offset)` give that point's signed distance
    /// from the leg's supporting line and its station along the leg. Both are evaluated from the edge or circle
    /// itself, not from the rounded `point`, so a shallow edge keeps its sign at offsets far below the rounding of a
    /// coordinate. `slope` is the rate of `side` at offset zero, and its sign is the side the witness approaches from.
    private struct Witness {
        let point: (Double) -> Point
        let side: (Double) -> Double
        let along: (Double) -> Double
        let slope: Double
    }

    /// True when some pair of witnesses on strictly opposite sides forms a free crosscut that crosses the leg inside its
    /// extent, for chords that approach `first` and `second`.
    ///
    /// The overlap of the segment's projection with the leg is `low...high`, and its midpoint is the station the
    /// approach aims at. Let `g` be the fraction of the way from `first` to `second` at that station, and let `side`
    /// be the signed distance from the leg's line. A witness leaves `first` with slope `a` and `second` with slope
    /// `b`, where `a * b < 0`. Moving the endpoints by offsets `s` and `e` along those witnesses gives a chord that
    /// crosses the line at fraction `g` exactly when
    /// `(1 - g) * (side(first) + a * s) + g * (side(second) + b * e) = 0`.
    /// That relation is linear in `(s, e)`. One offset is set to `witnessOffsetMeters` and the other is solved, so the
    /// ratio of the offsets is whatever the relation requires. Both offsets of a solution must be positive, finite,
    /// and no larger than `witnessOffsetMeters`, which is the neighborhood in which the witness is checked. Its chord
    /// is then checked by exact opposite-side crossing inside the leg and by the ordinary free-crosscut rules, so the
    /// test never assumes that a crossing exists. The ratio is never capped, because either parametrization covers
    /// every positive ratio.
    ///
    /// For a limit on the supporting line both sides are zero, so the relation is homogeneous and any solution scales
    /// down. An endpoint off the line adds its own side to the relation, so a connector whose endpoints are on opposite
    /// sides is approached through the crossing it already has, as long as the solved chord stays within that
    /// neighborhood.
    private static func isApproachable(
        _ first: Point,
        _ second: Point,
        alongFirst: Double,
        alongSecond: Double,
        leg: RoomClearanceCrosscut.Leg,
        shapes: [RoomClearanceShape],
        isInRoom: (Point) -> Bool
    ) -> Bool {
        let low = max(min(alongFirst, alongSecond), 0)
        let high = min(max(alongFirst, alongSecond), leg.length)
        guard high - low > tolerance, alongFirst != alongSecond else {
            return false
        }
        let target = ((low + high) / 2 - alongFirst) / (alongSecond - alongFirst)
        guard target > 0, target < 1 else {
            return false
        }
        let base = (1 - target) * side(of: first, leg: leg) + target * side(of: second, leg: leg)
        let offset = witnessOffsetMeters
        let firstWitnesses = witnesses(at: first, leg: leg, shapes: shapes)
        let secondWitnesses = witnesses(at: second, leg: leg, shapes: shapes)
        for start in firstWitnesses {
            for end in secondWitnesses where start.slope * end.slope < 0 {
                // Each solution sets one offset to `offset` and solves the other from the crossing relation.
                let solutions = [
                    (
                        -(base + target * end.slope * offset) / ((1 - target) * start.slope),
                        offset
                    ),
                    (
                        offset,
                        -(base + (1 - target) * start.slope * offset) / (target * end.slope)
                    )
                ]
                for (startOffset, endOffset) in solutions {
                    guard startOffset > 0, startOffset <= offset, endOffset > 0, endOffset <= offset else {
                        continue
                    }
                    guard crossesLeg(start, startOffset, end, endOffset, leg: leg) else {
                        continue
                    }
                    let startPoint = start.point(startOffset)
                    let endPoint = end.point(endOffset)
                    guard startPoint.x.isFinite, startPoint.z.isFinite, endPoint.x.isFinite, endPoint.z.isFinite,
                          RoomClearanceCrosscut.isFreeCrosscut(startPoint, endPoint, shapes: shapes, isInRoom: isInRoom)
                    else {
                        continue
                    }
                    return true
                }
            }
        }
        return false
    }

    /// True when the witness points at the given offsets lie strictly on opposite sides of the leg's line and the
    /// crossing lies within the leg's extent. The sides and stations come from the witnesses' exact formulas, so a
    /// sign survives at offsets where rounding the points to doubles would lose it.
    private static func crossesLeg(
        _ start: Witness,
        _ startOffset: Double,
        _ end: Witness,
        _ endOffset: Double,
        leg: RoomClearanceCrosscut.Leg
    ) -> Bool {
        let startSide = start.side(startOffset)
        let endSide = end.side(endOffset)
        guard (startSide > 0 && endSide < 0) || (startSide < 0 && endSide > 0) else {
            return false
        }
        let startAlong = start.along(startOffset)
        let fraction = startSide / (startSide - endSide)
        let along = startAlong + fraction * (end.along(endOffset) - startAlong)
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
        let anchorSide = side(of: point, leg: leg)
        let anchorAlong = Geometry.dot(Geometry.subtract(point, leg.origin), leg.direction)
        func appendLinear(_ direction: Point) {
            let slope = Geometry.cross(leg.direction, direction)
            let alongRate = Geometry.dot(direction, leg.direction)
            result.append(Witness(
                point: { offset in Geometry.add(point, Geometry.scale(direction, offset)) },
                side: { offset in anchorSide + slope * offset },
                along: { offset in anchorAlong + alongRate * offset },
                slope: slope
            ))
        }
        func appendCircular(_ direction: Point, center: Point, radius: Double) {
            let radial = Geometry.scale(Geometry.subtract(point, center), 1 / radius)
            // The arc turns counterclockwise when the direction agrees with the counterclockwise tangent of the radial.
            let turn: Double = Geometry.dot(direction, Point(x: -radial.z, z: radial.x)) >= 0 ? 1 : -1
            let slope = Geometry.cross(leg.direction, direction)
            // Moving an arc length `offset` along the circle turns the radial by `half * 2`. The chord from `point` is
            // then `2 * radius * sin(half)` times the unit vector perpendicular to the mid-angle radial. Writing it this
            // way keeps the side and station changes exact, rather than differences of rounded coordinates.
            func chord(_ offset: Double) -> Point {
                let half = turn * offset / (2 * radius)
                let cosHalf = cos(half)
                let sinHalf = sin(half)
                let cosMid = radial.x * cosHalf - radial.z * sinHalf
                let sinMid = radial.z * cosHalf + radial.x * sinHalf
                let scale = 2 * radius * sinHalf
                return Point(x: -scale * sinMid, z: scale * cosMid)
            }
            result.append(Witness(
                point: { offset in Geometry.add(point, chord(offset)) },
                side: { offset in anchorSide + Geometry.cross(leg.direction, chord(offset)) },
                along: { offset in anchorAlong + Geometry.dot(chord(offset), leg.direction) },
                slope: slope
            ))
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
