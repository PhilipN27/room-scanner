import Foundation

/// Identifier order for canonical collections. A repeated identifier reports as
/// `duplicateIdentifier` wherever it sits, so equal-identifier input fails the same way in every
/// order. Otherwise an out-of-order neighbor reports `unsortedCollection`.
enum RoomArchitecturalCollectionOrder {
    static func requireSorted(_ identifiers: [RoomArchitecturalIdentifier], path: String) throws {
        var seen = Set<String>()
        for identifier in identifiers where !seen.insert(identifier.rawValue).inserted {
            throw RoomArchitecturalSceneError.duplicateIdentifier(identifier: identifier.rawValue)
        }
        for (previous, next) in zip(identifiers, identifiers.dropFirst()) where next < previous {
            throw RoomArchitecturalSceneError.unsortedCollection(path: path)
        }
    }
}

/// Cross-element validation for `RoomArchitecturalScene`.
///
/// Checks run in a fixed order over identifier-sorted collections: global identifiers, planning,
/// materials, nodes, walls, openings, then BIM families. Repeating the same invalid input reports
/// the same first failure.
enum RoomArchitecturalSceneValidation {
    static func validate(
        sceneID: RoomArchitecturalIdentifier,
        planning: RoomArchitecturalPlanningMetadata,
        materials: [RoomPBRMaterial],
        floorNodes: [RoomArchitecturalFloorNode],
        walls: [RoomArchitecturalWall],
        wallOpenings: [RoomWallOpening],
        slabs: [RoomArchitecturalSlab],
        ceilings: [RoomArchitecturalCeiling],
        soffits: [RoomArchitecturalSoffit],
        columns: [RoomArchitecturalColumn],
        chases: [RoomArchitecturalChase],
        underlays: [RoomArchitecturalUnderlay],
        fixtures: [RoomPlacedFixture],
        lightingRig: RoomLightingRig?,
        savedCameras: [RoomArchitecturalCamera]
    ) throws {
        try requireCount(materials, path: "materials")
        try requireCount(floorNodes, path: "floorNodes")
        try requireCount(walls, path: "walls")
        try requireCount(wallOpenings, path: "wallOpenings")
        try requireCount(slabs, path: "slabs")
        try requireCount(ceilings, path: "ceilings")
        try requireCount(soffits, path: "soffits")
        try requireCount(columns, path: "columns")
        try requireCount(chases, path: "chases")
        try requireCount(underlays, path: "underlays")
        try requireCount(fixtures, path: "fixtures")
        try requireCount(savedCameras, path: "savedCameras")

        var registry = RoomArchitecturalElementRegistry()
        try registry.register(sceneID, kind: .scene)
        for material in materials {
            try registry.register(material.id, kind: .material)
        }
        for node in floorNodes {
            try registry.register(node.id, kind: .floorNode)
        }
        for underlay in underlays {
            try registry.register(underlay.id, kind: .underlay)
        }
        for wall in walls {
            try registry.register(wall.id, kind: .wall)
        }
        for opening in wallOpenings {
            try registry.register(opening.id, kind: .wallOpening)
        }
        for slab in slabs {
            try registry.register(slab.id, kind: .slab)
            for hole in slab.footprint.holes {
                try registry.register(hole.id, kind: .footprintHole)
            }
        }
        for ceiling in ceilings {
            try registry.register(ceiling.id, kind: .ceiling)
            for hole in ceiling.footprint.holes {
                try registry.register(hole.id, kind: .footprintHole)
            }
        }
        for soffit in soffits {
            try registry.register(soffit.id, kind: .soffit)
            for hole in soffit.footprint.holes {
                try registry.register(hole.id, kind: .footprintHole)
            }
        }
        for column in columns {
            try registry.register(column.id, kind: .column)
        }
        for chase in chases {
            try registry.register(chase.id, kind: .chase)
            for hole in chase.footprint.holes {
                try registry.register(hole.id, kind: .footprintHole)
            }
        }
        for fixture in fixtures {
            try registry.register(fixture.id, kind: .fixture)
        }
        if let rig = lightingRig {
            try requireCount(rig.troffers, path: "lightingRig.troffers")
            try requireCount(rig.strips, path: "lightingRig.strips")
            try requireCount(rig.pendants, path: "lightingRig.pendants")
            for troffer in rig.troffers {
                try registry.register(troffer.id, kind: .troffer)
            }
            for strip in rig.strips {
                try registry.register(strip.id, kind: .lightStrip)
            }
            for pendant in rig.pendants {
                try registry.register(pendant.id, kind: .pendant)
            }
        }
        for camera in savedCameras {
            try registry.register(camera.id, kind: .camera)
        }

        if let note = planning.note {
            try requireText(note, maximumLength: RoomArchitecturalSceneLimits.maximumNoteLength, path: "planning.note")
        }

        for material in materials {
            try validatePBRMaterial(material)
        }

        for node in floorNodes {
            let base = "floorNodes[\(node.id.rawValue)].position"
            try requireBounded(node.position.x, "\(base).x")
            try requireBounded(node.position.z, "\(base).z")
        }
        let wallSegments = try validateWalls(walls, floorNodes: floorNodes, registry: registry)
        // Checked after walls so a wall collapsed by coincident nodes keeps its zeroLengthWall diagnosis.
        // Two nodes at one plan position would otherwise hide a collapse or let a node join itself.
        for (index, node) in floorNodes.enumerated() {
            for other in floorNodes[..<index]
            where RoomArchitecturalPlanGeometry.samePoint(node.position, other.position) {
                throw fail("floorNodes[\(node.id.rawValue)].position", .coincidentFloorNodes)
            }
        }
        try validateWallCrossings(wallSegments)
        try validateWallOpenings(wallOpenings, walls: wallSegments, registry: registry)

        for slab in slabs {
            try validateSlab(slab, registry: registry)
        }
        for ceiling in ceilings {
            try validateCeiling(ceiling, registry: registry)
        }
        for soffit in soffits {
            try validateSoffit(soffit, registry: registry)
        }
        for column in columns {
            try validateColumn(column, registry: registry)
        }
        for chase in chases {
            try validateChase(chase, registry: registry)
        }
        for fixture in fixtures {
            try validateFixture(fixture, registry: registry)
        }
        if let rig = lightingRig {
            try validateLightingRig(rig, ceilings: ceilings, registry: registry)
        }
        for camera in savedCameras {
            try validateSavedCamera(camera)
        }
    }

    // MARK: - PBR materials

    /// Every channel is finite and inside its physical domain. Resource identifiers were checked
    /// when the document decoded; a scene built in code already holds stable identifiers.
    private static func validatePBRMaterial(_ material: RoomPBRMaterial) throws {
        let base = "materials[\(material.id.rawValue)]"
        try requireText(
            material.displayName,
            maximumLength: RoomArchitecturalSceneLimits.maximumDisplayNameLength,
            path: "\(base).displayName"
        )
        try requirePositive(material.uvScale.widthMeters, "\(base).uvScale.widthMeters")
        try requirePositive(material.uvScale.heightMeters, "\(base).uvScale.heightMeters")

        try requireUnitInterval(material.baseColorTint.red, "\(base).baseColorTint.red")
        try requireUnitInterval(material.baseColorTint.green, "\(base).baseColorTint.green")
        try requireUnitInterval(material.baseColorTint.blue, "\(base).baseColorTint.blue")

        try requireFinite(material.normal.strength, "\(base).normal.strength")
        guard (0...RoomPBRMaterialLimits.maximumNormalStrength).contains(material.normal.strength) else {
            throw fail("\(base).normal.strength", .outOfRange)
        }
        try requireUnitInterval(material.roughness.factor, "\(base).roughness.factor")
        try requireUnitInterval(material.metallic.factor, "\(base).metallic.factor")
        try requireUnitInterval(material.opacity, "\(base).opacity")

        try requireFinite(material.transmission.indexOfRefraction, "\(base).transmission.indexOfRefraction")
        guard (RoomPBRMaterialLimits.indexOfRefractionRange).contains(material.transmission.indexOfRefraction) else {
            throw fail("\(base).transmission.indexOfRefraction", .outOfRange)
        }
        try requireUnitInterval(material.transmission.amount, "\(base).transmission.amount")
        try requireUnitInterval(material.transmission.roughness, "\(base).transmission.roughness")

        try requireUnitInterval(material.emission.color.red, "\(base).emission.color.red")
        try requireUnitInterval(material.emission.color.green, "\(base).emission.color.green")
        try requireUnitInterval(material.emission.color.blue, "\(base).emission.color.blue")
        try requireFinite(material.emission.intensityNits, "\(base).emission.intensityNits")
        guard material.emission.intensityNits >= 0 else {
            throw fail("\(base).emission.intensityNits", .negativeValue)
        }
        guard material.emission.intensityNits <= RoomPBRMaterialLimits.maximumIntensityNits else {
            throw fail("\(base).emission.intensityNits", .outOfRange)
        }
    }

    /// Finite and within 0 through 1, inclusive.
    static func requireUnitInterval(_ value: Double, _ path: String) throws {
        try requireFinite(value, path)
        guard (0...1).contains(value) else {
            throw fail(path, .outOfRange)
        }
    }

    // MARK: - Walls

    private static func validateWalls(
        _ walls: [RoomArchitecturalWall],
        floorNodes: [RoomArchitecturalFloorNode],
        registry: RoomArchitecturalElementRegistry
    ) throws -> [RoomArchitecturalWallSegment] {
        var positions: [String: RoomArchitecturalPlanPoint] = [:]
        for node in floorNodes {
            positions[node.id.rawValue] = node.position
        }

        var segments: [RoomArchitecturalWallSegment] = []
        for wall in walls {
            let base = "walls[\(wall.id.rawValue)]"
            try registry.requireReference(wall.startNodeID, expected: .floorNode, path: "\(base).startNodeID")
            try registry.requireReference(wall.endNodeID, expected: .floorNode, path: "\(base).endNodeID")
            try registry.requireReference(wall.leftFaceMaterialID, expected: .material, path: "\(base).leftFaceMaterialID")
            try registry.requireReference(wall.rightFaceMaterialID, expected: .material, path: "\(base).rightFaceMaterialID")
            if let cove = wall.coveBase {
                try registry.requireReference(cove.materialID, expected: .material, path: "\(base).coveBase.materialID")
            }

            try requireNonNegative(wall.baseElevationMeters, "\(base).baseElevationMeters")
            try requirePositive(wall.heightMeters, "\(base).heightMeters")
            try requirePositive(wall.thicknessMeters, "\(base).thicknessMeters")

            guard let start = positions[wall.startNodeID.rawValue],
                  let end = positions[wall.endNodeID.rawValue]
            else {
                throw RoomArchitecturalSceneError.danglingReference(
                    path: "\(base).startNodeID",
                    identifier: wall.startNodeID.rawValue
                )
            }
            guard !RoomArchitecturalPlanGeometry.samePoint(start, end) else {
                throw fail("\(base).endNodeID", .zeroLengthWall)
            }

            if let cove = wall.coveBase {
                let heightPath = "\(base).coveBase.heightMeters"
                try requireBounded(cove.heightMeters, heightPath)
                guard cove.heightMeters == RoomArchitecturalCoveBase.nominalHeightMeters,
                      cove.heightMeters < wall.heightMeters
                else {
                    throw fail(heightPath, .coveBaseInvalid)
                }
            }

            segments.append(
                RoomArchitecturalWallSegment(
                    id: wall.id.rawValue,
                    startNodeID: wall.startNodeID.rawValue,
                    endNodeID: wall.endNodeID.rawValue,
                    start: start,
                    end: end,
                    heightMeters: wall.heightMeters
                )
            )
        }
        return segments
    }

    /// Walls may meet only at a shared node. Any other contact is a self-intersecting wall graph.
    /// Two walls that share a node may continue in a straight line, but they may not overlap.
    private static func validateWallCrossings(_ segments: [RoomArchitecturalWallSegment]) throws {
        for (index, wall) in segments.enumerated() {
            for other in segments[..<index] where RoomArchitecturalPlanGeometry.segmentsTouchOrCross(
                other.start, other.end, wall.start, wall.end
            ) {
                guard sharedNodeAllowsContact(other, wall) else {
                    throw fail("walls[\(wall.id)]", .selfIntersectingWall)
                }
            }
        }
    }

    private static func sharedNodeAllowsContact(
        _ first: RoomArchitecturalWallSegment,
        _ second: RoomArchitecturalWallSegment
    ) -> Bool {
        let anchor: RoomArchitecturalPlanPoint
        let farFirst: RoomArchitecturalPlanPoint
        let farSecond: RoomArchitecturalPlanPoint
        if first.startNodeID == second.startNodeID {
            anchor = first.start
            farFirst = first.end
            farSecond = second.end
        } else if first.startNodeID == second.endNodeID {
            anchor = first.start
            farFirst = first.end
            farSecond = second.start
        } else if first.endNodeID == second.startNodeID {
            anchor = first.end
            farFirst = first.start
            farSecond = second.end
        } else if first.endNodeID == second.endNodeID {
            anchor = first.end
            farFirst = first.start
            farSecond = second.start
        } else {
            return false
        }

        let collinear = abs(RoomArchitecturalPlanGeometry.cross(anchor, farFirst, farSecond))
            <= RoomArchitecturalPlanGeometry.areaTolerance
        let dot = (farFirst.x - anchor.x) * (farSecond.x - anchor.x)
            + (farFirst.z - anchor.z) * (farSecond.z - anchor.z)
        return !(collinear && dot > 0)
    }

    // MARK: - Hosted openings

    private static func validateWallOpenings(
        _ openings: [RoomWallOpening],
        walls: [RoomArchitecturalWallSegment],
        registry: RoomArchitecturalElementRegistry
    ) throws {
        var wallsByID: [String: RoomArchitecturalWallSegment] = [:]
        for wall in walls {
            wallsByID[wall.id] = wall
        }

        var placed: [RoomWallOpening] = []
        for opening in openings {
            let base = "wallOpenings[\(opening.id.rawValue)]"
            try registry.requireReference(opening.hostWallID, expected: .wall, path: "\(base).hostWallID")
            guard let host = wallsByID[opening.hostWallID.rawValue] else {
                throw RoomArchitecturalSceneError.danglingReference(
                    path: "\(base).hostWallID",
                    identifier: opening.hostWallID.rawValue
                )
            }

            try requireBounded(opening.startOffsetMeters, "\(base).startOffsetMeters")
            try requireBounded(opening.widthMeters, "\(base).widthMeters")
            try requireBounded(opening.sillHeightMeters, "\(base).sillHeightMeters")
            try requireBounded(opening.headHeightMeters, "\(base).headHeightMeters")
            try requireBounded(opening.ledgeDepthMeters, "\(base).ledgeDepthMeters")
            try requirePositive(opening.widthMeters, "\(base).widthMeters")
            try requireNonNegative(opening.ledgeDepthMeters, "\(base).ledgeDepthMeters")

            let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance
            let end = opening.startOffsetMeters + opening.widthMeters
            guard opening.startOffsetMeters >= -tolerance,
                  end <= host.lengthMeters + tolerance
            else {
                throw fail(base, .openingOutsideHost)
            }

            try validateSillAndHead(opening, base: base, wallHeightMeters: host.heightMeters)
            try validateKind(opening, base: base)

            for other in placed where other.hostWallID == opening.hostWallID && overlaps(other, opening) {
                throw fail(base, .openingOverlapsOpening)
            }
            placed.append(opening)
        }
    }

    private static func validateSillAndHead(
        _ opening: RoomWallOpening,
        base: String,
        wallHeightMeters: Double
    ) throws {
        let sill = opening.sillHeightMeters
        let head = opening.headHeightMeters
        switch opening.kind {
        case .singleSwingDoor, .doubleSwingDoor:
            guard sill == 0 else {
                throw fail("\(base).sillHeightMeters", .doorSillNotAtFloor)
            }
        case .storefront:
            guard sill == 0 else {
                throw fail("\(base).sillHeightMeters", .openingSillInvalid)
            }
        case .rxPassThrough, .driveThruWindow, .casedPortal:
            guard sill >= 0 else {
                throw fail("\(base).sillHeightMeters", .openingSillInvalid)
            }
        }

        let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance
        guard head > sill + tolerance, head <= wallHeightMeters + tolerance else {
            throw fail("\(base).headHeightMeters", .openingHeadInvalid)
        }
    }

    private static func validateKind(_ opening: RoomWallOpening, base: String) throws {
        let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance
        switch opening.kind {
        case let .singleSwingDoor(specification):
            try validateDoor(specification, isDouble: false, base: base)
        case let .doubleSwingDoor(specification):
            try validateDoor(specification, isDouble: true, base: base)
        case let .storefront(specification):
            guard specification.frame == .aluminumStorefront else {
                throw fail("\(base).kind.frame", .frameNotAllowed)
            }
            let mullion = specification.mullionSpacingMeters
            try requireBounded(mullion, "\(base).kind.mullionSpacingMeters")
            guard mullion > 0, mullion <= opening.widthMeters + tolerance else {
                throw fail("\(base).kind.mullionSpacingMeters", .storefrontMullionInvalid)
            }
            if let transom = specification.transomHeightMeters {
                let transomPath = "\(base).kind.transomHeightMeters"
                try requireBounded(transom, transomPath)
                guard transom > opening.sillHeightMeters + tolerance,
                      transom < opening.headHeightMeters - tolerance
                else {
                    throw fail(transomPath, .transomOutOfRange)
                }
            }
        case .rxPassThrough, .driveThruWindow:
            break
        case let .casedPortal(specification):
            try requireNonNegative(specification.casingWidthMeters, "\(base).kind.casingWidthMeters")
        }
    }

    private static func validateDoor(_ specification: RoomDoorSpecification, isDouble: Bool, base: String) throws {
        guard [RoomOpeningFrame.hollowMetal, .wood, .glass].contains(specification.frame) else {
            throw fail("\(base).kind.frame", .frameNotAllowed)
        }
        let side = specification.swing.side
        let sideMatches = isDouble
            ? side == .doubleLeaf
            : (side == .leftHand || side == .rightHand)
        guard sideMatches else {
            throw fail("\(base).kind.swing", .doorSwingInvalid)
        }
        try requireFinite(specification.swing.arcDegrees, "\(base).kind.swing.arcDegrees")
        guard specification.swing.arcDegrees == RoomDoorSwing.supportedArcDegrees else {
            throw fail("\(base).kind.swing", .doorSwingInvalid)
        }
    }

    /// Two openings overlap only when their horizontal spans and their vertical spans both
    /// overlap. Openings that merely touch, or that stack one above the other, are allowed.
    private static func overlaps(_ first: RoomWallOpening, _ second: RoomWallOpening) -> Bool {
        let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance
        let firstEnd = first.startOffsetMeters + first.widthMeters
        let secondEnd = second.startOffsetMeters + second.widthMeters
        let horizontal = first.startOffsetMeters < secondEnd - tolerance
            && second.startOffsetMeters < firstEnd - tolerance
        let vertical = first.sillHeightMeters < second.headHeightMeters - tolerance
            && second.sillHeightMeters < first.headHeightMeters - tolerance
        return horizontal && vertical
    }

    // MARK: - BIM families

    /// A placed fixture was validated when it was built. Scene validation only proves that each
    /// assigned material names a scene material, so no fixture references a missing finish.
    private static func validateFixture(_ fixture: RoomPlacedFixture, registry: RoomArchitecturalElementRegistry) throws {
        for assignment in fixture.materialAssignments {
            try registry.requireReference(
                assignment.materialID,
                expected: .material,
                path: "fixtures[\(fixture.id.rawValue)].materialAssignments[\(assignment.slot.rawValue)].materialID"
            )
        }
    }

    private static func validateSlab(_ slab: RoomArchitecturalSlab, registry: RoomArchitecturalElementRegistry) throws {
        let base = "slabs[\(slab.id.rawValue)]"
        try registry.requireReference(slab.materialID, expected: .material, path: "\(base).materialID")
        try requireNonNegative(slab.elevationMeters, "\(base).elevationMeters")
        try requirePositive(slab.thicknessMeters, "\(base).thicknessMeters")
        try validateFootprint(slab.footprint, path: "\(base).footprint")
    }

    private static func validateCeiling(
        _ ceiling: RoomArchitecturalCeiling,
        registry: RoomArchitecturalElementRegistry
    ) throws {
        let base = "ceilings[\(ceiling.id.rawValue)]"
        try registry.requireReference(ceiling.materialID, expected: .material, path: "\(base).materialID")
        try requirePositive(ceiling.elevationMeters, "\(base).elevationMeters")
        try validateFootprint(ceiling.footprint, path: "\(base).footprint")

        let expectedPitch: RoomArchitecturalCeilingGridPitch?
        switch ceiling.variant {
        case .actTwoByFour:
            expectedPitch = .twoByFour
        case .actTwoByTwo:
            expectedPitch = .twoByTwo
        case .flatDrywall, .exposedPlenum:
            expectedPitch = nil
        }
        guard ceiling.gridPitch == expectedPitch else {
            throw fail("\(base).gridPitch", .ceilingPitchMismatch)
        }
    }

    private static func validateSoffit(_ soffit: RoomArchitecturalSoffit, registry: RoomArchitecturalElementRegistry) throws {
        let base = "soffits[\(soffit.id.rawValue)]"
        try registry.requireReference(soffit.materialID, expected: .material, path: "\(base).materialID")
        try requireNonNegative(soffit.bottomElevationMeters, "\(base).bottomElevationMeters")
        try requireNonNegative(soffit.topElevationMeters, "\(base).topElevationMeters")
        guard soffit.topElevationMeters > soffit.bottomElevationMeters else {
            throw fail("\(base).topElevationMeters", .invertedElevation)
        }
        try validateFootprint(soffit.footprint, path: "\(base).footprint")
    }

    private static func validateColumn(_ column: RoomArchitecturalColumn, registry: RoomArchitecturalElementRegistry) throws {
        let base = "columns[\(column.id.rawValue)]"
        try registry.requireReference(column.materialID, expected: .material, path: "\(base).materialID")
        try requireBounded(column.center.x, "\(base).center.x")
        try requireBounded(column.center.z, "\(base).center.z")
        try requireNonNegative(column.baseElevationMeters, "\(base).baseElevationMeters")
        try requirePositive(column.heightMeters, "\(base).heightMeters")
        switch column.section {
        case let .rectangular(section):
            try requirePositive(section.widthMeters, "\(base).section.widthMeters")
            try requirePositive(section.depthMeters, "\(base).section.depthMeters")
            try requireFinite(section.rotationRadians, "\(base).section.rotationRadians")
        case let .round(section):
            try requirePositive(section.diameterMeters, "\(base).section.diameterMeters")
        }
    }

    private static func validateChase(_ chase: RoomArchitecturalChase, registry: RoomArchitecturalElementRegistry) throws {
        let base = "chases[\(chase.id.rawValue)]"
        try registry.requireReference(chase.materialID, expected: .material, path: "\(base).materialID")
        try requireNonNegative(chase.baseElevationMeters, "\(base).baseElevationMeters")
        try requirePositive(chase.heightMeters, "\(base).heightMeters")
        try validateFootprint(chase.footprint, path: "\(base).footprint")
    }

    // MARK: - Polygons

    /// A footprint contour and its holes. Holes must sit strictly inside the contour, touch no
    /// contour edge, and not overlap each other.
    static func validateFootprint(_ footprint: RoomArchitecturalFootprint, path: String) throws {
        try validateRing(footprint.polygonCorners, path: "\(path).polygonCorners")
        guard footprint.holes.count <= RoomArchitecturalSceneLimits.maximumHolesPerFootprint else {
            throw RoomArchitecturalSceneError.limitExceeded(path: "\(path).holes")
        }

        for (index, hole) in footprint.holes.enumerated() {
            let holePath = "\(path).holes[\(hole.id.rawValue)]"
            try validateRing(hole.polygonCorners, path: "\(holePath).polygonCorners")
            guard !RoomArchitecturalPlanGeometry.anyEdgesTouch(hole.polygonCorners, footprint.polygonCorners),
                  RoomArchitecturalPlanGeometry.containsStrictly(
                      hole.polygonCorners[0],
                      in: footprint.polygonCorners
                  )
            else {
                throw fail(holePath, .holeOutsideContour)
            }
            for other in footprint.holes[..<index] {
                let overlaps = RoomArchitecturalPlanGeometry.anyEdgesTouch(hole.polygonCorners, other.polygonCorners)
                    || RoomArchitecturalPlanGeometry.containsStrictly(hole.polygonCorners[0], in: other.polygonCorners)
                    || RoomArchitecturalPlanGeometry.containsStrictly(other.polygonCorners[0], in: hole.polygonCorners)
                guard !overlaps else {
                    throw fail(holePath, .holesOverlap)
                }
            }
        }
    }

    /// A simple closed ring: at least three finite corners, no repeated neighbors, nonzero area,
    /// no folded-back corners, and no crossing or touching between non-adjacent edges.
    private static func validateRing(_ corners: [RoomArchitecturalPlanPoint], path: String) throws {
        guard corners.count >= 3 else {
            throw fail(path, .polygonTooFewCorners)
        }
        guard corners.count <= RoomArchitecturalSceneLimits.maximumPolygonCorners else {
            throw RoomArchitecturalSceneError.limitExceeded(path: path)
        }
        for (index, corner) in corners.enumerated() {
            try requireBounded(corner.x, "\(path)[\(index)].x")
            try requireBounded(corner.z, "\(path)[\(index)].z")
        }

        let count = corners.count
        for index in corners.indices {
            guard !RoomArchitecturalPlanGeometry.samePoint(corners[index], corners[(index + 1) % count]) else {
                throw fail(path, .polygonDuplicateVertex)
            }
        }

        guard abs(RoomArchitecturalPlanGeometry.doubledSignedArea(corners))
            > RoomArchitecturalPlanGeometry.areaTolerance
        else {
            throw fail(path, .polygonDegenerate)
        }

        for index in corners.indices {
            let previous = corners[(index + count - 1) % count]
            let current = corners[index]
            let next = corners[(index + 1) % count]
            let collinear = abs(RoomArchitecturalPlanGeometry.cross(current, previous, next))
                <= RoomArchitecturalPlanGeometry.areaTolerance
            let dot = (previous.x - current.x) * (next.x - current.x)
                + (previous.z - current.z) * (next.z - current.z)
            if collinear && dot > 0 {
                throw fail(path, .polygonSelfIntersecting)
            }
        }

        let edges = RoomArchitecturalPlanGeometry.edges(of: corners)
        for first in 0..<count {
            for second in (first + 1)..<count where second - first >= 2 && !(first == 0 && second == count - 1) {
                if RoomArchitecturalPlanGeometry.segmentsTouchOrCross(
                    edges[first].0, edges[first].1, edges[second].0, edges[second].1
                ) {
                    throw fail(path, .polygonSelfIntersecting)
                }
            }
        }
    }

    // MARK: - Checks

    static func requireCount<T>(_ items: [T], path: String) throws {
        guard items.count <= RoomArchitecturalSceneLimits.maximumCollectionCount else {
            throw RoomArchitecturalSceneError.limitExceeded(path: path)
        }
    }

    static func fail(_ path: String, _ reason: RoomArchitecturalValidationReason) -> RoomArchitecturalSceneError {
        .invalid(path: path, reason: reason)
    }

    static func requireFinite(_ value: Double, _ path: String) throws {
        guard value.isFinite else {
            throw fail(path, .nonFiniteValue)
        }
    }

    /// Finite and within `RoomArchitecturalUnits.maximumAbsoluteMeters`.
    static func requireBounded(_ value: Double, _ path: String) throws {
        try requireFinite(value, path)
        guard abs(value) <= RoomArchitecturalUnits.maximumAbsoluteMeters else {
            throw fail(path, .outOfRange)
        }
    }

    static func requirePositive(_ value: Double, _ path: String) throws {
        try requireBounded(value, path)
        guard value > 0 else {
            throw fail(path, .nonPositiveValue)
        }
    }

    static func requireNonNegative(_ value: Double, _ path: String) throws {
        try requireBounded(value, path)
        guard value >= 0 else {
            throw fail(path, .negativeValue)
        }
    }

    /// Non-blank single-line text within the length limit. Surrounding spaces are allowed.
    static func requireText(_ value: String, maximumLength: Int, path: String) throws {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let containsControl = value.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
        guard !trimmed.isEmpty, value.count <= maximumLength, !containsControl else {
            throw fail(path, .textInvalid)
        }
    }
}

/// Element families that identifiers may name. Each identifier names exactly one element.
enum RoomArchitecturalElementKind: Sendable, Equatable {
    case scene
    case material
    case floorNode
    case wall
    case wallOpening
    case slab
    case ceiling
    case soffit
    case column
    case chase
    case footprintHole
    case underlay
    case fixture
    case troffer
    case lightStrip
    case pendant
    case camera
}

/// Records every identifier once and resolves references by family.
struct RoomArchitecturalElementRegistry {
    private var kinds: [String: RoomArchitecturalElementKind] = [:]

    mutating func register(_ identifier: RoomArchitecturalIdentifier, kind: RoomArchitecturalElementKind) throws {
        if kinds.updateValue(kind, forKey: identifier.rawValue) != nil {
            throw RoomArchitecturalSceneError.duplicateIdentifier(identifier: identifier.rawValue)
        }
    }

    func requireReference(
        _ identifier: RoomArchitecturalIdentifier,
        expected: RoomArchitecturalElementKind,
        path: String
    ) throws {
        guard let kind = kinds[identifier.rawValue] else {
            throw RoomArchitecturalSceneError.danglingReference(path: path, identifier: identifier.rawValue)
        }
        guard kind == expected else {
            throw RoomArchitecturalSceneError.wrongReferenceKind(path: path, identifier: identifier.rawValue)
        }
    }
}

/// A wall's centerline and height, copied out for crossing and opening checks.
struct RoomArchitecturalWallSegment {
    let id: String
    let startNodeID: String
    let endNodeID: String
    let start: RoomArchitecturalPlanPoint
    let end: RoomArchitecturalPlanPoint
    let heightMeters: Double

    var lengthMeters: Double {
        RoomArchitecturalPlanGeometry.distance(start, end)
    }
}
