import Foundation
import XCTest
@testable import RoomScanCore

/// Builders and assertions shared by the clearance tests.
///
/// Every length is an exact inch value converted through `RoomArchitecturalUnits`, so fixtures carry
/// the canonical meters that production stores. Room walls share one centerline rectangle with a
/// 6 inch thickness, so the clear interior starts 3 inches inside each centerline.
enum RoomClearanceTestSupport {
    static let wallThicknessInches = 6.0
    static let roomLengthInches = 240.0
    static let roomDepthInches = 120.0

    /// The approved planning disclaimer (VAL-CORE-030), kept here as the golden text.
    static let approvedDisclaimer = "Planning assistance only. Dimensioned plans, fixture schedules, and ADA/pharmacy overlays assist space planning and contractor coordination. They do not constitute final construction documents, structural engineering, MEP, life-safety, or State Board of Pharmacy approval, which require licensed sign-off where mandated."

    static func inches(_ value: Double) throws -> Double {
        try RoomArchitecturalUnits.meters(fromInches: value)
    }

    static func point(_ xInches: Double, _ zInches: Double) throws -> RoomArchitecturalPlanPoint {
        RoomArchitecturalPlanPoint(x: try inches(xInches), z: try inches(zInches))
    }

    static func identifier(_ value: String) throws -> RoomArchitecturalIdentifier {
        try RoomArchitecturalIdentifier(validating: value)
    }

    static func obstruction(_ kind: RoomClearanceObstructionKind, _ name: String) throws -> RoomClearanceObstructionID {
        RoomClearanceObstructionID(kind: kind, identifier: try identifier(name))
    }

    static func radians(_ degrees: Double) -> Double {
        degrees * .pi / 180
    }

    // MARK: Swing geometry

    /// Inverse of `inches(_:)`, for placing a scene element at a computed canonical-meter point.
    static func inchesFromMeters(_ meters: Double) -> Double {
        meters / RoomArchitecturalUnits.metersPerInch
    }

    enum SetupError: Error {
        case missingLeaf
    }

    /// The first leaf that the planner reports for a wall opening.
    static func firstLeaf(_ scene: RoomArchitecturalScene, opening: String) throws -> RoomClearanceSwingPlan.Leaf {
        let subject = RoomClearanceSwingSubject.wallOpening(try identifier(opening))
        guard let plan = RoomClearanceSwingPlanner.plan(
            for: subject,
            scene: scene,
            obstacles: RoomClearanceObstacles(scene: scene)
        ), case let .leaves(leaves) = plan.outcome, let leaf = leaves.first else {
            throw SetupError.missingLeaf
        }
        return leaf
    }

    /// The area of the circular segment beyond a chord at `depth` from the center of a disk of `radius`.
    static func circularSegmentArea(radius: Double, depth: Double) -> Double {
        radius * radius * acos(depth / radius) - depth * (radius * radius - depth * depth).squareRoot()
    }

    /// The midpoint of chord 127 of a 256-segment quarter disc. The chord lies `chordDepthMeters` from
    /// the hinge, and the true arc lies `arc - chord` farther out along `direction`. A column face at
    /// `capFaceDepthMeters` is therefore outside the inscribed polygon and inside the true arc.
    struct ChordMidpoint {
        let direction: RoomArchitecturalPlanPoint
        let chordDepthMeters: Double
        let capFaceDepthMeters: Double

        init(leaf: RoomClearanceSwingPlan.Leaf) {
            let step = (Double.pi / 2) / Double(RoomClearanceGeometry.arcSegments)
            let angle = 127.5 * step
            direction = RoomClearanceGeometry.add(
                RoomClearanceGeometry.scale(leaf.closed, cos(angle)),
                RoomClearanceGeometry.scale(leaf.open, sin(angle))
            )
            chordDepthMeters = leaf.radius * cos(step / 2)
            capFaceDepthMeters = chordDepthMeters + (leaf.radius - chordDepthMeters) / 2
        }

        func point(from hinge: RoomArchitecturalPlanPoint, at distance: Double) -> RoomArchitecturalPlanPoint {
            RoomClearanceGeometry.add(hinge, RoomClearanceGeometry.scale(direction, distance))
        }

        /// The rotation that makes a rectangle's local depth axis, which is local Z, run along `direction`.
        var rectangleRotationDegrees: Double {
            atan2(direction.x, direction.z) * 180 / .pi
        }
    }

    // MARK: Scenes

    /// A rectangular room with walls `wall.north`, `wall.east`, `wall.south`, and `wall.west` on the
    /// centerline rectangle `(0, 0)` to `(lengthInches, depthInches)`. Its floor slab uses that rectangle.
    ///
    /// `partitionZInches` adds `wall.partition` across the room at that depth. The scene validator
    /// rejects a T junction, so the west and east walls are split at the partition's end nodes.
    static func room(
        lengthInches: Double = roomLengthInches,
        depthInches: Double = roomDepthInches,
        includeWalls: Bool = true,
        includeFloor: Bool = true,
        partitionZInches: Double? = nil,
        floorHoles: [RoomArchitecturalFootprintHole] = [],
        openings: [RoomWallOpening] = [],
        columns: [RoomArchitecturalColumn] = [],
        fixtures: [RoomPlacedFixture] = [],
        extraNodes: [RoomArchitecturalFloorNode] = [],
        extraWalls: [RoomArchitecturalWall] = []
    ) throws -> RoomArchitecturalScene {
        var nodes = try [
            RoomArchitecturalSceneFixtures.node("node.nw", 0, 0),
            RoomArchitecturalSceneFixtures.node("node.ne", lengthInches, 0),
            RoomArchitecturalSceneFixtures.node("node.se", lengthInches, depthInches),
            RoomArchitecturalSceneFixtures.node("node.sw", 0, depthInches)
        ] + extraNodes
        var walls: [RoomArchitecturalWall] = []
        if includeWalls {
            if let partitionZ = partitionZInches {
                nodes += try [
                    RoomArchitecturalSceneFixtures.node("node.p.w", 0, partitionZ),
                    RoomArchitecturalSceneFixtures.node("node.p.e", lengthInches, partitionZ)
                ]
                walls = try [
                    RoomArchitecturalSceneFixtures.wall("wall.north", from: "node.nw", to: "node.ne"),
                    RoomArchitecturalSceneFixtures.wall("wall.east.north", from: "node.ne", to: "node.p.e"),
                    RoomArchitecturalSceneFixtures.wall("wall.east.south", from: "node.p.e", to: "node.se"),
                    RoomArchitecturalSceneFixtures.wall("wall.south", from: "node.se", to: "node.sw"),
                    RoomArchitecturalSceneFixtures.wall("wall.west.south", from: "node.sw", to: "node.p.w"),
                    RoomArchitecturalSceneFixtures.wall("wall.west.north", from: "node.p.w", to: "node.nw"),
                    RoomArchitecturalSceneFixtures.wall("wall.partition", from: "node.p.w", to: "node.p.e")
                ]
            } else {
                walls = try [
                    RoomArchitecturalSceneFixtures.wall("wall.north", from: "node.nw", to: "node.ne"),
                    RoomArchitecturalSceneFixtures.wall("wall.east", from: "node.ne", to: "node.se"),
                    RoomArchitecturalSceneFixtures.wall("wall.south", from: "node.se", to: "node.sw"),
                    RoomArchitecturalSceneFixtures.wall("wall.west", from: "node.sw", to: "node.nw")
                ]
            }
        }
        walls += extraWalls
        var slabs: [RoomArchitecturalSlab] = []
        if includeFloor {
            let corners = try RoomArchitecturalSceneFixtures.rectangle(widthInches: lengthInches, depthInches: depthInches)
            let footprint = RoomArchitecturalFootprint(polygonCorners: corners, holes: floorHoles)
            slabs = [try RoomArchitecturalSceneFixtures.slab("slab.floor", footprint: footprint)]
        }
        return try RoomArchitecturalSceneFixtures.makeScene(
            floorNodes: nodes,
            walls: walls,
            wallOpenings: openings,
            slabs: slabs,
            columns: columns,
            fixtures: fixtures
        )
    }

    // MARK: Openings

    static func door(
        _ name: String,
        host: String,
        offsetInches: Double,
        widthInches: Double = 36,
        side: RoomDoorSwingSide = .leftHand,
        direction: RoomDoorSwingDirection = .intoRoom,
        arcDegrees: Double = 90
    ) throws -> RoomWallOpening {
        try RoomArchitecturalSceneFixtures.opening(
            name,
            host: host,
            offsetInches: offsetInches,
            widthInches: widthInches,
            kind: .singleSwingDoor(RoomDoorSpecification(
                frame: .hollowMetal,
                swing: RoomDoorSwing(side: side, direction: direction, arcDegrees: arcDegrees)
            ))
        )
    }

    static func doubleDoor(
        _ name: String,
        host: String,
        offsetInches: Double,
        widthInches: Double = 48,
        direction: RoomDoorSwingDirection = .intoRoom
    ) throws -> RoomWallOpening {
        try RoomArchitecturalSceneFixtures.opening(
            name,
            host: host,
            offsetInches: offsetInches,
            widthInches: widthInches,
            kind: .doubleSwingDoor(RoomDoorSpecification(
                frame: .hollowMetal,
                swing: RoomDoorSwing(side: .doubleLeaf, direction: direction, arcDegrees: 90)
            ))
        )
    }

    static func storefront(_ name: String, host: String, offsetInches: Double, widthInches: Double = 36) throws -> RoomWallOpening {
        try RoomArchitecturalSceneFixtures.opening(
            name,
            host: host,
            offsetInches: offsetInches,
            widthInches: widthInches,
            kind: .storefront(RoomStorefrontSpecification(
                frame: .aluminumStorefront,
                glazing: .clear,
                mullionSpacingMeters: try inches(36),
                transomHeightMeters: try inches(72)
            ))
        )
    }

    // MARK: Columns

    static func rectangularColumn(
        _ name: String,
        centerX: Double,
        centerZ: Double,
        widthInches: Double,
        depthInches: Double,
        rotationDegrees: Double = 0
    ) throws -> RoomArchitecturalColumn {
        RoomArchitecturalColumn(
            id: try identifier(name),
            section: .rectangular(RoomArchitecturalRectangularSection(
                widthMeters: try inches(widthInches),
                depthMeters: try inches(depthInches),
                rotationRadians: radians(rotationDegrees)
            )),
            center: try point(centerX, centerZ),
            baseElevationMeters: 0,
            heightMeters: try inches(96),
            materialID: try identifier(RoomArchitecturalSceneFixtures.metalMaterial)
        )
    }

    static func roundColumn(_ name: String, centerX: Double, centerZ: Double, diameterInches: Double) throws -> RoomArchitecturalColumn {
        RoomArchitecturalColumn(
            id: try identifier(name),
            section: .round(RoomArchitecturalRoundSection(diameterMeters: try inches(diameterInches))),
            center: try point(centerX, centerZ),
            baseElevationMeters: 0,
            heightMeters: try inches(96),
            materialID: try identifier(RoomArchitecturalSceneFixtures.metalMaterial)
        )
    }

    // MARK: Fixtures

    /// A placed catalog fixture with its catalog material slots and an optional declared swing.
    static func fixture(
        _ id: RoomPharmacyFixtureID,
        name: String,
        x: Double,
        z: Double,
        rotationDegrees: Double = 0,
        variant: RoomPharmacyFixtureVariant? = nil,
        swing: RoomDoorSwing? = nil
    ) throws -> RoomPlacedFixture {
        try RoomPlacedFixture(
            id: identifier(name),
            fixtureID: id,
            placement: RoomPlacedFixturePlacement(
                center: point(x, z),
                elevationMeters: 0,
                rotationRadians: radians(rotationDegrees)
            ),
            variant: variant ?? RoomPharmacyFixtureCatalog.defaultVariant(for: id),
            materialAssignments: RoomPharmacyFixtureTestSupport.assignments(for: id),
            swing: swing
        )
    }

    /// A placed catalog fixture whose center and rotation are already canonical: meters and radians.
    static func fixture(
        _ id: RoomPharmacyFixtureID,
        name: String,
        centerMeters: RoomArchitecturalPlanPoint,
        rotationRadians: Double,
        variant: RoomPharmacyFixtureVariant
    ) throws -> RoomPlacedFixture {
        try RoomPlacedFixture(
            id: identifier(name),
            fixtureID: id,
            placement: RoomPlacedFixturePlacement(
                center: centerMeters,
                elevationMeters: 0,
                rotationRadians: rotationRadians
            ),
            variant: variant,
            materialAssignments: RoomPharmacyFixtureTestSupport.assignments(for: id)
        )
    }

    /// The catalog Rx counter with its shape and return leg replaced. Other dimensions keep the catalog default.
    static func rxCounterVariant(
        shape: RoomPharmacyRxCounterShape = .straight,
        returnInches: Double? = nil
    ) throws -> RoomPharmacyFixtureVariant {
        let base = RoomPharmacyRxCounterVariant.catalogDefault
        return .rxCounter(RoomPharmacyRxCounterVariant(
            shape: shape,
            runLengthMeters: base.runLengthMeters,
            returnLengthMeters: try returnInches.map { try inches($0) },
            depthMeters: base.depthMeters,
            transactionLevelMeters: base.transactionLevelMeters,
            accessibleSection: base.accessibleSection,
            privacyDividerHeightMeters: base.privacyDividerHeightMeters,
            storageDepthMeters: base.storageDepthMeters
        ))
    }

    // MARK: Assertions

    /// Asserts an evaluated result with the expected color and label, then returns its measurement.
    static func assertEvaluated(
        _ result: RoomClearanceResult,
        color: RoomClearanceColor,
        label: RoomClearanceLabel,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> RoomClearanceMeasurement? {
        guard let measurement = result.measurement else {
            XCTFail("Expected an evaluated result, got \(result.outcome)", file: file, line: line)
            return nil
        }
        XCTAssertEqual(measurement.color, color, file: file, line: line)
        XCTAssertEqual(measurement.label, label, file: file, line: line)
        XCTAssertEqual(result.color, color, file: file, line: line)
        XCTAssertEqual(result.disclaimer, approvedDisclaimer, file: file, line: line)
        return measurement
    }

    /// Asserts a not-evaluated result with a reason, and that it carries no color or measurement.
    static func assertNotEvaluated(
        _ result: RoomClearanceResult,
        _ reason: RoomClearanceDiagnosticReason,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertNil(result.measurement, "Not-evaluated results carry no measurement", file: file, line: line)
        XCTAssertNil(result.color, "Not-evaluated results are never colored", file: file, line: line)
        XCTAssertTrue(
            result.diagnostics.contains { $0.reason == reason },
            "Expected \(reason.rawValue), got \(result.diagnostics.map(\.reason.rawValue))",
            file: file,
            line: line
        )
        XCTAssertFalse(result.diagnostics.contains { $0.message.isEmpty }, file: file, line: line)
        XCTAssertEqual(result.disclaimer, approvedDisclaimer, file: file, line: line)
    }

    /// Asserts that `actual` equals an inch value converted to meters, within float rounding.
    static func assertMeters(
        _ actual: Double,
        inches expected: Double,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        XCTAssertEqual(actual, try inches(expected), accuracy: 1e-9, file: file, line: line)
    }
}
