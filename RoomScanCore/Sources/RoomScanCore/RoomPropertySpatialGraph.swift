import Foundation

/// Additive multi-room registration carried by `RoomPropertyContainerV1`.
///
/// Each registered room maps room-local meters into property meters and is bound to one exact room
/// head and that head's scene digest. Portal records name the openings that join two rooms. Any
/// world-map bytes are opaque app data: Core carries and digests them but never parses them, and
/// no portal operation requires them.
public struct RoomPropertySpatialGraphV1: Codable, Sendable, Equatable {
    public static let schemaVersionValue = "roomscan-property-spatial-graph-v1"
    public static let maximumRoomCount = 1_000
    public static let maximumPortalCount = 4_000

    public var schemaVersion: String
    /// Registrations in strictly ascending `roomProjectID` order.
    public var rooms: [RoomPropertyRoomRegistration]
    /// Portal records in strictly ascending `id` order.
    public var portals: [RoomPropertyPortalRecord]

    /// Stores both collections in canonical identifier order, so permuted input yields equal values.
    public init(
        schemaVersion: String = Self.schemaVersionValue,
        rooms: [RoomPropertyRoomRegistration],
        portals: [RoomPropertyPortalRecord]
    ) {
        self.schemaVersion = schemaVersion
        self.rooms = rooms.sorted { $0.roomProjectID < $1.roomProjectID }
        self.portals = portals.sorted { $0.id < $1.id }
    }

    /// Structural validation against the property's membership. Head and digest binding needs the
    /// room store and is checked by `RoomPropertySpatialBinding`.
    public func validate(memberRoomProjectIDs: [String]) throws {
        guard schemaVersion == Self.schemaVersionValue else {
            throw RoomPropertySpatialGraphError.unsupportedSchemaVersion(schemaVersion)
        }
        guard rooms.count <= Self.maximumRoomCount, portals.count <= Self.maximumPortalCount else {
            throw RoomPropertySpatialGraphError.invalidValue(path: "spatialGraph", reason: "Registration counts must be bounded.")
        }
        let members = Set(memberRoomProjectIDs)
        try Self.requireStrictlyAscending(rooms.map(\.roomProjectID), path: "spatialGraph.rooms")
        for registration in rooms {
            try registration.validate()
            guard members.contains(registration.roomProjectID) else {
                throw RoomPropertySpatialGraphError.orphanRegistration(roomProjectID: registration.roomProjectID)
            }
        }
        try Self.requireStrictlyAscending(portals.map(\.id), path: "spatialGraph.portals")
        for portal in portals {
            try portal.validate()
            for roomProjectID in [portal.firstRoomProjectID, portal.secondRoomProjectID] where !members.contains(roomProjectID) {
                throw RoomPropertySpatialGraphError.orphanPortal(id: portal.id)
            }
        }
    }

    /// The graph after a room leaves its property. Its registration and every portal naming it are
    /// dropped. `nil` means nothing remains, so the property encodes no graph member at all.
    public func removingRoom(_ roomProjectID: String) -> RoomPropertySpatialGraphV1? {
        let remainingRooms = rooms.filter { $0.roomProjectID != roomProjectID }
        let remainingPortals = portals.filter {
            $0.firstRoomProjectID != roomProjectID && $0.secondRoomProjectID != roomProjectID
        }
        guard !remainingRooms.isEmpty || !remainingPortals.isEmpty else { return nil }
        return RoomPropertySpatialGraphV1(schemaVersion: schemaVersion, rooms: remainingRooms, portals: remainingPortals)
    }

    private static func requireStrictlyAscending(_ values: [String], path: String) throws {
        for (previous, next) in zip(values, values.dropFirst()) where !(previous < next) {
            throw RoomPropertySpatialGraphError.invalidValue(
                path: path,
                reason: "Entries must be unique and in canonical identifier order."
            )
        }
    }
}

/// One room's registration. It is valid only while the room still has exactly `headRevisionID`
/// and that head's scene digest is `sceneSHA256`.
public struct RoomPropertyRoomRegistration: Codable, Sendable, Equatable {
    public var roomProjectID: String
    /// The exact room head this registration was made against.
    public var headRevisionID: String
    /// Lowercase SHA-256 of the canonical scene document at `headRevisionID`.
    public var sceneSHA256: String
    /// Finite, nonsingular map from room-local meters into property meters.
    public var roomToProperty: RoomTransform4x4
    /// Optional app-supplied world map. Core digests it but never parses or requires it.
    public var worldMap: RoomPropertyOpaqueWorldMap?

    public init(
        roomProjectID: String,
        headRevisionID: String,
        sceneSHA256: String,
        roomToProperty: RoomTransform4x4,
        worldMap: RoomPropertyOpaqueWorldMap? = nil
    ) {
        self.roomProjectID = roomProjectID
        self.headRevisionID = headRevisionID
        self.sceneSHA256 = sceneSHA256
        self.roomToProperty = roomToProperty
        self.worldMap = worldMap
    }

    func validate() throws {
        guard RoomPathValidation.isSafeStableIdentifier(roomProjectID) else {
            throw RoomPropertySpatialGraphError.invalidValue(path: "rooms.roomProjectID", reason: "Value must be a stable identifier.")
        }
        guard RoomPathValidation.isSafeStableIdentifier(headRevisionID) else {
            throw RoomPropertySpatialGraphError.invalidValue(path: "rooms.headRevisionID", reason: "Value must be a stable identifier.")
        }
        guard RoomPropertySpatialTransforms.isLowercaseSHA256(sceneSHA256) else {
            throw RoomPropertySpatialGraphError.invalidValue(path: "rooms.sceneSHA256", reason: "Value must be a lowercase SHA-256 digest.")
        }
        try RoomPropertySpatialTransforms.requireUsable(roomToProperty, roomProjectID: roomProjectID)
        try worldMap?.validate()
    }
}

/// Opaque app-supplied bytes, such as a serialized world map. The producing SDK is not named here,
/// and Core never decodes, parses, or reinterprets `payload`.
public struct RoomPropertyOpaqueWorldMap: Codable, Sendable, Equatable {
    public static let maximumByteCount = 64 * 1_024 * 1_024

    public var payload: Data
    /// Lowercase SHA-256 of `payload`, rechecked on every validation.
    public var payloadSHA256: String

    public init(payload: Data) {
        self.payload = payload
        self.payloadSHA256 = RoomSHA256.hexDigest(of: payload)
    }

    func validate() throws {
        guard !payload.isEmpty, payload.count <= Self.maximumByteCount else {
            throw RoomPropertySpatialGraphError.invalidValue(path: "worldMap.payload", reason: "Opaque bytes must be non-empty and bounded.")
        }
        guard payloadSHA256 == RoomSHA256.hexDigest(of: payload) else {
            throw RoomPropertySpatialGraphError.invalidValue(path: "worldMap.payloadSHA256", reason: "Digest must match the opaque bytes.")
        }
    }
}

/// Records that an opening in one room is the same portal as an opening in another room.
/// Traversal crosses this record only when both rooms are registered.
public struct RoomPropertyPortalRecord: Codable, Sendable, Equatable {
    public var id: String
    public var firstRoomProjectID: String
    public var firstOpeningID: RoomArchitecturalIdentifier
    public var secondRoomProjectID: String
    public var secondOpeningID: RoomArchitecturalIdentifier

    public init(
        id: String,
        firstRoomProjectID: String,
        firstOpeningID: RoomArchitecturalIdentifier,
        secondRoomProjectID: String,
        secondOpeningID: RoomArchitecturalIdentifier
    ) {
        self.id = id
        self.firstRoomProjectID = firstRoomProjectID
        self.firstOpeningID = firstOpeningID
        self.secondRoomProjectID = secondRoomProjectID
        self.secondOpeningID = secondOpeningID
    }

    func validate() throws {
        guard RoomPathValidation.isSafeStableIdentifier(id) else {
            throw RoomPropertySpatialGraphError.invalidValue(path: "portals.id", reason: "Value must be a stable identifier.")
        }
        guard RoomPathValidation.isSafeStableIdentifier(firstRoomProjectID),
              RoomPathValidation.isSafeStableIdentifier(secondRoomProjectID),
              firstRoomProjectID != secondRoomProjectID
        else {
            throw RoomPropertySpatialGraphError.invalidValue(
                path: "portals.rooms",
                reason: "A portal must join two distinct stable room identifiers."
            )
        }
    }
}

/// Explicit failures for the registration contract. Each case names the room, portal, or head involved.
public enum RoomPropertySpatialGraphError: Error, Sendable, Equatable {
    case unsupportedSchemaVersion(String)
    case invalidValue(path: String, reason: String)
    case nonFiniteTransform(roomProjectID: String)
    case singularTransform(roomProjectID: String)
    /// A registration names a room that is not a member of the property, or no stored project.
    case orphanRegistration(roomProjectID: String)
    /// A portal names a room outside the property, or an opening absent from a room's scene.
    case orphanPortal(id: String)
    case missingOpening(openingID: String)
    case degenerateWall(openingID: String)
    /// Traversal may only start from a registered room.
    case unregisteredRoom(roomProjectID: String)
    case staleHead(roomProjectID: String, expected: String, actual: String)
    case staleSceneDigest(roomProjectID: String)
    case nonCoincidentPortal(id: String)
}
