import Foundation

/// Neutral shell generators for slabs, ceilings, soffits, columns, chases, and cove base.
///
/// Each generator checks its inputs before it builds anything and throws `RoomNeutralMeshError`, so a
/// failed call returns no partial components. Closed solids come from footprint extrusion or the
/// profile sweep. ACT grids keep only whole modules that lie inside the outline and clear every hole.
public enum RoomArchitecturalShellMeshes {
    /// Thickness of a flat drywall ceiling panel, 1/2 in in meters.
    public static let drywallThicknessMeters = 0.0127
    /// Faceted segments for a round column. A multiple of four keeps its axis-aligned extents exact.
    public static let roundColumnSegments = 24
    /// Cove projection from the wall face, 1/2 in in meters.
    public static let coveProjectionMeters = 0.0127

    /// Every shell component of a scene. Families come in this order: slabs, ceilings, soffits, columns,
    /// chases, then cove bases along each wall. Within a family, the scene's sorted identifiers apply.
    public static func components(for scene: RoomArchitecturalScene) throws -> [RoomArchitecturalShellComponent] {
        try components(for: scene, gridMaterialID: RoomCeilingGridMaterialBinding.canonicalMaterialID())
    }

    /// Every shell component of a scene, with each ACT tee bound to `gridMaterialID`. The generator resolves that
    /// identifier against the declared materials before it calls this, so an undeclared grid never reaches a mesh.
    static func components(
        for scene: RoomArchitecturalScene,
        gridMaterialID: RoomArchitecturalIdentifier
    ) throws -> [RoomArchitecturalShellComponent] {
        var result: [RoomArchitecturalShellComponent] = []
        for element in scene.slabs {
            result += try slab(element)
        }
        for element in scene.ceilings {
            result += try ceiling(element, gridMaterialID: gridMaterialID)
        }
        for element in scene.soffits {
            result += try soffit(element)
        }
        for element in scene.columns {
            result += try column(element)
        }
        for element in scene.chases {
            result += try chase(element)
        }
        result += try RoomArchitecturalCoveMeshes.components(for: scene)
        return result
    }

    /// A slab whose top surface sits at its elevation, so the solid hangs below that plane.
    public static func slab(_ slab: RoomArchitecturalSlab) throws -> [RoomArchitecturalShellComponent] {
        let name = slab.id.rawValue
        try requireFinite([slab.elevationMeters, slab.thicknessMeters], name: name)
        try requirePositive(slab.thicknessMeters, name: name)
        let mesh = try extrude(
            name: name,
            footprint: slab.footprint,
            bottom: slab.elevationMeters - slab.thicknessMeters,
            height: slab.thicknessMeters,
            slot: 0
        )
        return [makeComponent(.slab, mesh, slab.materialID, closed: true)]
    }

    /// A ceiling plane. Drywall and ACT surfaces sit above it, and an exposed plenum is an open face on it.
    public static func ceiling(_ ceiling: RoomArchitecturalCeiling) throws -> [RoomArchitecturalShellComponent] {
        try RoomArchitecturalShellMeshes.ceiling(
            ceiling,
            gridMaterialID: RoomCeilingGridMaterialBinding.canonicalMaterialID()
        )
    }

    /// A ceiling plane whose ACT tees draw `gridMaterialID`. Tiles and other surfaces keep their own material.
    static func ceiling(
        _ ceiling: RoomArchitecturalCeiling,
        gridMaterialID: RoomArchitecturalIdentifier
    ) throws -> [RoomArchitecturalShellComponent] {
        let name = ceiling.id.rawValue
        try requireFinite([ceiling.elevationMeters], name: name)
        switch ceiling.variant {
        case .flatDrywall:
            try requireNoGridPitch(ceiling, name: name)
            let mesh = try extrude(
                name: name,
                footprint: ceiling.footprint,
                bottom: ceiling.elevationMeters,
                height: drywallThicknessMeters,
                slot: 0
            )
            return [makeComponent(.drywallPanel, mesh, ceiling.materialID, closed: true)]
        case .exposedPlenum:
            try requireNoGridPitch(ceiling, name: name)
            let mesh = try exposedPlenumMesh(
                name: name,
                footprint: ceiling.footprint,
                elevation: ceiling.elevationMeters
            )
            return [makeComponent(.exposedPlenum, mesh, ceiling.materialID, closed: false)]
        case .actTwoByFour:
            return try actCeiling(ceiling, expected: .twoByFour, name: name, gridMaterialID: gridMaterialID)
        case .actTwoByTwo:
            return try actCeiling(ceiling, expected: .twoByTwo, name: name, gridMaterialID: gridMaterialID)
        }
    }

    /// A soffit or bulkhead between its bottom and top elevations.
    public static func soffit(_ soffit: RoomArchitecturalSoffit) throws -> [RoomArchitecturalShellComponent] {
        let name = soffit.id.rawValue
        try requireFinite([soffit.bottomElevationMeters, soffit.topElevationMeters], name: name)
        let height = soffit.topElevationMeters - soffit.bottomElevationMeters
        try requirePositive(height, name: name)
        let mesh = try extrude(
            name: name,
            footprint: soffit.footprint,
            bottom: soffit.bottomElevationMeters,
            height: height,
            slot: 0
        )
        return [makeComponent(.soffit, mesh, soffit.materialID, closed: true)]
    }

    /// A rectangular or round column, standing on its base elevation.
    public static func column(_ column: RoomArchitecturalColumn) throws -> [RoomArchitecturalShellComponent] {
        let name = column.id.rawValue
        let base = column.baseElevationMeters
        let center = column.center
        try requireFinite([base, column.heightMeters, center.x, center.z], name: name)
        try requirePositive(column.heightMeters, name: name)
        let sweep = SIMD3<Double>(0, column.heightMeters, 0)
        switch column.section {
        case let .rectangular(section):
            try requireFinite([section.widthMeters, section.depthMeters, section.rotationRadians], name: name)
            try requirePositive(section.widthMeters, name: name)
            try requirePositive(section.depthMeters, name: name)
            // Local X is (cos θ, 0, -sin θ) and local Z is (sin θ, 0, cos θ), the schema's rotation convention.
            let cosine = cos(section.rotationRadians)
            let sine = sin(section.rotationRadians)
            let halfWidth = section.widthMeters / 2
            let halfDepth = section.depthMeters / 2
            let corners: [(width: Double, depth: Double)] = [
                (-halfWidth, -halfDepth), (halfWidth, -halfDepth), (halfWidth, halfDepth), (-halfWidth, halfDepth)
            ]
            let profile = corners.map { corner in
                SIMD3<Double>(
                    center.x + corner.width * cosine + corner.depth * sine,
                    base,
                    center.z - corner.width * sine + corner.depth * cosine
                )
            }
            let mesh = try RoomNeutralProfilePrism.make(
                name: name,
                profile: profile,
                sweep: sweep,
                slots: RoomNeutralPolygonMaterialSlots()
            )
            return [makeComponent(.rectangularColumn, mesh, column.materialID, closed: true)]
        case let .round(section):
            try requireFinite([section.diameterMeters], name: name)
            try requirePositive(section.diameterMeters, name: name)
            let radius = section.diameterMeters / 2
            let segments = roundColumnSegments
            let profile = (0..<segments).map { index -> SIMD3<Double> in
                let angle = 2 * Double.pi * Double(index) / Double(segments)
                return SIMD3<Double>(center.x + radius * cos(angle), base, center.z + radius * sin(angle))
            }
            let mesh = try RoomNeutralProfilePrism.make(
                name: name,
                profile: profile,
                sweep: sweep,
                slots: RoomNeutralPolygonMaterialSlots()
            )
            return [makeComponent(.roundColumn, mesh, column.materialID, closed: true)]
        }
    }

    /// A wet-wall or plumbing chase, extruded from its footprint over its height.
    public static func chase(_ chase: RoomArchitecturalChase) throws -> [RoomArchitecturalShellComponent] {
        let name = chase.id.rawValue
        try requireFinite([chase.baseElevationMeters, chase.heightMeters], name: name)
        try requirePositive(chase.heightMeters, name: name)
        let mesh = try extrude(
            name: name,
            footprint: chase.footprint,
            bottom: chase.baseElevationMeters,
            height: chase.heightMeters,
            slot: 0
        )
        return [makeComponent(.chase, mesh, chase.materialID, closed: true)]
    }

    // MARK: Shared checks and builders

    static func requireFinite(_ values: [Double], name: String) throws {
        guard values.allSatisfy(\.isFinite) else {
            throw RoomNeutralMeshError.nonFiniteValue(name: name)
        }
    }

    static func requirePositive(_ value: Double, name: String) throws {
        guard value > 0 else {
            throw RoomNeutralMeshError.degenerateGeometry(name: name)
        }
    }

    static func makeComponent(
        _ kind: RoomArchitecturalShellComponentKind,
        _ mesh: RoomNeutralMesh,
        _ materialID: RoomArchitecturalIdentifier?,
        closed: Bool
    ) -> RoomArchitecturalShellComponent {
        RoomArchitecturalShellComponent(kind: kind, mesh: mesh, materialID: materialID, isClosedSolid: closed)
    }

    private static func extrude(
        name: String,
        footprint: RoomArchitecturalFootprint,
        bottom: Double,
        height: Double,
        slot: Int
    ) throws -> RoomNeutralMesh {
        do {
            return try RoomNeutralPolygonExtrusion.extrude(
                name: name,
                footprint: footprint,
                bottomElevationMeters: bottom,
                heightMeters: height,
                materialSlots: RoomNeutralPolygonMaterialSlots(top: slot, bottom: slot, wall: slot, reveal: slot)
            )
        } catch let error as RoomNeutralPolygonError {
            throw RoomNeutralMeshError(polygonError: error, name: name)
        }
    }

    private static func exposedPlenumMesh(
        name: String,
        footprint: RoomArchitecturalFootprint,
        elevation: Double
    ) throws -> RoomNeutralMesh {
        let region = try RoomNeutralFootprintRegion.make(footprint, name: name)
        let vertexCount = region.plan.count
        // Triangles are counterclockwise in plan, so their right-hand normal points down, out of the room.
        return try RoomNeutralMesh(
            name: name,
            positions: region.plan.map { SIMD3<Double>($0.x, elevation, $0.z) },
            normals: Array(repeating: SIMD3<Double>(0, -1, 0), count: vertexCount),
            tangents: Array(repeating: SIMD4<Double>(1, 0, 0, 1), count: vertexCount),
            uv0: region.plan.map { SIMD2<Double>($0.x, $0.z) },
            indices: region.triangles.map { UInt32($0) },
            submeshes: [RoomNeutralSubmesh(materialSlot: 0, indexStart: 0, indexCount: region.triangles.count)]
        )
    }

    private static func actCeiling(
        _ ceiling: RoomArchitecturalCeiling,
        expected: RoomArchitecturalCeilingGridPitch,
        name: String,
        gridMaterialID: RoomArchitecturalIdentifier
    ) throws -> [RoomArchitecturalShellComponent] {
        guard ceiling.gridPitch == expected else {
            throw RoomNeutralMeshError.invalidMesh(name: name, reason: "ACT ceiling requires its exact grid pitch")
        }
        return try RoomArchitecturalACTGrid.components(for: ceiling, pitch: expected, gridMaterialID: gridMaterialID)
    }

    private static func requireNoGridPitch(_ ceiling: RoomArchitecturalCeiling, name: String) throws {
        guard ceiling.gridPitch == nil else {
            throw RoomNeutralMeshError.invalidMesh(name: name, reason: "non-ACT ceiling must not declare a grid pitch")
        }
    }
}
