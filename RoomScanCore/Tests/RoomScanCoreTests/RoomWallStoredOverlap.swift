import Foundation
import XCTest
@testable import RoomScanCore

/// The plan overlap of an opening's void with a neighbor wall, computed exactly from the stored Double inputs that the
/// generator reads: each wall's frame, its length and thickness, and its miter cuts from
/// `RoomArchitecturalWallVolumes.sharedMiterCuts`. Every stored double is an exact expansion, and every clip, crossing,
/// and area is exact, so no decimal or floating-point rounding enters a sign or an area. The closed form reaches the same
/// region by a different route: it intersects the same exact half-planes by vertex enumeration instead of clipping.
enum RoomWallStoredOverlap {
    typealias Exact = RoomClearanceExactArithmetic
    typealias Expansion = Exact.Expansion
    typealias Point = RoomWallExactPoint

    /// The exact overlap corners, counterclockwise in the neighbor's frame, and a witness point at mid-height. The witness
    /// is the average of the rounded corners, so it lies inside a positive-area overlap.
    struct Result {
        let corners: [Point]
        let point: SIMD3<Double>
    }

    /// An exact line `a * x + b * z + c * w = 0` on homogeneous plan points. Its kept side is `>= 0`.
    private struct Line {
        let a: Expansion
        let b: Expansion
        let c: Expansion

        /// The exact value `a * x + b * z + c * w` at a homogeneous point.
        func value(_ p: Point) -> Expansion {
            Exact.sum(Exact.sum(Exact.product(a, p.x), Exact.product(b, p.z)), Exact.product(c, p.w))
        }

        var negated: Line {
            Line(a: Exact.negated(a), b: Exact.negated(b), c: Exact.negated(c))
        }
    }

    /// The overlap of the void of `openingName` with the outline of `neighbor`, both taken from `scene`.
    static func overlap(of openingName: String, inWall neighbor: String, in scene: RoomArchitecturalScene) throws -> Result {
        let opening = try XCTUnwrap(scene.wallOpenings.first { $0.id.rawValue == openingName })
        let frame = try placement(named: neighbor, in: scene)
        let corners = try exactOverlapCorners(of: openingName, inWall: neighbor, in: scene)
        guard corners.count >= 3 else {
            return Result(corners: corners, point: .zero)
        }
        let low = max(opening.sillHeightMeters, 0)
        let high = min(opening.headHeightMeters, frame.height)
        let plan = corners.map(planPoint)
        let center = plan.reduce(SIMD2<Double>.zero, +) / Double(plan.count)
        return Result(corners: corners, point: frame.point(u: center.x, v: center.y, h: (low + high) / 2))
    }

    /// The stored placement of the wall named `name`, built as the generator builds it from the same stored inputs.
    static func placement(named name: String, in scene: RoomArchitecturalScene) throws -> RoomWallPlacement {
        let wall = try XCTUnwrap(scene.walls.first { $0.id.rawValue == name })
        let positions = Dictionary(scene.floorNodes.map { ($0.id, $0.position) }, uniquingKeysWith: { first, _ in first })
        let cuts = try RoomArchitecturalWallVolumes.sharedMiterCuts(scene: scene, positions: positions)
        return try RoomWallPlacement(
            wall: wall,
            start: try XCTUnwrap(positions[wall.startNodeID]),
            end: try XCTUnwrap(positions[wall.endNodeID]),
            startCut: cuts[RoomArchitecturalWallVolumes.WallEnd(wallID: wall.id, isStart: true)],
            endCut: cuts[RoomArchitecturalWallVolumes.WallEnd(wallID: wall.id, isStart: false)]
        )
    }

    /// The exact overlap corners of the void with the outline of `neighbor`, in the neighbor's frame: the void's plan
    /// rectangle, mapped exactly into that frame, then clipped by the neighbor's exact half-planes. No crossing is rounded.
    static func exactOverlapCorners(
        of openingName: String,
        inWall neighbor: String,
        in scene: RoomArchitecturalScene
    ) throws -> [Point] {
        let opening = try XCTUnwrap(scene.wallOpenings.first { $0.id.rawValue == openingName })
        let host = try placement(named: opening.hostWallID.rawValue, in: scene)
        let frame = try placement(named: neighbor, in: scene)
        let start = s(opening.startOffsetMeters)
        let end = Exact.sum(start, s(opening.widthMeters))
        let low = s(-host.halfThickness)
        let high = s(host.halfThickness)
        let rectangle = [(start, low), (end, low), (end, high), (start, high)]
        var polygon: [Point] = rectangle.map { u, v in
            let mapped = world(u: u, v: v, in: host)
            return localPoint(Point(x: mapped.x, z: mapped.z), in: frame)
        }
        for half in outline(of: frame) {
            polygon = clipExact(polygon, normalX: half.nx, normalZ: half.nz, offset: half.c)
        }
        return polygon
    }

    /// The exact closed form of the overlap, derived without clipping. It is the intersection of eight exact half-planes in
    /// world plan coordinates. Four come from the sides of the void, each through two adjacent corners. Four come from the
    /// neighbor's boundaries, written from its stored frame: its two faces, its start miter cut, and its end miter cut. The
    /// overlap is convex and bounded, so each of its corners is the exact crossing of two of these lines that lies on the
    /// kept side of all eight. The corners are reduced to their convex hull and written in the neighbor's frame.
    static func closedFormOverlap(
        of openingName: String,
        inWall neighbor: String,
        in scene: RoomArchitecturalScene
    ) throws -> [Point] {
        let opening = try XCTUnwrap(scene.wallOpenings.first { $0.id.rawValue == openingName })
        let host = try placement(named: opening.hostWallID.rawValue, in: scene)
        let frame = try placement(named: neighbor, in: scene)
        let zero = s(0)
        let one = s(1)
        let start = s(opening.startOffsetMeters)
        let end = Exact.sum(start, s(opening.widthMeters))
        let low = s(-host.halfThickness)
        let high = s(host.halfThickness)
        let voidCorners = [
            world(u: start, v: low, in: host),
            world(u: end, v: low, in: host),
            world(u: end, v: high, in: host),
            world(u: start, v: high, in: host)
        ]
        // The kept side of each void side is the side that holds the centroid, which is the corner sum over four.
        let sumX = voidCorners.reduce(zero) { Exact.sum($0, $1.x) }
        let sumZ = voidCorners.reduce(zero) { Exact.sum($0, $1.z) }
        let centroid = Point(x: sumX, z: sumZ, w: s(4))
        var lines: [Line] = []
        for index in voidCorners.indices {
            let p = voidCorners[index]
            let q = voidCorners[(index + 1) % voidCorners.count]
            let dx = Exact.difference(q.x, p.x)
            let dz = Exact.difference(q.z, p.z)
            let side = Line(
                a: Exact.negated(dz),
                b: dx,
                c: Exact.difference(Exact.product(dz, p.x), Exact.product(dx, p.z))
            )
            lines.append(Exact.sign(side.value(centroid)) < 0 ? side.negated : side)
        }
        // The neighbor's boundaries in its own frame, each as `p * u + q * v - r >= 0`. Here `(u, v)` is the exact inverse of the
        // frame matrix `[along left]` applied to `W - origin`, the same map `localPoint` uses. A transpose is not that inverse
        // for the rounded stored frame. The faces are `v = +h` and `v = -h`. The start cut keeps `u >= offset + slope * v`, and
        // the end cut keeps `u <= offset + slope * v`.
        let half = s(frame.halfThickness)
        let startCut = frame.startCut
        let endCut = frame.endCut
        let boundaries: [(p: Expansion, q: Expansion, r: Expansion)] = [
            (zero, one, Exact.negated(half)),
            (zero, Exact.negated(one), Exact.negated(half)),
            (one, Exact.negated(s(startCut.slope)), s(startCut.offset)),
            (Exact.negated(one), s(endCut.slope), Exact.negated(s(endCut.offset)))
        ]
        // With `det = along.x left.z - left.x along.z`, `u = (left.z dx - left.x dz) / det` and `v = (along.x dz - along.z dx) / det`
        // for `d = W - origin`. So `det (p u + q v - r) = ax dx + az dz - r det` with `ax = p left.z - q along.z` and
        // `az = q along.x - p left.x`. That is a world line `ax x + az z + c = 0` with `c = -(ax origin.x + az origin.z) - r det`.
        // Its kept side flips when `det` is negative.
        let alongX = s(frame.along.x)
        let alongZ = s(frame.along.z)
        let leftX = s(frame.left.x)
        let leftZ = s(frame.left.z)
        let determinant = Exact.difference(Exact.product(alongX, leftZ), Exact.product(leftX, alongZ))
        let determinantSign = Exact.sign(determinant)
        for boundary in boundaries {
            let ax = Exact.difference(Exact.product(boundary.p, leftZ), Exact.product(boundary.q, alongZ))
            let az = Exact.difference(Exact.product(boundary.q, alongX), Exact.product(boundary.p, leftX))
            let originTerm = Exact.sum(Exact.product(ax, s(frame.origin.x)), Exact.product(az, s(frame.origin.z)))
            let line = Line(a: ax, b: az, c: Exact.difference(Exact.negated(originTerm), Exact.product(boundary.r, determinant)))
            lines.append(determinantSign < 0 ? line.negated : line)
        }
        var candidates: [Point] = []
        for i in lines.indices {
            for j in lines.indices where j > i {
                let p = lines[i]
                let q = lines[j]
                // The crossing of two lines is their cross product, with denominator `a1 b2 - b1 a2`.
                let w = Exact.difference(Exact.product(p.a, q.b), Exact.product(p.b, q.a))
                guard Exact.sign(w) != 0 else { continue }
                let x = Exact.difference(Exact.product(p.b, q.c), Exact.product(p.c, q.b))
                let z = Exact.difference(Exact.product(p.c, q.a), Exact.product(p.a, q.c))
                let crossing = Exact.sign(w) < 0
                    ? Point(x: Exact.negated(x), z: Exact.negated(z), w: Exact.negated(w))
                    : Point(x: x, z: z, w: w)
                guard lines.allSatisfy({ Exact.sign($0.value(crossing)) >= 0 }) else { continue }
                candidates.append(crossing)
            }
        }
        return RoomWallExactSign.convexHull(candidates.map { localPoint($0, in: frame) })
    }

    /// Twice the signed area of a polygon of exact homogeneous corners, as the fraction `numerator / denominator`. The shoelace
    /// term of corners `p` and `q` is `(p.x q.z - q.x p.z) / (p.w q.w)`, and the terms are summed over a common denominator.
    static func twiceArea(_ corners: [Point]) -> (numerator: Expansion, denominator: Expansion) {
        var numerator: Expansion = []
        var denominator = Exact.expansion(1)
        for index in corners.indices {
            let p = corners[index]
            let q = corners[(index + 1) % corners.count]
            let term = Exact.difference(Exact.product(p.x, q.z), Exact.product(q.x, p.z))
            let termDenominator = Exact.product(p.w, q.w)
            numerator = Exact.sum(Exact.product(numerator, termDenominator), Exact.product(term, denominator))
            denominator = Exact.product(denominator, termDenominator)
        }
        return (numerator, denominator)
    }

    /// The sign of `area - value`, decided exactly, for the area of an exact polygon. Zero means the area is exactly `value`.
    static func compareArea(_ corners: [Point], to value: Double) -> Int {
        let twice = twiceArea(corners)
        let magnitudeNumerator = Exact.product(twice.numerator, Exact.expansion(Double(Exact.sign(twice.numerator))))
        let magnitudeDenominator = Exact.product(twice.denominator, Exact.expansion(Double(Exact.sign(twice.denominator))))
        let difference = Exact.difference(magnitudeNumerator, Exact.product(Exact.expansion(2 * value), magnitudeDenominator))
        return Exact.sign(difference)
    }

    /// True when the exact polygon has positive area. It is decided by orientation predicates, which stay shallow enough to
    /// be exact at every shortfall, unlike the deep products of a shoelace over stored clip corners.
    static func hasPositiveArea(_ corners: [Point]) -> Bool {
        RoomWallExactSign.hasPositiveArea(corners)
    }

    /// True when two exact convex polygons enclose the same region: each corner of either lies in the other. Their corners
    /// then agree up to collinear points on edges, so they have the same exact area.
    static func sameRegion(_ first: [Point], _ second: [Point]) -> Bool {
        hasPositiveArea(first) && hasPositiveArea(second)
            && first.allSatisfy { contains(second, $0) }
            && second.allSatisfy { contains(first, $0) }
    }

    /// True when `point` lies in the closed convex polygon `polygon`, whichever way the polygon winds.
    static func contains(_ polygon: [Point], _ point: Point) -> Bool {
        guard let sense = winding(polygon) else { return false }
        for index in polygon.indices {
            let a = polygon[index]
            let b = polygon[(index + 1) % polygon.count]
            guard !RoomWallExactSign.coincides(a, b) else { continue }
            if RoomWallExactSign.orientation(a, b, point) * sense < 0 {
                return false
            }
        }
        return true
    }

    /// The winding of a convex polygon, from its first non-collinear triple in cyclic order: `+1` counterclockwise, `-1`
    /// clockwise, or `nil` when it has no area.
    private static func winding(_ polygon: [Point]) -> Int? {
        guard polygon.count >= 3 else { return nil }
        for i in 1..<polygon.count {
            for j in (i + 1)..<polygon.count {
                let sense = RoomWallExactSign.orientation(polygon[0], polygon[i], polygon[j])
                if sense != 0 {
                    return sense
                }
            }
        }
        return nil
    }

    /// True when a triangle with exact homogeneous corners has area exactly `shortfall^2 / 2`. Twice the signed area is
    /// `S / W`, where `W` is the product of the three w and `S` is the sum of each cross product times the opposite w.
    /// Then `S - d^2 W = 0` (or `S + d^2 W = 0` for the opposite orientation) is the exact equality, with no rounding.
    static func exactlyHalfSquare(_ corners: [Point], shortfall d: Double) -> Bool {
        guard corners.count == 3 else { return false }
        let a = corners[0]
        let b = corners[1]
        let c = corners[2]
        func cross(_ p: Point, _ q: Point) -> Expansion {
            Exact.difference(Exact.product(p.x, q.z), Exact.product(q.x, p.z))
        }
        let numerator = Exact.sum(
            Exact.sum(Exact.product(cross(a, b), c.w), Exact.product(cross(b, c), a.w)),
            Exact.product(cross(c, a), b.w)
        )
        let denominator = Exact.product(Exact.product(a.w, b.w), c.w)
        guard Exact.sign(denominator) != 0 else { return false }
        let square = Exact.product(Exact.product(s(d), s(d)), denominator)
        return Exact.sign(Exact.difference(numerator, square)) == 0 || Exact.sign(Exact.sum(numerator, square)) == 0
    }

    /// The plan point of an exact corner, rounded once per coordinate.
    static func planPoint(_ point: Point) -> SIMD2<Double> {
        SIMD2(RoomWallExactSign.roundedQuotient(point.x, point.w), RoomWallExactSign.roundedQuotient(point.z, point.w))
    }

    /// The exact expansion of one stored double.
    private static func s(_ value: Double) -> Expansion {
        Exact.expansion(value)
    }

    /// The exact world (x, z) of the frame point `(u, v)`, from the stored origin, along, and left of `frame`.
    private static func world(u: Expansion, v: Expansion, in frame: RoomWallPlacement) -> (x: Expansion, z: Expansion) {
        (
            x: Exact.sum(Exact.sum(s(frame.origin.x), Exact.product(s(frame.along.x), u)), Exact.product(s(frame.left.x), v)),
            z: Exact.sum(Exact.sum(s(frame.origin.z), Exact.product(s(frame.along.z), u)), Exact.product(s(frame.left.z), v))
        )
    }

    /// The homogeneous frame coordinates of a homogeneous world point, by the exact inverse of the frame matrix `[along left]`.
    /// With `d = W - origin` and `det = along.x left.z - left.x along.z`, the coordinates are `u = (left.z d.x - left.x d.z) / det`
    /// and `v = (along.x d.z - along.z d.x) / det`. The homogeneous form multiplies `det` by `p.w`, so it is exact for any `w`.
    private static func localPoint(_ p: Point, in frame: RoomWallPlacement) -> Point {
        let dx = Exact.difference(p.x, Exact.product(s(frame.origin.x), p.w))
        let dz = Exact.difference(p.z, Exact.product(s(frame.origin.z), p.w))
        let along = (x: s(frame.along.x), z: s(frame.along.z))
        let left = (x: s(frame.left.x), z: s(frame.left.z))
        let determinant = Exact.difference(Exact.product(along.x, left.z), Exact.product(left.x, along.z))
        return Point(
            x: Exact.difference(Exact.product(left.z, dx), Exact.product(left.x, dz)),
            z: Exact.difference(Exact.product(along.x, dz), Exact.product(along.z, dx)),
            w: Exact.product(determinant, p.w)
        )
    }

    /// The outline of a placement as exact half-planes `nx * u + nz * v >= c` in its own frame. They are the two faces and the
    /// start and end cuts with their kept sides, `u >= offset + slope * v` and `u <= offset + slope * v`.
    private static func outline(of frame: RoomWallPlacement) -> [(nx: Expansion, nz: Expansion, c: Expansion)] {
        let start = frame.startCut
        let end = frame.endCut
        return [
            (nx: s(0), nz: s(1), c: s(-frame.halfThickness)),
            (nx: s(0), nz: s(-1), c: s(-frame.halfThickness)),
            (nx: s(1), nz: s(-start.slope), c: s(start.offset)),
            (nx: s(-1), nz: s(end.slope), c: s(-end.offset))
        ]
    }

    /// Sutherland-Hodgman clip of a homogeneous polygon by `nx * x + nz * z >= c`, decided exactly.
    private static func clipExact(
        _ polygon: [Point],
        normalX: Expansion,
        normalZ: Expansion,
        offset: Expansion
    ) -> [Point] {
        // The plane function is linear in homogeneous coordinates, and its real sign is its sign times the sign of w.
        func g(_ p: Point) -> Expansion {
            Exact.difference(Exact.sum(Exact.product(normalX, p.x), Exact.product(normalZ, p.z)), Exact.product(offset, p.w))
        }
        var output: [Point] = []
        for index in polygon.indices {
            let a = polygon[index]
            let b = polygon[(index + 1) % polygon.count]
            let ga = g(a)
            let gb = g(b)
            let sideA = Exact.sign(ga) * Exact.sign(a.w)
            let sideB = Exact.sign(gb) * Exact.sign(b.w)
            if sideA >= 0 {
                output.append(a)
            }
            if sideA * sideB < 0 {
                output.append(Point(
                    x: Exact.difference(Exact.product(gb, a.x), Exact.product(ga, b.x)),
                    z: Exact.difference(Exact.product(gb, a.z), Exact.product(ga, b.z)),
                    w: Exact.difference(Exact.product(gb, a.w), Exact.product(ga, b.w))
                ))
            }
        }
        return output.indices.compactMap { index -> Point? in
            let next = output[(index + 1) % output.count]
            return RoomWallExactSign.coincides(output[index], next) && output.count > 1 ? nil : output[index]
        }
    }
}
