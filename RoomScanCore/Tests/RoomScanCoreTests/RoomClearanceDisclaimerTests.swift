import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-030: the approved planning disclaimer survives persistence and accompanies every clearance status.
final class RoomClearanceDisclaimerTests: XCTestCase {
    typealias Support = RoomClearanceTestSupport

    /// The approved text, written out here so that drift in the schema constant fails this golden check.
    private let goldenDisclaimer = "Planning assistance only. Dimensioned plans, fixture schedules, and ADA/pharmacy overlays assist space planning and contractor coordination. They do not constitute final construction documents, structural engineering, MEP, life-safety, or State Board of Pharmacy approval, which require licensed sign-off where mandated."

    private struct Status {
        let name: String
        let result: RoomClearanceResult
    }

    func testSchemaAndClearanceDisclaimersMatchTheApprovedGoldenText() {
        XCTAssertEqual(RoomArchitecturalSceneSchema.planningDisclaimer, goldenDisclaimer)
        XCTAssertEqual(RoomClearancePlanningDisclaimer.text, goldenDisclaimer)
    }

    func testSceneRoundTripKeepsTheDisclaimerInPersistedMetadata() throws {
        let swing = RoomDoorSwing(side: .leftHand, direction: .intoRoom, arcDegrees: 90)
        let fixture = try Support.fixture(.rxSafe, name: "fixture.safe", x: 120, z: 60, swing: swing)
        let door = try Support.door("opening.south", host: "wall.south", offsetInches: 102)
        let scene = try Support.room(openings: [door], fixtures: [fixture])

        let data = try RoomArchitecturalSceneCodec.encode(scene)
        let document = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let planning = document?["planning"] as? [String: Any]
        XCTAssertEqual(planning?["disclaimer"] as? String, goldenDisclaimer)

        let decoded = try RoomArchitecturalSceneCodec.decode(data)
        XCTAssertEqual(decoded.planning.disclaimer, goldenDisclaimer)
        XCTAssertEqual(try RoomArchitecturalSceneCodec.encode(decoded), data, "a round trip is byte-identical")
    }

    func testStaleDisclaimerTextIsRejectedWhenDecoding() throws {
        let data = try RoomArchitecturalSceneCodec.encode(try Support.room())
        guard var document = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              var planning = document["planning"] as? [String: Any]
        else {
            return XCTFail("The encoded scene has no planning object")
        }
        planning["disclaimer"] = "Planning help only. Layout and clearance results are not licensed approval."
        document["planning"] = planning
        let stale = try JSONSerialization.data(withJSONObject: document, options: [.sortedKeys])

        XCTAssertThrowsError(try RoomArchitecturalSceneCodec.decode(stale))
    }

    func testEveryClearanceStatusCarriesTheGoldenDisclaimer() throws {
        let statuses = try clearanceStatuses()
        let colors = Set(statuses.compactMap { $0.result.color?.rawValue })
        XCTAssertEqual(colors, ["red", "amber", "green"], "every evaluated color is represented")
        XCTAssertTrue(statuses.contains { $0.result.measurement == nil }, "a not-evaluated status is represented")

        for status in statuses {
            XCTAssertEqual(status.result.disclaimer, goldenDisclaimer, status.name)
        }
    }

    func testGoldenSnapshotsForGreenAmberRedAndNotEvaluatedStatuses() throws {
        let statuses = [
            Status(name: "route-48", result: try routeResult(clearInches: 48)),
            Status(name: "route-42", result: try routeResult(clearInches: 42)),
            Status(name: "route-35.999", result: try routeResult(clearInches: 35.999)),
            Status(name: "route-degenerate", result: try degenerateRouteResult())
        ]
        let lines = statuses.map { status -> String in
            let color = status.result.color?.rawValue ?? "none"
            let label = status.result.measurement?.label.rawValue ?? "none"
            return "\(status.name)|\(color)|\(label)|\(status.result.disclaimer)"
        }

        XCTAssertEqual(lines.joined(separator: "\n"), """
        route-48|green|optimal|Planning assistance only. Dimensioned plans, fixture schedules, and ADA/pharmacy overlays assist space planning and contractor coordination. They do not constitute final construction documents, structural engineering, MEP, life-safety, or State Board of Pharmacy approval, which require licensed sign-off where mandated.
        route-42|amber|warning|Planning assistance only. Dimensioned plans, fixture schedules, and ADA/pharmacy overlays assist space planning and contractor coordination. They do not constitute final construction documents, structural engineering, MEP, life-safety, or State Board of Pharmacy approval, which require licensed sign-off where mandated.
        route-35.999|red|minimumFailure|Planning assistance only. Dimensioned plans, fixture schedules, and ADA/pharmacy overlays assist space planning and contractor coordination. They do not constitute final construction documents, structural engineering, MEP, life-safety, or State Board of Pharmacy approval, which require licensed sign-off where mandated.
        route-degenerate|none|none|Planning assistance only. Dimensioned plans, fixture schedules, and ADA/pharmacy overlays assist space planning and contractor coordination. They do not constitute final construction documents, structural engineering, MEP, life-safety, or State Board of Pharmacy approval, which require licensed sign-off where mandated.
        """)
    }

    func testDisclaimersAndDiagnosticsNeverImplyApproval() throws {
        let forbidden = [
            "is approved",
            "approved for",
            "certified",
            "code compliant",
            "meets code",
            "passes code",
            "complies with",
            "stamped"
        ]
        for status in try clearanceStatuses() {
            let texts = [status.result.disclaimer] + status.result.diagnostics.map(\.message)
            for text in texts {
                let lowered = text.lowercased()
                for phrase in forbidden {
                    XCTAssertFalse(lowered.contains(phrase), "\(status.name) must not say \"\(phrase)\"")
                }
            }
        }
    }

    // MARK: Fixtures

    /// One result for each status family: public routes, turning spaces, workflow lanes, and swings.
    private func clearanceStatuses() throws -> [Status] {
        var statuses: [Status] = [
            Status(name: "route-green", result: try routeResult(clearInches: 48)),
            Status(name: "route-amber", result: try routeResult(clearInches: 42)),
            Status(name: "route-red", result: try routeResult(clearInches: 35.999)),
            Status(name: "route-not-evaluated", result: try degenerateRouteResult())
        ]

        let open = try Support.room()
        statuses.append(Status(name: "turning-green", result: RoomClearanceValidator.evaluateTurningSpace(
            id: try Support.identifier("turning.open"),
            center: try Support.point(120, 60),
            in: open
        )))
        let column = try Support.rectangularColumn("column.turning", centerX: 150, centerZ: 60, widthInches: 12, depthInches: 12)
        statuses.append(Status(name: "turning-red", result: RoomClearanceValidator.evaluateTurningSpace(
            id: try Support.identifier("turning.blocked"),
            center: try Support.point(120, 60),
            in: try Support.room(columns: [column])
        )))
        statuses.append(Status(name: "turning-not-evaluated", result: RoomClearanceValidator.evaluateTurningSpace(
            id: try Support.identifier("turning.outside"),
            center: try Support.point(-20, 60),
            in: open
        )))

        let bench = try Support.fixture(.rxWorkstation, name: "bench.verify", x: 120, z: 60)
        let bay = try Support.fixture(.rxDrugBay, name: "bay.fast", x: 120, z: 125, variant: try RoomPharmacyFixtureTestSupport.variant(.rxDrugBay, depthInches: 16))
        let lanes = try Support.room(depthInches: 200, fixtures: [bench, bay])
        statuses.append(Status(name: "lane-green", result: RoomClearanceValidator.evaluateWorkflowLane(
            bench: try Support.identifier("bench.verify"),
            rack: try Support.identifier("bay.fast"),
            requirement: try RoomClearanceWorkflowRequirement(minimumInches: 42),
            in: lanes
        )))
        statuses.append(Status(name: "lane-red", result: RoomClearanceValidator.evaluateWorkflowLane(
            bench: try Support.identifier("bench.verify"),
            rack: try Support.identifier("bay.fast"),
            requirement: try RoomClearanceWorkflowRequirement(minimumInches: 48),
            in: lanes
        )))
        let benchOnly = try Support.room(depthInches: 200, fixtures: [bench])
        statuses.append(Status(name: "lane-not-evaluated", result: try XCTUnwrap(
            RoomClearanceValidator.evaluateWorkflowLanes(requirement: try RoomClearanceWorkflowRequirement(minimumInches: 42), in: benchOnly).first
        )))

        let door = try Support.door("opening.south", host: "wall.south", offsetInches: 102)
        statuses.append(Status(name: "swing-green", result: RoomClearanceValidator.evaluateSwing(
            .wallOpening(try Support.identifier("opening.south")),
            in: try Support.room(openings: [door])
        )))
        let blockingColumn = try Support.rectangularColumn("column.swing", centerX: 120, centerZ: 100, widthInches: 12, depthInches: 12)
        statuses.append(Status(name: "swing-red", result: RoomClearanceValidator.evaluateSwing(
            .wallOpening(try Support.identifier("opening.south")),
            in: try Support.room(openings: [door], columns: [blockingColumn])
        )))
        let undeclaredSafe = try Support.fixture(.rxSafe, name: "fixture.safe", x: 120, z: 60)
        statuses.append(Status(name: "swing-not-evaluated", result: RoomClearanceValidator.evaluateSwing(
            .fixture(try Support.identifier("fixture.safe")),
            in: try Support.room(fixtures: [undeclaredSafe])
        )))
        return statuses
    }

    /// A 240 by 120 inch room with a north column that leaves `clearInches` to the south wall, built so
    /// the measured gap is exactly that many inches in canonical meters. The endpoints sit 57 inches from
    /// the side walls, so terminal crossings never measure below the column gap.
    private func routeResult(clearInches: Double) throws -> RoomClearanceResult {
        let gap = try Support.exactSouthGap(gapMeters: Support.inches(clearInches))
        return RoomClearanceValidator.evaluatePublicRoute(
            id: try Support.identifier("route.main"),
            waypoints: [
                RoomArchitecturalPlanPoint(x: try Support.inches(60), z: gap.routeZ),
                RoomArchitecturalPlanPoint(x: try Support.inches(180), z: gap.routeZ)
            ],
            in: gap.scene
        )
    }

    private func degenerateRouteResult() throws -> RoomClearanceResult {
        RoomClearanceValidator.evaluatePublicRoute(
            id: try Support.identifier("route.main"),
            waypoints: [try Support.point(12, 60)],
            in: try Support.room()
        )
    }
}
