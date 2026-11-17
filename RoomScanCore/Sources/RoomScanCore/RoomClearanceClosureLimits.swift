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
/// - For each leg, the boundary hits on its supporting line are sorted and deduplicated. Each polygon edge contributes
///   by the exact signs of its stored endpoints, so an edge that lies strictly on one side of the line contributes
///   nothing, however close it passes within tolerance. Only consecutive hits form candidates, so nonconsecutive and
///   disjoint pairs are never proposed.
/// - A free boundary connector that ordinary crossing rejects is offered unchanged. Its endpoints stay where they are,
///   and they are never projected onto a leg or another boundary. The connector is a limit only when it has positive
///   projected overlap with the leg and passes the approach test. Its stored endpoints must not both lie strictly on
///   one side of the leg's line, which is decided by exact sign.
///
/// A candidate is accepted when:
/// - its length is positive and its interval overlaps the leg's extent in a closed interval of positive length;
/// - its open interior is free and inside the room, under the ordinary free-crosscut rules;
/// - each endpoint is approached from both sides. Boundary witnesses leave each endpoint along each boundary
///   direction through it: linear witnesses stay on their edge and circular witnesses stay on their circle. Some
///   pair of witnesses on strictly opposite sides must form a free crosscut that crosses the leg inside its extent.
///   The offsets are solved from the crossing relation within `witnessOffsetMeters`, and no ratio between them is capped.
///   The witness chord is decided by exact topology on its exact points, so no tolerance or rounding decides it.
enum RoomClearanceClosureLimits {
    typealias Point = RoomArchitecturalPlanPoint
    typealias Geometry = RoomClearanceGeometry

    /// A proposed limit segment and the index of the leg whose supporting line contains it. Each endpoint carries the
    /// provenance of its source: a circle root keeps its circle, and a stored polygon point keeps its exact coordinates.
    struct Candidate: Equatable {
        let first: Point
        let second: Point
        let leg: Int
        let firstProvenance: RoomClearanceEndpointProvenance
        let secondProvenance: RoomClearanceEndpointProvenance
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
                result.append(Candidate(
                    first: first.point,
                    second: second.point,
                    leg: index,
                    firstProvenance: first.provenance,
                    secondProvenance: second.provenance
                ))
            }
        }
        return result
    }

    /// The first leg that a free connector approaches as a closure limit, or nil.
    ///
    /// The connector must not be an ordinary crosscut of that leg, and the caller has already checked that it is
    /// free. A leg is skipped when the connector's two stored endpoints are strictly on one side of its line, decided
    /// by exact sign. Such a connector has no zero-offset crossing, so no sequence of valid crosscuts approaches it,
    /// and a fixed-offset witness must not establish a limit. Endpoints on the line, or strictly on opposite sides,
    /// go on to the approach test. Every station is admitted only by exact closed-leg membership, as described at
    /// `isApproachable`. A stored endpoint's rounding never admits a crossing outside the leg, however close its chord
    /// passes to a leg end, and an endpoint on the line outside the leg is never approached through a clamped station.
    ///
    /// `anchor` is a point that the connector's exact chord passes through, or nil. See `RoomClearanceCrosscut.Connector`.
    static func approachLeg(
        _ first: Point,
        _ second: Point,
        anchor: Point? = nil,
        legs: [RoomClearanceCrosscut.Leg],
        shapes: [RoomClearanceShape],
        isInRoom: (Point) -> Bool
    ) -> Int? {
        approachLeg(
            RoomClearanceEndpoint.computed(first),
            RoomClearanceEndpoint.computed(second),
            anchor: anchor,
            legs: legs,
            shapes: shapes,
            isInRoom: isInRoom
        )
    }

    /// `approachLeg` for connector endpoints that carry their provenance. An exact rational crossing keeps its exact side, so
    /// its sign never comes from its rounded double. Stored and computed endpoints use their stored doubles, as before.
    static func approachLeg(
        _ first: RoomClearanceEndpoint,
        _ second: RoomClearanceEndpoint,
        anchor: Point? = nil,
        legs: [RoomClearanceCrosscut.Leg],
        shapes: [RoomClearanceShape],
        isInRoom: (Point) -> Bool
    ) -> Int? {
        approachLeg(
            first,
            second,
            certifiedAnchor: anchor.map { .reported($0) },
            legs: legs,
            shapes: shapes,
            isInRoom: isInRoom
        )
    }

    /// `approachLeg` with a certified anchor. The anchor is sanitized once against the exact closed chord before either station
    /// helper reads it, so an anchor without a valid proof is never trusted. See `isApproachable`.
    static func approachLeg(
        _ first: RoomClearanceEndpoint,
        _ second: RoomClearanceEndpoint,
        certifiedAnchor: RoomClearanceCertifiedAnchor?,
        legs: [RoomClearanceCrosscut.Leg],
        shapes: [RoomClearanceShape],
        isInRoom: (Point) -> Bool
    ) -> Int? {
        for (index, leg) in legs.enumerated() where !isStrictlySameSide(first, second, leg: leg) {
            let alongFirst = Geometry.dot(Geometry.subtract(first.point, leg.origin), leg.direction)
            let alongSecond = Geometry.dot(Geometry.subtract(second.point, leg.origin), leg.direction)
            if isApproachable(
                first,
                second,
                alongFirst: alongFirst,
                alongSecond: alongSecond,
                leg: leg,
                shapes: shapes,
                isInRoom: isInRoom,
                anchor: certifiedAnchor
            ) {
                return index
            }
        }
        return nil
    }

    /// The anchor that the closure stations may use for the chord `first`-`second`: its point when its proof places it on the
    /// exact closed chord, or nil. Rounding never admits it. A certified anchor is sanitized once here, before the stations.
    static func sanitizedChordAnchor(
        _ anchor: RoomClearanceCertifiedAnchor?,
        _ first: RoomClearanceEndpoint,
        _ second: RoomClearanceEndpoint
    ) -> Point? {
        anchor.flatMap { $0.isOnExactChord(first, second) ? $0.point : nil }
    }

    /// True when the stored chord of a strictly opposite connector crosses the leg inside its closed extent, decided
    /// exactly. The stored endpoints must lie strictly on opposite sides of the leg's line. The chord's crossing with the
    /// line then lies in the closed leg exactly when the leg's stored origin and end are not strictly on one side of the
    /// chord's line. Each side is an exact orientation, so an end exactly on the chord is accepted, and a crossing beyond
    /// either end is rejected however close the chord passes to that end. A perpendicular miss never decides it.
    static func crossesClosedLeg(_ first: Point, _ second: Point, leg: RoomClearanceCrosscut.Leg) -> Bool {
        crossesClosedLeg(RoomClearanceRationalPoint.stored(first), RoomClearanceRationalPoint.stored(second), leg: leg)
    }

    /// `crossesClosedLeg` for exact chord points, so a rational crossing is classified by its exact coordinates.
    static func crossesClosedLeg(
        _ first: RoomClearanceRationalPoint,
        _ second: RoomClearanceRationalPoint,
        leg: RoomClearanceCrosscut.Leg
    ) -> Bool {
        guard legSideSign(first, leg: leg) * legSideSign(second, leg: leg) < 0 else {
            return false
        }
        let origin = RoomClearanceRationalPoint.orientation(first, second, .stored(leg.origin))
        let end = RoomClearanceRationalPoint.orientation(first, second, .stored(leg.end))
        return origin * end <= 0
    }

    private struct Hit {
        /// The station of the point along the leg's direction, measured from the leg's origin.
        let along: Double
        let point: Point
        let provenance: RoomClearanceEndpointProvenance
    }

    /// The boundary points on the leg's supporting line, sorted by station with duplicates removed. Each circle's roots
    /// keep that circle as their provenance. Polygon edges contribute through `edgeSupportingPoints`, which decides by
    /// the exact sign of each stored endpoint.
    private static func supportingHits(of leg: RoomClearanceCrosscut.Leg, shapes: [RoomClearanceShape]) -> [Hit] {
        var points: [(point: Point, provenance: RoomClearanceEndpointProvenance)] = []
        for shape in shapes {
            guard case let .circle(center, radius, _) = shape else {
                continue
            }
            let roots = RoomClearanceCrosscut.lineHits(origin: leg.origin, direction: leg.direction, shapes: [shape])
            points += roots.map { root in
                (point: root.point, provenance: RoomClearanceEndpointProvenance.circleRoot(center: center, radius: radius))
            }
        }
        for shape in shapes {
            guard case let .polygon(corners, _, _) = shape else {
                continue
            }
            for (start, end) in Geometry.edges(of: corners) where Geometry.distance(start, end) > tolerance {
                points += edgeSupportingPoints(start, end, leg: leg)
            }
        }
        let hits = points
            .map { Hit(along: Geometry.dot(Geometry.subtract($0.point, leg.origin), leg.direction), point: $0.point, provenance: $0.provenance) }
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

    /// The supporting-line points of one polygon edge, from the shared exact line hits. An edge strictly on one side of
    /// the line contributes nothing, however close it passes. An endpoint on the line contributes its stored coordinates
    /// with `.storedVertex`. An edge with strictly opposite endpoints contributes its exact rational crossing with
    /// `.exact` provenance, and a computed crossing only when that exact crossing cannot be built.
    private static func edgeSupportingPoints(
        _ start: Point,
        _ end: Point,
        leg: RoomClearanceCrosscut.Leg
    ) -> [(point: Point, provenance: RoomClearanceEndpointProvenance)] {
        RoomClearanceExactLineHits.edgeEndpoints(
            start: start,
            end: end,
            origin: leg.origin,
            direction: leg.direction,
            exactDirection: RoomClearanceExactLineHits.exactDirection(of: leg.direction)
        ).map { (point: $0.point, provenance: $0.provenance) }
    }

    private static func isLimit(
        _ first: Hit,
        _ second: Hit,
        leg: RoomClearanceCrosscut.Leg,
        shapes: [RoomClearanceShape],
        isInRoom: (Point) -> Bool
    ) -> Bool {
        let firstEndpoint = RoomClearanceEndpoint(point: first.point, provenance: first.provenance)
        let secondEndpoint = RoomClearanceEndpoint(point: second.point, provenance: second.provenance)
        guard second.along - first.along > tolerance,
              second.along >= -tolerance,
              first.along <= leg.length + tolerance,
              RoomClearanceCrosscut.isFreeCrosscut(firstEndpoint, secondEndpoint, shapes: shapes, isInRoom: isInRoom)
        else {
            return false
        }
        return isApproachable(
            firstEndpoint,
            secondEndpoint,
            alongFirst: first.along,
            alongSecond: second.along,
            leg: leg,
            shapes: shapes,
            isInRoom: isInRoom,
            anchor: nil
        )
    }

    // MARK: Approach

    /// A boundary direction through a limit endpoint. `exactPoint(offset)` is the exact boundary point that lies `offset`
    /// meters away along that edge or circle. A linear witness is exactly on its edge, and a circular witness is on its
    /// circle. `anchorSide` is the rounded exact signed distance of the witness's own starting point from the leg's
    /// supporting line, and `slope` is the rate of that distance per meter of offset. Their sign is the side the witness
    /// approaches from. The starting point is the exact point on the edge or circle, not the rounded reported endpoint, so
    /// a shallow edge keeps its sign at offsets far below the rounding of a coordinate. `reach` is the largest offset
    /// that stays on the boundary.
    private struct Witness {
        let exactPoint: (Double) -> RoomClearanceExactPoint
        let anchorSide: Double
        let slope: Double
        let reach: Double
        /// The station of the starting point along the leg, and its rate of change per meter of offset.
        let anchorStation: Double
        let stationRate: Double
    }

    /// True when some pair of witnesses on strictly opposite sides forms a free crosscut that crosses the leg inside its
    /// extent, for chords that approach `first` and `second`.
    ///
    /// The segment's projection must overlap the leg in an interval of positive length, decided exactly by
    /// `projectsOntoLegExactly`. The fraction path aims at a station in the overlap `low...high`, as described in the body
    /// below. Let `side` be the signed distance from the leg's line. A witness leaves
    /// `first` with side slope `a` and `second` with side slope `b`, where `a * b < 0`. Moving the endpoints by offsets
    /// `s` and `e` along those witnesses gives a chord. For a target fraction `g` of the chord, the chord crosses the
    /// line at `g` exactly when
    /// `(1 - g) * (side(first) + a * s) + g * (side(second) + b * e) = 0`.
    /// That relation is linear in `(s, e)`, and `fractionSolutions` solves it. A chord that crosses the line at a station
    /// instead aims at that station, and `stationSolutions` solves the linear station relation. Either way one
    /// offset is set to `witnessOffsetMeters` and the other is solved. Both offsets of a solution must be positive,
    /// finite, and no larger than `witnessOffsetMeters`, which is the neighborhood in which the witness is checked. Its
    /// chord is then checked by exact closed-leg crossing and by the exact free-chord rules, so the test never assumes
    /// that a crossing exists.
    ///
    /// For a limit on the supporting line both sides are zero, so the relation is homogeneous and any solution scales
    /// down. An endpoint off the line adds its own side to the relation, so a connector whose endpoints are on opposite
    /// sides is approached through the crossing it already has, as long as the solved chord stays within that
    /// neighborhood. A chord with one endpoint on the line crosses at that endpoint, so its station aim is nearby
    /// stations as well, as described at `approachStations`.
    private static func isApproachable(
        _ first: RoomClearanceEndpoint,
        _ second: RoomClearanceEndpoint,
        alongFirst: Double,
        alongSecond: Double,
        leg: RoomClearanceCrosscut.Leg,
        shapes: [RoomClearanceShape],
        isInRoom: (Point) -> Bool,
        anchor: RoomClearanceCertifiedAnchor?
    ) -> Bool {
        let low = max(min(alongFirst, alongSecond), 0)
        let high = min(max(alongFirst, alongSecond), leg.length)
        guard alongFirst != alongSecond else {
            return false
        }
        // The chord's exact points decide every side. A rational crossing is never classified by its rounded double.
        let firstChord = first.exactPoint
        let secondChord = second.exactPoint
        // The anchor is sanitized once, against the exact closed chord, before either station helper reads it. An anchor
        // without a valid proof is dropped here, so the chord's endpoints decide. Rounding never admits it.
        let chordAnchor = sanitizedChordAnchor(anchor, first, second)
        guard projectsOntoLegExactly(firstChord, secondChord, alongFirst: alongFirst, alongSecond: alongSecond, leg: leg) else {
            return false
        }
        let firstWitnesses = witnesses(at: first.point, leg: leg, shapes: shapes)
        let secondWitnesses = witnesses(at: second.point, leg: leg, shapes: shapes)
        let signFirst = legSideSign(firstChord, leg: leg)
        let signSecond = legSideSign(secondChord, leg: leg)
        let sideFirst = legSideValue(firstChord, leg: leg)
        let sideSecond = legSideValue(secondChord, leg: leg)
        // A chord whose endpoints are strictly opposite crosses the line at one station. So does a chord with exactly one
        // endpoint on the line, and that endpoint is the crossing. Each such station is admitted by exact closed-leg
        // membership before it is rounded, and the approach aims at it with `stationSolutions`. The rule does not depend on
        // whether the chord is a connector, so a supporting-line candidate with the same signs is decided the same way.
        if signFirst * signSecond < 0 {
            let crossing = alongFirst + sideFirst / (sideFirst - sideSecond) * (alongSecond - alongFirst)
            guard let station = connectorStation(firstChord, secondChord, anchor: chordAnchor, crossing: crossing, leg: leg) else {
                return false
            }
            return hasStationApproach(
                firstWitnesses: firstWitnesses,
                secondWitnesses: secondWitnesses,
                station: station,
                leg: leg,
                shapes: shapes,
                isInRoom: isInRoom
            )
        }
        if (signFirst == 0) != (signSecond == 0) {
            guard let station = zeroSignStation(signFirst == 0 ? firstChord : secondChord, anchor: chordAnchor, leg: leg) else {
                return false
            }
            return hasStationApproach(
                firstWitnesses: firstWitnesses,
                secondWitnesses: secondWitnesses,
                station: station,
                leg: leg,
                shapes: shapes,
                isInRoom: isInRoom
            )
        }
        // Genuine supporting-line pairs, with both endpoints on the line, and same-side endpoints keep the midpoint of the
        // overlap. The station nearest to where the endpoints change side is tried first, kept inside the middle half of
        // the overlap, and the midpoint is the fallback. Every crossing is still verified exactly, so the station decides
        // which approach is found, not whether it is free.
        var stations = [(low + high) / 2]
        if sideFirst != sideSecond {
            let crossing = alongFirst + sideFirst / (sideFirst - sideSecond) * (alongSecond - alongFirst)
            let margin = (high - low) / 4
            stations.insert(min(max(crossing, low + margin), high - margin), at: 0)
        }
        for station in stations {
            let target = (station - alongFirst) / (alongSecond - alongFirst)
            guard target > 0, target < 1 else {
                continue
            }
            let approached = hasCrossingApproach(
                firstWitnesses: firstWitnesses,
                secondWitnesses: secondWitnesses,
                leg: leg,
                shapes: shapes,
                isInRoom: isInRoom
            ) { start, end in
                fractionSolutions(start, end, target: target)
            }
            if approached {
                return true
            }
        }
        return false
    }

    /// True when a witness pair on strictly opposite sides, at offsets that `solutions` proposes, forms a free chord that
    /// crosses the leg inside its extent. The offsets must lie inside the witness neighborhood. See `isApproachable`.
    private static func hasCrossingApproach(
        firstWitnesses: [Witness],
        secondWitnesses: [Witness],
        leg: RoomClearanceCrosscut.Leg,
        shapes: [RoomClearanceShape],
        isInRoom: (Point) -> Bool,
        solutions: (Witness, Witness) -> [(Double, Double)]
    ) -> Bool {
        let offset = witnessOffsetMeters
        for start in firstWitnesses {
            for end in secondWitnesses where start.slope * end.slope < 0 {
                for (startOffset, endOffset) in solutions(start, end) {
                    guard startOffset > 0, startOffset <= min(offset, start.reach),
                          endOffset > 0, endOffset <= min(offset, end.reach)
                    else {
                        continue
                    }
                    guard crossesLeg(start, startOffset, end, endOffset, leg: leg) else {
                        continue
                    }
                    let startPoint = start.exactPoint(startOffset)
                    let endPoint = end.exactPoint(endOffset)
                    let startRounded = startPoint.rounded
                    let endRounded = endPoint.rounded
                    guard startRounded.x.isFinite, startRounded.z.isFinite, endRounded.x.isFinite, endRounded.z.isFinite,
                          Geometry.distance(startRounded, endRounded) > tolerance,
                          RoomClearanceConstructiveTopology.isFreeChord(
                              startPoint,
                              endPoint,
                              shapes: shapes,
                              isInRoom: isInRoom
                          )
                    else {
                        continue
                    }
                    return true
                }
            }
        }
        return false
    }

    /// True when some witness pair approaches a crossing at `station` through a free chord that crosses the closed leg.
    /// It tries each aim in `approachStations`, so no single aim decides the answer.
    private static func hasStationApproach(
        firstWitnesses: [Witness],
        secondWitnesses: [Witness],
        station: Double,
        leg: RoomClearanceCrosscut.Leg,
        shapes: [RoomClearanceShape],
        isInRoom: (Point) -> Bool
    ) -> Bool {
        approachStations(at: station).contains { target in
            hasCrossingApproach(
                firstWitnesses: firstWitnesses,
                secondWitnesses: secondWitnesses,
                leg: leg,
                shapes: shapes,
                isInRoom: isInRoom
            ) { start, end in
                stationSolutions(start, end, station: target)
            }
        }
    }

    /// The stations that a station approach aims at, starting with `station` itself. A chord with one endpoint on the
    /// leg's line has that endpoint's own witness at `station`, so the aim at `station` has no solution with positive
    /// offsets. A chord that approaches the crossing from inside the leg therefore crosses at a station just beside it.
    /// Those nearby aims are tried on both sides, halving from half the witness neighborhood down to a tiny step, so the
    /// approach exists at every scale below the neighborhood. Every aim is verified exactly by `crossesLeg`, so an aim
    /// outside the closed leg admits nothing.
    private static func approachStations(at station: Double) -> [Double] {
        var stations = [station]
        var step = witnessOffsetMeters / 2
        for _ in 0..<approachStepCount {
            stations.append(station + step)
            stations.append(station - step)
            step /= 2
        }
        return stations
    }

    /// The number of halvings of the nearby station aims in `approachStations`. Twenty-eight halvings reach a step of about
    /// 1.9e-16 m, below the spacing of representable coordinates near 2 m, so the aims reach every representable station there.
    private static let approachStepCount = 28

    /// True when the chord's projection onto the leg meets the closed leg in an interval of positive length, decided
    /// exactly. The endpoint with the larger rounded station must lie strictly beyond the origin, and the other endpoint
    /// strictly before the leg's end. Rounded stations only order the endpoints, so no tolerance decides the overlap.
    private static func projectsOntoLegExactly(
        _ first: RoomClearanceRationalPoint,
        _ second: RoomClearanceRationalPoint,
        alongFirst: Double,
        alongSecond: Double,
        leg: RoomClearanceCrosscut.Leg
    ) -> Bool {
        let direction = RoomClearanceExactLineHits.exactDirection(of: leg.direction)
        let (high, low) = alongFirst > alongSecond ? (first, second) : (second, first)
        return high.stationSign(origin: leg.origin, direction: direction) > 0
            && low.stationSign(origin: leg.end, direction: direction) < 0
    }

    /// The station at which a strictly opposite chord is approached, or nil when it does not cross the closed leg.
    ///
    /// An anchored chord whose anchor lies on the leg's exact line crosses that line at the anchor. Its exact chord
    /// passes through the anchor by construction, while its stored endpoints can sit a few ulps off the chord. The anchor
    /// then decides membership, and it must lie in the closed leg. Any other chord is decided by `crossesClosedLeg`
    /// from its stored endpoints. Only an admitted crossing is rounded to a station, and that rounding moves it by at most
    /// rounding into the leg. A perpendicular miss of a leg end is never a station proof, so nothing is clamped.
    private static func connectorStation(
        _ first: RoomClearanceRationalPoint,
        _ second: RoomClearanceRationalPoint,
        anchor: Point?,
        crossing: Double,
        leg: RoomClearanceCrosscut.Leg
    ) -> Double? {
        if let anchor, isOnExactLine(anchor, leg: leg) {
            guard isOnClosedLeg(anchor, leg: leg) else {
                return nil
            }
            return min(max(station(of: anchor, leg: leg), 0), leg.length)
        }
        guard crossesClosedLeg(first, second, leg: leg) else {
            return nil
        }
        return min(max(crossing, 0), leg.length)
    }

    /// The station of a chord with exactly one endpoint on the leg's line, or nil when that crossing is not in the closed
    /// leg. The on-line endpoint is the chord's own crossing, so it is decided exactly before any rounding. An anchor that
    /// lies exactly on the line decides instead, as in `connectorStation`. Nothing is clamped, so an endpoint on the line
    /// beyond a leg end is rejected rather than approached at the nearest station of the leg.
    private static func zeroSignStation(
        _ onLine: RoomClearanceRationalPoint,
        anchor: Point?,
        leg: RoomClearanceCrosscut.Leg
    ) -> Double? {
        if let anchor, isOnExactLine(anchor, leg: leg) {
            guard isOnClosedLeg(anchor, leg: leg) else {
                return nil
            }
            return min(max(station(of: anchor, leg: leg), 0), leg.length)
        }
        guard RoomClearanceRationalPoint.isOnClosedSegment(onLine, .stored(leg.origin), .stored(leg.end)) else {
            return nil
        }
        return min(max(station(of: onLine.rounded, leg: leg), 0), leg.length)
    }

    /// True when `point` lies exactly on the line through the leg's stored origin and end.
    private static func isOnExactLine(_ point: Point, leg: RoomClearanceCrosscut.Leg) -> Bool {
        RoomClearanceExactPredicates.orientation(
            RoomClearanceExactPoint(leg.origin),
            RoomClearanceExactPoint(leg.end),
            RoomClearanceExactPoint(point)
        ) == 0
    }

    /// True when `point` lies exactly on the closed leg from its stored origin to its stored end.
    private static func isOnClosedLeg(_ point: Point, leg: RoomClearanceCrosscut.Leg) -> Bool {
        RoomClearanceExactPredicates.isOnClosedSegment(
            RoomClearanceExactPoint(point),
            RoomClearanceExactPoint(leg.origin),
            RoomClearanceExactPoint(leg.end)
        )
    }

    /// The offsets at which the chord crosses the leg's line at fraction `target` of its length, with one offset set to
    /// `witnessOffsetMeters` and the other solved from the crossing relation in `isApproachable`.
    private static func fractionSolutions(_ start: Witness, _ end: Witness, target: Double) -> [(Double, Double)] {
        let offset = witnessOffsetMeters
        let base = (1 - target) * start.anchorSide + target * end.anchorSide
        return [
            (-(base + target * end.slope * offset) / ((1 - target) * start.slope), offset),
            (offset, -(base + (1 - target) * start.slope * offset) / (target * end.slope))
        ]
    }

    /// The offsets at which the chord crosses the leg's line at `station` along the leg. Let the chord run from a point
    /// at offset `s` along `start` to a point at offset `e` along `end`. In the plane of (station, side), the chord
    /// passes through `(station, 0)` exactly when the start-side times the end-station distance, plus the end-side times
    /// the station distance from the start, is zero. The stations and sides are linear in the offsets, so with one
    /// offset set to `witnessOffsetMeters`, the other solves a linear equation. Unlike a fixed crossing fraction, this
    /// fixes the station itself, which the offsets would otherwise shift by their own length.
    private static func stationSolutions(_ start: Witness, _ end: Witness, station: Double) -> [(Double, Double)] {
        let offset = witnessOffsetMeters
        var solutions: [(Double, Double)] = []
        // The end offset is fixed, and the start offset is solved.
        let endSide = end.anchorSide + end.slope * offset
        let endSpan = end.anchorStation + end.stationRate * offset - station
        let startDenominator = start.slope * endSpan - start.stationRate * endSide
        if startDenominator != 0 {
            let startOffset = -(start.anchorSide * endSpan + endSide * (station - start.anchorStation)) / startDenominator
            solutions.append((startOffset, offset))
        }
        // The start offset is fixed, and the end offset is solved.
        let startSide = start.anchorSide + start.slope * offset
        let startSpan = station - (start.anchorStation + start.stationRate * offset)
        let endDenominator = startSide * end.stationRate + end.slope * startSpan
        if endDenominator != 0 {
            let endOffset = -(startSide * (end.anchorStation - station) + end.anchorSide * startSpan) / endDenominator
            solutions.append((offset, endOffset))
        }
        return solutions
    }

    /// True when the exact witness points at the given offsets lie strictly on opposite sides of the leg's line, and their
    /// chord crosses the closed leg. Both tests are exact, through `crossesClosedLeg`, so no rounded station or tolerance
    /// decides the crossing. A chord that crosses beyond either leg end is rejected however close it passes to that end.
    private static func crossesLeg(
        _ start: Witness,
        _ startOffset: Double,
        _ end: Witness,
        _ endOffset: Double,
        leg: RoomClearanceCrosscut.Leg
    ) -> Bool {
        crossesClosedLeg(
            RoomClearanceRationalPoint(exact: start.exactPoint(startOffset)),
            RoomClearanceRationalPoint(exact: end.exactPoint(endOffset)),
            leg: leg
        )
    }

    /// The rounded exact side of `point` from the leg's line. The leg's own stored origin and direction define the line.
    private static func exactSide(_ point: RoomClearanceExactPoint, leg: RoomClearanceCrosscut.Leg) -> Double {
        RoomClearanceExactArithmetic.rounded(
            RoomClearanceExactPredicates.lineSideExpansion(origin: leg.origin, direction: leg.direction, point: point)
        )
    }

    /// The exact sign of the side of a chord point from the leg's line: -1, 0, or 1. No tolerance is applied. The sign of a
    /// stored point is the sign of `lineSideExpansion`, and an exact rational crossing has its own exact sign.
    private static func legSideSign(_ point: RoomClearanceRationalPoint, leg: RoomClearanceCrosscut.Leg) -> Int {
        point.sideSign(origin: leg.origin, direction: RoomClearanceExactLineHits.exactDirection(of: leg.direction))
    }

    /// The rounded exact side of a chord point from the leg's line. It places a crossing estimate, never a sign decision.
    private static func legSideValue(_ point: RoomClearanceRationalPoint, leg: RoomClearanceCrosscut.Leg) -> Double {
        point.sideValue(origin: leg.origin, direction: RoomClearanceExactLineHits.exactDirection(of: leg.direction))
    }

    /// True when both chord endpoints are strictly on one side of the leg's line. The product of their exact signs is then
    /// positive. A zero sign, meaning on the line, never counts as a side.
    private static func isStrictlySameSide(
        _ first: RoomClearanceEndpoint,
        _ second: RoomClearanceEndpoint,
        leg: RoomClearanceCrosscut.Leg
    ) -> Bool {
        legSideSign(first.exactPoint, leg: leg) * legSideSign(second.exactPoint, leg: leg) > 0
    }

    private static func station(of point: Point, leg: RoomClearanceCrosscut.Leg) -> Double {
        Geometry.dot(Geometry.subtract(point, leg.origin), leg.direction)
    }

    /// The boundary directions through `point`. A polygon edge that ends at the point contributes the direction into
    /// the edge. An edge that passes through the point contributes both directions. A circle through the point
    /// contributes both tangent directions, and its witnesses are projected back onto the circle.
    private static func witnesses(at point: Point, leg: RoomClearanceCrosscut.Leg, shapes: [RoomClearanceShape]) -> [Witness] {
        var result: [Witness] = []
        // A linear witness moves from the anchor, at the share `anchor` of the edge, in the direction `sign` along the
        // edge. Its exact point is `start + (anchor + sign * offset / length) * (end - start)`, so it lies exactly on the
        // edge at every offset within its reach. Its anchor side and slope are exact expansions of that edge, so a
        // shallow edge keeps its sign in the rounding range of the stored coordinates.
        func appendLinear(start: Point, end: Point, anchor: Double, sign: Double) {
            let span = Geometry.subtract(end, start)
            let length = Geometry.length(span)
            let edgeSide = RoomClearanceExactPredicates.lineSideExpansion(
                origin: start,
                direction: leg.direction,
                point: RoomClearanceExactPoint(end)
            )
            result.append(Witness(
                exactPoint: { offset in
                    RoomClearanceExactPoint.along(start, end, anchor, shift: sign * offset / length)
                },
                anchorSide: exactSide(RoomClearanceExactPoint.along(start, end, anchor), leg: leg),
                slope: sign * RoomClearanceExactArithmetic.rounded(edgeSide) / length,
                reach: (sign > 0 ? 1 - anchor : anchor) * length,
                anchorStation: station(of: Geometry.add(start, Geometry.scale(span, anchor)), leg: leg),
                stationRate: sign * Geometry.dot(leg.direction, span) / length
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
                exactPoint: { offset in RoomClearanceExactPoint.translated(point, by: chord(offset)) },
                anchorSide: exactSide(RoomClearanceExactPoint(point), leg: leg),
                slope: slope,
                reach: .infinity,
                anchorStation: station(of: point, leg: leg),
                stationRate: Geometry.dot(leg.direction, direction)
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
                    if Geometry.distance(point, start) <= tolerance {
                        appendLinear(start: start, end: end, anchor: 0, sign: 1)
                    } else if Geometry.distance(point, end) <= tolerance {
                        appendLinear(start: start, end: end, anchor: 1, sign: -1)
                    } else {
                        let anchor = Geometry.dot(Geometry.subtract(point, start), span) / (length * length)
                        appendLinear(start: start, end: end, anchor: anchor, sign: 1)
                        appendLinear(start: start, end: end, anchor: anchor, sign: -1)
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
