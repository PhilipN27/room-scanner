import Foundation
import RoomScanCore
import XCTest
@testable import RoomScanStudio

/// Procedural finish resolution against a literal design oracle. The oracle rows are typed from the design inventory
/// and the reviewed manifest values; no expected value is read from the manifest under test. Fixtures copy the reviewed
/// manifest and link the bundled resource files, so each mutation changes only the manifest or one named file.
final class ArchVizFinishResolverTests: XCTestCase {
    private static let lvp = "finish.floor.lvp-commercial-light-oak"
    private static let cove = "finish.base.dark-gray-vinyl-cove"
    private static let walkOff = "finish.floor.charcoal-walk-off-mat"
    private static let laminate = "finish.laminate.white-hpl"
    private static let gondolaAlabaster = "finish.fixture.gondola-steel-alabaster-white"
    private static let gondolaCharcoal = "finish.fixture.gondola-steel-matte-charcoal"
    private static let clearGlass = "finish.glass.clear-tempered"
    private static let frostedGlass = "finish.glass.frosted-tempered"
    private static let manifestName = ArchVizResourceCatalog.manifestFileName

    private struct ExpectedFinish {
        let finishID: String
        let albedo: String
        let normal: String?
        let roughness: String?
        let uvScale: [Double]
        let tint: [Double]
        let roughnessFactor: Double
        let metallicFactor: Double
        let transmission: [Double]?
    }

    /// The design inventory in specification order: 20 rows, typed literally.
    private static let oracle: [ExpectedFinish] = [
        ExpectedFinish(finishID: "finish.floor.lvp-commercial-light-oak", albedo: "builtin.floor.lvp-light-oak", normal: "builtin.floor.lvp-light-oak.normal", roughness: "builtin.floor.lvp-light-oak.roughness", uvScale: [1.2192, 1.2192], tint: [1, 1, 1], roughnessFactor: 1, metallicFactor: 0, transmission: nil),
        ExpectedFinish(finishID: "finish.floor.warm-walnut-lvp", albedo: "builtin.floor.lvp-walnut-tone", normal: "builtin.floor.lvp-walnut-tone.normal", roughness: "builtin.floor.lvp-walnut-tone.roughness", uvScale: [1.2192, 1.2192], tint: [1, 1, 1], roughnessFactor: 1, metallicFactor: 0, transmission: nil),
        ExpectedFinish(finishID: "finish.floor.matte-gray-24-porcelain", albedo: "builtin.floor.porcelain-gray-24", normal: "builtin.floor.porcelain-gray-24.normal", roughness: "builtin.floor.porcelain-gray-24.roughness", uvScale: [4.8768, 4.8768], tint: [1, 1, 1], roughnessFactor: 1, metallicFactor: 0, transmission: nil),
        ExpectedFinish(finishID: "finish.floor.terrazzo", albedo: "builtin.floor.terrazzo", normal: "builtin.floor.terrazzo.normal", roughness: "builtin.floor.terrazzo.roughness", uvScale: [1.2192, 1.2192], tint: [1, 1, 1], roughnessFactor: 1, metallicFactor: 0, transmission: nil),
        ExpectedFinish(finishID: "finish.floor.seamless-clinical-epoxy", albedo: "builtin.floor.epoxy-proxy-concrete", normal: "builtin.floor.epoxy-proxy-concrete.normal", roughness: "builtin.floor.epoxy-proxy-concrete.roughness", uvScale: [2.4384, 2.4384], tint: [1, 1, 1], roughnessFactor: 1, metallicFactor: 0, transmission: nil),
        ExpectedFinish(finishID: "finish.floor.charcoal-walk-off-mat", albedo: "builtin.floor.walkoff-mat", normal: "builtin.floor.walkoff-mat.normal", roughness: "builtin.floor.walkoff-mat.roughness", uvScale: [0.9144, 0.9144], tint: [0.75, 0.75, 0.76], roughnessFactor: 1, metallicFactor: 0, transmission: nil),
        ExpectedFinish(finishID: "finish.base.dark-gray-vinyl-cove", albedo: "builtin.vinyl.cove", normal: nil, roughness: nil, uvScale: [0.9144, 0.9144], tint: [1, 1, 1], roughnessFactor: 0.8, metallicFactor: 0, transmission: nil),
        ExpectedFinish(finishID: "finish.wall.matte-pure-white-lrv85", albedo: "builtin.paint.white", normal: "builtin.paint.white.normal", roughness: "builtin.paint.white.roughness", uvScale: [1.2192, 1.2192], tint: [1, 1, 1], roughnessFactor: 1, metallicFactor: 0, transmission: nil),
        ExpectedFinish(finishID: "finish.wall.warm-greige-eggshell", albedo: "builtin.paint.greige", normal: "builtin.paint.greige.normal", roughness: "builtin.paint.greige.roughness", uvScale: [1.2192, 1.2192], tint: [0.9, 0.86, 0.8], roughnessFactor: 1, metallicFactor: 0, transmission: nil),
        ExpectedFinish(finishID: "finish.wall.clinical-sage-teal-accent", albedo: "builtin.paint.sage-teal", normal: "builtin.paint.sage-teal.normal", roughness: "builtin.paint.sage-teal.roughness", uvScale: [1.2192, 1.2192], tint: [0.6, 0.76, 0.7], roughnessFactor: 1, metallicFactor: 0, transmission: nil),
        ExpectedFinish(finishID: "finish.ceiling.fissured-2x4-act-tile", albedo: "builtin.ceiling.fissured-2x4", normal: "builtin.ceiling.fissured-2x4.normal", roughness: "builtin.ceiling.fissured-2x4.roughness", uvScale: [3.6576, 7.3152], tint: [1, 1, 1], roughnessFactor: 1, metallicFactor: 0, transmission: nil),
        ExpectedFinish(finishID: "finish.metal.brushed-aluminum-grid", albedo: "builtin.metal.frame", normal: "builtin.metal.frame.normal", roughness: "builtin.metal.frame.roughness", uvScale: [1.2192, 1.2192], tint: [1, 1, 1], roughnessFactor: 1, metallicFactor: 1, transmission: nil),
        ExpectedFinish(finishID: "finish.laminate.white-hpl", albedo: "builtin.laminate.counter", normal: "builtin.laminate.counter.normal", roughness: "builtin.laminate.counter.roughness", uvScale: [1.2192, 1.2192], tint: [1, 1, 1], roughnessFactor: 1, metallicFactor: 0, transmission: nil),
        ExpectedFinish(finishID: "finish.millwork.natural-maple", albedo: "builtin.wood.maple", normal: "builtin.wood.maple.normal", roughness: "builtin.wood.maple.roughness", uvScale: [1.2192, 1.2192], tint: [1, 1, 1], roughnessFactor: 1, metallicFactor: 0, transmission: nil),
        ExpectedFinish(finishID: "finish.countertop.quartz-solid-surface", albedo: "builtin.countertop.quartz-proxy-marble", normal: "builtin.countertop.quartz-proxy-marble.normal", roughness: "builtin.countertop.quartz-proxy-marble.roughness", uvScale: [1.2192, 1.2192], tint: [1, 1, 1], roughnessFactor: 1, metallicFactor: 0, transmission: nil),
        ExpectedFinish(finishID: "finish.metal.brushed-304-stainless", albedo: "builtin.metal.satin", normal: "builtin.metal.satin.normal", roughness: "builtin.metal.satin.roughness", uvScale: [1.2192, 1.2192], tint: [1, 1, 1], roughnessFactor: 1, metallicFactor: 1, transmission: nil),
        ExpectedFinish(finishID: "finish.fixture.gondola-steel-alabaster-white", albedo: "builtin.fixture.gondola-steel", normal: "builtin.fixture.gondola-steel.normal", roughness: "builtin.fixture.gondola-steel.roughness", uvScale: [1.2192, 1.2192], tint: [0.94, 0.93, 0.9], roughnessFactor: 1, metallicFactor: 0, transmission: nil),
        ExpectedFinish(finishID: "finish.fixture.gondola-steel-matte-charcoal", albedo: "builtin.fixture.gondola-steel", normal: "builtin.fixture.gondola-steel.normal", roughness: "builtin.fixture.gondola-steel.roughness", uvScale: [1.2192, 1.2192], tint: [0.17, 0.18, 0.19], roughnessFactor: 1, metallicFactor: 0, transmission: nil),
        ExpectedFinish(finishID: "finish.glass.clear-tempered", albedo: "builtin.glass.clear", normal: nil, roughness: nil, uvScale: [1.2192, 1.2192], tint: [1, 1, 1], roughnessFactor: 0, metallicFactor: 0, transmission: [1.52, 1, 0]),
        ExpectedFinish(finishID: "finish.glass.frosted-tempered", albedo: "builtin.glass.frosted", normal: nil, roughness: nil, uvScale: [1.2192, 1.2192], tint: [0.96, 0.97, 0.98], roughnessFactor: 0.35, metallicFactor: 0, transmission: [1.52, 1, 0.35]),
    ]

    // MARK: Literal oracle and shared-byte variants

    func testEveryManifestFinishResolvesToTheLiteralDesignOracle() throws {
        let resolved = try ArchVizFinishResolver(catalog: makeCatalog()).resolveAll()
        XCTAssertEqual(resolved.map(\.finishID), Self.oracle.map(\.finishID))
        for (actual, expected) in zip(resolved, Self.oracle) {
            let id = expected.finishID
            XCTAssertEqual(actual.albedo.resourceID, expected.albedo, id)
            XCTAssertEqual(actual.normal?.resourceID, expected.normal, id)
            XCTAssertEqual(actual.roughness?.resourceID, expected.roughness, id)
            XCTAssertEqual(actual.uvScaleMeters.width, expected.uvScale[0], id)
            XCTAssertEqual(actual.uvScaleMeters.height, expected.uvScale[1], id)
            XCTAssertEqual(actual.baseColorTint, ArchVizTint(red: expected.tint[0], green: expected.tint[1], blue: expected.tint[2]), id)
            XCTAssertEqual(actual.roughnessFactor, expected.roughnessFactor, id)
            XCTAssertEqual(actual.metallicFactor, expected.metallicFactor, id)
            XCTAssertEqual(actual.transmission.map { [$0.indexOfRefraction, $0.amount, $0.roughness] }, expected.transmission, id)
        }
    }

    func testGondolaVariantsShareOneAlbedoButResolveTheirOwnTints() throws {
        let resolver = try ArchVizFinishResolver(catalog: makeCatalog())
        let alabaster = try resolver.resolve(finishID: Self.gondolaAlabaster)
        let charcoal = try resolver.resolve(finishID: Self.gondolaCharcoal)
        XCTAssertEqual(alabaster.albedo, charcoal.albedo)
        XCTAssertEqual(alabaster.albedo.resourceID, "builtin.fixture.gondola-steel")
        XCTAssertEqual(alabaster.baseColorTint, ArchVizTint(red: 0.94, green: 0.93, blue: 0.9))
        XCTAssertEqual(charcoal.baseColorTint, ArchVizTint(red: 0.17, green: 0.18, blue: 0.19))
        XCTAssertNotEqual(alabaster, charcoal)
    }

    func testClearAndFrostedGlassResolveTheirTransmissionAndShareLaminateBytes() throws {
        let resolver = try ArchVizFinishResolver(catalog: makeCatalog())
        let clear = try resolver.resolve(finishID: Self.clearGlass)
        let frosted = try resolver.resolve(finishID: Self.frostedGlass)
        let laminate = try resolver.resolve(finishID: Self.laminate)
        XCTAssertEqual(clear.transmission, ArchVizTransmission(indexOfRefraction: 1.52, amount: 1, roughness: 0))
        XCTAssertEqual(clear.roughnessFactor, 0)
        XCTAssertEqual(frosted.transmission, ArchVizTransmission(indexOfRefraction: 1.52, amount: 1, roughness: 0.35))
        XCTAssertEqual(frosted.roughnessFactor, 0.35)
        XCTAssertEqual(clear.albedo.sha256, laminate.albedo.sha256, "clear glass shares laminate bytes")
        XCTAssertEqual(frosted.albedo.sha256, laminate.albedo.sha256, "frosted glass shares laminate bytes")
        XCTAssertNotEqual(clear.albedo.resourceID, frosted.albedo.resourceID)
        XCTAssertNotEqual(clear.transmission, frosted.transmission)
    }

    func testWalkOffMatAndCoveBaseShareBytesButResolveDistinctTintAndRoughness() throws {
        let resolver = try ArchVizFinishResolver(catalog: makeCatalog())
        let walkOff = try resolver.resolve(finishID: Self.walkOff)
        let cove = try resolver.resolve(finishID: Self.cove)
        XCTAssertEqual(walkOff.albedo.sha256, cove.albedo.sha256, "walk-off and cove share bytes")
        XCTAssertEqual(walkOff.baseColorTint, ArchVizTint(red: 0.75, green: 0.75, blue: 0.76))
        XCTAssertEqual(walkOff.roughnessFactor, 1)
        XCTAssertNotNil(walkOff.normal)
        XCTAssertEqual(cove.baseColorTint, ArchVizTint(red: 1, green: 1, blue: 1))
        XCTAssertEqual(cove.roughnessFactor, 0.8)
        XCTAssertNil(cove.normal)
        XCTAssertNil(cove.roughness)
        XCTAssertNil(cove.transmission)
    }

    func testEveryResolvedFinishHasADistinctProceduralSignature() throws {
        let resolved = try ArchVizFinishResolver(catalog: makeCatalog()).resolveAll()
        let signatures = resolved.map { finish in
            [
                finish.albedo.resourceID,
                finish.normal?.resourceID ?? "-",
                finish.roughness?.resourceID ?? "-",
                String(describing: finish.uvScaleMeters),
                String(describing: finish.baseColorTint),
                String(finish.roughnessFactor),
                String(finish.metallicFactor),
                String(describing: finish.transmission),
            ].joined(separator: "|")
        }
        XCTAssertEqual(Set(signatures).count, 20, "each finish keeps its own procedural values")
    }

    // MARK: Decoding fails closed

    func testOmittedRequiredFieldsFailDecodingWithoutDefaults() throws {
        let required = [
            "category", "matchKind", "matchNote", "uvScaleMeters", "baseColorTint",
            "roughnessFactor", "metallicFactor", "transmission", "normalResourceID", "roughnessResourceID",
        ]
        for key in required {
            let data = try manifestData(editing: Self.lvp) { $0[key] = nil }
            try assertManifestRejected(data, "lvp omits \(key)")
        }
        for key in ["normalResourceID", "roughnessResourceID"] {
            let data = try manifestData(editing: Self.cove) { $0[key] = nil }
            try assertManifestRejected(data, "cove omits \(key)")
        }
    }

    func testTintMustHaveExactlyThreeChannels() throws {
        let tints: [[Double]] = [[1, 1], [1, 1, 1, 1], []]
        for tint in tints {
            let data = try manifestData(editing: Self.gondolaCharcoal) { $0["baseColorTint"] = tint }
            try assertManifestRejected(data, "tint with \(tint.count) channels")
        }
    }

    func testTransmissionFollowsTheDeclaredCategory() throws {
        // Glass is declared transmissive: null fails resolution, and an incomplete record fails decoding.
        let nullGlass = try manifestData(editing: Self.clearGlass) { $0["transmission"] = NSNull() }
        try assertManifestResolutionFails(nullGlass, finishID: Self.clearGlass, .missingTransmission(finishID: Self.clearGlass))
        for key in ["indexOfRefraction", "amount", "roughness"] {
            let data = try manifestData(editing: Self.clearGlass) { finish in
                var transmission = finish["transmission"] as? [String: Any] ?? [:]
                transmission[key] = nil
                finish["transmission"] = transmission
            }
            try assertManifestRejected(data, "glass transmission omits \(key)")
        }
        // Opaque categories declare no transmission, so a complete object there is unexpected.
        let opaque = try manifestData(editing: Self.lvp) {
            $0["transmission"] = ["indexOfRefraction": 1.5, "amount": 0.5, "roughness": 0.2]
        }
        try assertManifestResolutionFails(opaque, finishID: Self.lvp, .unexpectedTransmission(finishID: Self.lvp))
        let inMemory = copy(try finishRecord(Self.lvp), transmission: ArchVizTransmission(indexOfRefraction: 1.5, amount: 0.5, roughness: 0.2))
        try assertResolutionFails(inMemory, .unexpectedTransmission(finishID: Self.lvp))
    }

    // MARK: Resolver domains

    func testNonfiniteAndOutOfRangeParametersFailResolution() throws {
        let lvpBase = try finishRecord(Self.lvp)
        let glassBase = try finishRecord(Self.clearGlass)
        for value in [Double.nan, .infinity, -.infinity, -0.1, 1.1] {
            try assertResolutionFails(copy(lvpBase, roughnessFactor: value), .invalidParameter(finishID: Self.lvp, field: "roughnessFactor"))
            try assertResolutionFails(copy(lvpBase, metallicFactor: value), .invalidParameter(finishID: Self.lvp, field: "metallicFactor"))
        }
        let tints: [(ArchVizTint, String)] = [
            (ArchVizTint(red: .nan, green: 1, blue: 1), "baseColorTint.red"),
            (ArchVizTint(red: 1, green: 1.2, blue: 1), "baseColorTint.green"),
            (ArchVizTint(red: 1, green: 1, blue: -0.01), "baseColorTint.blue"),
        ]
        for (tint, field) in tints {
            try assertResolutionFails(copy(lvpBase, tint: tint), .invalidParameter(finishID: Self.lvp, field: field))
        }
        for ior in [Double.nan, 0.99, 3.01] {
            let transmission = ArchVizTransmission(indexOfRefraction: ior, amount: 1, roughness: 0)
            try assertResolutionFails(copy(glassBase, transmission: transmission), .invalidParameter(finishID: Self.clearGlass, field: "transmission.indexOfRefraction"))
        }
        for amount in [Double.nan, -0.1, 1.1] {
            let transmission = ArchVizTransmission(indexOfRefraction: 1.52, amount: amount, roughness: 0)
            try assertResolutionFails(copy(glassBase, transmission: transmission), .invalidParameter(finishID: Self.clearGlass, field: "transmission.amount"))
        }
        for roughness in [Double.nan, 1.2] {
            let transmission = ArchVizTransmission(indexOfRefraction: 1.52, amount: 1, roughness: roughness)
            try assertResolutionFails(copy(glassBase, transmission: transmission), .invalidParameter(finishID: Self.clearGlass, field: "transmission.roughness"))
        }
        // Inclusive boundaries of every domain resolve.
        XCTAssertNoThrow(try ArchVizFinishResolver.resolve(copy(lvpBase, roughnessFactor: 0, metallicFactor: 1), catalog: makeCatalog()))
        XCTAssertNoThrow(try ArchVizFinishResolver.resolve(copy(glassBase, transmission: ArchVizTransmission(indexOfRefraction: 3, amount: 0, roughness: 1)), catalog: makeCatalog()))
        XCTAssertNoThrow(try ArchVizFinishResolver.resolve(copy(glassBase, transmission: ArchVizTransmission(indexOfRefraction: 1, amount: 1, roughness: 0)), catalog: makeCatalog()))
    }

    func testUVScaleMustBePositiveFiniteAndMatchTheAlbedoSize() throws {
        let base = try finishRecord(Self.lvp)
        try assertResolutionFails(copy(base, uvScale: ArchVizUVScale(width: 0, height: 1.2192)), .invalidParameter(finishID: Self.lvp, field: "uvScaleMeters.width"))
        try assertResolutionFails(copy(base, uvScale: ArchVizUVScale(width: 1.2192, height: .nan)), .invalidParameter(finishID: Self.lvp, field: "uvScaleMeters.height"))
        try assertResolutionFails(copy(base, uvScale: ArchVizUVScale(width: 1, height: 1.2192)), .uvScaleMismatch(finishID: Self.lvp))
    }

    // MARK: Map references and bytes

    func testUnknownAndWrongRoleMapReferencesFail() throws {
        let unknownAlbedo = try manifestData(editing: Self.lvp) { $0["albedoResourceID"] = "builtin.floor.unbundled" }
        try assertManifestResolutionFails(unknownAlbedo, finishID: Self.lvp, .unknownMapResource(finishID: Self.lvp, resourceID: "builtin.floor.unbundled"))
        let unknownRoughness = try manifestData(editing: Self.lvp) { $0["roughnessResourceID"] = "builtin.floor.lvp-light-oak.unbundled" }
        try assertManifestResolutionFails(unknownRoughness, finishID: Self.lvp, .unknownMapResource(finishID: Self.lvp, resourceID: "builtin.floor.lvp-light-oak.unbundled"))
        let albedoAsNormal = try manifestData(editing: Self.lvp) { $0["normalResourceID"] = "builtin.floor.lvp-light-oak" }
        try assertManifestResolutionFails(albedoAsNormal, finishID: Self.lvp, .mapRoleMismatch(finishID: Self.lvp, resourceID: "builtin.floor.lvp-light-oak", expectedRole: "normal", actualRole: "albedo"))
        let normalAsAlbedo = try manifestData(editing: Self.lvp) { $0["albedoResourceID"] = "builtin.floor.lvp-light-oak.normal" }
        try assertManifestResolutionFails(normalAsAlbedo, finishID: Self.lvp, .mapRoleMismatch(finishID: Self.lvp, resourceID: "builtin.floor.lvp-light-oak.normal", expectedRole: "albedo", actualRole: "normal"))
    }

    func testMissingOrAlteredMapBytesFailResolution() throws {
        let albedoID = "builtin.floor.lvp-light-oak"
        let record = try makeCatalog().record(for: albedoID)
        let missing = try makeFixture(manifest: bundledManifestData(), omitting: [albedoID])
        XCTAssertThrowsError(try ArchVizFinishResolver(catalog: catalog(in: missing)).resolve(finishID: Self.lvp)) { error in
            XCTAssertEqual(
                error as? ArchVizFinishResolutionError,
                .mapUnavailable(finishID: Self.lvp, resourceID: albedoID, reason: .missingFile(id: albedoID))
            )
        }
        var altered = try Data(contentsOf: bundledResourceURL(record.file))
        altered[altered.count / 2] ^= 0xFF
        let damaged = try makeFixture(manifest: bundledManifestData(), replacing: [albedoID: altered])
        XCTAssertThrowsError(try ArchVizFinishResolver(catalog: catalog(in: damaged)).resolve(finishID: Self.lvp)) { error in
            XCTAssertEqual(
                error as? ArchVizFinishResolutionError,
                .mapUnavailable(finishID: Self.lvp, resourceID: albedoID, reason: .digestMismatch(id: albedoID))
            )
        }
    }

    // MARK: Identity and restoration

    func testFinishIdentityMustBeNonEmptyUniqueAndKnown() throws {
        let duplicated = try manifestData { finishes in
            let index = try XCTUnwrap(finishes.firstIndex { $0["finishID"] as? String == Self.lvp })
            finishes.append(finishes[index])
        }
        XCTAssertThrowsError(try ArchVizFinishResolver(catalog: catalog(in: makeFixture(manifest: duplicated)))) { error in
            XCTAssertEqual(error as? ArchVizFinishResolutionError, .duplicateFinishID(Self.lvp))
        }
        let emptied = try manifestData(editing: Self.lvp) { $0["finishID"] = "" }
        XCTAssertThrowsError(try ArchVizFinishResolver(catalog: catalog(in: makeFixture(manifest: emptied)))) { error in
            XCTAssertEqual(error as? ArchVizFinishResolutionError, .invalidFinishIdentity)
        }
        let resolver = try ArchVizFinishResolver(catalog: makeCatalog())
        XCTAssertThrowsError(try resolver.resolve(finishID: "finish.unknown")) { error in
            XCTAssertEqual(error as? ArchVizFinishResolutionError, .unknownFinish("finish.unknown"))
        }
    }

    func testExactRestorationResolvesEveryFinishAgain() throws {
        let original = try bundledManifestData()
        let baseline = try ArchVizFinishResolver(catalog: makeCatalog()).resolveAll()
        let mutations = try [
            manifestData(editing: Self.lvp) { $0["roughnessFactor"] = nil },
            manifestData(editing: Self.clearGlass) { $0["transmission"] = NSNull() },
        ]
        for mutated in mutations {
            XCTAssertNotEqual(mutated, original)
            XCTAssertThrowsError(try resolveAll(manifest: mutated))
        }
        let restored = try makeFixture(manifest: original)
        XCTAssertEqual(try Data(contentsOf: restored.appendingPathComponent(Self.manifestName)), original)
        XCTAssertEqual(try ArchVizFinishResolver(catalog: catalog(in: restored)).resolveAll(), baseline)
    }

    // MARK: Helpers

    private func makeCatalog() throws -> ArchVizResourceCatalog {
        try ArchVizResourceCatalog(bundle: Bundle(for: ArchVizResourceCatalog.self))
    }

    private func bundledResourceURL(_ file: String) throws -> URL {
        try XCTUnwrap(Bundle(for: ArchVizResourceCatalog.self).resourceURL?.appendingPathComponent(file))
    }

    private func bundledManifestData() throws -> Data {
        try Data(contentsOf: bundledResourceURL(Self.manifestName))
    }

    /// The reviewed manifest with its `finishes` array edited by `transform`. Other keys keep their values.
    private func manifestData(_ transform: (inout [[String: Any]]) throws -> Void) throws -> Data {
        var root = try XCTUnwrap(JSONSerialization.jsonObject(with: bundledManifestData()) as? [String: Any])
        var finishes = try XCTUnwrap(root["finishes"] as? [[String: Any]])
        try transform(&finishes)
        root["finishes"] = finishes
        return try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
    }

    /// The reviewed manifest with the keys of one finish edited.
    private func manifestData(editing finishID: String, _ change: (inout [String: Any]) -> Void) throws -> Data {
        try manifestData { finishes in
            let index = try XCTUnwrap(finishes.firstIndex { $0["finishID"] as? String == finishID })
            change(&finishes[index])
        }
    }

    /// A temporary directory with the given manifest and a link to every bundled resource file, except `omitted`.
    /// Files named in `replacing` hold the replacement bytes instead of the bundled ones.
    private func makeFixture(
        manifest: Data,
        omitting omitted: Set<String> = [],
        replacing replacements: [String: Data] = [:]
    ) throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "ArchVizFinishResolver-\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        // Resources can share one file, such as the laminate bytes behind clear and frosted glass, so each file is
        // written once. A file is omitted only when every resource that names it is omitted.
        let resources = try makeCatalog().manifest.resources
        for file in Set(resources.map(\.file)).sorted() {
            let users = resources.filter { $0.file == file }
            guard users.contains(where: { !omitted.contains($0.id) }) else { continue }
            let target = directory.appendingPathComponent(file, isDirectory: false)
            if let replacement = users.lazy.compactMap({ replacements[$0.id] }).first {
                try replacement.write(to: target)
            } else {
                try FileManager.default.createSymbolicLink(at: target, withDestinationURL: try bundledResourceURL(file))
            }
        }
        try manifest.write(to: directory.appendingPathComponent(Self.manifestName, isDirectory: false))
        return directory
    }

    private func catalog(in directory: URL) throws -> ArchVizResourceCatalog {
        try ArchVizResourceCatalog(manifestURL: directory.appendingPathComponent(Self.manifestName, isDirectory: false))
    }

    private func resolveAll(manifest: Data) throws -> [ArchVizResolvedFinish] {
        try ArchVizFinishResolver(catalog: catalog(in: makeFixture(manifest: manifest))).resolveAll()
    }

    private func finishRecord(_ finishID: String) throws -> ArchVizFinishRecord {
        try XCTUnwrap(makeCatalog().manifest.finishes.first { $0.finishID == finishID })
    }

    /// A copy of `base` with the named fields replaced. Values that JSON cannot carry, such as NaN, come through here.
    private func copy(
        _ base: ArchVizFinishRecord,
        uvScale: ArchVizUVScale? = nil,
        tint: ArchVizTint? = nil,
        roughnessFactor: Double? = nil,
        metallicFactor: Double? = nil,
        transmission: ArchVizTransmission? = nil
    ) -> ArchVizFinishRecord {
        ArchVizFinishRecord(
            finishID: base.finishID,
            displayName: base.displayName,
            category: base.category,
            albedoResourceID: base.albedoResourceID,
            normalResourceID: base.normalResourceID,
            roughnessResourceID: base.roughnessResourceID,
            matchKind: base.matchKind,
            matchNote: base.matchNote,
            uvScaleMeters: uvScale ?? base.uvScaleMeters,
            baseColorTint: tint ?? base.baseColorTint,
            roughnessFactor: roughnessFactor ?? base.roughnessFactor,
            metallicFactor: metallicFactor ?? base.metallicFactor,
            transmission: transmission ?? base.transmission
        )
    }

    private func assertManifestRejected(_ manifest: Data, _ label: String, file: StaticString = #filePath, line: UInt = #line) throws {
        XCTAssertThrowsError(try catalog(in: makeFixture(manifest: manifest)), label, file: file, line: line) { error in
            XCTAssertEqual(
                error as? ArchVizResourceError,
                ArchVizResourceError.manifestUnreadable(reason: "the manifest does not match the reviewed schema"),
                label,
                file: file,
                line: line
            )
        }
    }

    private func assertManifestResolutionFails(
        _ manifest: Data,
        finishID: String,
        _ expected: ArchVizFinishResolutionError,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let resolver = try ArchVizFinishResolver(catalog: catalog(in: makeFixture(manifest: manifest)))
        XCTAssertThrowsError(try resolver.resolve(finishID: finishID), file: file, line: line) { error in
            XCTAssertEqual(error as? ArchVizFinishResolutionError, expected, file: file, line: line)
        }
    }

    private func assertResolutionFails(
        _ record: ArchVizFinishRecord,
        _ expected: ArchVizFinishResolutionError,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let catalog = try makeCatalog()
        XCTAssertThrowsError(try ArchVizFinishResolver.resolve(record, catalog: catalog), file: file, line: line) { error in
            XCTAssertEqual(error as? ArchVizFinishResolutionError, expected, file: file, line: line)
        }
    }
}
