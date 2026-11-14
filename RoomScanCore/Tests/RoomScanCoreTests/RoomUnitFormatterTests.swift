import Foundation
import XCTest
@testable import RoomScanCore

final class RoomUnitFormatterTests: XCTestCase {
    private let fractional = RoomUnitFormatter(unit: .usArchitecturalFractionalInches)
    private let decimal = RoomUnitFormatter(unit: .usArchitecturalDecimalInches)
    private let meters = RoomUnitFormatter(unit: .metricMeters)
    private let centimeters = RoomUnitFormatter(unit: .metricCentimeters)

    // MARK: - Golden labels

    func testUSFractionalGoldenLabelsCoverZeroInchOnlyFractionalMixedAndNegativeValues() throws {
        let cases: [(meters: Double, label: String)] = [
            (0, "0'-0\""),
            (try RoomArchitecturalUnits.meters(fromInches: 1), "0'-1\""),
            (try RoomArchitecturalUnits.meters(fromInches: 0.25), "0'-0 1/4\""),
            (try RoomArchitecturalUnits.meters(fromInches: 1.5), "0'-1 1/2\""),
            (try RoomArchitecturalUnits.meters(fromInches: 4.75), "0'-4 3/4\""),
            (try RoomArchitecturalUnits.meters(fromInches: 36), "3'-0\""),
            (try RoomArchitecturalUnits.meters(fromInches: 42), "3'-6\""),
            (try RoomArchitecturalUnits.meters(fromInches: 42.25), "3'-6 1/4\""),
            (try RoomArchitecturalUnits.meters(fromInches: 48), "4'-0\""),
            (try RoomArchitecturalUnits.meters(fromInches: 60), "5'-0\""),
            (try RoomArchitecturalUnits.meters(fromInches: 12), "1'-0\""),
            (try RoomArchitecturalUnits.meters(fromInches: 11.9), "1'-0\""),
            (try RoomArchitecturalUnits.meters(fromInches: -36), "-3'-0\""),
            (try RoomArchitecturalUnits.meters(fromInches: -0.25), "-0'-0 1/4\""),
            (try RoomArchitecturalUnits.meters(fromInches: 4.125), "0'-4 1/4\""),
            (try RoomArchitecturalUnits.meters(fromInches: -4.125), "-0'-4 1/4\""),
            (try RoomArchitecturalUnits.meters(fromInches: 0.125), "0'-0 1/4\""),
            (1e-9, "0'-0\"")
        ]

        for scenario in cases {
            XCTAssertEqual(try fractional.label(forMeters: scenario.meters), scenario.label, "\(scenario.meters) m")
        }
    }

    func testUSDecimalGoldenLabelsUseTwoDecimalInches() throws {
        let cases: [(meters: Double, label: String)] = [
            (0, "0'-0.00\""),
            (try RoomArchitecturalUnits.meters(fromInches: 4.75), "0'-4.75\""),
            (try RoomArchitecturalUnits.meters(fromInches: 4.72), "0'-4.72\""),
            (try RoomArchitecturalUnits.meters(fromInches: 36), "3'-0.00\""),
            (try RoomArchitecturalUnits.meters(fromInches: 42), "3'-6.00\""),
            (try RoomArchitecturalUnits.meters(fromInches: 42.25), "3'-6.25\""),
            (try RoomArchitecturalUnits.meters(fromInches: 60), "5'-0.00\""),
            (try RoomArchitecturalUnits.meters(fromInches: 12), "1'-0.00\""),
            (try RoomArchitecturalUnits.meters(fromInches: -36), "-3'-0.00\"")
        ]

        for scenario in cases {
            XCTAssertEqual(try decimal.label(forMeters: scenario.meters), scenario.label, "\(scenario.meters) m")
        }
    }

    func testMetricMeterGoldenLabelsRoundOnlyForDisplay() throws {
        let cases: [(meters: Double, label: String)] = [
            (0, "0.000 m"),
            (0.9144, "0.914 m"),
            (1.0668, "1.067 m"),
            (1.524, "1.524 m"),
            (0.12065, "0.121 m"),
            (1.5, "1.500 m"),
            (-0.9144, "-0.914 m"),
            (0.0004, "0.000 m"),
            (0.9995, "1.000 m")
        ]

        for scenario in cases {
            XCTAssertEqual(try meters.label(forMeters: scenario.meters), scenario.label, "\(scenario.meters) m")
        }
    }

    func testMetricCentimeterGoldenLabelsUseOneDecimalCentimeter() throws {
        let cases: [(meters: Double, label: String)] = [
            (0, "0.0 cm"),
            (0.9144, "91.4 cm"),
            (1.0668, "106.7 cm"),
            (1.524, "152.4 cm"),
            (0.12065, "12.1 cm"),
            (1.5, "150.0 cm"),
            (-0.9144, "-91.4 cm")
        ]

        for scenario in cases {
            XCTAssertEqual(try centimeters.label(forMeters: scenario.meters), scenario.label, "\(scenario.meters) m")
        }
    }

    /// Exhaustive exact round trip: every quarter inch from -30 ft to +30 ft formats to a label
    /// that parses back to the bit-identical canonical value, and re-formats to the same label.
    func testQuarterInchSweepRoundTripsBitExactlyThroughFractionalLabels() throws {
        for quarters in -1440...1440 {
            let canonical = try RoomArchitecturalUnits.meters(fromInches: Double(quarters) / 4)
            let label = try fractional.label(forMeters: canonical)
            let parsed = try fractional.parse(label)
            XCTAssertEqual(parsed.bitPattern, canonical.bitPattern, label)
            XCTAssertEqual(try fractional.label(forMeters: parsed), label, label)
        }
    }

    /// Every millimeter from 0 to 3 m round trips exactly through meter and centimeter labels.
    func testMillimeterSweepRoundTripsBitExactlyThroughMetricLabels() throws {
        for millimeters in 0...3000 {
            let canonical = Double(millimeters) / 1000
            let meterLabel = try meters.label(forMeters: canonical)
            XCTAssertEqual(try meters.parse(meterLabel).bitPattern, canonical.bitPattern, meterLabel)

            let centimeterLabel = try centimeters.label(forMeters: canonical)
            XCTAssertEqual(try centimeters.parse(centimeterLabel).bitPattern, canonical.bitPattern, centimeterLabel)
        }
    }

    func testFormattingIsDeterministicAcrossRepeatedCalls() throws {
        let value = try RoomArchitecturalUnits.meters(fromInches: 42.25)
        for unit in RoomDisplayUnit.allCases {
            let formatter = RoomUnitFormatter(unit: unit)
            let first = try formatter.label(forMeters: value)
            for _ in 0..<5 {
                XCTAssertEqual(try formatter.label(forMeters: value), first, "\(unit)")
            }
        }
    }

    // MARK: - Parsing exact user input

    func testParsesFractionalAndMixedArchitecturalInputToExactMeters() throws {
        let cases: [(text: String, meters: Double)] = [
            ("3'-0\"", 0.9144),
            ("3' 6\"", 1.0668),
            ("3'-6\"", 1.0668),
            ("3'6\"", 1.0668),
            ("3' 6", 1.0668),
            ("3'-6 1/4\"", 1.07315),
            ("3' 6 1/4", 1.07315),
            ("3'-6.25\"", 1.07315),
            ("4'", 1.2192),
            ("5'-0\"", 1.524),
            ("3.5'", 1.0668),
            ("42\"", 1.0668),
            ("42", 1.0668),
            ("48\"", 1.2192),
            ("60\"", 1.524),
            ("1/4\"", 0.00635),
            ("1 1/2\"", 0.0381),
            ("4 3/4\"", 0.12065),
            ("-3'-0\"", -0.9144),
            ("+3'-0\"", 0.9144),
            ("0'-0\"", 0),
            ("  3'-0\"  ", 0.9144)
        ]

        for scenario in cases {
            XCTAssertEqual(try fractional.parse(scenario.text), scenario.meters, scenario.text)
        }
        // Inches above 11 are unambiguous when written after feet, so `3'-13"` means 49 inches.
        XCTAssertEqual(try fractional.parse("3'-13\""), try RoomArchitecturalUnits.meters(fromInches: 49))
    }

    func testDecimalInchModeParsesTheSameArchitecturalInput() throws {
        XCTAssertEqual(try decimal.parse("3'-6.00\""), 1.0668)
        XCTAssertEqual(try decimal.parse("3'-6.25\""), 1.07315)
        XCTAssertEqual(try decimal.parse("0'-4.75\""), 0.12065)
        XCTAssertEqual(try decimal.parse("42"), 1.0668)
    }

    func testParsesMetricMeterAndCentimeterInputToExactMeters() throws {
        XCTAssertEqual(try meters.parse("0.914 m"), 0.914)
        XCTAssertEqual(try meters.parse("1.524m"), 1.524)
        XCTAssertEqual(try meters.parse("1.5 M"), 1.5)
        XCTAssertEqual(try meters.parse("1.5"), 1.5)
        XCTAssertEqual(try meters.parse("91.4 cm"), 0.914)
        XCTAssertEqual(try meters.parse("914 mm"), 0.914)

        XCTAssertEqual(try centimeters.parse("91.4 cm"), 0.914)
        XCTAssertEqual(try centimeters.parse("152.4cm"), 1.524)
        XCTAssertEqual(try centimeters.parse("150"), 1.5)
    }

    func testExplicitUnitSuffixOverridesModeDefault() throws {
        XCTAssertEqual(try fractional.parse("91.4 cm"), 0.914)
        XCTAssertEqual(try meters.parse("42\""), 1.0668)
    }

    func testParsedValuesFormatBackToTheSameLabel() throws {
        let cases: [(RoomUnitFormatter, String)] = [
            (fractional, "3'-6 1/4\""),
            (fractional, "0'-4 3/4\""),
            (decimal, "3'-6.25\""),
            (meters, "0.914 m"),
            (centimeters, "91.4 cm")
        ]

        for (formatter, label) in cases {
            let parsed = try formatter.parse(label)
            XCTAssertEqual(try formatter.label(forMeters: parsed), label)
        }
    }

    // MARK: - Malformed and invalid input

    func testMalformedInputFailsWithoutProducingAValue() {
        let malformed = [
            "", "   ", "abc", "m", "+", "-", "'", "\"", "3'-", "3' - ",
            "3'\"", "3'--6\"", "1..2\"", "1.\"", ".\"", "3.5'-6\"",
            "6 1/3\"", "6 5/4\"", "1/0\"", "5/4\"", "6 1\"", "1e3\"",
            "nan", "inf", "Infinity", "--3\"", "12 in", "3' m", "1/4 m",
            "1 1/2 m", "1,5 m", "3'-6\" extra", "3 1/4 m"
        ]

        for text in malformed {
            assertUnitError(.malformedInput, text) { try fractional.parse(text) }
        }
        assertUnitError(.malformedInput, "1 1/2") { try meters.parse("1 1/2") }
        assertUnitError(.malformedInput, "nan") { try meters.parse("nan") }
    }

    func testOverflowingInputFailsWithoutClamping() {
        assertUnitError(.outOfRange, "1000000'") { try fractional.parse("1000000'") }
        assertUnitError(.outOfRange, "999999999999999999999'") { try fractional.parse("999999999999999999999'") }
        assertUnitError(.outOfRange, "100000.1 m") { try meters.parse("100000.1 m") }
        assertUnitError(.outOfRange, "9999999999999999999999 cm") { try centimeters.parse("9999999999999999999999 cm") }
    }

    func testExcessivePrecisionFailsInsteadOfRounding() {
        assertUnitError(.unsupportedPrecision, "0.0000000000000000000000001 m") {
            try meters.parse("0.0000000000000000000000001 m")
        }
        assertUnitError(.unsupportedPrecision, "0.1234567890123456789 m") {
            try meters.parse("0.1234567890123456789 m")
        }
    }

    func testNonFiniteMetersFailToFormatWithoutLabels() {
        for unit in RoomDisplayUnit.allCases {
            let formatter = RoomUnitFormatter(unit: unit)
            assertLabelError(.nonFiniteValue, formatter, .nan)
            assertLabelError(.nonFiniteValue, formatter, .infinity)
            assertLabelError(.nonFiniteValue, formatter, -.infinity)
            assertLabelError(.outOfRange, formatter, 1_000_000)
        }
    }

    func testFailedParsesNeverCommitOverAValidCanonicalValue() throws {
        var committed = try RoomArchitecturalUnits.meters(fromInches: 48)
        let original = committed

        for text in ["bad", "3'-", "1000000'", "nan"] {
            do {
                committed = try fractional.parse(text)
                XCTFail("\(text) unexpectedly parsed")
            } catch {
                XCTAssertTrue(error is RoomUnitError, text)
            }
        }

        XCTAssertEqual(committed.bitPattern, original.bitPattern)
    }

    // MARK: - Unit switching identity

    func testRepeatedUnitSwitchingLeavesCanonicalValuesAndIdentityUnchanged() throws {
        let canonical: [Double] = [
            try RoomArchitecturalUnits.meters(fromInches: 36),
            try RoomArchitecturalUnits.meters(fromInches: 42),
            try RoomArchitecturalUnits.meters(fromInches: 48),
            try RoomArchitecturalUnits.meters(fromInches: 60),
            try RoomArchitecturalUnits.meters(fromInches: 4.75)
        ]
        let originalBits = canonical.map(\.bitPattern)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let originalBytes = try encoder.encode(canonical)

        var firstCycleLabels: [RoomDisplayUnit: [String]] = [:]
        for cycle in 0..<3 {
            for unit in RoomDisplayUnit.allCases {
                let formatter = RoomUnitFormatter(unit: unit)
                let labels = try canonical.map { try formatter.label(forMeters: $0) }
                if cycle == 0 {
                    firstCycleLabels[unit] = labels
                } else {
                    XCTAssertEqual(labels, firstCycleLabels[unit], "\(unit) cycle \(cycle)")
                }
                XCTAssertEqual(canonical.map(\.bitPattern), originalBits, "\(unit) cycle \(cycle)")
                XCTAssertEqual(try encoder.encode(canonical), originalBytes, "\(unit) cycle \(cycle)")
            }
        }
    }

    func testDisplayUnitPreferenceRoundTripsAsAPlainValue() throws {
        for unit in RoomDisplayUnit.allCases {
            let data = try JSONEncoder().encode(unit)
            XCTAssertEqual(try JSONDecoder().decode(RoomDisplayUnit.self, from: data), unit)
        }
        XCTAssertEqual(RoomDisplayUnit.allCases.count, 4)
    }

    // MARK: - Helpers

    private func assertUnitError(
        _ expected: RoomUnitError,
        _ text: String,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ body: () throws -> Double
    ) {
        XCTAssertThrowsError(try body(), text, file: file, line: line) { error in
            XCTAssertEqual(error as? RoomUnitError, expected, text, file: file, line: line)
        }
    }

    private func assertLabelError(
        _ expected: RoomUnitError,
        _ formatter: RoomUnitFormatter,
        _ meters: Double,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertThrowsError(try formatter.label(forMeters: meters), file: file, line: line) { error in
            XCTAssertEqual(error as? RoomUnitError, expected, file: file, line: line)
        }
    }
}
