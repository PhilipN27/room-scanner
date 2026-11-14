import Foundation

/// The dimensions and options of one placed pharmacy fixture, in canonical meters.
///
/// Variants are plain values. A placed fixture validates a variant against its identifier before
/// it exists, so an unsupported variant never commits.
public enum RoomPharmacyFixtureVariant: Codable, Sendable, Equatable {
    /// A family with a dimensional and option contract, such as a gondola or a drug bay.
    case standard(RoomPharmacyStandardVariant)
    /// The mandatory accessible Rx counter contract, which has its own geometry.
    case rxCounter(RoomPharmacyRxCounterVariant)

    private enum CodingKeys: String, CodingKey {
        case kind, value
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(String.self, forKey: .kind) {
        case "standard":
            self = .standard(try container.decode(RoomPharmacyStandardVariant.self, forKey: .value))
        case "rxCounter":
            self = .rxCounter(try container.decode(RoomPharmacyRxCounterVariant.self, forKey: .value))
        default:
            throw RoomArchitecturalSceneError.unsupportedDiscriminator(path: "variant.kind")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .standard(variant):
            try container.encode("standard", forKey: .kind)
            try container.encode(variant, forKey: .value)
        case let .rxCounter(variant):
            try container.encode("rxCounter", forKey: .kind)
            try container.encode(variant, forKey: .value)
        }
    }
}

/// One declared option value. It encodes as a bare JSON string, boolean, or integer.
public enum RoomPharmacyOptionValue: Codable, Sendable, Equatable {
    case choice(String)
    case flag(Bool)
    case count(Int)

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let flag = try? container.decode(Bool.self) {
            self = .flag(flag)
        } else if let count = try? container.decode(Int.self) {
            self = .count(count)
        } else {
            self = .choice(try container.decode(String.self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .choice(value): try container.encode(value)
        case let .flag(value): try container.encode(value)
        case let .count(value): try container.encode(value)
        }
    }
}

/// A standard family variant. Dimensions are canonical meters, and options hold one value for
/// each key the family declares. Encoding writes options in sorted key order.
public struct RoomPharmacyStandardVariant: Codable, Sendable, Equatable {
    public let widthMeters: Double
    public let depthMeters: Double
    public let heightMeters: Double
    public let options: [String: RoomPharmacyOptionValue]

    public init(
        widthMeters: Double,
        depthMeters: Double,
        heightMeters: Double,
        options: [String: RoomPharmacyOptionValue]
    ) {
        self.widthMeters = widthMeters
        self.depthMeters = depthMeters
        self.heightMeters = heightMeters
        self.options = options
    }

    private enum CodingKeys: String, CodingKey {
        case widthMeters, depthMeters, heightMeters, options
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let optionContainer = try container.nestedContainer(keyedBy: RoomArchitecturalAnyKey.self, forKey: .options)
        var options: [String: RoomPharmacyOptionValue] = [:]
        for key in optionContainer.allKeys {
            options[key.stringValue] = try optionContainer.decode(RoomPharmacyOptionValue.self, forKey: key)
        }
        self.init(
            widthMeters: try container.decode(Double.self, forKey: .widthMeters),
            depthMeters: try container.decode(Double.self, forKey: .depthMeters),
            heightMeters: try container.decode(Double.self, forKey: .heightMeters),
            options: options
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(widthMeters, forKey: .widthMeters)
        try container.encode(depthMeters, forKey: .depthMeters)
        try container.encode(heightMeters, forKey: .heightMeters)
        var optionContainer = container.nestedContainer(keyedBy: RoomArchitecturalAnyKey.self, forKey: .options)
        for (name, value) in options.sorted(by: { $0.key < $1.key }) {
            guard let key = RoomArchitecturalAnyKey(stringValue: name) else {
                throw RoomArchitecturalSceneError.noncanonicalEncoding
            }
            try optionContainer.encode(value, forKey: key)
        }
    }
}
