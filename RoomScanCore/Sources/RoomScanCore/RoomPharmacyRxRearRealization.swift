import Foundation

/// The world-frame depth of the accessible section's body and top behind the knee (VAL-MESH-015, round-9 B11).
///
/// Placement adds the plan center to each local coordinate, and each sum rounds to the nearest Double. A rear interval
/// only a few representable steps deep can round to a single plane there, and its knee-side face can round forward into
/// the open knee void. At a placement where the knee-side face, kept at or behind the exact knee back, leaves no room in
/// front of the realized rear bound, both rear parts take that face, and their rear face moves rearward from the bound by
/// the fewest representable steps that keep the two faces distinct. Every other placement keeps the nearest coordinates,
/// so no other part and no other placement changes.
enum RoomPharmacyRxRearRealization {
    static func realize(
        local: [RoomPharmacyAssemblyPart],
        placed: [RoomPharmacyAssemblyPart],
        counter: RoomPharmacyRxCounterVariant,
        placement: RoomPlacedFixturePlacement
    ) throws -> [RoomPharmacyAssemblyPart] {
        guard let interval = RoomPharmacyRxCounterAssembly.rearInterval(counter) else { return placed }
        // Only an unturned placement moves local depth onto world z by one addition. A turned placement already rounds
        // through its rotation, and it keeps the generator's coordinates.
        let angle = placement.rotationRadians
        guard cos(angle) == 1, sin(angle) == 0 else { return placed }
        let centerZ = placement.center.z
        let rearBound = interval.back + centerZ
        let kneeFace = leastAtOrAbove(interval.kneeBack, centerZ)
        guard kneeFace >= rearBound else { return placed }
        let rearFace = max(rearBound, kneeFace.nextUp)
        return try zip(local, placed).map { source, target in
            guard isRear(source, interval) else { return target }
            var positions = target.mesh.positions
            for index in positions.indices {
                positions[index].z = source.mesh.positions[index].z == interval.kneeBack ? kneeFace : rearFace
            }
            let mesh = try RoomNeutralMesh(
                name: target.mesh.name,
                positions: positions,
                normals: target.mesh.normals,
                tangents: target.mesh.tangents,
                uv0: target.mesh.uv0,
                indices: target.mesh.indices,
                submeshes: target.mesh.submeshes
            )
            return RoomPharmacyAssemblyPart(component: target.component, materialSlot: target.materialSlot, mesh: mesh)
        }
    }

    /// The least Double at or above the exact sum of `a` and `b`. The two-sum error term is exact, so its sign says
    /// whether the rounded sum fell short of the exact sum.
    static func leastAtOrAbove(_ a: Double, _ b: Double) -> Double {
        let sum = a + b
        let virtualB = sum - a
        let error = (a - (sum - virtualB)) + (b - virtualB)
        return error > 0 ? sum.nextUp : sum
    }

    /// True for the section's body and top behind the knee: local depth runs exactly from the knee back to the back line.
    private static func isRear(_ part: RoomPharmacyAssemblyPart, _ interval: (kneeBack: Double, back: Double)) -> Bool {
        guard part.component == .accessibleSection else { return false }
        let depths = Set(part.mesh.positions.map(\.z))
        return depths == [interval.kneeBack, interval.back]
    }
}
