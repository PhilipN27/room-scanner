import Foundation
import XCTest
@testable import RoomScanCore

/// Literal canonical scenes written before the clinical emissive slots existed.
enum RoomPharmacyClinicalCompatibilityTestSupport {
    typealias Slot = RoomPharmacyMaterialSlot

    static func addedSlot(for id: RoomPharmacyFixtureID) -> Slot {
        switch id {
        case .rxRefrigerator: return .ledGlow
        case .rxCompounding: return .taskLight
        default: preconditionFailure("Not a pre-emissive-slot clinical family")
        }
    }

    static func predecessorSlot(for id: RoomPharmacyFixtureID) -> Slot {
        switch id {
        case .rxRefrigerator: return .interior
        case .rxCompounding: return .hood
        default: preconditionFailure("Not a pre-emissive-slot clinical family")
        }
    }

    static func emissiveComponent(for id: RoomPharmacyFixtureID) -> RoomPharmacySignatureComponent {
        switch id {
        case .rxRefrigerator: return .interiorLEDGlow
        case .rxCompounding: return .taskLightStrip
        default: preconditionFailure("Not a pre-emissive-slot clinical family")
        }
    }

    static func historicalSlots(for id: RoomPharmacyFixtureID) -> [Slot] {
        let added = addedSlot(for: id)
        return RoomPharmacyFixtureCatalog.entry(for: id).materialSlots
            .filter { $0 != added }
            .sorted { $0.rawValue < $1.rawValue }
    }

    static func currentFixture(for id: RoomPharmacyFixtureID) throws -> RoomPlacedFixture {
        let fixture = try RoomArchitecturalSceneFixtures.bayPlaced(
            id,
            name: "fixture.clinical.historical",
            x: 40,
            z: 30
        )
        let materials: [Slot: String]
        switch id {
        case .rxRefrigerator:
            materials = [
                .body: "mat.metal.steel",
                .glass: "mat.wall.tile",
                .handle: "mat.ceiling.act",
                .interior: "mat.floor.resilient",
                .ledGlow: "mat.cove.vinyl",
            ]
        case .rxCompounding:
            materials = [
                .counterTop: "mat.wall.tile",
                .hardware: "mat.metal.steel",
                .hood: "mat.floor.resilient",
                .taskLight: "mat.cove.vinyl",
            ]
        default:
            preconditionFailure("Not a pre-emissive-slot clinical family")
        }
        // Distinct declared records make the predecessor oracle reject a fallback to any other slot.
        return try RoomPlacedFixture(
            id: fixture.id,
            fixtureID: fixture.fixtureID,
            placement: fixture.placement,
            variant: fixture.variant,
            materialAssignments: fixture.materialAssignments.map { assignment in
                RoomPharmacyMaterialAssignment(
                    slot: assignment.slot,
                    materialID: try RoomPharmacyFixtureTestSupport.identifier(materials[assignment.slot] ?? "mat.wall.paint")
                )
            },
            swing: fixture.swing
        )
    }

    /// Canonical current bytes with exactly the later assignment absent. No other byte is changed.
    static func sceneData(for id: RoomPharmacyFixtureID) throws -> Data {
        let fixture = try currentFixture(for: id)
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay(fixtures: [fixture])
        var text = String(decoding: try RoomArchitecturalSceneCodec.encode(scene), as: UTF8.self)
        let slot = addedSlot(for: id)
        let assignment = try XCTUnwrap(fixture.materialAssignments.first { $0.slot == slot })
        let object = #"{"materialID":"\#(assignment.materialID.rawValue)","slot":"\#(slot.rawValue)"}"#
        // Delete the complete object and its one adjacent separator. JSONSerialization is deliberately not used:
        // its floating-point spelling need not be JSONEncoder's canonical spelling.
        for candidate in [object + ",", "," + object] {
            let pieces = text.components(separatedBy: candidate)
            if pieces.count == 2 {
                text = pieces.joined()
                return Data(text.utf8)
            }
        }
        XCTFail("Expected one canonical \(slot.rawValue) assignment")
        return Data()
    }

    static func root(from data: Data) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    static func canonicalData(_ root: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys, .withoutEscapingSlashes])
    }

    static func assignments(in root: [String: Any]) throws -> [[String: Any]] {
        let fixtures = try XCTUnwrap(root["fixtures"] as? [[String: Any]])
        return try XCTUnwrap(fixtures.first?["materialAssignments"] as? [[String: Any]])
    }

    static func replacingAssignments(_ assignments: [[String: Any]], in root: [String: Any]) throws -> [String: Any] {
        var changed = root
        var fixtures = try XCTUnwrap(changed["fixtures"] as? [[String: Any]])
        var fixture = try XCTUnwrap(fixtures.first)
        fixture["materialAssignments"] = assignments
        fixtures[0] = fixture
        changed["fixtures"] = fixtures
        return changed
    }
}

final class RoomPharmacyClinicalCompatibilityTests: XCTestCase {
    private typealias Support = RoomPharmacyClinicalCompatibilityTestSupport

    func testHistoricalAllowanceDoesNotAcceptMalformedClinicalBindings() throws {
        for id in [RoomPharmacyFixtureID.rxRefrigerator, .rxCompounding] {
            let historical = try Support.sceneData(for: id)
            let original = try Support.root(from: historical)
            let assignments = try Support.assignments(in: original)
            let added = Support.addedSlot(for: id)

            var duplicate = assignments
            duplicate.insert(try XCTUnwrap(assignments.first), at: 1)
            var foreign = assignments
            foreign.insert(["materialID": "mat.wall.paint", "slot": "accessibleTop"], at: 0)
            let missingRequired = assignments.filter {
                $0["slot"] as? String != Support.predecessorSlot(for: id).rawValue
            }
            var unknownExplicitMaterial = assignments
            unknownExplicitMaterial.append(["materialID": "mat.missing", "slot": added.rawValue])

            for (label, changed) in [
                ("duplicate", duplicate),
                ("foreign", foreign),
                ("missing required predecessor", missingRequired),
            ] {
                let root = try Support.replacingAssignments(changed, in: original)
                XCTAssertThrowsError(
                    try RoomArchitecturalSceneCodec.decode(Support.canonicalData(root)),
                    "\(id.rawValue): \(label)"
                ) { error in
                    XCTAssertEqual(
                        error as? RoomArchitecturalSceneError,
                        .invalid(path: "materialAssignments", reason: .materialSlotMismatch)
                    )
                }
            }

            let unknownRoot = try Support.replacingAssignments(unknownExplicitMaterial, in: original)
            XCTAssertThrowsError(
                try RoomArchitecturalSceneCodec.decode(Support.canonicalData(unknownRoot)),
                "\(id.rawValue): explicitly present \(added.rawValue) must still resolve"
            ) { error in
                guard case RoomArchitecturalSceneError.danglingReference = error else {
                    return XCTFail("Unexpected error: \(error)")
                }
            }

            let oldAssignments = try assignments.map { assignment in
                RoomPharmacyMaterialAssignment(
                    slot: try XCTUnwrap(RoomPharmacyMaterialSlot(rawValue: try XCTUnwrap(assignment["slot"] as? String))),
                    materialID: try RoomPharmacyFixtureTestSupport.identifier(try XCTUnwrap(assignment["materialID"] as? String))
                )
            }
            XCTAssertThrowsError(
                try RoomPlacedFixture(
                    id: RoomPharmacyFixtureTestSupport.identifier("fixture.clinical.new"),
                    fixtureID: id,
                    placement: RoomPharmacyFixtureTestSupport.placement(),
                    variant: RoomPharmacyFixtureCatalog.defaultVariant(for: id),
                    materialAssignments: oldAssignments
                ),
                "New \(id.rawValue) fixtures still declare every current slot."
            ) { error in
                XCTAssertEqual(
                    error as? RoomArchitecturalSceneError,
                    .invalid(path: "materialAssignments", reason: .materialSlotMismatch)
                )
            }
        }
    }
}
