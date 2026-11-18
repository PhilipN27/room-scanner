import Foundation

/// Closed solids for opening members. A member is one closed box whose faces wind outward in the world
/// frame. The wall's placement frame is mirrored, so winding comes from each face's world normal.
enum RoomOpeningSolidMesh {
    static func make(
        name: String,
        slot: RoomOpeningMaterialSlot,
        box: RoomOpeningBox,
        placement: RoomWallPlacement
    ) throws -> RoomNeutralMesh {
        // Corner bit 0 selects u, bit 1 selects v, and bit 2 selects h.
        let axes = [placement.along, placement.left, SIMD3<Double>(0, 1, 0)]
        let corners = (0..<8).map { index -> SIMD3<Double> in
            placement.point(
                u: index & 1 == 0 ? box.u0 : box.u1,
                v: index & 2 == 0 ? box.v0 : box.v1,
                h: index & 4 == 0 ? box.h0 : box.h1
            )
        }

        var positions: [SIMD3<Double>] = []
        var normals: [SIMD3<Double>] = []
        var tangents: [SIMD4<Double>] = []
        var uv0: [SIMD2<Double>] = []
        var indices: [UInt32] = []
        for axis in 0..<3 {
            let across = (axis + 1) % 3
            let beside = (axis + 2) % 3
            for high in [false, true] {
                func corner(_ a: Int, _ b: Int) -> Int {
                    var bits = [0, 0, 0]
                    bits[axis] = high ? 1 : 0
                    bits[across] = a
                    bits[beside] = b
                    return bits[0] | (bits[1] << 1) | (bits[2] << 2)
                }
                var quad = [corner(0, 0), corner(1, 0), corner(1, 1), corner(0, 1)]
                let outward = (high ? 1.0 : -1.0) * axes[axis]
                let sample = quad.map { corners[$0] }
                if openingDot(openingCross(sample[1] - sample[0], sample[2] - sample[0]), outward) < 0 {
                    quad.reverse()
                }
                let face = quad.map { corners[$0] }
                let tangent = openingNormalized(face[1] - face[0])
                let bitangent = openingCross(outward, tangent)
                let handedness: Double = openingDot(bitangent, face[3] - face[0]) < 0 ? -1 : 1
                let bitangentDirection = bitangent * handedness
                let base = UInt32(positions.count)
                for point in face {
                    positions.append(point)
                    normals.append(outward)
                    tangents.append(SIMD4(tangent.x, tangent.y, tangent.z, handedness))
                    // Physical UV0 in meters, in the same convention as `RoomNeutralMeshBuilder.box`.
                    uv0.append(SIMD2(openingDot(point, tangent), openingDot(point, bitangentDirection)))
                }
                indices.append(contentsOf: [base, base + 1, base + 2, base, base + 2, base + 3])
            }
        }

        let mesh = try RoomNeutralMesh(
            name: name,
            positions: positions,
            normals: normals,
            tangents: tangents,
            uv0: uv0,
            indices: indices,
            submeshes: [RoomNeutralSubmesh(materialSlot: slot.rawValue, indexStart: 0, indexCount: indices.count)]
        )
        // The mesh must enclose exactly the box, with outward winding and no open or shared edges.
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        let expected = (box.u1 - box.u0) * (box.v1 - box.v0) * (box.h1 - box.h0)
        guard report.isClosedManifold,
              report.isOutwardOriented,
              abs(report.signedVolume - expected) <= 1e-9 * max(1, expected)
        else {
            throw RoomNeutralMeshError.invalidMesh(name: name, reason: "closed box check failed")
        }
        return mesh
    }
}

private func openingDot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double {
    (a * b).sum()
}

private func openingCross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
    SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}

private func openingNormalized(_ a: SIMD3<Double>) -> SIMD3<Double> {
    a / openingDot(a, a).squareRoot()
}
