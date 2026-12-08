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

    // MARK: Round-12 rotated, unturned-survivor, and two-ulp rear realization

    private func round12RearVariant(
        kneeHeightInches: Double,
        kneeDepth: Double,
        shape: RoomPharmacyRxCounterShape = .straight,
        returnInches: Double? = nil
    ) throws -> RoomPharmacyRxCounterVariant {
        var layout = try Layout.catalog(shape: shape, returnInches: returnInches)
        layout.run = shape == .straight ? 2.5 : try inch(120)
        layout.depth = 0.625
        layout.start = shape == .straight ? 0.75 : try inch(36)
        layout.width = shape == .straight ? 1.0 : try inch(36)
        layout.knee = try inch(kneeHeightInches)
        layout.kneeDepth = kneeDepth
        layout.storage = try inch(1e-8)
        return layout.variant
    }

    private func exactNearestRotated(
        _ vertex: SIMD3<Double>,
        at placement: RoomPharmacyRxRotatedRearOracle.Placement
    ) -> SIMD3<Double> {
        let c = cos(placement.rotationRadians)
        let s = sin(placement.rotationRadians)
        return SIMD3(
            vertex.x * c + vertex.z * s + placement.x,
            vertex.y,
            -vertex.x * s + vertex.z * c + placement.z
        )
    }

    func testUnturnedOneUlpRearSurvivorUsesConservativeKneeFaceWithoutRearWidening() throws {
        // Unturned center (2, 0x1.0000000000001p-3): nearest placement produces a distinct knee face
        // (0x1.bfffffffffffep-2) that intrudes into the exact knee void by 2^-55 m even though the tightest
        // conservative knee face (0x1.bffffffffffffp-2) is strictly below the rear bound (0x1.cp-2).
        // Realization must move only the knee face and keep rearSteps == 0.
        let survivorCenter = RoomPharmacyRxRotatedRearOracle.Placement(
            x: 2.0,
            z: 0x1.0000000000001p-3,
            rotationRadians: 0
        )
        for (label, kneeInches, rearCount) in [("equal height", 34.0, 2), ("lower knee", 27.0, 1)] {
            let variant = try round12RearVariant(kneeHeightInches: kneeInches, kneeDepth: Double(0.625).nextDown)
            let realized = try RoomPharmacyRxRotatedRearOracle.assertRealRotatedRear(
                variant,
                at: [survivorCenter],
                rearCount: rearCount
            )
            XCTAssertEqual(realized.count, 1, label)
            XCTAssertEqual(realized[0].count, rearCount, label)
            for face in realized[0] {
                XCTAssertTrue(face.leftKneeMoved && face.rightKneeMoved, "\(label): conservative knee face moves out of knee void")
                XCTAssertEqual(face.leftKneeDom, 0x1.bffffffffffffp-2, "\(label): tightest conservative knee face")
                XCTAssertEqual(face.rightKneeDom, 0x1.bffffffffffffp-2, "\(label): tightest conservative knee face")
                XCTAssertEqual(face.leftRearDom, 0x1.cp-2, "\(label): rear face stays on rear bound")
                XCTAssertEqual(face.rightRearDom, 0x1.cp-2, "\(label): rear face stays on rear bound")
                XCTAssertEqual(face.leftRearSteps, 0, "\(label): no unnecessary rear widening")
                XCTAssertEqual(face.rightRearSteps, 0, "\(label): no unnecessary rear widening")
            }
        }
    }

    func testRotatedOneUlpRearWitnessesKeepClosedPositiveVolumeAndMinimalRearDisplacement() throws {
        // Legal half-turns, quarter-turns, and oblique rotations must emit closed positive-volume rear solids
        // with exact rotated-frame knee conservatism and minimal rearward displacement.
        let straightPlacements: [RoomPharmacyRxRotatedRearOracle.Placement] = [
            .init(x: 2.0, z: 2.5, rotationRadians: .pi),
            .init(x: 2.0, z: 2.5, rotationRadians: -.pi),
            .init(x: 2.0, z: 2.5, rotationRadians: .pi / 2),
            .init(x: 2.0, z: 2.5, rotationRadians: -.pi / 2),
            .init(x: 2.0, z: 2.5, rotationRadians: 3 * .pi / 2),
            .init(x: 1.2192, z: 0.5, rotationRadians: .pi / 2),
            .init(x: 2.0, z: 2.5, rotationRadians: .pi / 4),
            .init(x: 2.0, z: 2.5, rotationRadians: 0.3),
            .init(x: 2.0, z: 2.5, rotationRadians: -.pi / 3),
        ]
        for (label, kneeInches, rearCount) in [("straight equal height", 34.0, 2), ("straight lower knee", 27.0, 1)] {
            let variant = try round12RearVariant(kneeHeightInches: kneeInches, kneeDepth: Double(0.625).nextDown)
            let realized = try RoomPharmacyRxRotatedRearOracle.assertRealRotatedRear(
                variant,
                at: straightPlacements,
                rearCount: rearCount
            )
            // Half-turn and quarter-turns at (2, 2.5) require exactly 1 representable rear step.
            for index in 0..<5 {
                for face in realized[index] {
                    XCTAssertEqual(face.leftRearSteps, 1, "\(label) placement \(straightPlacements[index]) left rear step")
                    XCTAssertEqual(face.rightRearSteps, 1, "\(label) placement \(straightPlacements[index]) right rear step")
                }
            }
        }

        // Inch-depth one-ulp witness at rotated placements.
        var inchLayout = try Layout.catalog()
        inchLayout.knee = inchLayout.height
        inchLayout.kneeDepth = inchLayout.depth.nextDown
        inchLayout.storage = try inch(1e-8)
        try RoomPharmacyRxRotatedRearOracle.assertRealRotatedRear(
            inchLayout.variant,
            at: [
                .init(x: 2.0, z: 2.5, rotationRadians: .pi),
                .init(x: 2.0, z: 2.5, rotationRadians: .pi / 2),
                .init(x: 2.0, z: 2.5, rotationRadians: -.pi / 2),
            ],
            rearCount: 2
        )

        // L-shaped one-ulp witness at rotated placements (half-turn and quarter-turn).
        let lPlacements: [RoomPharmacyRxRotatedRearOracle.Placement] = try [
            .init(x: inch(60), z: inch(60), rotationRadians: .pi),
            .init(x: inch(60), z: inch(60), rotationRadians: .pi / 2),
            .init(x: inch(60), z: inch(60), rotationRadians: -.pi / 2),
        ]
        for (kneeInches, rearCount) in [(34.0, 2), (27.0, 1)] {
            let variant = try round12RearVariant(
                kneeHeightInches: kneeInches,
                kneeDepth: Double(0.625).nextDown,
                shape: .lShaped,
                returnInches: 48
            )
            try RoomPharmacyRxRotatedRearOracle.assertRealRotatedRear(variant, at: lPlacements, rearCount: rearCount)
        }
    }

    func testReproducedTwoUlpCollapsedRearWitnessUsesMinimalRearDisplacement() throws {
        // User-approved 2026-12-01 two-ulp rear witness (`kneeDepth == depth.nextDown.nextDown`) collapses at (2, 4)
        // unturned and rotated, and uses the exact same conservative knee + minimal rearward rule.
        let twoUlpDepth = Double(0.625).nextDown.nextDown
        let oneStepPlacements: [RoomPharmacyRxRotatedRearOracle.Placement] = [
            .init(x: 2.0, z: 4.0, rotationRadians: 0),
            .init(x: 2.0, z: 4.0, rotationRadians: .pi),
            .init(x: 4.0, z: 2.0, rotationRadians: .pi / 2),
            .init(x: 4.0, z: 2.0, rotationRadians: -.pi / 2),
        ]
        let extraRotatedPlacements: [RoomPharmacyRxRotatedRearOracle.Placement] = [
            .init(x: 2.0, z: 4.0, rotationRadians: .pi / 2),
            .init(x: 2.0, z: 4.0, rotationRadians: -.pi / 2),
        ]
        for (label, kneeInches, rearCount) in [("two-ulp equal height", 34.0, 2), ("two-ulp lower knee", 27.0, 1)] {
            let variant = try round12RearVariant(kneeHeightInches: kneeInches, kneeDepth: twoUlpDepth)
            let realized = try RoomPharmacyRxRotatedRearOracle.assertRealRotatedRear(
                variant,
                at: oneStepPlacements + extraRotatedPlacements,
                rearCount: rearCount
            )
            for (placement, faces) in zip(oneStepPlacements, realized) {
                for face in faces {
                    XCTAssertEqual(face.leftRearSteps, 1, "\(label) left rear step at \(placement)")
                    XCTAssertEqual(face.rightRearSteps, 1, "\(label) right rear step at \(placement)")
                }
            }
        }
    }

    func testRotatedOrdinaryAndCatalogCountersKeepExactNearestCoordinates() throws {
        // Conservative realization is strictly gated to approved 1-/2-ulp rear witnesses. Ordinary, catalog, and
        // non-witness (3-ulp) counters must retain bit-identical nearest-placed vertices at unturned and rotated placements.
        let catalog = try Layout.catalog()
        var tenthNanometre = try Layout.catalog()
        tenthNanometre.knee = tenthNanometre.height
        tenthNanometre.kneeDepth = tenthNanometre.depth - 1e-10
        tenthNanometre.storage = try inch(1e-8)
        var meterDepth = try Layout.catalog()
        meterDepth.depth = 0.625
        var shaped = try Layout.catalog(shape: .lShaped, returnInches: 48)
        shaped.run = try inch(120)
        let threeUlpSurvivor = try round12RearVariant(
            kneeHeightInches: 34.0,
            kneeDepth: Double(0.625).nextDown.nextDown.nextDown
        )

        let survivorPlacement = RoomPharmacyRxRotatedRearOracle.Placement(
            x: 2.0,
            z: 0x1.0000000000001p-3,
            rotationRadians: 0
        )
        let rotatedControlPlacements: [RoomPharmacyRxRotatedRearOracle.Placement] = try [
            survivorPlacement,
            .init(x: inch(72), z: inch(72), rotationRadians: 0),
            .init(x: 2.0, z: 2.5, rotationRadians: .pi),
            .init(x: 2.0, z: 2.5, rotationRadians: .pi / 2),
            .init(x: 2.0, z: 2.5, rotationRadians: -.pi / 2),
            .init(x: 2.0, z: 2.5, rotationRadians: .pi / 4),
            .init(x: 2.0, z: 2.5, rotationRadians: 0.3),
        ]

        let controls: [(String, RoomPharmacyRxCounterVariant, [RoomPharmacyRxRotatedRearOracle.Placement])] = [
            ("catalog", catalog.variant, rotatedControlPlacements),
            ("0.1 nm top", tenthNanometre.variant, rotatedControlPlacements),
            ("0.625 m depth", meterDepth.variant, rotatedControlPlacements),
            ("L catalog", shaped.variant, rotatedControlPlacements),
            ("3-ulp non-witness survivor", threeUlpSurvivor, [survivorPlacement]),
        ]

        for (name, variant, placements) in controls {
            let localParts = try RoomPharmacyFixtureAssembly.parts(
                for: try RoomPharmacyRxRotatedRearOracle.fixture(variant, at: .init(x: 0, z: 0, rotationRadians: 0))
            )
            for placement in placements {
                let placedParts = try RoomPharmacyFixtureAssembly.parts(
                    for: try RoomPharmacyRxRotatedRearOracle.fixture(variant, at: placement)
                )
                XCTAssertEqual(placedParts.count, localParts.count, "\(name) part count at \(placement)")
                for (localPart, placedPart) in zip(localParts, placedParts) {
                    let expectedPositions = localPart.mesh.positions.map { exactNearestRotated($0, at: placement) }
                    XCTAssertEqual(
                        placedPart.mesh.positions,
                        expectedPositions,
                        "\(name) \(localPart.mesh.name) must keep exact nearest vertices at \(placement)"
                    )
                }
            }
        }
    }

    // MARK: Authored start

    func testSoleStoredZeroLeftRunWithExactZeroRightRemainderIsRejectedBeforeMeshGeneration() throws {
        // User-approved 2026-12-01 exact representability exception: when a straight counter's sole stored left run
        // width is exact zero (`start - half == -half`) and calculated right remainder is exact zero, validation
        // rejects with `.transactionRunUnrepresentable` before any mesh generation call and emits zero partial parts.
        var layout = try Layout.catalog()
        layout.start = 0x1p-60
        layout.width = layout.run
        let variant = layout.variant

        var generationCalls = 0
        var generatedParts: [RoomPharmacyAssemblyPart] = []
        var generatedMeshes: [RoomNeutralMesh] = []

        XCTAssertThrowsError(
            try {
                let placed = try fixture(variant, at: origin)
                generationCalls += 1
                generatedParts = try RoomPharmacyFixtureAssembly.parts(for: placed)
                let scene = try RoomArchitecturalSceneFixtures.pharmacyBay(fixtures: [placed])
                generatedMeshes = try RoomNeutralSceneGenerator.generate(scene).meshes.map(\.mesh)
            }()
        ) { error in
            XCTAssertEqual(
                error as? RoomArchitecturalSceneError,
                .invalid(path: "variant.accessibleSection.startMeters", reason: .transactionRunUnrepresentable)
            )
        }
        XCTAssertEqual(generationCalls, 0, "typed rejection must happen before any mesh generation call")
        XCTAssertTrue(generatedParts.isEmpty, "no partial transaction, storage, privacy, or counter parts may be emitted")
        XCTAssertTrue(generatedMeshes.isEmpty, "no partial scene meshes may be emitted")

        // The same exact representability rejection must fire on JSON decode before mesh generation.
        let validFixture = try fixture(try Layout.catalog().variant, at: origin)
        let encoded = try JSONEncoder().encode(validFixture)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        var variantJSON = try XCTUnwrap(json["variant"] as? [String: Any])
        var rxJSON = try XCTUnwrap(variantJSON["value"] as? [String: Any])
        var sectionJSON = try XCTUnwrap(rxJSON["accessibleSection"] as? [String: Any])
        sectionJSON["startMeters"] = 0x1p-60
        sectionJSON["widthMeters"] = layout.run
        rxJSON["accessibleSection"] = sectionJSON
        variantJSON["value"] = rxJSON
        json["variant"] = variantJSON
        let tamperedData = try JSONSerialization.data(withJSONObject: json)

        var decodeGenerationCalls = 0
        XCTAssertThrowsError(
            try {
                let decoded = try JSONDecoder().decode(RoomPlacedFixture.self, from: tamperedData)
                decodeGenerationCalls += 1
                _ = try RoomPharmacyFixtureAssembly.parts(for: decoded)
            }()
        ) { error in
            XCTAssertEqual(
                error as? RoomArchitecturalSceneError,
                .invalid(path: "variant.accessibleSection.startMeters", reason: .transactionRunUnrepresentable)
            )
        }
        XCTAssertEqual(decodeGenerationCalls, 0, "decoded payload must fail validation before mesh generation")

        // Positive non-cutoff controls prove this is NOT a tolerance band:
        // 1. Sole 2^-41 m left run (storedLeftWidth == 2^-41 > 0, rightRemainder == 0) is accepted and emits real parts.
        var soleRepresentableLeft = try Layout.catalog()
        soleRepresentableLeft.start = 0x1p-41
        soleRepresentableLeft.width = soleRepresentableLeft.run - 0x1p-41
        let soleParts = try parts(soleRepresentableLeft.variant, at: origin)
        XCTAssertEqual(boxes(soleParts, .transactionTop, .counterTop).count, 1, "sole 2^-41 m left run emits its top")
        XCTAssertEqual(closedOutwardFailures(soleParts.map(\.mesh)), [], "sole 2^-41 m left run is closed and positive-volume")
        let soleGenerated = try generated(soleRepresentableLeft.variant, at: try centers(straightInches)[0])
        XCTAssertEqual(closedOutwardFailures(soleGenerated), [], "public generation keeps sole 2^-41 m left run solid")

        // 2. Non-sole 2^-60 m left start (rightRemainder == 60 in > 0) is accepted and emits the right run.
        var nonSoleTinyStart = try Layout.catalog()
        nonSoleTinyStart.start = 0x1p-60
        nonSoleTinyStart.width = try inch(36)
        let nonSoleParts = try parts(nonSoleTinyStart.variant, at: origin)
        XCTAssertEqual(boxes(nonSoleParts, .transactionTop, .counterTop).count, 1, "right run emits when rightRemainder > 0")
        XCTAssertEqual(boxes(nonSoleParts, .underCounterStorage, .interior).count, 1, "storage bin emits in right run")
        XCTAssertEqual(closedOutwardFailures(nonSoleParts.map(\.mesh)), [], "non-sole 2^-60 m start builds closed solids")

        // 3. L-shaped counter with 2^-60 m start keeps its return-leg transaction run and storage.
        var lTinyStart = try Layout.catalog(shape: .lShaped, returnInches: 48)
        lTinyStart.run = try inch(96)
        lTinyStart.start = 0x1p-60
        lTinyStart.width = lTinyStart.run - lTinyStart.depth
        let lParts = try parts(lTinyStart.variant, at: origin)
        XCTAssertFalse(boxes(lParts, .transactionTop, .counterTop).isEmpty, "L return leg emits transaction top")
        XCTAssertEqual(closedOutwardFailures(lParts.map(\.mesh)), [], "L-shaped 2^-60 m start builds closed solids")

        // 4. Exact zero start + full-run width still throws distinct `.transactionLevelInvalid`.
        var exactZeroBoth = try Layout.catalog()
        exactZeroBoth.start = 0
        exactZeroBoth.width = exactZeroBoth.run
        assertRejected(.transactionLevelInvalid, exactZeroBoth.variant)
    }

    func testExactFullHeightAndFullDepthPairAtAMeterDepthIsStillRejectedBeforeAnyPartIsBuilt() throws {
        var layout = try Layout.catalog()
        layout.depth = 0.625
        layout.knee = layout.height
        layout.kneeDepth = layout.depth
        layout.storage = try inch(1e-8)
        assertRejected(.accessibleSectionInvalid, layout.variant)
    }

    // MARK: Scope-recovery P1 (bounded ordered-finite-Double rear/knee binary search) & P2 (adjacent sole surviving right run)

    func testCancellationHalfTurnAndNearZeroRotatedWitnessesReturnPromptlyWithTightExactBounds() throws {
        // Legal one-ULP half-turn at (2, 0x1.4000000000004p-2, .pi) triggers catastrophic cancellation in floating-point
        // plane estimates, yet requires zero rear widening. Ordered-finite-Double bracketing + binary search must return
        // promptly with the exact tight conservative knee coordinates and untouched rear bounds.
        let cancellationHalfTurn = RoomPharmacyRxRotatedRearOracle.Placement(
            x: 2.0,
            z: 0x1.4000000000004p-2,
            rotationRadians: .pi
        )
        let nearZeroAllQuadrants: [RoomPharmacyRxRotatedRearOracle.Placement] = [
            .init(x: 2.0, z: 0x1.4p-2, rotationRadians: .pi),
            .init(x: 2.0, z: -0x1.4000000000004p-2, rotationRadians: 0),
            .init(x: -0x1.4000000000004p-2, z: 2.0, rotationRadians: .pi / 2),
            .init(x: 0x1.4000000000004p-2, z: 2.0, rotationRadians: -.pi / 2),
        ]

        for (label, kneeInches, rearCount) in [("equal height", 34.0, 2), ("lower knee", 27.0, 1)] {
            let variant = try round12RearVariant(kneeHeightInches: kneeInches, kneeDepth: Double(0.625).nextDown)
            let realized = try RoomPharmacyRxRotatedRearOracle.assertRealRotatedRear(
                variant,
                at: [cancellationHalfTurn] + nearZeroAllQuadrants,
                rearCount: rearCount
            )
            XCTAssertEqual(realized[0].count, rearCount, "\(label): rear part count at cancellation half-turn")
            for face in realized[0] {
                XCTAssertTrue(face.leftKneeMoved && face.rightKneeMoved, "\(label): conservative knee moves out of void")
                XCTAssertEqual(face.leftKneeDom, 0x1.c69898cc51701p-52, "\(label): exact tight left knee")
                XCTAssertEqual(face.rightKneeDom, 0x1.39676733ae8fep-52, "\(label): exact tight right knee")
                XCTAssertEqual(face.leftRearDom, 0x1.4000000000000p-52, "\(label): exact untouched left rear")
                XCTAssertEqual(face.rightRearDom, 0x1.8000000000000p-53, "\(label): exact untouched right rear")
                XCTAssertEqual(face.leftRearSteps, 0, "\(label): zero left rear steps")
                XCTAssertEqual(face.rightRearSteps, 0, "\(label): zero right rear steps")
            }
        }
    }

    func testAdjacentSoleSurvivingRightRunEmitsRequiredPartsOverExactBoundsAndZeroInsetOnlyWhenCollapsed() throws {
        let panel = try inch(0.75)
        let glass = try inch(0.25)

        // 1. Primary 96-inch adjacent witness: start = 2^-60 m, width = run.nextDown, rightRemainder = 2^-51 m.
        //    Stored left width is exactly zero, rightRemainder is > 0, stored (right, half) is already representable,
        //    and its normal width/4 inset collapses its rounded endpoints (`right + endPanel == half - endPanel`).
        //    Zero end-panel inset applies only for this collapsed sole-survivor storage run so the full existing
        //    (right, half) interval supports the 42-inch top, open-channel storage bin, and privacy divider.
        do {
            var layout = try Layout.catalog()
            layout.start = 0x1p-60
            layout.width = layout.run.nextDown
            let variant = layout.variant

            let half = layout.run / 2
            let front = -layout.depth / 2
            let back = layout.depth / 2
            let left = layout.start - half
            let right = left + layout.width
            let rightRemainder = RoomPharmacyRxResidue.rightRemainder(
                runLengthMeters: layout.run,
                sectionStartMeters: layout.start,
                sectionWidthMeters: layout.width
            )
            XCTAssertEqual(left - (-half), 0, "stored left width is exact zero")
            XCTAssertEqual(rightRemainder, 0x1p-51, "exact 2^-51 m calculated right remainder")
            XCTAssertGreaterThan(half, right, "stored (right, half) interval is representable")

            let normalEndPanel = min(panel, (half - right) / 4)
            XCTAssertFalse((half - normalEndPanel) > (right + normalEndPanel), "normal width/4 inset collapses endpoints")

            let level = layout.transaction
            let bodyTop = try level - inch(1.5)
            let expectedTop = Envelope(lo: Vector(right, bodyTop, front), hi: Vector(half, level, back))
            let expectedStorage = Envelope(
                lo: Vector(right, 2 * panel, back - layout.storage),
                hi: Vector(half, bodyTop - panel, back)
            )
            let expectedDivider = Envelope(
                lo: Vector(right, level, back - glass),
                hi: Vector(half, layout.divider, back)
            )

            for center in try [origin] + centers(straightInches) {
                let placedParts = try parts(variant, at: center)
                assertSameBoxes(
                    boxes(placedParts, .transactionTop, .counterTop),
                    [placed(expectedTop, at: center)],
                    "exact 42-inch transaction top at \(center)"
                )
                assertSameBoxes(
                    boxes(placedParts, .underCounterStorage, .interior),
                    [placed(expectedStorage, at: center)],
                    "exact storage bin on (right, half) at \(center)"
                )
                assertSameBoxes(
                    boxes(placedParts, .privacyDivider, .glass),
                    [placed(expectedDivider, at: center)],
                    "exact privacy divider at \(center)"
                )
                let storage = Support.select(placedParts, component: .underCounterStorage, slot: .interior)
                XCTAssertEqual(storage.count, 1, "single storage bin at \(center)")
                XCTAssertTrue(
                    storage.allSatisfy { O.exposed($0, among: placedParts) && CounterOracle.exactlyOpenChannel($0, among: placedParts) },
                    "open rear retrieval channel at \(center)"
                )
                XCTAssertEqual(kneeVoidFailures(placedParts, variant, at: center), [], "no knee intrusion at \(center)")

                let genMeshes = try generated(variant, at: center)
                XCTAssertEqual(genMeshes.count, placedParts.count, "public generator keeps all parts at \(center)")
                XCTAssertEqual(closedOutwardFailures(genMeshes), [], "neutral closed outward solids at \(center)")
                XCTAssertEqual(
                    RoomPharmacyRxRotatedRearOracle.independentClosedOutwardFailures(genMeshes),
                    [],
                    "independent exact dyadic closed outward solids at \(center)"
                )
            }
        }

        // 2. Non-collapsed sole-survivor control (`width = run.nextDown.nextDown` on 96-inch counter): normal width/4
        //    inset does NOT collapse, so zero inset must NOT apply and storage keeps its normal inset interior.
        do {
            var layout = try Layout.catalog()
            layout.start = 0x1p-60
            layout.width = layout.run.nextDown.nextDown
            let variant = layout.variant
            let half = layout.run / 2
            let left = layout.start - half
            let right = left + layout.width
            let back = layout.depth / 2
            let bodyTop = try layout.transaction - inch(1.5)
            let normalEndPanel = min(panel, (half - right) / 4)
            let normalInterior = (right + normalEndPanel, half - normalEndPanel)
            XCTAssertGreaterThan(normalInterior.1, normalInterior.0, "normal width/4 inset stays open for 2-step neighbor")
            XCTAssertGreaterThan(normalInterior.0, right, "left inset is strictly positive")
            XCTAssertLessThan(normalInterior.1, half, "right inset is strictly positive")

            let localParts = try parts(variant, at: origin)
            let expectedStorage = Envelope(
                lo: Vector(normalInterior.0, 2 * panel, back - layout.storage),
                hi: Vector(normalInterior.1, bodyTop - panel, back)
            )
            assertSameBoxes(
                boxes(localParts, .underCounterStorage, .interior),
                [expectedStorage],
                "non-collapsed sole surviving right run retains normal width/4 inset"
            )
            XCTAssertEqual(closedOutwardFailures(try generated(variant, at: origin)), [], "closed outward solids")
        }

        // 3. Narrow-condition controls: none of the four conditions may be weakened.
        // A. `start == 0` with `width = run.nextDown` is still rejected (sub-1e-12 residues are NOT broadly emitted).
        var zeroStartSubResidue = try Layout.catalog()
        zeroStartSubResidue.start = 0
        zeroStartSubResidue.width = zeroStartSubResidue.run.nextDown
        assertRejected(.transactionLevelInvalid, zeroStartSubResidue.variant)

        // B. Exact zero/zero (`start = 2^-60`, `width = run`) remains rejected with `.transactionRunUnrepresentable`.
        var exactZeroZero = try Layout.catalog()
        exactZeroZero.start = 0x1p-60
        exactZeroZero.width = exactZeroZero.run
        assertRejected(.transactionRunUnrepresentable, exactZeroZero.variant)

        // C. Positive stored left width (`2^-41 m`) with sub-1e-12 positive right remainder must NOT emit a right sliver.
        var positiveLeftSubRight = try Layout.catalog()
        positiveLeftSubRight.start = 0x1p-41
        positiveLeftSubRight.width = (positiveLeftSubRight.run - 0x1p-41).nextDown
        let leftOnlyParts = try parts(positiveLeftSubRight.variant, at: origin)
        let leftOnlyHalf = positiveLeftSubRight.run / 2
        let leftOnlyLeft = positiveLeftSubRight.start - leftOnlyHalf
        let leftOnlyBodyTop = try positiveLeftSubRight.transaction - inch(1.5)
        let expectedLeftTop = Envelope(
            lo: Vector(-leftOnlyHalf, leftOnlyBodyTop, -positiveLeftSubRight.depth / 2),
            hi: Vector(leftOnlyLeft, positiveLeftSubRight.transaction, positiveLeftSubRight.depth / 2)
        )
        assertSameBoxes(
            boxes(leftOnlyParts, .transactionTop, .counterTop),
            [expectedLeftTop],
            "positive stored left run suppresses sub-1e-12 right sliver"
        )

        // D. Ordinary right run (`start = 2^-60`, `width = 36 in`) keeps normal `panel` end-panel inset, not zero inset.
        var ordinaryRight = try Layout.catalog()
        ordinaryRight.start = 0x1p-60
        ordinaryRight.width = try inch(36)
        let ordHalf = ordinaryRight.run / 2
        let ordRight = (ordinaryRight.start - ordHalf) + ordinaryRight.width
        let ordBack = ordinaryRight.depth / 2
        let ordBodyTop = try ordinaryRight.transaction - inch(1.5)
        let expectedOrdStorage = Envelope(
            lo: Vector(ordRight + panel, 2 * panel, ordBack - ordinaryRight.storage),
            hi: Vector(ordHalf - panel, ordBodyTop - panel, ordBack)
        )
        let ordParts = try parts(ordinaryRight.variant, at: origin)
        assertSameBoxes(
            boxes(ordParts, .underCounterStorage, .interior),
            [expectedOrdStorage],
            "ordinary right run keeps normal end-panel inset"
        )
    }
}
