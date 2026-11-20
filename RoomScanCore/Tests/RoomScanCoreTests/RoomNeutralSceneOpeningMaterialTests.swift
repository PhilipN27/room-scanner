import Foundation
import XCTest
@testable import RoomScanCore

/// Opening components bind their semantic finish to a declared scene material. These tests pin the canonical
/// finish table, the typed failures for missing, nil, and unknown bindings, and the material-only change path,
/// which may alter a binding and the digest but no geometry.
final class RoomNeutralSceneOpeningMaterialTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures

    private func pharmacy() throws -> RoomArchitecturalScene {
        try Fixtures.pharmacyBay()
    }

    /// One 96-inch wall with a single door of the given frame, declared with the supplied materials.
    private func doorScene(materials: [RoomPBRMaterial], frame: RoomOpeningFrame = .hollowMetal) throws -> RoomArchitecturalScene {
        let door = RoomWallOpeningKind.singleSwingDoor(
            RoomDoorSpecification(
                frame: frame,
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

    /// The finish that a pharmacy opening member draws, or nil for a member the bay does not declare.
    private func expectedFinish(opening: String, member: String) -> String? {
        switch opening {
        case "opening.door.bay-a":
            return member == "leaf-1" ? "mat.opening.leaf.metal" : "mat.opening.frame"
        case "opening.storefront.east":
            return member.hasPrefix("pane") ? "mat.opening.glass" : "mat.opening.frame.storefront"
        case "opening.rx.pickup":
            switch member {
            case "ledge": return "mat.opening.ledge"
            case "glazing": return "mat.opening.glass.security"
            default: return "mat.opening.frame.storefront"
            }
        case "opening.drive-thru":
            return member == "glazing" ? "mat.opening.glass.frosted" : "mat.opening.frame.storefront"
        case "opening.portal":
            return "mat.opening.casing"
        default:
            return nil
        }
    }

    // MARK: Canonical table

    func testCanonicalTableBindsEverySlotToItsDeclaredMaterial() throws {
        let expected: [RoomOpeningMaterialSlot: String] = [
            .frame: "mat.opening.frame",
            .woodFrame: "mat.opening.frame.wood",
            .leaf: "mat.opening.leaf",
            .metalLeaf: "mat.opening.leaf.metal",
            .casing: "mat.opening.casing",
            .glazing: "mat.opening.glass",
            .frostedGlazing: "mat.opening.glass.frosted",
            .securityGlazing: "mat.opening.glass.security",
            .ledge: "mat.opening.ledge",
            .storefrontFrame: "mat.opening.frame.storefront"
        ]
        let records = try RoomOpeningMaterialBindings.canonicalMaterials()
        let declared = Set(records.map(\.id))
        XCTAssertEqual(declared.count, RoomOpeningMaterialSlot.allCases.count, "one material per slot")
        XCTAssertEqual(expected.count, RoomOpeningMaterialSlot.allCases.count)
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

    /// Clear, frosted, and security glass are three records. Each differs from the others in its authored channels.
    func testGlazingRecordsDifferInTheirAuthoredChannels() throws {
        let records = try RoomOpeningMaterialBindings.canonicalMaterials()
        let clear = try XCTUnwrap(records.first { $0.id.rawValue == "mat.opening.glass" })
        let frosted = try XCTUnwrap(records.first { $0.id.rawValue == "mat.opening.glass.frosted" })
        let security = try XCTUnwrap(records.first { $0.id.rawValue == "mat.opening.glass.security" })
        XCTAssertNotEqual(clear, frosted)
        XCTAssertNotEqual(clear, security)
        XCTAssertNotEqual(frosted, security)
        XCTAssertGreaterThan(frosted.roughness.factor, clear.roughness.factor, "frosted glass scatters light")
        XCTAssertLessThan(security.transmission.amount, clear.transmission.amount, "laminate transmits less than clear glass")
    }

    /// Opening components draw the finish their authored semantics name. Frames, leaves, glazing, ledges, and casing
    /// are checked member by member against the pharmacy bay's authored openings.
    func testOpeningFinishesFollowEachAssembliesAuthoredSemantics() throws {
        let scene = try pharmacy()
        let output = try RoomNeutralSceneGenerator.generate(scene)
        let openingIDs = scene.wallOpenings.map(\.id.rawValue)
        var kinds = Set<RoomOpeningComponentKind>()
        var checked = 0
        for entry in output.meshes {
            guard case let .opening(kind) = entry.kind else { continue }
            kinds.insert(kind)
            let name = entry.mesh.name
            let opening = try XCTUnwrap(openingIDs.first { name.hasPrefix($0 + ".") }, name)
            let member = String(name.dropFirst(opening.count + 1))
            let wanted = try XCTUnwrap(expectedFinish(opening: opening, member: member), name)
            XCTAssertEqual(names(entry), Array<String?>(repeating: wanted, count: entry.mesh.submeshes.count), name)
            checked += 1
        }
        XCTAssertEqual(kinds, Set(RoomOpeningComponentKind.allCases), "the pharmacy bay has every opening component kind")
        XCTAssertGreaterThan(checked, 20, "every opening member was checked")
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
        let pharmacyScene = try pharmacy()
        let woodDoor = try doorScene(
            materials: Fixtures.standardMaterials() + RoomArchitecturalMaterialCompatibility.canonicalMaterials(),
            frame: .wood
        )
        let canonical = RoomOpeningMaterialBindings.canonical.identifiers
        let unknownName = "mat.opening.unknown"
        for slot in RoomOpeningMaterialSlot.allCases {
            // The bay has no wood door, so the wood leaf and wood frame slots draw from a scene that has one.
            let scene = [RoomOpeningMaterialSlot.leaf, .woodFrame].contains(slot) ? woodDoor : pharmacyScene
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

    /// A valid custom V1 palette that predates the opening records still generates. Its opening components draw the
    /// canonical defaults, so the output equals the output of a palette that declares them. This is the O04 witness,
    /// which failed before the compatibility path existed.
    func testCustomV1PaletteWithoutOpeningRecordsResolvesToDeclaredDefaults() throws {
        let undeclared = try doorScene(materials: Fixtures.standardMaterials())
        let declared = try doorScene(
            materials: Fixtures.standardMaterials() + RoomArchitecturalMaterialCompatibility.canonicalMaterials()
        )
        let output = try RoomNeutralSceneGenerator.generate(undeclared)
        XCTAssertEqual(output, try RoomNeutralSceneGenerator.generate(declared))
        let leaf = try XCTUnwrap(output.meshes.first { $0.kind == .opening(.leaf) })
        XCTAssertEqual(names(leaf), ["mat.opening.leaf.metal"], "a hollow-metal door draws the metal leaf record")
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

    /// Rebinding only the hollow-metal leaf to the frame material changes that binding and the output digest. Node
    /// names, transforms, geometry, UV0, tangents, indices, and submesh ranges stay identical.
    func testMaterialOnlyRebindingChangesOnlyTheBindingAndDigest() throws {
        let scene = try pharmacy()
        let canonical = try RoomNeutralSceneGenerator.generate(scene)
        var identifiers = RoomOpeningMaterialBindings.canonical.identifiers
        identifiers[.metalLeaf] = "mat.opening.frame"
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

    /// Rebinding the storefront frame slot to the hollow-metal record changes only the storefront frame members. Their
    /// binding and the output digest change, while nodes, geometry, UV0, topology, and every pane keep their bytes.
    func testStorefrontRebindingChangesOnlyTheStorefrontMembers() throws {
        let scene = try pharmacy()
        let canonical = try RoomNeutralSceneGenerator.generate(scene)
        var identifiers = RoomOpeningMaterialBindings.canonical.identifiers
        identifiers[.storefrontFrame] = "mat.opening.frame"
        let rebound = RoomOpeningMaterialBindings(identifiers: identifiers)
        let output = try RoomNeutralSceneGenerator.generate(scene, openingMaterials: rebound)

        XCTAssertNotEqual(output.digest, canonical.digest, "the digest records the storefront binding")
        XCTAssertEqual(output.nodes, canonical.nodes)
        XCTAssertEqual(output.meshes.map(\.kind), canonical.meshes.map(\.kind))
        XCTAssertEqual(output.meshes.map(\.mesh), canonical.meshes.map(\.mesh), "geometry, UV0, topology, and ranges are unchanged")
        XCTAssertEqual(output.meshes.map(\.mesh.digest), canonical.meshes.map(\.mesh.digest))

        var reboundMembers = 0
        for (changed, original) in zip(output.meshes, canonical.meshes) {
            if names(original).contains("mat.opening.frame.storefront") {
                reboundMembers += 1
                XCTAssertEqual(
                    names(changed),
                    Array<String?>(repeating: "mat.opening.frame", count: changed.mesh.submeshes.count),
                    changed.mesh.name
                )
            } else {
                XCTAssertEqual(changed.submeshMaterialIDs, original.submeshMaterialIDs, changed.mesh.name)
            }
        }
        XCTAssertGreaterThan(reboundMembers, 0, "the pharmacy bay has storefront frame members to rebind")
    }

    // MARK: Mixed scene and storefront frames

    /// The finish each member of the mixed scene draws. Hollow-metal, wood, and glass frames keep their own records,
    /// and an aluminum storefront draws the storefront frame record rather than the hollow-metal record.
    private func mixedFinish(opening: String, member: String) -> String? {
        switch opening {
        case "opening.door.hollow":
            return member == "leaf-1" ? "mat.opening.leaf.metal" : "mat.opening.frame"
        case "opening.door.wood":
            return member == "leaf-1" ? "mat.opening.leaf" : "mat.opening.frame.wood"
        case "opening.door.glass":
            return "mat.opening.glass"
        case "opening.storefront":
            return member.hasPrefix("pane") ? "mat.opening.glass" : "mat.opening.frame.storefront"
        default:
            return nil
        }
    }

    /// One 320 in wall carries a hollow-metal door, a wood door, a glass-frame door, and an aluminum storefront. Each
    /// frame member must draw the record its authored semantics name, so no frame collapses to the hollow-metal record.
    func testMixedSceneFramesResolveFromAuthoredSemantics() throws {
        func door(_ frame: RoomOpeningFrame) -> RoomWallOpeningKind {
            .singleSwingDoor(RoomDoorSpecification(
                frame: frame,
                swing: RoomDoorSwing(side: .leftHand, direction: .intoRoom, arcDegrees: 90)
            ))
        }
        let storefront = RoomWallOpeningKind.storefront(RoomStorefrontSpecification(
            frame: .aluminumStorefront,
            glazing: .clear,
            mullionSpacingMeters: try Fixtures.inches(36),
            transomHeightMeters: try Fixtures.inches(72)
        ))
        let scene = try Fixtures.makeScene(
            floorNodes: [try Fixtures.node("node.a", 0, 0), try Fixtures.node("node.b", 320, 0)],
            walls: [try Fixtures.wall("wall.main", from: "node.a", to: "node.b")],
            wallOpenings: [
                try Fixtures.opening("opening.door.hollow", host: "wall.main", offsetInches: 12, widthInches: 36, kind: door(.hollowMetal)),
                try Fixtures.opening("opening.door.wood", host: "wall.main", offsetInches: 60, widthInches: 36, kind: door(.wood)),
                try Fixtures.opening("opening.door.glass", host: "wall.main", offsetInches: 108, widthInches: 36, kind: door(.glass)),
                try Fixtures.opening("opening.storefront", host: "wall.main", offsetInches: 156, widthInches: 96, headInches: 96, kind: storefront)
            ]
        )
        let output = try RoomNeutralSceneGenerator.generate(scene)
        let openingIDs = scene.wallOpenings.map(\.id.rawValue)
        var finishes = Set<String>()
        var checked = 0
        for entry in output.meshes where entry.mesh.name.hasPrefix("opening.") {
            let name = entry.mesh.name
            let opening = try XCTUnwrap(openingIDs.first { name.hasPrefix($0 + ".") }, name)
            let member = String(name.dropFirst(opening.count + 1))
            let wanted = try XCTUnwrap(mixedFinish(opening: opening, member: member), name)
            XCTAssertEqual(names(entry), Array<String?>(repeating: wanted, count: entry.mesh.submeshes.count), name)
            finishes.insert(wanted)
            checked += 1
        }
        XCTAssertEqual(checked, 27, "four doors and a storefront: 4 + 4 + 4 + 15 members")
        XCTAssertEqual(finishes, [
            "mat.opening.frame",
            "mat.opening.leaf.metal",
            "mat.opening.frame.wood",
            "mat.opening.leaf",
            "mat.opening.glass",
            "mat.opening.frame.storefront"
        ])
    }

    /// Every frame member of an aluminum storefront, including its jambs, sill, header, transoms, and mullions, draws
    /// the storefront frame record. Only the glass panes draw glazing, and no storefront member draws the hollow-metal record.
    func testStorefrontFrameMembersDrawTheStorefrontRecordNeverTheHollowMetalRecord() throws {
        let storefront = RoomWallOpeningKind.storefront(RoomStorefrontSpecification(
            frame: .aluminumStorefront,
            glazing: .clear,
            mullionSpacingMeters: try Fixtures.inches(36),
            transomHeightMeters: try Fixtures.inches(72)
        ))
        let scene = try Fixtures.makeScene(
            floorNodes: [try Fixtures.node("node.a", 0, 0), try Fixtures.node("node.b", 144, 0)],
            walls: [try Fixtures.wall("wall.main", from: "node.a", to: "node.b")],
            wallOpenings: [
                try Fixtures.opening("opening.storefront", host: "wall.main", offsetInches: 12, widthInches: 120, headInches: 90, kind: storefront)
            ]
        )
        let output = try RoomNeutralSceneGenerator.generate(scene)
        let members = output.meshes.filter { $0.mesh.name.hasPrefix("opening.storefront.") }
        XCTAssertEqual(members.count, 19, "11 frame members and 8 glass panes")
        var frameMembers = 0
        for entry in members {
            let member = String(entry.mesh.name.dropFirst("opening.storefront.".count))
            if member.hasPrefix("pane") {
                XCTAssertEqual(names(entry), Array<String?>(repeating: "mat.opening.glass", count: entry.mesh.submeshes.count), entry.mesh.name)
            } else {
                frameMembers += 1
                XCTAssertEqual(
                    names(entry),
                    Array<String?>(repeating: "mat.opening.frame.storefront", count: entry.mesh.submeshes.count),
                    entry.mesh.name
                )
                XCTAssertFalse(names(entry).contains("mat.opening.frame"), entry.mesh.name)
            }
        }
        XCTAssertEqual(frameMembers, 11, "two jambs, a sill, a header, three mullions, and four transom segments")
    }

    /// The storefront frame record is a declared canonical record on the bundled metal frame albedo. It adds no texture
    /// bytes and differs from the hollow-metal record by identifier.
    func testStorefrontFrameRecordIsDeclaredOnTheSharedMetalAlbedo() throws {
        let records = try RoomOpeningMaterialBindings.canonicalMaterials()
        let storefront = try XCTUnwrap(records.first { $0.id.rawValue == "mat.opening.frame.storefront" })
        let hollow = try XCTUnwrap(records.first { $0.id.rawValue == "mat.opening.frame" })
        XCTAssertEqual(storefront.albedoResourceID.rawValue, "builtin.metal.frame")
        XCTAssertEqual(storefront.albedoResourceID, hollow.albedoResourceID, "the record reuses the bundled metal albedo")
        XCTAssertNotEqual(storefront.id, hollow.id)
        XCTAssertEqual(storefront.uvScale, hollow.uvScale)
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
