import Foundation

/// Canonical byte encoding and fail-closed decoding for `RoomArchitecturalScene`.
///
/// Encoding uses sorted keys and unescaped slashes, so one semantic scene has one byte sequence.
/// Decoding rejects unsupported versions, malformed or non-finite JSON, duplicate object members,
/// unknown members, unknown discriminators, out-of-order collections, and every invalid value.
public enum RoomArchitecturalSceneCodec {
    public static func encode(_ scene: RoomArchitecturalScene) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(scene)
    }

    public static func decode(_ data: Data) throws -> RoomArchitecturalScene {
        try RoomArchitecturalJSONGuard.validate(data)

        let header: RoomArchitecturalSchemaHeader
        do {
            header = try JSONDecoder().decode(RoomArchitecturalSchemaHeader.self, from: data)
        } catch {
            throw RoomArchitecturalSceneError.malformedDocument(reason: "document is not a JSON object")
        }
        guard header.schemaVersion == RoomArchitecturalSceneSchema.version else {
            throw RoomArchitecturalSceneError.unsupportedSchemaVersion(found: header.schemaVersion)
        }

        do {
            return try JSONDecoder().decode(RoomArchitecturalScene.self, from: data)
        } catch let error as RoomArchitecturalSceneError {
            throw error
        } catch let error as DecodingError {
            throw RoomArchitecturalSceneError.malformedDocument(reason: Self.describe(error))
        } catch {
            throw RoomArchitecturalSceneError.malformedDocument(reason: "document does not match the schema")
        }
    }

    /// SHA-256 of the canonical encoding, as lowercase hexadecimal.
    public static func sha256(of scene: RoomArchitecturalScene) throws -> String {
        RoomSHA256.hexDigest(of: try encode(scene))
    }

    private static func describe(_ error: DecodingError) -> String {
        let context: DecodingError.Context
        switch error {
        case let .keyNotFound(_, found): context = found
        case let .valueNotFound(_, found): context = found
        case let .typeMismatch(_, found): context = found
        case let .dataCorrupted(found): context = found
        @unknown default: return "document does not match the schema"
        }
        let path = context.codingPath.map(\.stringValue).joined(separator: ".")
        return path.isEmpty ? "document does not match the schema" : "document does not match the schema at \(path)"
    }
}

/// Reads only the schema version so an unsupported document reports that before any other rule.
private struct RoomArchitecturalSchemaHeader: Decodable {
    let schemaVersion: String?

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try? container.decodeIfPresent(String.self, forKey: .schemaVersion)
    }
}

/// A key that accepts any member name, used to inspect an object's members without a schema.
struct RoomArchitecturalAnyKey: CodingKey {
    let stringValue: String
    let intValue: Int? = nil

    init?(stringValue: String) {
        self.stringValue = stringValue
    }

    init?(intValue: Int) {
        return nil
    }
}

extension Decoder {
    /// Rejects any object member whose name is not a case of `Keys`.
    ///
    /// Synthesized `Decodable` silently ignores unknown members. Each schema object calls this first,
    /// so vendor or renderer members fail closed instead of being dropped.
    func requireClosedKeys<Keys: CodingKey>(_ keys: Keys.Type) throws {
        let container = try container(keyedBy: RoomArchitecturalAnyKey.self)
        guard container.allKeys.allSatisfy({ Keys(stringValue: $0.stringValue) != nil }) else {
            throw RoomArchitecturalSceneError.noncanonicalEncoding
        }
    }

    /// The location of a discriminator member relative to the object that owns it, such as `kind.type`.
    var discriminatorPath: String {
        "\(codingPath.last?.stringValue ?? "value").type"
    }
}

/// Fail-closed syntax scan for scene documents.
///
/// `JSONDecoder` keeps the last value of a duplicated object member, which would let a document
/// hide one value behind another. This scan rejects duplicate members, non-finite numbers, and
/// nesting deeper than `maximumDepth` before typed decoding starts.
enum RoomArchitecturalJSONGuard {
    static let maximumDepth = 64

    static func validate(_ data: Data) throws {
        var scanner = Scanner(bytes: [UInt8](data))
        try scanner.scanDocument()
    }

    private struct Scanner {
        let bytes: [UInt8]
        var index = 0
        var depth = 0

        private var current: UInt8? {
            index < bytes.count ? bytes[index] : nil
        }

        mutating func scanDocument() throws {
            skipWhitespace()
            try scanValue()
            skipWhitespace()
            guard index == bytes.count else {
                throw failure("unexpected content after the document")
            }
        }

        private mutating func scanValue() throws {
            guard let byte = current else {
                throw failure("unexpected end of document")
            }
            switch byte {
            case UInt8(ascii: "{"):
                try scanObject()
            case UInt8(ascii: "["):
                try scanArray()
            case UInt8(ascii: "\""):
                _ = try scanString()
            case UInt8(ascii: "t"):
                try scanLiteral("true")
            case UInt8(ascii: "f"):
                try scanLiteral("false")
            case UInt8(ascii: "n"):
                try scanLiteral("null")
            case UInt8(ascii: "-"), UInt8(ascii: "0")...UInt8(ascii: "9"):
                try scanNumber()
            default:
                throw failure("unexpected token")
            }
        }

        private mutating func scanObject() throws {
            try enterContainer()
            index += 1
            skipWhitespace()
            if current == UInt8(ascii: "}") {
                index += 1
                depth -= 1
                return
            }

            var names = Set<String>()
            while true {
                skipWhitespace()
                guard current == UInt8(ascii: "\"") else {
                    throw failure("expected an object member name")
                }
                let name = try scanString()
                guard names.insert(name).inserted else {
                    throw failure("duplicate object member")
                }
                skipWhitespace()
                try expect(UInt8(ascii: ":"))
                skipWhitespace()
                try scanValue()
                skipWhitespace()
                guard let next = current else {
                    throw failure("unterminated object")
                }
                index += 1
                if next == UInt8(ascii: "}") {
                    break
                }
                guard next == UInt8(ascii: ",") else {
                    throw failure("expected a comma or closing brace")
                }
            }
            depth -= 1
        }

        private mutating func scanArray() throws {
            try enterContainer()
            index += 1
            skipWhitespace()
            if current == UInt8(ascii: "]") {
                index += 1
                depth -= 1
                return
            }

            while true {
                skipWhitespace()
                try scanValue()
                skipWhitespace()
                guard let next = current else {
                    throw failure("unterminated array")
                }
                index += 1
                if next == UInt8(ascii: "]") {
                    break
                }
                guard next == UInt8(ascii: ",") else {
                    throw failure("expected a comma or closing bracket")
                }
            }
            depth -= 1
        }

        /// Scans a string and returns its decoded text, so member names compare by value.
        private mutating func scanString() throws -> String {
            index += 1
            var buffer: [UInt8] = []
            while true {
                guard let byte = current else {
                    throw failure("unterminated string")
                }
                index += 1
                switch byte {
                case UInt8(ascii: "\""):
                    guard let text = String(bytes: buffer, encoding: .utf8) else {
                        throw failure("string is not valid UTF-8")
                    }
                    return text
                case UInt8(ascii: "\\"):
                    try scanEscape(into: &buffer)
                case 0x00...0x1F:
                    throw failure("control character in string")
                default:
                    buffer.append(byte)
                }
            }
        }

        private mutating func scanEscape(into buffer: inout [UInt8]) throws {
            guard let byte = current else {
                throw failure("unterminated escape")
            }
            index += 1
            switch byte {
            case UInt8(ascii: "\""), UInt8(ascii: "\\"), UInt8(ascii: "/"):
                buffer.append(byte)
            case UInt8(ascii: "b"):
                buffer.append(0x08)
            case UInt8(ascii: "f"):
                buffer.append(0x0C)
            case UInt8(ascii: "n"):
                buffer.append(0x0A)
            case UInt8(ascii: "r"):
                buffer.append(0x0D)
            case UInt8(ascii: "t"):
                buffer.append(0x09)
            case UInt8(ascii: "u"):
                let scalar = try scanUnicodeEscape()
                buffer.append(contentsOf: Array(String(scalar).utf8))
            default:
                throw failure("invalid string escape")
            }
        }

        private mutating func scanUnicodeEscape() throws -> Unicode.Scalar {
            let high = try scanHexQuad()
            if (0xD800...0xDBFF).contains(high) {
                guard current == UInt8(ascii: "\\"), index + 1 < bytes.count, bytes[index + 1] == UInt8(ascii: "u") else {
                    throw failure("unpaired surrogate escape")
                }
                index += 2
                let low = try scanHexQuad()
                guard (0xDC00...0xDFFF).contains(low),
                      let scalar = Unicode.Scalar(0x10000 + ((high - 0xD800) << 10) + (low - 0xDC00))
                else {
                    throw failure("unpaired surrogate escape")
                }
                return scalar
            }
            guard let scalar = Unicode.Scalar(high) else {
                throw failure("unpaired surrogate escape")
            }
            return scalar
        }

        private mutating func scanHexQuad() throws -> UInt32 {
            var value: UInt32 = 0
            for _ in 0..<4 {
                guard let byte = current, let digit = hexValue(byte) else {
                    throw failure("invalid unicode escape")
                }
                value = (value << 4) | digit
                index += 1
            }
            return value
        }

        private mutating func scanLiteral(_ text: String) throws {
            for byte in text.utf8 {
                guard current == byte else {
                    throw failure("invalid literal")
                }
                index += 1
            }
        }

        /// Scans JSON number grammar. Values outside the finite `Double` range are rejected.
        private mutating func scanNumber() throws {
            let start = index
            if current == UInt8(ascii: "-") {
                index += 1
            }
            guard let first = current, isDigit(first) else {
                throw failure("invalid number")
            }
            if first == UInt8(ascii: "0") {
                index += 1
            } else {
                skipDigits()
            }
            if current == UInt8(ascii: ".") {
                index += 1
                guard let digit = current, isDigit(digit) else {
                    throw failure("invalid number")
                }
                skipDigits()
            }
            if current == UInt8(ascii: "e") || current == UInt8(ascii: "E") {
                index += 1
                if current == UInt8(ascii: "+") || current == UInt8(ascii: "-") {
                    index += 1
                }
                guard let digit = current, isDigit(digit) else {
                    throw failure("invalid number")
                }
                skipDigits()
            }
            let text = String(decoding: bytes[start..<index], as: UTF8.self)
            guard let value = Double(text), value.isFinite else {
                throw failure("non-finite number")
            }
        }

        private mutating func skipDigits() {
            while let byte = current, isDigit(byte) {
                index += 1
            }
        }

        private mutating func skipWhitespace() {
            while let byte = current,
                  byte == 0x20 || byte == 0x09 || byte == 0x0A || byte == 0x0D {
                index += 1
            }
        }

        private mutating func expect(_ byte: UInt8) throws {
            guard current == byte else {
                throw failure("expected \(String(UnicodeScalar(byte)))")
            }
            index += 1
        }

        private mutating func enterContainer() throws {
            depth += 1
            guard depth <= RoomArchitecturalJSONGuard.maximumDepth else {
                throw failure("document nesting is too deep")
            }
        }

        private func isDigit(_ byte: UInt8) -> Bool {
            (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
        }

        private func hexValue(_ byte: UInt8) -> UInt32? {
            switch byte {
            case UInt8(ascii: "0")...UInt8(ascii: "9"): return UInt32(byte - UInt8(ascii: "0"))
            case UInt8(ascii: "a")...UInt8(ascii: "f"): return UInt32(byte - UInt8(ascii: "a") + 10)
            case UInt8(ascii: "A")...UInt8(ascii: "F"): return UInt32(byte - UInt8(ascii: "A") + 10)
            default: return nil
            }
        }

        private func failure(_ reason: String) -> RoomArchitecturalSceneError {
            .malformedDocument(reason: reason)
        }
    }
}
