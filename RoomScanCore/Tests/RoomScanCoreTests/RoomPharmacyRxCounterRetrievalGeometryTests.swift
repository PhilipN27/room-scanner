import Foundation
import XCTest
@testable import RoomScanCore

/// Accessible Rx counter retrieval geometry (VAL-MESH-010, VAL-MESH-015, VAL-CORE-019). These tests measure
/// generated triangles: a real cap over the knee at several stations, knee and approach volumes free of
/// triangles, one L footprint shared with clearance, valid boundary storage, and mutation controls.
final class RoomPharmacyRxCounterRetrievalGeometryTests: XCTestCase {
    private typealias O = RoomPharmacyRetrievalOracle
    private typealias Support = RoomPharmacyAssemblyTestSupport
    private typealias Part = RoomPharmacyAssemblyPart
    private typealias Vector = SIMD3<Double>

    /// Placement used by the scene-level checks, in inches.
    private let placementX = 72.0
    private let placementZ = 30.0

    private func counter(
        shape: RoomPharmacyRxCounterShape = .straight,
        run: Double = 96,
        returnLength: Double? = nil,
        depth: Double = 24,
        start: Double = 0,
        width: Double = 36,
        height: Double = 34,
        knee: Double = 27,
        kneeDepth: Double = 11,
        storage: Double = 13
    ) throws -> RoomPharmacyRxCounterVariant {
        let returnMeters = try returnLength.map { try O.inches($0) }
        return RoomPharmacyRxCounterVariant(
            shape: shape,
            runLengthMeters: try O.inches(run),
            returnLengthMeters: returnMeters,
            depthMeters: try O.inches(depth),
            transactionLevelMeters: try O.inches(42),
            accessibleSection: RoomPharmacyAccessibleSection(
                startMeters: try O.inches(start),
                widthMeters: try O.inches(width),
                heightMeters: try O.inches(height),
                approachDepthMeters: try O.inches(48),
                kneeClearanceDepthMeters: try O.inches(kneeDepth),
                kneeClearanceHeightMeters: try O.inches(knee)
            ),
            privacyDividerHeightMeters: try O.inches(60),
            storageDepthMeters: try O.inches(storage)
        )
    }

    /// A placed counter at `x` and `z` inches. Fixture-level oracles use the origin, so mesh coordinates
    /// are the local frame the requirements name.
    private func fixture(
        _ counter: RoomPharmacyRxCounterVariant,
        x: Double = 0,
        z: Double = 0,
        material: String = RoomPharmacyFixtureTestSupport.finishMaterial
    ) throws -> RoomPlacedFixture {
        let center = RoomArchitecturalPlanPoint(x: try O.inches(x), z: try O.inches(z))
        return try RoomPlacedFixture(
            id: RoomPharmacyFixtureTestSupport.identifier("fixture.rx.retrieval"),
            fixtureID: .rxCounter,
            placement: RoomPlacedFixturePlacement(center: center, elevationMeters: 0, rotationRadians: 0),
            variant: .rxCounter(counter),
            materialAssignments: RoomPharmacyFixtureTestSupport.assignments(for: .rxCounter, material: material)
        )
    }

    private func parts(_ counter: RoomPharmacyRxCounterVariant) throws -> [Part] {
        try RoomPharmacyFixtureAssembly.parts(for: try fixture(counter))
    }

    /// Supported variants across the declared ranges: boundaries, equal-depth and longer returns, shallow
    /// storage, a one-inch transaction remainder, and the 34/33-inch cap case.
    private func supportedVariants() throws -> [(String, RoomPharmacyRxCounterVariant)] {
        [
            ("straight default", try counter()),
            ("straight 48-inch run", try counter(run: 48, width: 36)),
            ("straight 192-inch deep run", try counter(run: 192, depth: 30, start: 120, width: 48, height: 34, storage: 19)),
            ("straight one-inch remainder", try counter(width: 95)),
            ("straight shallow storage", try counter(storage: 0.5)),
            ("straight 34/33 knee cap", try counter(knee: 33)),
            ("straight 27-inch section at knee height", try counter(height: 27, knee: 27)),
            ("L equal-depth return", try counter(shape: .lShaped, run: 120, returnLength: 24, depth: 24)),
            ("L longer return", try counter(shape: .lShaped, run: 120, returnLength: 96, depth: 24)),
            ("L minimum depth", try counter(shape: .lShaped, run: 96, returnLength: 48, depth: 18, width: 36, storage: 6)),
            ("L 34/33 knee cap", try counter(shape: .lShaped, run: 120, returnLength: 48, knee: 33)),
            ("L shallow storage", try counter(shape: .lShaped, run: 120, returnLength: 48, storage: 0.5)),
            ("straight half-inch remainder", try counter(width: 95.5)),
            ("straight 1.25-inch storage", try counter(storage: 1.25)),
            ("straight equal-depth knee with tolerated storage", try counter(depth: 18, kneeDepth: 18, storage: 0.00000001)),
            ("straight equal-depth knee at 33 inches", try counter(depth: 18, knee: 33, kneeDepth: 18, storage: 0.00000001)),
            ("L section over the return column", try counter(shape: .lShaped, run: 120, returnLength: 48, width: 96, storage: 0.5)),
            ("L one-inch left remainder", try counter(shape: .lShaped, run: 120, returnLength: 48, start: 1)),
            ("L deepest storage on the shortest return", try counter(shape: .lShaped, run: 120, returnLength: 24, depth: 30, storage: 19)),
            ("L equal-depth knee with tolerated storage", try counter(shape: .lShaped, run: 120, returnLength: 48, depth: 18, kneeDepth: 18, storage: 0.00000001)),
        ]
    }

    /// The declared plan in local meters: the full main run from the customer line to the back, and for an L
    /// the return leg behind the far end of the run, from the back line to the back plus the return length.
    private func declaredPlan(_ counter: RoomPharmacyRxCounterVariant) -> [(minX: Double, maxX: Double, minZ: Double, maxZ: Double)] {
        let half = counter.runLengthMeters / 2
        let front = -counter.depthMeters / 2
        let back = counter.depthMeters / 2
        var plan = [(minX: -half, maxX: half, minZ: front, maxZ: back)]
        if counter.shape == .lShaped, let returnLength = counter.returnLengthMeters {
            plan.append((minX: half - counter.depthMeters, maxX: half, minZ: back, maxZ: back + returnLength))
        }
        return plan
    }

    private func closedMeshFailures(_ meshes: [RoomNeutralMesh]) -> [String] {
        meshes.compactMap { mesh in
            let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
            return report.isClosedManifold && report.signedVolume > 0 ? nil : "\(mesh.name) is not a closed outward solid"
        }
    }

    /// Storage that cannot be drawn straight back out through its rear face to the pharmacy side.
    private func storageExposureFailures(_ parts: [Part]) -> [String] {
        parts.filter { $0.component == .underCounterStorage }.compactMap { storage in
            O.exposed(storage, among: parts) ? nil : "\(storage.mesh.name) has no open retrieval channel"
        }
    }

    /// Every failure of the stepped contract in local meters: the two surfaces, the cap over the knee at
    /// several stations, and knee and approach volumes that no triangle enters.
    private func steppedFailures(_ parts: [Part], _ counter: RoomPharmacyRxCounterVariant) throws -> [String] {
        let section = counter.accessibleSection
        let half = counter.runLengthMeters / 2
        let front = -counter.depthMeters / 2
        let back = counter.depthMeters / 2
        let left = section.startMeters - half
        let right = left + section.widthMeters
        let height = section.heightMeters
        let knee = section.kneeClearanceHeightMeters
        let kneeDepth = section.kneeClearanceDepthMeters
        let approachDepth = try O.inches(48)
        let minimumWidth = try O.inches(36)
        let maximumHeight = try O.inches(34)
        let approachTop = try O.inches(80)
        let tol = Support.tolerance
        var failures: [String] = []

        let transactionTops = Support.select(parts, component: .transactionTop, slot: .counterTop).map(\.mesh)
        if let transaction = Support.envelope(transactionTops) {
            if abs(transaction.hi.y - counter.transactionLevelMeters) > tol {
                failures.append("transaction surface is at \(transaction.hi.y), not the 42-inch level")
            }
        } else {
            failures.append("no transaction surface")
        }

        let accessibleTops = Support.select(parts, component: .accessibleSection, slot: .accessibleTop).map(\.mesh)
        guard let accessible = Support.envelope(accessibleTops) else {
            return failures + ["no accessible surface"]
        }
        if abs(accessible.hi.y - height) > tol {
            failures.append("accessible surface is at \(accessible.hi.y), declared \(height)")
        }
        if height > maximumHeight + tol {
            failures.append("accessible surface is above 34 inches")
        }
        if accessible.size.x < minimumWidth - tol {
            failures.append("accessible surface is narrower than 36 inches")
        }
        if abs(accessible.lo.x - left) > tol || abs(accessible.hi.x - right) > tol {
            failures.append("accessible surface does not span the section")
        }

        // A cap spans the full depth over the knee void. Where the knee height equals the section height, no cap fits:
        // the top starts at the knee's back face and nothing covers the open knee void. The test reads the same authored
        // heights as assembly, so a gap of one representable step still gets its cap.
        let hasCap = height > knee
        let topFront = hasCap ? front : front + kneeDepth
        if abs(accessible.lo.z - topFront) > tol || abs(accessible.hi.z - back) > tol {
            failures.append("accessible top spans \(accessible.lo.z) to \(accessible.hi.z), expected \(topFront) to \(back)")
        }
        let underside = accessible.lo.y
        if !(accessible.hi.y > underside) {
            failures.append("accessible top has no thickness")
        }
        if hasCap, underside < knee {
            failures.append("cap underside \(underside) is inside the knee void below \(knee)")
        }
        // The step: the accessible top joins a transaction run by positive-area contact on one of its side faces.
        let attachedToStep = parts.contains { part in
            guard part.component == .transactionTop, let run = Support.envelope([part.mesh]) else { return false }
            let atRightEdge = abs(run.lo.x - right) <= tol
            let atLeftEdge = abs(run.hi.x - left) <= tol
            let sharedHeight = min(run.hi.y, accessible.hi.y) - max(run.lo.y, underside)
            let sharedDepth = min(run.hi.z, back) - max(run.lo.z, topFront)
            return (atRightEdge || atLeftEdge) && sharedHeight > 0 && sharedDepth > 0
        }
        if !attachedToStep {
            failures.append("accessible top has no positive-area contact with a transaction run at the step")
        }
        for x in O.samples(left, right, count: 5) {
            for z in O.samples(topFront, back, count: 4) where !Support.capCovers(accessibleTops, x: x, z: z, height: height) {
                failures.append("no accessible top at (\(x), \(z))")
            }
            if hasCap {
                for z in O.samples(front, back, count: 4) where !Support.capCovers(accessibleTops, x: x, z: z, height: underside) {
                    failures.append("no cap underside at (\(x), \(z))")
                }
                for z in O.samples(front, front + kneeDepth, count: 3) where !Support.capCovers(accessibleTops, x: x, z: z, height: underside) {
                    failures.append("no cap over the knee at (\(x), \(z))")
                }
            } else {
                for z in O.samples(front, front + kneeDepth, count: 3) where Support.capCovers(accessibleTops, x: x, z: z, height: height) {
                    failures.append("accessible top covers the open knee void at (\(x), \(z))")
                }
            }
        }

        for part in O.partsTouchingBox(parts, lo: Vector(left, 0, front), hi: Vector(right, knee, front + kneeDepth)) {
            failures.append("\(part.mesh.name) enters the knee void")
        }
        for part in O.partsTouchingBox(parts, lo: Vector(left, 0, front - approachDepth), hi: Vector(right, approachTop, front)) {
            failures.append("\(part.mesh.name) enters the approach")
        }
        return failures
    }

    /// True for a plan point in the knee void of a counter whose knee height equals its section height. Nothing covers
    /// that void from above, and the clearance body still reserves the whole counter rectangle. The test is exact: a section
    /// one representable step above its knee has a cap, so its void is not open.
    private func inOpenKneeVoid(_ counter: RoomPharmacyRxCounterVariant, x: Double, z: Double) -> Bool {
        let section = counter.accessibleSection
        guard section.heightMeters <= section.kneeClearanceHeightMeters else { return false }
        let left = section.startMeters - counter.runLengthMeters / 2
        let front = -counter.depthMeters / 2
        return x > left && x < left + section.widthMeters && z > front && z < front + section.kneeClearanceDepthMeters
    }

    /// Every grid point inside exactly one declared plan must sit under a top, and no other point may.
    private func footprintFailures(_ parts: [Part], _ counter: RoomPharmacyRxCounterVariant) throws -> [String] {
        let transactionTops = Support.select(parts, component: .transactionTop, slot: .counterTop).map(\.mesh)
        let accessibleTops = Support.select(parts, component: .accessibleSection, slot: .accessibleTop).map(\.mesh)
        let plan = declaredPlan(counter)
        let half = counter.runLengthMeters / 2
        let front = -counter.depthMeters / 2
        let back = counter.depthMeters / 2
        let extra = counter.returnLengthMeters ?? 0
        let level = counter.transactionLevelMeters
        let height = counter.accessibleSection.heightMeters
        let margin = try O.inches(6)
        let step = try O.inches(1.5)
        let offset = try O.inches(0.37)
        var failures: [String] = []
        for point in O.grid((-half - margin, half + margin), (front - margin, back + extra + margin), step: step, offset: offset) {
            let inside = plan.contains { point.x > $0.minX && point.x < $0.maxX && point.z > $0.minZ && point.z < $0.maxZ }
            let covered = Support.capCovers(transactionTops, x: point.x, z: point.z, height: level)
                || Support.capCovers(accessibleTops, x: point.x, z: point.z, height: height)
            let openKnee = inside && !covered && inOpenKneeVoid(counter, x: point.x, z: point.z)
            if inside != covered && !openKnee {
                failures.append("footprint at (\(point.x), \(point.z)): declared \(inside), mesh \(covered)")
            }
        }
        return failures
    }

    /// Replaces the accessible top with one box spanning the section between the given heights and depths.
    private func replacingAccessibleTop(
        _ parts: [Part],
        _ counter: RoomPharmacyRxCounterVariant,
        bottom: Double,
        top: Double,
        frontZ: Double,
        backZ: Double
    ) throws -> [Part] {
        let section = counter.accessibleSection
        let left = section.startMeters - counter.runLengthMeters / 2
        let right = left + section.widthMeters
        let mesh = try O.box(
            "fixture.rx.retrieval.accessibleSection.accessibleTop.mutant",
            lo: Vector(left, bottom, frontZ),
            hi: Vector(right, top, backZ)
        )
        let kept = parts.filter { !($0.component == .accessibleSection && $0.materialSlot == .accessibleTop) }
        return kept + [Part(component: .accessibleSection, materialSlot: .accessibleTop, mesh: mesh)]
    }

    func testEveryDeclaredVariantComposesClosedPartsWithTheSteppedAndFootprintContracts() throws {
        for (label, variant) in try supportedVariants() {
            let generated = try parts(variant)
            XCTAssertEqual(closedMeshFailures(generated.map(\.mesh)), [], label)
            XCTAssertEqual(try steppedFailures(generated, variant), [], label)
            XCTAssertEqual(try footprintFailures(generated, variant), [], label)
            XCTAssertEqual(O.overlapFindings(generated), [], label)
            XCTAssertEqual(storageExposureFailures(generated), [], label)
        }
    }

    func testShallowStorageAndOneInchRemaindersGenerateThroughThePublicNeutralGenerator() throws {
        let cases: [(String, RoomPharmacyRxCounterVariant)] = [
            ("storage 0.5 in", try counter(storage: 0.5)),
            ("storage 1 in", try counter(storage: 1)),
            ("one-inch transaction remainder", try counter(width: 95)),
        ]
        for (label, variant) in cases {
            let scene = try RoomArchitecturalSceneFixtures.pharmacyBay(
                fixtures: [try fixture(variant, x: placementX, z: placementZ, material: "mat.wall.paint")]
            )
            let output = try RoomNeutralSceneGenerator.generate(scene)
            let meshes = output.meshes.map(\.mesh).filter { $0.name.hasPrefix("fixture.rx.retrieval.") }
            XCTAssertFalse(meshes.isEmpty, label)
            XCTAssertEqual(closedMeshFailures(meshes), [], label)
            XCTAssertEqual(Support.select(try parts(variant), component: .underCounterStorage, slot: .interior).count, 1, label)
            XCTAssertEqual(storageExposureFailures(try parts(variant)), [], label)
            XCTAssertEqual(O.overlapFindings(try parts(variant)), [], label)
        }
    }

    func testInfeasibleBoundariesAreRejectedAsTypedValidationBeforeAnyPartIsBuilt() throws {
        XCTAssertThrowsError(try fixture(try counter(storage: 13.25))) { error in
            guard case RoomArchitecturalSceneError.invalid(_, let reason) = error else {
                return XCTFail("Expected a typed validation rejection, got \(error)")
            }
            XCTAssertEqual(reason, .kneeClearanceObstructed)
        }
        // A knee as high as the section and as deep as the counter leaves no depth behind it for a top.
        XCTAssertThrowsError(try fixture(try counter(depth: 18, height: 27, knee: 27, kneeDepth: 18, storage: 0.00000001))) { error in
            guard case RoomArchitecturalSceneError.invalid(_, let reason) = error else {
                return XCTFail("Expected a typed validation rejection, got \(error)")
            }
            XCTAssertEqual(reason, .accessibleSectionInvalid)
        }
    }

    func testThirtyFourInchSectionOverAThirtyThreeInchKneeKeepsAOneInchCapOverTheKnee() throws {
        let variant = try counter(knee: 33)
        let generated = try parts(variant)
        let accessible = try XCTUnwrap(Support.envelope(
            Support.select(generated, component: .accessibleSection, slot: .accessibleTop).map(\.mesh)
        ))
        XCTAssertEqual(accessible.hi.y, try O.inches(34), accuracy: Support.tolerance)
        XCTAssertEqual(accessible.lo.y, try O.inches(33), accuracy: Support.tolerance, "cap underside sits on the knee void")
        XCTAssertEqual(try steppedFailures(generated, variant), [])
    }

    func testUniformMetadataOnlyAndSetBackCounterMutantsFailTheSteppedOracle() throws {
        let variant = try counter()
        let control = try parts(variant)
        XCTAssertEqual(try steppedFailures(control, variant), [], "control")
        let front = -variant.depthMeters / 2
        let back = variant.depthMeters / 2
        let level = variant.transactionLevelMeters
        let topThickness = try O.inches(1.5)

        // Uniform 42-inch: the accessible surface is raised to the transaction level, metadata unchanged.
        let uniform = try replacingAccessibleTop(control, variant, bottom: level - topThickness, top: level, frontZ: front, backZ: back)
        XCTAssertFalse(try steppedFailures(uniform, variant).isEmpty, "uniform 42-inch mutant")

        // Metadata only: the variant still declares a 34-inch section, but no accessible surface is generated.
        let metadataOnly = control.filter { $0.component != .accessibleSection }
        XCTAssertFalse(try steppedFailures(metadataOnly, variant).isEmpty, "metadata-only mutant")

        // Set-back cap from the old layout: the 34/33 top stops at the knee's back face and leaves the knee open.
        let kneeCase = try counter(knee: 33)
        let kneeControl = try parts(kneeCase)
        let setBack = try replacingAccessibleTop(
            kneeControl,
            kneeCase,
            bottom: try O.inches(32.5),
            top: kneeCase.accessibleSection.heightMeters,
            frontZ: front + kneeCase.accessibleSection.kneeClearanceDepthMeters,
            backZ: back
        )
        XCTAssertFalse(try steppedFailures(setBack, kneeCase).isEmpty, "set-back cap mutant")
    }

    func testKneeHeightAtSectionHeightLeavesTheKneeVoidOpenUnderATopBehindIt() throws {
        let variant = try counter(height: 27, knee: 27)
        let generated = try parts(variant)
        XCTAssertEqual(try steppedFailures(generated, variant), [], "control")
        // A full-depth top at the section height closes the knee void that the counter must keep open.
        let front = -variant.depthMeters / 2
        let back = variant.depthMeters / 2
        let closed = try replacingAccessibleTop(
            generated,
            variant,
            bottom: try O.inches(25.5),
            top: variant.accessibleSection.heightMeters,
            frontZ: front,
            backZ: back
        )
        XCTAssertFalse(try steppedFailures(closed, variant).isEmpty, "closed knee void mutant")
    }

    func testReturnLegPlacedAtTheCustomerLineFailsTheFootprintOracle() throws {
        let variant = try counter(shape: .lShaped, run: 120, returnLength: 48, depth: 24)
        let control = try parts(variant)
        XCTAssertEqual(try footprintFailures(control, variant), [], "control")
        let back = variant.depthMeters / 2
        let index = try XCTUnwrap(control.firstIndex(where: { part in
            part.component == .transactionTop && part.materialSlot == .counterTop
                && abs((part.mesh.positions.map(\.z).min() ?? .nan) - back) < Support.tolerance
        }))
        let shift = -variant.depthMeters
        var mutated = control
        let moved = try O.mapped(control[index].mesh) { Vector($0.x, $0.y, $0.z + shift) }
        mutated[index] = Part(component: .transactionTop, materialSlot: .counterTop, mesh: moved)
        XCTAssertFalse(try footprintFailures(mutated, variant).isEmpty, "return leg at the customer line")
    }

    func testMeshFootprintAndClearanceBodiesAgreeForEveryVariant() throws {
        for (label, variant) in try supportedVariants() {
            let placed = try fixture(variant, x: placementX, z: placementZ, material: "mat.wall.paint")
            let scene = try RoomArchitecturalSceneFixtures.pharmacyBay(fixtures: [placed])
            let bodies = try XCTUnwrap(RoomClearanceObstacles(scene: scene).fixtureBodies[placed.id], label)
            let generated = try RoomPharmacyFixtureAssembly.parts(for: placed)
            let transactionTops = Support.select(generated, component: .transactionTop, slot: .counterTop).map(\.mesh)
            let accessibleTops = Support.select(generated, component: .accessibleSection, slot: .accessibleTop).map(\.mesh)
            let half = variant.runLengthMeters / 2
            let extra = variant.returnLengthMeters ?? 0
            let centerX = placed.placement.center.x
            let centerZ = placed.placement.center.z
            let margin = try O.inches(6)
            let step = try O.inches(1.5)
            let offset = try O.inches(0.37)
            var mismatches = 0
            let points = O.grid(
                (centerX - half - margin, centerX + half + margin),
                (centerZ - variant.depthMeters / 2 - margin, centerZ + variant.depthMeters / 2 + extra + margin),
                step: step,
                offset: offset
            )
            for point in points {
                let planPoint = RoomArchitecturalPlanPoint(x: point.x, z: point.z)
                let inClearance = bodies.contains { RoomClearanceObstacles.isInsideOrOn(planPoint, ring: $0) }
                let covered = Support.capCovers(transactionTops, x: point.x, z: point.z, height: variant.transactionLevelMeters)
                    || Support.capCovers(accessibleTops, x: point.x, z: point.z, height: variant.accessibleSection.heightMeters)
                let openKnee = inClearance && !covered
                    && inOpenKneeVoid(variant, x: point.x - centerX, z: point.z - centerZ)
                if inClearance != covered && !openKnee {
                    mismatches += 1
                }
            }
            XCTAssertGreaterThan(points.count, 100, label)
            XCTAssertEqual(mismatches, 0, "\(label): mesh and clearance footprints differ")
        }
    }
}
