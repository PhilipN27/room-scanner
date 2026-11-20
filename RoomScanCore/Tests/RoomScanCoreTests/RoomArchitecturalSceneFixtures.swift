import Foundation
import XCTest
@testable import RoomScanCore

/// Synthetic architectural scenes and helpers shared by the scene schema tests.
///
/// Every length is an exact inch value converted through `RoomArchitecturalUnits`, so fixtures
/// carry the same canonical bits that production persists.
enum RoomArchitecturalSceneFixtures {
    static let finishMaterial = "mat.test.finish"
    static let coveMaterial = "mat.test.cove"
    static let metalMaterial = "mat.test.metal"

    static func identifier(_ value: String) throws -> RoomArchitecturalIdentifier {
        try RoomArchitecturalIdentifier(validating: value)
    }

    static func inches(_ value: Double) throws -> Double {
        try RoomArchitecturalUnits.meters(fromInches: value)
    }

    static func point(_ xInches: Double, _ zInches: Double) throws -> RoomArchitecturalPlanPoint {
        RoomArchitecturalPlanPoint(x: try inches(xInches), z: try inches(zInches))
    }

    static func points(_ values: [(Double, Double)]) throws -> [RoomArchitecturalPlanPoint] {
        try values.map { try point($0.0, $0.1) }
    }

    static func rectangle(
        originX: Double = 0,
        originZ: Double = 0,
        widthInches: Double,
        depthInches: Double
    ) throws -> [RoomArchitecturalPlanPoint] {
        try points([
            (originX, originZ),
            (originX + widthInches, originZ),
            (originX + widthInches, originZ + depthInches),
            (originX, originZ + depthInches)
        ])
    }

    static func node(_ name: String, _ xInches: Double, _ zInches: Double) throws -> RoomArchitecturalFloorNode {
        RoomArchitecturalFloorNode(id: try identifier(name), position: try point(xInches, zInches))
    }

    /// A diffuse opaque material with neutral PBR channels and a local albedo reference.
    static func material(_ name: String, resource: String) throws -> RoomPBRMaterial {
        RoomPBRMaterial.opaque(
            id: try identifier(name),
            displayName: name,
            albedoResourceID: try identifier(resource),
            uvScale: RoomArchitecturalUVScale(widthMeters: 0.6096, heightMeters: 0.6096)
        )
    }

    static func standardMaterials() throws -> [RoomPBRMaterial] {
        [
            try material(finishMaterial, resource: "cc0.test.finish"),
            try material(coveMaterial, resource: "cc0.test.cove"),
            try material(metalMaterial, resource: "cc0.test.metal")
        ]
    }

    static func coveBase(_ material: String = coveMaterial, heightInches: Double = 4) throws -> RoomArchitecturalCoveBase {
        RoomArchitecturalCoveBase(
            kind: .vinyl,
            heightMeters: try inches(heightInches),
            materialID: try identifier(material)
        )
    }

    static func wall(
        _ name: String,
        from start: String,
        to end: String,
        heightInches: Double = 96,
        thicknessInches: Double = 6,
        left: String = finishMaterial,
        right: String = finishMaterial,
        coveBase: RoomArchitecturalCoveBase? = nil
    ) throws -> RoomArchitecturalWall {
        RoomArchitecturalWall(
            id: try identifier(name),
            startNodeID: try identifier(start),
            endNodeID: try identifier(end),
            baseElevationMeters: 0,
            heightMeters: try inches(heightInches),
            thicknessMeters: try inches(thicknessInches),
            startJoin: .miter,
            endJoin: .miter,
            leftFaceMaterialID: try identifier(left),
            rightFaceMaterialID: try identifier(right),
            coveBase: coveBase
        )
    }

    static func opening(
        _ name: String,
        host: String,
        offsetInches: Double,
        widthInches: Double,
        sillInches: Double = 0,
        headInches: Double = 84,
        ledgeInches: Double = 0,
        kind: RoomWallOpeningKind
    ) throws -> RoomWallOpening {
        RoomWallOpening(
            id: try identifier(name),
            hostWallID: try identifier(host),
            startOffsetMeters: try inches(offsetInches),
            widthMeters: try inches(widthInches),
            sillHeightMeters: try inches(sillInches),
            headHeightMeters: try inches(headInches),
            ledgeDepthMeters: try inches(ledgeInches),
            kind: kind
        )
    }

    static func slab(
        _ name: String,
        footprint: RoomArchitecturalFootprint,
        elevationMeters: Double = 0,
        thicknessInches: Double = 6,
        material: String = finishMaterial
    ) throws -> RoomArchitecturalSlab {
        RoomArchitecturalSlab(
            id: try identifier(name),
            footprint: footprint,
            elevationMeters: elevationMeters,
            thicknessMeters: try inches(thicknessInches),
            materialID: try identifier(material)
        )
    }

    static func planning(note: String? = nil) -> RoomArchitecturalPlanningMetadata {
        RoomArchitecturalPlanningMetadata(authoringSource: .dimensions, note: note)
    }

    /// A scene containing only the supplied elements. The standard material table is included
    /// unless the caller supplies its own.
    /// The same scene with a different palette. Every other collection is copied unchanged.
    static func withMaterials(_ scene: RoomArchitecturalScene, _ materials: [RoomPBRMaterial]) throws -> RoomArchitecturalScene {
        try RoomArchitecturalScene(
            sceneID: scene.sceneID,
            planning: scene.planning,
            materials: materials,
            floorNodes: scene.floorNodes,
            walls: scene.walls,
            wallOpenings: scene.wallOpenings,
            slabs: scene.slabs,
            ceilings: scene.ceilings,
            soffits: scene.soffits,
            columns: scene.columns,
            chases: scene.chases,
            underlays: scene.underlays,
            fixtures: scene.fixtures,
            lightingRig: scene.lightingRig,
            savedCameras: scene.savedCameras
        )
    }

    static func makeScene(
        planning: RoomArchitecturalPlanningMetadata? = nil,
        materials: [RoomPBRMaterial]? = nil,
        floorNodes: [RoomArchitecturalFloorNode] = [],
        walls: [RoomArchitecturalWall] = [],
        wallOpenings: [RoomWallOpening] = [],
        slabs: [RoomArchitecturalSlab] = [],
        ceilings: [RoomArchitecturalCeiling] = [],
        soffits: [RoomArchitecturalSoffit] = [],
        columns: [RoomArchitecturalColumn] = [],
        chases: [RoomArchitecturalChase] = [],
        underlays: [RoomArchitecturalUnderlay] = [],
        fixtures: [RoomPlacedFixture] = [],
        lightingRig: RoomLightingRig? = nil,
        savedCameras: [RoomArchitecturalCamera] = []
    ) throws -> RoomArchitecturalScene {
        try RoomArchitecturalScene(
            sceneID: identifier("scene.test"),
            planning: planning ?? self.planning(),
            materials: materials ?? standardMaterials(),
            floorNodes: floorNodes,
            walls: walls,
            wallOpenings: wallOpenings,
            slabs: slabs,
            ceilings: ceilings,
            soffits: soffits,
            columns: columns,
            chases: chases,
            underlays: underlays,
            fixtures: fixtures,
            lightingRig: lightingRig,
            savedCameras: savedCameras
        )
    }

    /// A catalog-default fixture whose every material slot names `mat.wall.paint`, a material the
    /// pharmacy bay defines. The shared test finish is not in the bay's material table.
    static func bayPlaced(
        _ id: RoomPharmacyFixtureID,
        name: String,
        x: Double = 0,
        z: Double = 0
    ) throws -> RoomPlacedFixture {
        try RoomPlacedFixture(
            id: identifier(name),
            fixtureID: id,
            placement: RoomPharmacyFixtureTestSupport.placement(x: x, z: z),
            variant: RoomPharmacyFixtureCatalog.defaultVariant(for: id),
            materialAssignments: RoomPharmacyFixtureTestSupport.assignments(for: id, material: "mat.wall.paint")
        )
    }

    /// A 12 ft by 10 ft pharmacy bay split by a partition. Every element family is populated, so
    /// round trips exercise all encoders and validators at once.
    static func pharmacyBay(
        fixtures: [RoomPlacedFixture] = [],
        lightingRig: RoomLightingRig? = nil,
        savedCameras: [RoomArchitecturalCamera] = []
    ) throws -> RoomArchitecturalScene {
        let finish = "mat.wall.paint"
        let tile = "mat.wall.tile"
        let cove = "mat.cove.vinyl"
        let floor = "mat.floor.resilient"
        let act = "mat.ceiling.act"
        let drywall = "mat.ceiling.drywall"
        let steel = "mat.metal.steel"

        let materials = try [
            material(finish, resource: "cc0.paint.warm-white"),
            material(tile, resource: "cc0.wall.ceramic-tile"),
            material(cove, resource: "cc0.cove.vinyl"),
            material(floor, resource: "cc0.floor.resilient-generic"),
            material(act, resource: "cc0.ceiling.act-tile"),
            material(drywall, resource: "cc0.ceiling.drywall"),
            material(steel, resource: "cc0.metal.painted-steel")
        ] + RoomArchitecturalMaterialCompatibility.canonicalMaterials()

        let nodes = try [
            node("node.nw", 0, 0),
            node("node.n.mid", 96, 0),
            node("node.ne", 144, 0),
            node("node.se", 144, 120),
            node("node.s.mid", 96, 120),
            node("node.sw", 0, 120)
        ]

        let walls = try [
            wall("wall.north.west", from: "node.nw", to: "node.n.mid", left: finish, right: finish, coveBase: coveBase(cove)),
            wall("wall.north.east", from: "node.n.mid", to: "node.ne", left: finish, right: finish),
            wall("wall.east", from: "node.ne", to: "node.se", left: finish, right: finish),
            wall("wall.south.east", from: "node.se", to: "node.s.mid", left: finish, right: finish),
            wall("wall.south.west", from: "node.s.mid", to: "node.sw", left: finish, right: finish),
            wall("wall.west", from: "node.sw", to: "node.nw", left: finish, right: finish),
            wall("wall.partition", from: "node.n.mid", to: "node.s.mid", thicknessInches: 4.75, left: finish, right: tile)
        ]

        let door = RoomWallOpeningKind.singleSwingDoor(
            RoomDoorSpecification(
                frame: .hollowMetal,
                swing: RoomDoorSwing(side: .leftHand, direction: .intoRoom, arcDegrees: 90)
            )
        )
        let storefront = RoomWallOpeningKind.storefront(
            RoomStorefrontSpecification(
                frame: .aluminumStorefront,
                glazing: .clear,
                mullionSpacingMeters: try inches(36),
                transomHeightMeters: try inches(84)
            )
        )
        let rxPassThrough = RoomWallOpeningKind.rxPassThrough(
            RoomRxPassThroughSpecification(role: .pickUp, glazing: .security)
        )
        let driveThru = RoomWallOpeningKind.driveThruWindow(RoomDriveThruWindowSpecification(glazing: .frosted))
        let portal = RoomWallOpeningKind.casedPortal(RoomCasedPortalSpecification(casingWidthMeters: try inches(3.5)))

        let openings = try [
            opening("opening.door.bay-a", host: "wall.south.west", offsetInches: 12, widthInches: 36, kind: door),
            opening("opening.storefront.east", host: "wall.east", offsetInches: 12, widthInches: 96, headInches: 96, kind: storefront),
            opening("opening.rx.pickup", host: "wall.partition", offsetInches: 48, widthInches: 36, sillInches: 42, headInches: 84, ledgeInches: 1, kind: rxPassThrough),
            opening("opening.drive-thru", host: "wall.north.east", offsetInches: 6, widthInches: 36, sillInches: 36, kind: driveThru),
            opening("opening.portal", host: "wall.north.west", offsetInches: 12, widthInches: 36, kind: portal)
        ]

        let floorSlab = try slab(
            "slab.floor",
            footprint: RoomArchitecturalFootprint(
                polygonCorners: rectangle(widthInches: 144, depthInches: 120),
                holes: [
                    RoomArchitecturalFootprintHole(
                        id: identifier("hole.shaft"),
                        kind: .void,
                        polygonCorners: rectangle(originX: 60, originZ: 60, widthInches: 12, depthInches: 12)
                    )
                ]
            ),
            material: floor
        )

        let ceilings = try [
            RoomArchitecturalCeiling(
                id: identifier("ceiling.act.bay-a"),
                variant: .actTwoByFour,
                footprint: RoomArchitecturalFootprint(polygonCorners: rectangle(widthInches: 96, depthInches: 120)),
                elevationMeters: inches(108),
                gridPitch: .twoByFour,
                materialID: identifier(act)
            ),
            RoomArchitecturalCeiling(
                id: identifier("ceiling.drywall.bay-b"),
                variant: .flatDrywall,
                footprint: RoomArchitecturalFootprint(polygonCorners: rectangle(originX: 96, widthInches: 48, depthInches: 120)),
                elevationMeters: inches(108),
                gridPitch: nil,
                materialID: identifier(drywall)
            )
        ]

        let soffits = try [
            RoomArchitecturalSoffit(
                id: identifier("soffit.bulkhead.partition"),
                kind: .bulkhead,
                footprint: RoomArchitecturalFootprint(polygonCorners: rectangle(originX: 90, widthInches: 12, depthInches: 120)),
                bottomElevationMeters: inches(96),
                topElevationMeters: inches(108),
                materialID: identifier(drywall)
            )
        ]

        let columns = try [
            RoomArchitecturalColumn(
                id: identifier("column.rect.center"),
                section: .rectangular(
                    RoomArchitecturalRectangularSection(
                        widthMeters: inches(8),
                        depthMeters: inches(8),
                        rotationRadians: 0.5
                    )
                ),
                center: point(48, 60),
                baseElevationMeters: 0,
                heightMeters: inches(108),
                materialID: identifier(steel)
            ),
            RoomArchitecturalColumn(
                id: identifier("column.round.corner"),
                section: .round(RoomArchitecturalRoundSection(diameterMeters: inches(10))),
                center: point(132, 108),
                baseElevationMeters: 0,
                heightMeters: inches(108),
                materialID: identifier(steel)
            )
        ]

        let chases = try [
            RoomArchitecturalChase(
                id: identifier("chase.wet-wall.sw"),
                kind: .wetWall,
                footprint: RoomArchitecturalFootprint(
                    polygonCorners: rectangle(originZ: 108, widthInches: 12, depthInches: 12)
                ),
                baseElevationMeters: 0,
                heightMeters: inches(96),
                materialID: identifier(tile)
            )
        ]

        return try makeScene(
            materials: materials,
            floorNodes: nodes,
            walls: walls,
            wallOpenings: openings,
            slabs: [floorSlab],
            ceilings: ceilings,
            soffits: soffits,
            columns: columns,
            chases: chases,
            fixtures: fixtures,
            lightingRig: lightingRig,
            savedCameras: savedCameras
        )
    }
}

/// Asserts that a scene operation throws exactly the expected typed scene error.
func expectSceneError<T>(
    _ expected: RoomArchitecturalSceneError,
    file: StaticString = #filePath,
    line: UInt = #line,
    _ block: () throws -> T
) {
    XCTAssertThrowsError(try block(), file: file, line: line) { error in
        XCTAssertEqual(error as? RoomArchitecturalSceneError, expected, file: file, line: line)
    }
}

/// Asserts that a scene operation fails with a validation reason at an exact path.
func expectInvalid<T>(
    _ path: String,
    _ reason: RoomArchitecturalValidationReason,
    file: StaticString = #filePath,
    line: UInt = #line,
    _ block: () throws -> T
) {
    expectSceneError(.invalid(path: path, reason: reason), file: file, line: line, block)
}

/// Asserts that a scene operation fails with a validation reason. Use when several elements
/// could legitimately be reported first and only the failure kind is under test.
func expectReason<T>(
    _ reason: RoomArchitecturalValidationReason,
    file: StaticString = #filePath,
    line: UInt = #line,
    _ block: () throws -> T
) {
    XCTAssertThrowsError(try block(), file: file, line: line) { error in
        guard case let .invalid(_, actual)? = error as? RoomArchitecturalSceneError else {
            XCTFail("Expected an invalid-value error, got \(error)", file: file, line: line)
            return
        }
        XCTAssertEqual(actual, reason, file: file, line: line)
    }
}

/// Parses a canonical document, applies a structural mutation, and serializes it again.
func mutateDocument(_ data: Data, _ mutate: (inout [String: Any]) throws -> Void) throws -> Data {
    guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        throw RoomArchitecturalSceneError.malformedDocument(reason: "fixture document is not an object")
    }
    try mutate(&object)
    return try JSONSerialization.data(
        withJSONObject: object,
        options: [.sortedKeys, .withoutEscapingSlashes]
    )
}
