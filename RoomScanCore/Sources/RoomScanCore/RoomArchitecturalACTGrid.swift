import Foundation

/// ACT grids for 2-by-4 and 2-by-2 ceilings.
///
/// The module lattice is centered in the outline's bounding box. Margins beyond whole modules become partial
/// cells, and a footprint narrower than one module is a single cell. Every cell emits its closed intersection with
/// the footprint, so no ceiling area is dropped. Whole modules stay exact boxes at the nominal pitch.
///
/// Tees run along the axis-aligned tile edges, so they follow the grid, the margins, and every hole. Each tee is a
/// flange on the tile tops with a web above it. Flanges and webs are clipped to the footprint, and a cross stops
/// where it meets a main, so no tee lies outside the contour or inside a shaft and no two tees overlap in volume.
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

        let elevation = ceiling.elevationMeters
        let tileTop = elevation + tileThicknessMeters
        var layout = RoomArchitecturalACTTeeLayout()
        var result: [RoomArchitecturalShellComponent] = []
        for row in zCuts.indices.dropLast() {
            for column in xCuts.indices.dropLast() {
                let cell = RoomArchitecturalACTPlanClip.Rectangle(
                    minX: xCuts[column],
                    maxX: xCuts[column + 1],
                    minZ: zCuts[row],
                    maxZ: zCuts[row + 1]
                )
                let pieces = try RoomArchitecturalACTPlanClip.pieces(in: cell, triangles: triangles, name: name)
                for (index, piece) in pieces.enumerated() {
                    let mesh = try solid(
                        name: "\(name).tile.\(column).\(row).\(index)",
                        piece: piece,
                        bottom: elevation,
                        height: tileThicknessMeters,
                        slot: tileSlot
                    )
                    result.append(RoomArchitecturalShellMeshes.makeComponent(.actTile, mesh, ceiling.materialID, closed: true))
                    layout.record(piece, column: column, row: row)
                }
            }
        }

        let flangeHalf = teeFlangeWidthMeters / 2
        let webHalf = teeWebThicknessMeters / 2
        let flanges = layout.plan(halfWidth: flangeHalf)
        let webs = layout.plan(halfWidth: webHalf)
        let webBottom = tileTop + teeFlangeHeightMeters
        let webHeight = teeHeightMeters - teeFlangeHeightMeters
        for index in flanges.mains.indices {
            result += try teeComponents(
                member: "\(name).main.\(index)",
                kind: .actMainTee,
                part: "flange",
                rectangle: mainRectangle(flanges.mains[index], halfWidth: flangeHalf),
                bottom: tileTop,
                height: teeFlangeHeightMeters,
                materialID: gridMaterialID,
                triangles: triangles
            )
        }
        for index in webs.mains.indices {
            result += try teeComponents(
                member: "\(name).main.\(index)",
                kind: .actMainTee,
                part: "web",
                rectangle: mainRectangle(webs.mains[index], halfWidth: webHalf),
                bottom: webBottom,
                height: webHeight,
                materialID: gridMaterialID,
                triangles: triangles
            )
        }
        for index in flanges.crosses.indices {
            result += try teeComponents(
                member: "\(name).cross.\(index)",
                kind: .actCrossTee,
                part: "flange",
                rectangle: crossRectangle(flanges.crosses[index], halfWidth: flangeHalf),
                bottom: tileTop,
                height: teeFlangeHeightMeters,
                materialID: gridMaterialID,
                triangles: triangles
            )
        }
        for index in webs.crosses.indices {
            result += try teeComponents(
                member: "\(name).cross.\(index)",
                kind: .actCrossTee,
                part: "web",
                rectangle: crossRectangle(webs.crosses[index], halfWidth: webHalf),
                bottom: webBottom,
                height: webHeight,
                materialID: gridMaterialID,
                triangles: triangles
            )
        }
        return result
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

    /// The plan rectangle of a main flange or web: its width straddles the main line, and its length follows the run.
    private static func mainRectangle(
        _ run: RoomArchitecturalACTTeeLayout.Run,
        halfWidth: Double
    ) -> RoomArchitecturalACTPlanClip.Rectangle {
        RoomArchitecturalACTPlanClip.Rectangle(
            minX: run.line - halfWidth,
            maxX: run.line + halfWidth,
            minZ: run.lower,
            maxZ: run.upper
        )
    }

    /// The plan rectangle of a cross flange or web: its width straddles the cross line, and its length follows the run.
    private static func crossRectangle(
        _ run: RoomArchitecturalACTTeeLayout.Run,
        halfWidth: Double
    ) -> RoomArchitecturalACTPlanClip.Rectangle {
        RoomArchitecturalACTPlanClip.Rectangle(
            minX: run.lower,
            maxX: run.upper,
            minZ: run.line - halfWidth,
            maxZ: run.line + halfWidth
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
        triangles: [[RoomArchitecturalPlanPoint]]
    ) throws -> [RoomArchitecturalShellComponent] {
        let pieces = try RoomArchitecturalACTPlanClip.pieces(in: rectangle, triangles: triangles, name: member)
        return try pieces.enumerated().map { index, piece in
            let mesh = try solid(
                name: "\(member).\(index).\(part)",
                piece: piece,
                bottom: bottom,
                height: height,
                slot: teeSlot
            )
            return RoomArchitecturalShellMeshes.makeComponent(kind, mesh, materialID, closed: true)
        }
    }

    /// A closed solid for one plan piece, from `bottom` up by `height`. Axis-aligned rectangles stay exact boxes.
    private static func solid(
        name: String,
        piece: RoomArchitecturalACTPlanClip.Piece,
        bottom: Double,
        height: Double,
        slot: Int
    ) throws -> RoomNeutralMesh {
        if piece.holes.isEmpty, let box = axisAlignedRectangle(piece.outer) {
            return try RoomNeutralMeshBuilder.box(
                name: name,
                materialSlot: slot,
                min: SIMD3(box.minX, bottom, box.minZ),
                max: SIMD3(box.maxX, bottom + height, box.maxZ)
            )
        }
        let holes = try piece.holes.enumerated().map { index, ring in
            RoomArchitecturalFootprintHole(
                id: try RoomArchitecturalIdentifier(validating: "hole.\(index)"),
                kind: .void,
                polygonCorners: ring
            )
        }
        do {
            return try RoomNeutralPolygonExtrusion.extrude(
                name: name,
                footprint: RoomArchitecturalFootprint(polygonCorners: piece.outer, holes: holes),
                bottomElevationMeters: bottom,
                heightMeters: height,
                materialSlots: RoomNeutralPolygonMaterialSlots(top: slot, bottom: slot, wall: slot, reveal: slot)
            )
        } catch let error as RoomNeutralPolygonError {
            throw RoomNeutralMeshError(polygonError: error, name: name)
        }
    }

    /// The bounds of a four-corner ring whose edges alternate between plan axes, or nil for any other ring.
    private static func axisAlignedRectangle(
        _ ring: [RoomArchitecturalPlanPoint]
    ) -> RoomArchitecturalACTPlanClip.Rectangle? {
        guard ring.count == 4 else {
            return nil
        }
        var alongX: [Bool] = []
        for index in 0..<4 {
            let start = ring[index]
            let end = ring[(index + 1) % 4]
            guard (start.x == end.x) != (start.z == end.z) else {
                return nil
            }
            alongX.append(start.z == end.z)
        }
        guard alongX[0] != alongX[1], alongX[1] != alongX[2], alongX[2] != alongX[3], alongX[3] != alongX[0] else {
            return nil
        }
        let xs = ring.map(\.x)
        let zs = ring.map(\.z)
        return RoomArchitecturalACTPlanClip.Rectangle(
            minX: xs.min() ?? 0,
            maxX: xs.max() ?? 0,
            minZ: zs.min() ?? 0,
            maxZ: zs.max() ?? 0
        )
    }
}
