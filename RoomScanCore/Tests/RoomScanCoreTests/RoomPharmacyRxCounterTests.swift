import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-019: every straight or L-shaped `pharmacy.rx.counter` keeps a 42-inch transaction
/// level and a separate accessible section no higher than 34 inches and at least 36 inches wide.
/// Approach and knee-clearance geometry is explicit, and storage or privacy parameters cannot
/// invalidate it. All limits use exact inch-to-meter conversions.
final class RoomPharmacyRxCounterTests: XCTestCase {
    private typealias Support = RoomPharmacyFixtureTestSupport

    /// A counter built from exact inch inputs. The defaults describe a valid 8-foot straight counter
    /// with a 36-inch accessible section at the left end, a 24-inch depth, and a 13-inch storage run.
    private func counter(
        shape: RoomPharmacyRxCounterShape = .straight,
        runInches: Double = 96,
        returnInches: Double? = nil,
        depthInches: Double = 24,
        transactionInches: Double = 42,
        accessibleStartInches: Double = 0,
        accessibleWidthInches: Double = 36,
        accessibleHeightInches: Double = 34,
        approachInches: Double = 48,
        kneeDepthInches: Double = 11,
        kneeHeightInches: Double = 27,
        dividerInches: Double = 60,
        storageInches: Double = 13
    ) throws -> RoomPharmacyFixtureVariant {
        .rxCounter(
            RoomPharmacyRxCounterVariant(
                shape: shape,
                runLengthMeters: try Support.inches(runInches),
                returnLengthMeters: try returnInches.map(Support.inches),
                depthMeters: try Support.inches(depthInches),
                transactionLevelMeters: try Support.inches(transactionInches),
                accessibleSection: RoomPharmacyAccessibleSection(
                    startMeters: try Support.inches(accessibleStartInches),
                    widthMeters: try Support.inches(accessibleWidthInches),
                    heightMeters: try Support.inches(accessibleHeightInches),
                    approachDepthMeters: try Support.inches(approachInches),
                    kneeClearanceDepthMeters: try Support.inches(kneeDepthInches),
                    kneeClearanceHeightMeters: try Support.inches(kneeHeightInches)
                ),
                privacyDividerHeightMeters: try Support.inches(dividerInches),
                storageDepthMeters: try Support.inches(storageInches)
            )
        )
    }

    /// A valid L-shaped counter: a 96-inch main run with a 48-inch return leg and the accessible
    /// section clear of the return footprint.
    private func lShapedCounter() throws -> RoomPharmacyFixtureVariant {
        try counter(shape: .lShaped, returnInches: 48)
    }

    /// Asserts that the counter is rejected with the given reason, before any placed fixture exists.
    private func assertRejects(
        _ reason: RoomArchitecturalValidationReason,
        _ build: () throws -> RoomPharmacyFixtureVariant,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        do {
            _ = try Support.placed(.rxCounter, variant: try build())
            XCTFail("Expected the Rx counter to be rejected for \(reason)", file: file, line: line)
        } catch RoomArchitecturalSceneError.invalid(_, let actual) {
            XCTAssertEqual(actual, reason, file: file, line: line)
        } catch {
            XCTFail("Expected invalid(\(reason)), got \(error)", file: file, line: line)
        }
    }

    private func assertAccepts(
        _ build: () throws -> RoomPharmacyFixtureVariant,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        do {
            _ = try Support.placed(.rxCounter, variant: try build())
        } catch {
            XCTFail("Expected the Rx counter to be accepted, got \(error)", file: file, line: line)
        }
    }

    func testApprovedImperialConstantsUseExactConversions() throws {
        XCTAssertEqual(RoomArchitecturalUnits.metersPerInch, 0.0254)
        XCTAssertEqual(try Support.inches(42), 1.0668)
        XCTAssertEqual(try Support.inches(34), 0.8636)
        XCTAssertEqual(try Support.inches(36), 0.9144)
        XCTAssertEqual(try Support.inches(27), 0.6858)
        XCTAssertEqual(try Support.inches(48), 1.2192)
        XCTAssertEqual(try Support.inches(11), 0.2794)
    }

    func testCatalogDefaultStraightCounterHasTransactionLevelAndAccessibleSection() throws {
        let variant = try Support.defaultRxCounter()
        XCTAssertEqual(variant.shape, .straight)
        XCTAssertNil(variant.returnLengthMeters)
        XCTAssertEqual(variant.transactionLevelMeters, 1.0668)
        XCTAssertEqual(variant.accessibleSection.heightMeters, 0.8636)
        XCTAssertEqual(variant.accessibleSection.widthMeters, 0.9144)
        _ = try Support.defaultPlaced(.rxCounter)
    }

    func testValidLShapedCounterKeepsEveryRequiredSectionExactly() throws {
        guard case let .rxCounter(variant) = try lShapedCounter() else {
            return XCTFail("Expected an Rx counter variant")
        }
        XCTAssertEqual(variant.shape, .lShaped)
        XCTAssertEqual(variant.returnLengthMeters, 1.2192)
        XCTAssertEqual(variant.transactionLevelMeters, 1.0668)
        XCTAssertEqual(variant.accessibleSection.widthMeters, 0.9144)
        XCTAssertEqual(variant.accessibleSection.heightMeters, 0.8636)
        assertAccepts { try lShapedCounter() }
    }

    func testAccessibleSectionHeightAboveThirtyFourInchesIsRejectedAndTheLimitIsAccepted() throws {
        assertAccepts { try counter(accessibleHeightInches: 34) }
        assertRejects(.accessibleSectionInvalid) { try counter(accessibleHeightInches: 34.25) }
        assertRejects(.accessibleSectionInvalid) { try counter(accessibleHeightInches: 36) }
    }

    func testAccessibleSectionBelowTheKneeClearanceHeightIsRejected() throws {
        assertAccepts { try counter(accessibleHeightInches: 27) }
        assertRejects(.accessibleSectionInvalid) { try counter(accessibleHeightInches: 26.75) }
    }

    func testAccessibleSectionWidthBelowThirtySixInchesIsRejectedAndTheLimitIsAccepted() throws {
        assertAccepts { try counter(accessibleWidthInches: 36) }
        assertRejects(.accessibleSectionInvalid) { try counter(accessibleWidthInches: 35.75) }
        assertRejects(.accessibleSectionInvalid) { try counter(accessibleWidthInches: 30) }
    }

    func testTransactionLevelMustBeExactlyFortyTwoInches() throws {
        assertAccepts { try counter(transactionInches: 42) }
        assertRejects(.transactionLevelInvalid) { try counter(transactionInches: 41.75) }
        assertRejects(.transactionLevelInvalid) { try counter(transactionInches: 42.25) }
        assertRejects(.transactionLevelInvalid) { try counter(transactionInches: 36) }
    }

    func testApproachAndKneeClearanceHaveExactMinimums() throws {
        assertAccepts { try counter(approachInches: 48) }
        assertRejects(.accessibleSectionInvalid) { try counter(approachInches: 47.75) }
        assertAccepts { try counter(kneeDepthInches: 11) }
        assertRejects(.accessibleSectionInvalid) { try counter(kneeDepthInches: 10.75) }
        assertAccepts { try counter(kneeHeightInches: 27) }
        assertRejects(.accessibleSectionInvalid) { try counter(kneeHeightInches: 26.5) }
        // Knee clearance cannot be taller than the accessible section it sits under.
        assertRejects(.accessibleSectionInvalid) { try counter(accessibleHeightInches: 28, kneeHeightInches: 29) }
    }

    func testAccessibleSectionOutsideTheMainRunIsRejected() throws {
        assertAccepts { try counter(runInches: 96, accessibleStartInches: 60) }
        assertRejects(.accessibleSectionOutside) { try counter(runInches: 96, accessibleStartInches: 70) }
        assertRejects(.accessibleSectionOutside) { try counter(accessibleStartInches: -1) }
    }

    func testAccessibleSectionOverlappingTheLShapedReturnLegIsRejected() throws {
        // The return leg occupies the last `depth` inches of the run, so the section must end by 72 inches.
        assertAccepts { try counter(shape: .lShaped, returnInches: 48, accessibleStartInches: 36) }
        assertRejects(.accessibleSectionOverlap) {
            try counter(shape: .lShaped, returnInches: 48, accessibleStartInches: 60)
        }
    }

    func testAccessibleSectionCannotConsumeTheWholeStraightCounter() throws {
        // The shortest run is 48 inches. A 48-inch section leaves no straight transaction top beside it.
        assertRejects(.transactionLevelInvalid) { try counter(runInches: 48, accessibleWidthInches: 48) }
        assertAccepts { try counter(runInches: 48, accessibleWidthInches: 36) }
    }

    func testLShapedCounterRequiresReturnLegAndStraightCounterRejectsOne() throws {
        assertRejects(.unsupportedVariant) { try counter(shape: .lShaped, returnInches: nil) }
        assertRejects(.unsupportedVariant) { try counter(shape: .straight, returnInches: 48) }
        assertAccepts { try counter(shape: .lShaped, returnInches: 24) }
        assertRejects(.outOfRange) { try counter(shape: .lShaped, returnInches: 23.5) }
    }

    func testKneeAsHighAsTheSectionMustLeaveDepthBehindTheTop() throws {
        assertAccepts { try counter(accessibleHeightInches: 27, kneeHeightInches: 27) }
        // A 27-inch knee under a 27-inch section leaves no depth behind it for the top, so the edit is rejected.
        assertRejects(.accessibleSectionInvalid) {
            try counter(
                depthInches: 18,
                accessibleHeightInches: 27,
                kneeDepthInches: 18,
                kneeHeightInches: 27,
                storageInches: 0.00000001
            )
        }
        // A knee that runs the full depth under a taller section is accepted, and its cap joins the step.
        assertAccepts { try counter(depthInches: 18, kneeDepthInches: 18, storageInches: 0.00000001) }
        assertAccepts { try counter(depthInches: 18, kneeDepthInches: 18, kneeHeightInches: 33, storageInches: 0.00000001) }
    }

    func testUnderCounterStorageCannotEnterTheKneeClearance() throws {
        // 24-inch depth minus the 11-inch knee clearance leaves exactly 13 inches for storage.
        assertAccepts { try counter(depthInches: 24, storageInches: 13) }
        assertRejects(.kneeClearanceObstructed) { try counter(depthInches: 24, storageInches: 13.25) }
        assertRejects(.nonPositiveValue) { try counter(storageInches: 0) }
    }

    func testPrivacyDividerMustRiseAboveTheTransactionLevelAndStayWithinLimits() throws {
        assertRejects(.outOfRange) { try counter(dividerInches: 42) }
        assertRejects(.outOfRange) { try counter(dividerInches: 41.75) }
        assertAccepts { try counter(dividerInches: 42.25) }
        assertAccepts { try counter(dividerInches: 72) }
        assertRejects(.outOfRange) { try counter(dividerInches: 72.25) }
    }

    func testCounterDepthAndRunLengthStayWithinApprovedRanges() throws {
        assertRejects(.outOfRange) { try counter(runInches: 40) }
        assertRejects(.outOfRange) { try counter(runInches: 200) }
        assertRejects(.outOfRange) { try counter(depthInches: 17.5) }
        assertRejects(.outOfRange) { try counter(depthInches: 31) }
    }

    func testMissingOrNullAccessibleSectionFailsDecoding() throws {
        let placed = try Support.placed(.rxCounter, variant: try lShapedCounter())
        let data = try Support.encodeJSON(placed)
        let omitted = try Self.jsonEdit(data, path: ["variant", "value", "accessibleSection"], value: nil)
        XCTAssertThrowsError(try JSONDecoder().decode(RoomPlacedFixture.self, from: omitted))
        let nulled = try Self.jsonEdit(data, path: ["variant", "value", "accessibleSection"], value: NSNull())
        XCTAssertThrowsError(try JSONDecoder().decode(RoomPlacedFixture.self, from: nulled))
        let unknown = try Self.jsonEdit(data, path: ["variant", "value", "bypassSection"], value: true)
        XCTAssertThrowsError(try JSONDecoder().decode(RoomPlacedFixture.self, from: unknown))
    }

    func testParameterEditsCannotSilentlyRemoveTheAccessibleSection() throws {
        // Shrinking the run under a fixed accessible section is an edit that must fail, not clamp.
        assertAccepts { try counter(runInches: 48) }
        assertRejects(.accessibleSectionOutside) { try counter(runInches: 60, accessibleStartInches: 30) }
        // Moving the section off the counter or removing its height is equally invalid.
        assertRejects(.accessibleSectionOutside) { try counter(accessibleStartInches: 80) }
        assertRejects(.nonPositiveValue) { try counter(accessibleHeightInches: 0) }
    }

    func testEveryAcceptedRxCounterRoundTripsByteIdentically() throws {
        for variant in [try counter(), try lShapedCounter()] {
            let placed = try Support.placed(.rxCounter, variant: variant)
            let first = try Support.encodeJSON(placed)
            let decoded = try JSONDecoder().decode(RoomPlacedFixture.self, from: first)
            XCTAssertEqual(decoded, placed)
            XCTAssertEqual(try Support.encodeJSON(decoded), first)
        }
    }

    func testRxCounterVariantMustNotBeUsedForAnotherFamily() throws {
        Support.expectRejected(.gondolaDouble) { try counter() }
        Support.expectRejected(.rxCounter) { try Support.variant(.gondolaDouble) }
    }

    // MARK: - JSON edits

    /// Returns the document with the member at `path` removed (`value` nil) or replaced.
    private static func jsonEdit(_ data: Data, path: [String], value: Any?) throws -> Data {
        let root = try JSONSerialization.jsonObject(with: data)
        let edited = try replacing(root, path: path[...], value: value)
        return try JSONSerialization.data(withJSONObject: edited, options: [.sortedKeys])
    }

    private static func replacing(_ node: Any, path: ArraySlice<String>, value: Any?) throws -> Any {
        guard var object = node as? [String: Any], let key = path.first else {
            throw RoomPharmacyFixtureTestError.notRxCounter
        }
        if path.count == 1 {
            object[key] = value
        } else {
            guard let child = object[key] else {
                throw RoomPharmacyFixtureTestError.notRxCounter
            }
            object[key] = try replacing(child, path: path.dropFirst(), value: value)
        }
        return object
    }
}
