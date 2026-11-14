import Foundation
import XCTest
@testable import RoomScanCore

final class RoomArchitecturalUnitsTests: XCTestCase {
    func testExactInchThresholdsPersistAsExactMeterValues() throws {
        XCTAssertEqual(try RoomArchitecturalUnits.meters(fromInches: 36), 0.9144)
        XCTAssertEqual(try RoomArchitecturalUnits.meters(fromInches: 42), 1.0668)
        XCTAssertEqual(try RoomArchitecturalUnits.meters(fromInches: 48), 1.2192)
        XCTAssertEqual(try RoomArchitecturalUnits.meters(fromInches: 60), 1.524)
    }

    func testApprovedConversionFactorIsExactlyPointZeroTwoFiveFourMetersPerInch() {
        XCTAssertEqual(RoomArchitecturalUnits.metersPerInch, 0.0254)
    }

    func testNaiveFloatingPointMultiplicationWouldDriftForFortyEightInches() {
        // Control: the rejected approach `48 * 0.0254` is 1.2191999999999998 in binary floating point.
        XCTAssertNotEqual(48 * RoomArchitecturalUnits.metersPerInch, 1.2192)
    }

    func testExactThresholdMetersEncodeAsExactDecimalLiteralsWithoutDrift() throws {
        struct Threshold: Codable, Equatable {
            let name: String
            let meters: Double
        }
        let thresholds = [
            Threshold(name: "36in", meters: try RoomArchitecturalUnits.meters(fromInches: 36)),
            Threshold(name: "42in", meters: try RoomArchitecturalUnits.meters(fromInches: 42)),
            Threshold(name: "48in", meters: try RoomArchitecturalUnits.meters(fromInches: 48)),
            Threshold(name: "60in", meters: try RoomArchitecturalUnits.meters(fromInches: 60))
        ]

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(thresholds)
        let json = String(decoding: data, as: UTF8.self)

        XCTAssertTrue(json.contains("\"meters\":0.9144"), json)
        XCTAssertTrue(json.contains("\"meters\":1.0668"), json)
        XCTAssertTrue(json.contains("\"meters\":1.2192"), json)
        XCTAssertTrue(json.contains("\"meters\":1.524"), json)
        XCTAssertEqual(try JSONDecoder().decode([Threshold].self, from: data), thresholds)
    }

    func testDisplayFormattingNeverChangesCanonicalBytes() throws {
        let canonical = try RoomArchitecturalUnits.meters(fromInches: 48)
        let bitsBefore = canonical.bitPattern

        for unit in RoomDisplayUnit.allCases {
            _ = try RoomUnitFormatter(unit: unit).label(forMeters: canonical)
        }

        XCTAssertEqual(canonical.bitPattern, bitsBefore)
    }

    func testValidatedMetersAcceptsFiniteBoundedValuesUnchanged() throws {
        XCTAssertEqual(try RoomArchitecturalUnits.validatedMeters(0), 0)
        XCTAssertEqual(try RoomArchitecturalUnits.validatedMeters(-0.9144), -0.9144)
        XCTAssertEqual(try RoomArchitecturalUnits.validatedMeters(1.2192), 1.2192)
        XCTAssertEqual(
            try RoomArchitecturalUnits.validatedMeters(RoomArchitecturalUnits.maximumAbsoluteMeters),
            RoomArchitecturalUnits.maximumAbsoluteMeters
        )
    }

    func testValidatedMetersRejectsNonFiniteValuesWithoutClamping() {
        assertUnitError(.nonFiniteValue) { try RoomArchitecturalUnits.validatedMeters(.nan) }
        assertUnitError(.nonFiniteValue) { try RoomArchitecturalUnits.validatedMeters(.infinity) }
        assertUnitError(.nonFiniteValue) { try RoomArchitecturalUnits.validatedMeters(-.infinity) }
    }

    func testValidatedMetersRejectsOverflowingValuesWithoutClamping() {
        assertUnitError(.outOfRange) { try RoomArchitecturalUnits.validatedMeters(1_000_000) }
        assertUnitError(.outOfRange) { try RoomArchitecturalUnits.validatedMeters(-1_000_000) }
        assertUnitError(.outOfRange) {
            try RoomArchitecturalUnits.validatedMeters(RoomArchitecturalUnits.maximumAbsoluteMeters.nextUp)
        }
    }

    func testMetersFromInchesRejectsNonFiniteInputs() {
        assertUnitError(.nonFiniteValue) { try RoomArchitecturalUnits.meters(fromInches: .nan) }
        assertUnitError(.nonFiniteValue) { try RoomArchitecturalUnits.meters(fromInches: .infinity) }
        assertUnitError(.nonFiniteValue) { try RoomArchitecturalUnits.meters(fromInches: -.infinity) }
    }

    func testMetersFromInchesRejectsOverflowAndOutOfRangeInputs() {
        assertUnitError(.outOfRange) { try RoomArchitecturalUnits.meters(fromInches: 1e308) }
        assertUnitError(.outOfRange) { try RoomArchitecturalUnits.meters(fromInches: -1e308) }
        // 4,000,000 inches is 101,600 m, which exceeds the bounded architectural range.
        assertUnitError(.outOfRange) { try RoomArchitecturalUnits.meters(fromInches: 4_000_000) }
        XCTAssertNoThrow(try RoomArchitecturalUnits.meters(fromInches: 3_937_007))
    }

    func testUnitErrorsAreDistinctValuesForCallerClassification() {
        XCTAssertNotEqual(RoomUnitError.nonFiniteValue, .outOfRange)
        XCTAssertNotEqual(RoomUnitError.malformedInput, .unsupportedPrecision)
    }

    private func assertUnitError(
        _ expected: RoomUnitError,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ body: () throws -> Double
    ) {
        XCTAssertThrowsError(try body(), file: file, line: line) { error in
            XCTAssertEqual(error as? RoomUnitError, expected, file: file, line: line)
        }
    }
}
