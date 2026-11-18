import Foundation

/// An axis-aligned box removed from one wall, in that wall's local coordinates. `u` runs along the
/// centerline from the start node, `v` runs across the thickness toward the left face, and `h` runs
/// up from the base. A hosted opening removes the full thickness. An opening on a neighboring wall
/// can remove only the part of this wall that its void reaches.
struct RoomWallVolumeCut {
    let name: String
    let u0: Double
    let u1: Double
    let v0: Double
    let v1: Double
    let h0: Double
    let h1: Double
}

/// One wall's solid, with the volume of the grid cells that make it.
struct RoomWallSolid {
    let mesh: RoomNeutralMesh
    /// Volume summed from the remaining cells. The mesh must enclose exactly this volume.
    let volume: Double
}

/// Builds one wall's solid on a voxel grid over the wall's box.
///
/// The box is divided at every cut edge, and cells inside a cut are removed. Each face between a
/// remaining cell and an empty cell, or the outside of the box, becomes one quad. Quads are whole
/// grid faces, so neighbors share whole edges and the surface is closed by construction. The two
/// outer sides of the box are the wall faces. Every other face is a wall end, top, bottom, sill,
/// header, jamb, or the face of a notch cut from a corner.
struct RoomArchitecturalWallLattice {
    let name: String
    let placement: RoomWallPlacement

    func build(cuts: [RoomWallVolumeCut]) throws -> RoomWallSolid {
        let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance
        let uPoints = Self.grid(
            placement.uLower,
            placement.uUpper,
            cuts.flatMap { [$0.u0, $0.u1] },
            tolerance: tolerance
        )
        let vPoints = Self.grid(
            -placement.halfThickness,
            placement.halfThickness,
            cuts.flatMap { [$0.v0, $0.v1] },
            tolerance: tolerance
        )
        let hPoints = Self.grid(0, placement.height, cuts.flatMap { [$0.h0, $0.h1] }, tolerance: tolerance)
        let columns = uPoints.count - 1
        let layers = vPoints.count - 1
        let rows = hPoints.count - 1

        // Cell (i, j, k) lives at index (i * layers + j) * rows + k.
        func cell(_ i: Int, _ j: Int, _ k: Int) -> Int {
            (i * layers + j) * rows + k
        }
        var remaining = [Bool](repeating: true, count: columns * layers * rows)
        var owner = [Int](repeating: -1, count: columns * layers * rows)
        for (index, cut) in cuts.enumerated() {
            let i0 = Self.index(of: cut.u0, in: uPoints)
            let i1 = Self.index(of: cut.u1, in: uPoints)
            let j0 = Self.index(of: cut.v0, in: vPoints)
            let j1 = Self.index(of: cut.v1, in: vPoints)
            let k0 = Self.index(of: cut.h0, in: hPoints)
            let k1 = Self.index(of: cut.h1, in: hPoints)
            guard i0 < i1, j0 < j1, k0 < k1 else { continue }
            for i in i0..<i1 {
                for j in j0..<j1 {
                    for k in k0..<k1 {
                        remaining[cell(i, j, k)] = false
                        if owner[cell(i, j, k)] < 0 {
                            owner[cell(i, j, k)] = index
                        }
                    }
                }
            }
        }
        guard remaining.contains(true) else {
            throw RoomWallVolumeError.wallConsumedByOpenings(wall: name)
        }

        func isSolid(_ i: Int, _ j: Int, _ k: Int) -> Bool {
            i >= 0 && j >= 0 && k >= 0 && i < columns && j < layers && k < rows && remaining[cell(i, j, k)]
        }

        // Where solid cells meet only along an edge or at a corner, the surface is not a manifold.
        // Each grid vertex sees the eight cells around it, and outside the box counts as empty.
        for i in 0...columns {
            for j in 0...layers {
                for k in 0...rows {
                    var octants = [Bool](repeating: false, count: 8)
                    var voids: [Int] = []
                    for bit in 0..<8 {
                        let a = i - 1 + (bit & 1)
                        let b = j - 1 + ((bit >> 1) & 1)
                        let c = k - 1 + ((bit >> 2) & 1)
                        octants[bit] = isSolid(a, b, c)
                        let inside = a >= 0 && b >= 0 && c >= 0 && a < columns && b < layers && c < rows
                        if inside, !octants[bit], owner[cell(a, b, c)] >= 0 {
                            voids.append(owner[cell(a, b, c)])
                        }
                    }
                    if Self.components(octants, value: true) > 1 || Self.components(octants, value: false) > 1 {
                        let names = Array(Set(voids)).sorted().map { cuts[$0].name }
                        throw RoomWallVolumeError.openingsTouchAtCorner(
                            wall: name,
                            first: names.first ?? name,
                            second: names.dropFirst().first ?? name
                        )
                    }
                }
            }
        }

        var builder = RoomArchitecturalWallMeshBuilder()
        let up = SIMD3<Double>(0, 1, 0)
        func point(_ u: Double, _ v: Double, _ h: Double) -> SIMD3<Double> {
            placement.point(u: u, v: v, h: h)
        }
        var volume = 0.0
        for i in 0..<columns {
            for j in 0..<layers {
                for k in 0..<rows where isSolid(i, j, k) {
                    volume += (uPoints[i + 1] - uPoints[i])
                        * (vPoints[j + 1] - vPoints[j])
                        * (hPoints[k + 1] - hPoints[k])
                }
            }
        }

        // Faces across the centerline: wall ends, and any cut that reaches an end.
        for i in 0...columns {
            for j in 0..<layers {
                for k in 0..<rows {
                    let before = isSolid(i - 1, j, k)
                    let after = isSolid(i, j, k)
                    guard before != after else { continue }
                    let u = uPoints[i]
                    builder.addQuad(
                        .edge,
                        [
                            point(u, vPoints[j], hPoints[k]),
                            point(u, vPoints[j + 1], hPoints[k]),
                            point(u, vPoints[j + 1], hPoints[k + 1]),
                            point(u, vPoints[j], hPoints[k + 1])
                        ],
                        normal: before ? placement.along : -placement.along,
                        uAxis: placement.left,
                        vAxis: up
                    )
                }
            }
        }

        // Faces across the thickness: the two wall faces on the box sides, and notch faces inside it.
        for i in 0..<columns {
            for j in 0...layers {
                for k in 0..<rows {
                    let below = isSolid(i, j - 1, k)
                    let above = isSolid(i, j, k)
                    guard below != above else { continue }
                    let v = vPoints[j]
                    let slot: RoomArchitecturalWallSlot = j == layers
                        ? .leftFace
                        : (j == 0 ? .rightFace : .edge)
                    builder.addQuad(
                        slot,
                        [
                            point(uPoints[i], v, hPoints[k]),
                            point(uPoints[i + 1], v, hPoints[k]),
                            point(uPoints[i + 1], v, hPoints[k + 1]),
                            point(uPoints[i], v, hPoints[k + 1])
                        ],
                        normal: below ? placement.left : -placement.left,
                        uAxis: placement.along,
                        vAxis: up
                    )
                }
            }
        }

        // Faces across the height: wall top and bottom, opening sills (facing up), and headers (facing down).
        for i in 0..<columns {
            for j in 0..<layers {
                for k in 0...rows {
                    let below = isSolid(i, j, k - 1)
                    let above = isSolid(i, j, k)
                    guard below != above else { continue }
                    let h = hPoints[k]
                    builder.addQuad(
                        .edge,
                        [
                            point(uPoints[i], vPoints[j], h),
                            point(uPoints[i + 1], vPoints[j], h),
                            point(uPoints[i + 1], vPoints[j + 1], h),
                            point(uPoints[i], vPoints[j + 1], h)
                        ],
                        normal: below ? up : -up,
                        uAxis: placement.along,
                        vAxis: placement.left
                    )
                }
            }
        }
        return RoomWallSolid(mesh: try builder.mesh(name: name), volume: volume)
    }

    /// Sorted grid coordinates from `lower` to `upper`. Values outside the range are clamped to it, and
    /// a value within `tolerance` of an earlier one is dropped, so no cell is narrower than the tolerance.
    static func grid(_ lower: Double, _ upper: Double, _ values: [Double], tolerance: Double) -> [Double] {
        var points = [lower]
        for value in values.map({ min(max($0, lower), upper) }).sorted() {
            if value - points[points.count - 1] > tolerance, upper - value > tolerance {
                points.append(value)
            }
        }
        points.append(upper)
        return points
    }

    /// Index of the grid coordinate nearest to `value`.
    static func index(of value: Double, in points: [Double]) -> Int {
        var best = 0
        for (index, point) in points.enumerated() where abs(point - value) < abs(points[best] - value) {
            best = index
        }
        return best
    }

    /// Number of face-connected groups of octants that equal `value` in a 2 by 2 by 2 block of cells.
    static func components(_ octants: [Bool], value: Bool) -> Int {
        var seen = [Bool](repeating: false, count: 8)
        var count = 0
        for start in 0..<8 where octants[start] == value && !seen[start] {
            count += 1
            seen[start] = true
            var stack = [start]
            while let bit = stack.popLast() {
                for flip in [1, 2, 4] {
                    let next = bit ^ flip
                    if octants[next] == value && !seen[next] {
                        seen[next] = true
                        stack.append(next)
                    }
                }
            }
        }
        return count
    }
}

/// Accumulates the quads of one wall. Each face keeps its own four vertices, so normals stay sharp.
struct RoomArchitecturalWallMeshBuilder {
    private var positions: [SIMD3<Double>] = []
    private var normals: [SIMD3<Double>] = []
    private var tangents: [SIMD4<Double>] = []
    private var uv0: [SIMD2<Double>] = []
    private var slotIndices = Array(repeating: [UInt32](), count: RoomArchitecturalWallSlot.allCases.count)

    /// Appends one planar quad whose corners run in cyclic order. Its triangles face `normal`.
    /// Tangents follow `uAxis`, and UV0 is in meters along `uAxis` and `vAxis`.
    mutating func addQuad(
        _ slot: RoomArchitecturalWallSlot,
        _ corners: [SIMD3<Double>],
        normal: SIMD3<Double>,
        uAxis: SIMD3<Double>,
        vAxis: SIMD3<Double>
    ) {
        let base = UInt32(positions.count)
        let handedness: Double = wallDot(wallCross(normal, uAxis), vAxis) < 0 ? -1 : 1
        let tangent = SIMD4<Double>(uAxis.x, uAxis.y, uAxis.z, handedness)
        for corner in corners {
            positions.append(corner)
            normals.append(normal)
            tangents.append(tangent)
            uv0.append(SIMD2<Double>(wallDot(corner, uAxis), wallDot(corner, vAxis)))
        }
        let facesNormal = wallDot(wallCross(corners[1] - corners[0], corners[2] - corners[0]), normal) > 0
        let order: [UInt32] = facesNormal ? [0, 1, 2, 0, 2, 3] : [0, 2, 1, 0, 3, 2]
        slotIndices[slot.rawValue].append(contentsOf: order.map { base + $0 })
    }

    func mesh(name: String) throws -> RoomNeutralMesh {
        var indices: [UInt32] = []
        var submeshes: [RoomNeutralSubmesh] = []
        for slot in RoomArchitecturalWallSlot.allCases {
            let range = slotIndices[slot.rawValue]
            submeshes.append(
                RoomNeutralSubmesh(materialSlot: slot.rawValue, indexStart: indices.count, indexCount: range.count)
            )
            indices.append(contentsOf: range)
        }
        return try RoomNeutralMesh(
            name: name,
            positions: positions,
            normals: normals,
            tangents: tangents,
            uv0: uv0,
            indices: indices,
            submeshes: submeshes
        )
    }
}

private func wallDot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double {
    (a * b).sum()
}

private func wallCross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
    SIMD3<Double>(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}
