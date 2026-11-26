import Foundation

/// The opening family of an assembly. Each case matches one `RoomWallOpeningKind`.
public enum RoomOpeningAssemblyFamily: String, CaseIterable, Sendable, Equatable {
    case singleSwingDoor
    case doubleSwingDoor
    case storefront
    case rxPassThrough
    case driveThruWindow
    case casedPortal
}

/// The material slot that a component draws. Every submesh of a component carries `rawValue` as its
/// material slot, so no index refers to an undeclared slot. `RoomOpeningMaterialBindings` maps each slot to a scene material.
///
/// Each slot is one authored finish, so a component's slot follows its frame, leaf, or glazing semantics.
public enum RoomOpeningMaterialSlot: Int, CaseIterable, Sendable, Equatable {
    /// Hollow-metal jambs and headers.
    case frame = 0
    /// Wood door leaves.
    case leaf = 1
    /// Trim that projects beyond a cased portal's opening.
    case casing = 2
    /// Clear glass: clear panes, and the jambs, headers, and leaf of a glass-frame door.
    case glazing = 3
    /// Counter ledges that project from both wall faces at sill height.
    case ledge = 4
    /// Wood door jambs and headers.
    case woodFrame = 5
    /// Hollow-metal door leaves.
    case metalLeaf = 6
    /// Frosted glass panes.
    case frostedGlazing = 7
    /// Security laminate glass panes.
    case securityGlazing = 8
    /// Aluminum storefront frame members: jambs, sills, headers, transoms, and mullions. The jambs, sills, and headers of
    /// pass-through and drive-thru windows draw it too, because those windows keep the shared storefront profile.
    case storefrontFrame = 9
}

/// The semantic role of a component within its opening assembly.
public enum RoomOpeningComponentKind: String, CaseIterable, Sendable, Equatable {
    case jamb
    case header
    case sill
    case leaf
    case mullion
    case transom
    case glazing
    case casing
    case ledge
}

/// One material-bearing component of an opening assembly. Its mesh is one closed solid island with a
/// single submesh that carries `materialSlot`. Components never share vertices, so each is checked alone.
public struct RoomOpeningAssemblyComponent: Equatable, Sendable {
    public let kind: RoomOpeningComponentKind
    public let materialSlot: RoomOpeningMaterialSlot
    public let mesh: RoomNeutralMesh
}

/// The frame, leaf, glazing, and trim components of one hosted opening.
///
/// Components are in deterministic build order. Their sizes derive from the opening's offset, width,
/// sill, head, and ledge, and from the family's frame, glazing, mullion, transom, and casing
/// parameters. The host wall supplies the placement, so a moved wall moves its assembly.
public struct RoomOpeningAssembly: Equatable, Sendable {
    public let openingID: RoomArchitecturalIdentifier
    public let hostWallID: RoomArchitecturalIdentifier
    public let family: RoomOpeningAssemblyFamily
    /// The door swing from the specification, unchanged. Nil for other families.
    public let swing: RoomDoorSwing?
    /// The frame of a door or storefront. Nil for windows and cased portals.
    public let frame: RoomOpeningFrame?
    /// The glazing of a storefront or window. Nil for doors and cased portals.
    public let glazing: RoomOpeningGlazing?
    /// The Rx role of a pass-through. Nil for other families. A role change keeps the family and geometry.
    public let passThroughRole: RoomRxPassThroughRole?
    public let components: [RoomOpeningAssemblyComponent]

    /// The components of one kind, in build order.
    public func components(of kind: RoomOpeningComponentKind) -> [RoomOpeningAssemblyComponent] {
        components.filter { $0.kind == kind }
    }

    /// SHA-256 over the identity, family metadata, and each component's kind, slot, and mesh digest.
    public var digest: String {
        let swingText: String
        if let swing {
            swingText = "\(swing.side.rawValue),\(swing.direction.rawValue),\(swing.arcDegrees)"
        } else {
            swingText = "-"
        }
        let frameText: String = frame?.rawValue ?? "-"
        let glazingText: String = glazing?.rawValue ?? "-"
        let roleText: String = passThroughRole?.rawValue ?? "-"
        var lines: [String] = [openingID.rawValue, hostWallID.rawValue, family.rawValue]
        lines += [swingText, frameText, glazingText, roleText]
        for component in components {
            lines.append("\(component.kind.rawValue)|\(component.materialSlot.rawValue)|\(component.mesh.digest)")
        }
        return RoomSHA256.hexDigest(of: Data(lines.joined(separator: "\n").utf8))
    }
}

/// Typed failures for opening assemblies. A failed call returns no assembly and no partial list.
public enum RoomOpeningAssemblyError: Error, Equatable, Sendable {
    /// The host wall named by the opening is not in the scene.
    case hostWallMissing(opening: String)
    /// The host wall cannot be placed because its nodes or dimensions are degenerate.
    case hostWallInvalid(opening: String)
    /// A numeric parameter is NaN or infinite.
    case nonFiniteValue(opening: String, path: String)
    /// A parameter is outside its valid range, such as a zero spacing or a negative ledge depth.
    case invalidParameter(opening: String, path: String)
    /// A frame, leaf, glazing, transom, or trim member would have no positive size, or would not fit
    /// inside its opening or host wall.
    case memberDoesNotFit(opening: String, member: String)
    /// A grid would create more members than the per-opening limit allows.
    case limitExceeded(opening: String, member: String)
    /// The neutral mesh initializer or the closed-box check rejected the generated arrays.
    case invalidMesh(opening: String, member: String)
}

/// Generates the frame, leaf, glazing, and trim assemblies of hosted openings.
///
/// Each family is built from its own parameters, so a parameter edit changes the measured geometry and
/// the assembly digest. Every member is checked before any mesh is built.
public enum RoomOpeningAssemblies {
    /// One assembly per scene opening, in identifier order.
    public static func assemblies(for scene: RoomArchitecturalScene) throws -> [RoomOpeningAssembly] {
        try scene.wallOpenings.sorted { $0.id < $1.id }.map { try assembly(for: $0, in: scene) }
    }

    /// The assembly of one opening, placed on its host wall in `scene`. It applies the same per-family rules as
    /// scene validation (sill, frame, swing, and storefront pitch), so a standalone call rejects what the scene would reject.
    public static func assembly(for opening: RoomWallOpening, in scene: RoomArchitecturalScene) throws -> RoomOpeningAssembly {
        let name = opening.id.rawValue
        guard let wall = scene.walls.first(where: { $0.id == opening.hostWallID }) else {
            throw RoomOpeningAssemblyError.hostWallMissing(opening: name)
        }
        let positions = Dictionary(
            scene.floorNodes.map { ($0.id, $0.position) },
            uniquingKeysWith: { first, _ in first }
        )
        guard let start = positions[wall.startNodeID], let end = positions[wall.endNodeID] else {
            throw RoomOpeningAssemblyError.hostWallMissing(opening: name)
        }
        let placement: RoomWallPlacement
        do {
            // Miter extensions move only the wall ends, so they do not change any opening coordinate.
            placement = try RoomWallPlacement(
                wall: wall,
                start: start,
                end: end,
                startExtension: 0,
                endExtension: 0
            )
        } catch {
            throw RoomOpeningAssemblyError.hostWallInvalid(opening: name)
        }

        let draft = try RoomOpeningFamilyBuilder.draft(for: opening, host: placement)
        // Casing is clipped by the resolved wall faces and by every declared void, so it needs the scene's frames.
        var frames: RoomArchitecturalWallFrames?
        if draft.members.contains(where: { $0.kind == .casing }) {
            do {
                frames = try RoomArchitecturalWallFrames(scene: scene)
            } catch {
                throw RoomOpeningAssemblyError.hostWallInvalid(opening: name)
            }
        }
        let components = try draft.members.flatMap { member -> [RoomOpeningAssemblyComponent] in
            if member.kind == .casing, let frames {
                return try RoomCasingClearance.components(of: member, opening: opening, name: name, frames: frames)
            }
            do {
                let mesh = try RoomOpeningSolidMesh.make(
                    name: "\(name).\(member.name)",
                    slot: member.slot,
                    box: member.box,
                    placement: placement
                )
                return [RoomOpeningAssemblyComponent(kind: member.kind, materialSlot: member.slot, mesh: mesh)]
            } catch {
                throw RoomOpeningAssemblyError.invalidMesh(opening: name, member: member.name)
            }
        }
        return RoomOpeningAssembly(
            openingID: opening.id,
            hostWallID: opening.hostWallID,
            family: draft.family,
            swing: draft.swing,
            frame: draft.frame,
            glazing: draft.glazing,
            passThroughRole: draft.passThroughRole,
            components: components
        )
    }
}
