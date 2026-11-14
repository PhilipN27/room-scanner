import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-027 and VAL-CORE-029: validator matrices at exact tangent contacts of swept arcs and leaf lines.
///
/// Every obstacle is placed from the planner's leaf frame in canonical meters. Expected areas are independent
/// closed forms: a full disk, zero, a circular segment, or the two-circle lens written out in this file.
/// A positive expected area must be a red fail that names the obstruction and reports that area. Zero must be
/// a green pass with no witness.
final class RoomClearanceTangentMatrixTests: XCTestCase {
    typealias Support = RoomClearanceTestSupport

    private let epsilon = 1e-4
    private let areaAccuracy = 1e-12

    /// The planner's frame for one leaf. `at(a, b)` is the point `hinge + closed * a + open * b`.
    private struct Frame {
        let leaf: RoomClearanceSwingPlan.Leaf

        var hinge: RoomArchitecturalPlanPoint { leaf.hinge }
        var radius: Double { leaf.radius }

        func at(_ closedDistance: Double, _ openDistance: Double) -> RoomArchitecturalPlanPoint {
            RoomClearanceGeometry.add(
                leaf.hinge,
                RoomClearanceGeometry.add(
                    RoomClearanceGeometry.scale(leaf.closed, closedDistance),
                    RoomClearanceGeometry.scale(leaf.open, openDistance)
                )
            )
        }

        /// A center on the 45 degree bisector at `distance` from the hinge.
        func bisector(_ distance: Double) -> RoomArchitecturalPlanPoint {
            let component = distance / 2.0.squareRoot()
            return at(component, component)
        }
    }

    /// The area of two disks of radii `first` and `second` whose centers are `distance` apart, from the
    /// standard lens formula. The test computes it independently of the production helper.
    private func lens(_ first: Double, _ second: Double, _ distance: Double) -> Double {
        let firstAngle = acos((distance * distance + first * first - second * second) / (2 * distance * first))
        let secondAngle = acos((distance * distance + second * second - first * first) / (2 * distance * second))
        let kite = (-distance + first + second) * (distance + first - second) * (distance - first + second) * (distance + first + second)
        return first * first * firstAngle + second * second * secondAngle - 0.5 * kite.squareRoot()
    }

    private func southDoor(widthMeters: Double) throws -> RoomWallOpening {
        try Support.door("opening.south", host: "wall.south", offsetInches: 90, widthInches: Support.inchesFromMeters(widthMeters))
    }

    private func leafFrame(of scene: RoomArchitecturalScene, opening: String) throws -> Frame {
        Frame(leaf: try Support.firstLeaf(scene, opening: opening))
    }

    private func roundColumn(_ name: String, at center: RoomArchitecturalPlanPoint, radius: Double) throws -> RoomArchitecturalColumn {
        try Support.roundColumn(name, centerMeters: center, diameterMeters: 2 * radius)
    }

    private func turningCircle(at center: RoomArchitecturalPlanPoint, in scene: RoomArchitecturalScene) throws -> RoomClearanceResult {
        RoomClearanceValidator.evaluateTurningSpace(
            id: try Support.identifier("turning.space"),
            center: try Support.point(Support.inchesFromMeters(center.x), Support.inchesFromMeters(center.z)),
            in: scene
        )
    }

    /// Positive `area` is a red fail with exactly one witness, `obstruction`. Zero is a green pass with none.
    private func assertOutcome(
        _ result: RoomClearanceResult,
        area: Double,
        obstruction: RoomClearanceObstructionID,
        _ label: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        if area > 0 {
            guard let measurement = Support.assertEvaluated(result, color: .red, label: .fail, file: file, line: line) else {
                return
            }
            XCTAssertEqual(measurement.obstructionIDs, [obstruction], label, file: file, line: line)
            XCTAssertEqual(measurement.intrusions.map(\.obstructionID), [obstruction], label, file: file, line: line)
            XCTAssertEqual(
                measurement.intrusions.first?.areaSquareMeters ?? -1,
                area,
                accuracy: areaAccuracy,
                label,
                file: file,
                line: line
            )
        } else {
            guard let measurement = Support.assertEvaluated(result, color: .green, label: .pass, file: file, line: line) else {
                return
            }
            XCTAssertEqual(measurement.obstructionIDs, [], label, file: file, line: line)
            XCTAssertEqual(measurement.intrusions, [], label, file: file, line: line)
        }
    }

    // MARK: Round column on the 1 m door

    func testRoundColumnAtBisectorIsInternalAndExternalArcTangency() throws {
        let radius = 0.1
        let door = try southDoor(widthMeters: 1)
        let frame = try leafFrame(of: Support.room(openings: [door]), opening: "opening.south")
        let disk = Double.pi * radius * radius
        let obstruction = try Support.obstruction(.column, "column.round")
        let cases: [(name: String, center: RoomArchitecturalPlanPoint, area: Double)] = [
            ("bisector internal tangency", frame.bisector(frame.radius - radius), disk),
            ("bisector external tangency", frame.bisector(frame.radius + radius), 0),
            (
                "bisector internal moved out",
                frame.bisector(frame.radius - radius + epsilon),
                lens(frame.radius, radius, frame.radius - radius + epsilon)
            ),
            (
                "bisector external moved in",
                frame.bisector(frame.radius + radius - epsilon),
                lens(frame.radius, radius, frame.radius + radius - epsilon)
            )
        ]
        for testCase in cases {
            let column = try roundColumn("column.round", at: testCase.center, radius: radius)
            let scene = try Support.room(openings: [door], columns: [column])
            let result = RoomClearanceValidator.evaluateSwing(.wallOpening(try Support.identifier("opening.south")), in: scene)
            assertOutcome(result, area: testCase.area, obstruction: obstruction, testCase.name)
        }
    }

    func testRoundColumnFlushWithOpenLeafLineIsInternalOrExternalContact() throws {
        // The open leaf line runs along `open` through the hinge. A column of `radius` against it is tangent when
        // its center sits `radius` from the line on either side.
        let radius = 0.1
        let door = try southDoor(widthMeters: 1)
        let frame = try leafFrame(of: Support.room(openings: [door]), opening: "opening.south")
        let disk = Double.pi * radius * radius
        let segment = Support.circularSegmentArea(radius: radius, depth: radius - epsilon)
        let obstruction = try Support.obstruction(.column, "column.round")
        let cases: [(name: String, center: RoomArchitecturalPlanPoint, area: Double)] = [
            ("open line internal tangency", frame.at(radius, 0.5), disk),
            ("open line external tangency", frame.at(-radius, 0.5), 0),
            ("open line internal moved out", frame.at(radius - epsilon, 0.5), disk - segment),
            ("open line external moved in", frame.at(-radius + epsilon, 0.5), segment)
        ]
        for testCase in cases {
            let column = try roundColumn("column.round", at: testCase.center, radius: radius)
            let scene = try Support.room(openings: [door], columns: [column])
            let result = RoomClearanceValidator.evaluateSwing(.wallOpening(try Support.identifier("opening.south")), in: scene)
            assertOutcome(result, area: testCase.area, obstruction: obstruction, testCase.name)
        }
    }

    func testRoundColumnFlushWithClosedLeafLineIsInternalOrExternalContact() throws {
        // The closed leaf line runs along `closed` through the hinge, which is the host wall's centerline for a
        // wall-hung door. The column's center sits `radius` from that line on either side.
        let radius = 0.1
        let door = try southDoor(widthMeters: 1)
        let frame = try leafFrame(of: Support.room(openings: [door]), opening: "opening.south")
        let disk = Double.pi * radius * radius
        let segment = Support.circularSegmentArea(radius: radius, depth: radius - epsilon)
        let obstruction = try Support.obstruction(.column, "column.round")
        let cases: [(name: String, center: RoomArchitecturalPlanPoint, area: Double)] = [
            ("closed line internal tangency", frame.at(0.5, radius), disk),
            ("closed line external tangency", frame.at(0.5, -radius), 0),
            ("closed line internal moved out", frame.at(0.5, radius - epsilon), disk - segment),
            ("closed line external moved in", frame.at(0.5, -radius + epsilon), segment)
        ]
        for testCase in cases {
            let column = try roundColumn("column.round", at: testCase.center, radius: radius)
            let scene = try Support.room(openings: [door], columns: [column])
            let result = RoomClearanceValidator.evaluateSwing(.wallOpening(try Support.identifier("opening.south")), in: scene)
            assertOutcome(result, area: testCase.area, obstruction: obstruction, testCase.name)
        }
    }

    // MARK: Opposing sweeps

    func testOpposingSweepsTangentAtTheBisectorPassAndTheLensFails() throws {
        // The hinges lie on the 45 degree bisector of each quarter, one leaf radius from the contact point.
        let radius = 1.0
        let angle = Double.pi / 4
        func opposingScene(separation: Double) throws -> RoomArchitecturalScene {
            let southHinge = 200.0 - 90.0
            let northHinge = southHinge - Support.inchesFromMeters(separation * cos(angle))
            let depth = Support.inchesFromMeters(separation * sin(angle))
            let south = try Support.door("opening.south", host: "wall.south", offsetInches: 90, widthInches: Support.inchesFromMeters(radius))
            let north = try Support.door("opening.north", host: "wall.north", offsetInches: northHinge, widthInches: Support.inchesFromMeters(radius))
            return try Support.room(lengthInches: 200, depthInches: depth, openings: [south, north])
        }
        let southID = try Support.obstruction(.swing, "opening.south")
        let northID = try Support.obstruction(.swing, "opening.north")
        let cases: [(name: String, separation: Double, area: Double)] = [
            ("external tangency", 2 * radius, 0),
            ("moved apart", 2 * radius + epsilon, 0),
            ("moved together", 2 * radius - epsilon, lens(radius, radius, 2 * radius - epsilon))
        ]
        for testCase in cases {
            let scene = try opposingScene(separation: testCase.separation)
            let south = try leafFrame(of: scene, opening: "opening.south")
            let north = try leafFrame(of: scene, opening: "opening.north")
            XCTAssertEqual(RoomClearanceGeometry.distance(south.hinge, north.hinge), testCase.separation, accuracy: 1e-12, testCase.name)
            let southResult = RoomClearanceValidator.evaluateSwing(.wallOpening(try Support.identifier("opening.south")), in: scene)
            assertOutcome(southResult, area: testCase.area, obstruction: northID, "south, \(testCase.name)")
            let northResult = RoomClearanceValidator.evaluateSwing(.wallOpening(try Support.identifier("opening.north")), in: scene)
            assertOutcome(northResult, area: testCase.area, obstruction: southID, "north, \(testCase.name)")
        }
    }

    // MARK: Sixty inch turning circle on a 2 m door

    func testSixtyInchTurningCircleAtBisectorAndOpenLeafLineMatchesClosedForms() throws {
        let radius = RoomClearanceThresholds.turningSpaceDiameterMeters / 2
        let door = try southDoor(widthMeters: 2)
        let scene = try Support.room(openings: [door])
        let frame = try leafFrame(of: scene, opening: "opening.south")
        let disk = Double.pi * radius * radius
        let swingID = try Support.obstruction(.swing, "opening.south")
        // The circle sits 0.87 m along the open leaf. That keeps it wholly inside the closed side of the quarter.
        let along = 0.87
        let cases: [(name: String, center: RoomArchitecturalPlanPoint, area: Double)] = [
            ("bisector internal tangency", frame.bisector(frame.radius - radius), disk),
            ("bisector external tangency", frame.bisector(frame.radius + radius), 0),
            (
                "bisector internal moved out",
                frame.bisector(frame.radius - radius + epsilon),
                lens(frame.radius, radius, frame.radius - radius + epsilon)
            ),
            (
                "bisector external moved in",
                frame.bisector(frame.radius + radius - epsilon),
                lens(frame.radius, radius, frame.radius + radius - epsilon)
            ),
            ("open line internal tangency", frame.at(radius, along), disk),
            ("open line external tangency", frame.at(-radius, along), 0)
        ]
        for testCase in cases {
            let result = try turningCircle(at: testCase.center, in: scene)
            assertOutcome(result, area: testCase.area, obstruction: swingID, testCase.name)
        }
    }
}
