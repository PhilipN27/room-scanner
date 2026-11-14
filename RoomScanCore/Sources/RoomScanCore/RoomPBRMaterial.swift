import Foundation

/// Physical domains for PBR channels. Values outside these ranges are rejected, never clamped.
public enum RoomPBRMaterialLimits {
    /// The normal-map strength range. Zero flattens the map, and two is an extreme bump.
    public static let maximumNormalStrength = 2.0
    /// Refractive indices from vacuum-adjacent gases to dense optical glass.
    public static let indexOfRefractionRange: ClosedRange<Double> = 1...3
    /// The highest emitted luminance accepted, in nits. This covers bright LED chips.
    public static let maximumIntensityNits = 1_000_000.0
}

/// Local resource references are identifiers. Empty values are missing; anything that is not a
/// stable identifier (URLs, traversal, separators, whitespace, drive letters) is unsafe.
enum RoomPBRResourceReference {
    static func decode(_ raw: String, path: String) throws -> RoomArchitecturalIdentifier {
        guard !raw.isEmpty else {
            throw RoomArchitecturalSceneError.invalid(path: path, reason: .missingResourceReference)
        }
        do {
            return try RoomArchitecturalIdentifier(validating: raw)
        } catch {
            throw RoomArchitecturalSceneError.invalid(path: path, reason: .unsafeResourcePath)
        }
    }

    static func decodeOptional<Key: CodingKey>(
        _ container: KeyedDecodingContainer<Key>,
        forKey key: Key,
        path: String
    ) throws -> RoomArchitecturalIdentifier? {
        guard let raw = try container.decodeIfPresent(String.self, forKey: key) else {
            return nil
        }
        return try decode(raw, path: path)
    }
}

/// An sRGB color. Each channel is stored as authored, in 0 through 1, with no gamma conversion.
public struct RoomPBRColor: Codable, Sendable, Equatable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    private enum CodingKeys: String, CodingKey {
        case red, green, blue
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            red: try container.decode(Double.self, forKey: .red),
            green: try container.decode(Double.self, forKey: .green),
            blue: try container.decode(Double.self, forKey: .blue)
        )
    }
}

/// Normal-map input. `strength` scales the map; the map is an optional local resource.
public struct RoomPBRNormalChannel: Codable, Sendable, Equatable {
    public let strength: Double
    public let mapResourceID: RoomArchitecturalIdentifier?

    public init(strength: Double, mapResourceID: RoomArchitecturalIdentifier?) {
        self.strength = strength
        self.mapResourceID = mapResourceID
    }

    private enum CodingKeys: String, CodingKey {
        case strength, mapResourceID
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            strength: try container.decode(Double.self, forKey: .strength),
            mapResourceID: try RoomPBRResourceReference.decodeOptional(
                container,
                forKey: .mapResourceID,
                path: "normal.mapResourceID"
            )
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(strength, forKey: .strength)
        try container.encodeIfPresent(mapResourceID, forKey: .mapResourceID)
    }
}

/// A unit-interval channel such as roughness or metallic: one factor, with an optional map.
public struct RoomPBRScalarChannel: Codable, Sendable, Equatable {
    public let factor: Double
    public let mapResourceID: RoomArchitecturalIdentifier?

    public init(factor: Double, mapResourceID: RoomArchitecturalIdentifier?) {
        self.factor = factor
        self.mapResourceID = mapResourceID
    }

    private enum CodingKeys: String, CodingKey {
        case factor, mapResourceID
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            factor: try container.decode(Double.self, forKey: .factor),
            mapResourceID: try RoomPBRResourceReference.decodeOptional(
                container,
                forKey: .mapResourceID,
                path: "scalar.mapResourceID"
            )
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(factor, forKey: .factor)
        try container.encodeIfPresent(mapResourceID, forKey: .mapResourceID)
    }
}

/// Refraction and transmission for glass and other transparent surfaces.
public struct RoomPBRTransmission: Codable, Sendable, Equatable {
    public let indexOfRefraction: Double
    public let amount: Double
    public let roughness: Double

    public init(indexOfRefraction: Double, amount: Double, roughness: Double) {
        self.indexOfRefraction = indexOfRefraction
        self.amount = amount
        self.roughness = roughness
    }

    private enum CodingKeys: String, CodingKey {
        case indexOfRefraction, amount, roughness
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            indexOfRefraction: try container.decode(Double.self, forKey: .indexOfRefraction),
            amount: try container.decode(Double.self, forKey: .amount),
            roughness: try container.decode(Double.self, forKey: .roughness)
        )
    }
}

/// Emitted light for LEDs, lenses, and signage. Intensity is in nits (candela per square meter).
public struct RoomPBREmission: Codable, Sendable, Equatable {
    public let color: RoomPBRColor
    public let intensityNits: Double
    public let mapResourceID: RoomArchitecturalIdentifier?

    public init(color: RoomPBRColor, intensityNits: Double, mapResourceID: RoomArchitecturalIdentifier?) {
        self.color = color
        self.intensityNits = intensityNits
        self.mapResourceID = mapResourceID
    }

    private enum CodingKeys: String, CodingKey {
        case color, intensityNits, mapResourceID
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            color: try container.decode(RoomPBRColor.self, forKey: .color),
            intensityNits: try container.decode(Double.self, forKey: .intensityNits),
            mapResourceID: try RoomPBRResourceReference.decodeOptional(
                container,
                forKey: .mapResourceID,
                path: "emission.mapResourceID"
            )
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(color, forKey: .color)
        try container.encode(intensityNits, forKey: .intensityNits)
        try container.encodeIfPresent(mapResourceID, forKey: .mapResourceID)
    }
}

/// A physically based material. Every channel is stored explicitly so each value round-trips
/// exactly. `uvScale` is the physical size of one texture repeat, in meters. Texture pixels stay
/// in local resources named by identifier; the scene stores no pixels and no remote URLs.
public struct RoomPBRMaterial: Codable, Sendable, Equatable {
    public let id: RoomArchitecturalIdentifier
    public let displayName: String
    public let uvScale: RoomArchitecturalUVScale
    public let albedoResourceID: RoomArchitecturalIdentifier
    public let baseColorTint: RoomPBRColor
    public let normal: RoomPBRNormalChannel
    public let roughness: RoomPBRScalarChannel
    public let metallic: RoomPBRScalarChannel
    public let opacity: Double
    public let transmission: RoomPBRTransmission
    public let emission: RoomPBREmission

    public init(
        id: RoomArchitecturalIdentifier,
        displayName: String,
        uvScale: RoomArchitecturalUVScale,
        albedoResourceID: RoomArchitecturalIdentifier,
        baseColorTint: RoomPBRColor,
        normal: RoomPBRNormalChannel,
        roughness: RoomPBRScalarChannel,
        metallic: RoomPBRScalarChannel,
        opacity: Double,
        transmission: RoomPBRTransmission,
        emission: RoomPBREmission
    ) {
        self.id = id
        self.displayName = displayName
        self.uvScale = uvScale
        self.albedoResourceID = albedoResourceID
        self.baseColorTint = baseColorTint
        self.normal = normal
        self.roughness = roughness
        self.metallic = metallic
        self.opacity = opacity
        self.transmission = transmission
        self.emission = emission
    }

    /// A diffuse, fully opaque, non-emissive material with neutral channels and no maps.
    public static func opaque(
        id: RoomArchitecturalIdentifier,
        displayName: String,
        albedoResourceID: RoomArchitecturalIdentifier,
        uvScale: RoomArchitecturalUVScale
    ) -> RoomPBRMaterial {
        RoomPBRMaterial(
            id: id,
            displayName: displayName,
            uvScale: uvScale,
            albedoResourceID: albedoResourceID,
            baseColorTint: RoomPBRColor(red: 1, green: 1, blue: 1),
            normal: RoomPBRNormalChannel(strength: 1, mapResourceID: nil),
            roughness: RoomPBRScalarChannel(factor: 0.5, mapResourceID: nil),
            metallic: RoomPBRScalarChannel(factor: 0, mapResourceID: nil),
            opacity: 1,
            transmission: RoomPBRTransmission(indexOfRefraction: 1.5, amount: 0, roughness: 0),
            emission: RoomPBREmission(color: RoomPBRColor(red: 0, green: 0, blue: 0), intensityNits: 0, mapResourceID: nil)
        )
    }

    private enum CodingKeys: String, CodingKey {
        case id, displayName, uvScale, albedoResourceID, baseColorTint, normal
        case roughness, metallic, opacity, transmission, emission
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(RoomArchitecturalIdentifier.self, forKey: .id)
        let base = "materials[\(id.rawValue)]"
        self.init(
            id: id,
            displayName: try container.decode(String.self, forKey: .displayName),
            uvScale: try container.decode(RoomArchitecturalUVScale.self, forKey: .uvScale),
            albedoResourceID: try RoomPBRResourceReference.decode(
                try container.decode(String.self, forKey: .albedoResourceID),
                path: "\(base).albedoResourceID"
            ),
            baseColorTint: try container.decode(RoomPBRColor.self, forKey: .baseColorTint),
            normal: try container.decode(RoomPBRNormalChannel.self, forKey: .normal),
            roughness: try container.decode(RoomPBRScalarChannel.self, forKey: .roughness),
            metallic: try container.decode(RoomPBRScalarChannel.self, forKey: .metallic),
            opacity: try container.decode(Double.self, forKey: .opacity),
            transmission: try container.decode(RoomPBRTransmission.self, forKey: .transmission),
            emission: try container.decode(RoomPBREmission.self, forKey: .emission)
        )
    }
}
