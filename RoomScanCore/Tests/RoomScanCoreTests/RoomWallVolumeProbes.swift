import Foundation
import XCTest
@testable import RoomScanCore

/// Probes for closed wall volumes. Occupancy is ray parity against the generated triangles, tested
/// along two unrelated directions. A point whose two answers disagree is ambiguous, which means a
/// ray grazed an edge, and it counts as a failure. Expected values come from declared wall and
/// opening dimensions and from the declared miter planes, never from the generator's vertex lists.
enum RoomWallVolumeProbes {
    /// A declared opening in meters: offset from the start node, width, sill, and head above the base.
    struct Opening: Equatable {
        let offset: Double
        let width: Double
        let sill: Double
        let head: Double
    }

    /// Wall-local coordinates. `u` runs along the centerline from the start node, `v` runs across the
    /// thickness toward the left face, and `h` runs up from the base elevation. The wall outline is the
    /// set of `(u, v)` where every half-plane `normal . (u, v) >= offset` holds.
    struct Frame {
        let origin: SIMD3<Double>
        let along: SIMD3<Double>
        let left: SIMD3<Double>
        let thickness: Double
        let height: Double
        let planes: [(normal: SIMD2<Double>, offset: Double)]

        /// `startKeep` and `endKeep` are the world normals of the miter planes at each node. The wall
        /// keeps the side that `normal` points into. A nil normal is a square end at the node.
        init(
            start: RoomArchitecturalPlanPoint,
            end: RoomArchitecturalPlanPoint,
            baseElevation: Double,
            height: Double,
            thickness: Double,
            startKeep: SIMD3<Double>? = nil,
            endKeep: SIMD3<Double>? = nil
        ) {
            let dx = end.x - start.x
            let dz = end.z - start.z
            let length = (dx * dx + dz * dz).squareRoot()
            origin = SIMD3<Double>(start.x, baseElevation, start.z)
            along = SIMD3<Double>(dx / length, 0, dz / length)
            // The left normal of (dx, dz) is (-dz, dx), the convention Core uses for wall sides.
            left = SIMD3<Double>(-dz / length, 0, dx / length)
            self.thickness = thickness
            self.height = height
            let half = thickness / 2
            var planes: [(normal: SIMD2<Double>, offset: Double)] = [
                (SIMD2<Double>(0, 1), -half),
                (SIMD2<Double>(0, -1), -half)
            ]
            if let keep = startKeep {
                planes.append((Frame.plan(keep, along: SIMD3<Double>(dx / length, 0, dz / length), left: SIMD3<Double>(-dz / length, 0, dx / length)), 0))
            } else {
                planes.append((SIMD2<Double>(1, 0), 0))
            }
            if let keep = endKeep {
                let normal = Frame.plan(keep, along: SIMD3<Double>(dx / length, 0, dz / length), left: SIMD3<Double>(-dz / length, 0, dx / length))
                planes.append((normal, normal.x * length))
            } else {
                planes.append((SIMD2<Double>(-1, 0), -length))
            }
            self.planes = planes
        }

        private static func plan(_ normal: SIMD3<Double>, along: SIMD3<Double>, left: SIMD3<Double>) -> SIMD2<Double> {
            SIMD2<Double>(RoomWallVolumeProbes.dot(normal, along), RoomWallVolumeProbes.dot(normal, left))
        }

        func point(u: Double, v: Double, h: Double) -> SIMD3<Double> {
            origin + along * u + left * v + SIMD3<Double>(0, 1, 0) * h
        }

        /// Wall-local coordinates of a world point: along, across, and height above the base.
        func local(_ world: SIMD3<Double>) -> SIMD3<Double> {
            let offset = world - origin
            return SIMD3<Double>(
                RoomWallVolumeProbes.dot(offset, along),
                RoomWallVolumeProbes.dot(offset, left),
                world.y - origin.y
            )
        }

        /// True when a plan point is inside the outline, on or within the half-planes.
        func containsPlan(u: Double, v: Double) -> Bool {
            planes.allSatisfy { RoomWallVolumeProbes.dot($0.normal, SIMD2<Double>(u, v)) - $0.offset >= 0 }
        }

        /// The outline in `(u, v)`, clipped from a square much larger than any wall.
        var outline: [SIMD2<Double>] {
            let square: [SIMD2<Double>] = [SIMD2(-100, -100), SIMD2(100, -100), SIMD2(100, 100), SIMD2(-100, 100)]
            return planes.reduce(square) { RoomWallVolumeProbes.clip($0, normal: $1.normal, offset: $1.offset) }
        }

        /// Smallest and largest `u` of the outline.
        var uRange: (lower: Double, upper: Double) {
            RoomWallVolumeProbes.bounds(outline.map(\.x))
        }
    }

    /// A convex plan outline in `(u, v)` and a height range that a declared opening removes.
    struct Box: Equatable {
        let plan: [SIMD2<Double>]
        let h0: Double
        let h1: Double

        /// A hosted opening on its own wall: the full thickness between its sill and head.
        static func hosted(_ opening: Opening, thickness: Double) -> Box {
            Box(
                plan: [
                    SIMD2(opening.offset, -thickness / 2),
                    SIMD2(opening.offset + opening.width, -thickness / 2),
                    SIMD2(opening.offset + opening.width, thickness / 2),
                    SIMD2(opening.offset, thickness / 2)
                ],
                h0: opening.sill,
                h1: opening.head
            )
        }

        /// The box that an opening on `host` removes, measured in `frame`. The four plan corners of
        /// the host's opening are projected into the frame and ordered counterclockwise.
        static func projected(_ opening: Opening, host: Frame, into frame: Frame) -> Box {
            var corners: [SIMD3<Double>] = []
            for u in [opening.offset, opening.offset + opening.width] {
                for v in [-host.thickness / 2, host.thickness / 2] {
                    corners.append(frame.local(host.point(u: u, v: v, h: 0)))
                }
            }
            let plan = corners.map { SIMD2<Double>($0.x, $0.y) }
            let center = plan.reduce(SIMD2<Double>.zero, +) / Double(plan.count)
            let ordered = plan.sorted { atan2($0.y - center.y, $0.x - center.x) < atan2($1.y - center.y, $1.x - center.x) }
            let bottom = frame.local(host.point(u: opening.offset, v: 0, h: opening.sill)).z
            let top = frame.local(host.point(u: opening.offset, v: 0, h: opening.head)).z
            return Box(plan: ordered, h0: bottom, h1: top)
        }

        /// Strictly inside the box, so points on a face are never classified.
        func contains(u: Double, v: Double, h: Double) -> Bool {
            h > h0 && h < h1 && plan.indices.allSatisfy { index in
                let a = plan[index]
                let b = plan[(index + 1) % plan.count]
                return RoomWallVolumeProbes.cross(b - a, SIMD2<Double>(u, v) - a) > 0
            }
        }

        /// The box clipped to the wall outline and to the wall's height.
        func clipped(to frame: Frame) -> (plan: [SIMD2<Double>], height: Double) {
            let plan = frame.planes.reduce(self.plan) { RoomWallVolumeProbes.clip($0, normal: $1.normal, offset: $1.offset) }
            let height = max(0, min(h1, frame.height) - max(h0, 0))
            return (plan, height)
        }

    }

    /// Local bounds of a mesh in wall coordinates.
    struct Extents: Equatable {
        var uMin = Double.infinity
        var uMax = -Double.infinity
        var vMin = Double.infinity
        var vMax = -Double.infinity
        var hMin = Double.infinity
        var hMax = -Double.infinity
    }

    /// Coordinates where occupancy changes along a probe line, and how many probes were ambiguous.
    struct Line {
        let coordinates: [Double]
        let ambiguousProbes: Int
    }

    private static let directions: [SIMD3<Double>] = [
        normalized(SIMD3<Double>(0.61, 0.37, 0.70)),
        normalized(SIMD3<Double>(-0.33, 0.81, -0.48))
    ]

    static func normalized(_ vector: SIMD3<Double>) -> SIMD3<Double> {
        vector * (1 / dot(vector, vector).squareRoot())
    }

    static func dot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double {
        (a * b).sum()
    }

    static func dot(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double {
        (a * b).sum()
    }

    static func cross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
        SIMD3<Double>(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
    }

    static func cross(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double {
        a.x * b.y - a.y * b.x
    }

    /// The smallest and largest value in a non-empty list.
    static func bounds(_ values: [Double]) -> (lower: Double, upper: Double) {
        values.reduce((Double.infinity, -Double.infinity)) { (min($0.0, $1), max($0.1, $1)) }
    }

    /// Area of a polygon, positive for counterclockwise corners.
    static func area(_ polygon: [SIMD2<Double>]) -> Double {
        guard polygon.count >= 3 else { return 0 }
        var twice = 0.0
        for index in polygon.indices {
            let a = polygon[index]
            let b = polygon[(index + 1) % polygon.count]
            twice += a.x * b.y - b.x * a.y
        }
        return abs(twice) / 2
    }

    /// Volume of the union of the boxes inside the wall. Each height slab takes the union area of the
    /// boxes active in it, so a region that two boxes both remove counts once.
    static func unionVolume(_ boxes: [Box], frame: Frame) -> Double {
        let levels = ([0, frame.height] + boxes.flatMap { [$0.h0, $0.h1] })
            .map { min(max($0, 0), frame.height) }
            .sorted()
        var volume = 0.0
        for (lower, upper) in zip(levels, levels.dropFirst()) where upper - lower > 1e-12 {
            let middle = (lower + upper) / 2
            let plans = boxes
                .filter { $0.h0 < middle && middle < $0.h1 }
                .map { $0.clipped(to: frame).plan }
            volume += unionArea(plans) * (upper - lower)
        }
        return volume
    }

    /// Area of the union of convex counterclockwise polygons, by inclusion-exclusion.
    static func unionArea(_ polygons: [[SIMD2<Double>]]) -> Double {
        guard !polygons.isEmpty else { return 0 }
        var total = 0.0
        for mask in 1..<(1 << polygons.count) {
            var common: [SIMD2<Double>]? = nil
            var members = 0
            for index in polygons.indices where mask & (1 << index) != 0 {
                members += 1
                common = common.map { intersection($0, polygons[index]) } ?? polygons[index]
            }
            let sign: Double = members % 2 == 1 ? 1 : -1
            total += sign * area(common ?? [])
        }
        return total
    }

    /// Sutherland-Hodgman clip of a polygon to the half-plane `normal . p >= offset`.
    static func clip(_ polygon: [SIMD2<Double>], normal: SIMD2<Double>, offset: Double) -> [SIMD2<Double>] {
        var output: [SIMD2<Double>] = []
        for index in polygon.indices {
            let a = polygon[index]
            let b = polygon[(index + 1) % polygon.count]
            let da = dot(normal, a) - offset
            let db = dot(normal, b) - offset
            if da >= 0 { output.append(a) }
            if (da >= 0) != (db >= 0) {
                output.append(a + (b - a) * (da / (da - db)))
            }
        }
        return output
    }

    /// Intersection of two convex counterclockwise polygons.
    static func intersection(_ a: [SIMD2<Double>], _ b: [SIMD2<Double>]) -> [SIMD2<Double>] {
        guard !a.isEmpty, !b.isEmpty else { return [] }
        return b.indices.reduce(a) { current, index in
            let p = b[index]
            let q = b[(index + 1) % b.count]
            let direction = q - p
            let normal = SIMD2<Double>(-direction.y, direction.x)
            return clip(current, normal: normal, offset: dot(normal, p))
        }
    }

    /// The `u` values where a polygon's boundary crosses the line `v`, without duplicates.
    static func crossings(_ polygon: [SIMD2<Double>], atV v: Double) -> [Double] {
        var values: [Double] = []
        for index in polygon.indices {
            let a = polygon[index]
            let b = polygon[(index + 1) % polygon.count]
            guard a.y != b.y, (a.y - v) * (b.y - v) <= 0 else { continue }
            let u = a.x + (v - a.y) * (b.x - a.x) / (b.y - a.y)
            if !values.contains(where: { abs($0 - u) < 1e-12 }) {
                values.append(u)
            }
        }
        return values
    }

    /// Number of mesh triangles that a ray from `origin` crosses for t > 0, decided exactly. A triangle is crossed when
    /// the ray line passes through its interior, which the signs of three Pluecker side products decide, and when the
    /// crossing lies ahead of the origin, which an exact plane sign decides. A side product that lies clear of its rounding
    /// bound takes its sign from doubles, and exact expansions decide the rest. Nil when a side or plane sign is exactly
    /// zero: the ray then meets an edge, a vertex, or a plane, and the count is not decided. No determinant cutoff is used.
    static func hitCount(from origin: SIMD3<Double>, along direction: SIMD3<Double>, in mesh: RoomNeutralMesh) -> Int? {
        typealias Exact = RoomClearanceExactArithmetic
        let moment = vectorCross(origin, direction)
        let originScale = vectorLength(origin) * vectorLength(direction)
        let directionLength = vectorLength(direction)
        func side(_ p: SIMD3<Double>, _ q: SIMD3<Double>) -> Int {
            let edge = q - p
            let value = vectorDot(direction, vectorCross(p, q)) + vectorDot(edge, moment)
            let bound = 1e-13 * (directionLength * vectorLength(p) * vectorLength(q) + vectorLength(edge) * originScale)
            if value > bound { return 1 }
            if value < -bound { return -1 }
            return exactSide(p, q, origin: origin, direction: direction)
        }
        var count = 0
        var index = 0
        while index + 2 < mesh.indices.count {
            let a = mesh.positions[Int(mesh.indices[index])]
            let b = mesh.positions[Int(mesh.indices[index + 1])]
            let c = mesh.positions[Int(mesh.indices[index + 2])]
            index += 3
            let ab = side(a, b)
            let bc = side(b, c)
            let ca = side(c, a)
            let positive = ab > 0 || bc > 0 || ca > 0
            let negative = ab < 0 || bc < 0 || ca < 0
            if positive && negative { continue }
            if ab == 0 || bc == 0 || ca == 0 { return nil }
            let va = ExactVector(a)
            let normal = (ExactVector(b) - va).cross(ExactVector(c) - va)
            let facing = Exact.sign(normal.dot(ExactVector(direction)))
            let planeSide = Exact.sign(normal.dot(va - ExactVector(origin)))
            guard facing != 0, planeSide != 0 else { return nil }
            if facing == planeSide { count += 1 }
        }
        return count
    }

    /// The exact sign of the Pluecker side product of the ray line against the directed edge from `p` to `q`.
    private static func exactSide(_ p: SIMD3<Double>, _ q: SIMD3<Double>, origin: SIMD3<Double>, direction: SIMD3<Double>) -> Int {
        typealias Exact = RoomClearanceExactArithmetic
        let ray = ExactVector(direction)
        let moment = ExactVector(origin).cross(ray)
        let start = ExactVector(p)
        let end = ExactVector(q)
        return Exact.sign(Exact.sum(ray.dot(start.cross(end)), (end - start).dot(moment)))
    }

    private static func vectorDot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double {
        (a * b).sum()
    }

    private static func vectorCross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
        SIMD3<Double>(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
    }

    private static func vectorLength(_ a: SIMD3<Double>) -> Double {
        vectorDot(a, a).squareRoot()
    }

    /// True or false when both directions decide the same parity. Nil when either direction is undecided or they disagree.
    static func occupancy(_ point: SIMD3<Double>, in mesh: RoomNeutralMesh) -> Bool? {
        let parities = directions.map { hitCount(from: point, along: $0, in: mesh).map { $0 % 2 == 1 } }
        guard let first = parities[0], parities[1] == first else { return nil }
        return first
    }

    /// Exact three-vectors, so the side and plane signs above never round.
    private struct ExactVector {
        typealias Exact = RoomClearanceExactArithmetic

        let x: Exact.Expansion
        let y: Exact.Expansion
        let z: Exact.Expansion

        init(_ vector: SIMD3<Double>) {
            x = Exact.expansion(vector.x)
            y = Exact.expansion(vector.y)
            z = Exact.expansion(vector.z)
        }

        init(x: Exact.Expansion, y: Exact.Expansion, z: Exact.Expansion) {
            self.x = x
            self.y = y
            self.z = z
        }

        static func - (lhs: ExactVector, rhs: ExactVector) -> ExactVector {
            ExactVector(
                x: Exact.difference(lhs.x, rhs.x),
                y: Exact.difference(lhs.y, rhs.y),
                z: Exact.difference(lhs.z, rhs.z)
            )
        }

        func cross(_ other: ExactVector) -> ExactVector {
            ExactVector(
                x: Exact.difference(Exact.product(y, other.z), Exact.product(z, other.y)),
                y: Exact.difference(Exact.product(z, other.x), Exact.product(x, other.z)),
                z: Exact.difference(Exact.product(x, other.y), Exact.product(y, other.x))
            )
        }

        func dot(_ other: ExactVector) -> Exact.Expansion {
            Exact.sum(Exact.sum(Exact.product(x, other.x), Exact.product(y, other.y)), Exact.product(z, other.z))
        }
    }

    /// Coordinates where occupancy changes along the line from `lower` to `upper`, each bisected to
    /// about 1e-11 m. `point` maps a coordinate to a world point. The grid is `samples` evenly spaced
    /// points, plus each coordinate in `refinements`, so a feature narrower than one grid step still shows.
    static func lineTransitions(
        from lower: Double,
        to upper: Double,
        samples: Int = 320,
        refinements: [Double] = [],
        at point: (Double) -> SIMD3<Double>,
        in mesh: RoomNeutralMesh
    ) -> Line {
        var ambiguous = 0
        func occupied(_ parameter: Double) -> Bool {
            if let answer = RoomWallVolumeProbes.occupancy(point(lower + parameter * (upper - lower)), in: mesh) {
                return answer
            }
            ambiguous += 1
            return false
        }
        let denominator: Double = Double(samples) + 0.1234
        var parameters: [Double] = (1...samples).map { (Double($0) + 0.1234) / denominator }
        let span: Double = upper - lower
        let extra: [Double] = refinements.map { ($0 - lower) / span }
        parameters += extra.filter { $0 > 0 && $0 < 1 }
        parameters.sort()
        var coordinates: [Double] = []
        var previous = 0.0
        var previousState = occupied(0)
        for parameter in parameters {
            let state = occupied(parameter)
            if state != previousState {
                var low = previous
                var high = parameter
                for _ in 0..<30 {
                    let middle = (low + high) / 2
                    if occupied(middle) == previousState {
                        low = middle
                    } else {
                        high = middle
                    }
                }
                coordinates.append(lower + (low + high) / 2 * (upper - lower))
            }
            previous = parameter
            previousState = state
        }
        return Line(coordinates: coordinates, ambiguousProbes: ambiguous)
    }

    /// Declared solidity: inside the wall outline and height, and outside every declared box.
    static func declaredSolid(u: Double, v: Double, h: Double, frame: Frame, boxes: [Box]) -> Bool {
        let inWall = frame.containsPlan(u: u, v: v) && h >= 0 && h <= frame.height
        return inWall && !boxes.contains { $0.contains(u: u, v: v, h: h) }
    }

    /// Coordinates where a declared state changes, given every candidate boundary. Each interval is
    /// classified at its midpoint, with one meter of margin beyond the outermost boundaries.
    static func expectedChanges(_ boundaries: [Double], state: (Double) -> Bool) -> [Double] {
        var unique: [Double] = []
        for value in boundaries.sorted() {
            if let last = unique.last, value - last <= 1e-12 { continue }
            unique.append(value)
        }
        var changes: [Double] = []
        for (index, boundary) in unique.enumerated() {
            let before = index == 0 ? boundary - 1 : (unique[index - 1] + boundary) / 2
            let after = index == unique.count - 1 ? boundary + 1 : (boundary + unique[index + 1]) / 2
            if state(before) != state(after) {
                changes.append(boundary)
            }
        }
        return changes
    }

    /// Grid samples where occupancy disagrees with the declared solid, including ambiguous answers.
    static func declaredOccupancyMismatches(frame: Frame, boxes: [Box], mesh: RoomNeutralMesh) -> [String] {
        let uSamples = 24
        let hSamples = 12
        let half = frame.thickness / 2
        let vs = [-half + 0.0002, 0.0001234, half - 0.0002, -half - 0.01, half + 0.01]
        let range = frame.uRange
        var mismatches: [String] = []
        for i in 0..<uSamples {
            let u = range.lower + (Double(i) + 0.5137) / Double(uSamples) * (range.upper - range.lower)
            for j in 0..<hSamples {
                let h = (Double(j) + 0.4127) / Double(hSamples) * frame.height
                for v in vs {
                    let declared = declaredSolid(u: u, v: v, h: h, frame: frame, boxes: boxes)
                    let answer = occupancy(frame.point(u: u, v: v, h: h), in: mesh)
                    if answer != declared {
                        mismatches.append("(u: \(u), v: \(v), h: \(h)) occupied: \(String(describing: answer))")
                    }
                }
            }
        }
        return mismatches
    }

    /// A height inside the box that no declared height plane touches, so a probe line at that height
    /// never lies on a face of another opening.
    static func bandHeight(in box: Box, avoiding planes: [Double]) -> Double {
        var height = (box.h0 + box.h1) / 2
        for fraction in [0.5, 0.4637, 0.2713, 0.7291, 0.1309] {
            height = box.h0 + fraction * (box.h1 - box.h0)
            if planes.allSatisfy({ abs($0 - height) > 1e-6 }) { break }
        }
        return height
    }

    /// The midpoint of the widest stretch of the centerline that no box cuts.
    static func solidCenterline(frame: Frame, boxes: [Box]) -> Double {
        let outline = frame.outline
        let boundaries = ([crossings(outline, atV: 0)] + boxes.map { crossings($0.plan, atV: 0) })
            .flatMap { $0 }
            .sorted()
        var best = (middle: (frame.uRange.lower + frame.uRange.upper) / 2, width: -1.0)
        for (a, b) in zip(boundaries, boundaries.dropFirst()) {
            let middle = (a + b) / 2
            let cut = boxes.contains { $0.contains(u: middle, v: 0, h: frame.height / 2) }
            if !cut, frame.containsPlan(u: middle, v: 0), b - a > best.width {
                best = (middle, b - a)
            }
        }
        return best.middle
    }

    static func localExtents(of mesh: RoomNeutralMesh, frame: Frame) -> Extents {
        var extents = Extents()
        for position in mesh.positions {
            let local = frame.local(position)
            extents.uMin = min(extents.uMin, local.x)
            extents.uMax = max(extents.uMax, local.x)
            extents.vMin = min(extents.vMin, local.y)
            extents.vMax = max(extents.vMax, local.y)
            extents.hMin = min(extents.hMin, local.z)
            extents.hMax = max(extents.hMax, local.z)
        }
        return extents
    }
}

extension XCTestCase {
    /// Closed-solid, extent, volume, material-slot, and declared-occupancy checks for one wall volume.
    func assertDeclaredWallVolume(
        _ volume: RoomArchitecturalWallVolume,
        frame: RoomWallVolumeProbes.Frame,
        boxes: [RoomWallVolumeProbes.Box],
        tolerance: Double = 1e-12,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        typealias Probe = RoomWallVolumeProbes
        let mesh = volume.mesh
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        XCTAssertEqual(report.boundaryEdgeCount, 0, "open edges in \(mesh.name)", file: file, line: line)
        XCTAssertEqual(report.nonManifoldEdgeCount, 0, "non-manifold edges in \(mesh.name)", file: file, line: line)
        XCTAssertEqual(report.degenerateTriangleCount, 0, "degenerate triangles in \(mesh.name)", file: file, line: line)
        XCTAssertTrue(report.isOutwardOriented, "inward winding in \(mesh.name)", file: file, line: line)

        // The expected volume is the outline times the height, minus the union of the declared cuts
        // inside it. Neighbor voids can overlap own openings near a corner, so cuts are not summed.
        let removed = Probe.unionVolume(boxes, frame: frame)
        let expectedVolume = Probe.area(frame.outline) * frame.height - removed
        XCTAssertEqual(
            report.signedVolume,
            expectedVolume,
            accuracy: 1e-9 * max(1, abs(expectedVolume)),
            "signed volume of \(mesh.name)",
            file: file,
            line: line
        )

        let extents = Probe.localExtents(of: mesh, frame: frame)
        let half = frame.thickness / 2
        let range = frame.uRange
        XCTAssertEqual(extents.uMin, range.lower, accuracy: tolerance, file: file, line: line)
        XCTAssertEqual(extents.uMax, range.upper, accuracy: tolerance, file: file, line: line)
        XCTAssertEqual(extents.vMin, -half, accuracy: tolerance, file: file, line: line)
        XCTAssertEqual(extents.vMax, half, accuracy: tolerance, file: file, line: line)
        XCTAssertEqual(extents.hMin, 0, accuracy: tolerance, file: file, line: line)
        XCTAssertEqual(extents.hMax, frame.height, accuracy: tolerance, file: file, line: line)

        XCTAssertEqual(volume.slotMaterialIDs.count, RoomArchitecturalWallSlot.allCases.count, file: file, line: line)
        XCTAssertEqual(mesh.submeshes.map(\.materialSlot), [0, 1, 2], file: file, line: line)
        XCTAssertEqual(mesh.submeshes.reduce(0) { $0 + $1.indexCount }, mesh.indices.count, file: file, line: line)
        // Left and right faces sit on the outer faces with matching normals. Every other face is an end,
        // a top or bottom, or a reveal or notch face. A notch face may lie inside the wall with a wall-face
        // normal, so only a face on an outer plane with a wall-face normal is misplaced.
        var misfaced = 0
        for submesh in mesh.submeshes {
            for index in submesh.indexStart..<(submesh.indexStart + submesh.indexCount) {
                let vertex = Int(mesh.indices[index])
                let normal = mesh.normals[vertex]
                let across = Probe.dot(mesh.positions[vertex] - frame.origin, frame.left)
                let facing = Probe.dot(normal, frame.left)
                let unit = abs(Probe.dot(normal, normal) - 1) <= 1e-12
                let placed: Bool
                switch submesh.materialSlot {
                case 0: placed = abs(facing - 1) <= 1e-12 && abs(across - half) <= tolerance
                case 1: placed = abs(facing + 1) <= 1e-12 && abs(across + half) <= tolerance
                default: placed = !(abs(abs(facing) - 1) <= 1e-9 && abs(abs(across) - half) <= 1e-9)
                }
                if !(unit && placed) { misfaced += 1 }
            }
        }
        XCTAssertEqual(misfaced, 0, "faces in the wrong material slot or with bad normals in \(mesh.name)", file: file, line: line)

        let mismatches = Probe.declaredOccupancyMismatches(frame: frame, boxes: boxes, mesh: mesh)
        XCTAssertTrue(
            mismatches.isEmpty,
            "\(mismatches.count) occupancy probes disagree with the declared wall, first: \(mismatches.prefix(3))",
            file: file,
            line: line
        )
    }

    /// Reveal, sill, header, and thickness positions measured by occupancy transitions, compared with
    /// the positions the declared outline and boxes imply. Every box is checked, own openings and
    /// neighbor notches alike.
    func assertMeasuredOpenings(
        _ mesh: RoomNeutralMesh,
        frame: RoomWallVolumeProbes.Frame,
        boxes: [RoomWallVolumeProbes.Box],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        typealias Probe = RoomWallVolumeProbes
        let half = frame.thickness / 2
        let range = frame.uRange
        let upBoundaries = [0.0, frame.height] + boxes.flatMap { [$0.h0, $0.h1] }
        for box in boxes {
            // Probe lines at several depths show each reveal, jamb, and notch edge where the declared
            // solid changes.
            let band = Probe.bandHeight(in: box, avoiding: upBoundaries)
            let boxV = box.plan.map(\.y)
            let midDepth = ((boxV.min() ?? 0) + (boxV.max() ?? 0)) / 2
            for v in [0.0001234, half - 0.0005, -half + 0.0005, midDepth + 0.0000271] {
                let boundaries = Probe.crossings(frame.outline, atV: v).filter { $0 >= range.lower && $0 <= range.upper }
                    + boxes.flatMap { Probe.crossings($0.plan, atV: v) }.filter { $0 >= range.lower && $0 <= range.upper }
                let expected = Probe.expectedChanges(boundaries) { u in
                    Probe.declaredSolid(u: u, v: v, h: band, frame: frame, boxes: boxes)
                }
                // A sample at the middle of each gap between predicted features shows a sliver that is
                // narrower than one grid step, such as the miter wedge beside a jamb near a face.
                let sorted = boundaries.sorted()
                let gaps = zip(sorted, sorted.dropFirst()).map { ($0 + $1) / 2 }
                let measured = Probe.lineTransitions(
                    from: range.lower - 0.05,
                    to: range.upper + 0.05,
                    refinements: gaps,
                    at: { u in frame.point(u: u, v: v, h: band) },
                    in: mesh
                )
                assertCoordinates(measured, expected, "jamb transitions at v \(v)", file: file, line: line)
            }
            // Sill and header lines at the cut's center and a quarter width in.
            let boxU = box.plan.map(\.x)
            let uMin = boxU.min() ?? 0
            let uMax = boxU.max() ?? 0
            // Fractions off the midpoint and quarter points, so no probe lies on a wall end or cut face.
            for u in [uMin + (uMax - uMin) * 0.4637, uMin + (uMax - uMin) * 0.8213] {
                let expected = Probe.expectedChanges(upBoundaries) { h in
                    Probe.declaredSolid(u: u, v: 0.0001234, h: h, frame: frame, boxes: boxes)
                }
                let measured = Probe.lineTransitions(
                    from: -0.05,
                    to: frame.height + 0.05,
                    at: { h in frame.point(u: u, v: 0.0001234, h: h) },
                    in: mesh
                )
                assertCoordinates(measured, expected, "sill and header transitions at u \(u)", file: file, line: line)
            }
        }
        // Thickness through solid wall beside the openings.
        let solidU = Probe.solidCenterline(frame: frame, boxes: boxes)
        let h = frame.height / 2
        let expectedThickness = Probe.expectedChanges([-half, half]) { v in
            Probe.declaredSolid(u: solidU, v: v, h: h, frame: frame, boxes: boxes)
        }
        let measuredThickness = Probe.lineTransitions(
            from: -(half + 0.05),
            to: half + 0.05,
            at: { v in frame.point(u: solidU, v: v, h: h) },
            in: mesh
        )
        assertCoordinates(measuredThickness, expectedThickness, "wall thickness", file: file, line: line)
    }

    /// Compares measured line crossings with expected ones and fails on any ambiguous probe.
    func assertCoordinates(
        _ measured: RoomWallVolumeProbes.Line,
        _ expected: [Double],
        _ label: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(measured.ambiguousProbes, 0, "\(label): ambiguous probes", file: file, line: line)
        XCTAssertEqual(
            measured.coordinates.count,
            expected.count,
            "\(label): measured \(measured.coordinates), expected \(expected)",
            file: file,
            line: line
        )
        for (actual, wanted) in zip(measured.coordinates, expected) {
            XCTAssertEqual(
                actual,
                wanted,
                accuracy: 1e-9,
                "\(label): measured \(measured.coordinates), expected \(expected)",
                file: file,
                line: line
            )
        }
    }

    /// Asserts that a line sees exactly the expected crossings, for the pinned-value tests.
    func assertCoordinates(
        _ measured: [Double],
        _ expected: [Double],
        _ label: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(measured.count, expected.count, "\(label): measured \(measured), expected \(expected)", file: file, line: line)
        for (actual, wanted) in zip(measured, expected) {
            XCTAssertEqual(actual, wanted, accuracy: 1e-9, "\(label): measured \(measured), expected \(expected)", file: file, line: line)
        }
    }
}
