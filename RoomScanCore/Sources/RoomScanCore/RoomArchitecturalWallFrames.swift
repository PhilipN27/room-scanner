import Foundation

/// The resolved placement of every wall and the void of every declared opening in one scene. Trim is
/// derived from these, so a cove or casing meets the same miter faces as the wall solid it sits on.
struct RoomArchitecturalWallFrames {
    /// Every wall in scene order, with the placement its wall volume uses.
    let hosts: [(wall: RoomArchitecturalWall, placement: RoomWallPlacement)]
    /// The void of every opening, in identifier order.
    let voids: [RoomWallVoid]

    init(scene: RoomArchitecturalScene) throws {
        let positions = Dictionary(
            scene.floorNodes.map { ($0.id, $0.position) },
            uniquingKeysWith: { first, _ in first }
        )
        let miters = try RoomArchitecturalWallVolumes.sharedMiterCuts(scene: scene, positions: positions)
        var hosts: [(wall: RoomArchitecturalWall, placement: RoomWallPlacement)] = []
        for wall in scene.walls {
            guard let start = positions[wall.startNodeID], let end = positions[wall.endNodeID] else {
                throw RoomWallVolumeError.missingFloorNode(wall: wall.id.rawValue)
            }
            let placement = try RoomWallPlacement(
                wall: wall,
                start: start,
                end: end,
                startCut: miters[RoomArchitecturalWallVolumes.WallEnd(wallID: wall.id, isStart: true)],
                endCut: miters[RoomArchitecturalWallVolumes.WallEnd(wallID: wall.id, isStart: false)]
            )
            hosts.append((wall: wall, placement: placement))
        }
        self.hosts = hosts
        let placements = Dictionary(
            hosts.map { ($0.wall.id, $0.placement) },
            uniquingKeysWith: { first, _ in first }
        )
        voids = try scene.wallOpenings.sorted { $0.id < $1.id }.map { opening in
            guard let host = placements[opening.hostWallID] else {
                throw RoomWallVolumeError.openingHostMismatch(
                    wall: opening.hostWallID.rawValue,
                    opening: opening.id.rawValue
                )
            }
            return try RoomWallVoid(opening: opening, host: host)
        }
    }

    /// The resolved placement of one wall, or nil when the scene has no such wall.
    func placement(of wallID: RoomArchitecturalIdentifier) -> RoomWallPlacement? {
        hosts.first { $0.wall.id == wallID }?.placement
    }
}
