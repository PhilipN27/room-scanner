import Foundation

/// A convex region removed from one wall between two heights. Its plan is exact, in the wall's `(u, v)` coordinates: `u`
/// runs along the centerline from the start node, and `v` runs across the thickness toward the left face. A hosted opening
/// removes the full thickness. An opening on a neighboring wall removes whatever part of this wall its void reaches.
struct RoomWallVolumeCut {
    let name: String
    /// Exact convex corners, counterclockwise.
    let plan: [RoomWallExactPoint]
    /// The exact height range, in meters above the base.
    let h0: RoomWallExactPoint.Expansion
    let h1: RoomWallExactPoint.Expansion
}

/// One wall's solid, with the volume of the cells that make it.
struct RoomWallSolid {
    let mesh: RoomNeutralMesh
    /// Volume summed from the remaining cells. The mesh must enclose exactly this volume.
    let volume: Double
}

extension RoomWallPlacement {
    /// The exact outline, counterclockwise. Each end cut is the line `u = offset + slope * v`, evaluated exactly on the
    /// stored doubles, so no corner is rounded before the arrangement is built.
    var exactPlan: [RoomWallExactPoint] {
        typealias Exact = RoomClearanceExactArithmetic
        func corner(_ cut: RoomWallEndCut, v: Double) -> RoomWallExactPoint {
            let u = Exact.sum(Exact.expansion(cut.offset), Exact.product(Exact.expansion(cut.slope), Exact.expansion(v)))
            return RoomWallExactPoint(x: u, z: Exact.expansion(v))
        }
        return [
            corner(startCut, v: -halfThickness),
            corner(endCut, v: -halfThickness),
            corner(endCut, v: halfThickness),
            corner(startCut, v: halfThickness)
        ]
    }
}

/// Builds one wall's solid from plan cells stacked between height levels.
///
/// The wall outline and every cut edge divide the plan into convex cells, and the heights of every cut divide the wall into
/// slabs. Every decision is exact: a cell is inside a cut or outside it, a slab is inside a cut or outside it, and a face
/// lies on a side of the outline. Each cell and slab is either solid or removed.
///
/// Derived work is bounded before any array grows. The preflight bounds plan cells and height bands from the cut counts,
/// and each array asks `resources` for its count, or for the bound on it, before it grows.
///
/// Realization comes last. Each arrangement vertex is rounded once, to the nearest grid point that keeps it on the exterior
/// side of every void edge it lies beside. Each void bound rounds outward, so a bottom rounds down and a top rounds up, and
/// each void is realized between its two rounded bounds. A level that tops one void and sills another realizes once per
/// role, so the one-ulp band between its two heights is void in both voids. Where two voids touch at a shared corner or
/// edge, the solid can pinch inside that band: two solid groups meet only at one vertex, and the mesh would weld four faces
/// onto one edge. A void top that meets the bottom of a void it touches lifts by one ulp, so a band exists between them.
/// Then each one-ulp band is split at every such vertex, by voiding all solid groups there but the largest. Both changes
/// enlarge voids by one ulp of height. A pinch in a taller band fails closed.
/// Vertices that round to one world position become one realized vertex, so the mesh emits each position once. A
/// rounding-level step that flattens a cell merges its two corners first. A cell that still cannot be triangulated with
/// area in world is removed, which enlarges the void and never refills it. Each face between a solid and an empty block
/// becomes one planar polygon over realized vertices, so neighbors share whole edges and the surface is closed by construction.
struct RoomArchitecturalWallLattice {
    let name: String
    let placement: RoomWallPlacement
    /// The derived-work limits and reservation hook of this build.
    let resources: RoomGeometryResources

    init(name: String, placement: RoomWallPlacement, resources: RoomGeometryResources = .standard) {
        self.name = name
        self.placement = placement
        self.resources = resources
    }

    private typealias Exact = RoomClearanceExactArithmetic
    private typealias Expansion = Exact.Expansion

    /// One corner of a realized cell, with the arrangement edge that leaves it.
    private struct Corner {
        let vertex: Int
        let start: Int
        let end: Int
    }

    private struct EdgeUse {
        let cell: Int
        /// The arrangement vertices of this cell's edge. Exact tests read these.
        let start: Int
        let end: Int
        /// The realized vertices of this edge. The mesh uses these.
        let from: Int
        let to: Int
        /// Unit direction of the edge in `(u, v)`.
        let unit: SIMD2<Double>
        /// Unit normal in `(u, v)` that points out of `cell` across this edge.
        let outward: SIMD2<Double>
    }

    /// An undirected edge between two realized vertices.
    private struct EdgeKey: Hashable {
        let low: Int
        let high: Int

        init(_ a: Int, _ b: Int) {
            low = min(a, b)
            high = max(a, b)
        }
    }

    /// The bit identity of a rounded world position, with negative zero folded into zero.
    private struct PositionKey: Hashable {
        let x: UInt64
        let z: UInt64

        init(_ position: SIMD2<Double>) {
            x = (position.x == 0 ? 0 : position.x).bitPattern
            z = (position.y == 0 ? 0 : position.y).bitPattern
        }
    }

    func build(cuts: [RoomWallVolumeCut]) throws -> RoomWallSolid {
        // Preflight: the plan-cell and height-band bounds come from the cut counts alone. A refused bound stops the build
        // before the arrangement, the levels, or any array is allocated.
        let budget = try RoomWallLatticeBudget(cutEdgeCounts: cuts.map { $0.plan.count }, wall: name)
        try resources.require(.planCells, budget.planCells, wall: name)
        try resources.require(.heightBands, budget.heightBands, wall: name)
        try resources.reserve(.planCells, budget.planCells, wall: name)
        try resources.reserve(.heightBands, budget.heightBands, wall: name)
        let outline = placement.exactPlan
        var arrangement = RoomWallArrangement()
        guard let root = arrangement.cell(outline) else {
            throw RoomWallVolumeError.degenerateWall(wall: name)
        }
        var cells = [root]
        var cutCells: [RoomWallArrangement.Cell?] = []
        for cut in cuts {
            let cutCell = arrangement.cell(cut.plan)
            cutCells.append(cutCell)
            for edge in cutCell?.edges ?? [] {
                cells = cells.flatMap { arrangement.split($0, by: edge) }
            }
        }
        let plan = arrangement
        try resources.require(.planCells, cells.count, wall: name)

        // The wall height in exact form. Every cut bound is clamped to it below.
        let top = Exact.expansion(placement.height)

        // Exact world-to-plan mapping of the wall frame, expanded once.
        let ox = Exact.expansion(placement.origin.x)
        let oz = Exact.expansion(placement.origin.z)
        let ax = Exact.expansion(placement.along.x)
        let az = Exact.expansion(placement.along.z)
        let lx = Exact.expansion(placement.left.x)
        let lz = Exact.expansion(placement.left.z)
        // The exact world image of a plan point is `(o * w + a * x + l * z) / w` per coordinate, kept homogeneous until it rounds.
        func worldPoint(_ point: RoomWallExactPoint) -> RoomWallExactPoint {
            let x = Exact.sum(Exact.sum(Exact.product(ox, point.w), Exact.product(ax, point.x)), Exact.product(lx, point.z))
            let z = Exact.sum(Exact.sum(Exact.product(oz, point.w), Exact.product(az, point.x)), Exact.product(lz, point.z))
            return RoomWallExactPoint(x: x, z: z, w: point.w)
        }
        func planPoint(_ point: RoomWallExactPoint) -> SIMD2<Double> {
            SIMD2(RoomWallExactSign.roundedQuotient(point.x, point.w), RoomWallExactSign.roundedQuotient(point.z, point.w))
        }
        // Every cut edge in world, with its cut on the left. A realized corner stays on the exterior side of each edge.
        let voidEdges = cuts.flatMap { cut -> [(RoomWallExactPoint, RoomWallExactPoint)] in
            let corners = cut.plan.map(worldPoint)
            return corners.indices.map { (corners[$0], corners[($0 + 1) % corners.count]) }
        }
        let worldXZ = try plan.points.map { try Self.realized(worldPoint($0), voidEdges: voidEdges, wall: name) }
        let planUV = plan.points.map(planPoint)

        // The realized height of each void bound. A bottom rounds down and a top rounds up, so the realized range of every void
        // contains its authored range. A level that tops one void and sills another has one realized height per role. Those two
        // heights are one ulp apart, or one height when the level is one double, and the band between them lies inside both
        // voids. No height is clamped to a neighbor, so a band lies inside a void exactly when the void's range contains it.
        let baseY = Exact.expansion(placement.origin.y)
        let voidBottoms = cuts.map { Self.clamp($0.h0, top: top) }
        let voidTops = cuts.map { Self.clamp($0.h1, top: top) }
        // A slab is inside a void when the void's realized range contains it, with both ends closed. A void whose exact range is
        // empty covers nothing, even when its two bounds round apart.
        let voidIsOpen = cuts.indices.map { RoomWallExactSign.compare(voidBottoms[$0], voidTops[$0]) < 0 }
        let bottomHeights = voidBottoms.map { Self.directed(Exact.sum(baseY, $0), up: false) }
        var topHeights = voidTops.map { Self.directed(Exact.sum(baseY, $0), up: true) }
        Self.liftTouchingTops(
            &topHeights,
            bottoms: bottomHeights,
            open: voidIsOpen,
            cutCells: cutCells,
            cells: cells,
            plan: plan
        )
        // The wall top rounds to nearest, and rises to meet any void bound that rounds above it.
        let nearestTop = Exact.rounded(Exact.sum(baseY, top))
        let wallTop = (bottomHeights + topHeights).reduce(nearestTop) { max($0, $1) }
        // The distinct heights in ascending order. Adjacent heights are distinct, so every slab has positive height.
        let heights = Array(Set([Exact.rounded(baseY), wallTop] + bottomHeights + topHeights)).sorted()
        // Each slab is the band between two adjacent heights.
        let slabLows = Array(heights.indices.dropLast())
        try resources.require(.heightBands, slabLows.count, wall: name)
        guard !slabLows.isEmpty else {
            throw RoomWallVolumeError.wallConsumedByOpenings(wall: name)
        }

        func covers(_ cutIndex: Int, slabLow: Int) -> Bool {
            voidIsOpen[cutIndex]
                && bottomHeights[cutIndex] <= heights[slabLow]
                && heights[slabLow + 1] <= topHeights[cutIndex]
        }
        // The cell-band matrix is reserved at its exact size, from the cells and bands that are now known.
        let cellBandCount = try RoomWallLatticeBudget.checkedProduct(
            cells.count,
            slabLows.count,
            wall: name,
            resource: .cellBands
        )
        try resources.require(.cellBands, cellBandCount, wall: name)
        try resources.reserve(.cellBands, cellBandCount, wall: name)
        // A cell is inside a cut or outside it entirely, because every cut edge is a line of the arrangement.
        var remaining: [[Bool]] = cells.indices.map { cellIndex in
            slabLows.map { slabLow in
                !cuts.indices.contains { cutIndex in
                    guard let cutCell = cutCells[cutIndex], covers(cutIndex, slabLow: slabLow) else { return false }
                    return plan.contains(cells[cellIndex], polygon: cutCell.vertices)
                }
            }
        }

        // Realization. Arrangement vertices that round to one world position are one realized vertex. The first such
        // vertex represents the rest, so every face that uses the position uses the same rounded value.
        var representative = Self.representatives(worldXZ)
        var forced = Set<Int>()
        var runs = cells.map { Self.realizedCorners(of: $0, representative: representative) }
        var triangulations = runs.map { Self.realizedTriangles($0.map(\.vertex), plan: plan, worldXZ: worldXZ) }
        // Rounding can reverse or flatten a corner of a cell that still has exact area. The shortest rounding-level step of
        // that cell then merges into its predecessor for every cell at once, so the cells keep sharing corners, and every
        // triangulation is checked again. A cell with no such step is removed, which enlarges the void and never refills it.
        while let index = triangulations.indices.first(where: { triangulations[$0] == nil && !forced.contains($0) }) {
            if let merge = Self.roundingMerge(runs[index], worldXZ: worldXZ) {
                for vertex in representative.indices where representative[vertex] == merge.from {
                    representative[vertex] = merge.into
                }
                runs = cells.map { Self.realizedCorners(of: $0, representative: representative) }
                triangulations = runs.map { Self.realizedTriangles($0.map(\.vertex), plan: plan, worldXZ: worldXZ) }
            } else {
                forced.insert(index)
            }
        }
        let realized = runs.map { $0.map(\.vertex) }
        // A removed cell enlarges the void and never refills it. Its edges are recorded below, so neighbors close against it.
        let collapsed = cells.indices.map { triangulations[$0] == nil }
        for index in cells.indices where collapsed[index] {
            remaining[index] = remaining[index].map { _ in false }
        }
        try Self.separateBandPinches(&remaining, cells: cells, plan: plan, heights: heights, wall: name)
        guard remaining.contains(where: { $0.contains(true) }) else {
            throw RoomWallVolumeError.wallConsumedByOpenings(wall: name)
        }

        // Every realized edge of a kept cell is used by one kept cell on the outline or beside a removed cell, or by two kept
        // cells that meet inside it. Removed cells own no faces, but their edges are recorded so a reveal beside them is valid.
        // Every cell corner is one edge use, so the edge tables are reserved at their exact size before they grow.
        var edgeUseCount = 0
        for run in runs {
            edgeUseCount = try RoomWallLatticeBudget.checkedSum(edgeUseCount, run.count, wall: name, resource: .edges)
        }
        try resources.require(.edges, edgeUseCount, wall: name)
        try resources.reserve(.edges, edgeUseCount, wall: name)
        var edgeOrder: [EdgeKey] = []
        var edgeUses: [EdgeKey: [EdgeUse]] = [:]
        var collapsedEdges: Set<EdgeKey> = []
        for (cellIndex, run) in runs.enumerated() {
            for index in run.indices {
                let corner = run[index]
                let next = run[(index + 1) % run.count]
                let key = EdgeKey(corner.vertex, next.vertex)
                guard !collapsed[cellIndex] else {
                    collapsedEdges.insert(key)
                    continue
                }
                if edgeUses[key] == nil {
                    edgeOrder.append(key)
                }
                let unit = Self.unitDirection(
                    planUV[next.vertex] - planUV[corner.vertex],
                    start: plan.points[corner.start],
                    end: plan.points[corner.end]
                )
                edgeUses[key, default: []].append(
                    EdgeUse(
                        cell: cellIndex,
                        start: corner.start,
                        end: corner.end,
                        from: corner.vertex,
                        to: next.vertex,
                        unit: unit,
                        outward: SIMD2<Double>(unit.y, -unit.x)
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
                let use = uses[0]
                let onOutline = Self.lies(plan.points[use.start], plan.points[use.end], onOutline: outline)
                guard onOutline || collapsedEdges.contains(key) else {
                    throw RoomWallVolumeError.solidVerificationFailed(wall: name)
                }
            }
        }

        // Volume: each remaining cell, times each remaining slab, from the realized positions the mesh uses.
        var volume = 0.0
        for cellIndex in cells.indices where !collapsed[cellIndex] {
            var height = 0.0
            for (slab, slabLow) in slabLows.enumerated() where remaining[cellIndex][slab] {
                height += heights[slabLow + 1] - heights[slabLow]
            }
            guard height > 0 else { continue }
            volume += Self.area(realized[cellIndex], worldXZ: worldXZ) * height
        }

        // A face is counted by the same predicates that emit it, so the reserved vertices and indices match the mesh exactly.
        func faceBoundaries(_ cellIndex: Int) -> [Int] {
            (0...slabLows.count).filter { boundary in
                let below = boundary > 0 && remaining[cellIndex][boundary - 1]
                let above = boundary < slabLows.count && remaining[cellIndex][boundary]
                return below != above
            }
        }
        func solidUse(_ key: EdgeKey, slab: Int) -> EdgeUse? {
            let uses = edgeUses[key] ?? []
            if uses.count == 2 {
                let first = remaining[uses[0].cell][slab]
                let second = remaining[uses[1].cell][slab]
                guard first != second else { return nil }
                return first ? uses[0] : uses[1]
            }
            guard remaining[uses[0].cell][slab] else { return nil }
            return uses[0]
        }
        var faceVertices = 0
        var faceIndices = 0
        for cellIndex in cells.indices where !collapsed[cellIndex] {
            guard let triangles = triangulations[cellIndex] else { continue }
            for _ in faceBoundaries(cellIndex) {
                faceVertices = try RoomWallLatticeBudget.checkedSum(
                    faceVertices, realized[cellIndex].count, wall: name, resource: .vertices
                )
                let cornerIndices = try RoomWallLatticeBudget.checkedProduct(
                    3, triangles.count, wall: name, resource: .indices
                )
                faceIndices = try RoomWallLatticeBudget.checkedSum(faceIndices, cornerIndices, wall: name, resource: .indices)
            }
        }
        var sideQuads = 0
        for key in edgeOrder {
            for slab in slabLows.indices where solidUse(key, slab: slab) != nil {
                sideQuads += 1
            }
        }
        let sideVertices = try RoomWallLatticeBudget.checkedProduct(4, sideQuads, wall: name, resource: .vertices)
        let vertexCount = try RoomWallLatticeBudget.checkedSum(faceVertices, sideVertices, wall: name, resource: .vertices)
        let sideIndices = try RoomWallLatticeBudget.checkedProduct(6, sideQuads, wall: name, resource: .indices)
        let indexCount = try RoomWallLatticeBudget.checkedSum(faceIndices, sideIndices, wall: name, resource: .indices)
        try resources.require(.vertices, vertexCount, wall: name)
        try resources.require(.indices, indexCount, wall: name)
        guard RoomWallLatticeBudget.indicesFit(vertexCount: vertexCount) else {
            throw RoomWallVolumeError.vertexIndexOverflow(wall: name, vertexCount: vertexCount)
        }
        try resources.reserve(.vertices, vertexCount, wall: name)
        try resources.reserve(.indices, indexCount, wall: name)

        var builder = RoomArchitecturalWallMeshBuilder()
        let up = SIMD3<Double>(0, 1, 0)
        let half = placement.halfThickness
        func position(_ vertex: Int, _ height: Double) -> SIMD3<Double> {
            SIMD3(worldXZ[vertex].x, height, worldXZ[vertex].y)
        }
        func worldDirection(_ plan: SIMD2<Double>) -> SIMD3<Double> {
            placement.along * plan.x + placement.left * plan.y
        }
        // Boundary `b` is the bottom of slab `b`, or the top of the slab before it.
        func boundaryHeight(_ boundary: Int) -> Double {
            boundary == 0 ? heights[slabLows[0]] : heights[slabLows[boundary - 1] + 1]
        }

        // Tops and bottoms: every cell face where the solid changes between two levels.
        for cellIndex in cells.indices where !collapsed[cellIndex] {
            guard let triangles = triangulations[cellIndex] else { continue }
            for boundary in faceBoundaries(cellIndex) {
                let below = boundary > 0 && remaining[cellIndex][boundary - 1]
                builder.addPolygon(
                    .edge,
                    realized[cellIndex].map { position($0, boundaryHeight(boundary)) },
                    triangles: triangles,
                    normal: below ? up : -up,
                    uAxis: placement.along,
                    vAxis: placement.left
                )
            }
        }

        // Walls, ends, and reveals: each realized edge, for each slab where the solid changes across it.
        for key in edgeOrder {
            let uses = edgeUses[key] ?? []
            for (slab, slabLow) in slabLows.enumerated() {
                guard let solidSide = solidUse(key, slab: slab) else { continue }
                let bottom = heights[slabLow]
                let top = heights[slabLow + 1]
                builder.addQuad(
                    Self.slot(for: solidSide, uses: uses, plan: plan, half: half),
                    [
                        position(solidSide.from, bottom),
                        position(solidSide.to, bottom),
                        position(solidSide.to, top),
                        position(solidSide.from, top)
                    ],
                    normal: worldDirection(solidSide.outward),
                    uAxis: worldDirection(solidSide.unit),
                    vAxis: up
                )
            }
        }
        return RoomWallSolid(mesh: try builder.mesh(name: name), volume: volume)
    }

    /// The realized vertex of each arrangement vertex: the first arrangement vertex with the same rounded world position.
    private static func representatives(_ worldXZ: [SIMD2<Double>]) -> [Int] {
        var first: [PositionKey: Int] = [:]
        var representative: [Int] = []
        for vertex in worldXZ.indices {
            let owner = first[PositionKey(worldXZ[vertex]), default: vertex]
            first[PositionKey(worldXZ[vertex])] = owner
            representative.append(owner)
        }
        return representative
    }

    /// The corners of a cell after rounding. Consecutive corners that round to one realized vertex merge into one corner, which
    /// keeps the arrangement edge that leaves the run. Each edge still names its exact arrangement endpoints.
    private static func realizedCorners(of cell: RoomWallArrangement.Cell, representative: [Int]) -> [Corner] {
        var corners: [Corner] = []
        for index in cell.vertices.indices {
            let start = cell.vertices[index]
            let end = cell.vertices[(index + 1) % cell.vertices.count]
            let corner = Corner(vertex: representative[start], start: start, end: end)
            if let last = corners.last, last.vertex == corner.vertex {
                corners[corners.count - 1] = corner
            } else {
                corners.append(corner)
            }
        }
        while corners.count > 1, corners.first?.vertex == corners.last?.vertex {
            corners.removeLast()
        }
        return corners
    }

    /// The longest step, in meters, that a rounding merge may take. Rounding moves an exact corner by a few units in the last
    /// place, far below this limit, so only a rounding-level step merges. One picometer.
    private static let roundingLimit = 1e-12

    /// The step of a cell that rounding shortens: its two realized corners, the shortest distinct pair within `roundingLimit`.
    /// The later corner merges into its predecessor. Nil when the cell has no such pair or has too few corners to spare one.
    private static func roundingMerge(_ run: [Corner], worldXZ: [SIMD2<Double>]) -> (from: Int, into: Int)? {
        guard run.count >= 4 else { return nil }
        var best: (from: Int, into: Int, distance: Double)?
        for index in run.indices {
            let previous = run[(index + run.count - 1) % run.count].vertex
            let current = run[index].vertex
            guard previous != current else { continue }
            let offset = worldXZ[current] - worldXZ[previous]
            let distance = (offset * offset).sum().squareRoot()
            guard distance < roundingLimit else { continue }
            if let chosen = best, chosen.distance <= distance {
                continue
            }
            best = (current, previous, distance)
        }
        return best.map { ($0.from, $0.into) }
    }

    /// The triangles that realize a cell's realized corners, or nil when no triangulation keeps positive area in world. Ear
    /// clipping in the exact plan comes first. When rounding flattens one of its triangles, each fan from a corner is tried in
    /// turn, and the first whose triangles all keep positive area is used. The mesh uses the rounded world positions, and the
    /// wall frame maps the plan with determinant one, so a counterclockwise triangle must stay counterclockwise in world.
    private static func realizedTriangles(
        _ vertices: [Int],
        plan: RoomWallArrangement,
        worldXZ: [SIMD2<Double>]
    ) -> [(Int, Int, Int)]? {
        let count = vertices.count
        guard count >= 3, Set(vertices).count == count else {
            return nil
        }
        func keepsArea(_ triangles: [(Int, Int, Int)]) -> Bool {
            triangles.count == count - 2 && triangles.allSatisfy { triangle in
                let corners = [triangle.0, triangle.1, triangle.2].map { index -> RoomWallExactPoint in
                    let position = worldXZ[vertices[index]]
                    return RoomWallExactPoint(u: position.x, v: position.y)
                }
                return RoomWallExactSign.orientation(corners[0], corners[1], corners[2]) > 0
            }
        }
        let ears = plan.triangles(of: vertices)
        if keepsArea(ears) {
            return ears
        }
        for root in 0..<count {
            let fan = (1..<(count - 1)).map { k in (root, (root + k) % count, (root + k + 1) % count) }
            if keepsArea(fan) {
                return fan
            }
        }
        return nil
    }

    /// A void top that meets the bottom of a void it touches lifts by one ulp. Two voids with disjoint plans that share a
    /// vertex, and whose heights meet exactly, leave a zero-height contact where the solid pinches. The lift makes a one-ulp
    /// band between them, and `separateBandPinches` splits any pinch that the band holds. Voids whose plans overlap need no band.
    private static func liftTouchingTops(
        _ tops: inout [Double],
        bottoms: [Double],
        open: [Bool],
        cutCells: [RoomWallArrangement.Cell?],
        cells: [RoomWallArrangement.Cell],
        plan: RoomWallArrangement
    ) {
        let footprints: [Set<Int>] = cutCells.map { cutCell -> Set<Int> in
            guard let cutCell else { return [] }
            return Set(cells.indices.filter { plan.contains(cells[$0], polygon: cutCell.vertices) })
        }
        let touchPoints: [Set<Int>] = footprints.map { footprint -> Set<Int> in
            Set(footprint.flatMap { cells[$0].vertices })
        }
        for a in tops.indices where open[a] {
            for b in tops.indices where b != a && open[b] && tops[a] == bottoms[b] {
                guard footprints[a].isDisjoint(with: footprints[b]), !touchPoints[a].isDisjoint(with: touchPoints[b]) else {
                    continue
                }
                tops[a] = tops[a].nextUp
                break
            }
        }
    }

    /// Splits each solid pinch that lies in a band of one ulp. Where the solid cells around an arrangement vertex form two or
    /// more groups that share only that vertex, the vertical edge above it takes four faces. A one-ulp band is the smallest
    /// height a void can enlarge by, so voiding every group but the largest there removes the pinch with the least void. A
    /// pinch in a taller band has no such split, so it fails closed.
    private static func separateBandPinches(
        _ remaining: inout [[Bool]],
        cells: [RoomWallArrangement.Cell],
        plan: RoomWallArrangement,
        heights: [Double],
        wall: String
    ) throws {
        // Each vertex with the cells that touch it, and the two vertices that bound each such cell at it.
        var star = Array(repeating: [(cell: Int, neighbors: [Int])](), count: plan.points.count)
        for (cellIndex, cell) in cells.enumerated() {
            let count = cell.vertices.count
            for index in cell.vertices.indices {
                let neighbors = [cell.vertices[(index + count - 1) % count], cell.vertices[(index + 1) % count]]
                star[cell.vertices[index]].append((cell: cellIndex, neighbors: neighbors))
            }
        }
        var changed = true
        while changed {
            changed = false
            for slab in 0..<(heights.count - 1) {
                let oneUlp = heights[slab].nextUp == heights[slab + 1]
                for vertex in star.indices {
                    let solid = star[vertex].filter { remaining[$0.cell][slab] }
                    let groups = adjacentGroups(solid.map { $0.neighbors })
                    guard groups.count > 1 else { continue }
                    guard oneUlp else {
                        throw RoomWallVolumeError.solidVerificationFailed(wall: wall)
                    }
                    var keep = 0
                    for group in groups.indices where groups[group].count > groups[keep].count {
                        keep = group
                    }
                    for group in groups.indices where group != keep {
                        for entry in groups[group] {
                            remaining[solid[entry].cell][slab] = false
                        }
                    }
                    changed = true
                }
            }
        }
    }

    /// Groups of entries whose neighbor lists share a vertex. Each group is one run of cells around the vertex.
    private static func adjacentGroups(_ neighbors: [[Int]]) -> [[Int]] {
        var assigned = Array(repeating: false, count: neighbors.count)
        var groups: [[Int]] = []
        for start in neighbors.indices where !assigned[start] {
            var group = [start]
            assigned[start] = true
            var frontier = [start]
            while let current = frontier.popLast() {
                for other in neighbors.indices where !assigned[other] {
                    if !Set(neighbors[current]).isDisjoint(with: neighbors[other]) {
                        assigned[other] = true
                        group.append(other)
                        frontier.append(other)
                    }
                }
            }
            groups.append(group)
        }
        return groups
    }

    /// The unit direction of a realized edge in the plan. The rounded difference gives it. When rounding has made the two corners
    /// equal in the plan, the exact arrangement edge gives it instead, and its sign is exact.
    private static func unitDirection(
        _ rounded: SIMD2<Double>,
        start: RoomWallExactPoint,
        end: RoomWallExactPoint
    ) -> SIMD2<Double> {
        let length = (rounded * rounded).sum().squareRoot()
        if length > 0 {
            return rounded / length
        }
        // The exact difference of the two points, scaled by the positive product of their denominators.
        let sign = Double(Exact.sign(start.w) * Exact.sign(end.w))
        let du = Exact.difference(Exact.product(end.x, start.w), Exact.product(start.x, end.w))
        let dv = Exact.difference(Exact.product(end.z, start.w), Exact.product(start.z, end.w))
        let exact = SIMD2<Double>(sign * Exact.rounded(du), sign * Exact.rounded(dv))
        return exact / (exact * exact).sum().squareRoot()
    }

    /// The area of a cell from its realized positions, measured from its first corner.
    private static func area(_ vertices: [Int], worldXZ: [SIMD2<Double>]) -> Double {
        let origin = worldXZ[vertices[0]]
        var twice = 0.0
        for index in 1..<(vertices.count - 1) {
            let p = worldXZ[vertices[index]] - origin
            let q = worldXZ[vertices[index + 1]] - origin
            twice += p.x * q.y - p.y * q.x
        }
        return twice / 2
    }

    /// True when both exact points lie on one edge line of the convex outline, which makes the segment a boundary edge.
    private static func lies(_ a: RoomWallExactPoint, _ b: RoomWallExactPoint, onOutline outline: [RoomWallExactPoint]) -> Bool {
        outline.indices.contains { index in
            let start = outline[index]
            let end = outline[(index + 1) % outline.count]
            return RoomWallExactSign.orientation(start, end, a) == 0 && RoomWallExactSign.orientation(start, end, b) == 0
        }
    }

    /// The material slot of a side face. An outline edge on the left or right face takes that face's slot. Every other edge
    /// is a wall end, a reveal, or a notch, and takes the edge slot. Each test is exact.
    private static func slot(for use: EdgeUse, uses: [EdgeUse], plan: RoomWallArrangement, half: Double) -> RoomArchitecturalWallSlot {
        guard uses.count == 1 else { return .edge }
        let ends = [plan.points[use.start], plan.points[use.end]]
        func lies(on v: Double) -> Bool {
            ends.allSatisfy { RoomWallExactSign.compare($0.z, Exact.product(Exact.expansion(v), $0.w)) == 0 }
        }
        if lies(on: half) {
            return .leftFace
        }
        if lies(on: -half) {
            return .rightFace
        }
        return .edge
    }

    /// Clamps an exact height to the wall: values below the base become zero, and values above the top become the top.
    private static func clamp(_ value: Expansion, top: Expansion) -> Expansion {
        if Exact.sign(value) < 0 {
            return []
        }
        if RoomWallExactSign.compare(value, top) > 0 {
            return top
        }
        return value
    }

    /// The nearest double to an exact value on one side of it: at or below it when `up` is false, at or above it when `up` is true.
    private static func directed(_ value: Expansion, up: Bool) -> Double {
        var rounded = Exact.rounded(value)
        if up {
            while Exact.sign(Exact.difference(value, Exact.expansion(rounded))) > 0 {
                rounded = rounded.nextUp
            }
            while Exact.sign(Exact.difference(value, Exact.expansion(rounded.nextDown))) <= 0 {
                rounded = rounded.nextDown
            }
        } else {
            while Exact.sign(Exact.difference(value, Exact.expansion(rounded))) < 0 {
                rounded = rounded.nextDown
            }
            while Exact.sign(Exact.difference(value, Exact.expansion(rounded.nextUp))) >= 0 {
                rounded = rounded.nextUp
            }
        }
        return rounded
    }

    /// The realized position of an exact world point. Its nearest grid point is kept unless that point lies on the wrong side
    /// of a void edge. Each edge keeps its exterior closed, so a corner that is exterior to an edge stays exterior after rounding,
    /// and no realized corner of a solid cell enters a void. When the nearest point fails, the nearest grid point that passes
    /// is used, first within two steps in each coordinate and then on each bounding edge. Without such a point the wall fails closed.
    private static func realized(
        _ point: RoomWallExactPoint,
        voidEdges: [(RoomWallExactPoint, RoomWallExactPoint)],
        wall: String
    ) throws -> SIMD2<Double> {
        let nearest = SIMD2(RoomWallExactSign.roundedQuotient(point.x, point.w), RoomWallExactSign.roundedQuotient(point.z, point.w))
        let bounding = voidEdges.filter { RoomWallExactSign.orientation($0.0, $0.1, point) <= 0 }
        func keeps(_ position: SIMD2<Double>) -> Bool {
            let candidate = RoomWallExactPoint(u: position.x, v: position.y)
            return bounding.allSatisfy { RoomWallExactSign.orientation($0.0, $0.1, candidate) <= 0 }
        }
        if keeps(nearest) {
            return nearest
        }
        var best: (position: SIMD2<Double>, cost: Int)?
        for i in -2...2 {
            for j in -2...2 {
                let position = SIMD2(stepped(nearest.x, i), stepped(nearest.y, j))
                guard keeps(position) else { continue }
                let cost = i * i + j * j
                if best.map({ cost < $0.cost }) ?? true {
                    best = (position, cost)
                }
            }
        }
        if let best {
            return best.position
        }
        // Two edges that meet at a corner can leave an exterior narrower than the square above, when the corner sits on both
        // of them. Each bounding edge then supplies grid points on its own line: its exact height above a grid abscissa near
        // the nearest point, and its exact abscissa beside a grid height near it. The nearest candidate that passes is used.
        var fallback: (position: SIMD2<Double>, distance: Double)?
        func consider(_ position: SIMD2<Double>) {
            guard keeps(position) else { return }
            let offset = position - nearest
            let distance = (offset * offset).sum()
            if fallback.map({ distance < $0.distance }) ?? true {
                fallback = (position, distance)
            }
        }
        for edge in bounding {
            for i in -2...2 {
                let x = stepped(nearest.x, i)
                guard let z = edgeHeight(edge, at: x) else { continue }
                for j in -2...2 {
                    consider(SIMD2(x, stepped(z, j)))
                }
            }
            for j in -2...2 {
                let z = stepped(nearest.y, j)
                guard let x = edgeAbscissa(edge, at: z) else { continue }
                for i in -2...2 {
                    consider(SIMD2(stepped(x, i), z))
                }
            }
        }
        guard let fallback else {
            throw RoomWallVolumeError.solidVerificationFailed(wall: wall)
        }
        return fallback.position
    }

    /// The double nearest to the height where an edge's line crosses the abscissa `x`, or nil when the line is parallel to the
    /// height axis. The line is `a x + b z + c = 0` in homogeneous coordinates, so the height is `-(a x + c) / b`, rounded once.
    private static func edgeHeight(_ edge: (RoomWallExactPoint, RoomWallExactPoint), at x: Double) -> Double? {
        let line = RoomWallExactSign.homogeneousLine(edge.0, edge.1)
        guard Exact.sign(line.b) != 0 else { return nil }
        let numerator = Exact.negated(Exact.sum(Exact.product(line.a, Exact.expansion(x)), line.c))
        return RoomWallExactSign.roundedQuotient(numerator, line.b)
    }

    /// The double nearest to the abscissa where an edge's line crosses the height `z`, or nil when the line is parallel to the
    /// abscissa axis. The abscissa is `-(b z + c) / a`, rounded once.
    private static func edgeAbscissa(_ edge: (RoomWallExactPoint, RoomWallExactPoint), at z: Double) -> Double? {
        let line = RoomWallExactSign.homogeneousLine(edge.0, edge.1)
        guard Exact.sign(line.a) != 0 else { return nil }
        let numerator = Exact.negated(Exact.sum(Exact.product(line.b, Exact.expansion(z)), line.c))
        return RoomWallExactSign.roundedQuotient(numerator, line.a)
    }

    /// The double that is `steps` grid steps from `value`, up for positive steps and down for negative ones.
    private static func stepped(_ value: Double, _ steps: Int) -> Double {
        var result = value
        for _ in 0..<abs(steps) {
            result = steps > 0 ? result.nextUp : result.nextDown
        }
        return result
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
