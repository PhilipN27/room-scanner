import Foundation
import XCTest
@testable import RoomScanCore

/// Exact oracles for the accessible section's body and top behind the knee at a placement (VAL-MESH-015, round-9 B11).
///
/// Depth coordinates are compared as exact integer multiples of 2^-60 m, so the oracle does not rely on the production
/// rounding rule. A realized rear part must keep its knee-side face at or behind the exact knee back moved by the
/// placement center, as close to it as a Double allows, and its rear face must be the least Double that both reaches the
/// realized rear bound and stays behind that knee-side face.
enum RoomPharmacyRxRearOracle {
    typealias Envelope = RoomPharmacyAssemblyTestSupport.Envelope
    typealias Vector = SIMD3<Double>
    typealias Part = RoomPharmacyAssemblyPart
    private typealias CounterOracle = RoomPharmacyRxCounterOracle

    /// A Double as an exact count of 2^-60 m. Nil when the value is not a whole count or is too large for the count.
    static func scaled(_ value: Double) -> Int64? {
        let count = value * 0x1p60
        guard count.isFinite, abs(count) < 0x1p62, count == count.rounded(.towardZero) else { return nil }
        return Int64(count)
    }

    /// One realized rear part at one placement.
    struct Realized {
        let kneeFace: Double
        let rearFace: Double
        let rearBound: Double

        /// Representable steps from the realized rear bound to the rear face.
        var rearSteps: Int {
            var steps = 0
            var value = rearBound
            while value < rearFace {
                value = value.nextUp
                steps += 1
            }
            return steps
        }
    }

    /// Failures of the rear realization at center (`x`, `z`), with no rotation. `localRear` holds the rear boxes the
    /// counter builds at the origin. Each must appear once among the placed parts, moved by the center in x, unchanged
    /// in y, and with exact depth faces that satisfy the rules above. `realized` receives each matched part's faces.
    static func failures(
        _ placed: [Part],
        localRear: [Envelope],
        _ variant: RoomPharmacyRxCounterVariant,
        x: Double,
        z: Double,
        realized: inout [Realized]
    ) -> [String] {
        let depth = variant.depthMeters
        let kneeBack = -depth / 2 + variant.accessibleSection.kneeClearanceDepthMeters
        let back = depth / 2
        let front = -depth / 2
        guard let kneeCount = scaled(kneeBack), let centerCount = scaled(z) else {
            return ["the knee back or the center is not a whole count of 2^-60 m"]
        }
        let exactKnee = kneeCount + centerCount
        let rearBound = back + z
        var problems: [String] = []
        let sectionBoxes = CounterOracle.boxes(placed, .accessibleSection, .frame)
            + CounterOracle.boxes(placed, .accessibleSection, .accessibleTop)
        for local in localRear {
            let matches = sectionBoxes.filter {
                $0.lo.x == local.lo.x + x && $0.hi.x == local.hi.x + x
                    && $0.lo.y == local.lo.y && $0.hi.y == local.hi.y
                    && $0.lo.z > front + z
            }
            guard matches.count == 1, let box = matches.first else {
                problems.append("rear part \(local) appears \(matches.count) times at (\(x), \(z))")
                continue
            }
            let kneeFace = box.lo.z
            let rearFace = box.hi.z
            guard let kneeFaceCount = scaled(kneeFace), let belowCount = scaled(kneeFace.nextDown) else {
                problems.append("rear part \(local) has a knee-side face that is not a whole count at (\(x), \(z))")
                continue
            }
            if kneeFaceCount < exactKnee {
                problems.append("rear part \(local) enters the exact knee void at (\(x), \(z))")
            }
            if belowCount >= exactKnee {
                problems.append("rear part \(local) stops short of the exact knee back at (\(x), \(z))")
            }
            if !(rearFace > kneeFace) {
                problems.append("rear part \(local) has coincident depth faces at (\(x), \(z))")
            }
            if rearFace < rearBound {
                problems.append("rear part \(local) stops short of the realized rear bound at (\(x), \(z))")
            }
            let lower = rearFace.nextDown
            if lower > kneeFace, lower >= rearBound {
                problems.append("rear part \(local) moves its rear face further than needed at (\(x), \(z))")
            }
            realized.append(Realized(kneeFace: kneeFace, rearFace: rearFace, rearBound: rearBound))
        }
        return problems
    }

    /// The rear boxes the counter builds at the origin: accessible-section boxes whose depth starts at the knee back.
    static func localRear(_ local: [Part], _ variant: RoomPharmacyRxCounterVariant) -> [Envelope] {
        let kneeBack = -variant.depthMeters / 2 + variant.accessibleSection.kneeClearanceDepthMeters
        return (CounterOracle.boxes(local, .accessibleSection, .frame) + CounterOracle.boxes(local, .accessibleSection, .accessibleTop))
            .filter { $0.lo.z == kneeBack && $0.hi.z == variant.depthMeters / 2 }
    }
}

extension RoomPharmacyRxRearOracle {
    /// An unturned counter fixture at a plan center in meters.
    static func fixture(_ variant: RoomPharmacyRxCounterVariant, x: Double, z: Double) throws -> RoomPlacedFixture {
        try RoomPlacedFixture(
            id: RoomPharmacyFixtureTestSupport.identifier("fixture.rx.rear"),
            fixtureID: .rxCounter,
            placement: RoomPlacedFixturePlacement(
                center: RoomArchitecturalPlanPoint(x: x, z: z),
                elevationMeters: 0,
                rotationRadians: 0
            ),
            variant: .rxCounter(variant),
            materialAssignments: RoomPharmacyFixtureTestSupport.assignments(for: .rxCounter, material: "mat.wall.paint")
        )
    }

    /// Checks that the counter's rear parts are real at every center (in meters): the exact rear oracle holds, nothing is
    /// omitted at placement or in public generation, every generated mesh is a closed outward solid, the knee void and
    /// every storage retrieval channel stay open, and the accessible top keeps its declared height and width. Returns
    /// the realized faces at each center, in center order.
    @discardableResult
    static func assertRealRear(
        _ variant: RoomPharmacyRxCounterVariant,
        at centers: [(x: Double, z: Double)],
        rearCount: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> [[Realized]] {
        let local = try RoomPharmacyFixtureAssembly.parts(for: try fixture(variant, x: 0, z: 0))
        let rear = localRear(local, variant)
        XCTAssertEqual(rear.count, rearCount, "rear parts at the origin", file: file, line: line)
        let section = variant.accessibleSection
        let left = section.startMeters - variant.runLengthMeters / 2
        let right = left + section.widthMeters
        var all: [[Realized]] = []
        for center in centers {
            let placed = try RoomPharmacyFixtureAssembly.parts(for: try fixture(variant, x: center.x, z: center.z))
            var realized: [Realized] = []
            XCTAssertEqual(
                failures(placed, localRear: rear, variant, x: center.x, z: center.z, realized: &realized),
                [],
                "exact rear realization at \(center)",
                file: file,
                line: line
            )
            XCTAssertEqual(placed.count, local.count, "no part is omitted at \(center)", file: file, line: line)
            XCTAssertEqual(
                RoomPharmacyRxCounterOracle.kneeVoidFailures(placed, variant, x: center.x, z: center.z),
                [],
                "open knee void at \(center)",
                file: file,
                line: line
            )
            for storage in RoomPharmacyAssemblyTestSupport.select(placed, component: .underCounterStorage, slot: .interior) {
                XCTAssertTrue(
                    RoomPharmacyRxCounterOracle.exactlyOpenChannel(storage, among: placed),
                    "open retrieval channel at \(center)",
                    file: file,
                    line: line
                )
            }
            let tops = RoomPharmacyRxCounterOracle.boxes(placed, .accessibleSection, .accessibleTop)
            XCTAssertEqual(tops.map(\.hi.y).max(), section.heightMeters, "declared top height at \(center)", file: file, line: line)
            XCTAssertEqual(tops.map(\.lo.x).min(), left + center.x, "declared top start at \(center)", file: file, line: line)
            XCTAssertEqual(tops.map(\.hi.x).max(), right + center.x, "declared top end at \(center)", file: file, line: line)

            let scene = try RoomArchitecturalSceneFixtures.pharmacyBay(fixtures: [try fixture(variant, x: center.x, z: center.z)])
            let generated = try RoomNeutralSceneGenerator.generate(scene).meshes.map(\.mesh)
                .filter { $0.name.hasPrefix("fixture.rx.rear.") }
            XCTAssertEqual(generated.count, local.count, "public generation emits every part at \(center)", file: file, line: line)
            XCTAssertEqual(
                generated.map(\.name).sorted(),
                placed.map(\.mesh.name).sorted(),
                "public generation emits the placed parts at \(center)",
                file: file,
                line: line
            )
            XCTAssertEqual(
                RoomPharmacyRxCounterOracle.closedOutwardFailures(generated),
                [],
                "closed outward solids at \(center)",
                file: file,
                line: line
            )
            all.append(realized)
        }
        return all
    }
}
