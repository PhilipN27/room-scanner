import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-020: every PBR channel, the physical meter UV scale, and local resource references
/// round-trip deterministically. Missing, remote, or unsafe references and out-of-domain values fail.
final class RoomPBRMaterialTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures

    // MARK: - Round trips

    func testClearStorefrontGlassRoundTripsEveryChannelExactly() throws {
        try expectExactRoundTrip(try Examples.clearStorefrontGlass())
    }

    func testFrostedConsultationGlassRoundTripsEveryChannelExactly() throws {
        try expectExactRoundTrip(try Examples.frostedConsultationGlass())
    }

    func testBrushedStainlessMetalRoundTripsEveryChannelExactly() throws {
        try expectExactRoundTrip(try Examples.brushedStainless())
    }

    func testEmissiveLEDTrofferLensRoundTripsEveryChannelExactly() throws {
        try expectExactRoundTrip(try Examples.emissiveLEDLens())
    }

    func testAllFourExamplesShareOneSceneAndEncodeToIdenticalBytes() throws {
        let materials = [
            try Examples.clearStorefrontGlass(),
            try Examples.frostedConsultationGlass(),
            try Examples.brushedStainless(),
            try Examples.emissiveLEDLens()
        ]
        let scene = try Fixtures.makeScene(materials: materials)
        let first = try RoomArchitecturalSceneCodec.encode(scene)
        let decoded = try RoomArchitecturalSceneCodec.decode(first)
        XCTAssertEqual(decoded.materials, materials.sorted { $0.id < $1.id })
        XCTAssertEqual(try RoomArchitecturalSceneCodec.encode(decoded), first)
    }

    func testOpaqueDefaultMaterialRoundTripsWithNeutralChannels() throws {
        let paint = RoomPBRMaterial.opaque(
            id: try Fixtures.identifier("mat.paint.default"),
            displayName: "Default paint",
            albedoResourceID: try Fixtures.identifier("cc0.paint.default"),
            uvScale: RoomArchitecturalUVScale(widthMeters: 0.6096, heightMeters: 0.6096)
        )
        XCTAssertEqual(paint.baseColorTint, RoomPBRColor(red: 1, green: 1, blue: 1))
        XCTAssertNil(paint.normal.mapResourceID)
        XCTAssertEqual(paint.opacity, 1)
        XCTAssertEqual(paint.emission.intensityNits, 0)
        try expectExactRoundTrip(paint)
    }

    // MARK: - Physical scale and canonical bytes

    func testPhysicalUVScaleStaysInExactMetersInTheEncodedDocument() throws {
        let glass = try Examples.clearStorefrontGlass()
        XCTAssertEqual(glass.uvScale.widthMeters, try Fixtures.inches(48))
        XCTAssertEqual(glass.uvScale.widthMeters, 1.2192)

        let json = String(decoding: try RoomArchitecturalSceneCodec.encode(Fixtures.makeScene(materials: [glass])), as: UTF8.self)
        XCTAssertTrue(json.contains(#""uvScale":{"heightMeters":1.2192,"widthMeters":1.2192}"#), json)
    }

    func testEveryTransmissionAndEmissiveValueIsEncodedAsItsExactLiteral() throws {
        let led = try Examples.emissiveLEDLens()
        let json = String(decoding: try RoomArchitecturalSceneCodec.encode(Fixtures.makeScene(materials: [led])), as: UTF8.self)
        XCTAssertTrue(json.contains(#""intensityNits":2500"#), json)
        XCTAssertTrue(json.contains(#""red":0.96"#), json)
        XCTAssertTrue(json.contains(#""indexOfRefraction":1.5"#), json)
    }

    // MARK: - Resource references

    func testMissingAlbedoReferenceFailsClosed() throws {
        let data = try encodedScene(try Examples.clearStorefrontGlass())
        let altered = try mutateFirstMaterial(data) { material in
            material.removeValue(forKey: "albedoResourceID")
        }
        XCTAssertThrowsError(try RoomArchitecturalSceneCodec.decode(altered))
    }

    func testEmptyResourceReferenceIsReportedAsMissing() throws {
        let data = try encodedScene(try Examples.clearStorefrontGlass())
        let altered = try mutateFirstMaterial(data) { material in
            material["albedoResourceID"] = ""
        }
        expectReason(.missingResourceReference) {
            try RoomArchitecturalSceneCodec.decode(altered)
        }
    }

    func testRemoteAndTraversingResourceReferencesAreRejectedAsUnsafe() throws {
        let data = try encodedScene(try Examples.clearStorefrontGlass())
        for unsafe in ["https://example.com/glass.png", "../glass.png", "glass/albedo.png", "C:glass", "glass albedo"] {
            let altered = try mutateFirstMaterial(data) { material in
                material["albedoResourceID"] = unsafe
            }
            expectReason(.unsafeResourcePath) {
                try RoomArchitecturalSceneCodec.decode(altered)
            }
        }
    }

    func testRemoteMapReferencesAreRejectedAsUnsafe() throws {
        let data = try encodedScene(try Examples.frostedConsultationGlass())
        let altered = try mutateFirstMaterial(data) { material in
            var normal = try XCTUnwrap(material["normal"] as? [String: Any])
            normal["mapResourceID"] = "https://example.com/normal.png"
            material["normal"] = normal
        }
        expectReason(.unsafeResourcePath) {
            try RoomArchitecturalSceneCodec.decode(altered)
        }
    }

    // MARK: - Domain rejection

    func testOpacityOutsideUnitIntervalIsRejected() throws {
        let bad = try Examples.material(id: "mat.bad", opacity: 1.5)
        expectInvalid("materials[mat.bad].opacity", .outOfRange) {
            try Fixtures.makeScene(materials: [bad])
        }
    }

    func testIndexOfRefractionOutsidePhysicalRangeIsRejected() throws {
        let bad = try Examples.material(id: "mat.bad", indexOfRefraction: 0.5)
        expectInvalid("materials[mat.bad].transmission.indexOfRefraction", .outOfRange) {
            try Fixtures.makeScene(materials: [bad])
        }
    }

    func testTransmissionAmountAndRoughnessAreUnitIntervalValues() throws {
        let amount = try Examples.material(id: "mat.bad", transmissionAmount: -0.1)
        expectInvalid("materials[mat.bad].transmission.amount", .outOfRange) {
            try Fixtures.makeScene(materials: [amount])
        }
        let roughness = try Examples.material(id: "mat.bad", transmissionRoughness: 1.2)
        expectInvalid("materials[mat.bad].transmission.roughness", .outOfRange) {
            try Fixtures.makeScene(materials: [roughness])
        }
    }

    func testNegativeEmissiveIntensityAndOverflowingIntensityAreRejected() throws {
        let negative = try Examples.material(id: "mat.bad", intensityNits: -1)
        expectInvalid("materials[mat.bad].emission.intensityNits", .negativeValue) {
            try Fixtures.makeScene(materials: [negative])
        }
        let huge = try Examples.material(id: "mat.bad", intensityNits: 10_000_000)
        expectInvalid("materials[mat.bad].emission.intensityNits", .outOfRange) {
            try Fixtures.makeScene(materials: [huge])
        }
    }

    func testTintComponentsOutsideSRGBRangeAreRejected() throws {
        let bad = try Examples.material(id: "mat.bad", tintRed: 1.2)
        expectInvalid("materials[mat.bad].baseColorTint.red", .outOfRange) {
            try Fixtures.makeScene(materials: [bad])
        }
    }

    func testNonFiniteRoughnessIsRejected() throws {
        let bad = try Examples.material(id: "mat.bad", roughness: .nan)
        expectInvalid("materials[mat.bad].roughness.factor", .nonFiniteValue) {
            try Fixtures.makeScene(materials: [bad])
        }
    }

    func testNormalStrengthOutsideDeclaredRangeIsRejected() throws {
        let bad = try Examples.material(id: "mat.bad", normalStrength: 2.5)
        expectInvalid("materials[mat.bad].normal.strength", .outOfRange) {
            try Fixtures.makeScene(materials: [bad])
        }
    }

    // MARK: - Helpers

    private enum Examples {
        static func id(_ value: String) throws -> RoomArchitecturalIdentifier {
            try RoomArchitecturalIdentifier(validating: value)
        }

        static func clearStorefrontGlass() throws -> RoomPBRMaterial {
            RoomPBRMaterial(
                id: try id("mat.glass.storefront-clear"),
                displayName: "Clear storefront glass",
                uvScale: RoomArchitecturalUVScale(widthMeters: try RoomArchitecturalSceneFixtures.inches(48), heightMeters: try RoomArchitecturalSceneFixtures.inches(48)),
                albedoResourceID: try id("cc0.glass.storefront-clear"),
                baseColorTint: RoomPBRColor(red: 0.96, green: 0.98, blue: 0.99),
                normal: RoomPBRNormalChannel(strength: 1, mapResourceID: nil),
                roughness: RoomPBRScalarChannel(factor: 0.02, mapResourceID: nil),
                metallic: RoomPBRScalarChannel(factor: 0, mapResourceID: nil),
                opacity: 1,
                transmission: RoomPBRTransmission(indexOfRefraction: 1.52, amount: 0.92, roughness: 0.02),
                emission: RoomPBREmission(color: RoomPBRColor(red: 0, green: 0, blue: 0), intensityNits: 0, mapResourceID: nil)
            )
        }

        static func frostedConsultationGlass() throws -> RoomPBRMaterial {
            RoomPBRMaterial(
                id: try id("mat.glass.consultation-frosted"),
                displayName: "Frosted consultation glass",
                uvScale: RoomArchitecturalUVScale(widthMeters: try RoomArchitecturalSceneFixtures.inches(24), heightMeters: try RoomArchitecturalSceneFixtures.inches(24)),
                albedoResourceID: try id("cc0.glass.consultation-frosted"),
                baseColorTint: RoomPBRColor(red: 0.90, green: 0.93, blue: 0.94),
                normal: RoomPBRNormalChannel(strength: 0.5, mapResourceID: try id("cc0.glass.consultation-normal")),
                roughness: RoomPBRScalarChannel(factor: 0.55, mapResourceID: try id("cc0.glass.consultation-roughness")),
                metallic: RoomPBRScalarChannel(factor: 0, mapResourceID: nil),
                opacity: 1,
                transmission: RoomPBRTransmission(indexOfRefraction: 1.5, amount: 0.6, roughness: 0.45),
                emission: RoomPBREmission(color: RoomPBRColor(red: 0, green: 0, blue: 0), intensityNits: 0, mapResourceID: nil)
            )
        }

        static func brushedStainless() throws -> RoomPBRMaterial {
            RoomPBRMaterial(
                id: try id("mat.metal.brushed-stainless"),
                displayName: "Brushed stainless",
                uvScale: RoomArchitecturalUVScale(widthMeters: try RoomArchitecturalSceneFixtures.inches(24), heightMeters: try RoomArchitecturalSceneFixtures.inches(24)),
                albedoResourceID: try id("cc0.metal.brushed-stainless"),
                baseColorTint: RoomPBRColor(red: 0.77, green: 0.78, blue: 0.80),
                normal: RoomPBRNormalChannel(strength: 1, mapResourceID: try id("cc0.metal.brushed-normal")),
                roughness: RoomPBRScalarChannel(factor: 0.35, mapResourceID: try id("cc0.metal.brushed-roughness")),
                metallic: RoomPBRScalarChannel(factor: 1, mapResourceID: try id("cc0.metal.brushed-metallic")),
                opacity: 1,
                transmission: RoomPBRTransmission(indexOfRefraction: 1.5, amount: 0, roughness: 0),
                emission: RoomPBREmission(color: RoomPBRColor(red: 0, green: 0, blue: 0), intensityNits: 0, mapResourceID: nil)
            )
        }

        static func emissiveLEDLens() throws -> RoomPBRMaterial {
            RoomPBRMaterial(
                id: try id("mat.led.troffer-lens"),
                displayName: "LED troffer lens",
                uvScale: RoomArchitecturalUVScale(widthMeters: try RoomArchitecturalSceneFixtures.inches(24), heightMeters: try RoomArchitecturalSceneFixtures.inches(24)),
                albedoResourceID: try id("cc0.led.troffer-lens"),
                baseColorTint: RoomPBRColor(red: 1, green: 1, blue: 1),
                normal: RoomPBRNormalChannel(strength: 1, mapResourceID: nil),
                roughness: RoomPBRScalarChannel(factor: 0.2, mapResourceID: nil),
                metallic: RoomPBRScalarChannel(factor: 0, mapResourceID: nil),
                opacity: 1,
                transmission: RoomPBRTransmission(indexOfRefraction: 1.5, amount: 0, roughness: 0),
                emission: RoomPBREmission(
                    color: RoomPBRColor(red: 0.96, green: 0.98, blue: 1.0),
                    intensityNits: 2500,
                    mapResourceID: try id("cc0.led.troffer-lens-emissive")
                )
            )
        }

        /// A plain material whose tested channel is overridden. Every other channel is neutral.
        static func material(
            id name: String,
            opacity: Double = 1,
            indexOfRefraction: Double = 1.5,
            transmissionAmount: Double = 0,
            transmissionRoughness: Double = 0,
            intensityNits: Double = 0,
            tintRed: Double = 1,
            roughness: Double = 0.5,
            normalStrength: Double = 1
        ) throws -> RoomPBRMaterial {
            RoomPBRMaterial(
                id: try id(name),
                displayName: "Test material",
                uvScale: RoomArchitecturalUVScale(widthMeters: 0.6096, heightMeters: 0.6096),
                albedoResourceID: try id("cc0.test.albedo"),
                baseColorTint: RoomPBRColor(red: tintRed, green: 1, blue: 1),
                normal: RoomPBRNormalChannel(strength: normalStrength, mapResourceID: nil),
                roughness: RoomPBRScalarChannel(factor: roughness, mapResourceID: nil),
                metallic: RoomPBRScalarChannel(factor: 0, mapResourceID: nil),
                opacity: opacity,
                transmission: RoomPBRTransmission(
                    indexOfRefraction: indexOfRefraction,
                    amount: transmissionAmount,
                    roughness: transmissionRoughness
                ),
                emission: RoomPBREmission(
                    color: RoomPBRColor(red: 1, green: 1, blue: 1),
                    intensityNits: intensityNits,
                    mapResourceID: nil
                )
            )
        }
    }

    private func expectExactRoundTrip(
        _ material: RoomPBRMaterial,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let scene = try Fixtures.makeScene(materials: [material])
        let first = try RoomArchitecturalSceneCodec.encode(scene)
        let decoded = try RoomArchitecturalSceneCodec.decode(first)
        XCTAssertEqual(decoded.materials, [material], file: file, line: line)
        XCTAssertEqual(try RoomArchitecturalSceneCodec.encode(decoded), first, file: file, line: line)
    }

    private func encodedScene(_ material: RoomPBRMaterial) throws -> Data {
        try RoomArchitecturalSceneCodec.encode(Fixtures.makeScene(materials: [material]))
    }

    private func mutateFirstMaterial(
        _ data: Data,
        _ mutate: (inout [String: Any]) throws -> Void
    ) throws -> Data {
        try mutateDocument(data) { object in
            var materials = try XCTUnwrap(object["materials"] as? [[String: Any]])
            var material = try XCTUnwrap(materials.first)
            try mutate(&material)
            materials[0] = material
            object["materials"] = materials
        }
    }
}
