import Foundation
import XCTest
import RoomScanCore

/// Additional user-testing controls for VAL-CORE-026...029, using the public validator.
/// Expected distances follow the declared dimensions and analytic separation/containment,
/// never a second invocation of the clearance solver. Existing threshold tests are unchanged.
final class RoomClearanceContractCoverageTests: XCTestCase {
    private typealias Support = RoomClearanceTestSupport
    private typealias Point = RoomArchitecturalPlanPoint

    func testAngledPlacedFixtureRouteNamesNearestFixturesDeterministically() throws {
        let angle = Double.pi / 6
        let variant = try RoomPharmacyFixtureTestSupport.variant(.rxDrugBay, widthInches: 36, depthInches: 16)
        // A rotated 36x16-inch rectangle has southward reach (18 sin(theta) + 8 cos(theta)) inches.
        // Its south corner is at 200 inches; the south wall's interior face is at 237 inches.
        let reach = try Support.inches(18) * sin(angle) + Support.inches(8) * cos(angle)
        let center = Point(x: try Support.inches(180), z: try Support.inches(200) - reach)
        let alpha = try Support.fixture(
            .rxDrugBay, name: "fixture.route.alpha", centerMeters: center,
            rotationRadians: angle, variant: variant
        )
        let zeta = try Support.fixture(
            .rxDrugBay, name: "fixture.route.zeta", centerMeters: center,
            rotationRadians: angle, variant: variant
        )
        let routeID = try Support.identifier("route.fixture")
        let route = try [Support.point(120, 218.5), Support.point(240, 218.5)]
        let forwardScene = try Support.room(lengthInches: 360, depthInches: 240, fixtures: [zeta, alpha])
        let reversedScene = try Support.room(lengthInches: 360, depthInches: 240, fixtures: [alpha, zeta])
        let expectedWidth = try Support.inches(237) - (center.z + reach)
        XCTAssertEqual(expectedWidth, try Support.inches(37), accuracy: 1e-12)
        XCTAssertGreaterThan(expectedWidth, 0.9144)
        XCTAssertLessThan(expectedWidth, 1.0668)

        let forward = RoomClearanceValidator.evaluatePublicRoute(id: routeID, waypoints: route, in: forwardScene)
        let reversed = RoomClearanceValidator.evaluatePublicRoute(id: routeID, waypoints: route, in: reversedScene)
        let repeated = RoomClearanceValidator.evaluatePublicRoute(id: routeID, waypoints: route, in: forwardScene)
        try record("angled-fixture-route", forward, expectedMeters: expectedWidth)
        try record("angled-fixture-route-reordered", reversed, expectedMeters: expectedWidth)
        XCTAssertEqual(forward, reversed)
        XCTAssertEqual(forward, repeated)
        XCTAssertEqual(forward.subject, .route(routeID))
        let measured = try XCTUnwrap(Support.assertEvaluated(forward, color: .amber, label: .minimumCompliant))
        XCTAssertEqual(measured.measuredMeters, expectedWidth, accuracy: 1e-12)
        XCTAssertEqual(measured.obstructionIDs, try [
            Support.obstruction(.fixture, "fixture.route.alpha"),
            Support.obstruction(.fixture, "fixture.route.zeta"),
            Support.obstruction(.wall, "wall.south")
        ])
        XCTAssertEqual(measured.segments.count, 1)
    }

    func testAccessibleCounterTurningMatrixUsesAutoDerivedState() throws {
        try assertTurningMatrix(.accessibleCounter)
    }

    func testConsultationTurningMatrixIncludesEveryBoundaryAndIncompleteCase() throws {
        try assertTurningMatrix(.consultation)
    }

    func testRestroomTurningMatrixIncludesEveryBoundaryAndIncompleteCase() throws {
        try assertTurningMatrix(.restroom)
    }

    func testNonAxisVerificationBenchLaneAtBothConfiguredMinimaAndShortfalls() throws {
        let angle = Double.pi / 6
        let benchVariant = try RoomPharmacyFixtureTestSupport.variant(
            .rxWorkstation, widthInches: 84, depthInches: 30, heightInches: 36
        )
        let rackVariant = try RoomPharmacyFixtureTestSupport.variant(.rxDrugBay, widthInches: 36, depthInches: 16)
        // Put the bench's unique south-most corner on z = 0 by exact cancellation of its
        // stored local reach. The bench is genuinely rotated, not a rotated rack substitute.
        let halfWidth = 2.1336 / 2
        let halfDepth = 0.762 / 2
        let reach = halfWidth * sin(angle) + halfDepth * cos(angle)
        let nearestX = -halfWidth * cos(angle) + halfDepth * sin(angle)
        let bench = try Support.fixture(
            .rxWorkstation, name: "bench.rotated", centerMeters: Point(x: 0, z: -reach),
            rotationRadians: angle, variant: benchVariant
        )
        XCTAssertEqual(bench.placement.rotationRadians, Double.pi / 6)
        let halfRackDepth = 0.4064 / 2
        let cases: [(name: String, offset: Double, passes: Bool)] = [
            ("exact", 0, true), ("above", 1e-10, true), ("short", -1e-10, false)
        ]
        for (inches, minimum) in [(42.0, 1.0668), (48.0, 1.2192)] {
            let requirement = try RoomClearanceWorkflowRequirement(minimumInches: inches)
            XCTAssertEqual(requirement.minimumMeters, minimum)
            for entry in cases {
                let rackCenterZ = minimum + entry.offset + halfRackDepth
                let rack = try Support.fixture(
                    .rxDrugBay, name: "rack.rotated-bench", centerMeters: Point(x: nearestX, z: rackCenterZ),
                    rotationRadians: 0, variant: rackVariant
                )
                // Every stored bench corner is at z <= 0 and every rack point is at
                // z >= rackCenterZ - halfRackDepth. The vertical connector at nearestX
                // attains that lower bound inside the rack's horizontal face.
                let expectedDistance = rackCenterZ - halfRackDepth
                if entry.name == "exact" {
                    XCTAssertEqual(expectedDistance, minimum, "the stored geometry, not its intended placement, must be exact")
                } else if entry.passes {
                    XCTAssertGreaterThan(expectedDistance, minimum)
                } else {
                    XCTAssertLessThan(expectedDistance, minimum)
                }
                let scene = try centeredLaneScene(fixtures: [bench, rack])
                let result = RoomClearanceValidator.evaluateWorkflowLane(
                    bench: bench.id, rack: rack.id, requirement: requirement, in: scene
                )
                try record("rotated-bench-\(Int(inches))-\(entry.name)", result, expectedMeters: expectedDistance)
                XCTAssertEqual(result.subject, .workflowLane(bench: bench.id, rack: rack.id))
                let measured = try XCTUnwrap(Support.assertEvaluated(
                    result, color: entry.passes ? .green : .red, label: entry.passes ? .pass : .minimumFailure
                ))
                XCTAssertEqual(measured.measuredMeters, expectedDistance)
                XCTAssertEqual(measured.requiredMeters, minimum)
                XCTAssertEqual(measured.obstructionIDs, [try Support.obstruction(.fixture, rack.id.rawValue)])
                XCTAssertEqual(measured.polygons.count, 2)
                let benchPolygon = try XCTUnwrap(measured.polygons.first)
                XCTAssertEqual(benchPolygon.map(\.z).max(), 0)
                XCTAssertTrue(benchPolygon.contains { $0.x == nearestX && $0.z == 0 })
                XCTAssertEqual(measured.polygons.last?.map(\.z).min(), expectedDistance)
                let segment = try XCTUnwrap(measured.segments.first)
                XCTAssertEqual(measured.segments.count, 1)
                XCTAssertEqual(segment.start.x, nearestX)
                XCTAssertEqual(segment.start.z, 0)
                XCTAssertEqual(segment.end.x, nearestX, accuracy: 1e-12)
                XCTAssertEqual(segment.end.z, expectedDistance)
            }
        }
    }

    func testRefrigeratorSingleAndDoubleSweepsHaveClearAndCollidingCounterparts() throws {
        for doorCount in [1, 2] {
            let variant = try RoomPharmacyFixtureTestSupport.variant(
                .rxRefrigerator, widthInches: 36, depthInches: 30, options: ["doorCount": .count(doorCount)]
            )
            let swing = RoomDoorSwing(side: doorCount == 1 ? .leftHand : .doubleLeaf, direction: .intoRoom, arcDegrees: 90)
            let fridge = try Support.fixture(
                .rxRefrigerator, name: "fixture.fridge.contract", x: 120, z: 120, variant: variant, swing: swing
            )
            // The leaves stand inside 1.5-inch side walls, so the 36-inch cabinet has 33 inches of door. The left
            // hinge is at x = 103.5 and the front face is at z = 105. A single leaf reaches 33 inches, and each
            // double leaf reaches 16.5. This 4-inch column spans x = 106...110 and z = 97...101, inside the quarter
            // disc of the lower leaf. Its farthest corner is about 10.3 inches from the hinge.
            let column = try Support.rectangularColumn(
                "column.fridge.contract", centerX: 108, centerZ: 99, widthInches: 4, depthInches: 4
            )
            let leafRadius = try Support.inches(33 / Double(doorCount))
            let farthestCorner = try hypot(Support.inches(110 - 103.5), Support.inches(105 - 97))
            XCTAssertLessThan(farthestCorner, leafRadius)
            if doorCount == 2 {
                let otherHingeGap = try Support.inches(136.5 - 110)
                XCTAssertGreaterThan(otherHingeGap, leafRadius, "the upper hinge cannot reach this column")
            }
            let clear = RoomClearanceValidator.evaluateSwing(
                .fixture(fridge.id), in: try Support.room(depthInches: 240, fixtures: [fridge])
            )
            let blocked = RoomClearanceValidator.evaluateSwing(
                .fixture(fridge.id), in: try Support.room(depthInches: 240, columns: [column], fixtures: [fridge])
            )
            try record("refrigerator-\(doorCount)-clear", clear, expectedMeters: leafRadius)
            try record("refrigerator-\(doorCount)-collision", blocked, expectedMeters: leafRadius)
            XCTAssertEqual(clear.subject, .swing(.fixture(fridge.id)))
            XCTAssertEqual(blocked.subject, .swing(.fixture(fridge.id)))
            let clearMeasurement = try XCTUnwrap(Support.assertEvaluated(clear, color: .green, label: .pass))
            XCTAssertEqual(clearMeasurement.measuredMeters, leafRadius, accuracy: 1e-12)
            XCTAssertEqual(clearMeasurement.segments.count, doorCount)
            XCTAssertEqual(clearMeasurement.polygons.count, doorCount)
            XCTAssertEqual(clearMeasurement.obstructionIDs, [])
            XCTAssertEqual(clearMeasurement.intrusions, [])
            let collision = try XCTUnwrap(Support.assertEvaluated(blocked, color: .red, label: .fail))
            let owner = try Support.obstruction(.column, "column.fridge.contract")
            XCTAssertEqual(collision.obstructionIDs, [owner])
            XCTAssertEqual(collision.intrusions.map(\.obstructionID), [owner])
            XCTAssertEqual(collision.segments.count, doorCount)
            XCTAssertEqual(collision.polygons.count, doorCount)
            let area = try XCTUnwrap(collision.intrusions.first?.areaSquareMeters)
            XCTAssertGreaterThan(area, 0)
            XCTAssertEqual(area, 0.1016 * 0.1016, accuracy: 1e-12)
        }
    }

    // MARK: Location-specific turning controls

    private enum TurningContext: String {
        case accessibleCounter, consultation, restroom
    }

    private enum TurningCase: String, CaseIterable {
        case clear, tangent, epsilonIntrusion, incomplete
    }

    private func assertTurningMatrix(_ context: TurningContext) throws {
        let centerInches: (x: Double, z: Double)
        let fixtures: [RoomPlacedFixture]
        switch context {
        case .accessibleCounter:
            centerInches = (90, 48)
            fixtures = [try Support.fixture(.rxCounter, name: "fixture.counter.contract", x: 120, z: 90)]
        case .consultation:
            centerInches = (170, 60)
            fixtures = [try Support.fixture(.rxConsultation, name: "fixture.consult.contract", x: 60, z: 60)]
        case .restroom:
            centerInches = (48, 48)
            fixtures = []
        }
        let counterID = try Support.identifier("fixture.counter.contract")
        let turningID = try Support.identifier("turning.\(context.rawValue)")
        let center = try Support.point(centerInches.x, centerInches.z)
        let columnName = "column.turning.\(context.rawValue)"
        for entry in TurningCase.allCases {
            var columns: [RoomArchitecturalColumn] = []
            if entry == .tangent || entry == .epsilonIntrusion {
                // A 12-inch square's near face is 30 inches from the circle center
                // at tangency. Moving it 0.001 inch toward the center gives a real
                // positive-area disk cap, not a changed circle diameter.
                columns = [try Support.rectangularColumn(
                    columnName,
                    centerX: centerInches.x + 36 - (entry == .epsilonIntrusion ? 0.001 : 0),
                    centerZ: centerInches.z, widthInches: 12, depthInches: 12
                )]
            }
            let scene = try Support.room(
                lengthInches: context == .restroom ? 96 : 240,
                depthInches: context == .restroom ? 96 : 120,
                includeFloor: entry != .incomplete, columns: columns, fixtures: fixtures
            )
            let result: RoomClearanceResult
            if context == .accessibleCounter {
                result = RoomClearanceValidator.evaluateAccessibleCounterTurningSpace(fixtureID: counterID, in: scene)
                XCTAssertEqual(result.subject, .turningSpace(counterID))
            } else {
                result = RoomClearanceValidator.evaluateTurningSpace(id: turningID, center: center, in: scene)
                XCTAssertEqual(result.subject, .turningSpace(turningID))
            }
            try record("turning-\(context.rawValue)-\(entry.rawValue)", result, expectedMeters: 1.524)
            if entry == .incomplete {
                Support.assertNotEvaluated(result, .missingRoomBoundary)
                XCTAssertFalse(result.diagnostics.isEmpty)
                continue
            }
            let intrudes = entry == .epsilonIntrusion
            let measured = try XCTUnwrap(Support.assertEvaluated(
                result, color: intrudes ? .red : .green, label: intrudes ? .fail : .pass
            ))
            XCTAssertEqual(measured.measuredMeters, 1.524)
            XCTAssertEqual(measured.requiredMeters, 1.524)
            XCTAssertEqual(measured.polygons.count, 1)
            let circle = try XCTUnwrap(measured.polygons.first)
            let minX = try XCTUnwrap(circle.map(\.x).min())
            let maxX = try XCTUnwrap(circle.map(\.x).max())
            let minZ = try XCTUnwrap(circle.map(\.z).min())
            let maxZ = try XCTUnwrap(circle.map(\.z).max())
            XCTAssertEqual((minX + maxX) / 2, center.x, accuracy: 1e-12)
            XCTAssertEqual((minZ + maxZ) / 2, center.z, accuracy: 1e-12)
            XCTAssertEqual(maxX - minX, 1.524, accuracy: 1e-12)
            XCTAssertEqual(maxZ - minZ, 1.524, accuracy: 1e-12)
            if intrudes {
                let owner = try Support.obstruction(.column, columnName)
                XCTAssertEqual(measured.obstructionIDs, [owner])
                XCTAssertEqual(measured.intrusions.map(\.obstructionID), [owner])
                XCTAssertGreaterThan(try XCTUnwrap(measured.intrusions.first?.areaSquareMeters), 0)
            } else {
                XCTAssertEqual(measured.obstructionIDs, [])
                XCTAssertEqual(measured.intrusions, [])
            }
        }
    }

    private func centeredLaneScene(fixtures: [RoomPlacedFixture]) throws -> RoomArchitecturalScene {
        let corners = [Point(x: -6, z: -6), Point(x: 6, z: -6), Point(x: 6, z: 6), Point(x: -6, z: 6)]
        let floor = try RoomArchitecturalSceneFixtures.slab(
            "slab.lane.contract", footprint: RoomArchitecturalFootprint(polygonCorners: corners)
        )
        return try RoomArchitecturalSceneFixtures.makeScene(slabs: [floor], fixtures: fixtures)
    }

    /// Actual result values are printed, separate from expected analytic distances, for retained
    /// user-testing evidence. Circle polygons are summarized by bounds to keep the log small.
    private func record(_ name: String, _ result: RoomClearanceResult, expectedMeters: Double) throws {
        var snapshot: [String: Any] = [
            "case": name,
            "subject": String(describing: result.subject),
            "outcome": result.measurement == nil ? "notEvaluated" : "evaluated",
            "expectedMeters": expectedMeters,
            "diagnostics": result.diagnostics.map { ["reason": $0.reason.rawValue, "message": $0.message] },
            "disclaimer": result.disclaimer
        ]
        if let measured = result.measurement {
            snapshot["color"] = measured.color.rawValue
            snapshot["label"] = measured.label.rawValue
            snapshot["measuredMeters"] = measured.measuredMeters
            snapshot["requiredMeters"] = measured.requiredMeters.map { $0 as Any } ?? NSNull()
            snapshot["obstructionIDs"] = measured.obstructionIDs.map(\.description)
            snapshot["intrusions"] = measured.intrusions.map { ["id": $0.obstructionID.description, "areaSquareMeters": $0.areaSquareMeters] as [String: Any] }
            snapshot["segments"] = measured.segments.map { [$0.start.x, $0.start.z, $0.end.x, $0.end.z] }
            snapshot["polygonBounds"] = measured.polygons.map { polygon -> [String: Any] in
                [
                    "vertices": polygon.count,
                    "minX": polygon.map(\.x).min().map { $0 as Any } ?? NSNull(),
                    "maxX": polygon.map(\.x).max().map { $0 as Any } ?? NSNull(),
                    "minZ": polygon.map(\.z).min().map { $0 as Any } ?? NSNull(),
                    "maxZ": polygon.map(\.z).max().map { $0 as Any } ?? NSNull()
                ]
            }
        }
        let data = try JSONSerialization.data(withJSONObject: snapshot, options: [.sortedKeys])
        // One unbuffered write keeps a JSON record from being split by XCTest diagnostics.
        var line = Data("CLEARANCE_CONTRACT ".utf8)
        line.append(data)
        line.append(0x0A)
        try FileHandle.standardError.write(contentsOf: line)
    }
}
