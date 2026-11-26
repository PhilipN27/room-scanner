import Foundation
import XCTest
@testable import RoomScanCore

/// Test-owned measurements for Rx counter, consultation, and will-call retrieval geometry.
///
/// Every oracle reads triangle positions from generated meshes. Required dimensions come from the
/// approved inch values, converted exactly, so a builder cannot pass by agreeing with its own numbers.
enum RoomPharmacyRetrievalOracle {
    typealias Vector = SIMD3<Double>
    typealias Part = RoomPharmacyAssemblyPart
    typealias Support = RoomPharmacyAssemblyTestSupport
    typealias Triangle = (Vector, Vector, Vector)

    static func inches(_ value: Double) throws -> Double {
        try Support.inch(value)
    }

    static func box(_ name: String, lo: Vector, hi: Vector) throws -> RoomNeutralMesh {
        try RoomNeutralMeshBuilder.box(name: name, materialSlot: 0, min: lo, max: hi)
    }

    static func mapped(_ mesh: RoomNeutralMesh, _ transform: (Vector) -> Vector) throws -> RoomNeutralMesh {
        try RoomNeutralMesh(
            name: mesh.name,
            positions: mesh.positions.map(transform),
            normals: mesh.normals,
            tangents: mesh.tangents,
            uv0: mesh.uv0,
            indices: mesh.indices,
            submeshes: mesh.submeshes
        )
    }

    /// Sample positions, one per equal cell of `lo...hi`, all strictly inside the range.
    static func samples(_ lo: Double, _ hi: Double, count: Int) -> [Double] {
        (0..<count).map { lo + (Double($0) + 0.5) * (hi - lo) / Double(count) }
    }

    /// Plan points on a regular grid. The offset keeps points off whole-inch edges of the declared plans.
    static func grid(
        _ xRange: (Double, Double),
        _ zRange: (Double, Double),
        step: Double,
        offset: Double
    ) -> [(x: Double, z: Double)] {
        var points: [(x: Double, z: Double)] = []
        var x = xRange.0 + offset
        while x <= xRange.1 {
            var z = zRange.0 + offset
            while z <= zRange.1 {
                points.append((x: x, z: z))
                z += step
            }
            x += step
        }
        return points
    }

    static func triangles(_ mesh: RoomNeutralMesh) -> [Triangle] {
        stride(from: 0, to: mesh.indices.count, by: 3).map { start in
            (
                mesh.positions[Int(mesh.indices[start])],
                mesh.positions[Int(mesh.indices[start + 1])],
                mesh.positions[Int(mesh.indices[start + 2])]
            )
        }
    }

    static func dot(_ a: Vector, _ b: Vector) -> Double {
        a.x * b.x + a.y * b.y + a.z * b.z
    }

    static func cross(_ a: Vector, _ b: Vector) -> Vector {
        Vector(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
    }

    /// True when a point lies inside a closed mesh: an odd number of crossings along an irrational ray.
    static func contains(_ mesh: RoomNeutralMesh, _ point: Vector) -> Bool {
        let direction = Vector(0.5773502691896, 0.3141592653589, 0.2718281828459)
        var crossings = 0
        for (a, b, c) in triangles(mesh) where rayHits(point, direction, a, b, c) {
            crossings += 1
        }
        return crossings % 2 == 1
    }

    private static func rayHits(_ origin: Vector, _ direction: Vector, _ a: Vector, _ b: Vector, _ c: Vector) -> Bool {
        let edge1 = b - a
        let edge2 = c - a
        let p = cross(direction, edge2)
        let determinant = dot(edge1, p)
        guard abs(determinant) > 1e-14 else { return false }
        let inverse = 1 / determinant
        let s = origin - a
        let u = dot(s, p) * inverse
        guard u >= 0, u <= 1 else { return false }
        let q = cross(s, edge1)
        let v = dot(direction, q) * inverse
        guard v >= 0, u + v <= 1 else { return false }
        return dot(edge2, q) * inverse > 1e-12
    }

    /// True when a triangle overlaps the interior of an axis-aligned box. A separating-axis test runs on
    /// the box faces, the triangle normal, and every edge crossed with every box axis. Faces that only touch
    /// the box are separated on that axis, so they do not count, while flat faces inside the box do.
    static func overlapsBox(_ triangle: Triangle, lo: Vector, hi: Vector) -> Bool {
        let center = (lo + hi) * 0.5
        let half = (hi - lo) * 0.5
        let v = [triangle.0 - center, triangle.1 - center, triangle.2 - center]
        let e = [v[1] - v[0], v[2] - v[1], v[0] - v[2]]
        let units = [Vector(1, 0, 0), Vector(0, 1, 0), Vector(0, 0, 1)]
        var axes = [cross(e[0], e[1])] + units
        for edge in e {
            for unit in units {
                axes.append(cross(edge, unit))
            }
        }
        for axis in axes {
            let length = dot(axis, axis).squareRoot()
            guard length > 1e-12 else { continue }
            let normal = axis * (1 / length)
            let projections = v.map { dot($0, normal) }
            let radius = half.x * abs(normal.x) + half.y * abs(normal.y) + half.z * abs(normal.z)
            // The open box spans (-radius, radius) on this axis. A triangle that only reaches the box face, or lies
            // beyond it, is separated. A flat triangle strictly inside the slab still overlaps.
            if (projections.max() ?? 0) <= -radius + 1e-9 || (projections.min() ?? 0) >= radius - 1e-9 {
                return false
            }
        }
        return true
    }

    /// The parts with at least one triangle that overlaps the box with positive volume.
    static func partsTouchingBox(_ parts: [Part], lo: Vector, hi: Vector) -> [Part] {
        parts.filter { part in
            triangles(part.mesh).contains { overlapsBox($0, lo: lo, hi: hi) }
        }
    }

    /// The axis-aligned box of a part, when its mesh has exactly the eight corners of a box.
    static func box(of part: Part) -> (lo: Vector, hi: Vector)? {
        guard Set(part.mesh.positions).count == 8, let envelope = Support.envelope([part.mesh]) else { return nil }
        return (envelope.lo, envelope.hi)
    }

    /// True when two axis-aligned boxes share positive volume. Touching faces do not count.
    static func boxesOverlap(_ a: (lo: Vector, hi: Vector), _ b: (lo: Vector, hi: Vector)) -> Bool {
        Support.overlaps(Support.Envelope(lo: a.lo, hi: a.hi), Support.Envelope(lo: b.lo, hi: b.hi))
    }

    /// Findings for parts that are not boxes or that share positive volume with another part.
    static func overlapFindings(_ parts: [Part]) -> [String] {
        var findings: [String] = []
        for part in parts where box(of: part) == nil {
            findings.append("\(part.mesh.name) is not an axis-aligned box")
        }
        for i in parts.indices {
            for j in parts.indices where j > i {
                guard let a = box(of: parts[i]), let b = box(of: parts[j]) else { continue }
                if boxesOverlap(a, b) {
                    findings.append("\(parts[i].mesh.name) overlaps \(parts[j].mesh.name)")
                }
            }
        }
        return findings
    }

    /// True when a storage box can be drawn straight back out through its full rear face to the pharmacy side.
    /// The channel is open when no other part shares volume with it. A box that is buried or whose rear is
    /// covered by a panel or return leg has no open channel.
    static func exposed(_ storage: Part, among parts: [Part]) -> Bool {
        guard let body = box(of: storage) else { return false }
        let others = parts.filter { $0.mesh.name != storage.mesh.name }
        // Three meters is past every counter in the declared ranges.
        let reach = 3.0
        let rear = (lo: Vector(body.lo.x, body.lo.y, body.hi.z), hi: Vector(body.hi.x, body.hi.y, body.hi.z + reach))
        return partsTouchingBox(others, lo: rear.lo, hi: rear.hi).isEmpty
    }

    /// The parts that occupy a box: a triangle overlaps its interior, or one of nine interior sample points lies
    /// inside the part's closed solid. The second test catches a solid that encloses the whole box, since no
    /// triangle of such a solid crosses the box interior.
    static func occupants(_ parts: [Part], lo: Vector, hi: Vector) -> [Part] {
        let fractions = [0.25, 0.5, 0.75]
        var points: [Vector] = []
        for fx in fractions {
            for fy in fractions {
                for fz in fractions {
                    points.append(Vector(
                        lo.x + fx * (hi.x - lo.x),
                        lo.y + fy * (hi.y - lo.y),
                        lo.z + fz * (hi.z - lo.z)
                    ))
                }
            }
        }
        return parts.filter { part in
            triangles(part.mesh).contains { overlapsBox($0, lo: lo, hi: hi) }
                || points.contains { contains(part.mesh, $0) }
        }
    }
}
