import Foundation

/// Material records for scene-bearing documents whose palette predates the opening and grid records.
///
/// The canonical records are the declared defaults. `effectiveMaterials(for:)` derives the palette that generation
/// uses: the scene's own records, plus each canonical record whose identifier the scene does not declare. A declared
/// record, even a custom one under a canonical identifier, is kept as authored. The scene value and its encoded bytes
/// never change, so committed revisions stay byte-identical.
public enum RoomArchitecturalMaterialCompatibility {
    /// Every canonical record: the opening finishes, then the ACT tee grid.
    public static func canonicalMaterials() throws -> [RoomPBRMaterial] {
        try RoomOpeningMaterialBindings.canonicalMaterials() + [RoomCeilingGridMaterialBinding.canonicalMaterial()]
    }

    /// The scene's records plus each canonical record it does not declare, in identifier order.
    public static func effectiveMaterials(for scene: RoomArchitecturalScene) throws -> [RoomPBRMaterial] {
        let declared = Set(scene.materials.map(\.id))
        let defaults = try canonicalMaterials().filter { !declared.contains($0.id) }
        return (scene.materials + defaults).sorted { $0.id < $1.id }
    }
}
