import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-022: the camera contract persists lens, composition, correction, and lens shift exactly.
/// Saved cameras are explicit revisions, navigation is transient, and the pharmacist sightline
/// derives a station camera at exactly 1.62 m with explicit missing and ambiguous states.
final class RoomArchitecturalCameraTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures

    // MARK: - Lens presets and saved cameras

    func testFocalLengthPresetsAreTheApprovedThreeAndRawValuesAreMillimeters() {
        XCTAssertEqual(RoomCameraFocalLength.allCases.map(\.rawValue), [24, 28, 35])
    }

    func testSavedCamerasRoundTripEveryLensAndCorrectionFieldExactly() throws {
        let cameras = try [
            camera("cam.wide.24", focalLength: .millimeters24, composition: .eyeLevel),
            camera("cam.natural.28", focalLength: .millimeters28, composition: .render, shift: 0.25),
            camera("cam.detail.35", focalLength: .millimeters35, composition: .free, correction: .twoPoint, shift: -0.5)
        ]
        let scene = try Fixtures.pharmacyBay(savedCameras: cameras)

        let data = try RoomArchitecturalSceneCodec.encode(scene)
        let decoded = try RoomArchitecturalSceneCodec.decode(data)

        XCTAssertEqual(decoded.savedCameras, cameras.sorted { $0.id < $1.id })
        for camera in cameras {
            let restored = try XCTUnwrap(decoded.savedCameras.first { $0.id == camera.id })
            XCTAssertEqual(restored.focalLength, camera.focalLength)
            XCTAssertEqual(restored.composition, camera.composition)
            XCTAssertEqual(restored.verticalCorrection, camera.verticalCorrection)
            XCTAssertEqual(restored.verticalLensShift, camera.verticalLensShift)
            XCTAssertEqual(restored.pose, camera.pose)
        }
        XCTAssertEqual(try RoomArchitecturalSceneCodec.encode(decoded), data)
    }

    func testEyeLevelAndRenderDefaultToTwoPointCorrectionAndFreeDoesNot() throws {
        XCTAssertEqual(RoomCameraComposition.eyeLevel.defaultVerticalCorrection, .twoPoint)
        XCTAssertEqual(RoomCameraComposition.render.defaultVerticalCorrection, .twoPoint)
        XCTAssertEqual(RoomCameraComposition.free.defaultVerticalCorrection, RoomCameraVerticalCorrection.none)

        let eyeLevel = try camera("cam.eye", focalLength: .millimeters24, composition: .eyeLevel)
        let free = try camera("cam.free", focalLength: .millimeters24, composition: .free)
        XCTAssertEqual(eyeLevel.verticalCorrection, .twoPoint)
        XCTAssertEqual(free.verticalCorrection, RoomCameraVerticalCorrection.none)

        // The default is stored explicitly, so the encoded document carries the resolved value.
        let json = String(decoding: try RoomArchitecturalSceneCodec.encode(Fixtures.pharmacyBay(savedCameras: [eyeLevel])), as: UTF8.self)
        XCTAssertTrue(json.contains(#""verticalCorrection":"two-point""#), json)
    }

    func testUnsupportedFocalLengthFailsClosed() throws {
        let data = try RoomArchitecturalSceneCodec.encode(
            Fixtures.pharmacyBay(savedCameras: [camera("cam.a", focalLength: .millimeters28, composition: .eyeLevel)])
        )
        let altered = try mutateCamera(data) { $0["focalLength"] = 50 }
        expectSceneError(.invalid(path: "savedCameras.focalLength", reason: .unsupportedOption)) {
            try RoomArchitecturalSceneCodec.decode(altered)
        }
    }

    func testUnknownCameraKeyFailsClosed() throws {
        let data = try RoomArchitecturalSceneCodec.encode(
            Fixtures.pharmacyBay(savedCameras: [camera("cam.a", focalLength: .millimeters28, composition: .eyeLevel)])
        )
        let altered = try mutateCamera(data) { $0["vendorViewport"] = "x" }
        XCTAssertThrowsError(try RoomArchitecturalSceneCodec.decode(altered))
    }

    func testCameraDomainsAreEnforcedWithExactPaths() throws {
        expectInvalid("savedCameras[cam.bad].verticalLensShift", .outOfRange) {
            try Fixtures.pharmacyBay(savedCameras: [camera("cam.bad", focalLength: .millimeters28, composition: .eyeLevel, shift: 1.5)])
        }
        expectInvalid("savedCameras[cam.bad].pose.position.y", .nonPositiveValue) {
            try Fixtures.pharmacyBay(savedCameras: [camera("cam.bad", focalLength: .millimeters28, composition: .eyeLevel, eyeHeight: 0)])
        }
        expectInvalid("savedCameras[cam.bad].pose.position.y", .outOfRange) {
            try Fixtures.pharmacyBay(savedCameras: [camera("cam.bad", focalLength: .millimeters28, composition: .eyeLevel, eyeHeight: 3.5)])
        }
        expectInvalid("savedCameras[cam.bad].pose.position.x", .nonFiniteValue) {
            try Fixtures.pharmacyBay(savedCameras: [camera("cam.bad", focalLength: .millimeters28, composition: .eyeLevel, positionX: .nan)])
        }
        expectInvalid("savedCameras[cam.bad].pose.target", .optionValueInvalid) {
            try Fixtures.pharmacyBay(savedCameras: [
                camera("cam.bad", focalLength: .millimeters28, composition: .eyeLevel, positionX: 0, positionZ: 0, targetX: 0, targetZ: 0)
            ])
        }
        expectInvalid("savedCameras[cam.bad].displayName", .textInvalid) {
            try Fixtures.pharmacyBay(savedCameras: [
                RoomArchitecturalCamera(
                    id: try Fixtures.identifier("cam.bad"),
                    displayName: "   ",
                    focalLength: .millimeters28,
                    composition: .eyeLevel,
                    pose: try pose()
                )
            ])
        }
    }

    // MARK: - Navigation is transient

    func testNavigationChangesOnlyTheTransientPoseAndNeverTheScene() throws {
        let scene = try Fixtures.pharmacyBay(savedCameras: [camera("cam.a", focalLength: .millimeters28, composition: .eyeLevel)])
        let before = try RoomArchitecturalSceneCodec.encode(scene)

        var navigation = RoomCameraNavigationState(pose: try pose())
        for _ in 0..<4 {
            navigation = try navigation.translated(deltaX: 0.25, deltaZ: -0.1)
        }
        navigation = try navigation.turned(byRadians: .pi / 6)

        // Movement keeps eye height and the target distance, and the scene bytes are untouched.
        XCTAssertNotEqual(navigation.pose, try pose())
        XCTAssertEqual(navigation.pose.position.y, 1.62)
        XCTAssertEqual(navigation.pose.target.y, 1.62)
        XCTAssertEqual(try RoomArchitecturalSceneCodec.encode(scene), before)
    }

    func testNavigationRejectsNonFiniteInputWithoutChangingPose() throws {
        let start = RoomCameraNavigationState(pose: try pose())
        XCTAssertThrowsError(try start.translated(deltaX: .nan, deltaZ: 0))
        XCTAssertThrowsError(try start.turned(byRadians: .infinity))
        XCTAssertEqual(start.pose, try pose())
    }

    // MARK: - Pharmacist sightline

    func testSightlineCameraStandsAtTheStationAtExactlyOneSixtyTwoMeters() throws {
        let station = try Fixtures.bayPlaced(.rxWorkstation, name: "fixture.rx.workstation")
        let scene = try Fixtures.pharmacyBay(fixtures: [station])

        guard case let .ready(sightline) = RoomPharmacistSightline.derive(from: scene) else {
            return XCTFail("expected a ready sightline")
        }
        XCTAssertEqual(sightline.stationID.rawValue, "fixture.rx.workstation")
        XCTAssertEqual(RoomPharmacistSightline.eyeHeightMeters, 1.62)
        XCTAssertEqual(sightline.eyeHeightMeters, 1.62)
        XCTAssertEqual(sightline.pose.position.y, 1.62)
        XCTAssertEqual(sightline.pose.position.x, station.placement.center.x)
        XCTAssertEqual(sightline.pose.position.z, station.placement.center.z)
        XCTAssertEqual(sightline.focalLength, .millimeters28)
        XCTAssertEqual(sightline.composition, .eyeLevel)
        XCTAssertEqual(sightline.verticalCorrection, .twoPoint)
        XCTAssertEqual(sightline.verticalLensShift, 0)
    }

    func testSightlineFacesTheDeterministicStorefrontTargetAtEyeHeight() throws {
        let station = try Fixtures.bayPlaced(.rxWorkstation, name: "fixture.rx.workstation")
        let scene = try Fixtures.pharmacyBay(fixtures: [station])

        guard case let .ready(sightline) = RoomPharmacistSightline.derive(from: scene) else {
            return XCTFail("expected a ready sightline")
        }
        // The storefront sits on wall.east, from (144, 0) to (144, 120) inches. Its 96-inch width
        // starts 12 inches down the wall, so its center is at z = 60 inches.
        XCTAssertEqual(sightline.pose.target.x, try Fixtures.inches(144), accuracy: 1e-12)
        XCTAssertEqual(sightline.pose.target.z, try Fixtures.inches(60), accuracy: 1e-12)
        XCTAssertEqual(sightline.pose.target.y, 1.62)
    }

    func testSightlineIsDerivedTheSameWayEveryTimeAndSavesWithItsExactHeight() throws {
        let station = try Fixtures.bayPlaced(.rxWorkstation, name: "fixture.rx.workstation")
        let scene = try Fixtures.pharmacyBay(fixtures: [station])
        XCTAssertEqual(RoomPharmacistSightline.derive(from: scene), RoomPharmacistSightline.derive(from: scene))

        guard case let .ready(sightline) = RoomPharmacistSightline.derive(from: scene) else {
            return XCTFail("expected a ready sightline")
        }
        let saved = sightline.savedCamera(id: try Fixtures.identifier("cam.sightline"), displayName: "Pharmacist sightline")
        let saving = try scene.replacingSavedCameras([saved])
        let data = try RoomArchitecturalSceneCodec.encode(saving)
        let restored = try XCTUnwrap(RoomArchitecturalSceneCodec.decode(data).savedCameras.first)
        XCTAssertEqual(restored.pose.position.y, 1.62)
        XCTAssertEqual(restored.pose, sightline.pose)
        XCTAssertEqual(restored.focalLength, .millimeters28)
    }

    func testMissingPrimaryStationIsAnExplicitState() throws {
        let scene = try Fixtures.pharmacyBay()
        XCTAssertEqual(RoomPharmacistSightline.derive(from: scene), .missingPrimaryStation)
    }

    func testAmbiguousPrimaryStationsRequireAnExplicitSelection() throws {
        let first = try Fixtures.bayPlaced(.rxWorkstation, name: "fixture.rx.station.b")
        let second = try Fixtures.bayPlaced(.rxWorkstation, name: "fixture.rx.station.a")
        let scene = try Fixtures.pharmacyBay(fixtures: [first, second])

        XCTAssertEqual(
            RoomPharmacistSightline.derive(from: scene),
            .ambiguousPrimaryStation(candidates: [
                try Fixtures.identifier("fixture.rx.station.a"),
                try Fixtures.identifier("fixture.rx.station.b")
            ])
        )

        guard case let .ready(chosen) = RoomPharmacistSightline.derive(
            from: scene,
            selectingStation: try Fixtures.identifier("fixture.rx.station.b")
        ) else {
            return XCTFail("the explicit selection should resolve the ambiguity")
        }
        XCTAssertEqual(chosen.stationID.rawValue, "fixture.rx.station.b")
    }

    func testSelectingANonStationFixtureIsMissingNotGuessed() throws {
        let station = try Fixtures.bayPlaced(.rxWorkstation, name: "fixture.rx.workstation")
        let counter = try Fixtures.bayPlaced(.rxCounter, name: "fixture.rx.counter")
        let scene = try Fixtures.pharmacyBay(fixtures: [station, counter])
        XCTAssertEqual(
            RoomPharmacistSightline.derive(from: scene, selectingStation: try Fixtures.identifier("fixture.rx.counter")),
            .missingPrimaryStation
        )
    }

    func testMissingEntranceTargetIsAnExplicitState() throws {
        let station = try Fixtures.bayPlaced(.rxWorkstation, name: "fixture.rx.workstation")
        let scene = try Fixtures.makeScene(
            materials: [Fixtures.material("mat.wall.paint", resource: "cc0.paint.warm-white")],
            fixtures: [station]
        )
        XCTAssertEqual(RoomPharmacistSightline.derive(from: scene), .missingTarget)
    }

    // MARK: - Helpers

    private func camera(
        _ name: String,
        focalLength: RoomCameraFocalLength,
        composition: RoomCameraComposition,
        correction: RoomCameraVerticalCorrection? = nil,
        shift: Double = 0,
        eyeHeight: Double = 1.62,
        positionX: Double = 2,
        positionZ: Double = 1,
        targetX: Double = 4,
        targetZ: Double = 1
    ) throws -> RoomArchitecturalCamera {
        RoomArchitecturalCamera(
            id: try Fixtures.identifier(name),
            displayName: "Camera \(name)",
            focalLength: focalLength,
            composition: composition,
            verticalCorrection: correction,
            verticalLensShift: shift,
            pose: RoomArchitecturalCameraPose(
                position: RoomArchitecturalCameraPoint(x: positionX, y: eyeHeight, z: positionZ),
                target: RoomArchitecturalCameraPoint(x: targetX, y: eyeHeight, z: targetZ)
            )
        )
    }

    private func pose() throws -> RoomArchitecturalCameraPose {
        RoomArchitecturalCameraPose(
            position: RoomArchitecturalCameraPoint(x: 1, y: 1.62, z: 1),
            target: RoomArchitecturalCameraPoint(x: 3, y: 1.62, z: 1)
        )
    }

    /// Mutates the first saved camera in an encoded document.
    private func mutateCamera(_ data: Data, _ mutate: (inout [String: Any]) throws -> Void) throws -> Data {
        try mutateDocument(data) { object in
            var cameras = try XCTUnwrap(object["savedCameras"] as? [[String: Any]])
            var camera = try XCTUnwrap(cameras.first)
            try mutate(&camera)
            cameras[0] = camera
            object["savedCameras"] = cameras
        }
    }
}
