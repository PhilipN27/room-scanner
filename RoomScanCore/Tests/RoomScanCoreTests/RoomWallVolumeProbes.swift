import Foundation
import XCTest
@testable import RoomScanCore

/// Probes for closed wall volumes. Occupancy is ray parity against the generated triangles, tested
/// along two unrelated directions. A point whose two answers disagree is ambiguous, which means a
/// ray grazed an edge, and it counts as a failure. Expected values come from declared wall and
/// opening dimensions, never from the generator's vertex lists.
enum RoomWallVolumeProbes {
    /// A declared opening in meters: offset from the start node, width, sill, and head above the base.
    struct Opening: Equatable {
        let offset: Double
        let width: Double
        let sill: Double
        let head: Double
    }

    /// Wall-local coordinates. `u` runs along the centerline from the start node, `v` runs across the
    /// thickness toward the left face, and `h` runs up from the base elevation.
    struct Frame {
        let origin: SIMD3<Double>
        let along: SIMD3<Double>
        let left: SIMD3<Double>
        let uLower: Double
        let uUpper: Double
        let thickness: Double
        let height: Double

        init(
            start: RoomArchitecturalPlanPoint,
            end: RoomArchitecturalPlanPoint,
            baseElevation: Double,
            height: Double,
            thickness: Double,
            startExtension: Double = 0,
            endExtension: Double = 0
        ) {
            let dx = end.x - start.x
            let dz = end.z - start.z
            let length = (dx * dx + dz * dz).squareRoot()
            origin = SIMD3<Double>(start.x, baseElevation, start.z)
            along = SIMD3<Double>(dx / length, 0, dz / length)
            // The left normal of (dx, dz) is (-dz, dx), the convention Core uses for wall sides.
            left = SIMD3<Double>(-dz / length, 0, dx / length)
            uLower = -startExtension
            uUpper = length + endExtension
            self.thickness = thickness
            self.height = height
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
    }

    /// An axis-aligned box in wall-local coordinates that a declared opening removes from a wall.
    struct Box: Equatable {
        let u0: Double
        let u1: Double
        let v0: Double
        let v1: Double
        let h0: Double
        let h1: Double

        /// A hosted opening on its own wall: the full thickness between its sill and head.
        static func hosted(_ opening: Opening, thickness: Double) -> Box {
            Box(
                u0: opening.offset,
                u1: opening.offset + opening.width,
                v0: -thickness / 2,
                v1: thickness / 2,
                h0: opening.sill,
                h1: opening.head
            )
        }

        /// The box that an opening on `host` removes, measured in `frame`. Nil when the box is not
        /// axis-aligned in `frame`, because these probes model only axis-aligned neighbors.
        static func projected(_ opening: Opening, host: Frame, into frame: Frame) -> Box? {
            var corners: [SIMD3<Double>] = []
            for u in [opening.offset, opening.offset + opening.width] {
                for v in [-host.thickness / 2, host.thickness / 2] {
                    for h in [opening.sill, opening.head] {
                        corners.append(frame.local(host.point(u: u, v: v, h: h)))
                    }
                }
            }
            let (u0, u1) = RoomWallVolumeProbes.bounds(corners.map { $0.x })
            let (v0, v1) = RoomWallVolumeProbes.bounds(corners.map { $0.y })
            let (h0, h1) = RoomWallVolumeProbes.bounds(corners.map { $0.z })
            let lows = [u0, v0, h0]
            let highs = [u1, v1, h1]
            let aligned = corners.allSatisfy { corner in
                let coordinates = [corner.x, corner.y, corner.z]
                return (0..<3).allSatisfy { axis in
                    abs(coordinates[axis] - lows[axis]) < 1e-9 || abs(coordinates[axis] - highs[axis]) < 1e-9
                }
            }
            guard aligned else { return nil }
            return Box(u0: u0, u1: u1, v0: v0, v1: v1, h0: h0, h1: h1)
        }

        /// Strictly inside the box, so points on a face are never classified.
        func contains(u: Double, v: Double, h: Double) -> Bool {
            u > u0 && u < u1 && v > v0 && v < v1 && h > h0 && h < h1
        }

        /// The part of this box inside the wall's own box.
        func clipped(to frame: Frame) -> Box {
            Box(
                u0: max(u0, frame.uLower),
                u1: min(u1, frame.uUpper),
                v0: max(v0, -frame.thickness / 2),
                v1: min(v1, frame.thickness / 2),
                h0: max(h0, 0),
                h1: min(h1, frame.height)
            )
        }

        /// Volume of a box that has been clipped to its wall.
        var clippedVolume: Double {
            max(0, u1 - u0) * max(0, v1 - v0) * max(0, h1 - h0)
        }

        /// True when the two boxes share a region of positive volume.
        func overlaps(_ other: Box) -> Bool {
            min(u1, other.u1) - max(u0, other.u0) > 1e-12
                && min(v1, other.v1) - max(v0, other.v0) > 1e-12
                && min(h1, other.h1) - max(h0, other.h0) > 1e-12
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

    static func cross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
        SIMD3<Double>(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
    }

    /// The smallest and largest value in a non-empty list.
    static func bounds(_ values: [Double]) -> (Double, Double) {
        values.reduce((Double.infinity, -Double.infinity)) { (min($0.0, $1), max($0.1, $1)) }
    }

    /// Number of mesh triangles a ray from `origin` crosses for t > 0 (Moller-Trumbore).
    static func hitCount(from origin: SIMD3<Double>, along direction: SIMD3<Double>, in mesh: RoomNeutralMesh) -> Int {
        var count = 0
        var index = 0
        while index + 2 < mesh.indices.count {
            let a = mesh.positions[Int(mesh.indices[index])]
            let b = mesh.positions[Int(mesh.indices[index + 1])]
            let c = mesh.positions[Int(mesh.indices[index + 2])]
            index += 3
            let edge1 = b - a
            let edge2 = c - a
            let p = cross(direction, edge2)
            let determinant = dot(edge1, p)
            guard abs(determinant) > 1e-14 else { continue }
            let inverse = 1 / determinant
            let s = origin - a
            let barycentricU = dot(s, p) * inverse
            guard barycentricU >= 0, barycentricU <= 1 else { continue }
            let q = cross(s, edge1)
            let barycentricV = dot(direction, q) * inverse
            guard barycentricV >= 0, barycentricU + barycentricV <= 1 else { continue }
            // A point can sit a few 1e-13 m from a face after bisection, so the test is t > 0, not t > eps.
            if dot(edge2, q) * inverse > 0 { count += 1 }
        }
        return count
    }

    /// True or false when both directions agree, nil when they disagree.
    static func occupancy(_ point: SIMD3<Double>, in mesh: RoomNeutralMesh) -> Bool? {
        let parities = directions.map { hitCount(from: point, along: $0, in: mesh) % 2 == 1 }
        return parities[0] == parities[1] ? parities[0] : nil
    }

    /// Coordinates where occupancy changes along the line from `lower` to `upper`, each bisected to
    /// about 1e-11 m. `point` maps a coordinate to a world point.
    static func lineTransitions(
        from lower: Double,
        to upper: Double,
        samples: Int = 320,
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
        var coordinates: [Double] = []
        var previous = 0.0
        var previousState = occupied(0)
        for index in 1...samples {
            let parameter = (Double(index) + 0.1234) / (Double(samples) + 0.1234)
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

    /// Declared solidity: inside the wall box and outside every declared box.
    static func declaredSolid(u: Double, v: Double, h: Double, frame: Frame, boxes: [Box]) -> Bool {
        let inWall = u >= frame.uLower && u <= frame.uUpper && abs(v) <= frame.thickness / 2
            && h >= 0 && h <= frame.height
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
        var mismatches: [String] = []
        for i in 0..<uSamples {
            let u = frame.uLower + (Double(i) + 0.5137) / Double(uSamples) * (frame.uUpper - frame.uLower)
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

    /// The midpoint of the widest stretch of centerline that no box cuts at any height or depth.
    static func solidCenterline(frame: Frame, boxes: [Box]) -> Double {
        let boundaries = ([frame.uLower, frame.uUpper] + boxes.flatMap { (box: Box) -> [Double] in [box.u0, box.u1] })
            .filter { $0 >= frame.uLower && $0 <= frame.uUpper }
            .sorted()
        var best = (middle: (frame.uLower + frame.uUpper) / 2, width: -1.0)
        for (a, b) in zip(boundaries, boundaries.dropFirst()) {
            let middle = (a + b) / 2
            let cut = boxes.contains { middle > $0.u0 && middle < $0.u1 }
            if !cut, b - a > best.width {
                best = (middle, b - a)
            }
        }
        return best.middle
    }

    static func localExtents(of mesh: RoomNeutralMesh, frame: Frame) -> Extents {
        var extents = Extents()
        for position in mesh.positions {
            let offset = position - frame.origin
            let u = dot(offset, frame.along)
            let v = dot(offset, frame.left)
            let h = position.y - frame.origin.y
            extents.uMin = min(extents.uMin, u)
            extents.uMax = max(extents.uMax, u)
            extents.vMin = min(extents.vMin, v)
            extents.vMax = max(extents.vMax, v)
            extents.hMin = min(extents.hMin, h)
            extents.hMax = max(extents.hMax, h)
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

        // The expected volume is the wall box minus the declared cuts, which must not overlap.
        let clipped = boxes.map { $0.clipped(to: frame) }.filter { $0.clippedVolume > 0 }
        for (index, box) in clipped.enumerated() {
            for other in clipped[(index + 1)...] where box.overlaps(other) {
                XCTFail("declared cuts overlap in \(mesh.name)", file: file, line: line)
            }
        }
        let removed = clipped.reduce(0.0) { $0 + $1.clippedVolume }
        let expectedVolume = (frame.uUpper - frame.uLower) * frame.thickness * frame.height - removed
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
        XCTAssertEqual(extents.uMin, frame.uLower, accuracy: 1e-12, file: file, line: line)
        XCTAssertEqual(extents.uMax, frame.uUpper, accuracy: 1e-12, file: file, line: line)
        XCTAssertEqual(extents.vMin, -half, accuracy: 1e-12, file: file, line: line)
        XCTAssertEqual(extents.vMax, half, accuracy: 1e-12, file: file, line: line)
        XCTAssertEqual(extents.hMin, 0, accuracy: 1e-12, file: file, line: line)
        XCTAssertEqual(extents.hMax, frame.height, accuracy: 1e-12, file: file, line: line)

        XCTAssertEqual(volume.slotMaterialIDs.count, RoomArchitecturalWallSlot.allCases.count, file: file, line: line)
        XCTAssertEqual(mesh.submeshes.map(\.materialSlot), [0, 1, 2], file: file, line: line)
        XCTAssertEqual(mesh.submeshes.reduce(0) { $0 + $1.indexCount }, mesh.indices.count, file: file, line: line)
        // Left and right faces sit on the outer faces with matching normals. Edge faces are either
        // perpendicular to the faces, or they are notch faces inside the wall.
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
                case 0: placed = abs(facing - 1) <= 1e-12 && abs(across - half) <= 1e-12
                case 1: placed = abs(facing + 1) <= 1e-12 && abs(across + half) <= 1e-12
                default: placed = abs(facing) <= 1e-12 || abs(across) < half - 1e-12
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
    /// the positions the declared boxes imply. Every box is checked, own openings and neighbor notches.
    func assertMeasuredOpenings(
        _ mesh: RoomNeutralMesh,
        frame: RoomWallVolumeProbes.Frame,
        boxes: [RoomWallVolumeProbes.Box],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        typealias Probe = RoomWallVolumeProbes
        let half = frame.thickness / 2
        let alongBoundaries = [frame.uLower, frame.uUpper] + boxes.flatMap { (box: Probe.Box) -> [Double] in [box.u0, box.u1] }
        let upBoundaries = [0.0, frame.height] + boxes.flatMap { (box: Probe.Box) -> [Double] in [box.h0, box.h1] }
        for box in boxes {
            // Jamb lines near both faces and mid-depth show each reveal spans the cut's thickness.
            let band = Probe.bandHeight(in: box, avoiding: upBoundaries)
            for v in [0.0001234, half - 0.0005, -half + 0.0005, (box.v0 + box.v1) / 2 + 0.0000271] {
                let expected = Probe.expectedChanges(alongBoundaries) { u in
                    Probe.declaredSolid(u: u, v: v, h: band, frame: frame, boxes: boxes)
                }
                let measured = Probe.lineTransitions(
                    from: frame.uLower - 0.05,
                    to: frame.uUpper + 0.05,
                    at: { u in frame.point(u: u, v: v, h: band) },
                    in: mesh
                )
                assertCoordinates(measured, expected, "jamb transitions at v \(v)", file: file, line: line)
            }
            // Sill and header lines at the cut's center and a quarter width in.
            for u in [(box.u0 + box.u1) / 2, box.u0 + (box.u1 - box.u0) / 4] {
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
