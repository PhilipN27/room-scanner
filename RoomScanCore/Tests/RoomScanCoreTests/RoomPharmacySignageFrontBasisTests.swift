import Foundation
import XCTest
@testable import RoomScanCore

/// Front-view readability of the seven extruded bulkhead sign labels (VAL-MESH-014, M2-B15).
///
/// Production letters are read through `RoomPharmacySignageFrontOracle`, which probes generated triangles
/// rather than stroke parameters. Controls are built from a test-owned reference sign, so they do not depend
/// on the production state they are meant to judge.
final class RoomPharmacySignageFrontBasisTests: XCTestCase {
    typealias Support = RoomPharmacyAssemblyTestSupport
    typealias Oracle = RoomPharmacySignageFrontOracle
    typealias Vector = SIMD3<Double>

    private let labels = [
        "PHARMACY", "PRESCRIPTION DROP-OFF", "PICK-UP", "CONSULTATION", "IMMUNIZATIONS", "RESTROOM", "EXIT",
    ]

    private func letterDepth() throws -> Double {
        try Support.inch(0.75)
    }

    private func cellSize() throws -> Double {
        try Support.inch(0.5)
    }

    private func signParts(_ label: String, illumination: String = "backlit") throws -> [Support.Part] {
        let variant = try Support.standard(.signageBulkhead, options: [
            "signText": .choice(label),
            "illumination": .choice(illumination),
        ])
        return try Support.parts(.signageBulkhead, variant: variant)
    }

    private func letters(_ parts: [Support.Part]) -> [Oracle.Triangle] {
        Oracle.triangles(Support.meshes(parts, .channelLetters))
    }

    /// Checks letters in the local frame, with the lattice taken from their own screen extent.
    private func localReport(_ letters: [Oracle.Triangle], expected: [[Bool]]) throws -> Oracle.Report {
        Oracle.check(
            expected: expected,
            letters: letters,
            view: Oracle.localView,
            lattice: Oracle.lattice(of: letters, in: Oracle.localView),
            letterDepth: try letterDepth(),
            localZRange: Oracle.depthRange(of: letters),
            toLocal: { $0 }
        )
    }

    private func referenceSign(for text: String) throws -> (letters: [Oracle.Triangle], lattice: Oracle.Lattice) {
        try Oracle.referenceSign(for: Oracle.raster(for: text), cellSize: try cellSize(), depth: try letterDepth())
    }

    private func placedSign(_ label: String, rotation: Double, origin: Vector) throws -> RoomPlacedFixture {
        try RoomPlacedFixture(
            id: RoomPharmacyFixtureTestSupport.identifier("fixture.signage.placed"),
            fixtureID: .signageBulkhead,
            placement: RoomPlacedFixturePlacement(
                center: RoomArchitecturalPlanPoint(x: origin.x, z: origin.z),
                elevationMeters: origin.y,
                rotationRadians: rotation
            ),
            variant: try Support.standard(.signageBulkhead, options: ["signText": .choice(label)]),
            materialAssignments: try RoomPharmacyFixtureTestSupport.assignments(for: .signageBulkhead),
            swing: nil
        )
    }

    private func rowText(_ row: [Bool]) -> String {
        String(row.map { $0 ? "#" : "." })
    }

    func testOracleAcceptsItsOwnReferenceSign() throws {
        for label in labels {
            let expected = Oracle.raster(for: label)
            let reference = try referenceSign(for: label)
            let report = Oracle.check(
                expected: expected,
                letters: reference.letters,
                view: Oracle.localView,
                lattice: reference.lattice,
                letterDepth: try letterDepth(),
                localZRange: Oracle.depthRange(of: reference.letters),
                toLocal: { $0 }
            )
            XCTAssertTrue(report.isClean, "\(label) reference sign must pass the probe")
        }
    }

    func testEveryLabelReadsLeftToRightFromItsExposedFace() throws {
        for label in labels {
            for illumination in ["backlit", "halo-lit"] {
                let report = try localReport(
                    letters(try signParts(label, illumination: illumination)),
                    expected: Oracle.raster(for: label)
                )
                XCTAssertEqual(Array(report.mismatches.prefix(5)), [], "\(label) \(illumination) cell occupancy")
                XCTAssertEqual(Array(report.depthFailures.prefix(5)), [], "\(label) \(illumination) letter depth")
                XCTAssertEqual(Array(report.frameFailures.prefix(5)), [], "\(label) \(illumination) local frame")
            }
        }
    }

    func testRotatedElevatedPlacementReadsFromItsVisibleFaceAfterWorldToLocal() throws {
        let rotation = 0.75
        let origin = Vector(try Support.inch(120), try Support.inch(40), try Support.inch(48))
        let view = Oracle.placedView(rotation: rotation, origin: origin)
        for label in labels {
            let fixture = try placedSign(label, rotation: rotation, origin: origin)
            let local = letters(try RoomPharmacyFixtureAssembly.localParts(for: fixture))
            let placed = letters(try RoomPharmacyFixtureAssembly.parts(for: fixture))
            let report = Oracle.check(
                expected: Oracle.raster(for: label),
                letters: placed,
                view: view,
                lattice: Oracle.lattice(of: local, in: Oracle.localView),
                letterDepth: try letterDepth(),
                localZRange: Oracle.depthRange(of: local),
                toLocal: { Oracle.localPoint(ofWorld: $0, rotation: rotation, origin: origin) }
            )
            XCTAssertEqual(Array(report.mismatches.prefix(5)), [], "\(label) rotated cell occupancy")
            XCTAssertEqual(Array(report.depthFailures.prefix(5)), [], "\(label) rotated letter depth")
            XCTAssertEqual(Array(report.frameFailures.prefix(5)), [], "\(label) rotated world-to-local frame")
        }
    }

    func testMirroredFlattenedBoxAndBackwardReferencesFailTheOracle() throws {
        for label in labels {
            let expected = Oracle.raster(for: label)
            let reference = try referenceSign(for: label).letters

            // Mirroring the correct reading in X is the old +X visible-face basis.
            let mirrored = try localReport(Oracle.mirrored(reference), expected: expected)
            XCTAssertFalse(mirrored.mismatches.isEmpty, "\(label) mirrored basis must fail")

            let flattened = try localReport(Oracle.flattened(reference), expected: expected)
            XCTAssertFalse(flattened.isClean, "\(label) flattened letters must fail")

            let box = try localReport(try Oracle.box(around: reference), expected: expected)
            XCTAssertFalse(box.mismatches.isEmpty, "\(label) generic box must fail")

            let backward = try referenceSign(for: String(label.reversed())).letters
            let backwardReport = try localReport(backward, expected: expected)
            XCTAssertFalse(backwardReport.mismatches.isEmpty, "\(label) backward reading must fail")
        }
    }

    func testProducedLettersDoNotReadBackward() throws {
        for label in labels {
            let reversed = String(label.reversed())
            let report = try localReport(letters(try signParts(label)), expected: Oracle.raster(for: reversed))
            XCTAssertFalse(report.mismatches.isEmpty, "\(label) must not read as \(reversed)")
        }
    }

    func testOracleRasterMatchesTheWrittenExitRows() {
        let raster = Oracle.raster(for: "EXIT")
        XCTAssertEqual(raster.count, 7)
        XCTAssertEqual(rowText(raster[0]), "#####.#...#.#####.#####")
        XCTAssertEqual(rowText(raster[6]), "#####.#...#.#####...#..")
    }
}
