import Foundation
import XCTest
@testable import RoomScanCore

/// Shared builders for pharmacy fixture tests.
///
/// Every length is an exact inch value converted through `RoomArchitecturalUnits`, so the test
/// inputs carry the same canonical bits that production stores and persists.
enum RoomPharmacyFixtureTestSupport {
    typealias Catalog = RoomPharmacyFixtureCatalog

    static let finishMaterial = "mat.test.finish"

    static func inches(_ value: Double) throws -> Double {
        try RoomArchitecturalUnits.meters(fromInches: value)
    }

    static func identifier(_ value: String) throws -> RoomArchitecturalIdentifier {
        try RoomArchitecturalIdentifier(validating: value)
    }

    static func placement(x: Double = 0, z: Double = 0) throws -> RoomPlacedFixturePlacement {
        RoomPlacedFixturePlacement(
            center: RoomArchitecturalPlanPoint(x: try inches(x), z: try inches(z)),
            elevationMeters: 0,
            rotationRadians: 0
        )
    }

    /// One assignment per catalog material slot, all pointing at the shared test finish.
    static func assignments(
        for id: RoomPharmacyFixtureID,
        material: String = finishMaterial
    ) throws -> [RoomPharmacyMaterialAssignment] {
        try Catalog.entry(for: id).materialSlots.map { slot in
            RoomPharmacyMaterialAssignment(slot: slot, materialID: try identifier(material))
        }
    }

    /// The catalog default for `id`, with selected lengths and options replaced.
    ///
    /// `removing` drops option keys entirely, which is how missing-option controls are built.
    static func variant(
        _ id: RoomPharmacyFixtureID,
        widthInches: Double? = nil,
        depthInches: Double? = nil,
        heightInches: Double? = nil,
        options overrides: [String: RoomPharmacyOptionValue] = [:],
        removing: [String] = []
    ) throws -> RoomPharmacyFixtureVariant {
        guard case let .standard(base) = Catalog.defaultVariant(for: id) else {
            throw RoomPharmacyFixtureTestError.notStandard(id.rawValue)
        }
        var options = base.options
        for key in removing {
            options.removeValue(forKey: key)
        }
        for (key, value) in overrides {
            options[key] = value
        }
        return .standard(
            RoomPharmacyStandardVariant(
                widthMeters: try widthInches.map(inches) ?? base.widthMeters,
                depthMeters: try depthInches.map(inches) ?? base.depthMeters,
                heightMeters: try heightInches.map(inches) ?? base.heightMeters,
                options: options
            )
        )
    }

    /// A placed fixture with every catalog material slot assigned to the shared finish.
    static func placed(
        _ id: RoomPharmacyFixtureID,
        variant: RoomPharmacyFixtureVariant,
        name: String = "fixture.test",
        x: Double = 0,
        z: Double = 0
    ) throws -> RoomPlacedFixture {
        try RoomPlacedFixture(
            id: identifier(name),
            fixtureID: id,
            placement: placement(x: x, z: z),
            variant: variant,
            materialAssignments: assignments(for: id)
        )
    }

    /// A placed fixture at its catalog default dimensions and options.
    static func defaultPlaced(_ id: RoomPharmacyFixtureID, name: String = "fixture.test") throws -> RoomPlacedFixture {
        try placed(id, variant: Catalog.defaultVariant(for: id), name: name)
    }

    /// The catalog default Rx counter, or a failure when the default is not a counter.
    static func defaultRxCounter() throws -> RoomPharmacyRxCounterVariant {
        guard case let .rxCounter(counter) = Catalog.defaultVariant(for: .rxCounter) else {
            throw RoomPharmacyFixtureTestError.notRxCounter
        }
        return counter
    }

    /// Asserts that building the placed fixture fails with an invalid-value error.
    static func expectRejected(
        _ id: RoomPharmacyFixtureID,
        _ build: () throws -> RoomPharmacyFixtureVariant,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        do {
            let variant = try build()
            _ = try placed(id, variant: variant)
            XCTFail("Expected \(id.rawValue) to reject the variant", file: file, line: line)
        } catch RoomArchitecturalSceneError.invalid {
            // Typed rejection before commit.
        } catch {
            XCTFail("Expected an invalid-value rejection for \(id.rawValue), got \(error)", file: file, line: line)
        }
    }

    /// Asserts that building the placed fixture succeeds.
    static func expectAccepted(
        _ id: RoomPharmacyFixtureID,
        _ build: () throws -> RoomPharmacyFixtureVariant,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        do {
            let variant = try build()
            _ = try placed(id, variant: variant)
        } catch {
            XCTFail("Expected \(id.rawValue) to accept the variant, got \(error)", file: file, line: line)
        }
    }

    static func encodeJSON<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }
}

enum RoomPharmacyFixtureTestError: Error {
    case notStandard(String)
    case notRxCounter
}
