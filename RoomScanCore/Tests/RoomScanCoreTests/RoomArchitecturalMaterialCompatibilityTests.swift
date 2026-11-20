import Foundation
import XCTest
@testable import RoomScanCore

/// Scene-bearing documents whose palettes predate the opening and grid records keep their committed bytes, and
/// generation derives their defaults without storing them. These tests pin the committed-bytes round trip, the rule
/// that compatibility never emits an undeclared identifier, the scene-free output, the precedence of authored
/// records, and the typed failure of a malformed explicit mapping.
final class RoomArchitecturalMaterialCompatibilityTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures

    /// The pharmacy bay with the palette a predating document carries: no opening records and no grid record.
    private func predatingScene() throws -> RoomArchitecturalScene {
        let scene = try Fixtures.pharmacyBay()
        let canonical = Set(try RoomArchitecturalMaterialCompatibility.canonicalMaterials().map(\.id))
        return try Fixtures.withMaterials(scene, scene.materials.filter { !canonical.contains($0.id) })
    }

    /// A predating document keeps its committed bytes through decode, generation, and re-encoding, and generation
    /// adds nothing to the stored palette.
    func testPredatingDocumentKeepsItsCommittedBytesAcrossGeneration() throws {
        let scene = try predatingScene()
        let committed = try RoomArchitecturalSceneCodec.encode(scene)
        let committedDigest = RoomSHA256.hexDigest(of: committed)
        let decoded = try RoomArchitecturalSceneCodec.decode(committed)
        XCTAssertEqual(decoded.materials.map(\.id), scene.materials.map(\.id), "the stored palette is not rewritten")
        XCTAssertFalse(decoded.materials.contains { $0.id.rawValue == "mat.opening.frame" })
        _ = try RoomNeutralSceneGenerator.generate(decoded)
        XCTAssertEqual(try RoomArchitecturalSceneCodec.encode(decoded), committed, "re-encoding keeps the committed bytes")
        XCTAssertEqual(try RoomArchitecturalSceneCodec.sha256(of: decoded), committedDigest)
    }

    /// Generation from a predating document equals generation from the declared palette. Every submesh names a record
    /// the document declares or a canonical default, and no other identifier appears.
    func testPredatingDocumentGeneratesTheDeclaredDefaultsAndNoOtherIdentifier() throws {
        let predating = try predatingScene()
        let canonical = try RoomArchitecturalMaterialCompatibility.canonicalMaterials()
        let output = try RoomNeutralSceneGenerator.generate(predating)
        let declared = try Fixtures.withMaterials(predating, predating.materials + canonical)
        XCTAssertEqual(output, try RoomNeutralSceneGenerator.generate(declared))

        let allowed = Set(predating.materials.map(\.id)).union(canonical.map(\.id))
        let used = Set(output.meshes.flatMap { $0.submeshMaterialIDs.compactMap { $0 } })
        XCTAssertTrue(used.isSubset(of: allowed), "undeclared identifiers: \(used.subtracting(allowed).map(\.rawValue))")
        XCTAssertTrue(used.contains(try RoomArchitecturalIdentifier(validating: "mat.opening.frame")))
        XCTAssertTrue(used.contains(try RoomArchitecturalIdentifier(validating: "mat.opening.frame.storefront")))
        XCTAssertTrue(used.contains(try RoomArchitecturalIdentifier(validating: "mat.ceiling.grid")))
    }

    /// A predating palette receives the storefront record from the canonical defaults. Compatibility supplies it only to
    /// generation, so the stored palette and its bytes stay unchanged.
    func testPredatingPaletteSuppliesTheStorefrontRecordWithoutStoringIt() throws {
        let scene = try predatingScene()
        let committed = try RoomArchitecturalSceneCodec.encode(scene)
        XCTAssertFalse(scene.materials.contains { $0.id.rawValue == "mat.opening.frame.storefront" })
        let effective = try RoomArchitecturalMaterialCompatibility.effectiveMaterials(for: scene)
        XCTAssertEqual(effective.filter { $0.id.rawValue == "mat.opening.frame.storefront" }.count, 1)
        XCTAssertEqual(try RoomArchitecturalSceneCodec.encode(scene), committed, "the stored bytes are not rewritten")
    }

    /// A scene-free document has no opening or tee to bind. Its output is empty, and the digest is the empty digest.
    func testSceneFreeDocumentGeneratesAnEmptyOutput() throws {
        let empty = try RoomArchitecturalRoomFactory.emptyScene(sceneID: "scene.legacy-empty")
        let output = try RoomNeutralSceneGenerator.generate(empty)
        XCTAssertTrue(output.nodes.isEmpty)
        XCTAssertTrue(output.meshes.isEmpty)
        XCTAssertEqual(output.digest, RoomSHA256.hexDigest(of: Data()))
    }

    /// A custom record under a canonical identifier is the scene's own finish. Compatibility keeps it and fills only
    /// the identifiers the document does not declare.
    func testAuthoredRecordUnderACanonicalIdentifierWinsOverTheDefault() throws {
        let custom = try RoomPBRMaterial.opaque(
            id: RoomArchitecturalIdentifier(validating: "mat.ceiling.grid"),
            displayName: "Custom grid",
            albedoResourceID: RoomArchitecturalIdentifier(validating: "cc0.metal.painted-steel"),
            uvScale: RoomArchitecturalUVScale(widthMeters: 0.6096, heightMeters: 0.6096)
        )
        let predating = try predatingScene()
        let scene = try Fixtures.withMaterials(predating, predating.materials + [custom])
        let effective = try RoomArchitecturalMaterialCompatibility.effectiveMaterials(for: scene)
        XCTAssertEqual(effective.filter { $0.id == custom.id }, [custom])
        XCTAssertEqual(effective.filter { $0.id.rawValue == "mat.opening.frame" }.count, 1, "undeclared defaults fill in")

        let output = try RoomNeutralSceneGenerator.generate(scene)
        let tees = output.meshes.filter { $0.kind == .shell(.actMainTee) || $0.kind == .shell(.actCrossTee) }
        XCTAssertFalse(tees.isEmpty)
        for entry in tees {
            XCTAssertTrue(
                entry.submeshMaterialIDs.allSatisfy { $0?.rawValue == "mat.ceiling.grid" },
                entry.mesh.name
            )
        }
    }

    /// Compatibility fills only absent records. An explicit table that names an undeclared or nil record still fails
    /// with its typed error, and generation returns no output.
    func testCompatibilityDoesNotMaskAMalformedExplicitOpeningMapping() throws {
        let scene = try predatingScene()
        var dangling = RoomOpeningMaterialBindings.canonical.identifiers
        dangling[.frame] = "mat.opening.frame.missing"
        XCTAssertThrowsError(
            try RoomNeutralSceneGenerator.generate(
                scene,
                openingMaterials: RoomOpeningMaterialBindings(identifiers: dangling)
            )
        ) { error in
            XCTAssertEqual(
                error as? RoomNeutralSceneError,
                .openingMaterial(.unknownMaterial(slot: .frame, materialID: "mat.opening.frame.missing"))
            )
        }

        var nilled = RoomOpeningMaterialBindings.canonical.identifiers
        nilled[.frame] = .some(nil)
        XCTAssertThrowsError(
            try RoomNeutralSceneGenerator.generate(scene, openingMaterials: RoomOpeningMaterialBindings(identifiers: nilled))
        ) { error in
            XCTAssertEqual(error as? RoomNeutralSceneError, .openingMaterial(.nilBinding(slot: .frame)))
        }
    }
}
