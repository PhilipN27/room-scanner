import Foundation

/// Casing trim clipped to its resolved host wall and to the clear volume of every declared opening.
///
/// A casing member keeps its box when no wall face or clear volume cuts it. Otherwise it becomes one closed
/// solid per convex piece that remains: the part inside the resolved wall faces, less each clear volume it
/// would enter. Touching a clear volume is allowed, so only positive overlap cuts the casing.
enum RoomCasingClearance {
    static func components(
        of member: RoomOpeningMember,
        opening: RoomWallOpening,
        name: String,
        frames: RoomArchitecturalWallFrames
    ) throws -> [RoomOpeningAssemblyComponent] {
        guard let host = frames.placement(of: opening.hostWallID) else {
            throw RoomOpeningAssemblyError.hostWallMissing(opening: name)
        }
        let box = member.box
        let whole = RoomTrimGeometry.box(
            in: host,
            u0: box.u0,
            u1: box.u1,
            v0: box.v0,
            v1: box.v1,
            h0: box.h0,
            h1: box.h1
        )
        let faces = RoomTrimGeometry.strip(of: host, near: box.v0, far: box.v1, bottom: whole.bottom, top: whole.top)
        var pieces = RoomTrimGeometry.intersect(whole, with: faces.plan)
        for void in frames.voids {
            let clear = RoomTrimGeometry.prism(from: void.cut(in: host), in: host)
            pieces = RoomTrimGeometry.subtract(pieces, by: clear)
        }

        if pieces == [whole] {
            do {
                let mesh = try RoomOpeningSolidMesh.make(
                    name: "\(name).\(member.name)",
                    slot: member.slot,
                    box: box,
                    placement: host
                )
                return [RoomOpeningAssemblyComponent(kind: member.kind, materialSlot: member.slot, mesh: mesh)]
            } catch {
                throw RoomOpeningAssemblyError.invalidMesh(opening: name, member: member.name)
            }
        }
        return try pieces.enumerated().map { index, piece in
            let label = pieces.count == 1 ? "\(name).\(member.name)" : "\(name).\(member.name).\(index)"
            do {
                let mesh = try RoomTrimGeometry.mesh(name: label, prism: piece, slot: member.slot.rawValue)
                return RoomOpeningAssemblyComponent(kind: member.kind, materialSlot: member.slot, mesh: mesh)
            } catch {
                throw RoomOpeningAssemblyError.invalidMesh(opening: name, member: member.name)
            }
        }
    }
}
