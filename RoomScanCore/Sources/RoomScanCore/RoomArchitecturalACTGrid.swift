import Foundation

/// ACT grids for 2-by-4 and 2-by-2 ceilings.
///
/// The module lattice is centered in the outline's bounding box. Margins beyond whole modules become partial
/// cells, and a footprint narrower than one module is a single cell. Every cell emits its closed intersection with
/// the footprint, so no ceiling area is dropped. Whole modules stay exact boxes at the nominal pitch.
///
/// Tees run along the axis-aligned tile edges, so they follow the grid, the margins, and every hole. Each tee has a
/// flange whose room-facing bottom lies on the ceiling plane, and a web above the tiles. Tiles seat on the flange
/// tops, so no tile overlaps a flange in volume. Each main and cross occupies its strip once, and a cross stops
/// where it meets a main, so no tee lies outside the contour or inside a shaft.
enum RoomArchitecturalACTGrid {
    /// Bounds the module lattice before any tile or tee is built.
    static let maximumModuleCount = 4_096
    /// Tile thickness of 5/8 in.
    static let tileThicknessMeters = 0.015875
    /// Tee flange width of 15/16 in.
    static let teeFlangeWidthMeters = 0.0238125
    /// Tee flange height of 1/8 in.
    static let teeFlangeHeightMeters = 0.003175
    /// Tee web thickness of 1/8 in.
    static let teeWebThicknessMeters = 0.003175
    /// Tee height of 1 1/2 in, measured up from the tile top.
    static let teeHeightMeters = 0.0381

    private static let tileSlot = 0
    /// Tee submeshes use their own local slot, distinct from the tile slot. The scene record that a tee draws is
    /// the grid material ID the caller passes, so a tee never inherits its tile's finish.
    private static let teeSlot = 1

    /// The tiles of one ACT ceiling and its main and cross tees. Tiles draw the ceiling's material, and every tee
    /// draws `gridMaterialID`, which the generator has already checked against the declared materials.
    static func components(
        for ceiling: RoomArchitecturalCeiling,
        pitch: RoomArchitecturalCeilingGridPitch,
        gridMaterialID: RoomArchitecturalIdentifier
    ) throws -> [RoomArchitecturalShellComponent] {
        let name = ceiling.id.rawValue
        let region = try RoomNeutralFootprintRegion.make(ceiling.footprint, name: name)
        let plan = region.plan
        let triangles = stride(from: 0, to: region.triangles.count, by: 3).map { start in
            [plan[region.triangles[start]], plan[region.triangles[start + 1]], plan[region.triangles[start + 2]]]
        }

        var minX = plan[0].x
        var maxX = plan[0].x
        var minZ = plan[0].z
        var maxZ = plan[0].z
        for point in plan {
            minX = min(minX, point.x)
            maxX = max(maxX, point.x)
            minZ = min(minZ, point.z)
            maxZ = max(maxZ, point.z)
        }
        let moduleX = pitch.widthMeters
        let moduleZ = pitch.lengthMeters
        // The epsilon absorbs rounding in the quotient, so an exact fit keeps its last module.
        let columnQuotient = ((maxX - minX) / moduleX + 1e-9).rounded(.down)
        let rowQuotient = ((maxZ - minZ) / moduleZ + 1e-9).rounded(.down)
        // A side narrower than one module still holds one cell, so it counts as one module toward the cap.
        guard max(columnQuotient, 1) * max(rowQuotient, 1) <= Double(maximumModuleCount) else {
            throw RoomNeutralMeshError.limitExceeded(name: name)
        }
        let xCuts = cellBoundaries(from: minX, to: maxX, pitch: moduleX, count: Int(columnQuotient))
        let zCuts = cellBoundaries(from: minZ, to: maxZ, pitch: moduleZ, count: Int(rowQuotient))

        // Tiles sit on the flange tops, so the flanges hang at the ceiling plane and no tile overlaps one.
        let elevation = ceiling.elevationMeters
        let tileBottom = elevation + teeFlangeHeightMeters
        let tileTop = tileBottom + tileThicknessMeters
        let webHeight = teeHeightMeters - teeFlangeHeightMeters
        var layout = RoomArchitecturalACTTeeLayout()
        var result: [RoomArchitecturalShellComponent] = []
        let tileCells = zCuts.indices.dropLast().flatMap { row in
            xCuts.indices.dropLast().map { column in
                cellRectangle(column: column, row: row, xCuts: xCuts, zCuts: zCuts)
            }
        }
        let tileCrossings = RoomArchitecturalACTCrossingTable(triangles: triangles, rectangles: tileCells, name: name)
        for row in zCuts.indices.dropLast() {
            for column in xCuts.indices.dropLast() {
                let cell = cellRectangle(column: column, row: row, xCuts: xCuts, zCuts: zCuts)
                let pieces = try RoomArchitecturalACTPlanClip.pieces(
                    in: cell,
                    triangles: triangles,
                    crossings: tileCrossings,
                    name: name
                )
                var index = 0
                for piece in pieces {
                    for solid in piece.solids {
                        let mesh = try closedSolid(
                            name: "\(name).tile.\(column).\(row).\(index)",
                            solid: solid,
                            points: piece.points,
                            bottom: tileBottom,
                            height: tileThicknessMeters,
                            slot: tileSlot
                        )
                        result.append(RoomArchitecturalShellMeshes.makeComponent(.actTile, mesh, ceiling.materialID, closed: true))
                        index += 1
                    }
                    layout.record(piece.rings, column: column, row: row)
                }
            }
        }

        let flangeHalf = teeFlangeWidthMeters / 2
        let webHalf = teeWebThicknessMeters / 2
        let flanges = layout.plan(halfWidth: flangeHalf)
        let webs = layout.plan(halfWidth: webHalf)
        let teeRectangles: [RoomArchitecturalACTPlanClip.Rectangle] =
            flanges.mains.map { mainRectangle($0) }
            + webs.mains.map { mainRectangle($0) }
            + flanges.crosses.map { crossRectangle($0) }
            + webs.crosses.map { crossRectangle($0) }
        let teeCrossings = RoomArchitecturalACTCrossingTable(triangles: triangles, rectangles: teeRectangles, name: name)
        for index in flanges.mains.indices {
            result += try teeComponents(
                member: "\(name).main.\(index)",
                kind: .actMainTee,
                part: "flange",
                rectangle: mainRectangle(flanges.mains[index]),
                bottom: elevation,
                height: teeFlangeHeightMeters,
                materialID: gridMaterialID,
                triangles: triangles,
                crossings: teeCrossings
            )
        }
        for index in webs.mains.indices {
            result += try teeComponents(
                member: "\(name).main.\(index)",
                kind: .actMainTee,
                part: "web",
                rectangle: mainRectangle(webs.mains[index]),
                bottom: tileTop,
                height: webHeight,
                materialID: gridMaterialID,
                triangles: triangles,
                crossings: teeCrossings
            )
        }
        for index in flanges.crosses.indices {
            result += try teeComponents(
                member: "\(name).cross.\(index)",
                kind: .actCrossTee,
                part: "flange",
                rectangle: crossRectangle(flanges.crosses[index]),
                bottom: elevation,
                height: teeFlangeHeightMeters,
                materialID: gridMaterialID,
                triangles: triangles,
                crossings: teeCrossings
            )
        }
        for index in webs.crosses.indices {
            result += try teeComponents(
                member: "\(name).cross.\(index)",
                kind: .actCrossTee,
                part: "web",
                rectangle: crossRectangle(webs.crosses[index]),
                bottom: tileTop,
                height: webHeight,
                materialID: gridMaterialID,
                triangles: triangles,
                crossings: teeCrossings
            )
        }
        return result
    }

    /// The rectangle of the tile cell at `column` and `row`, bounded by consecutive cut lines.
    private static func cellRectangle(
        column: Int,
        row: Int,
        xCuts: [Double],
        zCuts: [Double]
    ) -> RoomArchitecturalACTPlanClip.Rectangle {
        RoomArchitecturalACTPlanClip.Rectangle(
            minX: xCuts[column],
            maxX: xCuts[column + 1],
            minZ: zCuts[row],
            maxZ: zCuts[row + 1]
        )
    }

    /// Cell boundaries along one axis. Whole modules are centered, and any margin splits evenly at both ends.
    /// A footprint narrower than one module is a single cell.
    private static func cellBoundaries(from low: Double, to high: Double, pitch: Double, count: Int) -> [Double] {
        guard count > 0 else {
            return [low, high]
        }
        let origin = low + (high - low - Double(count) * pitch) / 2
        var candidates = [low, high]
        for index in 0...count {
            candidates.append(origin + Double(index) * pitch)
        }
        var cuts: [Double] = []
        for value in candidates.sorted() {
            let clamped = min(max(value, low), high)
            if let last = cuts.last, clamped - last <= RoomArchitecturalACTTeeLayout.tolerance {
                continue
            }
            cuts.append(clamped)
        }
        // Keep the outline's exact extremes, so the outer edges match the contour bit for bit.
        if cuts.count >= 2 {
            cuts[0] = low
            cuts[cuts.count - 1] = high
        }
        return cuts
    }

    /// The plan rectangle of a main flange or web: its breadth is the member's allocated width, and its length follows
    /// the run.
    private static func mainRectangle(
        _ member: RoomArchitecturalACTTeeLayout.Member
    ) -> RoomArchitecturalACTPlanClip.Rectangle {
        RoomArchitecturalACTPlanClip.Rectangle(
            minX: member.breadthLower,
            maxX: member.breadthUpper,
            minZ: member.run.lower,
            maxZ: member.run.upper
        )
    }

    /// The plan rectangle of a cross flange or web: its breadth is the member's allocated width, and its length follows
    /// the run.
    private static func crossRectangle(
        _ member: RoomArchitecturalACTTeeLayout.Member
    ) -> RoomArchitecturalACTPlanClip.Rectangle {
        RoomArchitecturalACTPlanClip.Rectangle(
            minX: member.run.lower,
            maxX: member.run.upper,
            minZ: member.breadthLower,
            maxZ: member.breadthUpper
        )
    }

    /// Clips one tee member to the footprint and returns a closed solid for each piece that remains.
    private static func teeComponents(
        member: String,
        kind: RoomArchitecturalShellComponentKind,
        part: String,
        rectangle: RoomArchitecturalACTPlanClip.Rectangle,
        bottom: Double,
        height: Double,
        materialID: RoomArchitecturalIdentifier,
        triangles: [[RoomArchitecturalPlanPoint]],
        crossings: RoomArchitecturalACTCrossingTable
    ) throws -> [RoomArchitecturalShellComponent] {
        let pieces = try RoomArchitecturalACTPlanClip.pieces(
            in: rectangle,
            triangles: triangles,
            crossings: crossings,
            name: member
        )
        var result: [RoomArchitecturalShellComponent] = []
        for piece in pieces {
            for solid in piece.solids {
                let mesh = try closedSolid(
                    name: "\(member).\(result.count).\(part)",
                    solid: solid,
                    points: piece.points,
                    bottom: bottom,
                    height: height,
                    slot: teeSlot
                )
                result.append(RoomArchitecturalShellMeshes.makeComponent(kind, mesh, materialID, closed: true))
            }
        }
        return result
    }

    /// A closed solid for one plan solid, from `bottom` up by `height`. An axis-aligned rectangle stays an exact box.
    /// Any other solid is a prism over its fan triangles, with one wall per boundary edge. Its outer loops are walls
    /// of the outer submesh, and its holes are walls of the reveal submesh.
    private static func closedSolid(
        name: String,
        solid: RoomArchitecturalACTPlanClip.Solid,
        points: [RoomArchitecturalPlanPoint],
        bottom: Double,
        height: Double,
        slot: Int
    ) throws -> RoomNeutralMesh {
        if solid.loops.count == 1, !solid.loops[0].isHole,
           let box = axisAlignedRectangle(solid.loops[0].indices.map { points[$0] }) {
            return try RoomNeutralMeshBuilder.box(
                name: name,
                materialSlot: slot,
                min: SIMD3(box.minX, bottom, box.minZ),
                max: SIMD3(box.maxX, bottom + height, box.maxZ)
            )
        }
        let top = bottom + height
        var buffers = PrismBuffers()
        // Cap vertices: one set at the top, then one at the bottom, both indexed like `points`.
        for point in points {
            buffers.append(
                position: SIMD3(point.x, top, point.z),
                normal: SIMD3(0, 1, 0),
                tangent: SIMD4(1, 0, 0, -1),
                uv: SIMD2(point.x, point.z)
            )
        }
        let bottomBase = UInt32(points.count)
        for point in points {
            buffers.append(
                position: SIMD3(point.x, bottom, point.z),
                normal: SIMD3(0, -1, 0),
                tangent: SIMD4(1, 0, 0, 1),
                uv: SIMD2(point.x, point.z)
            )
        }
        // The top faces +Y, so its triangles wind clockwise in plan: swap the last two corners.
        for triangle in solid.triangles {
            buffers.indices.append(contentsOf: [UInt32(triangle[0]), UInt32(triangle[2]), UInt32(triangle[1])])
        }
        for triangle in solid.triangles {
            buffers.indices.append(contentsOf: [
                bottomBase + UInt32(triangle[0]),
                bottomBase + UInt32(triangle[1]),
                bottomBase + UInt32(triangle[2])
            ])
        }
        let capIndexCount = solid.triangles.count * 3

        let outerStart = buffers.indices.count
        for loop in solid.loops where !loop.isHole {
            buffers.appendWalls(loop.indices.map { points[$0] }, bottom: bottom, top: top)
        }
        let outerCount = buffers.indices.count - outerStart
        let revealStart = buffers.indices.count
        for loop in solid.loops where loop.isHole {
            buffers.appendWalls(loop.indices.map { points[$0] }, bottom: bottom, top: top)
        }
        let revealCount = buffers.indices.count - revealStart

        var submeshes = [
            RoomNeutralSubmesh(materialSlot: slot, indexStart: 0, indexCount: capIndexCount),
            RoomNeutralSubmesh(materialSlot: slot, indexStart: capIndexCount, indexCount: capIndexCount),
            RoomNeutralSubmesh(materialSlot: slot, indexStart: 2 * capIndexCount, indexCount: outerCount)
        ]
        if revealCount > 0 {
            submeshes.append(RoomNeutralSubmesh(materialSlot: slot, indexStart: revealStart, indexCount: revealCount))
        }
        let mesh = try RoomNeutralMesh(
            name: name,
            positions: buffers.positions,
            normals: buffers.normals,
            tangents: buffers.tangents,
            uv0: buffers.uv0,
            indices: buffers.indices,
            submeshes: submeshes
        )

        // The exact area of the fan times the stored height, rounded once, must equal the solid's volume.
        var doubledArea = RoomClearanceExactArithmetic.expansion(0)
        for triangle in solid.triangles {
            doubledArea = RoomClearanceExactArithmetic.sum(
                doubledArea,
                RoomNeutralPolygonTriangulator.exactDoubledArea(triangle.map { points[$0] })
            )
        }
        let storedHeight = RoomClearanceExactArithmetic.difference(
            RoomClearanceExactArithmetic.expansion(top),
            RoomClearanceExactArithmetic.expansion(bottom)
        )
        let expectedVolume = RoomClearanceExactArithmetic.rounded(
            RoomClearanceExactArithmetic.product(doubledArea, storedHeight).map { $0 / 2 }
        )
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        guard report.isClosedManifold,
              report.isOutwardOriented,
              abs(report.signedVolume - expectedVolume) <= 1e-9 * max(1, abs(expectedVolume))
        else {
            throw RoomNeutralMeshError.invalidMesh(name: name, reason: "clipped tee or tile is not a closed outward solid")
        }
        return mesh
    }

    /// The bounds of a rectangle, or nil for any other ring. Points that continue straight through their neighbors are
    /// not corners, so a rectangle with extra points along its sides still counts.
    private static func axisAlignedRectangle(
        _ ring: [RoomArchitecturalPlanPoint]
    ) -> RoomArchitecturalACTPlanClip.Rectangle? {
        let corners = ring.indices.compactMap { index -> RoomArchitecturalPlanPoint? in
            let before = ring[(index + ring.count - 1) % ring.count]
            let after = ring[(index + 1) % ring.count]
            let straight = RoomClearanceExactPredicates.orientation(
                RoomClearanceExactPoint(ring[index]),
                RoomClearanceExactPoint(before),
                RoomClearanceExactPoint(after)
            ) == 0
            return straight ? nil : ring[index]
        }
        guard corners.count == 4 else {
            return nil
        }
        var alongX: [Bool] = []
        for index in 0..<4 {
            let start = corners[index]
            let end = corners[(index + 1) % 4]
            guard (start.x == end.x) != (start.z == end.z) else {
                return nil
            }
            alongX.append(start.z == end.z)
        }
        guard alongX[0] != alongX[1], alongX[1] != alongX[2], alongX[2] != alongX[3], alongX[3] != alongX[0] else {
            return nil
        }
        let xs = corners.map(\.x)
        let zs = corners.map(\.z)
        return RoomArchitecturalACTPlanClip.Rectangle(
            minX: xs.min() ?? 0,
            maxX: xs.max() ?? 0,
            minZ: zs.min() ?? 0,
            maxZ: zs.max() ?? 0
        )
    }
}

/// Growing vertex and index arrays for one prism. Walls get their own vertices, so each keeps a sharp normal.
private struct PrismBuffers {
    var positions: [SIMD3<Double>] = []
    var normals: [SIMD3<Double>] = []
    var tangents: [SIMD4<Double>] = []
    var uv0: [SIMD2<Double>] = []
    var indices: [UInt32] = []

    /// Appends one vertex and returns its index.
    @discardableResult
    mutating func append(
        position: SIMD3<Double>,
        normal: SIMD3<Double>,
        tangent: SIMD4<Double>,
        uv: SIMD2<Double>
    ) -> UInt32 {
        positions.append(position)
        normals.append(normal)
        tangents.append(tangent)
        uv0.append(uv)
        return UInt32(positions.count - 1)
    }

    /// Two triangles per directed edge of `loop`. The solid lies on the left of each edge, so the right-hand normal
    /// points out of the material on an outer loop and into the void on a hole.
    mutating func appendWalls(_ loop: [RoomArchitecturalPlanPoint], bottom: Double, top: Double) {
        for index in loop.indices {
            let start = loop[index]
            let end = loop[(index + 1) % loop.count]
            let dx = end.x - start.x
            let dz = end.z - start.z
            let length = (dx * dx + dz * dz).squareRoot()
            let tx = dx / length
            let tz = dz / length
            let normal = SIMD3<Double>(tz, 0, -tx)
            // cross(normal, tangent) is -Y, so w = -1 makes the bitangent +Y and V rises with height.
            let tangent = SIMD4<Double>(tx, 0, tz, -1)
            let base = UInt32(positions.count)
            for (point, height) in [(start, bottom), (end, bottom), (end, top), (start, top)] {
                append(
                    position: SIMD3(point.x, height, point.z),
                    normal: normal,
                    tangent: tangent,
                    uv: SIMD2(point.x * tx + point.z * tz, height)
                )
            }
            indices.append(contentsOf: [base, base + 2, base + 1, base, base + 3, base + 2])
        }
    }
}
