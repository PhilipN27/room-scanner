import XCTest
@testable import RoomScanCore

/// Declared physical repeats for the live Core records. Every record must match the repeat table, and every table
/// repeat must be a whole number of measured motifs.
final class RoomArchitecturalResourceRepeatTests: XCTestCase {
    private typealias Repeat = RoomArchitecturalResourceRepeat

    /// The bundled albedo resources that the factory palette and its canonical records draw.
    private static let coreAlbedoResourceIDs: Set<String> = [
        "builtin.paint.white",
        "builtin.metal.satin",
        "builtin.vinyl.cove",
        "builtin.metal.frame",
        "builtin.wood.trim",
        "builtin.wood.door",
        "builtin.glass.clear",
        "builtin.glass.frosted",
        "builtin.laminate.counter",
    ]

    /// Every live record generation can draw: the factory palette, then the canonical opening and grid records.
    private func liveRecords() throws -> [RoomPBRMaterial] {
        try RoomArchitecturalRoomFactory.Palette.materials() + RoomOpeningMaterialBindings.canonicalMaterials()
    }

    /// Describes each record whose declared repeat differs from the table, or whose resource the table does not list.
    private func repeatMismatches(_ records: [RoomPBRMaterial]) -> [String] {
        records.compactMap { record in
            let resource = record.albedoResourceID.rawValue
            guard let expected = Repeat.albedoRepeats[resource] else {
                return "\(record.id.rawValue) draws unlisted resource \(resource)"
            }
            guard record.uvScale != expected else {
                return nil
            }
            return "\(record.id.rawValue) declares \(record.uvScale.widthMeters) x \(record.uvScale.heightMeters) m, "
                + "expected \(expected.widthMeters) x \(expected.heightMeters) m"
        }
    }

    func testEveryLiveRecordDeclaresItsBundledResourceRepeat() throws {
        let records = try liveRecords()
        XCTAssertEqual(Set(records.map { $0.albedoResourceID.rawValue }), Self.coreAlbedoResourceIDs)
        XCTAssertEqual(repeatMismatches(records), [])
    }

    func testRepeatTableCoversCoreResourcesAndBothCalibratedSheets() {
        XCTAssertEqual(
            Set(Repeat.albedoRepeats.keys),
            Self.coreAlbedoResourceIDs.union(["builtin.floor.porcelain-gray-24", "builtin.ceiling.fissured-2x4"])
        )
        XCTAssertEqual(Repeat.albedoRepeats["builtin.vinyl.cove"], Repeat.threeFootRepeat)
        XCTAssertEqual(Repeat.albedoRepeats["builtin.floor.porcelain-gray-24"], Repeat.porcelainMotifRepeat)
        XCTAssertEqual(Repeat.albedoRepeats["builtin.ceiling.fissured-2x4"], Repeat.actMotifRepeat)
        let calibrated: Set<String> = ["builtin.vinyl.cove", "builtin.floor.porcelain-gray-24", "builtin.ceiling.fissured-2x4"]
        for (resource, uvScale) in Repeat.albedoRepeats where !calibrated.contains(resource) {
            XCTAssertEqual(uvScale, Repeat.fourFootRepeat, "\(resource) is a 4 ft field repeat")
        }
    }

    /// The porcelain and ACT repeats are whole multiples of the measured motif pitch, so the pitch is exact.
    func testCalibratedRepeatsAreWholeMotifsOfTheMeasuredPitch() throws {
        let porcelain = try XCTUnwrap(Repeat.albedoRepeats["builtin.floor.porcelain-gray-24"])
        XCTAssertEqual(porcelain.widthMeters / 8, 0.6096, accuracy: 1e-12, "eight 24 in motifs across")
        XCTAssertEqual(porcelain.heightMeters / 8, 0.6096, accuracy: 1e-12, "eight 24 in motifs down")
        let act = try XCTUnwrap(Repeat.albedoRepeats["builtin.ceiling.fissured-2x4"])
        XCTAssertEqual(act.widthMeters / 6, 0.6096, accuracy: 1e-12, "six 2 ft motifs across")
        XCTAssertEqual(act.heightMeters / 6, 1.2192, accuracy: 1e-12, "six 4 ft motifs down")
    }

    /// The restored 0.6096 m default is what the comparison reports, so the live records must not carry it.
    func testRestoredSixTenthsDefaultIsReportedAsMismatch() throws {
        let restored = RoomPBRMaterial.opaque(
            id: try RoomArchitecturalIdentifier(validating: "mat.opening.frame"),
            displayName: "Opening frame",
            albedoResourceID: try RoomArchitecturalIdentifier(validating: "builtin.metal.frame"),
            uvScale: RoomArchitecturalUVScale(widthMeters: 0.6096, heightMeters: 0.6096)
        )
        let mismatches = repeatMismatches([restored])
        XCTAssertEqual(mismatches.count, 1)
        XCTAssertTrue(mismatches.first?.hasPrefix("mat.opening.frame declares 0.6096 x 0.6096 m") ?? false, mismatches.joined())
    }
}
