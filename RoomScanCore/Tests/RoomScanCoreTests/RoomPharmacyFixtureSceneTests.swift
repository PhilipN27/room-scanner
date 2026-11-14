import Foundation
import XCTest
@testable import RoomScanCore

/// Placed pharmacy fixtures inside `RoomArchitecturalScene`. The collection is additive: scenes
/// without fixtures keep their existing bytes, fixtures are identifier-ordered, and every material
/// reference and identifier is validated with the same registry as the rest of the scene.
final class RoomPharmacyFixtureSceneTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures
    private typealias Support = RoomPharmacyFixtureTestSupport
    private typealias Catalog = RoomPharmacyFixtureCatalog

    /// A placed fixture whose every material slot names `material`.
    private func placed(
        _ id: RoomPharmacyFixtureID,
        material: String = Support.finishMaterial,
        name: String
    ) throws -> RoomPlacedFixture {
        try RoomPlacedFixture(
            id: Support.identifier(name),
            fixtureID: id,
            placement: Support.placement(),
            variant: Catalog.defaultVariant(for: id),
            materialAssignments: Support.assignments(for: id, material: material)
        )
    }

    func testSceneWithoutFixturesOmitsTheMemberSoExistingBytesDoNotChange() throws {
        let scene = try Fixtures.makeScene()
        let json = String(decoding: try RoomArchitecturalSceneCodec.encode(scene), as: UTF8.self)
        XCTAssertFalse(json.contains("\"fixtures\""))
        XCTAssertTrue(scene.fixtures.isEmpty)
    }

    func testFixturesAreStoredInIdentifierOrderAndRoundTripByteIdentically() throws {
        let scene = try Fixtures.makeScene(fixtures: [
            placed(.waitingCooler, name: "fixture.z.cooler"),
            placed(.rxCounter, name: "fixture.a.counter"),
        ])
        XCTAssertEqual(scene.fixtures.map(\.id.rawValue), ["fixture.a.counter", "fixture.z.cooler"])

        let first = try RoomArchitecturalSceneCodec.encode(scene)
        let decoded = try RoomArchitecturalSceneCodec.decode(first)
        XCTAssertEqual(decoded, scene)
        XCTAssertEqual(try RoomArchitecturalSceneCodec.encode(decoded), first)
    }

    func testFixtureMaterialReferencesMustNameSceneMaterials() throws {
        XCTAssertThrowsError(
            try Fixtures.makeScene(fixtures: [placed(.gondolaDouble, material: "mat.missing", name: "fixture.gondola")])
        ) { error in
            guard case let RoomArchitecturalSceneError.danglingReference(_, identifier) = error else {
                return XCTFail("Expected a dangling material reference, got \(error)")
            }
            XCTAssertEqual(identifier, "mat.missing")
        }

        // A fixture identifier names an element of the wrong family when used as a material.
        XCTAssertThrowsError(
            try Fixtures.makeScene(fixtures: [
                placed(.gondolaDouble, name: "fixture.gondola"),
                placed(.counterPOS, material: "fixture.gondola", name: "fixture.pos"),
            ])
        ) { error in
            guard case let RoomArchitecturalSceneError.wrongReferenceKind(_, identifier) = error else {
                return XCTFail("Expected a wrong-kind reference, got \(error)")
            }
            XCTAssertEqual(identifier, "fixture.gondola")
        }
    }

    func testFixtureIdentifiersShareTheSceneIdentifierSpace() throws {
        XCTAssertThrowsError(
            try Fixtures.makeScene(fixtures: [placed(.gondolaDouble, name: Support.finishMaterial)])
        ) { error in
            XCTAssertEqual(error as? RoomArchitecturalSceneError, .duplicateIdentifier(identifier: Support.finishMaterial))
        }
        XCTAssertThrowsError(
            try Fixtures.makeScene(fixtures: [
                placed(.gondolaDouble, name: "fixture.same"),
                placed(.gondolaEndcap, name: "fixture.same"),
            ])
        ) { error in
            XCTAssertEqual(error as? RoomArchitecturalSceneError, .duplicateIdentifier(identifier: "fixture.same"))
        }
    }

    func testDecodingRejectsOutOfOrderFixtures() throws {
        let scene = try Fixtures.makeScene(fixtures: [
            placed(.waitingCooler, name: "fixture.a"),
            placed(.rxCounter, name: "fixture.b"),
        ])
        let data = try RoomArchitecturalSceneCodec.encode(scene)
        var root = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var fixtures = try XCTUnwrap(root["fixtures"] as? [[String: Any]])
        fixtures.reverse()
        root["fixtures"] = fixtures
        let reordered = try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])

        XCTAssertThrowsError(try RoomArchitecturalSceneCodec.decode(reordered)) { error in
            XCTAssertEqual(error as? RoomArchitecturalSceneError, .unsortedCollection(path: "fixtures"))
        }
    }

    func testEditorWallEditsCarryPlacedFixturesForward() throws {
        let counter = try Support.defaultPlaced(.rxCounter, name: "fixture.counter")
        let scene = try Fixtures.makeScene(
            floorNodes: [
                try Fixtures.node("node.a", 0, 0),
                try Fixtures.node("node.b", 144, 0),
            ],
            walls: [try Fixtures.wall("wall.a", from: "node.a", to: "node.b")],
            fixtures: [counter]
        )

        let resized = try RoomArchitecturalSceneEditor.resizeWall(
            id: Support.identifier("wall.a"),
            heightMeters: try Fixtures.inches(108),
            thickness: .interior,
            in: scene
        )
        XCTAssertEqual(resized.fixtures, [counter])
        XCTAssertEqual(resized.walls.first?.heightMeters, try Fixtures.inches(108))
    }
}
