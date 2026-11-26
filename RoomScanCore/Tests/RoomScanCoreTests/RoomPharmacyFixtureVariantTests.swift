import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-018: every catalog family accepts its supported dimensions, options, and combinations
/// and rejects anything else before commit. Accepted values keep their exact canonical meters
/// through a round trip. Unsupported values fail; they are never clamped to a nearby variant.
final class RoomPharmacyFixtureVariantTests: XCTestCase {
    private typealias Support = RoomPharmacyFixtureTestSupport
    private typealias Catalog = RoomPharmacyFixtureCatalog

    private func choice(_ value: String) -> RoomPharmacyOptionValue {
        .choice(value)
    }

    private func flag(_ value: Bool) -> RoomPharmacyOptionValue {
        .flag(value)
    }

    private func count(_ value: Int) -> RoomPharmacyOptionValue {
        .count(value)
    }

    /// Asserts acceptance of a catalog family variant built by `build`.
    private func assertAccepts(
        _ id: RoomPharmacyFixtureID,
        _ build: () throws -> RoomPharmacyFixtureVariant,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        Support.expectAccepted(id, build, file: file, line: line)
    }

    /// Asserts rejection of a catalog family variant with a specific reason.
    private func assertRejects(
        _ id: RoomPharmacyFixtureID,
        _ reason: RoomArchitecturalValidationReason,
        _ build: () throws -> RoomPharmacyFixtureVariant,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        do {
            _ = try Support.placed(id, variant: try build())
            XCTFail("Expected \(id.rawValue) to reject the variant for \(reason)", file: file, line: line)
        } catch RoomArchitecturalSceneError.invalid(_, let actual) {
            XCTAssertEqual(actual, reason, id.rawValue, file: file, line: line)
        } catch {
            XCTFail("Expected invalid(\(reason)) for \(id.rawValue), got \(error)", file: file, line: line)
        }
    }

    // MARK: - Gondola, endcap, and wall shelving

    func testDoubleSidedGondolaBayWidthsAreOnlyThirtySixOrFortyEightInches() throws {
        for width in [36.0, 48.0] {
            assertAccepts(.gondolaDouble) { try Support.variant(.gondolaDouble, widthInches: width) }
        }
        for width in [24.0, 40.0, 42.0, 60.0, 72.0] {
            assertRejects(.gondolaDouble, .unsupportedVariant) {
                try Support.variant(.gondolaDouble, widthInches: width)
            }
        }
    }

    func testDoubleSidedGondolaBaseDepthIsInclusiveFromThirtySixToFortyEightInches() throws {
        for depth in [36.0, 42.0, 42.5, 48.0] {
            assertAccepts(.gondolaDouble) { try Support.variant(.gondolaDouble, depthInches: depth) }
        }
        for depth in [30.0, 35.75, 48.25, 60.0] {
            assertRejects(.gondolaDouble, .outOfRange) { try Support.variant(.gondolaDouble, depthInches: depth) }
        }
    }

    func testDoubleSidedGondolaHeightsAreOnlyFiftyFourSixtyOrSeventyTwoInches() throws {
        for height in [54.0, 60.0, 72.0] {
            assertAccepts(.gondolaDouble) { try Support.variant(.gondolaDouble, heightInches: height) }
        }
        for height in [48.0, 56.0, 66.0, 84.0] {
            assertRejects(.gondolaDouble, .unsupportedVariant) {
                try Support.variant(.gondolaDouble, heightInches: height)
            }
        }
    }

    func testDoubleSidedGondolaOptionsAcceptOnlyDeclaredBackersShelvesAndFlags() throws {
        assertAccepts(.gondolaDouble) { try Support.variant(.gondolaDouble, options: ["backer": choice("slatwall")]) }
        assertAccepts(.gondolaDouble) { try Support.variant(.gondolaDouble, options: ["shelfStyle": choice("flat")]) }
        assertAccepts(.gondolaDouble) { try Support.variant(.gondolaDouble, options: ["shelfCount": count(1)]) }
        assertAccepts(.gondolaDouble) { try Support.variant(.gondolaDouble, options: ["productProxies": flag(false)]) }
        assertRejects(.gondolaDouble, .optionValueInvalid) {
            try Support.variant(.gondolaDouble, options: ["backer": choice("mesh")])
        }
        assertRejects(.gondolaDouble, .optionValueInvalid) {
            try Support.variant(.gondolaDouble, options: ["shelfCount": count(0)])
        }
        assertRejects(.gondolaDouble, .optionValueInvalid) {
            try Support.variant(.gondolaDouble, options: ["shelfCount": count(5)])
        }
        assertRejects(.gondolaDouble, .optionValueInvalid) {
            try Support.variant(.gondolaDouble, options: ["priceRail": count(1)])
        }
        assertRejects(.gondolaDouble, .missingOption) {
            try Support.variant(.gondolaDouble, removing: ["priceRail"])
        }
        assertRejects(.gondolaDouble, .unsupportedOption) {
            try Support.variant(.gondolaDouble, options: ["bonusShelf": flag(true)])
        }
    }

    func testEndcapIsThirtySixOrFortyEightInchesAndSnapsToTheGondolaRunHeights() throws {
        for width in [36.0, 48.0] {
            assertAccepts(.gondolaEndcap) { try Support.variant(.gondolaEndcap, widthInches: width) }
        }
        assertRejects(.gondolaEndcap, .unsupportedVariant) { try Support.variant(.gondolaEndcap, widthInches: 40) }
        assertRejects(.gondolaEndcap, .unsupportedVariant) { try Support.variant(.gondolaEndcap, widthInches: 72) }
        for height in [54.0, 60.0, 72.0] {
            assertAccepts(.gondolaEndcap) { try Support.variant(.gondolaEndcap, heightInches: height) }
        }
        assertRejects(.gondolaEndcap, .unsupportedVariant) { try Support.variant(.gondolaEndcap, heightInches: 84) }
        assertAccepts(.gondolaEndcap) { try Support.variant(.gondolaEndcap, options: ["shelfCount": count(3)]) }
        assertRejects(.gondolaEndcap, .optionValueInvalid) {
            try Support.variant(.gondolaEndcap, options: ["shelfCount": count(4)])
        }
    }

    func testWallShelvingTallBaysAreSeventyTwoToEightyFourInchesAndModularWidths() throws {
        for height in [72.0, 78.0, 84.0] {
            assertAccepts(.shelvingWall) { try Support.variant(.shelvingWall, heightInches: height) }
        }
        for height in [70.0, 86.0] {
            assertRejects(.shelvingWall, .outOfRange) { try Support.variant(.shelvingWall, heightInches: height) }
        }
        for width in [36.0, 48.0] {
            assertAccepts(.shelvingWall) { try Support.variant(.shelvingWall, widthInches: width) }
        }
        assertRejects(.shelvingWall, .unsupportedVariant) { try Support.variant(.shelvingWall, widthInches: 40) }
        assertRejects(.shelvingWall, .outOfRange) { try Support.variant(.shelvingWall, depthInches: 25) }
        assertRejects(.shelvingWall, .optionValueInvalid) { try Support.variant(.shelvingWall, options: ["shelfCount": count(3)]) }
        assertRejects(.shelvingWall, .optionValueInvalid) { try Support.variant(.shelvingWall, options: ["shelfCount": count(9)]) }
    }

    // MARK: - Retail, waiting, and kiosk

    func testPointOfSaleWidthRangeAndTerminalOptionsAreExact() throws {
        assertAccepts(.counterPOS) { try Support.variant(.counterPOS, widthInches: 36) }
        assertAccepts(.counterPOS) { try Support.variant(.counterPOS, widthInches: 96) }
        assertRejects(.counterPOS, .outOfRange) { try Support.variant(.counterPOS, widthInches: 35.75) }
        assertRejects(.counterPOS, .outOfRange) { try Support.variant(.counterPOS, widthInches: 96.25) }
        assertAccepts(.counterPOS) { try Support.variant(.counterPOS, heightInches: 42) }
        assertRejects(.counterPOS, .unsupportedVariant) { try Support.variant(.counterPOS, heightInches: 40) }
        assertAccepts(.counterPOS) { try Support.variant(.counterPOS, options: ["terminalSide": choice("left")]) }
        assertRejects(.counterPOS, .optionValueInvalid) { try Support.variant(.counterPOS, options: ["terminalSide": choice("center")]) }
        assertRejects(.counterPOS, .optionValueInvalid) { try Support.variant(.counterPOS, options: ["bagWellCount": count(3)]) }
    }

    func testWaitingSeatingCountIsTwoToFourAndNeedsTwentyFourInchesPerSeat() throws {
        assertAccepts(.waitingSeating) { try Support.variant(.waitingSeating, options: ["seatCount": count(2)]) }
        assertAccepts(.waitingSeating) {
            try Support.variant(.waitingSeating, widthInches: 96, options: ["seatCount": count(4)])
        }
        assertRejects(.waitingSeating, .unsupportedCombination) {
            try Support.variant(.waitingSeating, widthInches: 48, options: ["seatCount": count(4)])
        }
        assertRejects(.waitingSeating, .optionValueInvalid) { try Support.variant(.waitingSeating, options: ["seatCount": count(1)]) }
        assertRejects(.waitingSeating, .optionValueInvalid) { try Support.variant(.waitingSeating, options: ["seatCount": count(5)]) }
    }

    func testBloodPressureKioskMountingAndCuffCountAreDeclared() throws {
        assertAccepts(.kioskBP) { try Support.variant(.kioskBP, options: ["mounting": choice("wall-mount")]) }
        assertRejects(.kioskBP, .optionValueInvalid) { try Support.variant(.kioskBP, options: ["mounting": choice("countertop")]) }
        assertRejects(.kioskBP, .optionValueInvalid) { try Support.variant(.kioskBP, options: ["bpCuffCount": count(3)]) }
        assertRejects(.kioskBP, .outOfRange) { try Support.variant(.kioskBP, heightInches: 78) }
    }

    func testWaitingCoolerTwoDoorsNeedThirtyInchesAndContentsAreDeclared() throws {
        assertAccepts(.waitingCooler) { try Support.variant(.waitingCooler, widthInches: 24, options: ["doorCount": count(1)]) }
        assertAccepts(.waitingCooler) { try Support.variant(.waitingCooler, widthInches: 30, options: ["doorCount": count(2)]) }
        assertRejects(.waitingCooler, .unsupportedCombination) {
            try Support.variant(.waitingCooler, widthInches: 24, options: ["doorCount": count(2)])
        }
        assertAccepts(.waitingCooler) { try Support.variant(.waitingCooler, options: ["contents": choice("vaccine")]) }
        assertRejects(.waitingCooler, .optionValueInvalid) { try Support.variant(.waitingCooler, options: ["contents": choice("soda")]) }
        assertRejects(.waitingCooler, .optionValueInvalid) { try Support.variant(.waitingCooler, options: ["shelfCount": count(5)]) }
        assertRejects(.waitingCooler, .outOfRange) { try Support.variant(.waitingCooler, widthInches: 40) }
    }

    // MARK: - Consultation and will-call

    func testConsultationFullHeightEnclosureNeedsEightyFourInches() throws {
        assertAccepts(.rxConsultation) { try Support.variant(.rxConsultation, heightInches: 72) }
        assertRejects(.rxConsultation, .unsupportedCombination) {
            try Support.variant(.rxConsultation, heightInches: 72, options: ["enclosure": choice("full-height")])
        }
        assertAccepts(.rxConsultation) {
            try Support.variant(.rxConsultation, heightInches: 84, options: ["enclosure": choice("full-height")])
        }
        assertRejects(.rxConsultation, .optionValueInvalid) { try Support.variant(.rxConsultation, options: ["seatCount": count(0)]) }
        assertAccepts(.rxConsultation) { try Support.variant(.rxConsultation, options: ["seatCount": count(2)]) }
    }

    func testConsultationSeatingPairsNeedTheirLengthOfInteriorDepth() throws {
        // Each 24-inch seating pair lies end to end along the depth, with 2-inch gaps between pairs, a 1-inch
        // clearance at each end, and both 1.5-inch partitions. One pair fits the minimum 48-inch depth. Two pairs
        // need 55 inches, so 54 is rejected and 55 is accepted.
        assertAccepts(.rxConsultation) { try Support.variant(.rxConsultation, depthInches: 48, options: ["seatCount": count(1)]) }
        assertAccepts(.rxConsultation) { try Support.variant(.rxConsultation, depthInches: 55, options: ["seatCount": count(2)]) }
        assertRejects(.rxConsultation, .unsupportedCombination) {
            try Support.variant(.rxConsultation, depthInches: 54, options: ["seatCount": count(2)])
        }
        assertRejects(.rxConsultation, .unsupportedCombination) {
            try Support.variant(.rxConsultation, depthInches: 48, options: ["seatCount": count(2)])
        }
    }

    func testWillCallCubbyRowsAndHangingRailCountsAreBounded() throws {
        assertAccepts(.rxWillCall) { try Support.variant(.rxWillCall, options: ["cubbyRows": count(6)]) }
        assertRejects(.rxWillCall, .optionValueInvalid) { try Support.variant(.rxWillCall, options: ["cubbyRows": count(7)]) }
        assertRejects(.rxWillCall, .optionValueInvalid) {
            try Support.variant(.rxWillCall, options: ["hangingBagRailCount": count(0)])
        }
        assertRejects(.rxWillCall, .outOfRange) { try Support.variant(.rxWillCall, widthInches: 40) }
    }

    // MARK: - Pharmacy core and back-of-house

    func testPharmacistWorkstationIsExactlyThirtySixInchesHigh() throws {
        assertAccepts(.rxWorkstation) { try Support.variant(.rxWorkstation, heightInches: 36) }
        assertRejects(.rxWorkstation, .unsupportedVariant) { try Support.variant(.rxWorkstation, heightInches: 35.75) }
        assertRejects(.rxWorkstation, .unsupportedVariant) { try Support.variant(.rxWorkstation, heightInches: 36.25) }
        assertAccepts(.rxWorkstation) { try Support.variant(.rxWorkstation, options: ["countingTrayCount": count(2)]) }
        assertRejects(.rxWorkstation, .optionValueInvalid) { try Support.variant(.rxWorkstation, options: ["countingTrayCount": count(3)]) }
    }

    func testDrugBayDepthIsExactlyInclusiveFromSixteenToEighteenInchesAndEightyFourInchesHigh() throws {
        for depth in [16.0, 17.5, 18.0] {
            assertAccepts(.rxDrugBay) { try Support.variant(.rxDrugBay, depthInches: depth) }
        }
        for depth in [15.75, 18.25] {
            assertRejects(.rxDrugBay, .outOfRange) { try Support.variant(.rxDrugBay, depthInches: depth) }
        }
        assertAccepts(.rxDrugBay) { try Support.variant(.rxDrugBay, heightInches: 84) }
        assertRejects(.rxDrugBay, .unsupportedVariant) { try Support.variant(.rxDrugBay, heightInches: 72) }
        assertRejects(.rxDrugBay, .unsupportedVariant) { try Support.variant(.rxDrugBay, heightInches: 90) }
        assertAccepts(.rxDrugBay) { try Support.variant(.rxDrugBay, widthInches: 48, options: ["stepCount": count(4)]) }
        assertRejects(.rxDrugBay, .optionValueInvalid) { try Support.variant(.rxDrugBay, options: ["stepCount": count(5)]) }
        assertRejects(.rxDrugBay, .optionValueInvalid) { try Support.variant(.rxDrugBay, options: ["dividerSpacing": choice("wide")]) }
    }

    func testCompoundingStationAndSinkBenchOptionsAreDeclared() throws {
        assertAccepts(.rxCompounding) { try Support.variant(.rxCompounding, options: ["hoodSashCount": count(2)]) }
        assertRejects(.rxCompounding, .optionValueInvalid) { try Support.variant(.rxCompounding, options: ["hoodSashCount": count(3)]) }
        assertRejects(.rxCompounding, .unsupportedVariant) { try Support.variant(.rxCompounding, heightInches: 42) }
        assertAccepts(.rxSink) { try Support.variant(.rxSink, options: ["drainboardSide": choice("left")]) }
        assertRejects(.rxSink, .optionValueInvalid) { try Support.variant(.rxSink, options: ["bowlCount": count(1)]) }
        assertRejects(.rxSink, .optionValueInvalid) { try Support.variant(.rxSink, options: ["bowlCount": count(3)]) }
    }

    func testMedicalColdStorageHeightsAndDoorCountsAreDeclared() throws {
        assertAccepts(.rxRefrigerator) { try Support.variant(.rxRefrigerator, heightInches: 78) }
        assertRejects(.rxRefrigerator, .outOfRange) { try Support.variant(.rxRefrigerator, heightInches: 66) }
        assertRejects(.rxRefrigerator, .outOfRange) { try Support.variant(.rxRefrigerator, heightInches: 90) }
        assertRejects(.rxRefrigerator, .optionValueInvalid) { try Support.variant(.rxRefrigerator, options: ["doorCount": count(3)]) }
        assertRejects(.rxRefrigerator, .optionValueInvalid) { try Support.variant(.rxRefrigerator, options: ["shelfCount": count(2)]) }

        assertAccepts(.rxFreezer) { try Support.variant(.rxFreezer, heightInches: 34) }
        assertRejects(.rxFreezer, .outOfRange) { try Support.variant(.rxFreezer, heightInches: 35) }
        assertAccepts(.rxFreezer) { try Support.variant(.rxFreezer, options: ["doorCount": count(2)]) }
        assertRejects(.rxFreezer, .optionValueInvalid) { try Support.variant(.rxFreezer, options: ["shelfCount": count(5)]) }
    }

    func testNarcoticsSafeDoorsAndMountingCombinationsAreChecked() throws {
        assertAccepts(.rxSafe) { try Support.variant(.rxSafe) }
        assertRejects(.rxSafe, .unsupportedCombination) {
            try Support.variant(.rxSafe, widthInches: 24, options: ["doorCount": count(2)])
        }
        assertAccepts(.rxSafe) {
            try Support.variant(.rxSafe, widthInches: 30, options: ["doorCount": count(2)])
        }
        assertAccepts(.rxSafe) {
            try Support.variant(.rxSafe, heightInches: 34, options: ["mounting": choice("under-counter")])
        }
        assertRejects(.rxSafe, .unsupportedCombination) {
            try Support.variant(.rxSafe, heightInches: 36, options: ["mounting": choice("under-counter")])
        }
        assertRejects(.rxSafe, .unsupportedCombination) {
            try Support.variant(.rxSafe, heightInches: 36, options: ["mounting": choice("floor")])
        }
        assertAccepts(.rxSafe) { try Support.variant(.rxSafe, heightInches: 48, options: ["mounting": choice("floor")]) }
        assertRejects(.rxSafe, .optionValueInvalid) { try Support.variant(.rxSafe, options: ["doorCount": count(3)]) }
    }

    func testBulkheadSignageAcceptsOnlyApprovedTextAndIllumination() throws {
        for text in ["PHARMACY", "PRESCRIPTION DROP-OFF", "EXIT"] {
            assertAccepts(.signageBulkhead) { try Support.variant(.signageBulkhead, options: ["signText": choice(text)]) }
        }
        assertRejects(.signageBulkhead, .optionValueInvalid) { try Support.variant(.signageBulkhead, options: ["signText": choice("OPEN")]) }
        assertAccepts(.signageBulkhead) { try Support.variant(.signageBulkhead, options: ["illumination": choice("halo-lit")]) }
        assertRejects(.signageBulkhead, .optionValueInvalid) { try Support.variant(.signageBulkhead, options: ["illumination": choice("neon")]) }
        assertRejects(.signageBulkhead, .outOfRange) { try Support.variant(.signageBulkhead, depthInches: 13) }
    }

    // MARK: - Exact round trips and fail-closed placement

    func testValidVariantRoundTripKeepsExactCanonicalDimensionsAndOptions() throws {
        let variant = try Support.variant(
            .gondolaDouble,
            widthInches: 36,
            depthInches: 42.5,
            heightInches: 72,
            options: ["backer": choice("slatwall"), "shelfCount": count(3), "priceRail": flag(false)]
        )
        let placed = try Support.placed(.gondolaDouble, variant: variant)
        let encoded = try Support.encodeJSON(placed)
        let decoded = try JSONDecoder().decode(RoomPlacedFixture.self, from: encoded)

        XCTAssertEqual(decoded, placed)
        guard case let .standard(standard) = decoded.variant else {
            return XCTFail("Expected a standard gondola variant")
        }
        XCTAssertEqual(standard.widthMeters, 0.9144)
        XCTAssertEqual(standard.depthMeters, 1.0795)
        XCTAssertEqual(standard.heightMeters, 1.8288)
        XCTAssertEqual(standard.options["backer"], RoomPharmacyOptionValue.choice("slatwall"))
        XCTAssertEqual(standard.options["shelfCount"], RoomPharmacyOptionValue.count(3))
        XCTAssertEqual(standard.options["priceRail"], RoomPharmacyOptionValue.flag(false))
        XCTAssertEqual(decoded.materialAssignments, placed.materialAssignments)
        XCTAssertEqual(try Support.encodeJSON(decoded), encoded)
    }

    func testVariantKindMustMatchTheFixtureFamily() throws {
        assertRejects(.gondolaDouble, .unsupportedVariant) { Catalog.defaultVariant(for: .rxCounter) }
        assertRejects(.rxCounter, .unsupportedVariant) { Catalog.defaultVariant(for: .gondolaDouble) }
    }

    func testPlacementRejectsNonFiniteNegativeAndOutOfRangeValues() throws {
        let variant = Catalog.defaultVariant(for: .gondolaDouble)
        let assignments = try Support.assignments(for: .gondolaDouble)
        assertPlacementRejects(.nonFiniteValue, center: RoomArchitecturalPlanPoint(x: .nan, z: 0), elevation: 0, rotation: 0)
        assertPlacementRejects(.nonFiniteValue, center: RoomArchitecturalPlanPoint(x: 0, z: 0), elevation: .infinity, rotation: 0)
        assertPlacementRejects(.negativeValue, center: RoomArchitecturalPlanPoint(x: 0, z: 0), elevation: -0.1, rotation: 0)
        assertPlacementRejects(.nonFiniteValue, center: RoomArchitecturalPlanPoint(x: 0, z: 0), elevation: 0, rotation: .nan)
        assertPlacementRejects(.outOfRange, center: RoomArchitecturalPlanPoint(x: 1_000_000, z: 0), elevation: 0, rotation: 0)
        // The same inputs with valid placement values are accepted, so the rejections are not spurious.
        XCTAssertNoThrow(
            try RoomPlacedFixture(
                id: Support.identifier("fixture.test"),
                fixtureID: .gondolaDouble,
                placement: RoomPlacedFixturePlacement(
                    center: RoomArchitecturalPlanPoint(x: 0, z: 0),
                    elevationMeters: 0,
                    rotationRadians: 0
                ),
                variant: variant,
                materialAssignments: assignments
            )
        )
    }

    func testMaterialAssignmentsMustBeExactlyTheCatalogSlots() throws {
        let variant = Catalog.defaultVariant(for: .gondolaDouble)
        let assignments = try Support.assignments(for: .gondolaDouble)
        let slots = Catalog.entry(for: .gondolaDouble).materialSlots
        let foreignSlot = try XCTUnwrap(RoomPharmacyMaterialSlot.allCases.first { !slots.contains($0) })

        assertAssignmentsRejected(.materialSlotMismatch, variant: variant, assignments: Array(assignments.dropLast()))
        assertAssignmentsRejected(.materialSlotMismatch, variant: variant, assignments: assignments + [assignments[0]])
        assertAssignmentsRejected(
            .materialSlotMismatch,
            variant: variant,
            assignments: assignments + [RoomPharmacyMaterialAssignment(slot: foreignSlot, materialID: try Support.identifier(Support.finishMaterial))]
        )
    }

    func testDecodingRejectsUnsortedMaterialAssignmentsAndUnknownFamilies() throws {
        let placed = try Support.defaultPlaced(.gondolaDouble)
        let data = try Support.encodeJSON(placed)
        var root = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var assignments = try XCTUnwrap(root["materialAssignments"] as? [[String: Any]])
        assignments.reverse()
        root["materialAssignments"] = assignments
        let reversed = try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
        XCTAssertThrowsError(try JSONDecoder().decode(RoomPlacedFixture.self, from: reversed))

        root["materialAssignments"] = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])["materialAssignments"]
        root["fixtureID"] = "pharmacy.rx.generic"
        let unknown = try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
        XCTAssertThrowsError(try JSONDecoder().decode(RoomPlacedFixture.self, from: unknown))
    }

    // MARK: - Helpers

    private func assertPlacementRejects(
        _ reason: RoomArchitecturalValidationReason,
        center: RoomArchitecturalPlanPoint,
        elevation: Double,
        rotation: Double,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        do {
            _ = try RoomPlacedFixture(
                id: Support.identifier("fixture.test"),
                fixtureID: .gondolaDouble,
                placement: RoomPlacedFixturePlacement(
                    center: center,
                    elevationMeters: elevation,
                    rotationRadians: rotation
                ),
                variant: Catalog.defaultVariant(for: .gondolaDouble),
                materialAssignments: try Support.assignments(for: .gondolaDouble)
            )
            XCTFail("Expected placement to be rejected for \(reason)", file: file, line: line)
        } catch RoomArchitecturalSceneError.invalid(_, let actual) {
            XCTAssertEqual(actual, reason, file: file, line: line)
        } catch {
            XCTFail("Expected invalid(\(reason)), got \(error)", file: file, line: line)
        }
    }

    private func assertAssignmentsRejected(
        _ reason: RoomArchitecturalValidationReason,
        variant: RoomPharmacyFixtureVariant,
        assignments: [RoomPharmacyMaterialAssignment],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        do {
            _ = try RoomPlacedFixture(
                id: Support.identifier("fixture.test"),
                fixtureID: .gondolaDouble,
                placement: Support.placement(),
                variant: variant,
                materialAssignments: assignments
            )
            XCTFail("Expected material assignments to be rejected for \(reason)", file: file, line: line)
        } catch RoomArchitecturalSceneError.invalid(_, let actual) {
            XCTAssertEqual(actual, reason, file: file, line: line)
        } catch {
            XCTFail("Expected invalid(\(reason)), got \(error)", file: file, line: line)
        }
    }
}
