import Foundation

/// Plan-frame facts for one wall opening, in room-local meters: the opening center and the unit
/// direction of its host wall from start node to end node.
struct RoomPropertyPortalPlanFrame: Equatable {
    let centerX: Double
    let centerZ: Double
    let directionX: Double
    let directionZ: Double

    static func make(openingID: String, in scene: RoomArchitecturalScene) throws -> RoomPropertyPortalPlanFrame {
        guard let opening = scene.wallOpenings.first(where: { $0.id.rawValue == openingID }),
              let wall = scene.walls.first(where: { $0.id == opening.hostWallID }),
              let start = scene.floorNodes.first(where: { $0.id == wall.startNodeID })?.position,
              let end = scene.floorNodes.first(where: { $0.id == wall.endNodeID })?.position
        else {
            throw RoomPropertySpatialGraphError.missingOpening(openingID: openingID)
        }
        let dx = end.x - start.x
        let dz = end.z - start.z
        let length = (dx * dx + dz * dz).squareRoot()
        guard length.isFinite, length > 1e-9 else {
            throw RoomPropertySpatialGraphError.degenerateWall(openingID: openingID)
        }
        let ux = dx / length
        let uz = dz / length
        let along = opening.startOffsetMeters + opening.widthMeters / 2
        return RoomPropertyPortalPlanFrame(
            centerX: start.x + ux * along,
            centerZ: start.z + uz * along,
            directionX: ux,
            directionZ: uz
        )
    }
}

/// Derives a room's transform from a portal that is already placed in property space. Needs no world map.
public enum RoomPropertyPortalSnapper {
    /// Returns the transform that places `targetOpeningID` exactly on the placed `sourceOpeningID`.
    ///
    /// The target wall is turned anti-parallel to the source wall, so the rooms sit on opposite sides of the
    /// shared opening. This relies on the factory wall convention, in which each room's interior lies to the
    /// left of every wall's start-to-end direction. The result is planar (yaw plus translation), so the target
    /// floor stays level with the source floor.
    public static func snapTarget(
        sourceRoomProjectID: String,
        sourceRoomToProperty: RoomTransform4x4,
        sourceScene: RoomArchitecturalScene,
        sourceOpeningID: RoomArchitecturalIdentifier,
        targetScene: RoomArchitecturalScene,
        targetOpeningID: RoomArchitecturalIdentifier
    ) throws -> RoomTransform4x4 {
        try RoomPropertySpatialTransforms.requireUsable(sourceRoomToProperty, roomProjectID: sourceRoomProjectID)
        let source = try RoomPropertyPortalPlanFrame.make(openingID: sourceOpeningID.rawValue, in: sourceScene)
        let target = try RoomPropertyPortalPlanFrame.make(openingID: targetOpeningID.rawValue, in: targetScene)

        let matrix = sourceRoomToProperty.columnMajorValues
        let sourceCenter = RoomPropertySpatialTransforms.applyPoint(matrix, (source.centerX, 0, source.centerZ))
        let sourceDirection = RoomPropertySpatialTransforms.applyLinear(matrix, (source.directionX, 0, source.directionZ))
        let sourceLength = (sourceDirection.x * sourceDirection.x + sourceDirection.z * sourceDirection.z).squareRoot()
        guard sourceLength.isFinite, sourceLength > 1e-9 else {
            throw RoomPropertySpatialGraphError.degenerateWall(openingID: sourceOpeningID.rawValue)
        }

        // The target wall must point back along the source wall.
        let wantedX = -sourceDirection.x / sourceLength
        let wantedZ = -sourceDirection.z / sourceLength
        // Planar rotation [[c, s], [-s, c]] takes the target direction onto the wanted direction.
        let cosine = target.directionX * wantedX + target.directionZ * wantedZ
        let sine = target.directionZ * wantedX - target.directionX * wantedZ
        // Translation places the target opening center on the source opening center.
        let rotatedCenterX = cosine * target.centerX + sine * target.centerZ
        let rotatedCenterZ = -sine * target.centerX + cosine * target.centerZ
        return RoomTransform4x4(columnMajorValues: [
            cosine, 0, -sine, 0,
            0, 1, 0, 0,
            sine, 0, cosine, 0,
            sourceCenter.x - rotatedCenterX, sourceCenter.y, sourceCenter.z - rotatedCenterZ, 1,
        ])
    }
}

/// Checks that make a registration current: exact head and digest, plus portal geometry.
public enum RoomPropertySpatialBinding {
    /// Largest distance, in meters, between a registered portal's two openings once both rooms are placed.
    public static let portalCoincidenceToleranceMeters = 0.001
    /// Dot-product limit for the facing test. Walls must point back along each other within about 0.8 degrees.
    public static let portalFacingDotLimit = -0.9999

    /// Verifies that each registration names its room's exact current head and that head's scene digest,
    /// then checks portal geometry against those scenes. `packages` must contain every room the graph names.
    public static func requireCurrent(
        _ graph: RoomPropertySpatialGraphV1,
        packages: [String: RoomProjectPackage]
    ) throws {
        var scenes: [String: RoomArchitecturalScene] = [:]
        for registration in graph.rooms {
            let roomProjectID = registration.roomProjectID
            guard let current = currentHead(of: roomProjectID, packages: packages) else {
                throw RoomPropertySpatialGraphError.orphanRegistration(roomProjectID: roomProjectID)
            }
            guard current.headRevisionID == registration.headRevisionID else {
                throw RoomPropertySpatialGraphError.staleHead(
                    roomProjectID: roomProjectID,
                    expected: registration.headRevisionID,
                    actual: current.headRevisionID
                )
            }
            guard let scene = current.scene,
                  try RoomArchitecturalSceneCodec.sha256(of: scene) == registration.sceneSHA256
            else {
                throw RoomPropertySpatialGraphError.staleSceneDigest(roomProjectID: roomProjectID)
            }
            scenes[roomProjectID] = scene
        }
        for portal in graph.portals {
            for roomProjectID in [portal.firstRoomProjectID, portal.secondRoomProjectID] where scenes[roomProjectID] == nil {
                guard let scene = currentHead(of: roomProjectID, packages: packages)?.scene else {
                    throw RoomPropertySpatialGraphError.orphanPortal(id: portal.id)
                }
                scenes[roomProjectID] = scene
            }
        }
        try requireCoherentPortals(graph, scenes: scenes)
    }

    /// Pure geometry. Every portal's openings must exist in `scenes`. When both rooms of a portal are
    /// registered, their openings must coincide and their walls must face across the shared opening.
    /// Unregistered portals only prove that their openings exist, and they authorize no traversal.
    public static func requireCoherentPortals(
        _ graph: RoomPropertySpatialGraphV1,
        scenes: [String: RoomArchitecturalScene]
    ) throws {
        for portal in graph.portals {
            guard let firstScene = scenes[portal.firstRoomProjectID],
                  let secondScene = scenes[portal.secondRoomProjectID]
            else {
                throw RoomPropertySpatialGraphError.orphanPortal(id: portal.id)
            }
            let firstFrame = try planFrame(portal.firstOpeningID, in: firstScene, portalID: portal.id)
            let secondFrame = try planFrame(portal.secondOpeningID, in: secondScene, portalID: portal.id)
            guard let firstTransform = graph.registeredTransform(for: portal.firstRoomProjectID),
                  let secondTransform = graph.registeredTransform(for: portal.secondRoomProjectID)
            else {
                continue
            }
            let firstMatrix = firstTransform.columnMajorValues
            let secondMatrix = secondTransform.columnMajorValues
            let firstCenter = RoomPropertySpatialTransforms.applyPoint(firstMatrix, (firstFrame.centerX, 0, firstFrame.centerZ))
            let secondCenter = RoomPropertySpatialTransforms.applyPoint(secondMatrix, (secondFrame.centerX, 0, secondFrame.centerZ))
            let dx = firstCenter.x - secondCenter.x
            let dy = firstCenter.y - secondCenter.y
            let dz = firstCenter.z - secondCenter.z
            guard (dx * dx + dy * dy + dz * dz).squareRoot() <= portalCoincidenceToleranceMeters else {
                throw RoomPropertySpatialGraphError.nonCoincidentPortal(id: portal.id)
            }
            let firstWall = planDirection(firstMatrix, firstFrame)
            let secondWall = planDirection(secondMatrix, secondFrame)
            guard firstWall.x * secondWall.x + firstWall.z * secondWall.z <= portalFacingDotLimit else {
                throw RoomPropertySpatialGraphError.nonCoincidentPortal(id: portal.id)
            }
        }
    }

    private static func currentHead(
        of roomProjectID: String,
        packages: [String: RoomProjectPackage]
    ) -> (headRevisionID: String, scene: RoomArchitecturalScene?)? {
        guard let package = packages[roomProjectID] else { return nil }
        let headRevisionID = package.manifest.headRevisionID
        guard let head = package.revisions.first(where: { $0.manifest.revisionID == headRevisionID }) else {
            return nil
        }
        return (headRevisionID, head.architecturalScene)
    }

    private static func planFrame(
        _ openingID: RoomArchitecturalIdentifier,
        in scene: RoomArchitecturalScene,
        portalID: String
    ) throws -> RoomPropertyPortalPlanFrame {
        do {
            return try RoomPropertyPortalPlanFrame.make(openingID: openingID.rawValue, in: scene)
        } catch RoomPropertySpatialGraphError.missingOpening {
            throw RoomPropertySpatialGraphError.orphanPortal(id: portalID)
        }
    }

    private static func planDirection(_ matrix: [Double], _ frame: RoomPropertyPortalPlanFrame) -> (x: Double, z: Double) {
        let direction = RoomPropertySpatialTransforms.applyLinear(matrix, (frame.directionX, 0, frame.directionZ))
        let length = (direction.x * direction.x + direction.z * direction.z).squareRoot()
        guard length.isFinite, length > 1e-12 else { return (0, 0) }
        return (direction.x / length, direction.z / length)
    }
}
