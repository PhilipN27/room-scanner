import Foundation
import XCTest
@testable import RoomScanCore

/// Fixtures and independent oracles for neutral polygon extrusion.
///
/// Areas, containment, and normals use plain shoelace, crossing-number, and cross-product
/// arithmetic, so the triangulator is never checked only against its own output.
enum NeutralPolygonFixtures {
    typealias Point = RoomArchitecturalPlanPoint

    static func identifier(_ raw: String) throws -> RoomArchitecturalIdentifier {
        try RoomArchitecturalIdentifier(validating: raw)
    }

    static func rectangle(minX: Double, minZ: Double, maxX: Double, maxZ: Double) -> [Point] {
        [
            Point(x: minX, z: minZ),
            Point(x: maxX, z: minZ),
            Point(x: maxX, z: maxZ),
            Point(x: minX, z: maxZ)
        ]
    }

    static func footprint(
        _ outer: [Point],
        holes: [(id: String, corners: [Point])] = []
    ) throws -> RoomArchitecturalFootprint {
        RoomArchitecturalFootprint(
            polygonCorners: outer,
            holes: try holes.map { hole in
                RoomArchitecturalFootprintHole(
                    id: try identifier(hole.id),
                    kind: .void,
                    polygonCorners: hole.corners
                )
            }
        )
    }

    static func extrude(
        _ footprint: RoomArchitecturalFootprint,
        name: String = "polygon.test",
        bottomElevationMeters: Double = 0,
        heightMeters: Double = 2.5,
        slots: RoomNeutralPolygonMaterialSlots = RoomNeutralPolygonMaterialSlots()
    ) throws -> RoomNeutralMesh {
        try RoomNeutralPolygonExtrusion.extrude(
            name: name,
            footprint: footprint,
            bottomElevationMeters: bottomElevationMeters,
            heightMeters: heightMeters,
            materialSlots: slots
        )
    }

    /// Shoelace area of a simple ring.
    static func area(of ring: [Point]) -> Double {
        var doubled = 0.0
        for index in ring.indices {
            let current = ring[index]
            let next = ring[(index + 1) % ring.count]
            doubled += current.x * next.z - next.x * current.z
        }
        return abs(doubled) / 2
    }

    /// Contour area minus every hole area.
    static func expectedArea(_ footprint: RoomArchitecturalFootprint) -> Double {
        footprint.holes.reduce(area(of: footprint.polygonCorners)) { $0 - area(of: $1.polygonCorners) }
    }

    /// Crossing-number containment. Test points stay away from every edge.
    static func contains(_ point: Point, in ring: [Point]) -> Bool {
        var inside = false
        var previous = ring[ring.count - 1]
        for current in ring {
            if (current.z > point.z) != (previous.z > point.z),
               point.x < (previous.x - current.x) * (point.z - current.z) / (previous.z - current.z) + current.x {
                inside.toggle()
            }
            previous = current
        }
        return inside
    }

    /// A star-shaped ring around `center`. Jitter stays under a tenth of a spacing, so the angles
    /// keep increasing and the ring stays simple.
    static func star(
        center: Point,
        vertexCount: Int,
        radius: ClosedRange<Double>,
        random: inout NeutralPolygonRandom
    ) -> [Point] {
        let spacing = 2 * Double.pi / Double(vertexCount)
        var ring: [Point] = []
        for index in 0..<vertexCount {
            let angle = (Double(index) + random.range(-0.1, 0.1)) * spacing
            let distance = random.range(radius.lowerBound, radius.upperBound)
            ring.append(Point(x: center.x + distance * cos(angle), z: center.z + distance * sin(angle)))
        }
        return ring
    }

    // MARK: Mesh oracles

    static func triangles(_ mesh: RoomNeutralMesh, in submesh: RoomNeutralSubmesh) -> [(Int, Int, Int)] {
        stride(from: submesh.indexStart, to: submesh.indexStart + submesh.indexCount, by: 3).map { first in
            (Int(mesh.indices[first]), Int(mesh.indices[first + 1]), Int(mesh.indices[first + 2]))
        }
    }

    static func allTriangles(_ mesh: RoomNeutralMesh) -> [(Int, Int, Int)] {
        triangles(mesh, in: RoomNeutralSubmesh(materialSlot: 0, indexStart: 0, indexCount: mesh.indices.count))
    }

    /// Area of the triangles projected onto the floor plane.
    static func projectedArea(_ mesh: RoomNeutralMesh, _ triangles: [(Int, Int, Int)]) -> Double {
        triangles.reduce(0.0) { sum, triangle in
            let a = mesh.positions[triangle.0]
            let b = mesh.positions[triangle.1]
            let c = mesh.positions[triangle.2]
            return sum + abs((b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)) / 2
        }
    }

    static func centroid(_ mesh: RoomNeutralMesh, _ triangle: (Int, Int, Int)) -> Point {
        let a = mesh.positions[triangle.0]
        let b = mesh.positions[triangle.1]
        let c = mesh.positions[triangle.2]
        return Point(x: (a.x + b.x + c.x) / 3, z: (a.z + b.z + c.z) / 3)
    }

    /// Unit normal from the triangle's winding, using the right-hand rule.
    static func faceNormal(_ mesh: RoomNeutralMesh, _ triangle: (Int, Int, Int)) -> SIMD3<Double> {
        let a = mesh.positions[triangle.0]
        let b = mesh.positions[triangle.1]
        let c = mesh.positions[triangle.2]
        return unit(cross(b - a, c - a))
    }

    static func cross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
        SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
    }

    static func dot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double {
        let product: SIMD3<Double> = a * b
        return product.x + product.y + product.z
    }

    static func length(_ v: SIMD3<Double>) -> Double {
        dot(v, v).squareRoot()
    }

    static func length2(_ v: SIMD2<Double>) -> Double {
        (v.x * v.x + v.y * v.y).squareRoot()
    }

    static func unit(_ v: SIMD3<Double>) -> SIMD3<Double> {
        v / length(v)
    }

    static func assertClosedPrism(
        _ mesh: RoomNeutralMesh,
        area: Double,
        height: Double,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        XCTAssertEqual(report.boundaryEdgeCount, 0, "open edges", file: file, line: line)
        XCTAssertEqual(report.nonManifoldEdgeCount, 0, "non-manifold edges", file: file, line: line)
        XCTAssertEqual(report.degenerateTriangleCount, 0, "degenerate triangles", file: file, line: line)
        XCTAssertTrue(report.isOutwardOriented, "inward or inconsistent winding", file: file, line: line)
        XCTAssertEqual(
            report.signedVolume,
            area * height,
            accuracy: 1e-9 * max(1, area * height),
            file: file,
            line: line
        )
    }
}

/// SplitMix-style generator so every seeded case reproduces exactly.
struct NeutralPolygonRandom {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func unit() -> Double {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double(state >> 11) / Double(UInt64(1) << 53)
    }

    mutating func range(_ low: Double, _ high: Double) -> Double {
        low + (high - low) * unit()
    }

    /// Uniform integer in `low...high`.
    mutating func count(_ low: Int, _ high: Int) -> Int {
        low + min(high - low, Int(unit() * Double(high - low + 1)))
    }
}
