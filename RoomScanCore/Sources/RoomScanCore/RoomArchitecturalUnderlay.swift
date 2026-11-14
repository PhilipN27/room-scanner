import Foundation

/// Source formats a blueprint underlay may reference. Core records the format and never decodes
/// the resource; the app owns rasterization and presentation.
public enum RoomArchitecturalUnderlayKind: String, Codable, CaseIterable, Sendable, Equatable {
    case pdf
    case png
    case jpeg

    /// File extensions accepted for this kind. Matching is exact and lowercase.
    var acceptedExtensions: [String] {
        switch self {
        case .pdf: ["pdf"]
        case .png: ["png"]
        case .jpeg: ["jpg", "jpeg"]
        }
    }
}

/// A reference point in source coordinates: PDF page points or raster pixels.
public struct RoomArchitecturalSourcePoint: Codable, Sendable, Equatable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    private enum CodingKeys: String, CodingKey {
        case x, y
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            x: try container.decode(Double.self, forKey: .x),
            y: try container.decode(Double.self, forKey: .y)
        )
    }
}

/// Two-point scale and placement for a source underlay.
///
/// The first source point lands on `anchorMeters`. The second lands at `realLengthMeters` from the
/// first, along `directionRadians` measured in the plan as `atan2(dz, dx)`. Every value is finite
/// and bounded, and the reference points may not coincide.
public struct RoomArchitecturalUnderlayCalibration: Codable, Sendable, Equatable {
    /// Source separations below this many source units are treated as coincident.
    public static let minimumSourceSeparation: Double = 1e-6
    /// Largest magnitude accepted for a source coordinate.
    public static let maximumSourceCoordinate: Double = 1_000_000

    public let firstSourcePoint: RoomArchitecturalSourcePoint
    public let secondSourcePoint: RoomArchitecturalSourcePoint
    public let realLengthMeters: Double
    public let anchorMeters: RoomArchitecturalPlanPoint
    public let directionRadians: Double

    public init(
        firstSourcePoint: RoomArchitecturalSourcePoint,
        secondSourcePoint: RoomArchitecturalSourcePoint,
        realLengthMeters: Double,
        anchorMeters: RoomArchitecturalPlanPoint,
        directionRadians: Double
    ) throws {
        try Self.requireSourcePoint(firstSourcePoint, path: "calibration.firstSourcePoint")
        try Self.requireSourcePoint(secondSourcePoint, path: "calibration.secondSourcePoint")
        try RoomArchitecturalSceneValidation.requirePositive(realLengthMeters, "calibration.realLengthMeters")
        try RoomArchitecturalSceneValidation.requireBounded(anchorMeters.x, "calibration.anchorMeters.x")
        try RoomArchitecturalSceneValidation.requireBounded(anchorMeters.z, "calibration.anchorMeters.z")
        try RoomArchitecturalSceneValidation.requireFinite(directionRadians, "calibration.directionRadians")

        let separation = Self.sourceSeparation(firstSourcePoint, secondSourcePoint)
        guard separation >= Self.minimumSourceSeparation else {
            throw RoomArchitecturalSceneError.invalid(
                path: "calibration.secondSourcePoint",
                reason: .coincidentCalibrationPoints
            )
        }

        self.firstSourcePoint = firstSourcePoint
        self.secondSourcePoint = secondSourcePoint
        self.realLengthMeters = realLengthMeters
        self.anchorMeters = anchorMeters
        self.directionRadians = directionRadians
    }

    /// Meters per source unit, derived from the entered real length.
    public var scaleMetersPerSourceUnit: Double {
        realLengthMeters / Self.sourceSeparation(firstSourcePoint, secondSourcePoint)
    }

    /// Plan rotation applied to source directions so the reference pair points along `directionRadians`.
    public var rotationRadians: Double {
        let dx = secondSourcePoint.x - firstSourcePoint.x
        let dy = secondSourcePoint.y - firstSourcePoint.y
        return directionRadians - atan2(dy, dx)
    }

    /// Maps a source point into the plan.
    public func planPoint(forSourcePoint point: RoomArchitecturalSourcePoint) -> RoomArchitecturalPlanPoint {
        let u = point.x - firstSourcePoint.x
        let v = point.y - firstSourcePoint.y
        let cosine = cos(rotationRadians)
        let sine = sin(rotationRadians)
        let scale = scaleMetersPerSourceUnit
        return RoomArchitecturalPlanPoint(
            x: anchorMeters.x + scale * (cosine * u - sine * v),
            z: anchorMeters.z + scale * (sine * u + cosine * v)
        )
    }

    /// Maps a plan point back into source coordinates.
    public func sourcePoint(forPlanPoint point: RoomArchitecturalPlanPoint) -> RoomArchitecturalSourcePoint {
        let dx = point.x - anchorMeters.x
        let dz = point.z - anchorMeters.z
        let cosine = cos(rotationRadians)
        let sine = sin(rotationRadians)
        let scale = scaleMetersPerSourceUnit
        let u = (cosine * dx + sine * dz) / scale
        let v = (-sine * dx + cosine * dz) / scale
        return RoomArchitecturalSourcePoint(x: firstSourcePoint.x + u, y: firstSourcePoint.y + v)
    }

    /// Residuals for the calibration itself: the anchor error for the first point and the length
    /// error between the two mapped reference points. Both are zero up to floating-point rounding.
    public func residualsMeters() -> (first: Double, second: Double) {
        let firstPlan = planPoint(forSourcePoint: firstSourcePoint)
        let secondPlan = planPoint(forSourcePoint: secondSourcePoint)
        let firstResidual = hypot(firstPlan.x - anchorMeters.x, firstPlan.z - anchorMeters.z)
        let secondResidual = abs(hypot(secondPlan.x - firstPlan.x, secondPlan.z - firstPlan.z) - realLengthMeters)
        return (firstResidual, secondResidual)
    }

    private enum CodingKeys: String, CodingKey {
        case firstSourcePoint, secondSourcePoint, realLengthMeters, anchorMeters, directionRadians
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            firstSourcePoint: container.decode(RoomArchitecturalSourcePoint.self, forKey: .firstSourcePoint),
            secondSourcePoint: container.decode(RoomArchitecturalSourcePoint.self, forKey: .secondSourcePoint),
            realLengthMeters: container.decode(Double.self, forKey: .realLengthMeters),
            anchorMeters: container.decode(RoomArchitecturalPlanPoint.self, forKey: .anchorMeters),
            directionRadians: container.decode(Double.self, forKey: .directionRadians)
        )
    }

    private static func sourceSeparation(
        _ first: RoomArchitecturalSourcePoint,
        _ second: RoomArchitecturalSourcePoint
    ) -> Double {
        hypot(second.x - first.x, second.y - first.y)
    }

    private static func requireSourcePoint(_ point: RoomArchitecturalSourcePoint, path: String) throws {
        for (value, axis) in [(point.x, "x"), (point.y, "y")] {
            try RoomArchitecturalSceneValidation.requireFinite(value, "\(path).\(axis)")
            guard abs(value) <= maximumSourceCoordinate else {
                throw RoomArchitecturalSceneError.invalid(path: "\(path).\(axis)", reason: .outOfRange)
            }
        }
    }
}

/// Identity of the resource a blueprint underlay was calibrated from.
///
/// `resourcePath` is a revision-relative path under `underlays/`. The digest and byte count bind the
/// scene to the exact bytes that were staged with the revision.
public struct RoomArchitecturalUnderlaySource: Codable, Sendable, Equatable {
    /// Directory every underlay resource lives in, relative to the revision.
    public static let resourceDirectory = "underlays"

    public let kind: RoomArchitecturalUnderlayKind
    public let resourcePath: String
    public let byteCount: Int
    public let sha256Hex: String

    public init(
        kind: RoomArchitecturalUnderlayKind,
        resourcePath: String,
        byteCount: Int,
        sha256Hex: String
    ) throws {
        guard Self.isSafeResourcePath(resourcePath) else {
            throw RoomArchitecturalSceneError.invalid(path: "underlay.source.resourcePath", reason: .unsafeResourcePath)
        }
        let fileName = resourcePath.split(separator: "/", omittingEmptySubsequences: false).last.map(String.init) ?? ""
        guard let dot = fileName.lastIndex(of: "."),
              kind.acceptedExtensions.contains(String(fileName[fileName.index(after: dot)...]))
        else {
            throw RoomArchitecturalSceneError.invalid(path: "underlay.source.resourcePath", reason: .resourceKindMismatch)
        }
        guard Self.isLowercaseSHA256Hex(sha256Hex) else {
            throw RoomArchitecturalSceneError.invalid(path: "underlay.source.sha256Hex", reason: .invalidDigest)
        }
        guard byteCount > 0 else {
            throw RoomArchitecturalSceneError.invalid(path: "underlay.source.byteCount", reason: .nonPositiveValue)
        }

        self.kind = kind
        self.resourcePath = resourcePath
        self.byteCount = byteCount
        self.sha256Hex = sha256Hex
    }

    /// Accepts only `underlays/<segment>[/<segment>...]` with non-empty segments that are not `.` or
    /// `..`, and rejects absolute paths, backslashes, colons, and control characters.
    static func isSafeResourcePath(_ path: String) -> Bool {
        let prefix = resourceDirectory + "/"
        guard path.hasPrefix(prefix), path.count <= 512 else {
            return false
        }
        guard !path.contains("\\"), !path.contains(":") else {
            return false
        }
        guard !path.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) else {
            return false
        }
        let segments = path.split(separator: "/", omittingEmptySubsequences: false).dropFirst()
        return !segments.isEmpty && segments.allSatisfy { segment in
            !segment.isEmpty && segment != "." && segment != ".."
        }
    }

    static func isLowercaseSHA256Hex(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy { byte in
            (byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9"))
                || (byte >= UInt8(ascii: "a") && byte <= UInt8(ascii: "f"))
        }
    }

    private enum CodingKeys: String, CodingKey {
        case kind, resourcePath, byteCount, sha256Hex
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            kind: container.decode(RoomArchitecturalUnderlayKind.self, forKey: .kind),
            resourcePath: container.decode(String.self, forKey: .resourcePath),
            byteCount: container.decode(Int.self, forKey: .byteCount),
            sha256Hex: container.decode(String.self, forKey: .sha256Hex)
        )
    }
}

/// A calibrated blueprint underlay: a source identity, its two-point calibration, and opacity.
public struct RoomArchitecturalUnderlay: Codable, Sendable, Equatable {
    public let id: RoomArchitecturalIdentifier
    public let source: RoomArchitecturalUnderlaySource
    public let calibration: RoomArchitecturalUnderlayCalibration
    /// Presentation opacity in `0...1`. Core stores it; the app applies it.
    public let opacity: Double

    public init(
        id: RoomArchitecturalIdentifier,
        source: RoomArchitecturalUnderlaySource,
        calibration: RoomArchitecturalUnderlayCalibration,
        opacity: Double
    ) throws {
        try RoomArchitecturalSceneValidation.requireFinite(opacity, "underlay.opacity")
        guard opacity >= 0, opacity <= 1 else {
            throw RoomArchitecturalSceneError.invalid(path: "underlay.opacity", reason: .outOfRange)
        }
        self.id = id
        self.source = source
        self.calibration = calibration
        self.opacity = opacity
    }

    private enum CodingKeys: String, CodingKey {
        case id, source, calibration, opacity
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            id: container.decode(RoomArchitecturalIdentifier.self, forKey: .id),
            source: container.decode(RoomArchitecturalUnderlaySource.self, forKey: .source),
            calibration: container.decode(RoomArchitecturalUnderlayCalibration.self, forKey: .calibration),
            opacity: container.decode(Double.self, forKey: .opacity)
        )
    }
}
