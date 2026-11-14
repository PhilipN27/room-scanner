import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-007: calibrated PDF, PNG, and JPEG underlay records stored by the scene.
/// Core never decodes the resource; it stores the source identity and the two-point calibration.
final class RoomArchitecturalUnderlayTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures

    private let validDigest = String(repeating: "a", count: 64)

    private struct CalibrationFixture {
        let kind: RoomArchitecturalUnderlayKind
        let resourcePath: String
        let first: (x: Double, y: Double)
        let second: (x: Double, y: Double)
        let realLengthMeters: Double
        let anchor: (x: Double, z: Double)
        let directionRadians: Double
    }

    /// PDF coordinates are page points, raster coordinates are pixels. Each fixture picks two
    /// reference points whose separation is known in meters, then checks the exact mapping.
    private var calibrationFixtures: [CalibrationFixture] {
        [
            CalibrationFixture(
                kind: .pdf,
                resourcePath: "underlays/lease-plan.pdf",
                first: (72, 144),
                second: (360, 144),
                realLengthMeters: 3.6576,
                anchor: (0, 0),
                directionRadians: 0
            ),
            CalibrationFixture(
                kind: .png,
                resourcePath: "underlays/lease-plan.png",
                first: (100, 200),
                second: (500, 200),
                realLengthMeters: 3.6576,
                anchor: (1.5, -2.25),
                directionRadians: Double.pi / 2
            ),
            CalibrationFixture(
                kind: .jpeg,
                resourcePath: "underlays/lease-plan.jpg",
                first: (10.5, 20.25),
                second: (-30.5, 220.75),
                realLengthMeters: 4.2672,
                anchor: (-4, 7),
                directionRadians: -Double.pi / 4
            ),
        ]
    }

    private func calibration(
        first: (Double, Double),
        second: (Double, Double),
        realLengthMeters: Double,
        anchor: (Double, Double) = (0, 0),
        directionRadians: Double = 0
    ) throws -> RoomArchitecturalUnderlayCalibration {
        try RoomArchitecturalUnderlayCalibration(
            firstSourcePoint: RoomArchitecturalSourcePoint(x: first.0, y: first.1),
            secondSourcePoint: RoomArchitecturalSourcePoint(x: second.0, y: second.1),
            realLengthMeters: realLengthMeters,
            anchorMeters: RoomArchitecturalPlanPoint(x: anchor.0, z: anchor.1),
            directionRadians: directionRadians
        )
    }

    private func underlay(
        id: String,
        kind: RoomArchitecturalUnderlayKind,
        resourcePath: String,
        bytes: Data,
        calibration: RoomArchitecturalUnderlayCalibration,
        opacity: Double = 0.5
    ) throws -> RoomArchitecturalUnderlay {
        try RoomArchitecturalUnderlay(
            id: Fixtures.identifier(id),
            source: RoomArchitecturalUnderlaySource(
                kind: kind,
                resourcePath: resourcePath,
                byteCount: bytes.count,
                sha256Hex: RoomSHA256.hexDigest(of: bytes)
            ),
            calibration: calibration,
            opacity: opacity
        )
    }

    // MARK: Calibration math

    func testTwoPointCalibrationMapsSelectedPointsToExactEnteredDistanceForEveryKind() throws {
        for fixture in calibrationFixtures {
            let calibrated = try calibration(
                first: fixture.first,
                second: fixture.second,
                realLengthMeters: fixture.realLengthMeters,
                anchor: fixture.anchor,
                directionRadians: fixture.directionRadians
            )
            let firstPlan = calibrated.planPoint(
                forSourcePoint: RoomArchitecturalSourcePoint(x: fixture.first.x, y: fixture.first.y)
            )
            let secondPlan = calibrated.planPoint(
                forSourcePoint: RoomArchitecturalSourcePoint(x: fixture.second.x, y: fixture.second.y)
            )
            let measured = hypot(secondPlan.x - firstPlan.x, secondPlan.z - firstPlan.z)
            let residuals = calibrated.residualsMeters()
            let bearing = atan2(secondPlan.z - firstPlan.z, secondPlan.x - firstPlan.x)
            print(
                "CALIBRATION kind=\(fixture.kind.rawValue) entered=\(fixture.realLengthMeters) measured=\(measured) "
                    + "residualFirst=\(residuals.first) residualSecond=\(residuals.second) "
                    + "scale=\(calibrated.scaleMetersPerSourceUnit) rotation=\(calibrated.rotationRadians)"
            )

            XCTAssertEqual(measured, fixture.realLengthMeters, accuracy: 1e-12, "\(fixture.kind)")
            XCTAssertLessThan(residuals.first, 1e-12, "\(fixture.kind) first residual")
            XCTAssertLessThan(residuals.second, 1e-12, "\(fixture.kind) second residual")
            XCTAssertEqual(firstPlan.x, fixture.anchor.x, accuracy: 1e-12, "\(fixture.kind) anchor x")
            XCTAssertEqual(firstPlan.z, fixture.anchor.z, accuracy: 1e-12, "\(fixture.kind) anchor z")
            let normalizedBearing = (bearing - fixture.directionRadians).remainder(dividingBy: 2 * Double.pi)
            XCTAssertEqual(normalizedBearing, 0, accuracy: 1e-12, "\(fixture.kind) bearing")

            let back = calibrated.sourcePoint(forPlanPoint: secondPlan)
            XCTAssertEqual(back.x, fixture.second.x, accuracy: 1e-9, "\(fixture.kind) inverse x")
            XCTAssertEqual(back.y, fixture.second.y, accuracy: 1e-9, "\(fixture.kind) inverse y")
        }
    }

    func testCalibrationRejectsCoincidentReferencePoints() throws {
        let point = (5.0, 5.0)
        expectReason(.coincidentCalibrationPoints) {
            try calibration(first: point, second: point, realLengthMeters: 1)
        }
        // A separation far below one source unit is still coincident for planning purposes.
        expectReason(.coincidentCalibrationPoints) {
            try calibration(first: point, second: (5 + 1e-9, 5), realLengthMeters: 1)
        }
    }

    func testCalibrationRejectsNonPositiveNonFiniteAndUnboundedLengths() throws {
        let points = ((0.0, 0.0), (10.0, 0.0))
        expectReason(.nonPositiveValue) { try calibration(first: points.0, second: points.1, realLengthMeters: 0) }
        expectReason(.nonPositiveValue) { try calibration(first: points.0, second: points.1, realLengthMeters: -1) }
        expectReason(.nonFiniteValue) { try calibration(first: points.0, second: points.1, realLengthMeters: .nan) }
        expectReason(.nonFiniteValue) { try calibration(first: points.0, second: points.1, realLengthMeters: .infinity) }
        expectReason(.outOfRange) { try calibration(first: points.0, second: points.1, realLengthMeters: 1e9) }
        expectReason(.nonFiniteValue) {
            try calibration(first: (.nan, 0), second: points.1, realLengthMeters: 1)
        }
        expectReason(.nonFiniteValue) {
            try calibration(first: points.0, second: points.1, realLengthMeters: 1, anchor: (.infinity, 0))
        }
        expectReason(.nonFiniteValue) {
            try calibration(first: points.0, second: points.1, realLengthMeters: 1, directionRadians: .nan)
        }
    }

    func testCalibrationRoundTripsThroughCodableWithoutDrift() throws {
        for fixture in calibrationFixtures {
            let original = try calibration(
                first: fixture.first,
                second: fixture.second,
                realLengthMeters: fixture.realLengthMeters,
                anchor: fixture.anchor,
                directionRadians: fixture.directionRadians
            )
            // Sorted keys make the bytes deterministic; Swift dictionaries randomize key order per process.
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let encoded = try encoder.encode(original)
            let decoded = try JSONDecoder().decode(RoomArchitecturalUnderlayCalibration.self, from: encoded)
            XCTAssertEqual(decoded, original)
            XCTAssertEqual(decoded.scaleMetersPerSourceUnit, original.scaleMetersPerSourceUnit)
            XCTAssertEqual(decoded.rotationRadians, original.rotationRadians)
            XCTAssertEqual(try encoder.encode(decoded), encoded)
        }
    }

    // MARK: Source identity and resource references

    func testSourceAcceptsEachDeclaredKindAndRejectsUnsafeResourceReferences() throws {
        for fixture in calibrationFixtures {
            XCTAssertNoThrow(
                try RoomArchitecturalUnderlaySource(
                    kind: fixture.kind,
                    resourcePath: fixture.resourcePath,
                    byteCount: 1,
                    sha256Hex: validDigest
                )
            )
        }
        let unsafePaths = [
            "/etc/lease-plan.png",
            "underlays/../lease-plan.png",
            "underlays/./lease-plan.png",
            "underlays//lease-plan.png",
            "underlays\\lease-plan.png",
            "underlays/lease:plan.png",
            "lease-plan.png",
            "plans/lease-plan.png",
            "underlays/",
        ]
        for path in unsafePaths {
            expectReason(.unsafeResourcePath) {
                try RoomArchitecturalUnderlaySource(
                    kind: .png,
                    resourcePath: path,
                    byteCount: 1,
                    sha256Hex: validDigest
                )
            }
        }
        expectReason(.resourceKindMismatch) {
            try RoomArchitecturalUnderlaySource(
                kind: .png,
                resourcePath: "underlays/lease-plan.pdf",
                byteCount: 1,
                sha256Hex: validDigest
            )
        }
        expectReason(.invalidDigest) {
            try RoomArchitecturalUnderlaySource(
                kind: .png,
                resourcePath: "underlays/lease-plan.png",
                byteCount: 1,
                sha256Hex: String(repeating: "A", count: 64)
            )
        }
        expectReason(.nonPositiveValue) {
            try RoomArchitecturalUnderlaySource(
                kind: .png,
                resourcePath: "underlays/lease-plan.png",
                byteCount: 0,
                sha256Hex: validDigest
            )
        }
    }

    func testUnderlayRejectsOpacityOutsideZeroToOne() throws {
        let line = try calibration(first: (0, 0), second: (10, 0), realLengthMeters: 1)
        let source = try RoomArchitecturalUnderlaySource(
            kind: .png,
            resourcePath: "underlays/lease-plan.png",
            byteCount: 1,
            sha256Hex: validDigest
        )
        for opacity in [1.01, -0.01] {
            expectReason(.outOfRange) {
                try RoomArchitecturalUnderlay(
                    id: Fixtures.identifier("underlay.plan"),
                    source: source,
                    calibration: line,
                    opacity: opacity
                )
            }
        }
        expectReason(.nonFiniteValue) {
            try RoomArchitecturalUnderlay(
                id: Fixtures.identifier("underlay.plan"),
                source: source,
                calibration: line,
                opacity: .nan
            )
        }
        XCTAssertNoThrow(
            try RoomArchitecturalUnderlay(
                id: Fixtures.identifier("underlay.plan"),
                source: source,
                calibration: line,
                opacity: 1
            )
        )
    }

    // MARK: Scene persistence

    func testSceneStoresCalibratedUnderlaysAndRoundTripsThemByteForByte() throws {
        var underlays: [RoomArchitecturalUnderlay] = []
        for (index, fixture) in calibrationFixtures.enumerated() {
            let bytes = Data("synthetic \(fixture.kind.rawValue) bytes \(index)".utf8)
            underlays.append(
                try underlay(
                    id: "underlay.\(fixture.kind.rawValue)",
                    kind: fixture.kind,
                    resourcePath: fixture.resourcePath,
                    bytes: bytes,
                    calibration: calibration(
                        first: fixture.first,
                        second: fixture.second,
                        realLengthMeters: fixture.realLengthMeters,
                        anchor: fixture.anchor,
                        directionRadians: fixture.directionRadians
                    )
                )
            )
        }
        let scene = try Fixtures.makeScene(underlays: underlays)
        let encoded = try RoomArchitecturalSceneCodec.encode(scene)
        let decoded = try RoomArchitecturalSceneCodec.decode(encoded)
        XCTAssertEqual(decoded, scene)
        XCTAssertEqual(decoded.underlays.map(\.id.rawValue), ["underlay.jpeg", "underlay.pdf", "underlay.png"])
        XCTAssertEqual(try RoomArchitecturalSceneCodec.encode(decoded), encoded)
    }

    func testSceneWithoutUnderlaysKeepsLegacyEncodingUnchanged() throws {
        let scene = try Fixtures.pharmacyBay()
        let encoded = try RoomArchitecturalSceneCodec.encode(scene)
        let object = try JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        XCTAssertNotNil(object)
        XCTAssertNil(object?["underlays"], "An empty underlay list must not add bytes to existing scenes.")
    }

    func testSceneRejectsDuplicateUnderlayIdentifierAndMalformedUnderlayDocument() throws {
        let bytes = Data("synthetic png".utf8)
        let line = try calibration(first: (0, 0), second: (10, 0), realLengthMeters: 1)
        let first = try underlay(
            id: "underlay.plan",
            kind: .png,
            resourcePath: "underlays/a.png",
            bytes: bytes,
            calibration: line
        )
        let second = try underlay(
            id: "underlay.plan",
            kind: .png,
            resourcePath: "underlays/b.png",
            bytes: bytes,
            calibration: line
        )
        expectSceneError(.duplicateIdentifier(identifier: "underlay.plan")) {
            try Fixtures.makeScene(underlays: [first, second])
        }

        let scene = try Fixtures.makeScene(underlays: [first])
        let encoded = try RoomArchitecturalSceneCodec.encode(scene)
        let outOfRange = try mutateDocument(encoded) { object in
            var underlays = try XCTUnwrap(object["underlays"] as? [[String: Any]])
            var calibrationObject = try XCTUnwrap(underlays[0]["calibration"] as? [String: Any])
            calibrationObject["realLengthMeters"] = 0
            underlays[0]["calibration"] = calibrationObject
            object["underlays"] = underlays
        }
        XCTAssertThrowsError(try RoomArchitecturalSceneCodec.decode(outOfRange))

        let unknownMember = try mutateDocument(encoded) { object in
            var underlays = try XCTUnwrap(object["underlays"] as? [[String: Any]])
            underlays[0]["vendorTint"] = "#ffffff"
            object["underlays"] = underlays
        }
        XCTAssertThrowsError(try RoomArchitecturalSceneCodec.decode(unknownMember))
    }
}
