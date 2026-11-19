import Foundation
import XCTest
@testable import RoomScanCore

/// Scene integration: fixture assemblies enter the neutral generator as validated, material-bound meshes.
final class RoomPharmacyFixtureGenerationTests: XCTestCase {
    typealias Support = RoomPharmacyAssemblyTestSupport

    private func fixtureMeshes(_ output: RoomNeutralSceneOutput) -> [RoomNeutralSceneMesh] {
        output.meshes.filter { mesh in
            if case .fixture = mesh.kind { return true }
            return false
        }
    }

    func testSceneFixturesEnterTheGeneratorAsDeterministicFixtureMeshes() throws {
        let fixtures = [
            try Support.fixture(.gondolaDouble, name: "fixture.gondola", x: 24, z: 24, material: "mat.wall.paint"),
            try Support.fixture(.waitingCooler, name: "fixture.cooler", x: 120, z: 90, material: "mat.wall.paint"),
        ]
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay(fixtures: fixtures)
        let output = try RoomNeutralSceneGenerator.generate(scene)
        var expected = 0
        for fixture in fixtures {
            expected += try RoomPharmacyFixtureAssembly.parts(for: fixture).count
        }
        XCTAssertEqual(fixtureMeshes(output).count, expected)
        XCTAssertEqual(try RoomNeutralSceneGenerator.generate(scene), output)
        let empty = try RoomNeutralSceneGenerator.generate(try RoomArchitecturalSceneFixtures.pharmacyBay())
        XCTAssertNotEqual(empty.digest, output.digest)
        XCTAssertEqual(fixtureMeshes(empty).count, 0)
    }

    func testFixtureSubmeshesCarryTheMaterialBoundToTheirSlot() throws {
        let materials = [
            RoomPharmacyMaterialAssignment(slot: .body, materialID: try RoomArchitecturalSceneFixtures.identifier("mat.metal.steel")),
            RoomPharmacyMaterialAssignment(slot: .glass, materialID: try RoomArchitecturalSceneFixtures.identifier("mat.wall.tile")),
            RoomPharmacyMaterialAssignment(slot: .handle, materialID: try RoomArchitecturalSceneFixtures.identifier("mat.metal.steel")),
            RoomPharmacyMaterialAssignment(slot: .interior, materialID: try RoomArchitecturalSceneFixtures.identifier("mat.wall.paint")),
        ]
        let fixture = try Support.fixture(.waitingCooler, name: "fixture.cooler", x: 120, z: 90, materials: materials)
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay(fixtures: [fixture])
        let output = try RoomNeutralSceneGenerator.generate(scene)
        let expectedByComponent: [RoomPharmacySignatureComponent: String] = [
            .coolerBody: "mat.metal.steel",
            .glassDoors: "mat.wall.tile",
            .doorHandles: "mat.metal.steel",
            .interiorShelves: "mat.wall.paint",
        ]
        var checked = 0
        for mesh in output.meshes {
            guard case let .fixture(identifier, component) = mesh.kind, identifier == fixture.id else { continue }
            checked += 1
            for material in mesh.submeshMaterialIDs {
                XCTAssertEqual(material?.rawValue, expectedByComponent[component], mesh.mesh.name)
            }
        }
        XCTAssertGreaterThan(checked, 0)
    }

    func testFixtureMeshesAreRejectedWhenAMaterialIsNotDeclaredInTheScene() throws {
        // The default test finish is not declared by the bay, so scene validation rejects the reference.
        let fixture = try Support.fixture(.waitingCooler, name: "fixture.undeclared", x: 120, z: 90)
        XCTAssertThrowsError(try RoomArchitecturalSceneFixtures.pharmacyBay(fixtures: [fixture])) { error in
            guard case .danglingReference? = error as? RoomArchitecturalSceneError else {
                return XCTFail("expected a dangling material reference, got \(error)")
            }
        }
    }
}
