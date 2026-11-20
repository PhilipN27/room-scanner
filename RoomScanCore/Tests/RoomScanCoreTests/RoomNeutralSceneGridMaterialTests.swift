import Foundation
import XCTest
@testable import RoomScanCore

/// ACT main and cross tees draw the brushed-aluminum grid record, which is declared apart from every tile record.
/// These tests pin that binding, its typed failures for nil and undeclared identifiers, the material-only rebinding
/// path, and the compatibility default for scene-bearing palettes that predate the record.
final class RoomNeutralSceneGridMaterialTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures

    private func pharmacy() throws -> RoomArchitecturalScene {
        try Fixtures.pharmacyBay()
    }

    private func names(_ entry: RoomNeutralSceneMesh) -> [String?] {
        entry.submeshMaterialIDs.map { $0?.rawValue }
    }

    private func isTee(_ entry: RoomNeutralSceneMesh) -> Bool {
        entry.kind == .shell(.actMainTee) || entry.kind == .shell(.actCrossTee)
    }

    /// The canonical grid record is brushed aluminum on the metal resource, and it is not a tile record.
    func testCanonicalGridRecordIsBrushedAluminumApartFromTheTiles() throws {
        let record = try RoomCeilingGridMaterialBinding.canonicalMaterial()
        XCTAssertEqual(record.id.rawValue, "mat.ceiling.grid")
        XCTAssertEqual(record.displayName, "Brushed aluminum grid")
        XCTAssertEqual(record.albedoResourceID.rawValue, "builtin.metal.frame")
        let tile = try XCTUnwrap(try pharmacy().materials.first { $0.id.rawValue == "mat.ceiling.act" })
        XCTAssertNotEqual(record.id, tile.id)
        XCTAssertNotEqual(record.albedoResourceID, tile.albedoResourceID)
    }

    /// Every main and cross tee draws the grid record, and every tile keeps the ceiling's own record.
    func testACTTeesDrawTheDeclaredGridRecordDistinctFromTheTile() throws {
        let output = try RoomNeutralSceneGenerator.generate(try pharmacy())
        let tees = output.meshes.filter(isTee)
        XCTAssertTrue(tees.contains { $0.kind == .shell(.actMainTee) }, "the bay has main tees")
        XCTAssertTrue(tees.contains { $0.kind == .shell(.actCrossTee) }, "the bay has cross tees")
        for entry in tees {
            XCTAssertEqual(
                names(entry),
                Array<String?>(repeating: "mat.ceiling.grid", count: entry.mesh.submeshes.count),
                entry.mesh.name
            )
        }
        let tiles = output.meshes.filter { $0.kind == .shell(.actTile) }
        XCTAssertFalse(tiles.isEmpty, "the bay has ACT tiles")
        for entry in tiles {
            XCTAssertEqual(
                names(entry),
                Array<String?>(repeating: "mat.ceiling.act", count: entry.mesh.submeshes.count),
                entry.mesh.name
            )
        }
    }

    /// A nil or undeclared grid identifier fails with its typed error, and generation returns no output.
    func testNilUndeclaredAndMalformedGridBindingsFailTypedWithNoOutput() throws {
        let scene = try pharmacy()
        let cases: [(label: String, binding: RoomCeilingGridMaterialBinding, expected: RoomCeilingGridMaterialError)] = [
            ("nil", RoomCeilingGridMaterialBinding(identifier: nil), .nilBinding),
            (
                "undeclared",
                RoomCeilingGridMaterialBinding(identifier: "mat.ceiling.missing"),
                .unknownMaterial(materialID: "mat.ceiling.missing")
            ),
            (
                "malformed",
                RoomCeilingGridMaterialBinding(identifier: "grid record"),
                .unknownMaterial(materialID: "grid record")
            )
        ]
        for item in cases {
            XCTAssertThrowsError(
                try RoomNeutralSceneGenerator.generate(scene, gridMaterial: item.binding),
                item.label
            ) { error in
                XCTAssertEqual(error as? RoomNeutralSceneError, .ceilingGrid(item.expected), item.label)
            }
        }
    }

    /// Rebinding the tees changes only their submesh bindings and the digest. Node names, transforms, geometry, UV0,
    /// tangents, indices, and submesh ranges stay identical.
    func testMaterialOnlyGridRebindingChangesOnlyTheTeeBindings() throws {
        let scene = try pharmacy()
        let canonical = try RoomNeutralSceneGenerator.generate(scene)
        let rebound = try RoomNeutralSceneGenerator.generate(
            scene,
            gridMaterial: RoomCeilingGridMaterialBinding(identifier: "mat.ceiling.act")
        )
        XCTAssertNotEqual(rebound.digest, canonical.digest, "the digest records the grid binding")
        XCTAssertEqual(rebound.nodes, canonical.nodes)
        XCTAssertEqual(rebound.meshes.map(\.mesh), canonical.meshes.map(\.mesh))
        var reboundTees = 0
        for (changed, original) in zip(rebound.meshes, canonical.meshes) {
            if isTee(changed) {
                reboundTees += 1
                XCTAssertEqual(
                    names(changed),
                    Array<String?>(repeating: "mat.ceiling.act", count: changed.mesh.submeshes.count),
                    changed.mesh.name
                )
            } else {
                XCTAssertEqual(changed.submeshMaterialIDs, original.submeshMaterialIDs, changed.mesh.name)
            }
        }
        XCTAssertGreaterThan(reboundTees, 0, "the bay has tees to rebind")
    }

    /// A scene-bearing palette that predates the grid record still generates. Its tees draw the declared default,
    /// and the output equals the output of a palette that declares the record.
    func testPaletteWithoutGridRecordResolvesTeesToTheDeclaredDefault() throws {
        let declared = try pharmacy()
        let grid = RoomCeilingGridMaterialBinding.canonicalIdentifier
        XCTAssertTrue(declared.materials.contains { $0.id.rawValue == grid }, "the current palette declares the grid record")
        let predating = try Fixtures.withMaterials(declared, declared.materials.filter { $0.id.rawValue != grid })
        XCTAssertFalse(predating.materials.contains { $0.id.rawValue == grid }, "the predating palette omits the grid record")
        let output = try RoomNeutralSceneGenerator.generate(predating)
        XCTAssertEqual(output, try RoomNeutralSceneGenerator.generate(declared))
        XCTAssertTrue(output.meshes.contains(where: isTee))
    }
}
