import Foundation
import XCTest
@testable import RoomScanCore

/// Accessible Rx counter geometry (VAL-MESH-010, VAL-MESH-015): the 42-inch transaction surface, the
/// physically stepped 34-inch section, and unobstructed approach and knee volumes, measured from mesh
/// positions in every straight and L-shaped variant.
final class RoomPharmacyRxCounterAssemblyTests: XCTestCase {
    typealias Support = RoomPharmacyAssemblyTestSupport

    private func inches(_ value: Double) throws -> Double {
        try Support.inch(value)
    }

    private func parts(_ counter: RoomPharmacyRxCounterVariant) throws -> [RoomPharmacyAssemblyPart] {
        let fixture = try RoomPlacedFixture(
            id: RoomPharmacyFixtureTestSupport.identifier("fixture.rx.counter"),
            fixtureID: .rxCounter,
            placement: RoomPlacedFixturePlacement(
                center: RoomArchitecturalPlanPoint(x: 0, z: 0),
                elevationMeters: 0,
                rotationRadians: 0
            ),
            variant: .rxCounter(counter),
            materialAssignments: RoomPharmacyFixtureTestSupport.assignments(for: .rxCounter)
        )
        return try RoomPharmacyFixtureAssembly.parts(for: fixture)
    }

    private func variant(
        shape: RoomPharmacyRxCounterShape = .straight,
        run: Double = 96,
        returnLength: Double? = nil,
        depth: Double = 24,
        start: Double = 0,
        width: Double = 36,
        height: Double = 34,
        kneeHeight: Double = 27,
        divider: Double = 60,
        storage: Double = 13
    ) throws -> RoomPharmacyRxCounterVariant {
        let returnMeters: Double?
        if let returnLength {
            returnMeters = try inches(returnLength)
        } else {
            returnMeters = nil
        }
        return RoomPharmacyRxCounterVariant(
            shape: shape,
            runLengthMeters: try inches(run),
            returnLengthMeters: returnMeters,
            depthMeters: try inches(depth),
            transactionLevelMeters: try inches(42),
            accessibleSection: RoomPharmacyAccessibleSection(
                startMeters: try inches(start),
                widthMeters: try inches(width),
                heightMeters: try inches(height),
                approachDepthMeters: try inches(48),
                kneeClearanceDepthMeters: try inches(11),
                kneeClearanceHeightMeters: try inches(kneeHeight)
            ),
            privacyDividerHeightMeters: try inches(divider),
            storageDepthMeters: try inches(storage)
        )
    }

    private func supportedVariants() throws -> [(String, RoomPharmacyRxCounterVariant)] {
        [
            ("straight default", try variant()),
            ("L-shaped", try variant(shape: .lShaped, run: 120, returnLength: 48, depth: 24)),
            ("offset section", try variant(run: 120, depth: 24, start: 24, width: 36, height: 30, divider: 66)),
            ("thin section at knee height", try variant(run: 96, width: 36, height: 27, kneeHeight: 27)),
            ("deep straight", try variant(run: 192, depth: 30, start: 120, width: 48, height: 34, storage: 19)),
        ]
    }

    /// Asserts the step, the 42-inch surface, and the clear volumes for one variant. Counter
    /// coordinates are centered on the run, so the section runs from `left` to `right` along X.
    private func assertPhysicallyStepped(
        _ label: String,
        _ counter: RoomPharmacyRxCounterVariant,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let parts = try parts(counter)
        let section = counter.accessibleSection
        let left = section.startMeters - counter.runLengthMeters / 2
        let right = left + section.widthMeters
        let front = -counter.depthMeters / 2
        let level = counter.transactionLevelMeters
        let topThickness = try inches(1.5)

        let transaction = try XCTUnwrap(Support.envelope(
            Support.select(parts, component: .transactionTop, slot: .counterTop).map(\.mesh)
        ), label, file: file, line: line)
        XCTAssertEqual(transaction.hi.y, level, accuracy: Support.tolerance, "\(label) 42-inch surface", file: file, line: line)

        let accessibleTop = try XCTUnwrap(Support.envelope(
            Support.select(parts, component: .accessibleSection, slot: .accessibleTop).map(\.mesh)
        ), label, file: file, line: line)
        XCTAssertEqual(accessibleTop.hi.y, section.heightMeters, accuracy: Support.tolerance, label, file: file, line: line)
        XCTAssertLessThanOrEqual(accessibleTop.hi.y, try inches(34) + Support.tolerance, label, file: file, line: line)
        XCTAssertGreaterThanOrEqual(accessibleTop.hi.y, try inches(27), label, file: file, line: line)
        XCTAssertEqual(accessibleTop.lo.x, left, accuracy: Support.tolerance, label, file: file, line: line)
        XCTAssertEqual(accessibleTop.hi.x, right, accuracy: Support.tolerance, label, file: file, line: line)
        XCTAssertGreaterThanOrEqual(accessibleTop.size.x, try inches(36) - Support.tolerance, label, file: file, line: line)

        // The step: a transaction body begins at the section's right edge and stands higher than the
        // section body that ends there.
        let transactionBody = Support.select(parts, component: .transactionTop, slot: .frame).map(\.mesh)
        let sectionBody = Support.select(parts, component: .accessibleSection, slot: .frame).map(\.mesh)
        XCTAssertTrue(transactionBody.contains {
            abs((Support.envelope([$0])?.lo.x ?? .nan) - right) < Support.tolerance
                && abs(Support.maxY($0) - (level - topThickness)) < Support.tolerance
        }, "\(label) transaction body steps up at the section edge", file: file, line: line)
        XCTAssertTrue(sectionBody.contains {
            abs((Support.envelope([$0])?.hi.x ?? .nan) - right) < Support.tolerance
                && abs(Support.maxY($0) - (section.heightMeters - topThickness)) < Support.tolerance
        }, "\(label) section body ends at the step", file: file, line: line)

        // Knee and approach volumes must hold no part of the counter, including the section itself.
        let knee = Support.Envelope(
            lo: SIMD3(left, 0, front),
            hi: SIMD3(right, section.kneeClearanceHeightMeters, front + section.kneeClearanceDepthMeters)
        )
        let approach = Support.Envelope(
            lo: SIMD3(left, 0, front - section.approachDepthMeters),
            hi: SIMD3(right, try inches(80), front)
        )
        for part in parts {
            let envelope = try XCTUnwrap(Support.envelope([part.mesh]))
            XCTAssertFalse(Support.overlaps(envelope, knee), "\(label) \(part.mesh.name) enters the knee volume", file: file, line: line)
            XCTAssertFalse(Support.overlaps(envelope, approach), "\(label) \(part.mesh.name) enters the approach", file: file, line: line)
        }

        // The divider and storage stay beyond the section's right edge.
        for part in Support.select(parts, component: .privacyDivider, slot: .glass) + Support.select(parts, component: .underCounterStorage, slot: .interior) {
            let envelope = try XCTUnwrap(Support.envelope([part.mesh]))
            XCTAssertGreaterThanOrEqual(envelope.lo.x, right - Support.tolerance, "\(label) \(part.mesh.name)", file: file, line: line)
        }
    }

    func testEveryStraightAndLShapedVariantHasA42InchSurfaceAndAStepped34InchSection() throws {
        for (label, counter) in try supportedVariants() {
            try assertPhysicallyStepped(label, counter)
        }
    }

    func testLShapedReturnLegExtendsFromTheRunEndAwayFromTheAccessibleSection() throws {
        let counter = try variant(shape: .lShaped, run: 120, returnLength: 48, depth: 24)
        let parts = try parts(counter)
        // The return leg stands behind the far end of the run, from the back line to the back line plus its length.
        let returnBackZ = counter.depthMeters / 2 + (try inches(48))
        let returnLeg = try XCTUnwrap(Support.envelope(
            Support.select(parts, component: .transactionTop, slot: .counterTop)
                .map(\.mesh)
                .filter { abs(Support.maxZ($0) - returnBackZ) < Support.tolerance }
        ))
        XCTAssertEqual(returnLeg.hi.x, counter.runLengthMeters / 2, accuracy: Support.tolerance)
        XCTAssertEqual(returnLeg.lo.x, counter.runLengthMeters / 2 - counter.depthMeters, accuracy: Support.tolerance)
        XCTAssertEqual(returnLeg.lo.z, counter.depthMeters / 2, accuracy: Support.tolerance, "return leg starts at the back line")
        XCTAssertGreaterThanOrEqual(
            returnLeg.lo.x,
            counter.accessibleSection.startMeters + counter.accessibleSection.widthMeters - counter.runLengthMeters / 2 - Support.tolerance
        )
    }

    func testUniformFortyTwoInchSectionAndOversizedSectionAreRejectedByValidation() throws {
        XCTAssertThrowsError(try RoomPlacedFixture(
            id: RoomPharmacyFixtureTestSupport.identifier("fixture.rx.uniform"),
            fixtureID: .rxCounter,
            placement: RoomPlacedFixturePlacement(center: RoomArchitecturalPlanPoint(x: 0, z: 0), elevationMeters: 0, rotationRadians: 0),
            variant: .rxCounter(try variant(height: 42)),
            materialAssignments: RoomPharmacyFixtureTestSupport.assignments(for: .rxCounter)
        ), "an accessible section at 42 inches is not accessible")
        XCTAssertThrowsError(try RoomPlacedFixture(
            id: RoomPharmacyFixtureTestSupport.identifier("fixture.rx.narrow"),
            fixtureID: .rxCounter,
            placement: RoomPlacedFixturePlacement(center: RoomArchitecturalPlanPoint(x: 0, z: 0), elevationMeters: 0, rotationRadians: 0),
            variant: .rxCounter(try variant(width: 35)),
            materialAssignments: RoomPharmacyFixtureTestSupport.assignments(for: .rxCounter)
        ), "a 35-inch section is narrower than 36 inches")
    }
}
