import Foundation
import XCTest
@testable import RoomScanCore

/// Consultation, will-call, cold storage, safe, swing, and signage assemblies (VAL-MESH-010, 013, 014).
final class RoomPharmacyFixtureClinicalAssemblyTests: XCTestCase {
    typealias Support = RoomPharmacyAssemblyTestSupport

    func testConsultationHasEnclosureDeskGlazingAndSeatsForEveryCount() throws {
        let half = try Support.parts(.rxConsultation)
        XCTAssertEqual(Support.meshes(half, .partitionPanels).count, 5, "back, two sides, and two front jambs around the entrance")
        XCTAssertEqual(Support.select(half, component: .frostedGlassScreen, slot: .glass).count, 2, "one pane beside each jamb")
        let frosted = try XCTUnwrap(Support.envelope(half, .frostedGlassScreen))
        XCTAssertEqual(frosted.lo.y, try Support.inch(36), accuracy: Support.tolerance, "glazing starts above the jambs")
        let desk = try XCTUnwrap(Support.envelope(Support.select(half, component: .consultationDesk, slot: .counterTop).map(\.mesh)))
        XCTAssertEqual(desk.hi.y, try Support.inch(30), accuracy: Support.tolerance)
        XCTAssertEqual(Support.meshes(half, .seatingPair).count, 6 * 2, "seat, back, and four legs per seat")

        let full = try Support.parts(
            .rxConsultation,
            variant: try Support.standard(.rxConsultation, height: 84, options: ["enclosure": .choice("full-height"), "seatCount": .count(1)])
        )
        XCTAssertEqual(Support.meshes(full, .partitionPanels).count, 6, "back, two sides, two jambs, and one door leaf")
        XCTAssertEqual(Support.select(full, component: .frostedGlassScreen, slot: .glass).count, 1, "one privacy pane above the door")
        XCTAssertEqual(try XCTUnwrap(Support.envelope(full, .frostedGlassScreen)).lo.y, try Support.inch(80), accuracy: Support.tolerance, "glazing starts at the door head")
        XCTAssertEqual(Support.meshes(full, .seatingPair).count, 6)
    }

    func testWillCallCubbiesFollowRowsAndWidthAndRailsFollowTheirCount() throws {
        let standard = try Support.parts(.rxWillCall)
        XCTAssertEqual(Support.select(standard, component: .numberedCubbies, slot: .trim).count, 4 * 8, "one numeral per bay of four rows of eight 12-inch columns")
        XCTAssertEqual(Support.select(standard, component: .numberedCubbies, slot: .interior).count, 4 + 1, "a floor under each row and a crown over the top")
        let wide = try Support.parts(
            .rxWillCall,
            variant: try Support.standard(.rxWillCall, width: 144, options: ["cubbyRows": .count(6), "hangingBagRailCount": .count(3)])
        )
        XCTAssertEqual(Support.select(wide, component: .numberedCubbies, slot: .trim).count, 6 * 12)
        XCTAssertEqual(Support.select(wide, component: .numberedCubbies, slot: .interior).count, 6 + 1)
        XCTAssertEqual(Support.meshes(wide, .hangingBagRails).count, 3)
        XCTAssertFalse(Support.meshes(standard, .pickupLedge).isEmpty)
    }

    func testRefrigeratorDoorIsSeparateGlassWithEmissiveInteriorAndTempHeader() throws {
        let parts = try Support.parts(.rxRefrigerator)
        let body = Support.select(parts, component: .glassDoorCabinet, slot: .body).map(\.mesh)
        XCTAssertEqual(body.count, 5, "five walls around an open front")
        let glass = Support.select(parts, component: .glassDoorCabinet, slot: .glass).map(\.mesh)
        XCTAssertEqual(glass.count, 1)
        XCTAssertNotEqual(Support.envelope(glass), Support.envelope(body), "the glass door is separate from the body")
        XCTAssertEqual(Support.select(parts, component: .glassDoorCabinet, slot: .interior).count, 4, "four shelves")
        XCTAssertFalse(Support.select(parts, component: .interiorLEDGlow, slot: .ledGlow).isEmpty, "emissive LED slot")
        XCTAssertFalse(Support.meshes(parts, .digitalTempHeader).isEmpty)
        XCTAssertEqual(try XCTUnwrap(Support.envelope(parts.map(\.mesh))).hi.y, try Support.inch(78), accuracy: Support.tolerance)
    }

    func testFreezerIsAnUnderCounterSolidDoorUnitWithItsDeclaredDoorCount() throws {
        let parts = try Support.parts(.rxFreezer)
        XCTAssertEqual(try XCTUnwrap(Support.envelope(parts.map(\.mesh))).hi.y, try Support.inch(34), accuracy: Support.tolerance)
        XCTAssertEqual(Support.select(parts, component: .solidDoorCabinet, slot: .door).count, 1)
        let two = try Support.parts(
            .rxFreezer,
            variant: try Support.standard(.rxFreezer, options: ["doorCount": .count(2)])
        )
        XCTAssertEqual(Support.select(two, component: .solidDoorCabinet, slot: .door).count, 2)
        XCTAssertFalse(Support.meshes(parts, .drawerSlides).isEmpty)
    }

    func testSafeSingleAndDoubleLeavesMeasureTheirWidthAndDeclareHardware() throws {
        let single = try Support.parts(.rxSafe, variant: try Support.standard(.rxSafe, width: 24))
        let leaves = Support.select(single, component: .safeDoors, slot: .door).map(\.mesh)
        XCTAssertEqual(leaves.count, 1)
        XCTAssertEqual(try XCTUnwrap(Support.envelope(leaves)).size.x, try Support.inch(24), accuracy: Support.tolerance)

        let double = try Support.parts(
            .rxSafe,
            variant: try Support.standard(.rxSafe, width: 30, options: ["doorCount": .count(2)])
        )
        let pair = Support.select(double, component: .safeDoors, slot: .door).map(\.mesh)
        XCTAssertEqual(pair.count, 2)
        for leaf in pair {
            XCTAssertEqual(try XCTUnwrap(Support.envelope([leaf])).size.x, try Support.inch(15), accuracy: Support.tolerance)
        }
        XCTAssertEqual(Support.meshes(double, .combinationDial).count, 1)
        XCTAssertGreaterThanOrEqual(Support.meshes(double, .lockBolts).count, 3)
        XCTAssertFalse(Support.select(double, component: .safeDoors, slot: .hardware).isEmpty, "hinges and lever")

        let underCounter = try Support.parts(
            .rxSafe,
            variant: try Support.standard(.rxSafe, height: 34, options: ["mounting": .choice("under-counter")])
        )
        XCTAssertEqual(try XCTUnwrap(Support.envelope(underCounter.map(\.mesh))).hi.y, try Support.inch(34), accuracy: Support.tolerance)
    }

    /// Door-bearing fixtures with declared swings are evaluated by the clearance planner, and the planner's
    /// sweep starts at the door's own hinge edge on the front face.
    func testDoorBearingFixturesFeedSwingClearanceWithTheirMeasuredLeaves() throws {
        struct Case {
            let id: RoomPharmacyFixtureID
            let options: [String: RoomPharmacyOptionValue]
            let width: Double
            /// The inset of each leaf from both cabinet sides, in inches.
            let inset: Double
            let side: RoomDoorSwingSide
            let component: Support.Component
            let slot: RoomPharmacyMaterialSlot
        }
        let cases = [
            Case(id: .waitingCooler, options: [:], width: 30, inset: 0, side: .leftHand, component: .glassDoors, slot: .glass),
            Case(id: .rxRefrigerator, options: [:], width: 30, inset: 1.5, side: .leftHand, component: .glassDoorCabinet, slot: .glass),
            Case(id: .rxFreezer, options: ["doorCount": .count(2)], width: 30, inset: 0, side: .doubleLeaf, component: .solidDoorCabinet, slot: .door),
            Case(id: .rxSafe, options: [:], width: 24, inset: 0, side: .leftHand, component: .safeDoors, slot: .door),
        ]
        for testCase in cases {
            let variant = try Support.standard(testCase.id, width: testCase.width, options: testCase.options)
            let swing = RoomDoorSwing(side: testCase.side, direction: .intoRoom, arcDegrees: 90)
            // A half-turn puts the front face on +Z, so the sweep opens into the bay.
            let fixture = try Support.fixture(
                testCase.id,
                variant: variant,
                name: "fixture.swing.\(testCase.id.rawValue)",
                x: 72,
                z: 30,
                rotation: Double.pi,
                swing: swing,
                material: "mat.wall.paint"
            )
            let scene = try RoomArchitecturalSceneFixtures.pharmacyBay(fixtures: [fixture])
            let result = RoomClearanceValidator.evaluateSwing(.fixture(fixture.id), in: scene)
            let measurement = try XCTUnwrap(result.measurement, testCase.id.rawValue)
            let doors = Support.select(try RoomPharmacyFixtureAssembly.parts(for: fixture), component: testCase.component, slot: testCase.slot).map(\.mesh)
            let door = try XCTUnwrap(Support.envelope(doors), testCase.id.rawValue)
            let depth = try XCTUnwrap(Support.depth(of: variant), testCase.id.rawValue)
            // Under a half-turn the front face lies at world z = center.z + depth / 2. The fixture center is at z = 30 inches.
            let frontZ = try Support.inch(30) + depth / 2
            XCTAssertEqual(door.hi.z, frontZ, accuracy: Support.tolerance, "\(testCase.id.rawValue) door sits on the front")
            // The leaves span the cabinet less each side inset, and a double door splits them in half.
            let leafInches = (testCase.width - 2 * testCase.inset) / (testCase.side == .doubleLeaf ? 2 : 1)
            let expectedRadius = try Support.inch(leafInches)
            XCTAssertEqual(measurement.measuredMeters, expectedRadius, accuracy: Support.tolerance, "\(testCase.id.rawValue) leaf radius")
        }
    }

    func testFixtureWithoutDeclaredSwingIsNotEvaluated() throws {
        let fixture = try Support.fixture(.waitingCooler, name: "fixture.noswing", x: 72, z: 30, material: "mat.wall.paint")
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay(fixtures: [fixture])
        let result = RoomClearanceValidator.evaluateSwing(.fixture(fixture.id), in: scene)
        XCTAssertNil(result.measurement)
        XCTAssertFalse(result.diagnostics.isEmpty)
    }

    // MARK: VAL-MESH-014 signage

    private let labels = [
        "PHARMACY", "PRESCRIPTION DROP-OFF", "PICK-UP", "CONSULTATION", "IMMUNIZATIONS", "RESTROOM", "EXIT",
    ]

    func testAllSevenSignageLabelsGenerateNonzeroDepthExtrudedLetters() throws {
        var digests = Set<String>()
        for label in labels {
            let variant = try Support.standard(.signageBulkhead, options: ["signText": .choice(label)])
            let parts = try Support.parts(.signageBulkhead, variant: variant)
            XCTAssertEqual(Support.inventoryFailures(.signageBulkhead, parts), [], label)
            let letters = Support.select(parts, component: .channelLetters, slot: .letter).map(\.mesh)
            XCTAssertFalse(letters.isEmpty, label)
            let envelope = try XCTUnwrap(Support.envelope(letters))
            XCTAssertGreaterThan(envelope.size.z, try Support.inch(0.25), "\(label) letters have depth")
            XCTAssertLessThanOrEqual(envelope.size.x, try Support.inch(72) + Support.tolerance, "\(label) letters fit the face")
            digests.insert(Support.digest(parts))
        }
        XCTAssertEqual(digests.count, labels.count, "each label has its own geometry")
    }

    func testSignagePlaqueLetterAndEmissiveSlotsAreDistinct() throws {
        let parts = try Support.parts(.signageBulkhead)
        XCTAssertEqual(Support.select(parts, component: .backlitFaceplate, slot: .faceplate).count, 1)
        XCTAssertGreaterThanOrEqual(Support.select(parts, component: .backlitFaceplate, slot: .lightPanel).count, 1)
        XCTAssertTrue(Support.select(parts, component: .channelLetters, slot: .letter).allSatisfy { $0.materialSlot == .letter })
        let halo = try Support.parts(
            .signageBulkhead,
            variant: try Support.standard(.signageBulkhead, options: ["illumination": .choice("halo-lit")])
        )
        XCTAssertEqual(Support.select(halo, component: .backlitFaceplate, slot: .lightPanel).count, 4, "halo light is a perimeter ring")
    }
}
