import Foundation

/// Closed prism swept from a planar profile along a vector perpendicular to the profile plane.
///
/// Submeshes run top (the far cap), bottom (the near cap), then walls, the order footprint extrusion
/// uses. Caps triangulate the profile. Each wall edge keeps its own four vertices, so normals stay
/// sharp. UV0 is physical: caps use profile-plane meters, and walls use perimeter distance and distance
/// along the sweep. The solid must pass the closed, outward-wound check before it is returned.
public enum RoomNeutralProfilePrism {
    /// Bounds the profile size, because the self-intersection check compares every pair of edges.
    public static let maximumProfileVertices = 512

    public static func make(
        name: String,
        profile: [SIMD3<Double>],
        sweep: SIMD3<Double>,
        slots: RoomNeutralPolygonMaterialSlots
    ) throws -> RoomNeutralMesh {
        let count = profile.count
        guard count >= 3 else {
            throw RoomNeutralMeshError.degenerateGeometry(name: name)
        }
        guard count <= maximumProfileVertices else {
            throw RoomNeutralMeshError.limitExceeded(name: name)
        }
        guard profile.allSatisfy(isFinite3), isFinite3(sweep) else {
            throw RoomNeutralMeshError.nonFiniteValue(name: name)
        }
        let sweepLength = length3(sweep)
        guard sweepLength > 0 else {
            throw RoomNeutralMeshError.degenerateGeometry(name: name)
        }
        for index in 0..<count {
            let edgeLength = length3(profile[(index + 1) % count] - profile[index])
            guard edgeLength > RoomArchitecturalPlanGeometry.lengthTolerance else {
                throw RoomNeutralMeshError.degenerateGeometry(name: name)
            }
        }

        // Newell's sum is twice the area vector. Measuring from the first corner keeps it precise far
        // from the origin. A zero sum means no area, as with a bowtie or a straight line.
        let local = profile.map { $0 - profile[0] }
        var areaVector = SIMD3<Double>(0, 0, 0)
        for index in 0..<count {
            areaVector += cross3(local[index], local[(index + 1) % count])
        }
        let extent = local.reduce(0.0) { max($0, length3($1)) }
        let areaLength = length3(areaVector)
        guard extent > 0, areaLength > 1e-14 * extent * extent else {
            throw RoomNeutralMeshError.degenerateGeometry(name: name)
        }
        let normal = areaVector / areaLength
        guard local.allSatisfy({ abs(dot3($0, normal)) <= 1e-9 * extent }) else {
            throw RoomNeutralMeshError.invalidMesh(name: name, reason: "profile is not planar")
        }
        let alignment = dot3(sweep, normal) / sweepLength
        guard abs(alignment) >= 1 - 1e-12 else {
            throw RoomNeutralMeshError.invalidMesh(name: name, reason: "sweep is not perpendicular to the profile")
        }
        // The sweep runs along sigma * normal. Sigma is -1 when the sweep opposes the counterclockwise normal.
        let sigma: Double = alignment > 0 ? 1 : -1

        // An in-plane basis with u × v = normal, so the profile is counterclockwise in (u, v).
        var longest = SIMD3<Double>(0, 0, 0)
        for index in 0..<count {
            let edge = local[(index + 1) % count] - local[index]
            let inPlane = edge - normal * dot3(edge, normal)
            if length3(inPlane) > length3(longest) {
                longest = inPlane
            }
        }
        let u = longest / length3(longest)
        let v = cross3(normal, u)
        let planar = local.map { RoomArchitecturalPlanPoint(x: dot3($0, u), z: dot3($0, v)) }

        // Topology is checked and triangulated on a unit-scaled copy, so tolerances stay scale-free.
        let planarExtent = planar.reduce(0.0) { max($0, abs($1.x), abs($1.z)) }
        let unit = planar.map { RoomArchitecturalPlanPoint(x: $0.x / planarExtent, z: $0.z / planarExtent) }
        for first in 0..<count {
            for second in (first + 1)..<count where second != first + 1 && !(first == 0 && second == count - 1) {
                let a = unit[first]
                let b = unit[(first + 1) % count]
                let c = unit[second]
                let d = unit[(second + 1) % count]
                if RoomArchitecturalPlanGeometry.segmentsTouchOrCross(a, b, c, d) {
                    throw RoomNeutralMeshError.invalidMesh(name: name, reason: "profile self-intersects")
                }
            }
        }
        guard let triangles = RoomNeutralPolygonTriangulator.triangulate(outer: unit, holes: []) else {
            throw RoomNeutralMeshError.invalidMesh(name: name, reason: "profile triangulation failed")
        }
        let profileArea = RoomArchitecturalPlanGeometry.doubledSignedArea(unit)
        var covered = 0.0
        for start in stride(from: 0, to: triangles.count, by: 3) {
            let doubled = RoomArchitecturalPlanGeometry.cross(
                unit[triangles[start]],
                unit[triangles[start + 1]],
                unit[triangles[start + 2]]
            )
            guard doubled > 0 else {
                throw RoomNeutralMeshError.invalidMesh(name: name, reason: "profile triangulation is not counterclockwise")
            }
            covered += doubled
        }
        guard profileArea > 0, abs(covered - profileArea) <= 1e-9 * profileArea else {
            throw RoomNeutralMeshError.invalidMesh(name: name, reason: "profile triangulation does not cover the profile")
        }

        var arc: [Double] = [0]
        for index in 0..<count {
            arc.append(arc[index] + length3(profile[(index + 1) % count] - profile[index]))
        }

        var positions: [SIMD3<Double>] = []
        var normals: [SIMD3<Double>] = []
        var tangents: [SIMD4<Double>] = []
        var uv0: [SIMD2<Double>] = []
        // Far cap first, then near cap. Both carry profile-plane meters, with tangents along u.
        for index in 0..<count {
            positions.append(profile[index] + sweep)
            normals.append(normal * sigma)
            tangents.append(SIMD4(u.x, u.y, u.z, sigma))
            uv0.append(SIMD2(planar[index].x, planar[index].z))
        }
        for index in 0..<count {
            positions.append(profile[index])
            normals.append(normal * -sigma)
            tangents.append(SIMD4(u.x, u.y, u.z, -sigma))
            uv0.append(SIMD2(planar[index].x, planar[index].z))
        }

        var indices: [UInt32] = []
        // Triangles wind counterclockwise about the normal. The far cap faces sigma * normal, so it keeps
        // the order only when sigma is positive. The near cap faces the opposite way.
        for start in stride(from: 0, to: triangles.count, by: 3) {
            let a = UInt32(triangles[start])
            let b = UInt32(triangles[start + 1])
            let c = UInt32(triangles[start + 2])
            indices += (sigma > 0 ? [a, b, c] : [a, c, b])
        }
        let farCount = indices.count
        let nearOffset = UInt32(count)
        for start in stride(from: 0, to: triangles.count, by: 3) {
            let a = nearOffset + UInt32(triangles[start])
            let b = nearOffset + UInt32(triangles[start + 1])
            let c = nearOffset + UInt32(triangles[start + 2])
            indices += (sigma < 0 ? [a, b, c] : [a, c, b])
        }
        let nearCount = indices.count - farCount

        for index in 0..<count {
            let start = profile[index]
            let end = profile[(index + 1) % count]
            let edge = (end - start) / length3(end - start)
            // Outward normal of a counterclockwise profile edge is edge × normal. Its bitangent runs with the sweep.
            let outward = cross3(edge, normal)
            let base = UInt32(positions.count)
            positions += [start, end, end + sweep, start + sweep]
            normals += Array(repeating: outward, count: 4)
            tangents += Array(repeating: SIMD4(edge.x, edge.y, edge.z, sigma), count: 4)
            uv0 += [
                SIMD2(arc[index], 0),
                SIMD2(arc[index + 1], 0),
                SIMD2(arc[index + 1], sweepLength),
                SIMD2(arc[index], sweepLength)
            ]
            if sigma > 0 {
                indices += [base, base + 1, base + 2, base, base + 2, base + 3]
            } else {
                indices += [base, base + 2, base + 1, base, base + 3, base + 2]
            }
        }
        let wallCount = indices.count - farCount - nearCount

        let mesh = try RoomNeutralMesh(
            name: name,
            positions: positions,
            normals: normals,
            tangents: tangents,
            uv0: uv0,
            indices: indices,
            submeshes: [
                RoomNeutralSubmesh(materialSlot: slots.top, indexStart: 0, indexCount: farCount),
                RoomNeutralSubmesh(materialSlot: slots.bottom, indexStart: farCount, indexCount: nearCount),
                RoomNeutralSubmesh(materialSlot: slots.wall, indexStart: farCount + nearCount, indexCount: wallCount)
            ]
        )
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        guard report.isClosedManifold, report.isOutwardOriented else {
            throw RoomNeutralMeshError.invalidMesh(name: name, reason: "swept solid is not a closed outward solid")
        }
        return mesh
    }
}

private func isFinite3(_ v: SIMD3<Double>) -> Bool {
    v.x.isFinite && v.y.isFinite && v.z.isFinite
}

private func dot3(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double {
    (a * b).sum()
}

private func cross3(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
    SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}

private func length3(_ a: SIMD3<Double>) -> Double {
    dot3(a, a).squareRoot()
}
