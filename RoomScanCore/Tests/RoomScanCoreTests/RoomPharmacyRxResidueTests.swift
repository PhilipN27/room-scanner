import Foundation
import XCTest
@testable import RoomScanCore

/// Rx counter geometry at roundoff scale and at representable neighbours of the approved boundaries (VAL-MESH-015,
/// architecture 4.1). Every vertex comparison here is exact. The 1e-9 overlap and cap oracles cannot see a
/// sub-nanometre remainder, so these tests compare bit-exact positions and strict interval relations instead.
/// Each boundary is checked on the local parts and on the boxes the public scene generator emits.
final class RoomPharmacyRxResidueTests: XCTestCase {
    private typealias Support = RoomPharmacyAssemblyTestSupport
    private typealias Part = RoomPharmacyAssemblyPart
    private typealias Envelope = RoomPharmacyAssemblyTestSupport.Envelope
    private typealias Vector = SIMD3<Double>

    /// Placements for public-generator checks, in inches. Each keeps the counter inside the bay.
    private let straightPlacements: [(x: Double, z: Double)] = [(72, 30), (72, 60), (72, 72), (48, 60)]
    private let lShapedPlacements: [(x: Double, z: Double)] = [(60, 30), (60, 60)]

    /// Every length in canonical meters, so a test can name a representable neighbour of an approved boundary.
    private struct Layout {
        var shape: RoomPharmacyRxCounterShape = .straight
        var run: Double = 0
        var returnLength: Double?
        var depth: Double = 0
        var transaction: Double = 0
        var start: Double = 0
        var width: Double = 0
        var height: Double = 0
        var approach: Double = 0
        var knee: Double = 0
        var kneeDepth: Double = 0
        var storage: Double = 0
        var divider: Double = 0

        var variant: RoomPharmacyRxCounterVariant {
            RoomPharmacyRxCounterVariant(
                shape: shape,
                runLengthMeters: run,
                returnLengthMeters: returnLength,
                depthMeters: depth,
                transactionLevelMeters: transaction,
                accessibleSection: RoomPharmacyAccessibleSection(
                    startMeters: start,
                    widthMeters: width,
                    heightMeters: height,
                    approachDepthMeters: approach,
                    kneeClearanceDepthMeters: kneeDepth,
                    kneeClearanceHeightMeters: knee
                ),
                privacyDividerHeightMeters: divider,
                storageDepthMeters: storage
            )
        }
    }

    private func inches(_ value: Double) throws -> Double {
        try Support.inch(value)
    }

    /// The catalog-style counter: a 96-inch run, a 36-inch section at the left end, a 34-inch top with a 27-inch knee
    /// 11 inches deep, a 24-inch depth, 13 inches of storage, and a 60-inch divider.
    private func catalogLayout(shape: RoomPharmacyRxCounterShape = .straight, returnInches: Double? = nil) throws -> Layout {
        var layout = Layout()
        layout.shape = shape
        layout.run = try inches(96)
        layout.returnLength = try returnInches.map { try Support.inch($0) }
        layout.depth = try inches(24)
        layout.transaction = try inches(42)
        layout.width = try inches(36)
        layout.height = try inches(34)
        layout.approach = try inches(48)
        layout.knee = try inches(27)
        layout.kneeDepth = try inches(11)
        layout.storage = try inches(13)
        layout.divider = try inches(60)
        return layout
    }

    private func fixture(_ variant: RoomPharmacyRxCounterVariant, x: Double = 0, z: Double = 0) throws -> RoomPlacedFixture {
        try RoomPlacedFixture(
            id: RoomPharmacyFixtureTestSupport.identifier("fixture.rx.residue"),
            fixtureID: .rxCounter,
            placement: RoomPlacedFixturePlacement(
                center: RoomArchitecturalPlanPoint(x: try inches(x), z: try inches(z)),
                elevationMeters: 0,
                rotationRadians: 0
            ),
            variant: .rxCounter(variant),
            materialAssignments: RoomPharmacyFixtureTestSupport.assignments(for: .rxCounter, material: "mat.wall.paint")
        )
    }

    /// The local parts of the counter at the origin, so mesh coordinates are the declared plan coordinates.
    private func parts(_ variant: RoomPharmacyRxCounterVariant) throws -> [Part] {
        try RoomPharmacyFixtureAssembly.parts(for: try fixture(variant))
    }

    /// The meshes the public scene generator emits for the counter placed at `x` and `z` inches in the bay.
    private func generatedMeshes(_ variant: RoomPharmacyRxCounterVariant, x: Double, z: Double) throws -> [RoomNeutralMesh] {
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay(fixtures: [try fixture(variant, x: x, z: z)])
        let output = try RoomNeutralSceneGenerator.generate(scene)
        return output.meshes.map(\.mesh).filter { $0.name.hasPrefix("fixture.rx.residue.") }
    }

    private func assertRejected(
        _ reason: RoomArchitecturalValidationReason,
        _ variant: RoomPharmacyRxCounterVariant,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertThrowsError(try fixture(variant), file: file, line: line) { error in
            guard case RoomArchitecturalSceneError.invalid(_, let actual) = error else {
                return XCTFail("Expected a typed rejection, got \(error)", file: file, line: line)
            }
            XCTAssertEqual(actual, reason, file: file, line: line)
        }
    }

    /// The bounds of an axis-aligned box part. Nil for any other shape, so a non-box cannot pass an exact comparison.
    private func box(_ part: Part) -> Envelope? {
        guard Set(part.mesh.positions).count == 8 else { return nil }
        return Support.envelope([part.mesh])
    }

    /// Exact box bounds of every part in one component and slot, in build order.
    private func boxes(_ parts: [Part], _ component: Support.Component, _ slot: Support.Slot) -> [Envelope] {
        Support.select(parts, component: component, slot: slot).compactMap { box($0) }
    }

    /// Same boxes in any order. Two boxes can share a low edge, so sorting on it is not a stable identity.
    private func assertSameBoxes(
        _ actual: [Envelope],
        _ expected: [Envelope],
        _ message: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(actual.count, expected.count, message, file: file, line: line)
        for expectedBox in expected {
            XCTAssertTrue(actual.contains(expectedBox), "\(message): missing \(expectedBox)", file: file, line: line)
        }
    }

    /// True when two boxes share positive volume. Strict comparisons: faces that touch do not count, and nothing is rounded.
    private func exactlyOverlap(_ a: Envelope, _ b: Envelope) -> Bool {
        a.lo.x < b.hi.x && b.lo.x < a.hi.x
            && a.lo.y < b.hi.y && b.lo.y < a.hi.y
            && a.lo.z < b.hi.z && b.lo.z < a.hi.z
    }

    /// Meshes that are not closed, outward solids with positive signed volume and no degenerate triangle.
    private func closedOutwardFailures(_ meshes: [RoomNeutralMesh]) -> [String] {
        meshes.compactMap { mesh in
            let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
            let valid = report.isClosedManifold && report.degenerateTriangleCount == 0 && report.signedVolume > 0
            return valid ? nil : "\(mesh.name) is not a closed outward solid"
        }
    }

    /// Parts that share volume with the open knee void: the section's footprint from the front line to the knee's back
    /// face, from the floor to the knee height. Every comparison is exact.
    private func kneeVoidFailures(_ parts: [Part], _ variant: RoomPharmacyRxCounterVariant) -> [String] {
        let section = variant.accessibleSection
        let left = section.startMeters - variant.runLengthMeters / 2
        let right = left + section.widthMeters
        let front = -variant.depthMeters / 2
        let kneeVolume = Envelope(
            lo: Vector(left, 0, front),
            hi: Vector(right, section.kneeClearanceHeightMeters, front + section.kneeClearanceDepthMeters)
        )
        return parts.compactMap { part in
            guard let body = box(part) else { return "\(part.mesh.name) is not a box" }
            return exactlyOverlap(body, kneeVolume) ? "\(part.mesh.name) enters the knee void" : nil
        }
    }

    // MARK: Public generation

    /// The box of a generated mesh, or nil when the mesh is not an axis-aligned box.
    private func boxOf(_ mesh: RoomNeutralMesh) -> Envelope? {
        guard Set(mesh.positions).count == 8 else { return nil }
        return Support.envelope([mesh])
    }

    /// The boxes the public generator emits for one component and slot, with the placement already applied.
    private func generatedBoxes(
        _ variant: RoomPharmacyRxCounterVariant,
        x: Double,
        z: Double,
        component: String,
        slot: String
    ) throws -> [Envelope] {
        try generatedMeshes(variant, x: x, z: z)
            .filter { $0.name.hasPrefix("fixture.rx.residue.\(component).\(slot).") }
            .compactMap { boxOf($0) }
    }

    /// A local box moved to the placement center. The generator adds the center to each coordinate, and the
    /// elevation is zero, so this addition reproduces its coordinates exactly.
    private func placed(_ box: Envelope, x: Double, z: Double) throws -> Envelope {
        let cx = try inches(x)
        let cz = try inches(z)
        return Envelope(
            lo: Vector(box.lo.x + cx, box.lo.y, box.lo.z + cz),
            hi: Vector(box.hi.x + cx, box.hi.y, box.hi.z + cz)
        )
    }

    /// Exact check that the public generator emits `expected` for one component and slot at every placement.
    private func assertGeneratedBoxes(
        _ variant: RoomPharmacyRxCounterVariant,
        at placements: [(x: Double, z: Double)],
        component: String,
        slot: String,
        expected: [Envelope],
        _ message: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        for placement in placements {
            let actual = try generatedBoxes(variant, x: placement.x, z: placement.z, component: component, slot: slot)
            let moved = try expected.map { try placed($0, x: placement.x, z: placement.z) }
            assertSameBoxes(actual, moved, "\(message) at \(placement)", file: file, line: line)
        }
    }

    // MARK: Split remainders

    func testWitnessWithSevenHundredFiftyPicometreRemaindersKeepsBothRunsStorageAndDivider() throws {
        var layout = try catalogLayout()
        layout.run = try inches(48)
        layout.start = 7.5e-10
        layout.width = layout.run - 1.5e-9
        let variant = layout.variant
        let built = try parts(variant)
        let half = layout.run / 2
        let front = -layout.depth / 2
        let back = layout.depth / 2
        let left = layout.start - half
        let right = left + layout.width
        let level = layout.transaction
        let bodyTop = try level - inches(1.5)
        let glass = try inches(0.25)
        let runs = [
            Envelope(lo: Vector(-half, bodyTop, front), hi: Vector(left, level, back)),
            Envelope(lo: Vector(right, bodyTop, front), hi: Vector(half, level, back)),
        ]
        let divider = Envelope(lo: Vector(right, level, back - glass), hi: Vector(half, layout.divider, back))

        assertSameBoxes(boxes(built, .transactionTop, .counterTop), runs, "both transaction runs keep their exact extents")
        let storage = boxes(built, .underCounterStorage, .interior)
        XCTAssertEqual(storage.count, 1, "one storage bin")
        let channelDepth = try inches(3)
        for bin in storage {
            XCTAssertEqual(bin.hi.z, back, "the storage bin opens at the back line")
            XCTAssertEqual(bin.lo.z, back - layout.storage, "the storage bin keeps its declared depth")
            XCTAssertTrue(bin.lo.x > right && bin.hi.x < half, "the storage bin lies inside the right run")
            let channel = Envelope(lo: Vector(bin.lo.x, bin.lo.y, bin.hi.z), hi: Vector(bin.hi.x, bin.hi.y, bin.hi.z + channelDepth))
            let blockers = built.filter { $0.component != .underCounterStorage && blocksChannel($0, channel) }
            XCTAssertEqual(blockers.map(\.mesh.name), [], "nothing blocks the rear retrieval channel")
        }
        XCTAssertEqual(boxes(built, .privacyDivider, .glass), [divider], "the privacy divider spans the right run")
        XCTAssertEqual(closedOutwardFailures(built.map(\.mesh)), [])
        XCTAssertEqual(kneeVoidFailures(built, variant), [])

        try assertGeneratedBoxes(variant, at: straightPlacements, component: "transactionTop", slot: "counterTop", expected: runs, "public generation keeps both runs")
        try assertGeneratedBoxes(variant, at: straightPlacements, component: "underCounterStorage", slot: "interior", expected: storage, "public generation keeps the storage bin")
        try assertGeneratedBoxes(variant, at: straightPlacements, component: "privacyDivider", slot: "glass", expected: [divider], "public generation keeps the divider")
        for placement in straightPlacements {
            let generated = try generatedMeshes(variant, x: placement.x, z: placement.z)
            XCTAssertEqual(generated.count, built.count, "every part reaches the scene at \(placement)")
            XCTAssertEqual(closedOutwardFailures(generated), [], "placed at \(placement)")
        }
    }

    /// True when a part's box shares volume with the rear retrieval channel. A part that is not a box blocks it.
    private func blocksChannel(_ part: Part, _ channel: Envelope) -> Bool {
        guard let body = box(part) else { return true }
        return exactlyOverlap(body, channel)
    }

    func testExactZeroRemainderEmitsNoRunOnThatSideAndTheOtherSideKeepsItsRun() throws {
        var layout = try catalogLayout()
        layout.run = try inches(48)
        layout.start = 0
        layout.width = try layout.run - inches(0.75)
        let variant = layout.variant
        let built = try parts(variant)
        let half = layout.run / 2
        let front = -layout.depth / 2
        let back = layout.depth / 2
        let right = -half + layout.width
        let level = layout.transaction
        let bodyTop = try level - inches(1.5)
        let rightRun = Envelope(lo: Vector(right, bodyTop, front), hi: Vector(half, level, back))
        XCTAssertEqual(boxes(built, .transactionTop, .counterTop), [rightRun], "a zero left remainder emits no run")
        XCTAssertEqual(closedOutwardFailures(built.map(\.mesh)), [])
        try assertGeneratedBoxes(variant, at: straightPlacements, component: "transactionTop", slot: "counterTop", expected: [rightRun], "public generation emits only the right run")

        var shaped = try catalogLayout(shape: .lShaped, returnInches: 48)
        shaped.run = try inches(120)
        shaped.start = 0
        shaped.width = try inches(36)
        let shapedVariant = shaped.variant
        let shapedParts = try parts(shapedVariant)
        XCTAssertEqual(boxes(shapedParts, .transactionTop, .counterTop).count, 2, "the L keeps its right run and return leg")
        XCTAssertEqual(closedOutwardFailures(shapedParts.map(\.mesh)), [])
        let shapedGenerated = try generatedBoxes(
            shapedVariant,
            x: lShapedPlacements[0].x,
            z: lShapedPlacements[0].z,
            component: "transactionTop",
            slot: "counterTop"
        )
        XCTAssertEqual(shapedGenerated.count, 2, "public generation keeps the L's right run and return leg")
    }

    func testExactFitRoundoffOnOneSideEmitsNoSliverRun() throws {
        var layout = try catalogLayout()
        layout.run = try inches(192)
        layout.start = try inches(6.125)
        layout.width = try inches(185.875)
        let variant = layout.variant
        let built = try parts(variant)
        let half = layout.run / 2
        let front = -layout.depth / 2
        let back = layout.depth / 2
        let level = layout.transaction
        let bodyTop = try level - inches(1.5)
        let left = layout.start - half
        // The far side differs from its end by about 1e-15 m of roundoff. That is not a split, so it emits no run.
        let leftRun = Envelope(lo: Vector(-half, bodyTop, front), hi: Vector(left, level, back))
        XCTAssertEqual(boxes(built, .transactionTop, .counterTop), [leftRun], "only the real left remainder emits a run")
        XCTAssertEqual(closedOutwardFailures(built.map(\.mesh)), [])
        try assertGeneratedBoxes(variant, at: straightPlacements, component: "transactionTop", slot: "counterTop", expected: [leftRun], "public generation emits only the real left run")
    }

    func testTotalRemainderBelowTheResidueBandIsRejectedAsTransactionLevelInvalid() throws {
        var layout = try catalogLayout()
        layout.run = try inches(48)
        layout.width = layout.run - 5e-13
        assertRejected(.transactionLevelInvalid, layout.variant)
    }

    func testBothSideRemaindersBelowTheResidueBandAreRejectedEvenWhenTheirSumIsNot() throws {
        // The total is 1.4e-12 m, above the band, but the sides are 0.5e-12 and 0.9e-12 m. Neither side emits a run.
        var layout = try catalogLayout()
        layout.run = try inches(48)
        layout.start = 0.5e-12
        layout.width = layout.run - 1.4e-12
        assertRejected(.transactionLevelInvalid, layout.variant)
    }

    func testTotalRemainderBetweenTheResidueBandAndTheOldToleranceKeepsBothRuns() throws {
        var layout = try catalogLayout()
        layout.run = try inches(48)
        layout.start = 2.5e-10
        layout.width = layout.run - 5e-10
        let variant = layout.variant
        let built = try parts(variant)
        let half = layout.run / 2
        let front = -layout.depth / 2
        let back = layout.depth / 2
        let left = layout.start - half
        let right = left + layout.width
        let level = layout.transaction
        let bodyTop = try level - inches(1.5)
        let runs = [
            Envelope(lo: Vector(-half, bodyTop, front), hi: Vector(left, level, back)),
            Envelope(lo: Vector(right, bodyTop, front), hi: Vector(half, level, back)),
        ]
        assertSameBoxes(boxes(built, .transactionTop, .counterTop), runs, "each 2.5e-10 m side keeps its run")
        XCTAssertEqual(closedOutwardFailures(built.map(\.mesh)), [])
        try assertGeneratedBoxes(variant, at: straightPlacements, component: "transactionTop", slot: "counterTop", expected: runs, "public generation keeps both runs")
    }

    func testLShapedSectionEndingAtTheReturnLegKeepsTheRunAndReturnExact() throws {
        var layout = try catalogLayout(shape: .lShaped, returnInches: 48)
        layout.run = try inches(120)
        layout.start = try inches(60)
        layout.width = try inches(36)
        let variant = layout.variant
        let built = try parts(variant)
        let half = layout.run / 2
        let front = -layout.depth / 2
        let back = layout.depth / 2
        let returnBack = back + (layout.returnLength ?? 0)
        let level = layout.transaction
        let bodyTop = try level - inches(1.5)
        let leftEnd = layout.start - half
        let right = leftEnd + layout.width
        let runs = [
            Envelope(lo: Vector(-half, bodyTop, front), hi: Vector(leftEnd, level, back)),
            Envelope(lo: Vector(right, bodyTop, front), hi: Vector(half, level, back)),
            Envelope(lo: Vector(half - layout.depth, bodyTop, back), hi: Vector(half, level, returnBack)),
        ]
        assertSameBoxes(boxes(built, .transactionTop, .counterTop), runs, "the runs beside the section and the return leg keep their exact extents")
        XCTAssertEqual(boxes(built, .accessibleSection, .accessibleTop).map(\.hi.x), [right],
                       "the section ends exactly where the remaining run begins")
        XCTAssertEqual(closedOutwardFailures(built.map(\.mesh)), [])
        try assertGeneratedBoxes(variant, at: lShapedPlacements, component: "transactionTop", slot: "counterTop", expected: runs, "public generation keeps the L runs")
    }

    func testRoundoffScaleStorageIsAdmittedAndEmitsNoBinThatCouldCollapse() throws {
        // A storage depth of 1e-16 m is positive, so the storage rule admits it. Its bin would collapse when placed,
        // so no bin is emitted, and the counter still generates closed solids at every placement.
        var layout = try catalogLayout()
        layout.storage = 1e-16
        let variant = layout.variant
        let built = try parts(variant)
        XCTAssertEqual(boxes(built, .underCounterStorage, .interior), [], "no storage bin at roundoff scale")
        XCTAssertEqual(closedOutwardFailures(built.map(\.mesh)), [])
        try assertGeneratedBoxes(variant, at: straightPlacements, component: "underCounterStorage", slot: "interior", expected: [], "public generation emits no bin")
        for placement in straightPlacements {
            let generated = try generatedMeshes(variant, x: placement.x, z: placement.z)
            XCTAssertEqual(generated.count, built.count, "every part reaches the scene at \(placement)")
            XCTAssertEqual(closedOutwardFailures(generated), [], "placed at \(placement)")
        }
    }

    func testStorageAtExactlyTheKneeFreeDepthKeepsItsBinAndBackLineExact() throws {
        // Storage equal to the depth behind the knee: 24 inches less 11 inches. The bin keeps its exact extents.
        var layout = try catalogLayout()
        layout.storage = layout.depth - layout.kneeDepth
        let variant = layout.variant
        let built = try parts(variant)
        let half = layout.run / 2
        let back = layout.depth / 2
        let right = (layout.start - half) + layout.width
        let level = layout.transaction
        let bodyTop = try level - inches(1.5)
        let panel = try inches(0.75)
        let bin = Envelope(
            lo: Vector(right + panel, 2 * panel, back - layout.storage),
            hi: Vector(half - panel, bodyTop - panel, back)
        )
        XCTAssertEqual(boxes(built, .underCounterStorage, .interior), [bin], "the bin spans the right run's interior")
        XCTAssertEqual(kneeVoidFailures(built, variant), [])
        XCTAssertEqual(closedOutwardFailures(built.map(\.mesh)), [])
        try assertGeneratedBoxes(variant, at: straightPlacements, component: "underCounterStorage", slot: "interior", expected: [bin], "public generation keeps the bin")
    }

    // MARK: Knee boundaries

    func testExactFullHeightAndFullDepthPairIsRejectedBeforeAnyPartIsBuilt() throws {
        for shape in [RoomPharmacyRxCounterShape.straight, .lShaped] {
            var layout = try catalogLayout(shape: shape, returnInches: shape == .lShaped ? 48 : nil)
            layout.knee = layout.height
            layout.kneeDepth = layout.depth
            layout.storage = try inches(1e-8)
            assertRejected(.accessibleSectionInvalid, layout.variant)
        }
    }

    func testEqualHeightKneeOneRepresentableStepShallowOfFullDepthIsAcceptedWithNoTopOrBodyBehindTheKnee() throws {
        for shape in [RoomPharmacyRxCounterShape.straight, .lShaped] {
            var layout = try catalogLayout(shape: shape, returnInches: shape == .lShaped ? 48 : nil)
            layout.run = try inches(shape == .straight ? 96 : 120)
            layout.knee = layout.height
            layout.kneeDepth = layout.depth.nextDown
            layout.storage = try inches(1e-8)
            let variant = layout.variant
            let built = try parts(variant)
            // The remaining depth is one ulp, which no placed body can keep. Nothing is emitted behind the knee.
            XCTAssertEqual(built.filter { $0.component == .accessibleSection }.count, 0, "\(shape) has no roundoff top")
            XCTAssertEqual(closedOutwardFailures(built.map(\.mesh)), [], "\(shape)")
            XCTAssertEqual(kneeVoidFailures(built, variant), [], "\(shape)")
            let placements = shape == .straight ? straightPlacements : lShapedPlacements
            try assertGeneratedBoxes(variant, at: placements, component: "accessibleSection", slot: "accessibleTop", expected: [], "\(shape) top")
            try assertGeneratedBoxes(variant, at: placements, component: "accessibleSection", slot: "frame", expected: [], "\(shape) body")
            for placement in placements {
                let generated = try generatedMeshes(variant, x: placement.x, z: placement.z)
                XCTAssertEqual(generated.count, built.count, "\(shape) at \(placement)")
                XCTAssertEqual(closedOutwardFailures(generated), [], "\(shape) at \(placement)")
            }
        }
    }

    func testFullDepthKneeOneRepresentableStepBelowTheSectionHeightIsAcceptedWithNoRoundoffCapOrBody() throws {
        for shape in [RoomPharmacyRxCounterShape.straight, .lShaped] {
            var layout = try catalogLayout(shape: shape, returnInches: shape == .lShaped ? 48 : nil)
            layout.run = try inches(shape == .straight ? 96 : 120)
            layout.knee = layout.height.nextDown
            layout.kneeDepth = layout.depth
            layout.storage = try inches(1e-8)
            let variant = layout.variant
            let built = try parts(variant)
            XCTAssertEqual(built.filter { $0.component == .accessibleSection }.count, 0, "\(shape) has no roundoff cap")
            XCTAssertEqual(closedOutwardFailures(built.map(\.mesh)), [], "\(shape)")
            XCTAssertEqual(kneeVoidFailures(built, variant), [], "\(shape)")
            let placements = shape == .straight ? straightPlacements : lShapedPlacements
            try assertGeneratedBoxes(variant, at: placements, component: "accessibleSection", slot: "accessibleTop", expected: [], "\(shape) cap")
            try assertGeneratedBoxes(variant, at: placements, component: "accessibleSection", slot: "frame", expected: [], "\(shape) body")
            for placement in placements {
                let generated = try generatedMeshes(variant, x: placement.x, z: placement.z)
                XCTAssertEqual(generated.count, built.count, "\(shape) at \(placement)")
                XCTAssertEqual(closedOutwardFailures(generated), [], "\(shape) at \(placement)")
            }
        }
    }

    func testFullDepthKneeHalfNanometreBelowTheSectionHeightKeepsACapOverTheWholeDepth() throws {
        var layout = try catalogLayout()
        layout.knee = layout.height - 5e-10
        layout.kneeDepth = layout.depth
        layout.storage = try inches(1e-8)
        let variant = layout.variant
        let built = try parts(variant)
        let half = layout.run / 2
        let front = -layout.depth / 2
        let back = layout.depth / 2
        let left = layout.start - half
        let right = left + layout.width
        let cap = Envelope(lo: Vector(left, layout.knee, front), hi: Vector(right, layout.height, back))
        XCTAssertEqual(boxes(built, .accessibleSection, .accessibleTop), [cap],
                       "the cap spans the full depth across the 0.5 nm gap under the section height")
        XCTAssertEqual(boxes(built, .accessibleSection, .frame), [], "no body stands behind a full-depth knee")
        XCTAssertEqual(kneeVoidFailures(built, variant), [])
        XCTAssertEqual(closedOutwardFailures(built.map(\.mesh)), [])
        try assertGeneratedBoxes(variant, at: straightPlacements, component: "accessibleSection", slot: "accessibleTop", expected: [cap], "public generation keeps the cap")
        try assertGeneratedBoxes(variant, at: straightPlacements, component: "accessibleSection", slot: "frame", expected: [], "public generation emits no body")
        for placement in straightPlacements {
            let generated = try generatedMeshes(variant, x: placement.x, z: placement.z)
            XCTAssertEqual(closedOutwardFailures(generated), [], "placed at \(placement)")
        }
    }

    func testEqualHeightRemainingTopOfOneTenthNanometreIsBuiltAsAPositiveTop() throws {
        var layout = try catalogLayout()
        layout.knee = layout.height
        layout.kneeDepth = layout.depth - 1e-10
        layout.storage = try inches(1e-8)
        let variant = layout.variant
        let built = try parts(variant)
        let half = layout.run / 2
        let front = -layout.depth / 2
        let back = layout.depth / 2
        let kneeBack = front + layout.kneeDepth
        let left = layout.start - half
        let right = left + layout.width
        let bodyTop = try layout.height - inches(1.5)
        let top = Envelope(lo: Vector(left, bodyTop, kneeBack), hi: Vector(right, layout.height, back))
        let body = Envelope(lo: Vector(left, 0, kneeBack), hi: Vector(right, bodyTop, back))
        XCTAssertEqual(boxes(built, .accessibleSection, .accessibleTop), [top], "the top behind the knee keeps its exact depth")
        XCTAssertEqual(boxes(built, .accessibleSection, .frame), [body], "the body under that top stands on the floor")
        XCTAssertEqual(kneeVoidFailures(built, variant), [])
        XCTAssertEqual(closedOutwardFailures(built.map(\.mesh)), [])
        try assertGeneratedBoxes(variant, at: straightPlacements, component: "accessibleSection", slot: "accessibleTop", expected: [top], "public generation keeps the top")
        try assertGeneratedBoxes(variant, at: straightPlacements, component: "accessibleSection", slot: "frame", expected: [body], "public generation keeps the body")
        for placement in straightPlacements {
            let generated = try generatedMeshes(variant, x: placement.x, z: placement.z)
            XCTAssertEqual(closedOutwardFailures(generated), [], "placed at \(placement)")
        }
    }

    func testTinyCapOneTenthNanometreBelowTheSectionHeightIsBuiltAsACap() throws {
        var layout = try catalogLayout()
        layout.knee = layout.height - 1e-10
        let variant = layout.variant
        let built = try parts(variant)
        let half = layout.run / 2
        let front = -layout.depth / 2
        let back = layout.depth / 2
        let kneeBack = front + layout.kneeDepth
        let left = layout.start - half
        let right = left + layout.width
        let cap = Envelope(lo: Vector(left, layout.knee, front), hi: Vector(right, layout.height, back))
        let body = Envelope(lo: Vector(left, 0, kneeBack), hi: Vector(right, layout.knee, back))
        XCTAssertEqual(boxes(built, .accessibleSection, .accessibleTop), [cap], "the cap spans the full depth between the knee and the section height")
        XCTAssertEqual(boxes(built, .accessibleSection, .frame), [body], "the body behind the knee stops at the cap")
        XCTAssertEqual(kneeVoidFailures(built, variant), [])
        XCTAssertEqual(closedOutwardFailures(built.map(\.mesh)), [])
        try assertGeneratedBoxes(variant, at: straightPlacements, component: "accessibleSection", slot: "accessibleTop", expected: [cap], "public generation keeps the cap")
        try assertGeneratedBoxes(variant, at: straightPlacements, component: "accessibleSection", slot: "frame", expected: [body], "public generation keeps the body")
        for placement in straightPlacements {
            let generated = try generatedMeshes(variant, x: placement.x, z: placement.z)
            XCTAssertEqual(closedOutwardFailures(generated), [], "placed at \(placement)")
        }
    }

    func testLowerKneeOneRepresentableStepShallowOfFullDepthKeepsTheCapAndOmitsTheRoundoffBody() throws {
        // The knee is one representable step shallower than the counter, so the body behind it is one ulp deep and
        // cannot be placed. The cap still spans the whole section depth above the knee void.
        for shape in [RoomPharmacyRxCounterShape.straight, .lShaped] {
            var layout = try catalogLayout(shape: shape, returnInches: shape == .lShaped ? 48 : nil)
            layout.run = try inches(shape == .straight ? 96 : 120)
            layout.kneeDepth = layout.depth.nextDown
            layout.storage = try inches(1e-8)
            let variant = layout.variant
            let built = try parts(variant)
            let half = layout.run / 2
            let front = -layout.depth / 2
            let back = layout.depth / 2
            let left = layout.start - half
            let right = left + layout.width
            let capBottom = try layout.height - inches(1.5)
            let cap = Envelope(lo: Vector(left, capBottom, front), hi: Vector(right, layout.height, back))
            XCTAssertEqual(boxes(built, .accessibleSection, .accessibleTop), [cap], "\(shape) cap spans the full depth")
            XCTAssertEqual(boxes(built, .accessibleSection, .frame), [], "\(shape) has no body behind the knee")
            XCTAssertEqual(kneeVoidFailures(built, variant), [], "\(shape)")
            XCTAssertEqual(closedOutwardFailures(built.map(\.mesh)), [], "\(shape)")
            let placements = shape == .straight ? straightPlacements : lShapedPlacements
            try assertGeneratedBoxes(variant, at: placements, component: "accessibleSection", slot: "accessibleTop", expected: [cap], "\(shape) cap")
            try assertGeneratedBoxes(variant, at: placements, component: "accessibleSection", slot: "frame", expected: [], "\(shape) body")
        }
    }

    // MARK: Overhang

    func testSectionOverhangWithinToleranceIsAcceptedWithItsDeclaredExtentAndNoRightRun() throws {
        // An end 5e-10 m past the run is inside the 1e-9 m overhang allowance, so it is accepted. The right remainder is
        // negative and emits no run. The left remainder is a real split and keeps its run.
        var layout = try catalogLayout()
        layout.run = try inches(48)
        layout.start = try inches(0.5)
        layout.width = layout.run - layout.start + 5e-10
        let variant = layout.variant
        let built = try parts(variant)
        let half = layout.run / 2
        let front = -layout.depth / 2
        let back = layout.depth / 2
        let kneeBack = front + layout.kneeDepth
        let left = layout.start - half
        let right = left + layout.width
        let level = layout.transaction
        let runTop = try level - inches(1.5)
        let capBottom = try layout.height - inches(1.5)
        let leftRun = Envelope(lo: Vector(-half, runTop, front), hi: Vector(left, level, back))
        let cap = Envelope(lo: Vector(left, capBottom, front), hi: Vector(right, layout.height, back))
        let body = Envelope(lo: Vector(left, 0, kneeBack), hi: Vector(right, capBottom, back))
        XCTAssertEqual(boxes(built, .transactionTop, .counterTop), [leftRun], "only the left run exists")
        XCTAssertEqual(boxes(built, .accessibleSection, .accessibleTop), [cap], "the cap keeps its declared overhang")
        XCTAssertEqual(boxes(built, .accessibleSection, .frame), [body], "the body keeps its declared overhang")
        XCTAssertEqual(kneeVoidFailures(built, variant), [])
        XCTAssertEqual(closedOutwardFailures(built.map(\.mesh)), [])
        try assertGeneratedBoxes(variant, at: straightPlacements, component: "transactionTop", slot: "counterTop", expected: [leftRun], "public generation keeps only the left run")
        try assertGeneratedBoxes(variant, at: straightPlacements, component: "accessibleSection", slot: "accessibleTop", expected: [cap], "public generation keeps the overhanging cap")
    }

    func testSectionOverhangingTheRunByMoreThanANanometreIsRejectedAsOutside() throws {
        var layout = try catalogLayout()
        layout.width = layout.run + 2e-9
        assertRejected(.accessibleSectionOutside, layout.variant)
    }
}
