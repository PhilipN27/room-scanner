import Foundation
import XCTest
@testable import RoomScanCore

/// Literal scene documents written before the endcap backer and product-proxy slots existed.
enum RoomPharmacyEndcapCompatibilityTestSupport {
    typealias Slot = RoomPharmacyMaterialSlot

    static let historicalSlots: [Slot] = [.endPanel, .frame, .priceRail, .promoPanel, .shelf]

    /// Canonical current bytes with exactly the two later assignments absent. No other byte is intentionally changed.
    static func sceneData(productProxies: Bool = true) throws -> Data {
        let materials: [Slot: String] = [
            .frame: "mat.metal.steel",
            .endPanel: "mat.wall.paint",
            .promoPanel: "mat.wall.tile",
            .shelf: "mat.floor.resilient",
            .priceRail: "mat.cove.vinyl",
            .backer: "mat.ceiling.act",
            .productProxy: "mat.ceiling.drywall",
        ]
        let assignments = try RoomPharmacyFixtureCatalog.entry(for: .gondolaEndcap).materialSlots.map { slot in
            RoomPharmacyMaterialAssignment(
                slot: slot,
                materialID: try RoomPharmacyFixtureTestSupport.identifier(materials[slot] ?? "mat.wall.paint")
            )
        }
        let fixture = try RoomPlacedFixture(
            id: RoomPharmacyFixtureTestSupport.identifier("fixture.endcap.historical"),
            fixtureID: .gondolaEndcap,
            placement: RoomPharmacyFixtureTestSupport.placement(x: 20, z: 30),
            variant: RoomPharmacyFixtureTestSupport.variant(
                .gondolaEndcap,
                options: ["productProxies": .flag(productProxies)]
            ),
            materialAssignments: assignments
        )
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay(fixtures: [fixture])
        let current = try RoomArchitecturalSceneCodec.encode(scene)
        var text = String(decoding: current, as: UTF8.self)
        // Delete only the two complete assignment objects. Re-encoding with JSONSerialization would spell some
        // canonical doubles differently from JSONEncoder and would not produce literal historical canonical bytes.
        for slot in [Slot.backer, .productProxy] {
            let material = try XCTUnwrap(materials[slot])
            let object = #"{"materialID":"\#(material)","slot":"\#(slot.rawValue)"},"#
            let pieces = text.components(separatedBy: object)
            XCTAssertEqual(pieces.count, 2, "Expected one canonical \(slot.rawValue) assignment")
            text = pieces.joined()
        }
        return Data(text.utf8)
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

final class RoomPharmacyEndcapCompatibilityTests: XCTestCase {
    private typealias Support = RoomPharmacyEndcapCompatibilityTestSupport
    private typealias Slot = RoomPharmacyMaterialSlot

    func testLiteralFiveSlotEndcapReencodesExactlyAndRetainsCurrentOptionGeometry() throws {
        let historical = try Support.sceneData()
        let decoded = try RoomArchitecturalSceneCodec.decode(historical)
        let fixture = try XCTUnwrap(decoded.fixtures.first)
        XCTAssertEqual(fixture.materialAssignments.map(\.slot), Support.historicalSlots)
        XCTAssertEqual(try RoomArchitecturalSceneCodec.encode(decoded), historical)

        let currentFixture = try RoomArchitecturalSceneFixtures.bayPlaced(
            .gondolaEndcap,
            name: "fixture.endcap.historical",
            x: 20,
            z: 30
        )
        XCTAssertEqual(
            try RoomPharmacyFixtureAssembly.parts(for: fixture),
            try RoomPharmacyFixtureAssembly.parts(for: currentFixture),
            "Compatibility changes material resolution only, not the retained backer/proxy geometry."
        )
    }

    func testGenerationDerivesMissingEndcapSlotsFromExistingFrameAndShelfAssignments() throws {
        let historical = try Support.sceneData()
        let scene = try RoomArchitecturalSceneCodec.decode(historical)
        let output = try RoomNeutralSceneGenerator.generate(scene)
        let fixture = try XCTUnwrap(scene.fixtures.first)

        func materials(for component: RoomPharmacySignatureComponent) -> Set<String> {
            var result = Set<String>()
            for mesh in output.meshes {
                guard case let .fixture(id, actual) = mesh.kind, id == fixture.id, actual == component else { continue }
                for material in mesh.submeshMaterialIDs {
                    result.insert(material?.rawValue ?? "nil")
                }
            }
            return result
        }

        XCTAssertEqual(materials(for: .backer), ["mat.metal.steel"])
        XCTAssertEqual(materials(for: .productProxies), ["mat.floor.resilient"])
        XCTAssertEqual(fixture.materialAssignments.count, 5, "Generation never persists derived assignments.")
        XCTAssertEqual(try RoomArchitecturalSceneCodec.encode(scene), historical)
    }

    func testHistoricalAllowanceDoesNotAcceptMalformedSlotsOrIncompleteNewFixtures() throws {
        let historical = try Support.sceneData()
        let original = try Support.root(from: historical)
        let assignments = try Support.assignments(in: original)

        var duplicate = assignments
        duplicate.insert(try XCTUnwrap(assignments.first), at: 1)
        var foreign = assignments
        foreign.insert(["materialID": "mat.wall.paint", "slot": "deck"], at: 0)
        let missingFrame = assignments.filter { $0["slot"] as? String != "frame" }
        var unknownBackerMaterial = assignments
        unknownBackerMaterial.insert(["materialID": "mat.missing", "slot": "backer"], at: 0)
        unknownBackerMaterial.insert(["materialID": "mat.ceiling.drywall", "slot": "productProxy"], at: 4)
        var missingBackerOnly = assignments
        missingBackerOnly.insert(["materialID": "mat.ceiling.drywall", "slot": "productProxy"], at: 3)
        var missingProductProxyOnly = assignments
        missingProductProxyOnly.insert(["materialID": "mat.ceiling.act", "slot": "backer"], at: 0)

        for (label, changed) in [
            ("duplicate", duplicate),
            ("foreign", foreign),
            ("missing required frame", missingFrame),
            ("unknown explicit backer material", unknownBackerMaterial),
            ("missing only backer", missingBackerOnly),
            ("missing only productProxy", missingProductProxyOnly),
        ] {
            let root = try Support.replacingAssignments(changed, in: original)
            XCTAssertThrowsError(try RoomArchitecturalSceneCodec.decode(Support.canonicalData(root)), label) { error in
                if label == "unknown explicit backer material" {
                    guard case RoomArchitecturalSceneError.danglingReference = error else {
                        return XCTFail("\(label): unexpected \(error)")
                    }
                } else {
                    XCTAssertEqual(
                        error as? RoomArchitecturalSceneError,
                        .invalid(path: "materialAssignments", reason: .materialSlotMismatch),
                        label
                    )
                }
            }
        }

        let oldAssignments = try assignments.map { assignment in
            RoomPharmacyMaterialAssignment(
                slot: try XCTUnwrap(Slot(rawValue: try XCTUnwrap(assignment["slot"] as? String))),
                materialID: try RoomPharmacyFixtureTestSupport.identifier(try XCTUnwrap(assignment["materialID"] as? String))
            )
        }
        XCTAssertThrowsError(
            try RoomPlacedFixture(
                id: RoomPharmacyFixtureTestSupport.identifier("fixture.endcap.new"),
                fixtureID: .gondolaEndcap,
                placement: RoomPharmacyFixtureTestSupport.placement(),
                variant: RoomPharmacyFixtureCatalog.defaultVariant(for: .gondolaEndcap),
                materialAssignments: oldAssignments
            ),
            "New fixtures still declare every current slot."
        ) { error in
            XCTAssertEqual(
                error as? RoomArchitecturalSceneError,
                .invalid(path: "materialAssignments", reason: .materialSlotMismatch)
            )
        }
    }
}
