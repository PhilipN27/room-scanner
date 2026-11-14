import Foundation

/// The approved focal-length presets, in millimeters.
public enum RoomCameraFocalLength: Int, CaseIterable, Sendable, Equatable {
    /// Wide interior views.
    case millimeters24 = 24
    /// Natural architectural eye.
    case millimeters28 = 28
    /// Detail and millwork vignettes.
    case millimeters35 = 35
}

/// How a camera is composed. Eye-level and render compositions default to two-point correction.
public enum RoomCameraComposition: String, Codable, CaseIterable, Sendable, Equatable {
    case eyeLevel = "eye-level"
    case render
    case free

    /// The correction a camera gets when the author does not choose one explicitly.
    public var defaultVerticalCorrection: RoomCameraVerticalCorrection {
        switch self {
        case .eyeLevel, .render: return .twoPoint
        case .free: return .none
        }
    }
}

/// Keeps vertical lines vertical. `twoPoint` levels the camera; `none` leaves perspective uncorrected.
public enum RoomCameraVerticalCorrection: String, Codable, CaseIterable, Sendable, Equatable {
    case twoPoint = "two-point"
    case none
}

/// A position or target in canonical meters, with Y up.
public struct RoomArchitecturalCameraPoint: Codable, Sendable, Equatable {
    public let x: Double
    public let y: Double
    public let z: Double

    public init(x: Double, y: Double, z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    private enum CodingKeys: String, CodingKey {
        case x, y, z
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            x: try container.decode(Double.self, forKey: .x),
            y: try container.decode(Double.self, forKey: .y),
            z: try container.decode(Double.self, forKey: .z)
        )
    }
}

/// Where the camera stands and what it looks at.
public struct RoomArchitecturalCameraPose: Codable, Sendable, Equatable {
    public let position: RoomArchitecturalCameraPoint
    public let target: RoomArchitecturalCameraPoint

    public init(position: RoomArchitecturalCameraPoint, target: RoomArchitecturalCameraPoint) {
        self.position = position
        self.target = target
    }

    private enum CodingKeys: String, CodingKey {
        case position, target
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            position: try container.decode(RoomArchitecturalCameraPoint.self, forKey: .position),
            target: try container.decode(RoomArchitecturalCameraPoint.self, forKey: .target)
        )
    }
}

/// An explicit authoring camera. Saved cameras are scene revisions. Navigation that does not save
/// one stays transient, as `RoomCameraNavigationState`.
public struct RoomArchitecturalCamera: Codable, Sendable, Equatable {
    /// The highest camera position the schema accepts, in meters.
    public static let maximumHeightMeters = 3.0
    /// The largest lens shift magnitude, as a fraction of the sensor height.
    public static let maximumLensShift = 1.0

    public let id: RoomArchitecturalIdentifier
    public let displayName: String
    public let focalLength: RoomCameraFocalLength
    public let composition: RoomCameraComposition
    public let verticalCorrection: RoomCameraVerticalCorrection
    /// Vertical lens shift as a fraction of the sensor height, in -1 through 1.
    public let verticalLensShift: Double
    public let pose: RoomArchitecturalCameraPose

    /// Passing no correction selects the composition's default, so the stored value is always explicit.
    public init(
        id: RoomArchitecturalIdentifier,
        displayName: String,
        focalLength: RoomCameraFocalLength,
        composition: RoomCameraComposition,
        verticalCorrection: RoomCameraVerticalCorrection? = nil,
        verticalLensShift: Double = 0,
        pose: RoomArchitecturalCameraPose
    ) {
        self.id = id
        self.displayName = displayName
        self.focalLength = focalLength
        self.composition = composition
        self.verticalCorrection = verticalCorrection ?? composition.defaultVerticalCorrection
        self.verticalLensShift = verticalLensShift
        self.pose = pose
    }

    private enum CodingKeys: String, CodingKey {
        case id, displayName, focalLength, composition, verticalCorrection, verticalLensShift, pose
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let focalMillimeters = try container.decode(Int.self, forKey: .focalLength)
        guard let focalLength = RoomCameraFocalLength(rawValue: focalMillimeters) else {
            throw RoomArchitecturalSceneError.invalid(path: "savedCameras.focalLength", reason: .unsupportedOption)
        }
        self.init(
            id: try container.decode(RoomArchitecturalIdentifier.self, forKey: .id),
            displayName: try container.decode(String.self, forKey: .displayName),
            focalLength: focalLength,
            composition: try container.decode(RoomCameraComposition.self, forKey: .composition),
            verticalCorrection: try container.decode(RoomCameraVerticalCorrection.self, forKey: .verticalCorrection),
            verticalLensShift: try container.decode(Double.self, forKey: .verticalLensShift),
            pose: try container.decode(RoomArchitecturalCameraPose.self, forKey: .pose)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(displayName, forKey: .displayName)
        try container.encode(focalLength.rawValue, forKey: .focalLength)
        try container.encode(composition, forKey: .composition)
        try container.encode(verticalCorrection, forKey: .verticalCorrection)
        try container.encode(verticalLensShift, forKey: .verticalLensShift)
        try container.encode(pose, forKey: .pose)
    }
}

/// Transient viewing state for camera navigation. Moving, turning, or previewing the camera
/// changes only this value. It never edits a scene, so it creates no revision. Only an explicit
/// save of a camera creates one.
public struct RoomCameraNavigationState: Sendable, Equatable {
    public let pose: RoomArchitecturalCameraPose

    public init(pose: RoomArchitecturalCameraPose) {
        self.pose = pose
    }

    /// Moves the camera and its target together across the floor plane, in meters.
    public func translated(deltaX: Double, deltaZ: Double) throws -> RoomCameraNavigationState {
        try RoomCameraNavigationState(pose: RoomArchitecturalCameraPose(
            position: Self.moved(pose.position, deltaX: deltaX, deltaZ: deltaZ),
            target: Self.moved(pose.target, deltaX: deltaX, deltaZ: deltaZ)
        ))
    }

    /// Turns the target about the camera's vertical axis. Eye height and target distance are kept.
    public func turned(byRadians radians: Double) throws -> RoomCameraNavigationState {
        try RoomArchitecturalSceneValidation.requireFinite(radians, "navigation.radians")
        let dx = pose.target.x - pose.position.x
        let dz = pose.target.z - pose.position.z
        let cosine = cos(radians)
        let sine = sin(radians)
        let target = RoomArchitecturalCameraPoint(
            x: pose.position.x + dx * cosine - dz * sine,
            y: pose.target.y,
            z: pose.position.z + dx * sine + dz * cosine
        )
        return RoomCameraNavigationState(pose: RoomArchitecturalCameraPose(position: pose.position, target: target))
    }

    private static func moved(_ point: RoomArchitecturalCameraPoint, deltaX: Double, deltaZ: Double) throws -> RoomArchitecturalCameraPoint {
        try RoomArchitecturalSceneValidation.requireFinite(deltaX, "navigation.deltaX")
        try RoomArchitecturalSceneValidation.requireFinite(deltaZ, "navigation.deltaZ")
        return RoomArchitecturalCameraPoint(x: point.x + deltaX, y: point.y, z: point.z + deltaZ)
    }
}
