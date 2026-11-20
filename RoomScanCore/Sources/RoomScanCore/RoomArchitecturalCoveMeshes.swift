import Foundation

/// Cove base along both faces of each wall that declares one.
///
/// Each face strip runs between the wall's resolved miter faces, so it meets the neighboring wall's cove at
/// the joint. A strip is cut in plan and height by every solid and declared opening it would enter: the
/// wall's own openings across the full cove band, the voids of openings on neighboring walls, the bodies of
/// the other walls, and the cove already kept on an earlier wall. Each remaining piece is one closed solid.
/// The cove height is exact away from those cuts.
enum RoomArchitecturalCoveMeshes {
    /// The cove pieces of every wall, in scene order. Walls are cut in identifier order, so where two cove
    /// strips still overlap, such as at a butt join, the earlier identifier keeps its cove.
    static func components(for scene: RoomArchitecturalScene) throws -> [RoomArchitecturalShellComponent] {
        guard scene.walls.contains(where: { $0.coveBase != nil }) else {
            return []
        }
        let frames = try RoomArchitecturalWallFrames(scene: scene)
        var kept: [RoomTrimPrism] = []
        var byWall: [RoomArchitecturalIdentifier: [RoomArchitecturalShellComponent]] = [:]
        for host in frames.hosts.sorted(by: { $0.wall.id < $1.wall.id }) {
            guard let cove = host.wall.coveBase else {
                continue
            }
            let bodies = frames.hosts.filter { $0.wall.id != host.wall.id }.map(body(of:))
            let pieces = try cutPieces(
                for: host.wall,
                cove: cove,
                placement: host.placement,
                frames: frames,
                obstacles: bodies + kept
            )
            var components: [RoomArchitecturalShellComponent] = []
            for piece in pieces {
                let mesh = try RoomTrimGeometry.mesh(name: piece.name, prism: piece.prism, slot: 0)
                components.append(RoomArchitecturalShellMeshes.makeComponent(.coveBase, mesh, cove.materialID, closed: true))
                kept.append(piece.prism)
            }
            byWall[host.wall.id] = components
        }
        return scene.walls.flatMap { byWall[$0.id] ?? [] }
    }

    /// The solid of one wall between its resolved faces, from its base to its top.
    private static func body(of host: (wall: RoomArchitecturalWall, placement: RoomWallPlacement)) -> RoomTrimPrism {
        let half = host.placement.halfThickness
        let base = host.wall.baseElevationMeters
        return RoomTrimGeometry.strip(
            of: host.placement,
            near: -half,
            far: half,
            bottom: base,
            top: base + host.wall.heightMeters
        )
    }

    /// The cut cove pieces of one wall, named in order along each face.
    private static func cutPieces(
        for wall: RoomArchitecturalWall,
        cove: RoomArchitecturalCoveBase,
        placement: RoomWallPlacement,
        frames: RoomArchitecturalWallFrames,
        obstacles others: [RoomTrimPrism]
    ) throws -> [(name: String, prism: RoomTrimPrism)] {
        let name = wall.id.rawValue
        try RoomArchitecturalShellMeshes.requireFinite(
            [wall.baseElevationMeters, wall.thicknessMeters, cove.heightMeters],
            name: name
        )
        try RoomArchitecturalShellMeshes.requirePositive(wall.thicknessMeters, name: name)
        try RoomArchitecturalShellMeshes.requirePositive(cove.heightMeters, name: name)

        let half = placement.halfThickness
        let projection = RoomArchitecturalShellMeshes.coveProjectionMeters
        let bottom = wall.baseElevationMeters
        let top = bottom + cove.heightMeters
        // An own opening removes the cove across its width on both faces, so its cut is wider than the wall.
        let band = half + 2 * projection
        var obstacles = others
        for void in frames.voids {
            if void.hostID == wall.id {
                let opening = void.opening
                obstacles.append(RoomTrimGeometry.box(
                    in: placement,
                    u0: opening.startOffsetMeters,
                    u1: opening.startOffsetMeters + opening.widthMeters,
                    v0: -band,
                    v1: band,
                    h0: opening.sillHeightMeters,
                    h1: opening.headHeightMeters
                ))
            } else {
                obstacles.append(RoomTrimGeometry.prism(from: void.cut(in: placement), in: placement))
            }
        }

        let faces: [(name: String, near: Double, far: Double)] = [
            ("left", half, half + projection),
            ("right", -half - projection, -half)
        ]
        var result: [(name: String, prism: RoomTrimPrism)] = []
        for face in faces {
            var pieces = [RoomTrimGeometry.strip(of: placement, near: face.near, far: face.far, bottom: bottom, top: top)]
            for obstacle in obstacles {
                pieces = RoomTrimGeometry.subtract(pieces, by: obstacle)
            }
            let ordered = pieces.sorted {
                RoomTrimGeometry.along($0, in: placement) < RoomTrimGeometry.along($1, in: placement)
            }
            for (index, piece) in ordered.enumerated() {
                result.append((
                    name: "\(name).cove.\(face.name).\(index).\(cove.kind.rawValue)",
                    prism: piece
                ))
            }
        }
        return result
    }
}
