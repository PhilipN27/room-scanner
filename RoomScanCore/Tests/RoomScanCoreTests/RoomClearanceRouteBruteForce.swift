import Foundation
@testable import RoomScanCore

/// An independent oracle for the public-route width, the minimum length of a valid transversal crosscut.
///
/// The oracle never reads the engine's candidate families (`RoomClearanceCrosscut.connectors`, the anchored
/// families, or the flat families). It walks every station of every leg and every direction of the half turn.
/// From each station it takes the nearest obstruction boundary hit on each side of the line, so the chord is the
/// free interval through that station. The chord is valid when the station is free, its endpoints lie strictly on
/// opposite sides of a leg that contains the station, its midpoint lies in the room, and it has nonzero length.
/// Every valid crosscut is the nearest-hit chord through its own crossing station, so the grid contains every
/// crosscut up to its spacing. A compass search then refines the best grid point of each leg in station and
/// direction until both steps fall below 1e-13.
///
/// The oracle also checks a witness segment on its own, so a claimed crosscut can be rejected or accepted without
/// trusting the engine.
enum RoomClearanceRouteBruteForce {
    typealias Point = RoomArchitecturalPlanPoint

    struct Outcome: Equatable {
        let lengthMeters: Double
        /// The crossing station on the route, and the unit direction of the chord through it.
        let station: Point
        let direction: Point
        /// The chord's endpoints, both on an obstruction boundary. The harness checks them with `isValidCrosscut`
        /// before the chord can count as a shorter valid crosscut.
        let first: Point
        let second: Point
    }

    private static let lengthEpsilon = 1e-9
    private static let hitEpsilon = 1e-12
    private static let sideEpsilon = 1e-12

    private struct Leg {
        let start: Point
        let direction: Point
        let length: Double

        var end: Point { start + length * direction }
    }

    /// The minimum valid crosscut over the route, or nil when the grid finds none.
    static func minimum(
        waypoints: [Point],
        shapes: [RoomClearanceShape],
        isInRoom: (Point) -> Bool,
        stations: Int = 200,
        directions: Int = 360
    ) -> Outcome? {
        let legs = zip(waypoints, waypoints.dropFirst()).compactMap { start, end -> Leg? in
            let span = end - start
            let length = magnitude(span)
            guard length > lengthEpsilon else {
                return nil
            }
            return Leg(start: start, direction: span * (1 / length), length: length)
        }

        var best: (value: Double, station: Double, angle: Double, leg: Leg)?
        for leg in legs {
            var legBest: (value: Double, station: Double, angle: Double)?
            for stationIndex in 0...stations {
                let station = leg.length * Double(stationIndex) / Double(stations)
                for directionIndex in 0..<directions {
                    let angle = Double.pi * Double(directionIndex) / Double(directions)
                    guard let chord = crosscutChord(
                        station: station,
                        angle: angle,
                        leg: leg,
                        legs: legs,
                        shapes: shapes,
                        isInRoom: isInRoom
                    ) else {
                        continue
                    }
                    let value = chord.length
                    if legBest == nil || value < legBest!.value {
                        legBest = (value, station, angle)
                    }
                }
            }
            guard let seed = legBest else {
                continue
            }
            let refined = refine(seed: seed, leg: leg, legs: legs, shapes: shapes, isInRoom: isInRoom, stations: stations, directions: directions)
            if best == nil || refined.value < best!.value {
                best = (refined.value, refined.station, refined.angle, leg)
            }
        }
        guard let winner = best, let chord = crosscutChord(
            station: winner.station,
            angle: winner.angle,
            leg: winner.leg,
            legs: legs,
            shapes: shapes,
            isInRoom: isInRoom
        ) else {
            return nil
        }
        return Outcome(
            lengthMeters: winner.value,
            station: winner.leg.start + winner.station * winner.leg.direction,
            direction: Point(x: cos(winner.angle), z: sin(winner.angle)),
            first: chord.first,
            second: chord.second
        )
    }

    /// Compass search from a grid seed. Only valid chords are accepted, so the refined value is still a crosscut length.
    private static func refine(
        seed: (value: Double, station: Double, angle: Double),
        leg: Leg,
        legs: [Leg],
        shapes: [RoomClearanceShape],
        isInRoom: (Point) -> Bool,
        stations: Int,
        directions: Int
    ) -> (value: Double, station: Double, angle: Double) {
        var current = seed
        var stationStep = leg.length / Double(stations)
        var angleStep = Double.pi / Double(directions)
        let moves: [(Double, Double)] = [
            (1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)
        ]
        var rounds = 0
        while (stationStep > 1e-13 || angleStep > 1e-13), rounds < 20000 {
            rounds += 1
            var moved = false
            for (stationSign, angleSign) in moves {
                let station = min(max(current.station + stationSign * stationStep, 0), leg.length)
                let angle = current.angle + angleSign * angleStep
                guard let chord = crosscutChord(
                    station: station,
                    angle: angle,
                    leg: leg,
                    legs: legs,
                    shapes: shapes,
                    isInRoom: isInRoom
                ), chord.length < current.value else {
                    continue
                }
                current = (chord.length, station, angle)
                moved = true
                break
            }
            if !moved {
                stationStep /= 2
                angleStep /= 2
            }
        }
        return current
    }

    private struct Chord {
        let length: Double
        let first: Point
        let second: Point
    }

    /// The nearest-hit chord through a station of `leg` at `angle`, or nil when that chord is not a valid crosscut
    /// of the route.
    private static func crosscutChord(
        station: Double,
        angle: Double,
        leg: Leg,
        legs: [Leg],
        shapes: [RoomClearanceShape],
        isInRoom: (Point) -> Bool
    ) -> Chord? {
        let origin = leg.start + station * leg.direction
        guard !shapes.contains(where: { isInside(origin, $0) }) else {
            return nil
        }
        let direction = Point(x: cos(angle), z: sin(angle))
        var negative = -Double.infinity
        var positive = Double.infinity
        for parameter in hitParameters(from: origin, along: direction, shapes: shapes) {
            if abs(parameter) <= hitEpsilon {
                return nil
            }
            if parameter < 0 {
                negative = max(negative, parameter)
            } else {
                positive = min(positive, parameter)
            }
        }
        guard negative.isFinite, positive.isFinite, positive - negative > lengthEpsilon else {
            return nil
        }
        let midpoint = origin + ((negative + positive) / 2) * direction
        guard isInRoom(midpoint) else {
            return nil
        }
        let first = origin + negative * direction
        let second = origin + positive * direction
        let crosses = legs.contains { candidate in
            distance(origin, toLeg: candidate) <= lengthEpsilon && separates(first, second, candidate)
        }
        return crosses ? Chord(length: positive - negative, first: first, second: second) : nil
    }

    /// Every parameter `t` at which the line `origin + t * direction` meets a shape boundary. Tangent points appear
    /// once per tangency, and a line that runs along an edge contributes both of that edge's endpoints.
    private static func hitParameters(from origin: Point, along direction: Point, shapes: [RoomClearanceShape]) -> [Double] {
        var parameters: [Double] = []
        for shape in shapes {
            switch shape {
            case let .polygon(corners, _, _):
                for index in corners.indices {
                    let start = corners[index]
                    let end = corners[(index + 1) % corners.count]
                    let edge = end - start
                    let denominator = cross(direction, edge)
                    let toStart = start - origin
                    if abs(denominator) > 1e-14 * magnitude(edge) {
                        let fraction = cross(toStart, direction) / denominator
                        guard fraction >= -1e-12, fraction <= 1 + 1e-12 else {
                            continue
                        }
                        parameters.append(cross(toStart, edge) / denominator)
                    } else if abs(cross(direction, toStart)) <= 1e-12 {
                        parameters.append(dot(toStart, direction))
                        parameters.append(dot(end - origin, direction))
                    }
                }
            case let .circle(center, radius, _):
                let offset = origin - center
                let half = dot(offset, direction)
                let discriminant = half * half - (dot(offset, offset) - radius * radius)
                guard discriminant >= 0 else {
                    continue
                }
                let root = discriminant.squareRoot()
                parameters.append(-half - root)
                parameters.append(-half + root)
            }
        }
        return parameters
    }

    /// True when the endpoints lie strictly on opposite sides of the leg's supporting line.
    private static func separates(_ first: Point, _ second: Point, _ leg: Leg) -> Bool {
        let firstSide = cross(leg.direction, first - leg.start)
        let secondSide = cross(leg.direction, second - leg.start)
        return (firstSide > sideEpsilon && secondSide < -sideEpsilon) || (firstSide < -sideEpsilon && secondSide > sideEpsilon)
    }

    private static func distance(_ point: Point, toLeg leg: Leg) -> Double {
        let along = min(max(dot(point - leg.start, leg.direction), 0), leg.length)
        return magnitude(point - (leg.start + along * leg.direction))
    }

    // MARK: Witness check

    /// Checks a claimed crosscut on its own, against the rules in the architecture. The segment must be nonzero,
    /// have both endpoints on an obstruction boundary, keep every sampled interior point off every boundary and out
    /// of every obstruction, keep its midpoint in the room, and strictly separate across a leg that crosses it inside
    /// that leg's extent.
    static func isValidCrosscut(
        _ first: Point,
        _ second: Point,
        waypoints: [Point],
        shapes: [RoomClearanceShape],
        isInRoom: (Point) -> Bool,
        samples: Int = 400
    ) -> Bool {
        let span = second - first
        let length = magnitude(span)
        guard length > lengthEpsilon else {
            return false
        }
        let tolerance = 1e-7
        guard shapes.contains(where: { boundaryDistance(first, $0) <= tolerance }),
              shapes.contains(where: { boundaryDistance(second, $0) <= tolerance })
        else {
            return false
        }
        for sample in 1..<samples {
            let point = first + (Double(sample) / Double(samples)) * span
            guard !shapes.contains(where: { isInside(point, $0) || boundaryDistance(point, $0) <= 1e-9 }) else {
                return false
            }
        }
        guard isInRoom(first + 0.5 * span) else {
            return false
        }
        let legs = zip(waypoints, waypoints.dropFirst()).compactMap { start, end -> Leg? in
            let legSpan = end - start
            let legLength = magnitude(legSpan)
            guard legLength > lengthEpsilon else {
                return nil
            }
            return Leg(start: start, direction: legSpan * (1 / legLength), length: legLength)
        }
        return legs.contains { leg in
            guard separates(first, second, leg) else {
                return false
            }
            let fraction = cross(leg.direction, first - leg.start) / (cross(leg.direction, first - leg.start) - cross(leg.direction, second - leg.start))
            let crossing = first + fraction * span
            let along = dot(crossing - leg.start, leg.direction)
            return along >= -lengthEpsilon && along <= leg.length + lengthEpsilon
        }
    }

    // MARK: Limit witness

    /// Checks a claimed closure-limit segment on its own, without reading the engine's candidate families.
    ///
    /// The segment must be nonzero, have both endpoints on an obstruction boundary, keep its open interior free and
    /// its midpoint in the room, and lie on a leg's supporting line with a closed overlap of that leg's extent. For
    /// every offset, the boundaries next to each endpoint are sampled within that offset, and some pair of samples
    /// must be a valid ordinary crosscut no more than `10 * offset` longer than the segment. Such pairs approach the
    /// segment, so it is its infimum.
    static func isLimitWitness(
        _ first: Point,
        _ second: Point,
        waypoints: [Point],
        shapes: [RoomClearanceShape],
        isInRoom: (Point) -> Bool,
        offsets: [Double] = [1e-3, 1e-4, 1e-5]
    ) -> Bool {
        let span = second - first
        let length = magnitude(span)
        guard length > lengthEpsilon else {
            return false
        }
        let tolerance = 1e-7
        guard shapes.contains(where: { boundaryDistance(first, $0) <= tolerance }),
              shapes.contains(where: { boundaryDistance(second, $0) <= tolerance })
        else {
            return false
        }
        for sample in 1..<400 {
            let point = first + (Double(sample) / 400) * span
            guard !shapes.contains(where: { isInside(point, $0) || boundaryDistance(point, $0) <= 1e-9 }) else {
                return false
            }
        }
        guard isInRoom(first + 0.5 * span) else {
            return false
        }
        let legs = zip(waypoints, waypoints.dropFirst()).compactMap { start, end -> Leg? in
            let legSpan = end - start
            let legLength = magnitude(legSpan)
            guard legLength > lengthEpsilon else {
                return nil
            }
            return Leg(start: start, direction: legSpan * (1 / legLength), length: legLength)
        }
        let onSupportingLine = legs.contains { leg in
            let firstSide = cross(leg.direction, first - leg.start)
            let secondSide = cross(leg.direction, second - leg.start)
            let firstAlong = dot(first - leg.start, leg.direction)
            let secondAlong = dot(second - leg.start, leg.direction)
            return abs(firstSide) <= 1e-9 && abs(secondSide) <= 1e-9
                && max(firstAlong, secondAlong) >= -1e-9
                && min(firstAlong, secondAlong) <= leg.length + 1e-9
        }
        guard onSupportingLine else {
            return false
        }
        let stations = overlapStations(first, second, legs: legs)
        for offset in offsets {
            let starts = boundaryPoints(near: first, within: offset, shapes: shapes)
            let ends = boundaryPoints(near: second, within: offset, shapes: shapes)
            let gridApproached = starts.contains { start in
                ends.contains { end in
                    magnitude(end - start) <= length + 10 * offset
                        && isValidCrosscut(start, end, waypoints: waypoints, shapes: shapes, isInRoom: isInRoom, samples: 200)
                }
            }
            // A grid of ends can miss the narrow window of crossing positions on the leg, even when chords approach
            // the segment. So each start is also joined through a station of the overlap, and extended to the far
            // boundary hit that lies nearest the segment's second endpoint.
            let approached = gridApproached || starts.contains { start in
                stations.contains { station in
                    guard let end = farHit(from: start, through: station, near: second, shapes: shapes) else {
                        return false
                    }
                    return magnitude(end - start) <= length + 10 * offset
                        && magnitude(end - second) <= 10 * offset
                        && isValidCrosscut(start, end, waypoints: waypoints, shapes: shapes, isInRoom: isInRoom, samples: 200)
                }
            }
            guard approached else {
                return false
            }
        }
        return true
    }

    /// Evenly spaced points strictly inside the overlap of the segment with each leg that lies on the segment's line.
    private static func overlapStations(_ first: Point, _ second: Point, legs: [Leg]) -> [Point] {
        legs.flatMap { leg -> [Point] in
            guard abs(cross(leg.direction, first - leg.start)) <= 1e-9,
                  abs(cross(leg.direction, second - leg.start)) <= 1e-9
            else {
                return []
            }
            let firstAlong = dot(first - leg.start, leg.direction)
            let secondAlong = dot(second - leg.start, leg.direction)
            let low = max(min(firstAlong, secondAlong), 0)
            let high = min(max(firstAlong, secondAlong), leg.length)
            guard high > low else {
                return []
            }
            return (1...41).map { step in
                leg.start + (low + (high - low) * Double(step) / 42) * leg.direction
            }
        }
    }

    /// The boundary hit beyond `station` on the ray from `start` through it, nearest to `target`, or nil when none.
    private static func farHit(from start: Point, through station: Point, near target: Point, shapes: [RoomClearanceShape]) -> Point? {
        let offset = station - start
        let distance = magnitude(offset)
        guard distance > lengthEpsilon else {
            return nil
        }
        // `hitParameters` takes a unit direction, so its parameters are distances from `start`.
        let direction = offset * (1 / distance)
        return hitParameters(from: start, along: direction, shapes: shapes)
            .filter { $0 > distance + 1e-9 }
            .map { start + $0 * direction }
            .min { magnitude($0 - target) < magnitude($1 - target) }
    }

    /// Boundary samples within `offset` of `point` along each obstruction boundary that passes through it. A polygon
    /// edge is sampled along its own direction and a circle along its arc, so the samples stay on the boundary.
    private static func boundaryPoints(near point: Point, within offset: Double, shapes: [RoomClearanceShape]) -> [Point] {
        let steps = 41
        var result: [Point] = []
        for shape in shapes {
            switch shape {
            case let .polygon(corners, _, _):
                for (start, end) in edgesOf(corners) {
                    let edge = end - start
                    let length = magnitude(edge)
                    guard length > lengthEpsilon, magnitude(point - closestPoint(point, start, end)) <= 1e-9 else {
                        continue
                    }
                    let unit = edge * (1 / length)
                    for step in 0..<steps {
                        let distance = -offset + 2 * offset * Double(step) / Double(steps - 1)
                        let sample = point + distance * unit
                        let along = dot(sample - start, unit)
                        if along >= -1e-12, along <= length + 1e-12 {
                            result.append(sample)
                        }
                    }
                }
            case let .circle(center, radius, _):
                guard abs(magnitude(point - center) - radius) <= 1e-9 else {
                    continue
                }
                let angle = atan2(point.z - center.z, point.x - center.x)
                for step in 0..<steps {
                    let turn = -offset / radius + 2 * offset / radius * Double(step) / Double(steps - 1)
                    result.append(center + radius * Point(x: cos(angle + turn), z: sin(angle + turn)))
                }
            }
        }
        return result
    }

    /// The distance from a point to a shape's boundary.
    static func boundaryDistance(_ point: Point, _ shape: RoomClearanceShape) -> Double {
        switch shape {
        case let .polygon(corners, _, _):
            return edgesOf(corners).reduce(Double.infinity) { best, edge in
                min(best, magnitude(point - closestPoint(point, edge.0, edge.1)))
            }
        case let .circle(center, radius, _):
            return abs(magnitude(point - center) - radius)
        }
    }

    /// True when a point is strictly inside a shape, by even-odd crossing for polygons.
    static func isInside(_ point: Point, _ shape: RoomClearanceShape) -> Bool {
        switch shape {
        case let .polygon(corners, _, _):
            guard boundaryDistance(point, shape) > 1e-9 else {
                return false
            }
            var inside = false
            for edge in edgesOf(corners) {
                let (a, b) = edge
                if (a.z > point.z) != (b.z > point.z) {
                    let crossingX = a.x + (point.z - a.z) * (b.x - a.x) / (b.z - a.z)
                    if point.x < crossingX {
                        inside.toggle()
                    }
                }
            }
            return inside
        case let .circle(center, radius, _):
            return magnitude(point - center) < radius
        }
    }

    /// The point on the closed segment `a`-`b` nearest to `point`.
    private static func closestPoint(_ point: Point, _ a: Point, _ b: Point) -> Point {
        let ab = b - a
        let squared = dot(ab, ab)
        guard squared > 0 else {
            return a
        }
        let fraction = min(max(dot(point - a, ab) / squared, 0), 1)
        return a + fraction * ab
    }

    private static func edgesOf(_ corners: [Point]) -> [(Point, Point)] {
        corners.indices.map { (corners[$0], corners[($0 + 1) % corners.count]) }
    }

    // MARK: Vector arithmetic

    private static func magnitude(_ vector: Point) -> Double {
        (vector.x * vector.x + vector.z * vector.z).squareRoot()
    }

    private static func dot(_ a: Point, _ b: Point) -> Double {
        a.x * b.x + a.z * b.z
    }

    private static func cross(_ a: Point, _ b: Point) -> Double {
        a.x * b.z - a.z * b.x
    }
}

private func + (lhs: RoomClearanceRouteBruteForce.Point, rhs: RoomClearanceRouteBruteForce.Point) -> RoomClearanceRouteBruteForce.Point {
    RoomClearanceRouteBruteForce.Point(x: lhs.x + rhs.x, z: lhs.z + rhs.z)
}

private func - (lhs: RoomClearanceRouteBruteForce.Point, rhs: RoomClearanceRouteBruteForce.Point) -> RoomClearanceRouteBruteForce.Point {
    RoomClearanceRouteBruteForce.Point(x: lhs.x - rhs.x, z: lhs.z - rhs.z)
}

private func * (factor: Double, vector: RoomClearanceRouteBruteForce.Point) -> RoomClearanceRouteBruteForce.Point {
    RoomClearanceRouteBruteForce.Point(x: factor * vector.x, z: factor * vector.z)
}

private func * (vector: RoomClearanceRouteBruteForce.Point, factor: Double) -> RoomClearanceRouteBruteForce.Point {
    RoomClearanceRouteBruteForce.Point(x: factor * vector.x, z: factor * vector.z)
}
