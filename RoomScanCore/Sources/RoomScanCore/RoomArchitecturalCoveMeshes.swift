import Foundation

/// Cove-base runs along both faces of a wall. Each run is a closed prism. A run stops at every opening
/// whose sill sits below the top of the cove.
enum RoomArchitecturalCoveMeshes {
    static func components(
        for wall: RoomArchitecturalWall,
        in scene: RoomArchitecturalScene
    ) throws -> [RoomArchitecturalShellComponent] {
        guard let cove = wall.coveBase else {
            return []
        }
        let name = wall.id.rawValue
        try RoomArchitecturalShellMeshes.requireFinite(
            [wall.baseElevationMeters, wall.thicknessMeters, cove.heightMeters],
            name: name
        )
        try RoomArchitecturalShellMeshes.requirePositive(wall.thicknessMeters, name: name)
        try RoomArchitecturalShellMeshes.requirePositive(cove.heightMeters, name: name)

        let positions = Dictionary(
            scene.floorNodes.map { ($0.id, $0.position) },
            uniquingKeysWith: { first, _ in first }
        )
        guard let start = positions[wall.startNodeID], let end = positions[wall.endNodeID] else {
            throw RoomNeutralMeshError.invalidMesh(name: name, reason: "wall references a missing floor node")
        }
        let dx = end.x - start.x
        let dz = end.z - start.z
        let length = (dx * dx + dz * dz).squareRoot()
        try RoomArchitecturalShellMeshes.requirePositive(length, name: name)

        // Unit direction along the wall, and its left normal, which is the face on the left walking start to end.
        let tx = dx / length
        let tz = dz / length
        let mx = -tz
        let mz = tx
        let half = wall.thicknessMeters / 2
        let projection = RoomArchitecturalShellMeshes.coveProjectionMeters
        let cuts = scene.wallOpenings
            .filter { $0.hostWallID == wall.id && $0.sillHeightMeters < cove.heightMeters }
            .map { (lower: $0.startOffsetMeters, upper: $0.startOffsetMeters + $0.widthMeters) }
        let runs = uncutRuns(length: length, cuts: cuts)

        let bottom = wall.baseElevationMeters
        let top = bottom + cove.heightMeters
        let faces: [(name: String, near: Double, far: Double)] = [
            ("left", half, half + projection),
            ("right", -half - projection, -half)
        ]
        func point(_ along: Double, _ lateral: Double, _ height: Double) -> SIMD3<Double> {
            SIMD3<Double>(start.x + tx * along + mx * lateral, height, start.z + tz * along + mz * lateral)
        }
        var result: [RoomArchitecturalShellComponent] = []
        for face in faces {
            for (index, run) in runs.enumerated() {
                let profile = [
                    point(run.lower, face.near, bottom),
                    point(run.lower, face.far, bottom),
                    point(run.lower, face.far, top),
                    point(run.lower, face.near, top)
                ]
                let span = run.upper - run.lower
                let mesh = try RoomNeutralProfilePrism.make(
                    name: "\(name).cove.\(face.name).\(index).\(cove.kind.rawValue)",
                    profile: profile,
                    sweep: SIMD3<Double>(tx * span, 0, tz * span),
                    slots: RoomNeutralPolygonMaterialSlots()
                )
                result.append(RoomArchitecturalShellMeshes.makeComponent(.coveBase, mesh, cove.materialID, closed: true))
            }
        }
        return result
    }

    /// The parts of `0...length` not covered by any cut. Empty parts are dropped.
    static func uncutRuns(
        length: Double,
        cuts: [(lower: Double, upper: Double)]
    ) -> [(lower: Double, upper: Double)] {
        var runs: [(lower: Double, upper: Double)] = []
        var cursor = 0.0
        for cut in cuts.sorted(by: { $0.lower < $1.lower }) {
            let lower = min(max(cut.lower, 0), length)
            let upper = min(max(cut.upper, 0), length)
            if lower > cursor {
                runs.append((lower: cursor, upper: lower))
            }
            cursor = max(cursor, upper)
        }
        if length > cursor {
            runs.append((lower: cursor, upper: length))
        }
        return runs
    }
}
