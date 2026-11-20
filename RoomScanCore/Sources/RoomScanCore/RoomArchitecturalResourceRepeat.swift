import Foundation

/// Typed failure for a resource that has no declared repeat.
public enum RoomArchitecturalResourceRepeatError: Error, Equatable, Sendable {
    /// The resource is not listed in the repeat table, so no scale is declared for it.
    case unlistedResource(String)
}

/// Physical repeat of each bundled albedo resource that Core declares, plus the two calibrated sheets.
///
/// Each calibrated sheet is a measured motif grid, so a repeat is a whole number of motifs. The porcelain sheet holds
/// 8 by 8 motifs of 0.6096 m (24 in): one 4.8768 m repeat gives that pitch exactly. The fissured ACT sheet holds 6 by 6
/// motifs: one 3.6576 m by 7.3152 m repeat gives a 0.6096 m by 1.2192 m (2 ft by 4 ft) module exactly. Other applicable
/// finishes use a 4 ft repeat, and vinyl cove base uses a 3 ft repeat.
///
/// These values declare new scenes and the canonical records that generation fills in for scenes that omit them.
/// A persisted scene keeps the repeat it declares. A repeat change never alters positions, indices, UV0, or tangents.
/// The app catalog test and the ArchViz verifier both check this table against the reviewed manifest.
public enum RoomArchitecturalResourceRepeat {
    /// One 4 ft repeat on each axis.
    public static let fourFootRepeat = RoomArchitecturalUVScale(widthMeters: 1.2192, heightMeters: 1.2192)
    /// One 3 ft repeat on each axis, used by vinyl cove base.
    public static let threeFootRepeat = RoomArchitecturalUVScale(widthMeters: 0.9144, heightMeters: 0.9144)
    /// Eight by eight whole 24 in motifs per repeat.
    public static let porcelainMotifRepeat = RoomArchitecturalUVScale(widthMeters: 4.8768, heightMeters: 4.8768)
    /// Six by six whole 2 ft by 4 ft motifs per repeat.
    public static let actMotifRepeat = RoomArchitecturalUVScale(widthMeters: 3.6576, heightMeters: 7.3152)

    /// The declared repeat for each bundled albedo resource that Core references, plus the two calibrated sheets.
    public static let albedoRepeats: [String: RoomArchitecturalUVScale] = [
        "builtin.floor.porcelain-gray-24": porcelainMotifRepeat,
        "builtin.ceiling.fissured-2x4": actMotifRepeat,
        "builtin.paint.white": fourFootRepeat,
        "builtin.metal.satin": fourFootRepeat,
        "builtin.metal.frame": fourFootRepeat,
        "builtin.wood.door": fourFootRepeat,
        "builtin.wood.trim": fourFootRepeat,
        "builtin.laminate.counter": fourFootRepeat,
        "builtin.glass.clear": fourFootRepeat,
        "builtin.glass.frosted": fourFootRepeat,
        "builtin.vinyl.cove": threeFootRepeat,
    ]

    /// The declared repeat for a bundled albedo resource. An unlisted resource fails instead of taking a default scale.
    public static func uvScale(forAlbedo resourceID: String) throws -> RoomArchitecturalUVScale {
        guard let uvScale = albedoRepeats[resourceID] else {
            throw RoomArchitecturalResourceRepeatError.unlistedResource(resourceID)
        }
        return uvScale
    }
}
