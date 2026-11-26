import Foundation

/// Cove base along both faces of each wall that declares one.
///
/// Each face strip runs between the wall's resolved miter faces, so it meets the neighboring wall's cove at
/// the joint. A strip is cut in plan and height by every solid and declared opening it would enter: the
/// wall's own openings across the full cove band, the voids of openings on neighboring walls, the bodies of
/// the other walls, and the cove already kept on an earlier wall. Every cut is exact, and only the corners of
/// each remaining convex piece are rounded, once, for its closed solid. The cove height is exact away from those cuts.
enum RoomArchitecturalCoveMeshes {
    /// A cut solid with the placement whose frame its plan is written in.
    private struct Solid {
        let piece: RoomTrimExactPiece
        let placement: RoomWallPlacement
    }

    /// The cove pieces of every wall, in scene order. Walls are cut in identifier order, so where two cove
    /// strips still overlap, such as at a butt join, the earlier identifier keeps its cove.
    static func components(for scene: RoomArchitecturalScene) throws -> [RoomArchitecturalShellComponent] {
        guard scene.walls.contains(where: { $0.coveBase != nil }) else {
            return []
        }
        let frames = try RoomArchitecturalWallFrames(scene: scene)
        var kept: [Solid] = []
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
                kept.append(Solid(piece: piece.piece, placement: host.placement))
            }
            byWall[host.wall.id] = components
        }
        return scene.walls.flatMap { byWall[$0.id] ?? [] }
    }

    /// The solid of one wall between its resolved faces, from its base to its top.
    private static func body(of host: (wall: RoomArchitecturalWall, placement: RoomWallPlacement)) -> Solid {
        let half = host.placement.halfThickness
        let base = RoomTrimExact.exact(host.wall.baseElevationMeters)
        let top = RoomClearanceExactArithmetic.sum(base, RoomTrimExact.exact(host.wall.heightMeters))
        return Solid(
            piece: RoomTrimExact.strip(of: host.placement, near: -half, far: half, bottom: base, top: top),
            placement: host.placement
        )
    }

    /// The cut cove pieces of one wall, named in order along each face.
    private static func cutPieces(
        for wall: RoomArchitecturalWall,
        cove: RoomArchitecturalCoveBase,
        placement: RoomWallPlacement,
        frames: RoomArchitecturalWallFrames,
        obstacles others: [Solid]
    ) throws -> [(name: String, piece: RoomTrimExactPiece, prism: RoomTrimPrism)] {
        let name = wall.id.rawValue
        try RoomArchitecturalShellMeshes.requireFinite(
            [wall.baseElevationMeters, wall.thicknessMeters, cove.heightMeters],
            name: name
        )
        try RoomArchitecturalShellMeshes.requirePositive(wall.thicknessMeters, name: name)
        try RoomArchitecturalShellMeshes.requirePositive(cove.heightMeters, name: name)

        let half = placement.halfThickness
        let projection = RoomArchitecturalShellMeshes.coveProjectionMeters
        let bottom = RoomTrimExact.exact(wall.baseElevationMeters)
        let top = RoomClearanceExactArithmetic.sum(bottom, RoomTrimExact.exact(cove.heightMeters))
        // An own opening removes the cove across its width on both faces, so its cut is wider than the wall.
        let band = half + 2 * projection
        var obstacles = others.map { RoomTrimExact.transform($0.piece, from: $0.placement, to: placement) }
        for void in frames.voids {
            if void.hostID == wall.id {
                let opening = void.opening
                let start = RoomTrimExact.exact(opening.startOffsetMeters)
                obstacles.append(RoomTrimExact.rectangle(
                    in: placement,
                    u0: start,
                    u1: RoomClearanceExactArithmetic.sum(start, RoomTrimExact.exact(opening.widthMeters)),
                    v0: RoomTrimExact.exact(-band),
                    v1: RoomTrimExact.exact(band),
                    h0: RoomTrimExact.exact(opening.sillHeightMeters),
                    h1: RoomTrimExact.exact(opening.headHeightMeters)
                ))
            } else {
                obstacles.append(RoomTrimExact.piece(from: void.cut(in: placement), in: placement))
            }
        }

        let faces: [(name: String, near: Double, far: Double)] = [
            ("left", half, half + projection),
            ("right", -half - projection, -half)
        ]
        var result: [(name: String, piece: RoomTrimExactPiece, prism: RoomTrimPrism)] = []
        for face in faces {
            var pieces = [RoomTrimExact.strip(of: placement, near: face.near, far: face.far, bottom: bottom, top: top)]
            for obstacle in obstacles {
                pieces = RoomTrimExact.subtract(pieces, by: obstacle)
            }
            let ordered = pieces
                .map { (piece: $0, prism: RoomTrimGeometry.prism($0, in: placement)) }
                .filter { RoomTrimGeometry.isMeshable($0.prism) }
                .sorted {
                    RoomTrimGeometry.along($0.prism, in: placement) < RoomTrimGeometry.along($1.prism, in: placement)
                }
            for (index, entry) in ordered.enumerated() {
                result.append((
                    name: "\(name).cove.\(face.name).\(index).\(cove.kind.rawValue)",
                    piece: entry.piece,
                    prism: entry.prism
                ))
            }
        }
        return result
    }
}
