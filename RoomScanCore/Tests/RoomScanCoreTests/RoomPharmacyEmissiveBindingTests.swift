import Foundation
import XCTest
@testable import RoomScanCore

/// Emissive and transmissive slot bindings in the composed scene (B14, VAL-MESH-012 and VAL-MESH-013).
///
/// The refrigerator LED and the compounding task strip each bind to a catalog slot of their own. These tests read the
/// material ID that the neutral generator attaches to every submesh, resolve that ID against the scene's PBR table, and
/// compare the resolved finish with the finish the slot requires. The expected material comes from the placed fixture's
/// assignment, not from the generator's slot mapping. No renderer is involved.
final class RoomPharmacyEmissiveBindingTests: XCTestCase {
    typealias Slot = RoomPharmacyMaterialSlot
    typealias Assembly = RoomPharmacyAssemblyTestSupport

    /// The finish a resolved PBR material has. Emission wins over transmission, and only fully opaque surfaces are opaque.
    private enum Finish: String, Equatable {
        case opaque, transmissive, emissive, other
    }

    /// The finish each refrigerator slot must resolve to. Shelves, the temperature display, and the cabinet stay opaque.
    private static let refrigeratorFinishes: [Slot: Finish] = [
        .body: .opaque,
        .interior: .opaque,
        .handle: .opaque,
        .glass: .transmissive,
        .ledGlow: .emissive,
    ]

    /// The finish each compounding slot must resolve to. The hood enclosure and counter stay opaque.
    private static let compoundingFinishes: [Slot: Finish] = [
        .counterTop: .opaque,
        .hood: .opaque,
        .hardware: .opaque,
        .taskLight: .emissive,
    ]

    /// Scene material IDs. Steel comes from the pharmacy bay palette, and the rest are declared by `palette`.
    private enum Palette {
        static let steel = "mat.metal.steel"
        static let shelf = "mat.test.shelf.opaque"
        static let glass = "mat.test.glass.clear"
        static let led = "mat.test.light.led"
        static let counter = "mat.test.counter.chem"
        static let hood = "mat.test.hood.enclosure"
        static let task = "mat.test.light.task"
    }

    private static let refrigeratorMaterials: [Slot: String] = [
        .body: Palette.steel,
        .glass: Palette.glass,
        .interior: Palette.shelf,
        .handle: Palette.steel,
        .ledGlow: Palette.led,
    ]

    private static let compoundingMaterials: [Slot: String] = [
        .counterTop: Palette.counter,
        .hood: Palette.hood,
        .hardware: Palette.steel,
        .taskLight: Palette.task,
    ]

    // MARK: Builders

    private static func material(
        _ name: String,
        opacity: Double = 1,
        transmission: RoomPBRTransmission = RoomPBRTransmission(indexOfRefraction: 1.5, amount: 0, roughness: 0),
        emission: RoomPBREmission = RoomPBREmission(color: RoomPBRColor(red: 0, green: 0, blue: 0), intensityNits: 0, mapResourceID: nil)
    ) throws -> RoomPBRMaterial {
        RoomPBRMaterial(
            id: try RoomPharmacyFixtureTestSupport.identifier(name),
            displayName: name,
            uvScale: RoomArchitecturalUVScale(widthMeters: 0.6096, heightMeters: 0.6096),
            albedoResourceID: try RoomPharmacyFixtureTestSupport.identifier("cc0.test.emissive-binding"),
            baseColorTint: RoomPBRColor(red: 1, green: 1, blue: 1),
            normal: RoomPBRNormalChannel(strength: 1, mapResourceID: nil),
            roughness: RoomPBRScalarChannel(factor: 0.5, mapResourceID: nil),
            metallic: RoomPBRScalarChannel(factor: 0, mapResourceID: nil),
            opacity: opacity,
            transmission: transmission,
            emission: emission
        )
    }

    /// The declared palette for the slots under test. Each replacement in `replacing` takes the place of the material with
    /// the same ID.
    private static func palette(replacing replacements: [String: RoomPBRMaterial] = [:]) throws -> [RoomPBRMaterial] {
        let glassTransmission = RoomPBRTransmission(indexOfRefraction: 1.52, amount: 0.9, roughness: 0)
        let ledEmission = RoomPBREmission(color: RoomPBRColor(red: 0.9, green: 0.95, blue: 1), intensityNits: 1200, mapResourceID: nil)
        let taskEmission = RoomPBREmission(color: RoomPBRColor(red: 1, green: 1, blue: 0.95), intensityNits: 800, mapResourceID: nil)
        let declared = try [
            material(Palette.shelf),
            material(Palette.glass, transmission: glassTransmission),
            material(Palette.led, emission: ledEmission),
            material(Palette.counter),
            material(Palette.hood),
            material(Palette.task, emission: taskEmission),
        ]
        return declared.map { replacements[$0.id.rawValue] ?? $0 }
    }

    /// The pharmacy bay with the test palette added and `fixtures` placed in it.
    private func composedScene(
        _ fixtures: [RoomPlacedFixture],
        replacing replacements: [String: RoomPBRMaterial] = [:]
    ) throws -> RoomArchitecturalScene {
        let bay = try RoomArchitecturalSceneFixtures.pharmacyBay()
        return try RoomArchitecturalScene(
            sceneID: bay.sceneID,
            planning: bay.planning,
            materials: bay.materials + Self.palette(replacing: replacements),
            floorNodes: bay.floorNodes,
            walls: bay.walls,
            wallOpenings: bay.wallOpenings,
            slabs: bay.slabs,
            ceilings: bay.ceilings,
            soffits: bay.soffits,
            columns: bay.columns,
            chases: bay.chases,
            underlays: bay.underlays,
            fixtures: fixtures,
            lightingRig: bay.lightingRig,
            savedCameras: bay.savedCameras
        )
    }

    /// Every catalog slot of `id`, each bound to `materials[slot]`.
    private func assignments(_ id: RoomPharmacyFixtureID, _ materials: [Slot: String]) throws -> [RoomPharmacyMaterialAssignment] {
        try RoomPharmacyFixtureCatalog.entry(for: id).materialSlots.map { slot in
            RoomPharmacyMaterialAssignment(slot: slot, materialID: try RoomPharmacyFixtureTestSupport.identifier(materials[slot] ?? Palette.steel))
        }
    }

    private func refrigerator(_ materials: [Slot: String] = refrigeratorMaterials) throws -> RoomPlacedFixture {
        try RoomPlacedFixture(
            id: RoomPharmacyFixtureTestSupport.identifier("fixture.refrigerator.emissive"),
            fixtureID: .rxRefrigerator,
            placement: RoomPharmacyFixtureTestSupport.placement(x: 40, z: 30),
            variant: RoomPharmacyFixtureCatalog.defaultVariant(for: .rxRefrigerator),
            materialAssignments: assignments(.rxRefrigerator, materials)
        )
    }

    private func compounding(_ materials: [Slot: String] = compoundingMaterials) throws -> RoomPlacedFixture {
        try RoomPlacedFixture(
            id: RoomPharmacyFixtureTestSupport.identifier("fixture.compounding.emissive"),
            fixtureID: .rxCompounding,
            placement: RoomPharmacyFixtureTestSupport.placement(x: 60, z: 90),
            variant: RoomPharmacyFixtureCatalog.defaultVariant(for: .rxCompounding),
            materialAssignments: assignments(.rxCompounding, materials)
        )
    }

    /// The same fixture with one slot rebound to `material`.
    private func rebound(_ fixture: RoomPlacedFixture, slot: Slot, to material: String) throws -> RoomPlacedFixture {
        try RoomPlacedFixture(
            id: fixture.id,
            fixtureID: fixture.fixtureID,
            placement: fixture.placement,
            variant: fixture.variant,
            materialAssignments: try fixture.materialAssignments.map { assignment in
                guard assignment.slot == slot else { return assignment }
                return RoomPharmacyMaterialAssignment(slot: slot, materialID: try RoomPharmacyFixtureTestSupport.identifier(material))
            }
        )
    }

    // MARK: Oracle

    private func finish(of material: RoomPBRMaterial) -> Finish {
        if material.emission.intensityNits > 0 { return .emissive }
        if material.transmission.amount > 0 { return .transmissive }
        return material.opacity == 1 ? .opaque : .other
    }

    /// Labeled failures for every part of `fixture` in `output`. Each part's submeshes must carry the material its slot is
    /// assigned, and that material must resolve to the finish the slot requires.
    private func bindingFailures(
        _ fixture: RoomPlacedFixture,
        scene: RoomArchitecturalScene,
        output: RoomNeutralSceneOutput,
        finishes: [Slot: Finish]
    ) throws -> [String] {
        let parts = try RoomPharmacyFixtureAssembly.parts(for: fixture)
        let materials = Dictionary(scene.materials.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var generated: [String: RoomNeutralSceneMesh] = [:]
        var fixtureMeshCount = 0
        for mesh in output.meshes {
            guard case let .fixture(identifier, _) = mesh.kind, identifier == fixture.id else { continue }
            fixtureMeshCount += 1
            generated[mesh.mesh.name] = mesh
        }
        var failures: [String] = []
        if fixtureMeshCount != parts.count {
            failures.append("fixture meshes: \(fixtureMeshCount), expected \(parts.count)")
        }
        for part in parts {
            let name = part.mesh.name
            guard let mesh = generated[name] else {
                failures.append("missing \(name)")
                continue
            }
            guard case let .fixture(_, component) = mesh.kind, component == part.component else {
                failures.append("\(name) carries the wrong component")
                continue
            }
            guard let assignment = fixture.materialAssignments.first(where: { $0.slot == part.materialSlot }) else {
                failures.append("\(name) has no \(part.materialSlot.rawValue) assignment")
                continue
            }
            for submesh in mesh.submeshMaterialIDs where submesh != assignment.materialID {
                failures.append("\(name) submesh is \(submesh?.rawValue ?? "nil"), expected \(assignment.materialID.rawValue)")
            }
            guard let expected = finishes[part.materialSlot] else { continue }
            guard let material = materials[assignment.materialID] else {
                failures.append("\(name) names an undeclared material")
                continue
            }
            let actual = finish(of: material)
            if actual != expected {
                failures.append("\(name) (\(part.materialSlot.rawValue)) resolves to \(actual.rawValue), expected \(expected.rawValue)")
            }
        }
        return failures
    }

    /// The generated submesh material IDs of the fixture meshes that carry `component`.
    private func submeshMaterials(_ output: RoomNeutralSceneOutput, fixture: RoomPlacedFixture, component: RoomPharmacySignatureComponent) -> Set<String> {
        var names = Set<String>()
        for mesh in output.meshes {
            guard case let .fixture(identifier, meshComponent) = mesh.kind, identifier == fixture.id, meshComponent == component else { continue }
            for submesh in mesh.submeshMaterialIDs {
                names.insert(submesh?.rawValue ?? "nil")
            }
        }
        return names
    }

    // MARK: Composed-scene bindings

    func testRefrigeratorLEDResolvesToItsEmissiveMaterialApartFromShelvesAndTheTemperatureDisplay() throws {
        let fridge = try refrigerator()
        let scene = try composedScene([fridge])
        let output = try RoomNeutralSceneGenerator.generate(scene)
        XCTAssertEqual(try bindingFailures(fridge, scene: scene, output: output, finishes: Self.refrigeratorFinishes), [])
        XCTAssertEqual(Assembly.select(try RoomPharmacyFixtureAssembly.parts(for: fridge), component: .interiorLEDGlow, slot: .ledGlow).count, 1)
        XCTAssertEqual(submeshMaterials(output, fixture: fridge, component: .interiorLEDGlow), [Palette.led])
        // The temperature header is painted with the shelf material, and that material never reaches the LED.
        XCTAssertEqual(submeshMaterials(output, fixture: fridge, component: .digitalTempHeader), [Palette.shelf, Palette.steel])
    }

    func testRefrigeratorGlazingResolvesToItsTransmissiveMaterialWithDeclaredValues() throws {
        let fridge = try refrigerator()
        let scene = try composedScene([fridge])
        let output = try RoomNeutralSceneGenerator.generate(scene)
        XCTAssertEqual(try bindingFailures(fridge, scene: scene, output: output, finishes: Self.refrigeratorFinishes), [])
        let glass = try XCTUnwrap(scene.materials.first { $0.id.rawValue == Palette.glass })
        XCTAssertEqual(glass.transmission.amount, 0.9, accuracy: 1e-12)
        XCTAssertEqual(glass.transmission.indexOfRefraction, 1.52, accuracy: 1e-12)
        XCTAssertEqual(glass.emission.intensityNits, 0)
        let glassParts = Assembly.select(try RoomPharmacyFixtureAssembly.parts(for: fridge), component: .glassDoorCabinet, slot: .glass)
        XCTAssertEqual(glassParts.count, 1)
        XCTAssertTrue(submeshMaterials(output, fixture: fridge, component: .glassDoorCabinet).contains(Palette.glass))
    }

    func testCompoundingTaskStripResolvesToItsEmissiveMaterialApartFromTheHoodEnclosure() throws {
        let station = try compounding()
        let scene = try composedScene([station])
        let output = try RoomNeutralSceneGenerator.generate(scene)
        XCTAssertEqual(try bindingFailures(station, scene: scene, output: output, finishes: Self.compoundingFinishes), [])
        XCTAssertEqual(Assembly.select(try RoomPharmacyFixtureAssembly.parts(for: station), component: .taskLightStrip, slot: .taskLight).count, 1)
        XCTAssertEqual(submeshMaterials(output, fixture: station, component: .taskLightStrip), [Palette.task])
        XCTAssertEqual(submeshMaterials(output, fixture: station, component: .powderHood), [Palette.hood])
    }

    // MARK: Mutation controls

    /// Shared-slot mutant: the LED or the task strip takes the material of the opaque slot it used to share. The mutated
    /// part must fail its emissive finish, and the fixture with its own slot must pass.
    func testSharedSlotMutantFailsTheEmissiveOracleAndTheControlPasses() throws {
        let cases: [(fixture: RoomPlacedFixture, slot: Slot, previous: String, finishes: [Slot: Finish])] = try [
            (refrigerator(), .ledGlow, Palette.shelf, Self.refrigeratorFinishes),
            (compounding(), .taskLight, Palette.hood, Self.compoundingFinishes),
        ]
        for item in cases {
            let controlScene = try composedScene([item.fixture])
            let control = try RoomNeutralSceneGenerator.generate(controlScene)
            XCTAssertEqual(
                try bindingFailures(item.fixture, scene: controlScene, output: control, finishes: item.finishes),
                [],
                "control \(item.slot.rawValue)"
            )
            let mutant = try rebound(item.fixture, slot: item.slot, to: item.previous)
            let mutantScene = try composedScene([mutant])
            let mutantOutput = try RoomNeutralSceneGenerator.generate(mutantScene)
            let failures = try bindingFailures(mutant, scene: mutantScene, output: mutantOutput, finishes: item.finishes)
            XCTAssertTrue(
                failures.contains { $0.contains("(\(item.slot.rawValue)) resolves to opaque") },
                "shared-slot mutant \(item.slot.rawValue): \(failures)"
            )
        }
    }

    /// Opaque-rebound mutant: the LED or task material keeps its ID but loses its emission, so it is a plain opaque surface.
    /// The part must fail its emissive finish, and the declared emissive palette must pass.
    func testOpaqueReboundMutantFailsTheEmissiveOracleAndTheControlPasses() throws {
        let fridge = try refrigerator()
        let station = try compounding()
        let opaqueLED = try Self.material(Palette.led)
        let opaqueTask = try Self.material(Palette.task)
        let cases: [(fixture: RoomPlacedFixture, id: String, opaque: RoomPBRMaterial, finishes: [Slot: Finish], slot: Slot)] = [
            (fridge, Palette.led, opaqueLED, Self.refrigeratorFinishes, .ledGlow),
            (station, Palette.task, opaqueTask, Self.compoundingFinishes, .taskLight),
        ]
        for item in cases {
            let controlScene = try composedScene([item.fixture])
            let control = try RoomNeutralSceneGenerator.generate(controlScene)
            XCTAssertEqual(
                try bindingFailures(item.fixture, scene: controlScene, output: control, finishes: item.finishes),
                [],
                "control \(item.id)"
            )
            let mutantScene = try composedScene([item.fixture], replacing: [item.id: item.opaque])
            let mutantOutput = try RoomNeutralSceneGenerator.generate(mutantScene)
            let failures = try bindingFailures(item.fixture, scene: mutantScene, output: mutantOutput, finishes: item.finishes)
            XCTAssertTrue(
                failures.contains { $0.contains("(\(item.slot.rawValue)) resolves to opaque, expected emissive") },
                "opaque-rebound mutant \(item.id): \(failures)"
            )
        }
    }

    // MARK: Saved fixtures written before the slots existed

    /// The encoded fixture with every assignment for `slot` removed, which is how a document saved before the slot existed reads.
    private func legacyDocument(_ fixture: RoomPlacedFixture, dropping slot: Slot) throws -> Data {
        try mutateDocument(try RoomPharmacyFixtureTestSupport.encodeJSON(fixture)) { object in
            let assignments = try XCTUnwrap(object["materialAssignments"] as? [[String: Any]])
            object["materialAssignments"] = assignments.filter { ($0["slot"] as? String) != slot.rawValue }
        }
    }

    func testLegacyRefrigeratorWithoutAnLEDSlotDecodesWithTheInteriorMaterial() throws {
        typealias Support = RoomPharmacyClinicalCompatibilityTestSupport
        let historical = try Support.sceneData(for: .rxRefrigerator)
        let scene = try RoomArchitecturalSceneCodec.decode(historical)
        let fixture = try XCTUnwrap(scene.fixtures.first)
        XCTAssertEqual(fixture.materialAssignments.map(\.slot), Support.historicalSlots(for: .rxRefrigerator))
        XCTAssertNil(fixture.materialAssignments.first { $0.slot == .ledGlow })
        XCTAssertEqual(try RoomArchitecturalSceneCodec.encode(scene), historical)

        let expected = try XCTUnwrap(fixture.materialAssignments.first { $0.slot == .interior }?.materialID.rawValue)
        let output = try RoomNeutralSceneGenerator.generate(scene)
        XCTAssertEqual(submeshMaterials(output, fixture: fixture, component: .interiorLEDGlow), [expected])
        XCTAssertEqual(fixture.materialAssignments.map(\.slot), Support.historicalSlots(for: .rxRefrigerator))
        XCTAssertEqual(try RoomArchitecturalSceneCodec.encode(scene), historical, "Generation never persists the derived binding.")
    }

    func testLegacyCompoundingWithoutATaskSlotDecodesWithTheHoodMaterial() throws {
        typealias Support = RoomPharmacyClinicalCompatibilityTestSupport
        let historical = try Support.sceneData(for: .rxCompounding)
        let scene = try RoomArchitecturalSceneCodec.decode(historical)
        let fixture = try XCTUnwrap(scene.fixtures.first)
        XCTAssertEqual(fixture.materialAssignments.map(\.slot), Support.historicalSlots(for: .rxCompounding))
        XCTAssertNil(fixture.materialAssignments.first { $0.slot == .taskLight })
        XCTAssertEqual(try RoomArchitecturalSceneCodec.encode(scene), historical)

        let expected = try XCTUnwrap(fixture.materialAssignments.first { $0.slot == .hood }?.materialID.rawValue)
        let output = try RoomNeutralSceneGenerator.generate(scene)
        XCTAssertEqual(submeshMaterials(output, fixture: fixture, component: .taskLightStrip), [expected])
        XCTAssertEqual(fixture.materialAssignments.map(\.slot), Support.historicalSlots(for: .rxCompounding))
        XCTAssertEqual(try RoomArchitecturalSceneCodec.encode(scene), historical, "Generation never persists the derived binding.")
    }

    func testLegacyMigrationKeepsTheDecodedAssignmentOrderValidated() throws {
        var materials = Self.refrigeratorMaterials
        materials[.ledGlow] = Palette.shelf
        let expected = try refrigerator(materials)
        let reversed = try mutateDocument(try RoomPharmacyFixtureTestSupport.encodeJSON(expected)) { object in
            let assignments = try XCTUnwrap(object["materialAssignments"] as? [[String: Any]])
            object["materialAssignments"] = Array(assignments.filter { ($0["slot"] as? String) != "ledGlow" }.reversed())
        }
        XCTAssertThrowsError(try JSONDecoder().decode(RoomPlacedFixture.self, from: reversed)) { error in
            XCTAssertEqual(error as? RoomArchitecturalSceneError, .unsortedCollection(path: "materialAssignments"))
        }
    }

    func testFamilyWithoutAPredecessorStillRejectsAMissingSlot() throws {
        let safe = try RoomPlacedFixture(
            id: RoomPharmacyFixtureTestSupport.identifier("fixture.safe.legacy"),
            fixtureID: .rxSafe,
            placement: RoomPharmacyFixtureTestSupport.placement(x: 40, z: 30),
            variant: RoomPharmacyFixtureCatalog.defaultVariant(for: .rxSafe),
            materialAssignments: assignments(.rxSafe, [:])
        )
        let legacy = try legacyDocument(safe, dropping: .hardware)
        XCTAssertThrowsError(try JSONDecoder().decode(RoomPlacedFixture.self, from: legacy))
    }
}
