import Foundation

/// The architectural shell family that a neutral component belongs to.
public enum RoomArchitecturalShellComponentKind: String, Equatable, Sendable, CaseIterable {
    case slab
    case drywallPanel
    case exposedPlenum
    case actTile
    case actMainTee
    case actCrossTee
    case soffit
    case rectangularColumn
    case roundColumn
    case chase
    case coveBase
}

/// One neutral mesh of the shell, with the schema material it draws from.
public struct RoomArchitecturalShellComponent: Equatable, Sendable {
    public let kind: RoomArchitecturalShellComponentKind
    public let mesh: RoomNeutralMesh
    /// The schema material for the component. Metal tees have no schema material, so their value is nil.
    public let materialID: RoomArchitecturalIdentifier?
    /// False only for an open surface, such as an exposed plenum plane.
    public let isClosedSolid: Bool

    public init(
        kind: RoomArchitecturalShellComponentKind,
        mesh: RoomNeutralMesh,
        materialID: RoomArchitecturalIdentifier?,
        isClosedSolid: Bool
    ) {
        self.kind = kind
        self.mesh = mesh
        self.materialID = materialID
        self.isClosedSolid = isClosedSolid
    }
}
