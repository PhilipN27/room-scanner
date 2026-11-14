import Foundation

/// Parses user-entered lengths into canonical meters.
///
/// Accepted architectural forms: `3'-6 1/4"`, `3' 6"`, `3'-6"`, `3'`, `3.5'`, `42"`,
/// `6.25"`, `1/4"`, and `1 1/2"`. Fractions allow only denominators 2, 4, 8, and 16.
/// Accepted metric forms: `0.914 m`, `1.524m`, `91.4 cm`, and `914 mm`.
/// Bare numbers use the display unit: inches in US modes, meters or centimeters in metric modes.
/// A bare fraction is inch notation and is malformed in metric modes.
enum RoomUnitParser {
    static func parse(_ text: String, defaultUnit: RoomDisplayUnit) throws -> Double {
        var scanner = RoomUnitScanner(normalized(text))
        scanner.skipSpaces()
        let isNegative = scanner.consumeSign()
        scanner.skipSpaces()
        guard let lead = try scanner.readNumber() else {
            throw RoomUnitError.malformedInput
        }
        scanner.skipSpaces()

        let meters: RoomExactDecimal
        if let suffix = scanner.consumeMetricSuffix() {
            meters = lead.value.shifted(by: suffix.exponentShift)
        } else if scanner.consume("'") {
            meters = try feetAndInches(feet: lead, scanner: &scanner)
        } else {
            meters = try plainLength(lead: lead, defaultUnit: defaultUnit, scanner: &scanner)
        }

        guard scanner.isAtEnd else {
            throw RoomUnitError.malformedInput
        }
        let signed = isNegative ? meters.negated : meters
        return try RoomArchitecturalUnits.validatedMeters(try signed.toDouble())
    }

    private static func normalized(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\u{2032}", with: "'")
            .replacingOccurrences(of: "\u{2033}", with: "\"")
    }

    private static func feetAndInches(
        feet: RoomDecimalLiteral,
        scanner: inout RoomUnitScanner
    ) throws -> RoomExactDecimal {
        scanner.skipSpaces()
        let hasSeparator = scanner.consume("-")
        scanner.skipSpaces()

        var inches = try feet.value.multiplied(by: 12)
        if scanner.isAtEnd {
            guard !hasSeparator else {
                throw RoomUnitError.malformedInput
            }
        } else {
            guard feet.isWholeNumber else {
                throw RoomUnitError.malformedInput
            }
            let remainder = try scanner.readInchTerm(leading: nil).value
            scanner.skipSpaces()
            _ = scanner.consume("\"")
            inches = try inches + remainder
        }
        return try inchesAsMeters(inches)
    }

    private static func plainLength(
        lead: RoomDecimalLiteral,
        defaultUnit: RoomDisplayUnit,
        scanner: inout RoomUnitScanner
    ) throws -> RoomExactDecimal {
        let term = try scanner.readInchTerm(leading: lead)
        scanner.skipSpaces()
        let hasMark = scanner.consume("\"")

        if hasMark || term.usedFraction {
            guard hasMark || defaultUnit.isUSArchitectural else {
                throw RoomUnitError.malformedInput
            }
            return try inchesAsMeters(term.value)
        }
        if defaultUnit.isUSArchitectural {
            return try inchesAsMeters(term.value)
        }
        return lead.value.shifted(by: defaultUnit == .metricCentimeters ? -2 : 0)
    }

    /// Converts exact inches to meters using 0.0254 m/in = 254 × 10^-4.
    private static func inchesAsMeters(_ inches: RoomExactDecimal) throws -> RoomExactDecimal {
        try inches.multiplied(by: 254).shifted(by: -4)
    }
}

/// Exact decimal literal read from user input.
fileprivate struct RoomDecimalLiteral {
    let value: RoomExactDecimal
    let isWholeNumber: Bool

    init(integerDigits: String, fractionDigits: String) throws {
        var trimmedFraction = fractionDigits
        while trimmedFraction.last == "0" {
            trimmedFraction.removeLast()
        }

        let integerSignificant = integerDigits.drop(while: { $0 == "0" })
        let significant = (integerDigits + trimmedFraction).drop(while: { $0 == "0" })
        guard significant.count <= 18 else {
            // More than 18 significant digits cannot be accumulated exactly in Int.
            // A huge integer part is out of range; a long fraction is unsupported precision.
            throw integerSignificant.count > 18
                ? RoomUnitError.outOfRange
                : RoomUnitError.unsupportedPrecision
        }

        value = RoomExactDecimal(mantissa: Int(significant) ?? 0, exponent: -trimmedFraction.count)
        isWholeNumber = trimmedFraction.isEmpty
    }
}

fileprivate struct RoomInchTerm {
    let value: RoomExactDecimal
    let usedFraction: Bool
}

fileprivate enum RoomMetricSuffix {
    case meters
    case centimeters
    case millimeters

    var exponentShift: Int {
        switch self {
        case .meters:
            return 0
        case .centimeters:
            return -2
        case .millimeters:
            return -3
        }
    }
}

fileprivate struct RoomUnitScanner {
    private let characters: [Character]
    private var index = 0

    init(_ text: String) {
        characters = Array(text)
    }

    var isAtEnd: Bool {
        index >= characters.count
    }

    private var peek: Character? {
        isAtEnd ? nil : characters[index]
    }

    mutating func skipSpaces() {
        while let character = peek, character == " " || character == "\t" || character == "\u{00A0}" {
            index += 1
        }
    }

    mutating func consume(_ expected: Character) -> Bool {
        guard peek == expected else {
            return false
        }
        index += 1
        return true
    }

    mutating func consumeSign() -> Bool {
        if consume("-") {
            return true
        }
        _ = consume("+")
        return false
    }

    /// Consumes `m`, `cm`, or `mm` (case-insensitive). Other letters are left for the caller to reject.
    mutating func consumeMetricSuffix() -> RoomMetricSuffix? {
        let start = index
        var letters = ""
        while let character = peek, character.isASCII, character.isLetter {
            letters += character.lowercased()
            index += 1
        }
        switch letters {
        case "m":
            return .meters
        case "cm":
            return .centimeters
        case "mm":
            return .millimeters
        default:
            index = start
            return nil
        }
    }

    /// Reads an unsigned decimal literal, or returns nil when no digit or decimal point starts here.
    mutating func readNumber() throws -> RoomDecimalLiteral? {
        let integerDigits = readDigits()
        var fractionDigits = ""
        if consume(".") {
            fractionDigits = readDigits()
            guard !fractionDigits.isEmpty else {
                throw RoomUnitError.malformedInput
            }
        }
        guard !integerDigits.isEmpty || !fractionDigits.isEmpty else {
            return nil
        }
        return try RoomDecimalLiteral(integerDigits: integerDigits, fractionDigits: fractionDigits)
    }

    /// Reads inches written as `6`, `6.25`, `1/4`, or `6 1/4`. The inch mark is left unconsumed.
    mutating func readInchTerm(leading: RoomDecimalLiteral?) throws -> RoomInchTerm {
        let lead: RoomDecimalLiteral
        if let leading {
            lead = leading
        } else {
            guard let parsed = try readNumber() else {
                throw RoomUnitError.malformedInput
            }
            lead = parsed
        }

        skipSpaces()
        if peek == "/" {
            return RoomInchTerm(value: try finishFraction(numerator: lead), usedFraction: true)
        }
        if let next = peek, Self.isDigit(next) {
            guard lead.isWholeNumber, let numerator = try readNumber(), numerator.isWholeNumber else {
                throw RoomUnitError.malformedInput
            }
            let fraction = try finishFraction(numerator: numerator)
            return RoomInchTerm(value: try lead.value + fraction, usedFraction: true)
        }
        return RoomInchTerm(value: lead.value, usedFraction: false)
    }

    /// Consumes `/denominator` after a whole-number numerator and returns the exact inch fraction.
    mutating func finishFraction(numerator: RoomDecimalLiteral) throws -> RoomExactDecimal {
        guard numerator.isWholeNumber, consume("/") else {
            throw RoomUnitError.malformedInput
        }
        guard let denominator = try readNumber(), denominator.isWholeNumber else {
            throw RoomUnitError.malformedInput
        }
        let top = numerator.value.mantissa
        let bottom = denominator.value.mantissa
        guard [2, 4, 8, 16].contains(bottom), top < bottom else {
            throw RoomUnitError.malformedInput
        }
        // Denominators 2, 4, 8, and 16 divide 10,000, so every quarter/eighth/sixteenth is exact.
        return RoomExactDecimal(mantissa: top * (10_000 / bottom), exponent: -4)
    }

    private mutating func readDigits() -> String {
        var digits = ""
        while let character = peek, Self.isDigit(character) {
            digits.append(character)
            index += 1
        }
        return digits
    }

    private static func isDigit(_ character: Character) -> Bool {
        character.isASCII && ("0"..."9").contains(character)
    }
}
