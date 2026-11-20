import Foundation

/// Dimension-based room templates. Dimensions are entered in inches and stored as canonical meters.
public enum RoomArchitecturalRoomTemplate: Sendable, Equatable {
    /// A rectangle with its south-west interior corner at the origin, walled on all four sides.
    case rectangular(widthInches: Double, depthInches: Double, ceilingHeightInches: Double)
}

/// Builds new architectural scenes from explicit dimensions. No capture evidence is consulted.
public enum RoomArchitecturalRoomFactory {
    /// Default materials every factory scene carries, so new walls can reference finishes at once.
    public enum Palette {
        public static let paintMaterialID = "mat.room.paint"
        public static let metalMaterialID = "mat.room.metal"
        public static let coveMaterialID = "mat.room.cove"

        /// The room finishes, followed by the canonical opening and ACT grid records that generated components draw.
        public static func materials() throws -> [RoomPBRMaterial] {
            try [
                material(paintMaterialID, displayName: "Interior paint", resource: "builtin.paint.white"),
                material(metalMaterialID, displayName: "Painted metal", resource: "builtin.metal.satin"),
                material(coveMaterialID, displayName: "Vinyl cove base", resource: "builtin.vinyl.cove"),
            ] + RoomArchitecturalMaterialCompatibility.canonicalMaterials()
        }

        private static func material(_ id: String, displayName: String, resource: String) throws -> RoomPBRMaterial {
            RoomPBRMaterial.opaque(
                id: try RoomArchitecturalIdentifier(validating: id),
                displayName: displayName,
                albedoResourceID: try RoomArchitecturalIdentifier(validating: resource),
                uvScale: RoomArchitecturalUVScale(widthMeters: 0.6096, heightMeters: 0.6096)
            )
        }
    }

    /// A scene with the default palette and no geometry.
    public static func emptyScene(sceneID: String) throws -> RoomArchitecturalScene {
        try RoomArchitecturalScene(
            sceneID: RoomArchitecturalIdentifier(validating: sceneID),
            planning: RoomArchitecturalPlanningMetadata(authoringSource: .dimensions, note: nil),
            materials: Palette.materials(),
            floorNodes: [],
            walls: [],
            wallOpenings: [],
            slabs: [],
            ceilings: [],
            soffits: [],
            columns: [],
            chases: []
        )
    }

    /// A scene built from a template. Every dimension must be finite and positive, and the result is
    /// validated like any other scene, so a rejected template produces no scene at all.
    public static func scene(for template: RoomArchitecturalRoomTemplate, sceneID: String) throws -> RoomArchitecturalScene {
        switch template {
        case let .rectangular(widthInches, depthInches, ceilingHeightInches):
            let width = try positiveMeters(widthInches, path: "template.widthInches")
            let depth = try positiveMeters(depthInches, path: "template.depthInches")
            let height = try positiveMeters(ceilingHeightInches, path: "template.ceilingHeightInches")
            let thickness = try RoomArchitecturalWallThickness.interior.meters()

            let corners: [(id: String, x: Double, z: Double)] = [
                ("node.sw", 0, 0),
                ("node.se", width, 0),
                ("node.ne", width, depth),
                ("node.nw", 0, depth),
            ]
            let nodes = try corners.map { corner in
                RoomArchitecturalFloorNode(
                    id: try RoomArchitecturalIdentifier(validating: corner.id),
                    position: RoomArchitecturalPlanPoint(x: corner.x, z: corner.z)
                )
            }
            let sides: [(id: String, start: String, end: String)] = [
                ("wall.south", "node.sw", "node.se"),
                ("wall.east", "node.se", "node.ne"),
                ("wall.north", "node.ne", "node.nw"),
                ("wall.west", "node.nw", "node.sw"),
            ]
            let paint = try RoomArchitecturalIdentifier(validating: Palette.paintMaterialID)
            let walls = try sides.map { side in
                RoomArchitecturalWall(
                    id: try RoomArchitecturalIdentifier(validating: side.id),
                    startNodeID: try RoomArchitecturalIdentifier(validating: side.start),
                    endNodeID: try RoomArchitecturalIdentifier(validating: side.end),
                    baseElevationMeters: 0,
                    heightMeters: height,
                    thicknessMeters: thickness,
                    startJoin: .miter,
                    endJoin: .miter,
                    leftFaceMaterialID: paint,
                    rightFaceMaterialID: paint,
                    coveBase: nil
                )
            }
            return try RoomArchitecturalScene(
                sceneID: RoomArchitecturalIdentifier(validating: sceneID),
                planning: RoomArchitecturalPlanningMetadata(authoringSource: .dimensions, note: nil),
                materials: Palette.materials(),
                floorNodes: nodes,
                walls: walls,
                wallOpenings: [],
                slabs: [],
                ceilings: [],
                soffits: [],
                columns: [],
                chases: []
            )
        }
    }

    private static func positiveMeters(_ inches: Double, path: String) throws -> Double {
        guard inches.isFinite else {
            throw RoomArchitecturalSceneError.invalid(path: path, reason: .nonFiniteValue)
        }
        guard inches > 0 else {
            throw RoomArchitecturalSceneError.invalid(path: path, reason: .nonPositiveValue)
        }
        do {
            return try RoomArchitecturalUnits.meters(fromInches: inches)
        } catch {
            throw RoomArchitecturalSceneError.invalid(path: path, reason: .outOfRange)
        }
    }
}
