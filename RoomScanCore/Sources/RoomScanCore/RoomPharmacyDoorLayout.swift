import Foundation

/// The door leaves of a door-bearing pharmacy fixture, in fixture-local meters.
///
/// Generation and swing clearance both read this one layout. A leaf's pivot edge, free edge, width, and
/// hardware offsets all come from it, so the hinge that the swing plan sweeps is the hinge that the geometry
/// draws. The width axis is local X. The front face is local -Z, and the leaves open out of it.
struct RoomPharmacyDoorLayout: Equatable, Sendable {
    /// The edge a leaf turns on: the low end of the width axis (-X), or the high end (+X).
    enum Pivot: Equatable, Sendable {
        case lowX
        case highX
    }

    struct Leaf: Equatable, Sendable {
        let minX: Double
        let maxX: Double
        let pivot: Pivot

        /// The leaf width, which is also the radius its clearance sweep reaches.
        var width: Double { maxX - minX }

        /// The x coordinate of the pivot edge, where the hinge line sits.
        var pivotX: Double { pivot == .lowX ? minX : maxX }

        /// The x coordinate of the edge opposite the pivot. Pulls, latches, and handles stand inboard of it.
        var freeX: Double { pivot == .lowX ? maxX : minX }

        /// +1 when the closed leaf runs toward +X from its pivot, and -1 when it runs toward -X.
        var closedSign: Double { pivot == .lowX ? 1 : -1 }

        /// The x coordinate `distance` meters inboard of the free edge, which is toward the cabinet center.
        func inboardX(_ distance: Double) -> Double {
            freeX - closedSign * distance
        }
    }

    let leaves: [Leaf]
}

extension RoomPharmacyDoorLayout {
    /// The inset of the leaves from each cabinet side. A refrigerator's glass leaves stand between its side walls.
    /// The other door-bearing families have leaves that span the full width.
    static func sideInset(for fixtureID: RoomPharmacyFixtureID) -> Double {
        fixtureID == .rxRefrigerator ? RoomPharmacyColdStorageAssemblies.wall : 0
    }

    /// The leaves of a door-bearing fixture that is `width` meters wide and has `doorCount` doors.
    ///
    /// A single leaf turns on its low edge for a left-hand swing and on its high edge for a right-hand swing. Without
    /// a declared side, it turns on its low edge. A double door turns on both outer edges, so its leaves meet at the
    /// center. Each leaf of a double door is half the inner width.
    static func make(
        fixtureID: RoomPharmacyFixtureID,
        width: Double,
        doorCount: Int,
        side: RoomDoorSwingSide?
    ) -> RoomPharmacyDoorLayout {
        let inset = sideInset(for: fixtureID)
        let low = -width / 2 + inset
        let high = width / 2 - inset
        if doorCount == 2 {
            let middle = (low + high) / 2
            return RoomPharmacyDoorLayout(leaves: [
                Leaf(minX: low, maxX: middle, pivot: .lowX),
                Leaf(minX: middle, maxX: high, pivot: .highX)
            ])
        }
        let pivot: Pivot = side == .rightHand ? .highX : .lowX
        return RoomPharmacyDoorLayout(leaves: [Leaf(minX: low, maxX: high, pivot: pivot)])
    }
}
