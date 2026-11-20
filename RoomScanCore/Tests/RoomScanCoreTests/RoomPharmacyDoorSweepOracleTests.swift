import Foundation
import XCTest
@testable import RoomScanCore

/// Independent oracles for door-bearing fixtures: hinge edges, leaf radii, hardware positions, and analytic
/// quarter-disc sweeps (B14, VAL-MESH-013).
///
/// No oracle calls the door layout that generates the geometry it checks. Each oracle rebuilds a leaf's hinge
/// edge and radius from the generated leaf vertices and the declared handing, then classifies obstacles against
/// quarter discs computed from those edges.
final class RoomPharmacyDoorSweepOracleTests: XCTestCase {
    typealias Assembly = RoomPharmacyAssemblyTestSupport
    typealias Clearance = RoomClearanceTestSupport
    typealias Component = RoomPharmacySignatureComponent
    typealias Slot = RoomPharmacyMaterialSlot

    private let tolerance = 1e-9

    /// A plan point in meters. `x` runs across the room and `z` runs down it, as in the scene.
    private struct P: Equatable {
        var x: Double
        var z: Double

        init(x: Double, z: Double) {
            self.x = x
            self.z = z
        }

        init(_ point: RoomArchitecturalPlanPoint) {
            self.init(x: point.x, z: point.z)
        }

        static func + (lhs: P, rhs: P) -> P { P(x: lhs.x + rhs.x, z: lhs.z + rhs.z) }
        static func - (lhs: P, rhs: P) -> P { P(x: lhs.x - rhs.x, z: lhs.z - rhs.z) }
        static func * (lhs: P, scalar: Double) -> P { P(x: lhs.x * scalar, z: lhs.z * scalar) }
        func dot(_ other: P) -> Double { x * other.x + z * other.z }
    }

    /// The plan frame of a placed fixture, restated from its placement. `x` runs along the width, and `front`
    /// points out of the front face toward the customer side. `u` and `v` measure along those axes.
    private struct Frame {
        let center: P
        let x: P
        let front: P

        init(placement: RoomPlacedFixturePlacement) {
            let cosine = cos(placement.rotationRadians)
            let sine = sin(placement.rotationRadians)
            center = P(placement.center)
            x = P(x: cosine, z: -sine)
            front = P(x: -sine, z: -cosine)
        }

        func u(_ point: P) -> Double { (point - center).dot(x) }
        func v(_ point: P) -> Double { (point - center).dot(front) }
        func point(u: Double, v: Double) -> P { center + x * u + front * v }
    }

    /// One door solid read back from its generated vertices, in its fixture's frame.
    private struct MeasuredLeaf {
        let minU: Double
        let maxU: Double
        /// The front face: the largest front-axis coordinate of the solid.
        let frontV: Double

        var width: Double { maxU - minU }
        var midU: Double { (minU + maxU) / 2 }
    }

    /// One leaf's sweep: its hinge, its closed and open directions, and its radius.
    private struct Sweep {
        let hinge: P
        let closed: P
        let open: P
        let radius: Double
    }

    private struct DoorFamily {
        let id: RoomPharmacyFixtureID
        let component: Component
        let slot: Slot
        let width: Double
        /// How far each leaf stands inside the cabinet sides, in inches. Refrigerator leaves sit inside their walls.
        let sideInsetInches: Double
    }

    private static let families = [
        DoorFamily(id: .rxSafe, component: .safeDoors, slot: .door, width: 24, sideInsetInches: 0),
        DoorFamily(id: .rxRefrigerator, component: .glassDoorCabinet, slot: .glass, width: 30, sideInsetInches: 1.5),
        DoorFamily(id: .rxFreezer, component: .solidDoorCabinet, slot: .door, width: 30, sideInsetInches: 0),
        DoorFamily(id: .waitingCooler, component: .glassDoors, slot: .glass, width: 30, sideInsetInches: 0),
    ]

    /// Two-door families need at least 30 inches of cabinet, so every double case uses this width.
    private static let doubleWidth = 30.0

    private enum OracleError: Error {
        case notEvaluated
    }

    // MARK: Builders

    private func family(_ id: RoomPharmacyFixtureID) throws -> DoorFamily {
        try XCTUnwrap(Self.families.first { $0.id == id })
    }

    private func fixture(
        _ family: DoorFamily,
        side: RoomDoorSwingSide,
        degrees: Double = 0,
        doorCount: Int = 1,
        x: Double = 120,
        z: Double = 60
    ) throws -> RoomPlacedFixture {
        let width = doorCount == 2 ? Self.doubleWidth : family.width
        let options: [String: RoomPharmacyOptionValue] = doorCount == 2 ? ["doorCount": .count(2)] : [:]
        let variant = try Assembly.standard(family.id, width: width, options: options)
        return try Clearance.fixture(
            family.id,
            name: "fixture.oracle.\(family.id.rawValue).\(doorCount)",
            x: x,
            z: z,
            rotationDegrees: degrees,
            variant: variant,
            swing: RoomDoorSwing(side: side, direction: .intoRoom, arcDegrees: 90)
        )
    }

    private struct Built {
        let parts: [RoomPharmacyAssemblyPart]
        let frame: Frame
        let leaves: [MeasuredLeaf]
    }

    /// The generated parts of `placed`, with its door leaves measured from their vertices.
    private func build(_ placed: RoomPlacedFixture, _ family: DoorFamily) throws -> Built {
        let parts = try RoomPharmacyFixtureAssembly.parts(for: placed)
        let frame = Frame(placement: placed.placement)
        let leaves = Assembly.select(parts, component: family.component, slot: family.slot).map { part in
            measure(part.mesh, in: frame)
        }
        return Built(parts: parts, frame: frame, leaves: leaves)
    }

    private func measure(_ mesh: RoomNeutralMesh, in frame: Frame) -> MeasuredLeaf {
        let plan = mesh.positions.map { P(x: $0.x, z: $0.z) }
        let us = plan.map { frame.u($0) }
        let vs = plan.map { frame.v($0) }
        return MeasuredLeaf(minU: us.min() ?? 0, maxU: us.max() ?? 0, frontV: vs.max() ?? 0)
    }

    /// The u extent of a solid along the fixture's width axis.
    private func uRange(_ mesh: RoomNeutralMesh, in frame: Frame) -> (min: Double, max: Double) {
        let us = mesh.positions.map { frame.u(P(x: $0.x, z: $0.z)) }
        return (us.min() ?? 0, us.max() ?? 0)
    }

    private func uCenter(_ mesh: RoomNeutralMesh, in frame: Frame) -> Double {
        let range = uRange(mesh, in: frame)
        return (range.min + range.max) / 2
    }

    private func height(_ mesh: RoomNeutralMesh) -> Double {
        let ys = mesh.positions.map(\.y)
        return (ys.max() ?? 0) - (ys.min() ?? 0)
    }

    /// The edge opposite the hinge. Pulls, latches, and handles stand inboard of it.
    private func freeEdge(_ leaf: MeasuredLeaf, _ side: RoomDoorSwingSide) -> Double {
        side == .leftHand ? leaf.maxU : leaf.minU
    }

    // MARK: Oracles

    /// The sweeps that the declared handing implies for the measured leaves. A left-hand leaf hinges on its low
    /// edge and a right-hand leaf on its high edge. In a double door, the lower leaf hinges on its low edge and the
    /// upper leaf on its high edge.
    private func oracleSweeps(_ built: Built, side: RoomDoorSwingSide, mirrored: Bool = false) -> [Sweep] {
        let ordered = built.leaves.sorted { $0.midU < $1.midU }
        return ordered.enumerated().map { index, leaf in
            let lowEdge: Bool
            switch side {
            case .leftHand: lowEdge = true
            case .rightHand: lowEdge = false
            case .doubleLeaf: lowEdge = index == 0
            }
            // A mirrored oracle hinges each leaf on the opposite edge. That is the wrong-side mutant's geometry.
            let hingeLow = lowEdge != mirrored
            return Sweep(
                hinge: built.frame.point(u: hingeLow ? leaf.minU : leaf.maxU, v: leaf.frontV),
                closed: built.frame.x * (hingeLow ? 1 : -1),
                open: built.frame.front,
                radius: leaf.width
            )
        }
    }

    private func plannedSweeps(_ placed: RoomPlacedFixture, scene: RoomArchitecturalScene) throws -> [Sweep] {
        let plans = RoomClearanceSwingPlanner.plans(scene, obstacles: RoomClearanceObstacles(scene: scene))
        let plan = try XCTUnwrap(plans.first { plan in
            if case let .fixture(identifier) = plan.subject { return identifier == placed.id }
            return false
        })
        guard case let .leaves(leaves) = plan.outcome else {
            throw OracleError.notEvaluated
        }
        return leaves.map { Sweep(hinge: P($0.hinge), closed: P($0.closed), open: P($0.open), radius: $0.radius) }
    }

    private func assertSweeps(
        _ planned: [Sweep],
        match expected: [Sweep],
        _ label: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(sweepMismatches(planned, match: expected), [], label, file: file, line: line)
    }

    /// Labeled differences between planned sweeps and the oracle's sweeps. Each label names the leaf and the field.
    private func sweepMismatches(_ planned: [Sweep], match expected: [Sweep]) -> [String] {
        guard planned.count == expected.count else {
            return ["leaf count \(planned.count), expected \(expected.count)"]
        }
        var mismatches: [String] = []
        for (index, pair) in zip(planned, expected).enumerated() {
            let (actual, oracle) = pair
            let fields: [(name: String, actual: Double, expected: Double)] = [
                ("hinge x", actual.hinge.x, oracle.hinge.x),
                ("hinge z", actual.hinge.z, oracle.hinge.z),
                ("closed x", actual.closed.x, oracle.closed.x),
                ("closed z", actual.closed.z, oracle.closed.z),
                ("open x", actual.open.x, oracle.open.x),
                ("open z", actual.open.z, oracle.open.z),
                ("radius", actual.radius, oracle.radius),
            ]
            for field in fields where abs(field.actual - field.expected) > tolerance {
                mismatches.append("leaf \(index) \(field.name)")
            }
        }
        return mismatches
    }

    private func verdict(_ placed: RoomPlacedFixture, columns: [RoomArchitecturalColumn]) throws -> RoomClearanceResult {
        let scene = try Clearance.room(depthInches: 240, columns: columns, fixtures: [placed])
        return RoomClearanceValidator.evaluateSwing(.fixture(placed.id), in: scene)
    }

    /// A 1-inch square column, so its footprint decides the verdict and not its size.
    private func column(_ name: String, _ x: Double, _ z: Double) throws -> RoomArchitecturalColumn {
        try Clearance.rectangularColumn(name, centerX: x, centerZ: z, widthInches: 1, depthInches: 1)
    }

    // MARK: Hinges and radii

    func testSingleLeafHingesOnItsMeasuredEdgeForEachHandingAndRotation() throws {
        for family in Self.families {
            for degrees in [0.0, 90.0] {
                for side in [RoomDoorSwingSide.leftHand, .rightHand] {
                    let label = "\(family.id.rawValue) \(side) \(degrees) degrees"
                    let placed = try fixture(family, side: side, degrees: degrees)
                    let built = try build(placed, family)
                    XCTAssertEqual(built.leaves.count, 1, label)
                    let inner = try Clearance.inches(family.width - 2 * family.sideInsetInches)
                    XCTAssertEqual(built.leaves.first?.width ?? 0, inner, accuracy: tolerance, "\(label) measured leaf width")
                    let scene = try Clearance.room(fixtures: [placed])
                    assertSweeps(try plannedSweeps(placed, scene: scene), match: oracleSweeps(built, side: side), label)
                }
            }
        }
    }

    func testDoubleLeavesHingeOnTheirOuterEdgesAtMeasuredWidths() throws {
        for family in Self.families {
            for degrees in [0.0, 45.0] {
                let label = "\(family.id.rawValue) double \(degrees) degrees"
                let placed = try fixture(family, side: .doubleLeaf, degrees: degrees, doorCount: 2)
                let built = try build(placed, family)
                XCTAssertEqual(built.leaves.count, 2, label)
                let leafWidth = try Clearance.inches((Self.doubleWidth - 2 * family.sideInsetInches) / 2)
                for leaf in built.leaves {
                    XCTAssertEqual(leaf.width, leafWidth, accuracy: tolerance, "\(label) measured leaf width")
                }
                let scene = try Clearance.room(fixtures: [placed])
                assertSweeps(try plannedSweeps(placed, scene: scene), match: oracleSweeps(built, side: .doubleLeaf), label)
            }
        }
    }

    // MARK: Hardware

    func testHardwareSitsOnTheFreeEdgeOfEachLeafInEveryRotation() throws {
        let threeInches = try Clearance.inches(3)
        let twoAndQuarterInches = try Clearance.inches(2.25)
        let twelveInches = try Clearance.inches(12)
        let nineInches = try Clearance.inches(9)
        for degrees in [0.0, 90.0] {
            for side in [RoomDoorSwingSide.leftHand, .rightHand] {
                let label = "\(side) \(degrees) degrees"
                // Hardware stands inboard of the free edge. Inboard is toward the cabinet center along the width axis.
                let inboard: Double = side == .leftHand ? -1 : 1

                let fridgeFamily = try family(.rxRefrigerator)
                let fridge = try build(try fixture(fridgeFamily, side: side, degrees: degrees), fridgeFamily)
                let fridgeLeaf = try XCTUnwrap(fridge.leaves.first)
                let pulls = Assembly.select(fridge.parts, component: .glassDoorCabinet, slot: .handle).map(\.mesh)
                XCTAssertEqual(pulls.count, 1, label)
                let fridgePull = try XCTUnwrap(pulls.first)
                XCTAssertEqual(
                    uCenter(fridgePull, in: fridge.frame),
                    freeEdge(fridgeLeaf, side) + inboard * threeInches,
                    accuracy: tolerance,
                    "\(label) refrigerator pull"
                )

                let freezerFamily = try family(.rxFreezer)
                let freezer = try build(try fixture(freezerFamily, side: side, degrees: degrees), freezerFamily)
                let freezerLeaf = try XCTUnwrap(freezer.leaves.first)
                let freezerPulls = Assembly.select(freezer.parts, component: .solidDoorCabinet, slot: .handle).map(\.mesh)
                XCTAssertEqual(freezerPulls.count, 1, label)
                let freezerPull = try XCTUnwrap(freezerPulls.first)
                XCTAssertEqual(
                    uCenter(freezerPull, in: freezer.frame),
                    freeEdge(freezerLeaf, side) + inboard * threeInches,
                    accuracy: tolerance,
                    "\(label) freezer pull"
                )

                let coolerFamily = try family(.waitingCooler)
                let cooler = try build(try fixture(coolerFamily, side: side, degrees: degrees), coolerFamily)
                let coolerLeaf = try XCTUnwrap(cooler.leaves.first)
                let handles = Assembly.select(cooler.parts, component: .doorHandles, slot: .handle).map(\.mesh)
                XCTAssertEqual(handles.count, 1, label)
                let handle = try XCTUnwrap(handles.first)
                let handleRange = uRange(handle, in: cooler.frame)
                let nearEdge = freeEdge(coolerLeaf, side) + inboard * threeInches
                let farEdge = freeEdge(coolerLeaf, side) + inboard * twoAndQuarterInches
                XCTAssertEqual(handleRange.min, min(nearEdge, farEdge), accuracy: tolerance, "\(label) cooler handle near edge")
                XCTAssertEqual(handleRange.max, max(nearEdge, farEdge), accuracy: tolerance, "\(label) cooler handle far edge")

                let safeFamily = try family(.rxSafe)
                let safe = try build(try fixture(safeFamily, side: side, degrees: degrees), safeFamily)
                let safeLeaf = try XCTUnwrap(safe.leaves.first)
                let hinge = side == .leftHand ? safeLeaf.minU : safeLeaf.maxU
                let safeHardware = Assembly.select(safe.parts, component: .safeDoors, slot: .hardware).map(\.mesh)
                let knuckles = safeHardware.filter { abs(height($0) - threeInches) < tolerance }
                XCTAssertEqual(knuckles.count, 2, "\(label) two hinge knuckles")
                for knuckle in knuckles {
                    let range = uRange(knuckle, in: safe.frame)
                    // A knuckle stands on the pivot edge, so its outer face lies on the hinge line.
                    XCTAssertEqual(side == .leftHand ? range.min : range.max, hinge, accuracy: tolerance, "\(label) knuckle on the pivot edge")
                }
                let lever = try XCTUnwrap(safeHardware.first { abs(height($0) - twelveInches) < tolerance })
                XCTAssertEqual(uCenter(lever, in: safe.frame), freeEdge(safeLeaf, side) + inboard * threeInches, accuracy: tolerance, "\(label) lever")
                let bolts = Assembly.meshes(safe.parts, .lockBolts).map { uCenter($0, in: safe.frame) }
                XCTAssertTrue(
                    bolts.contains { abs($0 - (freeEdge(safeLeaf, side) + inboard * threeInches)) < tolerance },
                    "\(label) latch-side lock bolt"
                )
                let dial = try XCTUnwrap(Assembly.meshes(safe.parts, .combinationDial).first)
                XCTAssertEqual(uCenter(dial, in: safe.frame), freeEdge(safeLeaf, side) + inboard * nineInches, accuracy: tolerance, "\(label) dial")
            }
        }
    }

    // MARK: Analytic sweeps

    /// The disclosed false collision. The 30-inch refrigerator has 27-inch leaves, so its hinge is at x = 106.5
    /// inches and its front is at z = 106.5 inches. The column spans x = 105.25 to 106.25, which lies entirely
    /// outside the quarter disc of radius 27 inches. A column inside the true sweep stays red.
    func testRefrigeratorFalseCollisionIsClearAndAnObstacleInsideTheTrueSweepStaysRed() throws {
        let fridge = try Clearance.fixture(
            .rxRefrigerator,
            name: "fixture.fridge.disclosed",
            x: 120,
            z: 120,
            swing: RoomDoorSwing(side: .leftHand, direction: .intoRoom, arcDegrees: 90)
        )
        let clear = try verdict(fridge, columns: [try column("column.disclosed", 105.75, 96.5)])
        let clearMeasurement = try XCTUnwrap(Clearance.assertEvaluated(clear, color: .green, label: .pass))
        XCTAssertTrue(clearMeasurement.obstructionIDs.isEmpty)
        XCTAssertTrue(clearMeasurement.intrusions.isEmpty)

        let blocked = try verdict(fridge, columns: [try column("column.true.sweep", 120, 96.5)])
        let collision = try XCTUnwrap(Clearance.assertEvaluated(blocked, color: .red, label: .fail))
        XCTAssertEqual(collision.obstructionIDs, [try Clearance.obstruction(.column, "column.true.sweep")])
    }

    /// The arc boundary, decided by the nearest corner of a 1-inch column. From the hinge at (106.5, 106.5) inches,
    /// the column at (110, 80) has its nearest corner at (109.5, 80.5), about 26.2 inches away, inside radius 27.
    /// The column at (110, 77.5) has its nearest corner at (109.5, 78), about 28.7 inches away, outside it.
    func testSweepBoundaryFollowsTheQuarterDiscRadius() throws {
        let fridge = try Clearance.fixture(
            .rxRefrigerator,
            name: "fixture.fridge.boundary",
            x: 120,
            z: 120,
            swing: RoomDoorSwing(side: .leftHand, direction: .intoRoom, arcDegrees: 90)
        )
        let inside = try verdict(fridge, columns: [try column("column.inside.arc", 110, 80)])
        XCTAssertNotNil(Clearance.assertEvaluated(inside, color: .red, label: .fail))
        let outside = try verdict(fridge, columns: [try column("column.outside.arc", 110, 77.5)])
        XCTAssertNotNil(Clearance.assertEvaluated(outside, color: .green, label: .pass))
    }

    /// A right-hand freezer turned 90 degrees. Its front faces -x, so its hinge is at (108, 45) inches, its closed
    /// leaf runs along +z, and its open leaf points toward -x. The sweep covers x <= 108 and z >= 45, with radius 30.
    func testRotatedRightHandSweepMatchesItsAnalyticQuarterDisc() throws {
        let freezer = try Clearance.fixture(
            .rxFreezer,
            name: "fixture.freezer.rotated",
            x: 120,
            z: 60,
            rotationDegrees: 90,
            swing: RoomDoorSwing(side: .rightHand, direction: .intoRoom, arcDegrees: 90)
        )
        let scene = try Clearance.room(depthInches: 240, fixtures: [freezer])
        let planned = try plannedSweeps(freezer, scene: scene)
        XCTAssertEqual(planned.count, 1)
        let hinge = try XCTUnwrap(planned.first?.hinge)
        XCTAssertEqual(Clearance.inchesFromMeters(hinge.x), 108, accuracy: 1e-9)
        XCTAssertEqual(Clearance.inchesFromMeters(hinge.z), 45, accuracy: 1e-9)

        let inside = try verdict(freezer, columns: [try column("column.rotated.inside", 96, 60)])
        XCTAssertNotNil(Clearance.assertEvaluated(inside, color: .red, label: .fail))
        // Just past the hinge line, on the body side, where the leaf never reaches.
        let pastHinge = try verdict(freezer, columns: [try column("column.rotated.past", 110, 40)])
        XCTAssertNotNil(Clearance.assertEvaluated(pastHinge, color: .green, label: .pass))
        // Behind the leaf plane, on the side opposite the open direction.
        let behind = try verdict(freezer, columns: [try column("column.rotated.behind", 80, 30)])
        XCTAssertNotNil(Clearance.assertEvaluated(behind, color: .green, label: .pass))
    }

    /// A double freezer turned 45 degrees. Each leaf sweeps from its own outer edge. An obstacle on one leaf's open
    /// ray is red for that leaf and clear for the other, and an obstacle behind the cabinet is clear for both.
    func testRotatedDoubleLeafSweepsEachLeafFromItsOwnEdge() throws {
        let freezer = try Clearance.fixture(
            .rxFreezer,
            name: "fixture.freezer.double.rotated",
            x: 120,
            z: 60,
            rotationDegrees: 45,
            variant: try Assembly.standard(.rxFreezer, width: Self.doubleWidth, options: ["doorCount": .count(2)]),
            swing: RoomDoorSwing(side: .doubleLeaf, direction: .intoRoom, arcDegrees: 90)
        )
        let root = 0.5.squareRoot()
        // The front-face center is 12 inches from the center along the front normal (-root, -root).
        let frontCenter = (x: 120 - 12 * root, z: 60 - 12 * root)
        // Each hinge is 15 inches from the front center along the width axis (root, -root).
        let leftHinge = (x: frontCenter.x - 15 * root, z: frontCenter.z + 15 * root)
        let rightHinge = (x: frontCenter.x + 15 * root, z: frontCenter.z - 15 * root)

        let scene = try Clearance.room(depthInches: 240, fixtures: [freezer])
        let planned = try plannedSweeps(freezer, scene: scene)
        XCTAssertEqual(planned.count, 2)
        XCTAssertEqual(Clearance.inchesFromMeters(planned[0].hinge.x), leftHinge.x, accuracy: 1e-6)
        XCTAssertEqual(Clearance.inchesFromMeters(planned[0].hinge.z), leftHinge.z, accuracy: 1e-6)
        XCTAssertEqual(Clearance.inchesFromMeters(planned[1].hinge.x), rightHinge.x, accuracy: 1e-6)
        XCTAssertEqual(Clearance.inchesFromMeters(planned[1].hinge.z), rightHinge.z, accuracy: 1e-6)

        // Ten inches along each leaf's open direction (-root, -root) from its own hinge.
        let leftRay = try column("column.left.open.ray", leftHinge.x - 10 * root, leftHinge.z - 10 * root)
        let leftOnly = try verdict(freezer, columns: [leftRay])
        let leftMeasurement = try XCTUnwrap(Clearance.assertEvaluated(leftOnly, color: .red, label: .fail))
        XCTAssertEqual(leftMeasurement.obstructionIDs, [try Clearance.obstruction(.column, "column.left.open.ray")])

        let rightRay = try column("column.right.open.ray", rightHinge.x - 10 * root, rightHinge.z - 10 * root)
        let rightOnly = try verdict(freezer, columns: [rightRay])
        let rightMeasurement = try XCTUnwrap(Clearance.assertEvaluated(rightOnly, color: .red, label: .fail))
        XCTAssertEqual(rightMeasurement.obstructionIDs, [try Clearance.obstruction(.column, "column.right.open.ray")])

        // Ten inches behind the left hinge, opposite the open direction, is outside both sectors.
        let behind = try column("column.behind.cabinet", leftHinge.x + 10 * root, leftHinge.z + 10 * root)
        let behindResult = try verdict(freezer, columns: [behind])
        XCTAssertNotNil(Clearance.assertEvaluated(behindResult, color: .green, label: .pass))
    }

    // MARK: Mutation controls

    /// The cabinet-width mutant gives every leaf the full cabinet width as its sweep radius. That differs from the measured
    /// sweep only where a leaf is narrower than its cabinet. The mutant must fail those cases and leave full-width leaves alone.
    func testCabinetWidthSweepMutantFailsTheRadiusOracleAndTheControlPasses() throws {
        for family in Self.families {
            for doorCount in [1, 2] {
                let side: RoomDoorSwingSide = doorCount == 2 ? .doubleLeaf : .leftHand
                let label = "\(family.id.rawValue) with \(doorCount) door(s)"
                let placed = try fixture(family, side: side, doorCount: doorCount)
                let built = try build(placed, family)
                let scene = try Clearance.room(fixtures: [placed])
                let planned = try plannedSweeps(placed, scene: scene)
                let expected = oracleSweeps(built, side: side)
                XCTAssertEqual(sweepMismatches(planned, match: expected), [], "control \(label)")
                let cabinetWidth = try Clearance.inches(doorCount == 2 ? Self.doubleWidth : family.width)
                let mutant = planned.map { Sweep(hinge: $0.hinge, closed: $0.closed, open: $0.open, radius: cabinetWidth) }
                let mismatches = sweepMismatches(mutant, match: expected)
                if built.leaves.contains(where: { $0.width < cabinetWidth - tolerance }) {
                    XCTAssertTrue(mismatches.contains { $0.hasSuffix("radius") }, "cabinet-width mutant \(label): \(mismatches)")
                } else {
                    XCTAssertEqual(mismatches, [], "full-width leaves are unchanged by the cabinet-width mutant \(label)")
                }
            }
        }
    }

    /// The wrong-side hinge mutant hinges every leaf on the edge opposite its declared handing. The oracle must reject that
    /// geometry in every family, and the planned sweeps must pass the same oracle.
    func testWrongSideHingeMutantFailsTheHingeOracleAndTheControlPasses() throws {
        let cases: [(side: RoomDoorSwingSide, doorCount: Int)] = [(.leftHand, 1), (.rightHand, 1), (.doubleLeaf, 2)]
        for family in Self.families {
            for item in cases {
                let label = "\(family.id.rawValue) \(item.side) with \(item.doorCount) door(s)"
                let placed = try fixture(family, side: item.side, doorCount: item.doorCount)
                let built = try build(placed, family)
                let scene = try Clearance.room(fixtures: [placed])
                let expected = oracleSweeps(built, side: item.side)
                XCTAssertEqual(sweepMismatches(try plannedSweeps(placed, scene: scene), match: expected), [], "control \(label)")
                let mutant = oracleSweeps(built, side: item.side, mirrored: true)
                XCTAssertFalse(sweepMismatches(mutant, match: expected).isEmpty, "wrong-side hinge mutant \(label)")
            }
        }
    }

    /// The wrong-side pull mutant mirrors each refrigerator and freezer pull about its leaf's midline, which places it on the
    /// pivot side. The hardware oracle must measure it off its free-edge target, and the generated pull must sit on the target.
    func testWrongSidePullMutantFailsTheHardwareOracleAndTheControlPasses() throws {
        let threeInches = try Clearance.inches(3)
        let families = [try family(.rxRefrigerator), try family(.rxFreezer)]
        for family in families {
            for side in [RoomDoorSwingSide.leftHand, .rightHand] {
                let label = "\(family.id.rawValue) \(side)"
                let placed = try fixture(family, side: side)
                let built = try build(placed, family)
                let leaf = try XCTUnwrap(built.leaves.first)
                let inboard: Double = side == .leftHand ? -1 : 1
                let target = freeEdge(leaf, side) + inboard * threeInches
                let pulls = Assembly.select(built.parts, component: family.component, slot: .handle)
                XCTAssertEqual(pulls.count, 1, label)
                XCTAssertEqual(uCenter(try XCTUnwrap(pulls.first).mesh, in: built.frame), target, accuracy: tolerance, "control \(label)")

                let mutated = try built.parts.map { part -> RoomPharmacyAssemblyPart in
                    guard part.component == family.component, part.materialSlot == .handle else { return part }
                    let mirrored = try RoomPharmacyRetrievalOracle.mapped(part.mesh) { point in
                        let shift = 2 * (leaf.midU - built.frame.u(P(x: point.x, z: point.z)))
                        return SIMD3(point.x + built.frame.x.x * shift, point.y, point.z + built.frame.x.z * shift)
                    }
                    return RoomPharmacyAssemblyPart(component: part.component, materialSlot: part.materialSlot, mesh: mirrored)
                }
                let mutantPull = try XCTUnwrap(Assembly.select(mutated, component: family.component, slot: .handle).first)
                let mutantCenter = uCenter(mutantPull.mesh, in: built.frame)
                XCTAssertEqual(mutantCenter, 2 * leaf.midU - target, accuracy: tolerance, "mirrored about the leaf midline \(label)")
                XCTAssertGreaterThan(abs(mutantCenter - target), tolerance, "wrong-side pull mutant \(label)")
            }
        }
    }
}
