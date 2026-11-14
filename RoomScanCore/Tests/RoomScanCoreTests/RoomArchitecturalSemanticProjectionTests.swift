import Foundation
import XCTest
@testable import RoomScanCore

/// Golden and invariant checks for the read-only semantic compatibility projection.
/// Expected values come from the inch-defined fixture geometry, not from the projection code.
final class RoomArchitecturalSemanticProjectionTests: XCTestCase {
    private let tolerance = 1e-12
    private let projectID = "project-001"
    private let revisionID = "revision-002"

    // MARK: VAL-CORE-016 structural mapping and omissions

    func testPharmacyBayMapsEachSupportedFamilyToItsStructuralKindAndOmitsTheRest() throws {
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        let snapshot = project(scene)

        let expectedKinds: [String: String] = [
            "wall.east": "wall",
            "wall.north.east": "wall",
            "wall.north.west": "wall",
            "wall.partition": "wall",
            "wall.south.east": "wall",
            "wall.south.west": "wall",
            "wall.west": "wall",
            "opening.door.bay-a": "door",
            "opening.drive-thru": "window",
            "opening.portal": "opening",
            "opening.rx.pickup": "opening",
            "opening.storefront.east": "window",
            "slab.floor": "floor",
            "ceiling.act.bay-a": "ceiling",
            "ceiling.drywall.bay-b": "ceiling",
            "column.rect.center": "column",
            "column.round.corner": "column",
        ]
        XCTAssertEqual(
            Dictionary(uniqueKeysWithValues: snapshot.structuralElements.map { ($0.id, $0.kind) }),
            expectedKinds
        )
        XCTAssertEqual(snapshot.structuralElements.map(\.id), expectedKinds.keys.sorted(), "Elements must be sorted by identifier.")
        XCTAssertTrue(snapshot.objectElements.isEmpty, "Architectural projection never fabricates objects.")
        XCTAssertEqual(snapshot.units, "meters")
        XCTAssertEqual(snapshot.accuracyDisclaimer, scene.planning.disclaimer)
        XCTAssertEqual(snapshot.projectID, projectID)
        XCTAssertEqual(snapshot.revisionID, revisionID)

        // Soffits, chases, and the void hole have no structural kind here, so they must not appear
        // under any relabeled identifier, label, or polygon.
        let encoded = try String(decoding: JSONEncoder().encode(snapshot), as: UTF8.self)
        for omitted in ["soffit.bulkhead.partition", "chase.wet-wall.sw", "hole.shaft"] {
            XCTAssertFalse(encoded.contains(omitted), "\(omitted) must be omitted from the compatibility view.")
        }
        XCTAssertEqual(snapshot.structuralElements.count, expectedKinds.count)
    }

    func testEveryProjectedElementCarriesManualArchitecturalProvenanceWithoutCaptureClaims() throws {
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        let snapshot = project(scene)
        let hostWalls: [String: String] = [
            "opening.door.bay-a": "wall.south.west",
            "opening.drive-thru": "wall.north.east",
            "opening.portal": "wall.north.west",
            "opening.rx.pickup": "wall.partition",
            "opening.storefront.east": "wall.east",
        ]

        for element in snapshot.structuralElements {
            XCTAssertEqual(element.origin, .manual, element.id)
            XCTAssertEqual(element.mobility, .structural, element.id)
            let provenance = try XCTUnwrap(element.provenance, element.id)
            XCTAssertEqual(provenance.framework, "RoomArchitecturalScene", element.id)
            XCTAssertEqual(provenance.sourceIdentifier, element.id, element.id)
            XCTAssertEqual(provenance.classificationConfidence, .unknown, element.id)
            XCTAssertEqual(provenance.flattenedAttributeIdentifiers, [], element.id)
            XCTAssertNil(provenance.captureAttemptID, "A capture-free scene must not fabricate capture provenance.")
            XCTAssertNil(provenance.coordinateSpaceEpochID, "A capture-free scene must not fabricate coordinate provenance.")
            XCTAssertNotEqual(provenance.framework, "RoomPlan", element.id)
            XCTAssertEqual(
                provenance.parentSourceIdentifier,
                hostWalls[element.id] ?? scene.sceneID.rawValue,
                "Openings name their host wall. Other elements name the scene."
            )
        }
    }

    // MARK: VAL-CORE-016 center-based right-handed transforms

    func testWallsSpanStartToEndWithMidpointElevationAndRightHandedBasis() throws {
        let snapshot = try pharmacySnapshot()

        // Horizontal run (0,0) to (96,0) inches, 96 inches tall, 6 inches thick.
        let northWest = try element("wall.north.west", in: snapshot)
        XCTAssertEqual(northWest.dimensionsMeters.width, try m(96), accuracy: tolerance)
        XCTAssertEqual(northWest.dimensionsMeters.height, try m(96), accuracy: tolerance)
        XCTAssertEqual(northWest.dimensionsMeters.depth, try m(6), accuracy: tolerance)
        try assertFrame(northWest, origin: (try m(48), try m(48), 0), xAxis: (1, 0))

        // Partition (96,0) to (96,120) inches, 4.75 inches thick. Its local X follows +Z.
        let partition = try element("wall.partition", in: snapshot)
        XCTAssertEqual(partition.dimensionsMeters.width, try m(120), accuracy: tolerance)
        XCTAssertEqual(partition.dimensionsMeters.depth, try m(4.75), accuracy: tolerance)
        try assertFrame(partition, origin: (try m(96), try m(48), try m(60)), xAxis: (0, 1))
    }

    func testOpeningsSitOnTheirHostCenterlineAtSillHeadMidpoint() throws {
        let snapshot = try pharmacySnapshot()

        // Host runs (96,120) to (0,120). Center is 12 + 18 = 30 inches along it.
        let door = try element("opening.door.bay-a", in: snapshot)
        XCTAssertEqual(door.kind, "door")
        XCTAssertEqual(door.dimensionsMeters.width, try m(36), accuracy: tolerance)
        XCTAssertEqual(door.dimensionsMeters.height, try m(84), accuracy: tolerance)
        XCTAssertEqual(door.dimensionsMeters.depth, try m(6), accuracy: tolerance)
        try assertFrame(door, origin: (try m(66), try m(42), try m(120)), xAxis: (-1, 0))

        // Pass-through in the partition: sill 42, head 84 inches, midpoint 63 inches.
        let pickup = try element("opening.rx.pickup", in: snapshot)
        XCTAssertEqual(pickup.kind, "opening")
        XCTAssertEqual(pickup.dimensionsMeters.height, try m(42), accuracy: tolerance)
        XCTAssertEqual(pickup.dimensionsMeters.depth, try m(4.75), accuracy: tolerance)
        try assertFrame(pickup, origin: (try m(96), try m(63), try m(66)), xAxis: (0, 1))

        let storefront = try element("opening.storefront.east", in: snapshot)
        XCTAssertEqual(storefront.kind, "window")
        try assertFrame(storefront, origin: (try m(144), try m(48), try m(60)), xAxis: (0, 1))

        let driveThru = try element("opening.drive-thru", in: snapshot)
        XCTAssertEqual(driveThru.kind, "window")
        XCTAssertEqual(driveThru.dimensionsMeters.height, try m(48), accuracy: tolerance)
        try assertFrame(driveThru, origin: (try m(120), try m(60), 0), xAxis: (1, 0))

        let portal = try element("opening.portal", in: snapshot)
        XCTAssertEqual(portal.kind, "opening")
        try assertFrame(portal, origin: (try m(18), try m(42), 0), xAxis: (1, 0))
    }

    func testHostBaseElevationRaisesWallAndOpeningTogether() throws {
        let nodes = [
            try RoomArchitecturalSceneFixtures.node("node.a", 0, 0),
            try RoomArchitecturalSceneFixtures.node("node.b", 96, 0),
        ]
        let wall = RoomArchitecturalWall(
            id: try RoomArchitecturalSceneFixtures.identifier("wall.raised"),
            startNodeID: try RoomArchitecturalSceneFixtures.identifier("node.a"),
            endNodeID: try RoomArchitecturalSceneFixtures.identifier("node.b"),
            baseElevationMeters: try m(12),
            heightMeters: try m(96),
            thicknessMeters: try m(6),
            startJoin: .miter,
            endJoin: .miter,
            leftFaceMaterialID: try RoomArchitecturalSceneFixtures.identifier(RoomArchitecturalSceneFixtures.finishMaterial),
            rightFaceMaterialID: try RoomArchitecturalSceneFixtures.identifier(RoomArchitecturalSceneFixtures.finishMaterial),
            coveBase: nil
        )
        let window = try RoomArchitecturalSceneFixtures.opening(
            "opening.raised",
            host: "wall.raised",
            offsetInches: 12,
            widthInches: 36,
            sillInches: 36,
            headInches: 84,
            kind: .rxPassThrough(RoomRxPassThroughSpecification(role: .pickUp, glazing: .security))
        )
        let scene = try RoomArchitecturalSceneFixtures.makeScene(
            floorNodes: nodes,
            walls: [wall],
            wallOpenings: [window]
        )
        let snapshot = project(scene)

        // Wall center: base 12 in plus half of 96 in. Opening center: base 12 in plus 60 in.
        try assertFrame(try element("wall.raised", in: snapshot), origin: (try m(48), try m(60), 0), xAxis: (1, 0))
        try assertFrame(try element("opening.raised", in: snapshot), origin: (try m(30), try m(72), 0), xAxis: (1, 0))
    }

    // MARK: VAL-CORE-016 slab and ceiling contours

    func testSlabTopSurfaceAndCeilingContoursMapBackToTheirFootprints() throws {
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        let snapshot = project(scene)

        // Slab footprint 144 by 120 inches with its top at elevation 0 and 6 inches thick.
        let floor = try element("slab.floor", in: snapshot)
        XCTAssertEqual(floor.dimensionsMeters.width, try m(144), accuracy: tolerance)
        XCTAssertEqual(floor.dimensionsMeters.height, try m(6), accuracy: tolerance)
        XCTAssertEqual(floor.dimensionsMeters.depth, try m(120), accuracy: tolerance)
        try assertFrame(floor, origin: (try m(72), try m(-3), try m(60)), xAxis: (1, 0))
        let floorContour = try XCTUnwrap(floor.polygonCorners)
        XCTAssertEqual(floorContour.count, 4, "The hole is not part of the compatibility contour.")
        try assertContourMapsTo(
            floor,
            footprint: [(0, 0), (144, 0), (144, 120), (0, 120)],
            elevation: 0
        )

        // Ceiling at 108 inches over the ACT bay, and the drywall bay beside it.
        let act = try element("ceiling.act.bay-a", in: snapshot)
        XCTAssertEqual(act.dimensionsMeters.width, try m(96), accuracy: tolerance)
        XCTAssertEqual(act.dimensionsMeters.height, 0, "A ceiling is a zero-height plane.")
        XCTAssertEqual(act.dimensionsMeters.depth, try m(120), accuracy: tolerance)
        try assertFrame(act, origin: (try m(48), try m(108), try m(60)), xAxis: (1, 0))
        try assertContourMapsTo(act, footprint: [(0, 0), (96, 0), (96, 120), (0, 120)], elevation: 108)

        let drywall = try element("ceiling.drywall.bay-b", in: snapshot)
        try assertContourMapsTo(
            drywall,
            footprint: [(96, 0), (144, 0), (144, 120), (96, 120)],
            elevation: 108
        )
    }

    // MARK: VAL-CORE-016 columns

    func testColumnsKeepDeclaredRotationAndUseDiameterForRoundSections() throws {
        let snapshot = try pharmacySnapshot()

        // Rectangular 8 by 8 inch column rotated 0.5 rad about +Y, centered at (48, 60) inches.
        let rectangular = try element("column.rect.center", in: snapshot)
        XCTAssertEqual(rectangular.dimensionsMeters.width, try m(8), accuracy: tolerance)
        XCTAssertEqual(rectangular.dimensionsMeters.height, try m(108), accuracy: tolerance)
        XCTAssertEqual(rectangular.dimensionsMeters.depth, try m(8), accuracy: tolerance)
        try assertFrame(
            rectangular,
            origin: (try m(48), try m(54), try m(60)),
            xAxis: (cos(0.5), -sin(0.5))
        )

        // Round 10 inch column uses its diameter for both plan dimensions and has no turn.
        let round = try element("column.round.corner", in: snapshot)
        XCTAssertEqual(round.dimensionsMeters.width, try m(10), accuracy: tolerance)
        XCTAssertEqual(round.dimensionsMeters.depth, try m(10), accuracy: tolerance)
        try assertFrame(round, origin: (try m(132), try m(54), try m(108)), xAxis: (1, 0))
    }

    // MARK: VAL-CORE-016 determinism and derivation

    func testProjectionIsDeterministicAndIdenticalAfterCanonicalRoundTrip() throws {
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        let first = project(scene)
        XCTAssertEqual(project(scene), first)

        let roundTripped = try RoomArchitecturalSceneCodec.decode(
            try RoomArchitecturalSceneCodec.encode(scene)
        )
        XCTAssertEqual(project(roundTripped), first, "Bytes that decode to the same scene must project identically.")
        XCTAssertEqual(try JSONEncoder().encode(project(roundTripped)), try JSONEncoder().encode(first))
    }

    func testEmptySceneProjectsNoElementsAndFabricatesNothing() throws {
        let snapshot = project(try RoomArchitecturalSceneFixtures.makeScene())
        XCTAssertTrue(snapshot.structuralElements.isEmpty)
        XCTAssertTrue(snapshot.objectElements.isEmpty)
        XCTAssertFalse(snapshot.accuracyDisclaimer.isEmpty, "Every semantic snapshot must keep a disclaimer.")
    }

    // MARK: VAL-CORE-016 capture provenance binding

    func testCaptureProvenanceIsCopiedOnlyWhenTheRevisionBindsBothIdentifiers() throws {
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        let bound = RoomRevisionEvidencePlan(
            source: .roomPlan,
            artifacts: [],
            captureAttemptID: "attempt-001",
            coordinateSpaceEpochID: "epoch-001"
        )
        let boundSnapshot = RoomArchitecturalSemanticProjection.structuralSnapshot(
            scene: scene,
            projectID: projectID,
            revisionID: revisionID,
            captureEvidence: bound
        )
        for element in boundSnapshot.structuralElements {
            XCTAssertEqual(element.provenance?.captureAttemptID, "attempt-001", element.id)
            XCTAssertEqual(element.provenance?.coordinateSpaceEpochID, "epoch-001", element.id)
        }

        let halfBound = RoomRevisionEvidencePlan(
            source: .roomPlan,
            artifacts: [],
            captureAttemptID: "attempt-001",
            coordinateSpaceEpochID: nil
        )
        let fixture = RoomRevisionEvidencePlan(source: .deterministicFixture, artifacts: [])
        for evidence in [halfBound, fixture] {
            let snapshot = RoomArchitecturalSemanticProjection.structuralSnapshot(
                scene: scene,
                projectID: projectID,
                revisionID: revisionID,
                captureEvidence: evidence
            )
            for element in snapshot.structuralElements {
                XCTAssertNil(element.provenance?.captureAttemptID, element.id)
                XCTAssertNil(element.provenance?.coordinateSpaceEpochID, element.id)
            }
        }
    }

    // MARK: VAL-CORE-016 revision-level compatibility accessor

    func testSceneFreeRevisionReturnsItsStoredSemanticSnapshotExactly() throws {
        let stored = RoomSemanticSnapshot(
            projectID: projectID,
            revisionID: revisionID,
            units: "meters",
            accuracyDisclaimer: "Legacy estimate.",
            structuralElements: [
                RoomSemanticElement(
                    id: "legacy-wall",
                    kind: "wall",
                    label: "Legacy wall",
                    dimensionsMeters: RoomDimensions(width: 3, height: 2.4, depth: 0.2),
                    transform: identityTransform(),
                    mobility: .structural,
                    origin: .legacyUnknown
                ),
            ],
            objectElements: [
                RoomSemanticElement(
                    id: "legacy-desk",
                    kind: "desk",
                    label: "Desk",
                    dimensionsMeters: RoomDimensions(width: 1, height: 1, depth: 1),
                    transform: identityTransform(),
                    mobility: .fixed
                ),
            ]
        )
        let revision = makeRevision(semanticSnapshot: stored, scene: nil, captureEvidence: nil)
        XCTAssertEqual(revision.compatibilitySemanticSnapshot, stored)
    }

    func testSceneBearingRevisionRegeneratesTheProjectionAndNeverChangesItsRawPayload() throws {
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        let raw = RoomSemanticSnapshot(
            projectID: projectID,
            revisionID: revisionID,
            units: "meters",
            accuracyDisclaimer: "Raw capture estimate.",
            structuralElements: [
                RoomSemanticElement(
                    id: "raw-capture-wall",
                    kind: "wall",
                    label: "Raw capture wall",
                    dimensionsMeters: RoomDimensions(width: 5, height: 2.5, depth: 0.1),
                    mobility: .structural,
                    origin: .roomPlan
                ),
            ],
            objectElements: []
        )
        let revision = makeRevision(semanticSnapshot: raw, scene: scene, captureEvidence: nil)
        let before = revision

        let compatibility = revision.compatibilitySemanticSnapshot
        XCTAssertEqual(compatibility, project(scene), "The view is regenerated from the scene.")
        XCTAssertNotEqual(compatibility, raw, "A scene-bearing revision must not expose the stale raw elements.")
        XCTAssertEqual(revision.compatibilitySemanticSnapshot, compatibility, "Repeated access is deterministic.")
        XCTAssertEqual(revision, before, "Reading the view must not mutate the revision.")
        XCTAssertEqual(revision.payload.semanticSnapshot, raw)
    }

    func testSceneBearingRevisionCopiesOnlyItsBoundCaptureIdentifiers() throws {
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        let evidence = RoomRevisionEvidencePlan(
            source: .roomPlan,
            artifacts: [],
            captureAttemptID: "attempt-001",
            coordinateSpaceEpochID: "epoch-001"
        )
        let revision = makeRevision(
            semanticSnapshot: project(scene),
            scene: scene,
            captureEvidence: evidence
        )
        for element in revision.compatibilitySemanticSnapshot.structuralElements {
            XCTAssertEqual(element.provenance?.captureAttemptID, "attempt-001", element.id)
            XCTAssertEqual(element.provenance?.coordinateSpaceEpochID, "epoch-001", element.id)
        }
    }

    // MARK: Helpers

    private func project(_ scene: RoomArchitecturalScene) -> RoomSemanticSnapshot {
        RoomArchitecturalSemanticProjection.structuralSnapshot(
            scene: scene,
            projectID: projectID,
            revisionID: revisionID,
            captureEvidence: nil
        )
    }

    private func pharmacySnapshot() throws -> RoomSemanticSnapshot {
        project(try RoomArchitecturalSceneFixtures.pharmacyBay())
    }

    private func makeRevision(
        semanticSnapshot: RoomSemanticSnapshot,
        scene: RoomArchitecturalScene?,
        captureEvidence: RoomRevisionEvidencePlan?
    ) -> RoomRevisionPackage {
        RoomRevisionPackage(
            manifest: RoomRevisionManifest(
                revisionID: revisionID,
                projectID: projectID,
                parentRevisionID: "revision-001",
                reason: .edit,
                createdAt: Date(timeIntervalSince1970: 1_704_067_200),
                immutable: true,
                restoredFromRevisionID: nil,
                captureEvidence: captureEvidence,
                evidenceCompatibility: .strict
            ),
            payload: RoomRevisionPayload(
                semanticSnapshot: semanticSnapshot,
                annotations: [],
                measurements: [],
                photos: []
            ),
            architecturalScene: scene
        )
    }

    private func element(_ id: String, in snapshot: RoomSemanticSnapshot) throws -> RoomSemanticElement {
        try XCTUnwrap(snapshot.structuralElements.first { $0.id == id }, "Missing \(id).")
    }

    private func m(_ inches: Double) throws -> Double {
        try RoomArchitecturalUnits.meters(fromInches: inches)
    }

    /// Checks the column-major transform against an independently written frame. Local X is the
    /// plan direction, local Y is up, and local Z is `Y x X` in a right-handed Y-up system.
    private func assertFrame(
        _ element: RoomSemanticElement,
        origin: (Double, Double, Double),
        xAxis: (Double, Double),
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let values: [Double] = try XCTUnwrap(
            element.transform?.columnMajorValues,
            element.id,
            file: file,
            line: line
        )
        XCTAssertEqual(values.count, 16, element.id, file: file, line: line)
        let expected: [Double] = [
            xAxis.0, 0, xAxis.1, 0,
            0, 1, 0, 0,
            -xAxis.1, 0, xAxis.0, 0,
            origin.0, origin.1, origin.2, 1,
        ]
        for (actual, want) in zip(values, expected) {
            XCTAssertEqual(actual, want, accuracy: tolerance, element.id, file: file, line: line)
        }

        let x = Array(values[0..<3])
        let y = Array(values[4..<7])
        let z = Array(values[8..<11])
        let crossXY = [
            x[1] * y[2] - x[2] * y[1],
            x[2] * y[0] - x[0] * y[2],
            x[0] * y[1] - x[1] * y[0],
        ]
        for axis in 0..<3 {
            XCTAssertEqual(crossXY[axis], z[axis], accuracy: tolerance, "\(element.id) must be right-handed.", file: file, line: line)
        }
    }

    /// Each contour point, transformed by the element frame, must land on the footprint corner
    /// at the top-surface elevation.
    private func assertContourMapsTo(
        _ element: RoomSemanticElement,
        footprint: [(Double, Double)],
        elevation: Double,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let contour = try XCTUnwrap(element.polygonCorners, element.id, file: file, line: line)
        let values: [Double] = try XCTUnwrap(
            element.transform?.columnMajorValues,
            element.id,
            file: file,
            line: line
        )
        XCTAssertEqual(contour.count, footprint.count, element.id, file: file, line: line)
        for (local, corner) in zip(contour, footprint) {
            // Column-major transform applied to a point: T * (x, y, z, 1).
            let worldX: Double = values[0] * local.x + values[4] * local.y + values[8] * local.z + values[12]
            let worldY: Double = values[1] * local.x + values[5] * local.y + values[9] * local.z + values[13]
            let worldZ: Double = values[2] * local.x + values[6] * local.y + values[10] * local.z + values[14]
            XCTAssertEqual(worldX, try m(corner.0), accuracy: tolerance, element.id, file: file, line: line)
            XCTAssertEqual(worldY, try m(elevation), accuracy: tolerance, element.id, file: file, line: line)
            XCTAssertEqual(worldZ, try m(corner.1), accuracy: tolerance, element.id, file: file, line: line)
        }
    }

    private func identityTransform() -> RoomTransform4x4 {
        RoomTransform4x4(columnMajorValues: [
            1, 0, 0, 0,
            0, 1, 0, 0,
            0, 0, 1, 0,
            0, 0, 0, 1,
        ])
    }
}
