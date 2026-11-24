import CoreGraphics
import Foundation
import ImageIO
import RoomScanCore
import XCTest
@testable import RoomScanStudio

/// Bundled ArchViz CC0 library checks: finish inventory, HDRI identity, and the local decode matrix.
/// Every check reads only the app bundle or temporary copies of it. The single exception is the validation-only host-network
/// canary at the end of the class, which sends one bounded request and never reads resource bytes from it.
final class ArchVizResourceLibraryTests: XCTestCase {
    private static let expectedFinishIDs = [
        "finish.floor.lvp-commercial-light-oak",
        "finish.floor.warm-walnut-lvp",
        "finish.floor.matte-gray-24-porcelain",
        "finish.floor.terrazzo",
        "finish.floor.seamless-clinical-epoxy",
        "finish.floor.charcoal-walk-off-mat",
        "finish.base.dark-gray-vinyl-cove",
        "finish.wall.matte-pure-white-lrv85",
        "finish.wall.warm-greige-eggshell",
        "finish.wall.clinical-sage-teal-accent",
        "finish.ceiling.fissured-2x4-act-tile",
        "finish.metal.brushed-aluminum-grid",
        "finish.laminate.white-hpl",
        "finish.millwork.natural-maple",
        "finish.countertop.quartz-solid-surface",
        "finish.metal.brushed-304-stainless",
        "finish.fixture.gondola-steel-alabaster-white",
        "finish.fixture.gondola-steel-matte-charcoal",
        "finish.glass.clear-tempered",
        "finish.glass.frosted-tempered",
    ]

    /// Resource IDs that RoomScanCore's architectural material factories reference by name.
    private static let coreReferencedResourceIDs = [
        "builtin.paint.white",
        "builtin.metal.satin",
        "builtin.vinyl.cove",
        "builtin.metal.frame",
        "builtin.wood.door",
        "builtin.wood.trim",
        "builtin.glass.clear",
        "builtin.glass.frosted",
        "builtin.laminate.counter",
    ]

    /// The two sheets whose declared repeat is a whole number of measured motifs.
    private static let calibratedSheetIDs = ["builtin.floor.porcelain-gray-24", "builtin.ceiling.fissured-2x4"]
    /// Oracle values from an independent Python/numpy RGBE decoder over the same files.
    private static let hdriOracle: [(id: String, maximum: Float, meanLuminance: Double)] = [
        ("builtin.hdri.morning", 164352.0, 0.7032729660708108),
        ("builtin.hdri.midday-clear", 114432.0, 0.7177460201812691),
        ("builtin.hdri.overcast-soft", 6.703125, 0.8600150270765647),
        ("builtin.hdri.golden-hour", 51.625, 0.6381627445083685),
        ("builtin.hdri.evening-interior-showcase", 82.75, 0.5980906549501058),
    ]

    private func makeCatalog() throws -> ArchVizResourceCatalog {
        try ArchVizResourceCatalog(bundle: Bundle(for: ArchVizResourceCatalog.self))
    }

    private func bundledResourceURL(_ file: String) throws -> URL {
        try XCTUnwrap(Bundle(for: ArchVizResourceCatalog.self).resourceURL?.appendingPathComponent(file))
    }

    /// Creates a temporary directory that holds only a copy of the reviewed manifest.
    private func makeFixtureDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "ArchVizResourceLibrary-\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.copyItem(
            at: bundledResourceURL(ArchVizResourceCatalog.manifestFileName),
            to: directory.appendingPathComponent(ArchVizResourceCatalog.manifestFileName)
        )
        return directory
    }

    func testManifestListsEveryRecordWithCC0LicenseAndVerifiedBytes() throws {
        let catalog = try makeCatalog()
        XCTAssertEqual(catalog.manifest.schemaVersion, 1)
        XCTAssertEqual(catalog.manifest.licenseFile, "CC0-1.0.txt")
        XCTAssertEqual(catalog.manifest.resources.count, 58)
        XCTAssertNoThrow(try bundledResourceURL(catalog.manifest.licenseFile))
        for record in catalog.manifest.resources {
            XCTAssertEqual(record.license.spdx, "CC0-1.0", record.id)
            XCTAssertEqual(record.license.url, "https://creativecommons.org/publicdomain/zero/1.0/", record.id)
            if record.role == "hdri" {
                XCTAssertEqual(record.physicalScale.kind, "environment", record.id)
            } else {
                XCTAssertGreaterThan(record.physicalScale.widthMeters ?? 0, 0, record.id)
                XCTAssertGreaterThan(record.physicalScale.heightMeters ?? 0, 0, record.id)
            }
            XCTAssertNoThrow(try catalog.verifiedData(for: record.id), record.id)
        }
    }

    func testEveryRecordDeclaresItsRoleColorInterpretation() throws {
        let catalog = try makeCatalog()
        let expectedByRole = [
            "albedo": "sRGB",
            "normal": "linear non-color (OpenGL tangent-space normal)",
            "roughness": "linear non-color (roughness)",
            "hdri": "linear HDR radiance",
        ]
        for record in catalog.manifest.resources {
            XCTAssertEqual(
                record.format.colorInterpretation,
                expectedByRole[record.role] ?? "unexpected role \(record.role)",
                record.id
            )
        }
    }

    func testEveryNamedFinishResolvesToBundledChannelsAndPhysicalScale() throws {
        let catalog = try makeCatalog()
        XCTAssertEqual(catalog.manifest.finishes.map(\.finishID), Self.expectedFinishIDs)
        for finish in catalog.manifest.finishes {
            XCTAssertNotEqual(finish.matchKind, "exact", finish.finishID)
            XCTAssertFalse(finish.matchNote.isEmpty, finish.finishID)
            let albedo = try catalog.record(for: finish.albedoResourceID)
            XCTAssertEqual(albedo.role, "albedo", finish.finishID)
            let widthMeters = try XCTUnwrap(albedo.physicalScale.widthMeters, finish.finishID)
            let heightMeters = try XCTUnwrap(albedo.physicalScale.heightMeters, finish.finishID)
            XCTAssertEqual(widthMeters, finish.uvScaleMeters.width, accuracy: 1e-9, finish.finishID)
            XCTAssertEqual(heightMeters, finish.uvScaleMeters.height, accuracy: 1e-9, finish.finishID)
            if let normalID = finish.normalResourceID {
                XCTAssertEqual(try catalog.record(for: normalID).role, "normal", finish.finishID)
            }
            if let roughnessID = finish.roughnessResourceID {
                XCTAssertEqual(try catalog.record(for: roughnessID).role, "roughness", finish.finishID)
            }
        }
    }

    func testCoreReferencedMaterialIDsResolveToBundledRecords() throws {
        let catalog = try makeCatalog()
        for id in Self.coreReferencedResourceIDs {
            XCTAssertNoThrow(try catalog.decodeTexture(for: id), id)
        }
    }

    /// Every record Core can draw: the factory palette, which already carries the canonical ACT grid record, plus the
    /// canonical opening records.
    private func coreRecords() throws -> [RoomPBRMaterial] {
        try RoomArchitecturalRoomFactory.Palette.materials() + RoomOpeningMaterialBindings.canonicalMaterials()
    }

    /// Each Core record declares the physical scale of the bundled albedo that it draws, so generated materials cannot
    /// drift from the catalog.
    func testCoreRecordsMatchCatalogScaleByAlbedoResource() throws {
        let catalog = try makeCatalog()
        let records = try coreRecords()
        XCTAssertEqual(Set(records.map(\.albedoResourceID.rawValue)), Set(Self.coreReferencedResourceIDs))
        for record in records {
            let albedo = try catalog.record(for: record.albedoResourceID.rawValue)
            let widthMeters = try XCTUnwrap(albedo.physicalScale.widthMeters, record.id.rawValue)
            let heightMeters = try XCTUnwrap(albedo.physicalScale.heightMeters, record.id.rawValue)
            XCTAssertEqual(record.uvScale.widthMeters, widthMeters, accuracy: 1e-9, "\(record.id.rawValue) width")
            XCTAssertEqual(record.uvScale.heightMeters, heightMeters, accuracy: 1e-9, "\(record.id.rawValue) height")
        }
    }

    /// The Core repeat table lists the Core resources and both calibrated sheets. Each entry equals its catalog albedo
    /// scale, and only the calibrated sheets declare a measured motif grid.
    func testCoreRepeatTableMatchesEveryListedBundledRecord() throws {
        let catalog = try makeCatalog()
        XCTAssertEqual(
            Set(RoomArchitecturalResourceRepeat.albedoRepeats.keys),
            Set(Self.coreReferencedResourceIDs + Self.calibratedSheetIDs)
        )
        for (resourceID, repeatScale) in RoomArchitecturalResourceRepeat.albedoRepeats {
            let albedo = try catalog.record(for: resourceID)
            XCTAssertEqual(albedo.role, "albedo", resourceID)
            let widthMeters = try XCTUnwrap(albedo.physicalScale.widthMeters, resourceID)
            let heightMeters = try XCTUnwrap(albedo.physicalScale.heightMeters, resourceID)
            XCTAssertEqual(widthMeters, repeatScale.widthMeters, accuracy: 1e-9, resourceID)
            XCTAssertEqual(heightMeters, repeatScale.heightMeters, accuracy: 1e-9, resourceID)
            XCTAssertEqual(albedo.physicalScale.motifGrid != nil, Self.calibratedSheetIDs.contains(resourceID), resourceID)
        }
    }

    /// Normal and roughness channels carry the same physical scale, basis, and motif grid as the albedo they accompany.
    func testEveryChannelSharesItsAlbedoPhysicalScaleAndBasis() throws {
        let catalog = try makeCatalog()
        for finish in catalog.manifest.finishes {
            let albedo = try catalog.record(for: finish.albedoResourceID)
            for channelID in [finish.normalResourceID, finish.roughnessResourceID].compactMap({ $0 }) {
                XCTAssertEqual(
                    try catalog.record(for: channelID).physicalScale,
                    albedo.physicalScale,
                    "\(finish.finishID) \(channelID)"
                )
            }
        }
        for sheetID in Self.calibratedSheetIDs {
            for channelID in [sheetID, sheetID + ".normal", sheetID + ".roughness"] {
                XCTAssertNotNil(try catalog.record(for: channelID).physicalScale.motifGrid, channelID)
            }
        }
    }

    func testEveryTextureDecodesLocallyAtDeclaredDimensionsAndChannels() throws {
        let catalog = try makeCatalog()
        var decodedFiles = Set<String>()
        for record in catalog.manifest.resources where record.role != "hdri" {
            let texture = try catalog.decodeTexture(for: record.id)
            XCTAssertEqual(texture.width, record.format.width, record.id)
            XCTAssertEqual(texture.height, record.format.height, record.id)
            XCTAssertEqual(texture.channelCount, record.format.channels == "gray8" ? 1 : 3, record.id)
            decodedFiles.insert(record.file)
        }
        XCTAssertEqual(decodedFiles.count, 48, "16 texture sets of albedo, normal, and roughness files")
    }

    func testFiveDaylightHDRIsMatchCoreCasesWithDistinctDigestsAndDecode() throws {
        let catalog = try makeCatalog()
        XCTAssertEqual(catalog.manifest.hdris.map(\.hdri), RoomHDRI.allCases.map(\.rawValue))
        var digests = Set<String>()
        for (hdri, expected) in zip(catalog.manifest.hdris, Self.hdriOracle) {
            XCTAssertEqual(hdri.resourceID, expected.id)
            XCTAssertEqual(hdri.resourceID, "builtin.hdri.\(hdri.hdri)")
            digests.insert(try catalog.record(for: hdri.resourceID).sha256)
            let image = try catalog.decodeEnvironment(for: hdri.resourceID)
            XCTAssertEqual(image.width, 2048, hdri.resourceID)
            XCTAssertEqual(image.height, 1024, hdri.resourceID)
            XCTAssertEqual(image.pixels.count, 2048 * 1024 * 3, hdri.resourceID)
            XCTAssertEqual(Double(image.maximumChannel), Double(expected.maximum), accuracy: Double(expected.maximum) * 1e-6)
            XCTAssertEqual(image.meanLuminance, expected.meanLuminance, accuracy: expected.meanLuminance * 1e-6)
        }
        XCTAssertEqual(digests.count, 5, "each daylight HDRI must be a distinct file")
    }

    func testEveningShowcaseHDRIIsReviewedAsExteriorNaturalLightEvening() throws {
        let catalog = try makeCatalog()
        let record = try catalog.record(for: "builtin.hdri.evening-interior-showcase")
        let review = try XCTUnwrap(record.environmentReview)
        XCTAssertEqual(review.category, "exterior-natural-light-evening")
        XCTAssertEqual(review.setting, "outdoor")
        XCTAssertEqual(review.lightSource, "natural")
        XCTAssertTrue(["dusk", "twilight"].contains(review.timeOfDay), review.timeOfDay)
        XCTAssertTrue(review.providerTags.contains("outdoor"))
        XCTAssertTrue(review.providerTags.contains("natural light"))
        for indoorTag in ["indoor", "artificial light", "night"] {
            XCTAssertFalse(review.providerTags.contains(indoorTag), indoorTag)
        }
    }

    /// Makes a valid 8x8 JPEG at run time. It is a substitution payload only; no JPEG ships in the bundle.
    private static func makeJPEGPayload() throws -> Data {
        let context = try XCTUnwrap(CGContext(
            data: nil,
            width: 8,
            height: 8,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        let image = try XCTUnwrap(context.makeImage())
        let encoded = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(encoded, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return encoded as Data
    }

    /// Rewrites the resource records of a fixture manifest, which is the only file a fixture copies.
    private func rewriteFixtureManifest(in directory: URL, _ transform: (inout [[String: Any]]) -> Void) throws {
        let url = directory.appendingPathComponent(ArchVizResourceCatalog.manifestFileName)
        let manifestData = try Data(contentsOf: url)
        var root = try XCTUnwrap(JSONSerialization.jsonObject(with: manifestData) as? [String: Any])
        var resources = try XCTUnwrap(root["resources"] as? [[String: Any]])
        transform(&resources)
        root["resources"] = resources
        let rewritten = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        try rewritten.write(to: url)
    }

    /// Returns a catalog whose file for `resourceID` holds `replacement`, with the manifest size and digest updated to match.
    private func makeCatalogReplacingFile(of resourceID: String, with replacement: Data) throws -> ArchVizResourceCatalog {
        let target = try makeCatalog().record(for: resourceID)
        let fixture = try makeFixtureDirectory()
        try replacement.write(to: fixture.appendingPathComponent(target.file))
        try rewriteFixtureManifest(in: fixture) { resources in
            for index in resources.indices where resources[index]["file"] as? String == target.file {
                resources[index]["byteCount"] = replacement.count
                resources[index]["sha256"] = ArchVizResourceCatalog.sha256Hex(replacement)
            }
        }
        return try ArchVizResourceCatalog(
            manifestURL: fixture.appendingPathComponent(ArchVizResourceCatalog.manifestFileName)
        )
    }

    func testJPEGSubstitutionForPNGSurfaceFailsWithTypedErrorAndNoPlaceholder() throws {
        let id = "builtin.floor.lvp-light-oak"
        let catalog = try makeCatalogReplacingFile(of: id, with: try Self.makeJPEGPayload())
        XCTAssertThrowsError(try catalog.decodeTexture(for: id)) { error in
            XCTAssertEqual(
                error as? ArchVizResourceError,
                ArchVizResourceError.malformedContainer(id: id, reason: "JPEG content is not an approved surface format")
            )
        }
    }

    func testNonPNGPayloadWithoutSignatureFailsWithTypedError() throws {
        let id = "builtin.floor.terrazzo"
        let payload = Data("BM".utf8) + Data(repeating: 0, count: 64)
        let catalog = try makeCatalogReplacingFile(of: id, with: payload)
        XCTAssertThrowsError(try catalog.decodeTexture(for: id)) { error in
            XCTAssertEqual(
                error as? ArchVizResourceError,
                ArchVizResourceError.malformedContainer(id: id, reason: "PNG signature is missing")
            )
        }
    }

    func testJPEGContainerDeclarationFailsWithTypedErrorBeforeAnyRead() throws {
        let id = "builtin.floor.lvp-light-oak"
        let fixture = try makeFixtureDirectory()
        try rewriteFixtureManifest(in: fixture) { resources in
            for index in resources.indices where resources[index]["id"] as? String == id {
                var format = resources[index]["format"] as? [String: Any] ?? [:]
                format["container"] = "jpeg"
                resources[index]["format"] = format
            }
        }
        let catalog = try ArchVizResourceCatalog(
            manifestURL: fixture.appendingPathComponent(ArchVizResourceCatalog.manifestFileName)
        )
        XCTAssertThrowsError(try catalog.decodeTexture(for: id)) { error in
            XCTAssertEqual(
                error as? ArchVizResourceError,
                ArchVizResourceError.malformedContainer(id: id, reason: ArchVizResourceCatalog.surfaceContainerReason)
            )
        }
    }

    func testUnknownResourceFailsWithTypedErrorAndNoPlaceholder() throws {
        let catalog = try makeCatalog()
        XCTAssertThrowsError(try catalog.decodeTexture(for: "builtin.floor.unbundled")) { error in
            XCTAssertEqual(error as? ArchVizResourceError, ArchVizResourceError.unknownResource(id: "builtin.floor.unbundled"))
        }
    }

    func testMissingBundleFileFailsWithoutPlaceholder() throws {
        let fixture = try makeFixtureDirectory()
        let catalog = try ArchVizResourceCatalog(
            manifestURL: fixture.appendingPathComponent(ArchVizResourceCatalog.manifestFileName)
        )
        XCTAssertThrowsError(try catalog.decodeTexture(for: "builtin.floor.lvp-light-oak")) { error in
            XCTAssertEqual(error as? ArchVizResourceError, ArchVizResourceError.missingFile(id: "builtin.floor.lvp-light-oak"))
        }
    }

    func testTruncatedBundleFileFailsWithByteCountError() throws {
        let catalog = try makeCatalog()
        let record = try catalog.record(for: "builtin.floor.lvp-light-oak")
        let fixture = try makeFixtureDirectory()
        let original = try Data(contentsOf: bundledResourceURL(record.file))
        try original.prefix(original.count / 2).write(to: fixture.appendingPathComponent(record.file))
        let damaged = try ArchVizResourceCatalog(
            manifestURL: fixture.appendingPathComponent(ArchVizResourceCatalog.manifestFileName)
        )
        XCTAssertThrowsError(try damaged.decodeTexture(for: record.id)) { error in
            XCTAssertEqual(
                error as? ArchVizResourceError,
                ArchVizResourceError.byteCountMismatch(id: record.id, expected: record.byteCount, actual: original.count / 2)
            )
        }
    }

    func testAlteredSameSizeBundleFileFailsDigestCheck() throws {
        let catalog = try makeCatalog()
        let record = try catalog.record(for: "builtin.floor.terrazzo")
        let fixture = try makeFixtureDirectory()
        var altered = try Data(contentsOf: bundledResourceURL(record.file))
        altered[altered.count / 2] ^= 0xFF
        try altered.write(to: fixture.appendingPathComponent(record.file))
        let damaged = try ArchVizResourceCatalog(
            manifestURL: fixture.appendingPathComponent(ArchVizResourceCatalog.manifestFileName)
        )
        XCTAssertThrowsError(try damaged.decodeTexture(for: record.id)) { error in
            XCTAssertEqual(error as? ArchVizResourceError, ArchVizResourceError.digestMismatch(id: record.id))
        }
    }

    /// Validation-only host-network canary. It is inert unless the mission supplies a canary URL. Then it makes one
    /// ephemeral, proxy-free, five-second request and checks the reachability the run expects: a 200 with the canary
    /// body online, or a denied request while the host has no external route. It never reads resource bytes.
    func testHostNetworkCanaryMatchesExpectedReachability() async throws {
        guard let urlString = Self.canaryValue("ARCHVIZ_CANARY_URL") else {
            throw XCTSkip("No validation canary URL was supplied.")
        }
        let expectOnline = Self.canaryValue("ARCHVIZ_CANARY_EXPECT_ONLINE") == "1"
        let url = try XCTUnwrap(URL(string: urlString))
        let configuration = URLSessionConfiguration.ephemeral
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.waitsForConnectivity = false
        configuration.connectionProxyDictionary = [:]
        configuration.timeoutIntervalForRequest = 5
        configuration.timeoutIntervalForResource = 5
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 5
        var outcome = ""
        let started = Date()
        do {
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? -1
            let body = String(decoding: data, as: UTF8.self)
            outcome = "reachable status=\(status) bodyMatches=\(body == "archviz-canary-ok")"
            XCTAssertEqual(status, 200, "canary responded with an unexpected status")
            XCTAssertEqual(body, "archviz-canary-ok")
            XCTAssertTrue(expectOnline, "canary was reachable but this run expected denial")
        } catch {
            let code = (error as? URLError)?.code.rawValue ?? 0
            outcome = "denied urlErrorCode=\(code)"
            XCTAssertFalse(expectOnline, "canary was denied but this run expected it online: \(error)")
        }
        let elapsed = Date().timeIntervalSince(started)
        add(XCTAttachment(string: "\(outcome) expectOnline=\(expectOnline ? 1 : 0) elapsedSeconds=\(String(format: "%.2f", elapsed))"))
        XCTAssertLessThanOrEqual(elapsed, 15, "canary exceeded its five-second bound")
    }

    /// Reads a canary setting from the process environment, including the simulator and test-runner forms.
    private static func canaryValue(_ name: String) -> String? {
        let environment = ProcessInfo.processInfo.environment
        for key in [name, "SIMCTL_CHILD_" + name, "TEST_RUNNER_" + name] {
            if let value = environment[key], !value.isEmpty {
                return value
            }
        }
        return nil
    }
}
