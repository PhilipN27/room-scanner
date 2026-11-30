import Foundation
import XCTest
@testable import RoomScanCore

/// Authored Rx counter extents that stay real at the supported placements (VAL-MESH-010, VAL-MESH-015, round-9 B11).
/// The authored values are sub-nanometre starts and storage depths, a full-depth knee one representable step below the
/// section height, and knees one representable step shallower than a 0.625 m depth. Expected placed boxes use the one
/// addition that fixture placement performs, so every comparison is exact. The body and top behind the knee are checked
/// by `RoomPharmacyRxRearOracle`, which compares their depth faces with the exact knee back and rear bound.
final class RoomPharmacyRxAuthoredExtentTests: XCTestCase {
    private typealias O = RoomPharmacyRetrievalOracle
    private typealias Support = RoomPharmacyAssemblyTestSupport
    private typealias Part = RoomPharmacyAssemblyPart
    private typealias Envelope = RoomPharmacyAssemblyTestSupport.Envelope
    private typealias Vector = SIMD3<Double>
    private typealias Layout = RoomPharmacyRxCounterLayout
    private typealias CounterOracle = RoomPharmacyRxCounterOracle

    /// A plan center in canonical meters, as the fixture placement stores it.
    private struct Center: CustomStringConvertible {
        let x: Double
        let z: Double

        var description: String { "(\(x), \(z))" }
    }

    /// The existing straight and L test placements in inches, and the meter center of the round-8 witnesses.
    private let straightInches: [(Double, Double)] = [(72, 30), (72, 60), (72, 72), (48, 60)]
    private let lShapedInches: [(Double, Double)] = [(60, 30), (60, 60)]
    private let witnessCenter = Center(x: 1.2192, z: 0.5)
    private let origin = Center(x: 0, z: 0)

    /// 2^-41 m, about 0.45 picometres. It is far above the rounding of any half-run in the declared ranges.
    private let subNanometreMeters = 0x1p-41

    // MARK: Helpers

    private func inch(_ value: Double) throws -> Double {
        try Support.inch(value)
    }

    private func centers(_ pairs: [(Double, Double)]) throws -> [Center] {
        try pairs.map { Center(x: try inch($0.0), z: try inch($0.1)) }
    }

    private func fixture(_ variant: RoomPharmacyRxCounterVariant, at center: Center) throws -> RoomPlacedFixture {
        try RoomPlacedFixture(
            id: RoomPharmacyFixtureTestSupport.identifier("fixture.rx.authored"),
            fixtureID: .rxCounter,
            placement: RoomPlacedFixturePlacement(
                center: RoomArchitecturalPlanPoint(x: center.x, z: center.z),
                elevationMeters: 0,
                rotationRadians: 0
            ),
            variant: .rxCounter(variant),
            materialAssignments: RoomPharmacyFixtureTestSupport.assignments(for: .rxCounter, material: "mat.wall.paint")
        )
    }

    /// The placed parts of the counter. Every part keeps its exact placed coordinates, and collapsed parts are omitted.
    private func parts(_ variant: RoomPharmacyRxCounterVariant, at center: Center) throws -> [Part] {
        try RoomPharmacyFixtureAssembly.parts(for: try fixture(variant, at: center))
    }

    /// The meshes the public scene generator emits for the counter. Generation throws on any degenerate triangle, so a
    /// successful call shows that no emitted placed body collapsed.
    private func generated(_ variant: RoomPharmacyRxCounterVariant, at center: Center) throws -> [RoomNeutralMesh] {
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay(fixtures: [try fixture(variant, at: center)])
        let output = try RoomNeutralSceneGenerator.generate(scene)
        return output.meshes.map(\.mesh).filter { $0.name.hasPrefix("fixture.rx.authored.") }
    }

    /// The bounds of an axis-aligned box part. Any other shape returns nil, so it cannot pass an exact comparison.
    private func box(_ part: Part) -> Envelope? {
        CounterOracle.box(part)
    }

    private func boxes(_ parts: [Part], _ component: Support.Component, _ slot: Support.Slot) -> [Envelope] {
        CounterOracle.boxes(parts, component, slot)
    }

    /// Same boxes in any order. Two boxes can share a low edge, so sorting on it is not a stable identity.
    private func assertSameBoxes(
        _ actual: [Envelope],
        _ expected: [Envelope],
        _ message: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        CounterOracle.assertSameBoxes(actual, expected, message, file: file, line: line)
    }

    /// A local box moved to a plan center with the same additions as the placement. The elevation is zero, so y stays.
    private func placed(_ box: Envelope, at center: Center) -> Envelope {
        CounterOracle.placed(box, x: center.x, z: center.z)
    }

    /// Meshes that are not closed, outward solids with positive signed volume and no degenerate triangle.
    private func closedOutwardFailures(_ meshes: [RoomNeutralMesh]) -> [String] {
        CounterOracle.closedOutwardFailures(meshes)
    }

    /// Parts that share volume with the open knee void at a center. Every comparison is exact.
    private func kneeVoidFailures(_ parts: [Part], _ variant: RoomPharmacyRxCounterVariant, at center: Center) -> [String] {
        CounterOracle.kneeVoidFailures(parts, variant, x: center.x, z: center.z)
    }

    private func assertRejected(
        _ reason: RoomArchitecturalValidationReason,
        _ variant: RoomPharmacyRxCounterVariant,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertThrowsError(try fixture(variant, at: origin), file: file, line: line) { error in
            guard case RoomArchitecturalSceneError.invalid(_, let actual) = error else {
                return XCTFail("Expected a typed rejection, got \(error)", file: file, line: line)
            }
            XCTAssertEqual(actual, reason, file: file, line: line)
        }
    }

    // MARK: Sub-nanometre authored start and storage

    func testSubNanometreAuthoredStartEmitsBothTransactionTopsWithDistinctPlacedFacesAtEveryStraightPlacement() throws {
        var layout = try Layout.catalog()
        layout.start = subNanometreMeters
        let variant = layout.variant
        let half = layout.run / 2
        let front = -layout.depth / 2
        let back = layout.depth / 2
        let left = layout.start - half
        let right = left + layout.width
        let level = layout.transaction
        let bodyTop = try level - inch(1.5)
        let runs = [
            Envelope(lo: Vector(-half, bodyTop, front), hi: Vector(left, level, back)),
            Envelope(lo: Vector(right, bodyTop, front), hi: Vector(half, level, back)),
        ]
        let local = try parts(variant, at: origin)
        assertSameBoxes(boxes(local, .transactionTop, .counterTop), runs, "both runs at the origin")
        for center in try centers(straightInches) {
            let placedParts = try parts(variant, at: center)
            assertSameBoxes(
                boxes(placedParts, .transactionTop, .counterTop),
                runs.map { placed($0, at: center) },
                "both transaction tops at \(center)"
            )
            XCTAssertEqual(closedOutwardFailures(try generated(variant, at: center)), [], "closed solids at \(center)")
        }
    }

    func testSubNanometreAuthoredStartOnAnLShapedCounterEmitsItsLeftTopAtEveryPlacement() throws {
        var layout = try Layout.catalog(shape: .lShaped, returnInches: 48)
        layout.run = try inch(120)
        layout.start = subNanometreMeters
        let variant = layout.variant
        let half = layout.run / 2
        let front = -layout.depth / 2
        let back = layout.depth / 2
        let returnBack = back + (layout.returnLength ?? 0)
        let left = layout.start - half
        let right = left + layout.width
        let level = layout.transaction
        let bodyTop = try level - inch(1.5)
        let runs = [
            Envelope(lo: Vector(-half, bodyTop, front), hi: Vector(left, level, back)),
            Envelope(lo: Vector(right, bodyTop, front), hi: Vector(half, level, back)),
            Envelope(lo: Vector(half - layout.depth, bodyTop, back), hi: Vector(half, level, returnBack)),
        ]
        let local = try parts(variant, at: origin)
        assertSameBoxes(boxes(local, .transactionTop, .counterTop), runs, "the L runs at the origin")
        for center in try centers(lShapedInches) {
            let placedParts = try parts(variant, at: center)
            assertSameBoxes(
                boxes(placedParts, .transactionTop, .counterTop),
                runs.map { placed($0, at: center) },
                "the L tops at \(center)"
            )
            XCTAssertEqual(closedOutwardFailures(try generated(variant, at: center)), [], "closed solids at \(center)")
        }
    }

    func testSubNanometreAuthoredStorageEmitsItsBinWithAnOpenRetrievalChannelOnBothShapes() throws {
        for shape in [RoomPharmacyRxCounterShape.straight, .lShaped] {
            var layout = try Layout.catalog(shape: shape, returnInches: shape == .lShaped ? 48 : nil)
            if shape == .lShaped {
                layout.run = try inch(120)
            }
            layout.storage = subNanometreMeters
            let variant = layout.variant
            let half = layout.run / 2
            let back = layout.depth / 2
            let panel = try inch(0.75)
            let bodyTop = try layout.transaction - inch(1.5)
            // The bin's run is the first run of a straight counter and the return leg of an L.
            let run: (x: (Double, Double), rearZ: Double)
            if shape == .straight {
                let left = layout.start - half
                run = (x: (left + layout.width, half), rearZ: back)
            } else {
                run = (x: (half - layout.depth, half), rearZ: back + (layout.returnLength ?? 0))
            }
            let endPanel = min(panel, (run.x.1 - run.x.0) / 4)
            let interior = (run.x.0 + endPanel, run.x.1 - endPanel)
            let bin = Envelope(
                lo: Vector(interior.0, 2 * panel, run.rearZ - layout.storage),
                hi: Vector(interior.1, bodyTop - panel, run.rearZ)
            )
            let local = try parts(variant, at: origin)
            assertSameBoxes(boxes(local, .underCounterStorage, .interior), [bin], "\(shape) bin at the origin")
            XCTAssertTrue(
                Support.select(local, component: .underCounterStorage, slot: .interior).allSatisfy {
                    CounterOracle.exactlyOpenChannel($0, among: local)
                },
                "\(shape) exact retrieval channel at the origin"
            )
            let placements = try centers(shape == .straight ? straightInches : lShapedInches)
            for center in placements {
                let placedParts = try parts(variant, at: center)
                let storage = Support.select(placedParts, component: .underCounterStorage, slot: .interior)
                XCTAssertEqual(storage.count, 1, "\(shape) keeps one bin at \(center)")
                assertSameBoxes(boxes(placedParts, .underCounterStorage, .interior), [placed(bin, at: center)], "\(shape) bin at \(center)")
                XCTAssertTrue(storage.allSatisfy { O.exposed($0, among: placedParts) }, "\(shape) open retrieval channel at \(center)")
                XCTAssertTrue(
                    storage.allSatisfy { CounterOracle.exactlyOpenChannel($0, among: placedParts) },
                    "\(shape) exact retrieval channel at \(center)"
                )
                XCTAssertEqual(closedOutwardFailures(try generated(variant, at: center)), [], "\(shape) closed solids at \(center)")
            }
        }
    }

    // MARK: Authored intervals beside the residue band

    func testFiftyInchRunWithTwoInchStartEmitsOnlyTheAuthoredLeftTop() throws {
        // The section's far edge lands on the run's far end, so the calculated right remainder is exact-fit roundoff. It
        // emits no run, and the authored two-inch start still emits the left top.
        var layout = try Layout.catalog()
        layout.run = try inch(50)
        layout.start = try inch(2)
        layout.width = try inch(48)
        let variant = layout.variant
        let half = layout.run / 2
        let front = -layout.depth / 2
        let back = layout.depth / 2
        let left = layout.start - half
        let level = layout.transaction
        let bodyTop = try level - inch(1.5)
        let leftRun = Envelope(lo: Vector(-half, bodyTop, front), hi: Vector(left, level, back))
        let local = try parts(variant, at: origin)
        assertSameBoxes(boxes(local, .transactionTop, .counterTop), [leftRun], "only the authored left top is built")
        let section = boxes(local, .accessibleSection, .accessibleTop)
        XCTAssertEqual(section.count, 1, "one accessible top")
        XCTAssertEqual(section.first?.lo.x, left, "the section starts at its authored start")
        XCTAssertLessThanOrEqual(section.first?.hi.x ?? .infinity, half + Support.tolerance, "the section stays within the run")
        for center in try centers(straightInches) {
            let placedParts = try parts(variant, at: center)
            assertSameBoxes(
                boxes(placedParts, .transactionTop, .counterTop),
                [placed(leftRun, at: center)],
                "the left top at \(center)"
            )
            XCTAssertEqual(closedOutwardFailures(try generated(variant, at: center)), [], "closed solids at \(center)")
        }
    }

    // MARK: Knee boundaries

    func testFullDepthKneeOneRepresentableStepBelowTheSectionHeightKeepsItsCapAtEveryPlacement() throws {
        for shape in [RoomPharmacyRxCounterShape.straight, .lShaped] {
            var layout = try Layout.catalog(shape: shape, returnInches: shape == .lShaped ? 48 : nil)
            layout.run = try inch(shape == .straight ? 96 : 120)
            layout.knee = layout.height.nextDown
            layout.kneeDepth = layout.depth
            layout.storage = try inch(1e-8)
            let variant = layout.variant
            let half = layout.run / 2
            let front = -layout.depth / 2
            let back = layout.depth / 2
            let left = layout.start - half
            let right = left + layout.width
            let cap = Envelope(lo: Vector(left, layout.knee, front), hi: Vector(right, layout.height, back))
            let local = try parts(variant, at: origin)
            assertSameBoxes(boxes(local, .accessibleSection, .accessibleTop), [cap], "\(shape) cap at the origin")
            XCTAssertEqual(boxes(local, .accessibleSection, .frame), [], "\(shape) has no body behind a full-depth knee")
            XCTAssertEqual(kneeVoidFailures(local, variant, at: origin), [], "\(shape) knee void at the origin")
            for center in try centers(shape == .straight ? straightInches : lShapedInches) {
                let placedParts = try parts(variant, at: center)
                assertSameBoxes(
                    boxes(placedParts, .accessibleSection, .accessibleTop),
                    [placed(cap, at: center)],
                    "\(shape) cap at \(center)"
                )
                XCTAssertEqual(kneeVoidFailures(placedParts, variant, at: center), [], "\(shape) knee void at \(center)")
                XCTAssertEqual(closedOutwardFailures(try generated(variant, at: center)), [], "\(shape) closed solids at \(center)")
            }
        }
    }

    func testEqualHeightKneeOneStepShallowOfAMeterDepthKeepsItsTopAndBodyAtEveryPlacement() throws {
        for shape in [RoomPharmacyRxCounterShape.straight, .lShaped] {
            var layout = try Layout.catalog(shape: shape, returnInches: shape == .lShaped ? 48 : nil)
            layout.run = try inch(shape == .straight ? 96 : 120)
            layout.depth = 0.625
            layout.knee = layout.height
            layout.kneeDepth = layout.depth.nextDown
            layout.storage = try inch(1e-8)
            let variant = layout.variant
            let half = layout.run / 2
            let front = -layout.depth / 2
            let back = layout.depth / 2
            let kneeBack = front + layout.kneeDepth
            let left = layout.start - half
            let right = left + layout.width
            let bodyTop = try layout.height - inch(1.5)
            let top = Envelope(lo: Vector(left, bodyTop, kneeBack), hi: Vector(right, layout.height, back))
            let body = Envelope(lo: Vector(left, 0, kneeBack), hi: Vector(right, bodyTop, back))
            let local = try parts(variant, at: origin)
            assertSameBoxes(boxes(local, .accessibleSection, .accessibleTop), [top], "\(shape) remaining top at the origin")
            assertSameBoxes(boxes(local, .accessibleSection, .frame), [body], "\(shape) body under it at the origin")
            XCTAssertEqual(kneeVoidFailures(local, variant, at: origin), [], "\(shape) knee void at the origin")
            XCTAssertEqual(closedOutwardFailures(local.map(\.mesh)), [], "\(shape) closed solids at the origin")

            let placements = try shape == .straight ? [witnessCenter] + centers(straightInches) : centers(lShapedInches)
            let realized = try RoomPharmacyRxRearOracle.assertRealRear(variant, at: placements.map { (x: $0.x, z: $0.z) }, rearCount: 2)
            guard shape == .straight else { continue }
            // At the meter center the faces are exact, so nothing moves. At (72, 72) the nearest knee-side face rounds into
            // the exact knee void, so the face moves behind it and the rear face moves one step past the rear bound.
            XCTAssertTrue(realized[0].allSatisfy { $0.rearSteps == 0 && $0.kneeFace == kneeBack + witnessCenter.z }, "meter center")
            let surviving = try inch(72)
            XCTAssertTrue(
                realized[3].allSatisfy { $0.kneeFace > kneeBack + surviving && $0.rearSteps == 1 },
                "the rounded surviving witness at (72, 72)"
            )
        }
    }

    func testLowerKneeOneStepShallowOfAMeterDepthKeepsTheCapAndItsBodyAtEveryPlacement() throws {
        for shape in [RoomPharmacyRxCounterShape.straight, .lShaped] {
            var layout = try Layout.catalog(shape: shape, returnInches: shape == .lShaped ? 48 : nil)
            layout.run = try inch(shape == .straight ? 96 : 120)
            layout.depth = 0.625
            layout.kneeDepth = layout.depth.nextDown
            layout.storage = try inch(1e-8)
            let variant = layout.variant
            let front = -layout.depth / 2
            let back = layout.depth / 2
            let left = layout.start - layout.run / 2
            let right = left + layout.width
            let capBottom = try layout.height - inch(1.5)
            let cap = Envelope(lo: Vector(left, capBottom, front), hi: Vector(right, layout.height, back))
            let local = try parts(variant, at: origin)
            assertSameBoxes(boxes(local, .accessibleSection, .accessibleTop), [cap], "\(shape) cap at the origin")
            let placements = try shape == .straight ? [witnessCenter] + centers(straightInches) : centers(lShapedInches)
            try RoomPharmacyRxRearOracle.assertRealRear(variant, at: placements.map { (x: $0.x, z: $0.z) }, rearCount: 1)
            for center in placements {
                let placedParts = try parts(variant, at: center)
                assertSameBoxes(boxes(placedParts, .accessibleSection, .accessibleTop), [placed(cap, at: center)], "\(shape) cap at \(center)")
            }
        }
    }

    func testOrdinaryCountersKeepEveryNearestPlacedCoordinate() throws {
        // The catalog knee, a 0.1 nm remaining top, and the catalog knee at a 0.625 m depth have rear parts far deeper than
        // the placement's rounding, so every part keeps the coordinates of one nearest addition at every placement.
        let catalog = try Layout.catalog()
        var tenthNanometre = try Layout.catalog()
        tenthNanometre.knee = tenthNanometre.height
        tenthNanometre.kneeDepth = tenthNanometre.depth - 1e-10
        tenthNanometre.storage = try inch(1e-8)
        var meterDepth = try Layout.catalog()
        meterDepth.depth = 0.625
        var shaped = try Layout.catalog(shape: .lShaped, returnInches: 48)
        shaped.run = try inch(120)
        let cases: [(String, RoomPharmacyRxCounterVariant, [Center])] = try [
            ("catalog", catalog.variant, [witnessCenter] + centers(straightInches)),
            ("0.1 nm top", tenthNanometre.variant, [witnessCenter] + centers(straightInches)),
            ("0.625 m depth", meterDepth.variant, [witnessCenter] + centers(straightInches)),
            ("L catalog", shaped.variant, centers(lShapedInches)),
        ]
        for (name, variant, placements) in cases {
            let local = try parts(variant, at: origin).map { box($0) }
            XCTAssertFalse(local.contains(nil), "\(name) builds boxes")
            for center in placements {
                let placedBoxes = try parts(variant, at: center).map { box($0) }
                XCTAssertEqual(placedBoxes, local.map { $0.map { placed($0, at: center) } }, "\(name) at \(center)")
            }
        }
    }

    // MARK: Authored start

    func testPositiveAuthoredStartBelowTheHalfRunRoundingIsValidatedAsALeftRun() throws {
        // A 2^-60 m start is positive, so validation counts it as the left run. The section then reaches the far end, so
        // the calculated right remainder is exact zero. The start has no extent beside the half run in stored coordinates,
        // so no left top can be built there, and the section spans the whole run.
        var layout = try Layout.catalog()
        layout.start = 0x1p-60
        layout.width = layout.run
        let variant = layout.variant
        let local = try parts(variant, at: origin)
        let half = layout.run / 2
        let sections = boxes(local, .accessibleSection, .accessibleTop)
        XCTAssertEqual(sections.map(\.lo.x), [-half], "the section starts at the left end")
        XCTAssertEqual(sections.map(\.hi.x), [half], "the section ends at the right end")
        XCTAssertEqual(closedOutwardFailures(local.map(\.mesh)), [], "closed solids at the origin")
        for center in try centers(straightInches) {
            XCTAssertEqual(closedOutwardFailures(try generated(variant, at: center)), [], "closed solids at \(center)")
        }
    }
    func testExactFullHeightAndFullDepthPairAtAMeterDepthIsStillRejectedBeforeAnyPartIsBuilt() throws {
        var layout = try Layout.catalog()
        layout.depth = 0.625
        layout.knee = layout.height
        layout.kneeDepth = layout.depth
        layout.storage = try inch(1e-8)
        assertRejected(.accessibleSectionInvalid, layout.variant)
    }
}
