import Foundation

/// A camera derived from the primary verification station. It is not stored unless the author
/// saves it explicitly through `savedCamera(id:displayName:)`.
public struct RoomPharmacistSightlineCamera: Sendable, Equatable {
    /// The placed verification station the camera stands at.
    public let stationID: RoomArchitecturalIdentifier
    public let pose: RoomArchitecturalCameraPose
    public let focalLength: RoomCameraFocalLength
    public let composition: RoomCameraComposition
    public let verticalCorrection: RoomCameraVerticalCorrection
    public let verticalLensShift: Double

    /// The camera height, in meters. This is exactly `RoomPharmacistSightline.eyeHeightMeters`.
    public var eyeHeightMeters: Double { pose.position.y }

    /// Saves this derived camera as an explicit authoring camera with its own identity.
    public func savedCamera(id: RoomArchitecturalIdentifier, displayName: String) -> RoomArchitecturalCamera {
        RoomArchitecturalCamera(
            id: id,
            displayName: displayName,
            focalLength: focalLength,
            composition: composition,
            verticalCorrection: verticalCorrection,
            verticalLensShift: verticalLensShift,
            pose: pose
        )
    }
}

/// The outcome of deriving a pharmacist sightline. Every failure is explicit so the caller can
/// ask for a station, or report that none exists. No state is guessed.
public enum RoomPharmacistSightlineStatus: Sendable, Equatable {
    case ready(RoomPharmacistSightlineCamera)
    /// No placed primary verification station exists, or the named selection is not one.
    case missingPrimaryStation
    /// More than one station exists and none was selected. The author must choose one.
    case ambiguousPrimaryStation(candidates: [RoomArchitecturalIdentifier])
    /// No retail or entrance opening exists to face, or the target coincides with the station.
    case missingTarget
}

/// Pharmacist sightline: the camera stands at the primary verification station with its eye at
/// exactly 1.62 m, looking across the floor toward the retail and entrance target. The 1.62 m is
/// the eye height, not an offset behind the station.
public enum RoomPharmacistSightline {
    /// The camera height at the station, in meters.
    public static let eyeHeightMeters = 1.62
    /// The natural architectural-eye focal length for the sightline view.
    public static let focalLength = RoomCameraFocalLength.millimeters28
    /// The fixture that serves as the primary verification station.
    public static let primaryStationFixtureID = RoomPharmacyFixtureID.rxWorkstation

    /// Derives the sightline for a scene. `selectingStation` resolves an ambiguous scene. A
    /// selection that is not a primary station reports `missingPrimaryStation`.
    public static func derive(
        from scene: RoomArchitecturalScene,
        selectingStation selected: RoomArchitecturalIdentifier? = nil
    ) -> RoomPharmacistSightlineStatus {
        // Placed fixtures are stored in identifier order, so candidates and choices are deterministic.
        let stations = scene.fixtures.filter { $0.fixtureID == primaryStationFixtureID }
        let station: RoomPlacedFixture
        if let selected {
            guard let match = stations.first(where: { $0.id == selected }) else {
                return .missingPrimaryStation
            }
            station = match
        } else if stations.isEmpty {
            return .missingPrimaryStation
        } else if stations.count > 1 {
            return .ambiguousPrimaryStation(candidates: stations.map(\.id))
        } else {
            station = stations[0]
        }

        guard let target = entranceTarget(in: scene) else {
            return .missingTarget
        }

        let position = RoomArchitecturalCameraPoint(
            x: station.placement.center.x,
            y: eyeHeightMeters,
            z: station.placement.center.z
        )
        let aim = RoomArchitecturalCameraPoint(x: target.x, y: eyeHeightMeters, z: target.z)
        guard position.x != aim.x || position.z != aim.z else {
            return .missingTarget
        }

        return .ready(
            RoomPharmacistSightlineCamera(
                stationID: station.id,
                pose: RoomArchitecturalCameraPose(position: position, target: aim),
                focalLength: focalLength,
                composition: .eyeLevel,
                verticalCorrection: RoomCameraComposition.eyeLevel.defaultVerticalCorrection,
                verticalLensShift: 0
            )
        )
    }

    /// The center of the first storefront, or the first door when there is no storefront. Openings
    /// are in identifier order, so the choice is deterministic.
    private static func entranceTarget(in scene: RoomArchitecturalScene) -> RoomArchitecturalPlanPoint? {
        let storefronts = scene.wallOpenings.filter { opening in
            if case .storefront = opening.kind { return true }
            return false
        }
        let doors = scene.wallOpenings.filter { opening in
            switch opening.kind {
            case .singleSwingDoor, .doubleSwingDoor: return true
            default: return false
            }
        }
        guard let opening = storefronts.first ?? doors.first,
              let wall = scene.walls.first(where: { $0.id == opening.hostWallID })
        else {
            return nil
        }
        let positions = Dictionary(uniqueKeysWithValues: scene.floorNodes.map { ($0.id, $0.position) })
        guard let start = positions[wall.startNodeID], let end = positions[wall.endNodeID] else {
            return nil
        }
        let length = hypot(end.x - start.x, end.z - start.z)
        guard length > 0 else { return nil }

        let fraction = (opening.startOffsetMeters + opening.widthMeters / 2) / length
        return RoomArchitecturalPlanPoint(
            x: start.x + (end.x - start.x) * fraction,
            z: start.z + (end.z - start.z) * fraction
        )
    }
}
