import Foundation

/// A room authored from dimensions, a template, freehand walls, or calibrated tracing.
///
/// It carries no capture evidence. `assets` holds underlay resources only. Each one must be
/// staged under `underlays/` and be named by exactly one underlay in `scene`, with matching byte
/// count and digest. Input is value-only: the store copies assets from `sourceURL` when committing.
public struct RoomBlueprintDraft: Sendable, Equatable {
    public var metadata: RoomMetadata
    public var scene: RoomArchitecturalScene
    public var assets: [RoomAssetInput]

    public init(
        metadata: RoomMetadata,
        scene: RoomArchitecturalScene,
        assets: [RoomAssetInput] = []
    ) {
        self.metadata = metadata
        self.scene = scene
        self.assets = assets
    }
}
