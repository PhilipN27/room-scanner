import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-028: pass-behind workflow lanes between verification benches and drug bays or will-call racks.
final class RoomClearanceWorkflowLaneTests: XCTestCase {
    typealias Support = RoomClearanceTestSupport

    private let benchName = "bench.verify"
    private let bayName = "bay.fast"

    /// A 36 by 16 inch drug bay, rotated by `rotationDegrees`. The bench is centered at (120, 60) inches
    /// with its 84 by 30 inch footprint, so its south face is at z = 75 inches. The bay's nearest corner
    /// sits `gapInches` south of that face.
    private func laneScene(gapInches: Double, rotationDegrees: Double = 0) throws -> RoomArchitecturalScene {
        let bayHalfWidth = 18.0
        let bayHalfDepth = 8.0
        let rotation = Support.radians(rotationDegrees)
        let reach = bayHalfWidth * sin(rotation) + bayHalfDepth * cos(rotation)
        let bench = try Support.fixture(.rxWorkstation, name: benchName, x: 120, z: 60)
        let bay = try Support.fixture(
            .rxDrugBay,
            name: bayName,
            x: 120,
            z: 75 + gapInches + reach,
            rotationDegrees: rotationDegrees,
            variant: try RoomPharmacyFixtureTestSupport.variant(.rxDrugBay, depthInches: 16)
        )
        return try Support.room(depthInches: 200, fixtures: [bench, bay])
    }

    private func requirement(_ inches: Double) throws -> RoomClearanceWorkflowRequirement {
        try RoomClearanceWorkflowRequirement(minimumInches: inches)
    }

    private func evaluate(_ scene: RoomArchitecturalScene, minimum: Double) throws -> RoomClearanceResult {
        RoomClearanceValidator.evaluateWorkflowLane(
            bench: try Support.identifier(benchName),
            rack: try Support.identifier(bayName),
            requirement: try requirement(minimum),
            in: scene
        )
    }

    // MARK: Configuration

    func testConfiguredMinimumIsLimitedToFortyTwoThroughFortyEightInches() throws {
        XCTAssertNoThrow(try RoomClearanceWorkflowRequirement(minimumInches: 42))
        XCTAssertNoThrow(try RoomClearanceWorkflowRequirement(minimumInches: 48))
        XCTAssertEqual(try requirement(42).minimumMeters, try Support.inches(42), accuracy: 1e-15)
        XCTAssertEqual(try requirement(48).minimumMeters, try Support.inches(48), accuracy: 1e-15)

        for rejected in [41.999, 48.001, 0, 36, .nan, .infinity] {
            XCTAssertThrowsError(try RoomClearanceWorkflowRequirement(minimumInches: rejected), "minimum \(rejected)") { error in
                XCTAssertTrue(error is RoomClearanceConfigurationError, "minimum \(rejected)")
            }
        }
    }

    // MARK: Exact, above, and shortfall

    func testExactAndAboveConfiguredMinimumPass() throws {
        for minimum in [42.0, 48.0] {
            for gap in [minimum, minimum + 0.001, minimum + 6] {
                let scene = try laneScene(gapInches: gap)
                let result = try evaluate(scene, minimum: minimum)
                guard let measurement = Support.assertEvaluated(result, color: .green, label: .pass) else {
                    continue
                }
                try Support.assertMeters(measurement.measuredMeters, inches: gap)
                XCTAssertEqual(measurement.requiredMeters ?? -1, try Support.inches(minimum), accuracy: 1e-12)
            }
        }
    }

    func testAnyPositiveShortfallIsRedMinimumFailure() throws {
        let cases: [(gap: Double, minimum: Double)] = [(41.999, 42), (42, 48), (47.999, 48)]
        for testCase in cases {
            let scene = try laneScene(gapInches: testCase.gap)
            let result = try evaluate(scene, minimum: testCase.minimum)
            guard let measurement = Support.assertEvaluated(result, color: .red, label: .minimumFailure) else {
                continue
            }
            try Support.assertMeters(measurement.measuredMeters, inches: testCase.gap)
        }
    }

    // MARK: Angled footprints

    func testRotatedBayIsMeasuredAtItsTrueCornerSeparation() throws {
        // At 30 degrees, the nearest bay corner is not the center of an edge. Its coordinates carry
        // double rounding, measured at 2e-16 to 7e-16 m for gaps near 42 inches, so an exact 42 inch
        // gap cannot be placed reliably. The decision is therefore checked at 1e-10 m either side of
        // the minimum, and the measured separation is checked against the requested gap at 1e-12 m.
        let minimumMeters = try requirement(42).minimumMeters
        let passing = try laneScene(gapInches: (minimumMeters + 1e-10) / 0.0254, rotationDegrees: 30)
        let pass = Support.assertEvaluated(try evaluate(passing, minimum: 42), color: .green, label: .pass)
        XCTAssertEqual(pass?.measuredMeters ?? -1, minimumMeters + 1e-10, accuracy: 1e-12)

        let failing = try laneScene(gapInches: (minimumMeters - 1e-10) / 0.0254, rotationDegrees: 30)
        let fail = Support.assertEvaluated(try evaluate(failing, minimum: 42), color: .red, label: .minimumFailure)
        XCTAssertEqual(fail?.measuredMeters ?? -1, minimumMeters - 1e-10, accuracy: 1e-12)
    }

    func testQuarterTurnedBayPassesAtExactConfiguredMinimumAndFailsOneTenthNanometerShort() throws {
        // A 90 degree turn places the corners on the axes, so their coordinates round exactly and the
        // configured minimum itself is a valid boundary for a rotated footprint.
        for minimum in [42.0, 48.0] {
            let minimumMeters = try requirement(minimum).minimumMeters
            let exact = try laneScene(gapInches: minimum, rotationDegrees: 90)
            let pass = Support.assertEvaluated(try evaluate(exact, minimum: minimum), color: .green, label: .pass)
            XCTAssertEqual(pass?.measuredMeters ?? -1, minimumMeters, accuracy: 1e-12, "minimum \(minimum)")

            let short = try laneScene(gapInches: (minimumMeters - 1e-10) / 0.0254, rotationDegrees: 90)
            _ = Support.assertEvaluated(try evaluate(short, minimum: minimum), color: .red, label: .minimumFailure)
        }
    }

    func testOneTenthNanometerShortOfEachConfiguredMinimumIsRed() throws {
        for minimum in [42.0, 48.0] {
            let minimumMeters = try requirement(minimum).minimumMeters
            let scene = try laneScene(gapInches: (minimumMeters - 1e-10) / 0.0254)
            let result = try evaluate(scene, minimum: minimum)
            guard let measurement = Support.assertEvaluated(result, color: .red, label: .minimumFailure) else {
                continue
            }
            XCTAssertEqual(measurement.measuredMeters, minimumMeters - 1e-10, accuracy: 1e-12, "minimum \(minimum)")
        }
    }

    func testOneTenthNanometerAboveEachConfiguredMinimumPasses() throws {
        for minimum in [42.0, 48.0] {
            let minimumMeters = try requirement(minimum).minimumMeters
            let scene = try laneScene(gapInches: (minimumMeters + 1e-10) / 0.0254)
            let result = try evaluate(scene, minimum: minimum)
            _ = Support.assertEvaluated(result, color: .green, label: .pass)
        }
    }

    // MARK: Reports

    func testLaneReportsEndpointsRackIdentityAndBothFootprints() throws {
        let scene = try laneScene(gapInches: 42)
        let result = try evaluate(scene, minimum: 42)
        guard let measurement = Support.assertEvaluated(result, color: .green, label: .pass) else {
            return
        }
        XCTAssertEqual(measurement.obstructionIDs, [try Support.obstruction(.fixture, bayName)])
        XCTAssertEqual(measurement.segments.count, 1)
        guard let segment = measurement.segments.first else {
            return
        }
        XCTAssertEqual(segment.start.z, try Support.inches(75), accuracy: 1e-9, "bench endpoint")
        XCTAssertEqual(segment.end.z, try Support.inches(117), accuracy: 1e-9, "bay endpoint")
        XCTAssertEqual(segment.lengthMeters, try Support.inches(42), accuracy: 1e-9)
        XCTAssertEqual(measurement.polygons.count, 2)
    }

    // MARK: Missing lane geometry

    func testMissingBenchOrRackIsNotEvaluated() throws {
        let scene = try laneScene(gapInches: 42)
        let missingRack = RoomClearanceValidator.evaluateWorkflowLane(
            bench: try Support.identifier(benchName),
            rack: try Support.identifier("bay.absent"),
            requirement: try requirement(42),
            in: scene
        )
        Support.assertNotEvaluated(missingRack, .missingLaneGeometry)

        let missingBench = RoomClearanceValidator.evaluateWorkflowLane(
            bench: try Support.identifier("bench.absent"),
            rack: try Support.identifier(bayName),
            requirement: try requirement(42),
            in: scene
        )
        Support.assertNotEvaluated(missingBench, .missingLaneGeometry)
    }

    func testBenchWithoutAnyRackReportsMissingLaneGeometry() throws {
        let bench = try Support.fixture(.rxWorkstation, name: benchName, x: 120, z: 60)
        let scene = try Support.room(depthInches: 200, fixtures: [bench])

        let results = RoomClearanceValidator.evaluateWorkflowLanes(requirement: try requirement(42), in: scene)
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.subject, .workflowLane(bench: try Support.identifier(benchName), rack: nil))
        if let result = results.first {
            Support.assertNotEvaluated(result, .missingLaneGeometry)
        }
    }

    func testEveryBenchRackPairIsReportedInIdentityOrder() throws {
        let bench = try Support.fixture(.rxWorkstation, name: benchName, x: 120, z: 60)
        let bayB = try Support.fixture(.rxDrugBay, name: "bay.b", x: 40, z: 150)
        let bayA = try Support.fixture(.rxDrugBay, name: "bay.a", x: 120, z: 150)
        let willCall = try Support.fixture(.rxWillCall, name: "wc.main", x: 60, z: 110)
        let scene = try Support.room(depthInches: 200, fixtures: [bench, bayB, bayA, willCall])

        let results = RoomClearanceValidator.evaluateWorkflowLanes(requirement: try requirement(42), in: scene)
        XCTAssertEqual(results.map(\.subject), [
            .workflowLane(bench: try Support.identifier(benchName), rack: try Support.identifier("bay.a")),
            .workflowLane(bench: try Support.identifier(benchName), rack: try Support.identifier("bay.b")),
            .workflowLane(bench: try Support.identifier(benchName), rack: try Support.identifier("wc.main"))
        ])
    }
}
