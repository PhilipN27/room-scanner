import Foundation

extension LocalRoomPropertyStore {
    /// Saves `graph`, or removes it when `nil`, after verifying every registration against the exact current
    /// room heads and scene digests in `roomStore`. Nothing is written when any check fails.
    @discardableResult
    public func saveSpatialGraph(
        _ graph: RoomPropertySpatialGraphV1?,
        propertyID: String,
        roomStore: LocalRoomProjectStore
    ) async throws -> RoomPropertyContainerV1 {
        var property = try propertyContainer(propertyID)
        property.spatialGraph = graph
        try property.validate()
        if let graph {
            let packages = try await roomPackages(for: graph, roomStore: roomStore)
            try RoomPropertySpatialBinding.requireCurrent(graph, packages: packages)
        }
        try save(property)
        return property
    }

    /// Returns the graph only when every registration still names the current head and scene digest.
    /// A property without a graph returns `nil` and authorizes no traversal.
    public func verifiedSpatialGraph(
        propertyID: String,
        roomStore: LocalRoomProjectStore
    ) async throws -> RoomPropertySpatialGraphV1? {
        guard let graph = try propertyContainer(propertyID).spatialGraph else { return nil }
        let packages = try await roomPackages(for: graph, roomStore: roomStore)
        try RoomPropertySpatialBinding.requireCurrent(graph, packages: packages)
        return graph
    }

    private func propertyContainer(_ propertyID: String) throws -> RoomPropertyContainerV1 {
        guard let property = try list().first(where: { $0.propertyID == propertyID }) else {
            throw RoomProjectStoreError.invalidPackage("Unknown property container.")
        }
        return property
    }

    /// Loads every room the graph names. A missing project is an orphan: a registration if the room is
    /// registered, otherwise the portal that names it.
    private func roomPackages(
        for graph: RoomPropertySpatialGraphV1,
        roomStore: LocalRoomProjectStore
    ) async throws -> [String: RoomProjectPackage] {
        let registered = Set(graph.rooms.map(\.roomProjectID))
        var referenced = registered
        for portal in graph.portals {
            referenced.insert(portal.firstRoomProjectID)
            referenced.insert(portal.secondRoomProjectID)
        }
        var packages: [String: RoomProjectPackage] = [:]
        for roomProjectID in referenced.sorted() {
            do {
                packages[roomProjectID] = try await roomStore.load(projectID: roomProjectID)
            } catch RoomProjectStoreError.projectNotFound {
                if registered.contains(roomProjectID) {
                    throw RoomPropertySpatialGraphError.orphanRegistration(roomProjectID: roomProjectID)
                }
                let portalID = graph.portals.first {
                    $0.firstRoomProjectID == roomProjectID || $0.secondRoomProjectID == roomProjectID
                }?.id ?? roomProjectID
                throw RoomPropertySpatialGraphError.orphanPortal(id: portalID)
            }
        }
        return packages
    }
}
