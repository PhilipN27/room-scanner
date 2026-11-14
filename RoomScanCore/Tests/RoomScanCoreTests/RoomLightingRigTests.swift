import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-021: the lighting rig derives ACT troffers from the ceiling grid, persists every light
/// and daylight setting exactly, and rejects unsupported grids and invalid photometric or angular values.
final class RoomLightingRigTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures
    private typealias AutoLayout = RoomLightingAutoLayout

    private let actCeiling = "ceiling.act.bay-a"
    private let drywallCeiling = "ceiling.drywall.bay-b"

    // MARK: - ACT layout and presets

    func testRxPresetPlacesFullModulesAsTwoByFourTroffersAt4000KWithTargetLux() throws {
        let scene = try AutoLayout.applyingPreset(.rxClinical, to: Fixtures.pharmacyBay())
        let rig = try XCTUnwrap(scene.lightingRig)

        // The 96 by 120 inch ceiling holds four full 24 by 48 inch modules across and two down.
        // The third row is half outside the contour, so it gets no troffer.
        XCTAssertEqual(rig.troffers.map(\.id.rawValue), [
            "ceiling.act.bay-a.troffer.r0.c0", "ceiling.act.bay-a.troffer.r0.c1",
            "ceiling.act.bay-a.troffer.r0.c2", "ceiling.act.bay-a.troffer.r0.c3",
            "ceiling.act.bay-a.troffer.r1.c0", "ceiling.act.bay-a.troffer.r1.c1",
            "ceiling.act.bay-a.troffer.r1.c2", "ceiling.act.bay-a.troffer.r1.c3"
        ])
        XCTAssertEqual(Set(rig.troffers.map(\.size)), [.twoByFour])
        XCTAssertEqual(Set(rig.troffers.map(\.colorTemperatureKelvin)), [4000])
        XCTAssertEqual(Set(rig.troffers.map(\.targetLux)), [RoomLightingTargetLux(minimumLux: 500, maximumLux: 750)])
        XCTAssertTrue(rig.troffers.allSatisfy { $0.ceilingID.rawValue == actCeiling })
        XCTAssertTrue(rig.troffers.allSatisfy { $0.rotationRadians == 0 })
        XCTAssertTrue(rig.troffers.allSatisfy { $0.elevationMeters == 2.7432 })
    }

    func testRxTroffersSnapToExactModuleCentersInCanonicalMeters() throws {
        let scene = try AutoLayout.applyingPreset(.rxClinical, to: Fixtures.pharmacyBay())
        let rig = try XCTUnwrap(scene.lightingRig)

        // Module (row 0, column 0) spans 0 to 24 inches by 0 to 48 inches, so its center is (12, 24).
        let first = try XCTUnwrap(rig.troffers.first { $0.id.rawValue.hasSuffix("r0.c0") })
        XCTAssertEqual(first.gridRow, 0)
        XCTAssertEqual(first.gridColumn, 0)
        XCTAssertEqual(first.center.x, try Fixtures.inches(12), accuracy: 1e-12)
        XCTAssertEqual(first.center.z, try Fixtures.inches(24), accuracy: 1e-12)

        // Module (row 1, column 3) spans 72 to 96 inches by 48 to 96 inches, so its center is (84, 72).
        let last = try XCTUnwrap(rig.troffers.first { $0.id.rawValue.hasSuffix("r1.c3") })
        XCTAssertEqual(last.center.x, try Fixtures.inches(84), accuracy: 1e-12)
        XCTAssertEqual(last.center.z, try Fixtures.inches(72), accuracy: 1e-12)
    }

    func testRetailPresetPlacesTheSameModulesAt3500KWithTargetLux() throws {
        let scene = try AutoLayout.applyingPreset(.retailSales, to: Fixtures.pharmacyBay())
        let rig = try XCTUnwrap(scene.lightingRig)
        XCTAssertEqual(rig.troffers.count, 8)
        XCTAssertEqual(Set(rig.troffers.map(\.colorTemperatureKelvin)), [3500])
        XCTAssertEqual(Set(rig.troffers.map(\.targetLux)), [RoomLightingTargetLux(minimumLux: 350, maximumLux: 500)])
    }

    func testTwoByTwoCeilingGeneratesTwoByTwoTroffersOnItsOwnModules() throws {
        let ceiling = RoomArchitecturalCeiling(
            id: try Fixtures.identifier("ceiling.act.two-by-two"),
            variant: .actTwoByTwo,
            footprint: RoomArchitecturalFootprint(polygonCorners: try Fixtures.rectangle(widthInches: 48, depthInches: 96)),
            elevationMeters: try Fixtures.inches(108),
            gridPitch: .twoByTwo,
            materialID: try Fixtures.identifier("mat.ceiling.act")
        )
        let scene = try Fixtures.makeScene(
            materials: [try Fixtures.material("mat.ceiling.act", resource: "cc0.ceiling.act-tile")],
            ceilings: [ceiling]
        )
        let rig = try XCTUnwrap(AutoLayout.applyingPreset(.rxClinical, to: scene).lightingRig)

        XCTAssertEqual(rig.troffers.count, 8)
        XCTAssertEqual(Set(rig.troffers.map(\.size)), [.twoByTwo])
    }

    func testLayoutIsDeterministicAcrossRepeatedRuns() throws {
        let first = try RoomArchitecturalSceneCodec.encode(
            AutoLayout.applyingPreset(.rxClinical, to: Fixtures.pharmacyBay())
        )
        let second = try RoomArchitecturalSceneCodec.encode(
            AutoLayout.applyingPreset(.rxClinical, to: Fixtures.pharmacyBay())
        )
        XCTAssertEqual(first, second)
    }

    func testPresetChangeReplacesOnlyTroffersAndKeepsAuthoredStripsPendantsAndDaylight() throws {
        let strip = try stripFixture()
        let pendant = try pendantFixture()
        let daylight = RoomDaylightSettings(hdri: .goldenHour, sunAzimuthDegrees: 215.5, sunElevationDegrees: 18.25)
        let authored = try Fixtures.pharmacyBay(
            lightingRig: RoomLightingRig(daylight: daylight, troffers: [], strips: [strip], pendants: [pendant])
        )

        let rx = try AutoLayout.applyingPreset(.rxClinical, to: authored)
        let retail = try AutoLayout.applyingPreset(.retailSales, to: rx)

        let rxRig = try XCTUnwrap(rx.lightingRig)
        let retailRig = try XCTUnwrap(retail.lightingRig)
        XCTAssertEqual(retailRig.strips, [strip])
        XCTAssertEqual(retailRig.pendants, [pendant])
        XCTAssertEqual(retailRig.daylight, daylight)
        XCTAssertEqual(retailRig.troffers.map(\.id), rxRig.troffers.map(\.id))
        XCTAssertEqual(Set(retailRig.troffers.map(\.colorTemperatureKelvin)), [3500])
    }

    // MARK: - Strips, pendants, HDRIs, and sun

    func testStripsAndPendantsPersistIdentitiesTransformsAndSettingsExactly() throws {
        let rig = RoomLightingRig(
            daylight: RoomDaylightSettings(hdri: .middayClear, sunAzimuthDegrees: 180, sunElevationDegrees: 60),
            troffers: [],
            strips: [try stripFixture(host: "fixture.rx.counter"), try cabinetStripFixture()],
            pendants: [try pendantFixture()]
        )
        let scene = try Fixtures.pharmacyBay(
            fixtures: [try Fixtures.bayPlaced(.rxCounter, name: "fixture.rx.counter")],
            lightingRig: rig
        )

        let data = try RoomArchitecturalSceneCodec.encode(scene)
        let decoded = try RoomArchitecturalSceneCodec.decode(data)
        let restored = try XCTUnwrap(decoded.lightingRig)
        XCTAssertEqual(restored, rig)
        XCTAssertEqual(restored.strips.map(\.id.rawValue), ["strip.rx.counter.cabinet", "strip.rx.counter.shelf"])
        XCTAssertEqual(restored.strips.map(\.colorTemperatureKelvin), [4000, 4000])
        XCTAssertEqual(restored.strips.map(\.kind), [.underCabinet, .underShelf])
        XCTAssertEqual(restored.strips.last?.hostFixtureID?.rawValue, "fixture.rx.counter")
        XCTAssertNil(restored.strips.first?.hostFixtureID)
        XCTAssertEqual(restored.pendants.first?.bodyDiameterMeters, try Fixtures.inches(8))
        XCTAssertEqual(try RoomArchitecturalSceneCodec.encode(decoded), data)
    }

    func testAllFiveHDRIsAndSunAnglesPersistExactly() throws {
        XCTAssertEqual(RoomHDRI.allCases.map(\.rawValue), [
            "morning", "midday-clear", "overcast-soft", "golden-hour", "evening-interior-showcase"
        ])
        for hdri in RoomHDRI.allCases {
            let daylight = RoomDaylightSettings(hdri: hdri, sunAzimuthDegrees: 135.5, sunElevationDegrees: 42.25)
            let scene = try Fixtures.pharmacyBay(lightingRig: RoomLightingRig(daylight: daylight, troffers: [], strips: [], pendants: []))
            let data = try RoomArchitecturalSceneCodec.encode(scene)
            let restored = try XCTUnwrap(RoomArchitecturalSceneCodec.decode(data).lightingRig?.daylight)
            XCTAssertEqual(restored, daylight, "HDRI \(hdri.rawValue)")
            XCTAssertEqual(restored.sunAzimuthDegrees, 135.5)
            XCTAssertEqual(restored.sunElevationDegrees, 42.25)
        }
    }

    func testSunAngleDomainsAreEnforced() throws {
        func rig(azimuth: Double, elevation: Double) -> RoomLightingRig {
            RoomLightingRig(
                daylight: RoomDaylightSettings(hdri: .morning, sunAzimuthDegrees: azimuth, sunElevationDegrees: elevation),
                troffers: [], strips: [], pendants: []
            )
        }
        expectInvalid("lightingRig.daylight.sunAzimuthDegrees", .outOfRange) {
            try Fixtures.pharmacyBay(lightingRig: rig(azimuth: 360, elevation: 30))
        }
        expectInvalid("lightingRig.daylight.sunAzimuthDegrees", .outOfRange) {
            try Fixtures.pharmacyBay(lightingRig: rig(azimuth: -1, elevation: 30))
        }
        expectInvalid("lightingRig.daylight.sunElevationDegrees", .outOfRange) {
            try Fixtures.pharmacyBay(lightingRig: rig(azimuth: 90, elevation: 90.5))
        }
        expectInvalid("lightingRig.daylight.sunElevationDegrees", .outOfRange) {
            try Fixtures.pharmacyBay(lightingRig: rig(azimuth: 90, elevation: -0.5))
        }
        expectInvalid("lightingRig.daylight.sunAzimuthDegrees", .nonFiniteValue) {
            try Fixtures.pharmacyBay(lightingRig: rig(azimuth: .nan, elevation: 30))
        }
    }

    // MARK: - Unsupported grids and placement

    func testPresetWithoutAnyACTGridFailsClosedAndNamesTheCeilings() throws {
        let drywallOnly = try Fixtures.makeScene(
            materials: [try Fixtures.material(Fixtures.finishMaterial, resource: "cc0.test.finish")],
            ceilings: [try drywallCeilingFixture()]
        )
        XCTAssertThrowsError(try AutoLayout.applyingPreset(.rxClinical, to: drywallOnly)) { error in
            XCTAssertEqual(
                error as? RoomArchitecturalSceneError,
                .invalid(path: "ceilings", reason: .unsupportedVariant)
            )
        }
    }

    func testTroffersOnFlatDrywallAreRejectedAsUnsupportedGrids() throws {
        let rig = RoomLightingRig(
            daylight: defaultDaylight, troffers: [try troffer("drywall.troffer", ceiling: drywallCeiling)],
            strips: [], pendants: []
        )
        expectInvalid("lightingRig.troffers[drywall.troffer].ceilingID", .unsupportedVariant) {
            try Fixtures.pharmacyBay(lightingRig: rig)
        }
    }

    func testTroffersOnTheWrongModuleSizeAreRejected() throws {
        let rig = RoomLightingRig(
            daylight: defaultDaylight, troffers: [try troffer("wrong.size", size: .twoByTwo)],
            strips: [], pendants: []
        )
        expectInvalid("lightingRig.troffers[wrong.size].size", .unsupportedCombination) {
            try Fixtures.pharmacyBay(lightingRig: rig)
        }
    }

    func testTroffersOffTheExactModuleCenterAreRejected() throws {
        let rig = RoomLightingRig(
            daylight: defaultDaylight, troffers: [try troffer("off.grid", xInches: 13)],
            strips: [], pendants: []
        )
        expectInvalid("lightingRig.troffers[off.grid].center", .offGridPlacement) {
            try Fixtures.pharmacyBay(lightingRig: rig)
        }
    }

    func testTroffersAtTheWrongCeilingPlaneAreRejected() throws {
        let rig = RoomLightingRig(
            daylight: defaultDaylight, troffers: [try troffer("wrong.plane", elevationInches: 100)],
            strips: [], pendants: []
        )
        expectInvalid("lightingRig.troffers[wrong.plane].elevationMeters", .ceilingPlaneMismatch) {
            try Fixtures.pharmacyBay(lightingRig: rig)
        }
    }

    func testTroffersRotatedOffTheGridAreRejected() throws {
        let rig = RoomLightingRig(
            daylight: defaultDaylight, troffers: [try troffer("rotated", rotationRadians: 1.5707963267948966)],
            strips: [], pendants: []
        )
        expectInvalid("lightingRig.troffers[rotated].rotationRadians", .optionValueInvalid) {
            try Fixtures.pharmacyBay(lightingRig: rig)
        }
    }

    func testTroffersOutsideTheContourOrOnAPartialModuleAreRejected() throws {
        // Column 4 starts at 96 inches, past the 96 inch contour.
        let outside = RoomLightingRig(
            daylight: defaultDaylight, troffers: [try troffer("outside", column: 4)],
            strips: [], pendants: []
        )
        expectInvalid("lightingRig.troffers[outside].center", .lightOutsideCeiling) {
            try Fixtures.pharmacyBay(lightingRig: outside)
        }

        // Row 2 spans 96 to 144 inches, so only half of it lies under the 120 inch ceiling.
        let partial = RoomLightingRig(
            daylight: defaultDaylight, troffers: [try troffer("partial", row: 2)],
            strips: [], pendants: []
        )
        expectInvalid("lightingRig.troffers[partial].center", .lightOutsideCeiling) {
            try Fixtures.pharmacyBay(lightingRig: partial)
        }
    }

    // MARK: - Photometric and geometric domains

    func testInvalidPhotometricValuesFail() throws {
        let badKelvin = RoomLightingRig(
            daylight: defaultDaylight, troffers: [try troffer("kelvin.low", kelvin: 1000)],
            strips: [], pendants: []
        )
        expectInvalid("lightingRig.troffers[kelvin.low].colorTemperatureKelvin", .outOfRange) {
            try Fixtures.pharmacyBay(lightingRig: badKelvin)
        }

        let zeroLux = RoomLightingRig(
            daylight: defaultDaylight,
            troffers: [try troffer("lux.zero", lux: RoomLightingTargetLux(minimumLux: 0, maximumLux: 750))],
            strips: [], pendants: []
        )
        expectInvalid("lightingRig.troffers[lux.zero].targetLux.minimumLux", .nonPositiveValue) {
            try Fixtures.pharmacyBay(lightingRig: zeroLux)
        }

        let invertedLux = RoomLightingRig(
            daylight: defaultDaylight,
            troffers: [try troffer("lux.inverted", lux: RoomLightingTargetLux(minimumLux: 750, maximumLux: 500))],
            strips: [], pendants: []
        )
        expectInvalid("lightingRig.troffers[lux.inverted].targetLux.maximumLux", .outOfRange) {
            try Fixtures.pharmacyBay(lightingRig: invertedLux)
        }

        let warmStrip = RoomLightingRig(
            daylight: defaultDaylight, troffers: [],
            strips: [try stripFixture(kelvin: 3500)], pendants: []
        )
        expectInvalid("lightingRig.strips[strip.rx.counter.shelf].colorTemperatureKelvin", .optionValueInvalid) {
            try Fixtures.pharmacyBay(lightingRig: warmStrip)
        }
    }

    func testPendantsMustHangAboveTheFloor() throws {
        let tooLow = RoomLightingRig(
            daylight: defaultDaylight, troffers: [], strips: [],
            pendants: [
                RoomLightingPendant(
                    id: try Fixtures.identifier("pendant.low"),
                    center: RoomArchitecturalPlanPoint(x: try Fixtures.inches(60), z: try Fixtures.inches(60)),
                    suspendedFromElevationMeters: try Fixtures.inches(30),
                    cordLengthMeters: 0,
                    bodyDiameterMeters: try Fixtures.inches(8),
                    bodyHeightMeters: try Fixtures.inches(40),
                    colorTemperatureKelvin: 4000
                )
            ]
        )
        expectInvalid("lightingRig.pendants[pendant.low].suspendedFromElevationMeters", .pendantBelowFloor) {
            try Fixtures.pharmacyBay(lightingRig: tooLow)
        }
    }

    // MARK: - Identifiers and references

    func testLightIdentifiersAreGloballyUniqueAcrossTheScene() throws {
        let strip = RoomLightingStrip(
            id: try Fixtures.identifier(actCeiling),
            kind: .underShelf,
            start: RoomArchitecturalPlanPoint(x: 0, z: 0),
            end: RoomArchitecturalPlanPoint(x: try Fixtures.inches(36), z: 0),
            elevationMeters: try Fixtures.inches(42),
            hostFixtureID: nil,
            colorTemperatureKelvin: 4000
        )
        let rig = RoomLightingRig(daylight: defaultDaylight, troffers: [], strips: [strip], pendants: [])
        expectSceneError(.duplicateIdentifier(identifier: actCeiling)) {
            try Fixtures.pharmacyBay(lightingRig: rig)
        }
    }

    func testStripHostReferencesMustNameAPlacedFixture() throws {
        let dangling = RoomLightingRig(
            daylight: defaultDaylight, troffers: [],
            strips: [try stripFixture(host: "fixture.missing")], pendants: []
        )
        expectSceneError(.danglingReference(path: "lightingRig.strips[strip.rx.counter.shelf].hostFixtureID", identifier: "fixture.missing")) {
            try Fixtures.pharmacyBay(lightingRig: dangling)
        }

        let wrongKind = RoomLightingRig(
            daylight: defaultDaylight, troffers: [],
            strips: [try stripFixture(host: "wall.east")], pendants: []
        )
        expectSceneError(.wrongReferenceKind(path: "lightingRig.strips[strip.rx.counter.shelf].hostFixtureID", identifier: "wall.east")) {
            try Fixtures.pharmacyBay(lightingRig: wrongKind)
        }
    }

    func testTroffersCannotReferenceAWallAsTheirCeiling() throws {
        let rig = RoomLightingRig(
            daylight: defaultDaylight, troffers: [try troffer("bad.host", ceiling: "wall.east")],
            strips: [], pendants: []
        )
        expectSceneError(.wrongReferenceKind(path: "lightingRig.troffers[bad.host].ceilingID", identifier: "wall.east")) {
            try Fixtures.pharmacyBay(lightingRig: rig)
        }
    }

    // MARK: - Helpers

    private var defaultDaylight: RoomDaylightSettings {
        RoomDaylightSettings(hdri: .middayClear, sunAzimuthDegrees: 180, sunElevationDegrees: 60)
    }

    /// A troffer on the pharmacy bay's ACT ceiling at a full module. Overrides replace one field.
    private func troffer(
        _ name: String,
        ceiling: String = "ceiling.act.bay-a",
        row: Int = 0,
        column: Int = 0,
        size: RoomLightingTrofferSize = .twoByFour,
        xInches: Double? = nil,
        zInches: Double? = nil,
        elevationInches: Double = 108,
        rotationRadians: Double = 0,
        kelvin: Int = 4000,
        lux: RoomLightingTargetLux = RoomLightingTargetLux(minimumLux: 500, maximumLux: 750)
    ) throws -> RoomLightingTroffer {
        RoomLightingTroffer(
            id: try Fixtures.identifier(name),
            ceilingID: try Fixtures.identifier(ceiling),
            gridRow: row,
            gridColumn: column,
            size: size,
            center: RoomArchitecturalPlanPoint(
                x: try Fixtures.inches(xInches ?? Double(24 * column) + 12),
                z: try Fixtures.inches(zInches ?? Double(48 * row) + 24)
            ),
            elevationMeters: try Fixtures.inches(elevationInches),
            rotationRadians: rotationRadians,
            colorTemperatureKelvin: kelvin,
            targetLux: lux
        )
    }

    private func stripFixture(kelvin: Int = 4000, host: String? = nil) throws -> RoomLightingStrip {
        RoomLightingStrip(
            id: try Fixtures.identifier("strip.rx.counter.shelf"),
            kind: .underShelf,
            start: RoomArchitecturalPlanPoint(x: try Fixtures.inches(12), z: try Fixtures.inches(60)),
            end: RoomArchitecturalPlanPoint(x: try Fixtures.inches(84), z: try Fixtures.inches(60)),
            elevationMeters: try Fixtures.inches(60),
            hostFixtureID: try host.map { try Fixtures.identifier($0) },
            colorTemperatureKelvin: kelvin
        )
    }

    private func cabinetStripFixture() throws -> RoomLightingStrip {
        RoomLightingStrip(
            id: try Fixtures.identifier("strip.rx.counter.cabinet"),
            kind: .underCabinet,
            start: RoomArchitecturalPlanPoint(x: try Fixtures.inches(12), z: try Fixtures.inches(12)),
            end: RoomArchitecturalPlanPoint(x: try Fixtures.inches(12), z: try Fixtures.inches(96)),
            elevationMeters: try Fixtures.inches(84),
            hostFixtureID: nil,
            colorTemperatureKelvin: 4000
        )
    }

    private func pendantFixture() throws -> RoomLightingPendant {
        RoomLightingPendant(
            id: try Fixtures.identifier("pendant.drop-off.signage"),
            center: RoomArchitecturalPlanPoint(x: try Fixtures.inches(96), z: try Fixtures.inches(108)),
            suspendedFromElevationMeters: try Fixtures.inches(108),
            cordLengthMeters: try Fixtures.inches(12),
            bodyDiameterMeters: try Fixtures.inches(8),
            bodyHeightMeters: try Fixtures.inches(6),
            colorTemperatureKelvin: 4000
        )
    }

    private func drywallCeilingFixture() throws -> RoomArchitecturalCeiling {
        RoomArchitecturalCeiling(
            id: try Fixtures.identifier(drywallCeiling),
            variant: .flatDrywall,
            footprint: RoomArchitecturalFootprint(polygonCorners: try Fixtures.rectangle(widthInches: 96, depthInches: 120)),
            elevationMeters: try Fixtures.inches(108),
            gridPitch: nil,
            materialID: try Fixtures.identifier(Fixtures.finishMaterial)
        )
    }
}
