import Foundation
import XCTest
@testable import RoomScanCore

/// Opening components bind their semantic slot to a declared scene material. These tests pin the canonical
/// slot table, the typed failures for missing, nil, and unknown bindings, and the material-only change path,
/// which may alter a binding and the digest but no geometry.
final class RoomNeutralSceneOpeningMaterialTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures

    private func pharmacy() throws -> RoomArchitecturalScene {
        try Fixtures.pharmacyBay()
    }

    /// One 96-inch wall with a single hollow-metal door, declared with the supplied materials.
    private func doorScene(materials: [RoomPBRMaterial]) throws -> RoomArchitecturalScene {
        let door = RoomWallOpeningKind.singleSwingDoor(
            RoomDoorSpecification(
                frame: .hollowMetal,
                swing: RoomDoorSwing(side: .leftHand, direction: .intoRoom, arcDegrees: 90)
            )
        )
        return try Fixtures.makeScene(
            materials: materials,
            floorNodes: [try Fixtures.node("node.a", 0, 0), try Fixtures.node("node.b", 96, 0)],
            walls: [try Fixtures.wall("wall.ab", from: "node.a", to: "node.b")],
            wallOpenings: [
                try Fixtures.opening("opening.door", host: "wall.ab", offsetInches: 12, widthInches: 36, kind: door)
            ]
        )
    }

    /// The first opening part of the pharmacy bay, before any material is attached.
    private func firstOpeningPart() throws -> RoomNeutralScenePart {
        let parts = try RoomNeutralSceneGenerator.collectParts(try pharmacy(), faults: { _ in nil })
        return try XCTUnwrap(parts.first { $0.kind.rank == 2 })
    }

    /// The material ID of every submesh of a mesh, as raw strings.
    private func names(_ entry: RoomNeutralSceneMesh) -> [String?] {
        entry.submeshMaterialIDs.map { $0?.rawValue }
    }

    // MARK: Canonical table

    func testCanonicalTableBindsEverySlotToItsDeclaredMaterial() throws {
        let expected: [RoomOpeningMaterialSlot: String] = [
            .frame: "mat.opening.frame",
            .leaf: "mat.opening.leaf",
            .casing: "mat.opening.casing",
            .glazing: "mat.opening.glass",
            .ledge: "mat.opening.ledge"
        ]
        let declared = Set(try RoomOpeningMaterialBindings.canonicalMaterials().map(\.id))
        XCTAssertEqual(declared.count, RoomOpeningMaterialSlot.allCases.count, "one material per slot")
        for slot in RoomOpeningMaterialSlot.allCases {
            let id = try RoomOpeningMaterialBindings.canonical.materialID(for: slot, declared: declared)
            XCTAssertEqual(id.rawValue, expected[slot], "\(slot)")
        }
        XCTAssertNotEqual(
            RoomOpeningMaterialBindings.canonical.identifiers[.glazing] ?? nil,
            RoomOpeningMaterialBindings.canonical.identifiers[.frame] ?? nil,
            "glazing keeps its own glass material instead of sharing the frame material"
        )
    }

    /// Frame, sill, and header members draw the frame material. Glazing panes keep the glass material.
    func testEveryOpeningComponentKindDrawsItsSemanticSlotMaterial() throws {
        let expected: [RoomOpeningComponentKind: String] = [
            .jamb: "mat.opening.frame",
            .header: "mat.opening.frame",
            .sill: "mat.opening.frame",
            .mullion: "mat.opening.frame",
            .transom: "mat.opening.frame",
            .leaf: "mat.opening.leaf",
            .glazing: "mat.opening.glass",
            .casing: "mat.opening.casing",
            .ledge: "mat.opening.ledge"
        ]
        let output = try RoomNeutralSceneGenerator.generate(try pharmacy())
        var seen = Set<RoomOpeningComponentKind>()
        for entry in output.meshes {
            guard case let .opening(kind) = entry.kind else { continue }
            seen.insert(kind)
            let wanted = try XCTUnwrap(expected[kind], "\(kind)")
            XCTAssertEqual(
                names(entry),
                Array<String?>(repeating: wanted, count: entry.mesh.submeshes.count),
                entry.mesh.name
            )
        }
        XCTAssertEqual(seen, Set(RoomOpeningComponentKind.allCases), "the pharmacy bay has every opening component kind")
    }

    func testCanonicalBindingsMatchTheDefaultGeneration() throws {
        let scene = try pharmacy()
        XCTAssertEqual(
            try RoomNeutralSceneGenerator.generate(scene, openingMaterials: .canonical),
            try RoomNeutralSceneGenerator.generate(scene)
        )
    }

    // MARK: Typed failures with no output

    /// Each slot fails three ways: no entry, an entry naming no material, and a name the scene does not
    /// declare. Each failure is typed to its slot, and generation returns no output.
    func testEachSlotFailsWithTypedMissingNilAndUnknownBindings() throws {
        let scene = try pharmacy()
        let canonical = RoomOpeningMaterialBindings.canonical.identifiers
        let unknownName = "mat.opening.unknown"
        for slot in RoomOpeningMaterialSlot.allCases {
            var missing = canonical
            missing.removeValue(forKey: slot)
            var nilled = canonical
            nilled[slot] = .some(nil)
            var unknown = canonical
            unknown[slot] = unknownName
            let cases: [(label: String, bindings: RoomOpeningMaterialBindings, expected: RoomOpeningMaterialError)] = [
                ("missing", RoomOpeningMaterialBindings(identifiers: missing), .missingBinding(slot: slot)),
                ("nil", RoomOpeningMaterialBindings(identifiers: nilled), .nilBinding(slot: slot)),
                (
                    "unknown",
                    RoomOpeningMaterialBindings(identifiers: unknown),
                    .unknownMaterial(slot: slot, materialID: unknownName)
                )
            ]
            for item in cases {
                XCTAssertThrowsError(
                    try RoomNeutralSceneGenerator.generate(scene, openingMaterials: item.bindings),
                    "\(item.label) \(slot)"
                ) { error in
                    XCTAssertEqual(
                        error as? RoomNeutralSceneError,
                        RoomNeutralSceneError.openingMaterial(item.expected),
                        "\(item.label) \(slot)"
                    )
                }
            }
        }
    }

    /// A scene that does not declare the canonical opening materials fails on its first frame component.
    /// Declaring them restores generation for the same geometry.
    func testUndeclaredOpeningMaterialFailsAndDeclaringItRestoresGeneration() throws {
        let undeclared = try doorScene(materials: Fixtures.standardMaterials())
        XCTAssertThrowsError(try RoomNeutralSceneGenerator.generate(undeclared)) { error in
            XCTAssertEqual(
                error as? RoomNeutralSceneError,
                RoomNeutralSceneError.openingMaterial(.unknownMaterial(slot: .frame, materialID: "mat.opening.frame"))
            )
        }
        let declared = try doorScene(
            materials: Fixtures.standardMaterials() + RoomOpeningMaterialBindings.canonicalMaterials()
        )
        let output = try RoomNeutralSceneGenerator.generate(declared)
        XCTAssertTrue(output.meshes.contains { $0.kind == .opening(.leaf) }, "the door leaf is generated")
    }

    /// A nil submesh material reaches output only through a hand-built part, and output validation rejects it.
    /// The same part with its material still assembles, so the rejection comes from the nil binding alone.
    func testUnboundOpeningSubmeshIsRejectedBeforeAnyOutput() throws {
        let opening = try firstOpeningPart()
        let materialIDs = Set(try pharmacy().materials.map(\.id))
        let unbound = RoomNeutralScenePart(
            kind: opening.kind,
            mesh: opening.mesh,
            submeshMaterialIDs: Array(repeating: nil, count: opening.submeshMaterialIDs.count),
            isClosedSolid: opening.isClosedSolid
        )
        XCTAssertNoThrow(try RoomNeutralSceneGenerator.assemble([opening], materialIDs: materialIDs), "control")
        XCTAssertThrowsError(
            try RoomNeutralSceneGenerator.assemble([unbound], materialIDs: materialIDs)
        ) { error in
            XCTAssertEqual(
                error as? RoomNeutralSceneError,
                RoomNeutralSceneError.openingMaterial(.unboundSubmesh(mesh: opening.mesh.name))
            )
        }
    }

    /// An opening submesh that names a material outside the scene fails output validation with a typed reason.
    func testUnknownOpeningSubmeshMaterialIsRejectedAtOutput() throws {
        let opening = try firstOpeningPart()
        let materialIDs = Set(try pharmacy().materials.map(\.id))
        let stray = try Fixtures.identifier("mat.missing")
        let part = RoomNeutralScenePart(
            kind: opening.kind,
            mesh: opening.mesh,
            submeshMaterialIDs: Array(repeating: stray, count: opening.submeshMaterialIDs.count),
            isClosedSolid: opening.isClosedSolid
        )
        XCTAssertThrowsError(try RoomNeutralSceneGenerator.assemble([part], materialIDs: materialIDs)) { error in
            XCTAssertEqual(
                error as? RoomNeutralSceneError,
                RoomNeutralSceneError.invalidOutput(name: opening.mesh.name, reason: "material mat.missing is not in the scene")
            )
        }
    }

    // MARK: Material-only changes

    /// Rebinding only the leaf slot to the frame material changes that binding and the output digest. Node
    /// names, transforms, geometry, UV0, tangents, indices, and submesh ranges stay identical.
    func testMaterialOnlyRebindingChangesOnlyTheBindingAndDigest() throws {
        let scene = try pharmacy()
        let canonical = try RoomNeutralSceneGenerator.generate(scene)
        var identifiers = RoomOpeningMaterialBindings.canonical.identifiers
        identifiers[.leaf] = "mat.opening.frame"
        let rebound = RoomOpeningMaterialBindings(identifiers: identifiers)
        let first = try RoomNeutralSceneGenerator.generate(scene, openingMaterials: rebound)
        let second = try RoomNeutralSceneGenerator.generate(scene, openingMaterials: rebound)

        XCTAssertEqual(first, second, "repeated rebinding is deterministic")
        XCTAssertEqual(first.digest, second.digest)
        XCTAssertNotEqual(first.digest, canonical.digest, "the digest records the material binding")
        XCTAssertEqual(first.nodes, canonical.nodes)
        XCTAssertEqual(first.meshes.map(\.mesh), canonical.meshes.map(\.mesh), "geometry, UV0, and tangents are unchanged")
        XCTAssertEqual(first.meshes.map(\.mesh.digest), canonical.meshes.map(\.mesh.digest))

        var reboundMeshes = 0
        for (changed, original) in zip(first.meshes, canonical.meshes) {
            if changed.kind == .opening(.leaf) {
                reboundMeshes += 1
                XCTAssertEqual(
                    names(changed),
                    Array<String?>(repeating: "mat.opening.frame", count: changed.mesh.submeshes.count),
                    changed.mesh.name
                )
            } else {
                XCTAssertEqual(changed.submeshMaterialIDs, original.submeshMaterialIDs, changed.mesh.name)
            }
        }
        XCTAssertGreaterThan(reboundMeshes, 0, "the pharmacy bay has a door leaf to rebind")
    }

    // MARK: Factory scenes

    func testFactorySceneDeclaresEveryCanonicalOpeningMaterial() throws {
        let scene = try RoomArchitecturalRoomFactory.scene(
            for: .rectangular(widthInches: 144, depthInches: 120, ceilingHeightInches: 108),
            sceneID: "scene.opening-materials"
        )
        let declared = Set(scene.materials.map(\.id))
        for slot in RoomOpeningMaterialSlot.allCases {
            let id = try RoomOpeningMaterialBindings.canonical.materialID(for: slot, declared: declared)
            XCTAssertTrue(declared.contains(id), "\(slot)")
        }
    }
}
