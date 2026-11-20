import Foundation

/// A derived-work resource of one wall's lattice build. Each one is counted and reserved before the array it sizes grows.
public enum RoomGeometryResource: String, CaseIterable, Equatable, Sendable {
    /// Plan cells of a wall's arrangement.
    case planCells
    /// Height bands, the slabs between adjacent distinct heights.
    case heightBands
    /// Cell-band flags, one per plan cell and height band.
    case cellBands
    /// Realized plan edges, counted once per use by a cell.
    case edges
    /// Vertices of one wall mesh.
    case vertices
    /// Indices of one wall mesh.
    case indices
}

/// The derived-work limits and reservation hook of a geometry build.
///
/// A limit caps the work of one wall, so it bounds memory and time rather than counting openings. The allocator sees each
/// reservation before its array grows. Returning false refuses the reservation, which is how a caller injects a buffer
/// failure. The default grants every reservation under the standard limits.
public struct RoomGeometryResources: Sendable {
    /// The ceiling of each resource for one wall. Every resource has one.
    public let limits: [RoomGeometryResource: Int]
    /// Receives the resource and the element count it is about to hold. Returns false to refuse the reservation.
    public let allocator: @Sendable (RoomGeometryResource, Int) -> Bool

    /// The standard ceilings. A wall that needs more of a resource fails with a typed error before that resource grows.
    public static let standardLimits: [RoomGeometryResource: Int] = [
        .planCells: 1 << 20,
        .heightBands: 1 << 14,
        .cellBands: 1 << 24,
        .edges: 1 << 22,
        .vertices: 1 << 21,
        .indices: 1 << 23
    ]

    public static let standard = RoomGeometryResources()

    /// Resources not named in `limits` keep their standard ceilings.
    public init(
        limits: [RoomGeometryResource: Int] = [:],
        allocator: @escaping @Sendable (RoomGeometryResource, Int) -> Bool = { _, _ in true }
    ) {
        self.limits = Self.standardLimits.merging(limits) { _, given in given }
        self.allocator = allocator
    }
}

extension RoomGeometryResources {
    /// Throws when a required count exceeds the limit of `resource`.
    func require(_ resource: RoomGeometryResource, _ required: Int, wall: String) throws {
        let limit = limits[resource] ?? 0
        guard required <= limit else {
            throw RoomWallVolumeError.resourceBudgetExceeded(wall: wall, resource: resource, required: required, limit: limit)
        }
    }

    /// Asks the allocator for `count` elements of `resource`. Throws when the allocator refuses.
    func reserve(_ resource: RoomGeometryResource, _ count: Int, wall: String) throws {
        guard allocator(resource, count) else {
            throw RoomWallVolumeError.reservationFailed(wall: wall, resource: resource, count: count)
        }
    }
}
