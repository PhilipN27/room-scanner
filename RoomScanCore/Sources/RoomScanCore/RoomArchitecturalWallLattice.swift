import Foundation

/// A convex region removed from one wall between two heights. The plan outline is in the wall's
/// `(u, v)` coordinates: `u` runs along the centerline from the start node, and `v` runs across the
/// thickness toward the left face. A hosted opening removes the full thickness. An opening on a
/// neighboring wall removes whatever part of this wall its void reaches, at any angle.
struct RoomWallVolumeCut {
    let name: String
    /// Convex corners, counterclockwise.
    let plan: [SIMD2<Double>]
    let h0: Double
    let h1: Double
}

/// One wall's solid, with the volume of the cells that make it.
struct RoomWallSolid {
    let mesh: RoomNeutralMesh
    /// Volume summed from the remaining cells. The mesh must enclose exactly this volume.
    let volume: Double
}

/// Builds one wall's solid from plan cells stacked between height levels.
///
/// The wall outline and every cut edge divide the plan into convex cells, and the heights of every
/// cut divide the wall into slabs. A cell and slab is either solid or removed. Each face between a
/// solid and an empty block becomes one planar polygon, so neighbors share whole edges and the
/// surface is closed by construction. The two outer sides of the outline are the wall faces. Every
/// other face is a wall end, top, bottom, sill, header, reveal, or the face of a notch.
struct RoomArchitecturalWallLattice {
    let name: String
    let placement: RoomWallPlacement

    private struct EdgeUse {
        let cell: Int
        let start: SIMD2<Double>
        let end: SIMD2<Double>
        /// Unit normal in `(u, v)` that points out of `cell` across this edge.
        let outward: SIMD2<Double>
    }

    func build(cuts: [RoomWallVolumeCut]) throws -> RoomWallSolid {
        let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance
        let cells = RoomWallPlanCells.arrange(
            boundary: placement.plan,
            lines: cuts.flatMap { RoomWallPlanCells.edges(of: $0.plan) }
        )
        let heights = Self.grid(0, placement.height, cuts.flatMap { [$0.h0, $0.h1] }, tolerance: tolerance)
        let rows = heights.count - 1
        let centroids = cells.map(RoomWallPlanCells.centroid)

        // A cell is inside a cut or outside it entirely, because every cut edge is a cell edge.
        let remaining: [[Bool]] = cells.indices.map { cell in
            (0..<rows).map { row in
                let middle = (heights[row] + heights[row + 1]) / 2
                return !cuts.contains { cut in
                    middle > cut.h0 && middle < cut.h1 && RoomWallPlanCells.contains(cut.plan, centroids[cell])
                }
            }
        }
        guard remaining.contains(where: { $0.contains(true) }) else {
            throw RoomWallVolumeError.wallConsumedByOpenings(wall: name)
        }

        // Every plan edge is used by one cell on the outline, or by two cells that meet inside it.
        var edgeOrder: [RoomWallPlanCells.EdgeKey] = []
        var edgeUses: [RoomWallPlanCells.EdgeKey: [EdgeUse]] = [:]
        for (cellIndex, cell) in cells.enumerated() {
            for (a, b) in RoomWallPlanCells.edges(of: cell) {
                let direction = b - a
                let length = (direction * direction).sum().squareRoot()
                let key = RoomWallPlanCells.EdgeKey(a, b)
                if edgeUses[key] == nil {
                    edgeOrder.append(key)
                }
                edgeUses[key, default: []].append(
                    EdgeUse(
                        cell: cellIndex,
                        start: a,
                        end: b,
                        outward: SIMD2<Double>(direction.y, -direction.x) / length
                    )
                )
            }
        }
        for key in edgeOrder {
            let uses = edgeUses[key] ?? []
            guard uses.count <= 2 else {
                throw RoomWallVolumeError.solidVerificationFailed(wall: name)
            }
            if uses.count == 1 {
                let mid = (uses[0].start + uses[0].end) / 2
                guard RoomWallPlanCells.isOnBoundary(mid, of: placement.plan) else {
                    throw RoomWallVolumeError.solidVerificationFailed(wall: name)
                }
            }
        }

        var volume = 0.0
        for (cellIndex, cell) in cells.enumerated() {
            let area = RoomWallPlanCells.area(cell)
            for row in 0..<rows where remaining[cellIndex][row] {
                volume += area * (heights[row + 1] - heights[row])
            }
        }

        var builder = RoomArchitecturalWallMeshBuilder()
        let up = SIMD3<Double>(0, 1, 0)
        let half = placement.halfThickness
        func world(_ point: SIMD2<Double>, _ height: Double) -> SIMD3<Double> {
            placement.point(u: point.x, v: point.y, h: height)
        }
        func worldDirection(_ plan: SIMD2<Double>) -> SIMD3<Double> {
            placement.along * plan.x + placement.left * plan.y
        }

        // Tops and bottoms: every cell face where the solid changes between two levels.
        for (cellIndex, cell) in cells.enumerated() {
            let triangles = RoomWallPlanCells.triangulate(cell)
            for level in 0...rows {
                let below = level > 0 && remaining[cellIndex][level - 1]
                let above = level < rows && remaining[cellIndex][level]
                guard below != above else { continue }
                builder.addPolygon(
                    .edge,
                    cell.map { world($0, heights[level]) },
                    triangles: triangles,
                    normal: below ? up : -up,
                    uAxis: placement.along,
                    vAxis: placement.left
                )
            }
        }

        // Walls, ends, and reveals: each plan edge, for each slab where the solid changes across it.
        for key in edgeOrder {
            let uses = edgeUses[key] ?? []
            for row in 0..<rows {
                let solidSide: EdgeUse
                if uses.count == 2 {
                    let first = remaining[uses[0].cell][row]
                    let second = remaining[uses[1].cell][row]
                    guard first != second else { continue }
                    solidSide = first ? uses[0] : uses[1]
                } else {
                    guard remaining[uses[0].cell][row] else { continue }
                    solidSide = uses[0]
                }
                let slot = Self.slot(for: solidSide, uses: uses, half: half)
                let direction = solidSide.end - solidSide.start
                let unitDirection = worldDirection(direction / (direction * direction).sum().squareRoot())
                builder.addQuad(
                    slot,
                    [
                        world(solidSide.start, heights[row]),
                        world(solidSide.end, heights[row]),
                        world(solidSide.end, heights[row + 1]),
                        world(solidSide.start, heights[row + 1])
                    ],
                    normal: worldDirection(solidSide.outward),
                    uAxis: unitDirection,
                    vAxis: up
                )
            }
        }
        return RoomWallSolid(mesh: try builder.mesh(name: name), volume: volume)
    }

    /// The material slot of a side face. An outline edge on the left or right face takes that face's
    /// slot. Every other edge is a wall end, a reveal, or a notch, and takes the edge slot.
    private static func slot(for use: EdgeUse, uses: [EdgeUse], half: Double) -> RoomArchitecturalWallSlot {
        guard uses.count == 1 else { return .edge }
        let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance
        if abs(use.start.y - half) <= tolerance, abs(use.end.y - half) <= tolerance {
            return .leftFace
        }
        if abs(use.start.y + half) <= tolerance, abs(use.end.y + half) <= tolerance {
            return .rightFace
        }
        return .edge
    }

    /// Sorted grid coordinates from `lower` to `upper`. Values outside the range are clamped to it, and
    /// a value within `tolerance` of an earlier one is dropped, so no slab is thinner than the tolerance.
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
}

/// Accumulates the polygons of one wall. Each face keeps its own vertices, so normals stay sharp.
struct RoomArchitecturalWallMeshBuilder {
    private var positions: [SIMD3<Double>] = []
    private var normals: [SIMD3<Double>] = []
    private var tangents: [SIMD4<Double>] = []
    private var uv0: [SIMD2<Double>] = []
    private var slotIndices = Array(repeating: [UInt32](), count: RoomArchitecturalWallSlot.allCases.count)

    /// Appends one planar quad whose corners run in cyclic order.
    mutating func addQuad(
        _ slot: RoomArchitecturalWallSlot,
        _ corners: [SIMD3<Double>],
        normal: SIMD3<Double>,
        uAxis: SIMD3<Double>,
        vAxis: SIMD3<Double>
    ) {
        addPolygon(slot, corners, triangles: [(0, 1, 2), (0, 2, 3)], normal: normal, uAxis: uAxis, vAxis: vAxis)
    }

    /// Appends one planar polygon whose corners are triangulated by `triangles`. Each triangle is
    /// wound to face `normal`. Tangents follow `uAxis`, and UV0 is in meters along `uAxis` and `vAxis`.
    mutating func addPolygon(
        _ slot: RoomArchitecturalWallSlot,
        _ corners: [SIMD3<Double>],
        triangles: [(Int, Int, Int)],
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
        for (first, second, third) in triangles {
            let facing = wallDot(wallCross(corners[second] - corners[first], corners[third] - corners[first]), normal)
            let order = facing >= 0 ? [first, second, third] : [first, third, second]
            slotIndices[slot.rawValue].append(contentsOf: order.map { base + UInt32($0) })
        }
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
