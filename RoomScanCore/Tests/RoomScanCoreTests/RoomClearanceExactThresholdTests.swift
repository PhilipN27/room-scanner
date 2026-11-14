import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-025 and VAL-CORE-028: exact canonical-meter threshold decisions.
///
/// The expected values are literal meters, independent of `RoomArchitecturalUnits` and of the inch
/// fixtures. One inch is 0.0254 m, so 36, 42, and 48 inches are 0.9144, 1.0668, and 1.2192 m.
/// Each boundary is checked at the value itself, at its next lower binary neighbor, and at 1e-10 m
/// below it. That shortfall is far above binary rounding and far below the 1e-9 m length tolerance,
/// so restoring a tolerant comparison changes at least one of these results.
final class RoomClearanceExactThresholdTests: XCTestCase {
    private let shortfall = 1e-10

    func testThresholdsAreTheExactInchValuesInCanonicalMeters() throws {
        XCTAssertEqual(RoomClearanceThresholds.publicRouteMinimumMeters, 0.9144)
        XCTAssertEqual(RoomClearanceThresholds.publicRouteWarningMeters, 1.0668)
        XCTAssertEqual(RoomClearanceThresholds.publicRouteOptimalMeters, 1.2192)
        XCTAssertEqual(try RoomClearanceWorkflowRequirement(minimumInches: 42).minimumMeters, 1.0668)
        XCTAssertEqual(try RoomClearanceWorkflowRequirement(minimumInches: 48).minimumMeters, 1.2192)
    }

    func testPublicRouteBandsCompareEachBoundaryAndItsShortfallDirectly() {
        let cases: [(name: String, width: Double, color: RoomClearanceColor, label: RoomClearanceLabel)] = [
            ("36 inches minus 1e-10 m", 0.9144 - shortfall, .red, .minimumFailure),
            ("36 inches, next binary value below", 0.9144.nextDown, .red, .minimumFailure),
            ("36 inches exactly", 0.9144, .amber, .minimumCompliant),
            ("36 inches, next binary value above", 0.9144.nextUp, .amber, .minimumCompliant),
            ("42 inches minus 1e-10 m", 1.0668 - shortfall, .amber, .minimumCompliant),
            ("42 inches, next binary value below", 1.0668.nextDown, .amber, .minimumCompliant),
            ("42 inches exactly", 1.0668, .amber, .warning),
            ("42 inches, next binary value above", 1.0668.nextUp, .amber, .warning),
            ("48 inches minus 1e-10 m", 1.2192 - shortfall, .amber, .warning),
            ("48 inches, next binary value below", 1.2192.nextDown, .amber, .warning),
            ("48 inches exactly", 1.2192, .green, .optimal),
            ("48 inches plus 1e-10 m", 1.2192 + shortfall, .green, .optimal)
        ]
        for testCase in cases {
            let band = RoomClearanceValidator.publicRouteBand(widthMeters: testCase.width)
            XCTAssertEqual(band.color, testCase.color, testCase.name)
            XCTAssertEqual(band.label, testCase.label, testCase.name)
        }
    }

    func testWorkflowLanePassesAtTheConfiguredMinimumAndFailsEveryShortfall() throws {
        let minimum42 = try RoomClearanceWorkflowRequirement(minimumInches: 42).minimumMeters
        let minimum48 = try RoomClearanceWorkflowRequirement(minimumInches: 48).minimumMeters
        let cases: [(name: String, distance: Double, minimum: Double, passes: Bool)] = [
            ("42 inches exactly", minimum42, minimum42, true),
            ("42 inches plus 1e-10 m", minimum42 + shortfall, minimum42, true),
            ("42 inches minus 1e-10 m", minimum42 - shortfall, minimum42, false),
            ("42 inches, next binary value below", minimum42.nextDown, minimum42, false),
            ("48 inches exactly", minimum48, minimum48, true),
            ("48 inches plus 1e-10 m", minimum48 + shortfall, minimum48, true),
            ("48 inches minus 1e-10 m", minimum48 - shortfall, minimum48, false),
            ("48 inches, next binary value below", minimum48.nextDown, minimum48, false)
        ]
        for testCase in cases {
            XCTAssertEqual(
                RoomClearanceValidator.workflowLanePasses(distanceMeters: testCase.distance, minimumMeters: testCase.minimum),
                testCase.passes,
                testCase.name
            )
        }
    }

    func testEveryPositiveShortfallBelowAConfiguredLaneMinimumIsRed() throws {
        for inches in stride(from: 42.0, through: 48.0, by: 0.5) {
            let minimumMeters = try RoomClearanceWorkflowRequirement(minimumInches: inches).minimumMeters
            XCTAssertTrue(RoomClearanceValidator.workflowLanePasses(distanceMeters: minimumMeters, minimumMeters: minimumMeters), "\(inches) inches")
            XCTAssertFalse(
                RoomClearanceValidator.workflowLanePasses(distanceMeters: minimumMeters.nextDown, minimumMeters: minimumMeters),
                "\(inches) inches, next binary value below"
            )
            XCTAssertFalse(
                RoomClearanceValidator.workflowLanePasses(distanceMeters: minimumMeters - shortfall, minimumMeters: minimumMeters),
                "\(inches) inches minus 1e-10 m"
            )
        }
    }

    /// A direct control on stored polygons, with no scene, placement, or trigonometry. The bench edge lies
    /// on z = 0. The rack is an angled quadrilateral whose nearest vertex is `(0.25, nearestZ)`. Its other
    /// vertices lie at z 1.4 or higher, so the closest pair is that vertex and its foot on the bench edge.
    func testClosestPairDistinguishesExactAngledBoundaryFromItsNextDownNeighbor() {
        let bench = [
            RoomArchitecturalPlanPoint(x: -1, z: -1),
            RoomArchitecturalPlanPoint(x: 1, z: -1),
            RoomArchitecturalPlanPoint(x: 1, z: 0),
            RoomArchitecturalPlanPoint(x: -1, z: 0)
        ]
        let boundary = 1.0668
        func rack(nearestZ: Double) -> [RoomArchitecturalPlanPoint] {
            [
                RoomArchitecturalPlanPoint(x: 0.25, z: nearestZ),
                RoomArchitecturalPlanPoint(x: 0.75, z: 1.5),
                RoomArchitecturalPlanPoint(x: -0.5, z: 2.0),
                RoomArchitecturalPlanPoint(x: -0.9, z: 1.4)
            ]
        }

        let exact = RoomClearanceGeometry.closestPair(bench, rack(nearestZ: boundary))
        XCTAssertEqual(exact.distance, boundary)
        XCTAssertTrue(RoomClearanceValidator.workflowLanePasses(distanceMeters: exact.distance, minimumMeters: boundary))

        let neighbor = RoomClearanceGeometry.closestPair(bench, rack(nearestZ: boundary.nextDown))
        XCTAssertEqual(neighbor.distance, boundary.nextDown)
        XCTAssertFalse(RoomClearanceValidator.workflowLanePasses(distanceMeters: neighbor.distance, minimumMeters: boundary))
    }
}
