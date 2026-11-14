import Foundation

/// The plan obstructions that clearance checks measure against, derived from one scene.
///
/// Nothing here is stored. Every check derives the geometry from the authoritative scene values,
/// so a clearance result can never outlive the scene it describes.
///
/// Conventions:
/// - A wall is a rectangle around its centerline, with each face half the wall thickness away.
///   A miter join on a shared node extends the wall by that half thickness, which covers the corner.
/// - A passage opening (door, cased portal) is a gap in its host wall. Its jamb edges are owned by
///   the opening. Storefront glazing, driveThru windows, and pass-throughs are solid panels, so
///   they leave the wall whole.
/// - A fixture's body is its footprint. The placed center is the origin of the footprint. Local +X
///   runs across the front, and local -Z is the front or customer face. An Rx counter's main run
///   is centered on the placed center, and an L-shaped return leg extends from the far end toward +Z.
struct RoomClearanceObstacles {
    typealias Point = RoomArchitecturalPlanPoint
    typealias Geometry = RoomClearanceGeometry

    /// Outer contour of every slab footprint, in scene order. Empty when the scene has no floor.
    let outlines: [[Point]]
    /// Walls, columns, fixture bodies, and floor holes.
    let shapes: [RoomClearanceShape]
    /// Body polygons of each placed fixture, keyed by fixture identifier.
    let fixtureBodies: [RoomArchitecturalIdentifier: [[Point]]]

    init(scene: RoomArchitecturalScene) {
        outlines = scene.slabs.map { $0.footprint.polygonCorners }.filter { $0.count >= 3 }

        var shapes = Self.wallShapes(scene)
        for column in scene.columns {
            shapes.append(Self.columnShape(column))
        }
        var fixtureBodies: [RoomArchitecturalIdentifier: [[Point]]] = [:]
        for fixture in scene.fixtures {
            let bodies = Self.bodyPolygons(fixture)
            fixtureBodies[fixture.id] = bodies
            let owner = RoomClearanceObstructionID(kind: .fixture, identifier: fixture.id)
            for corners in bodies {
                shapes.append(.polygon(corners: corners, edgeOwners: Array(repeating: owner, count: corners.count), owner: owner))
            }
        }
        for slab in scene.slabs {
            for hole in slab.footprint.holes where hole.polygonCorners.count >= 3 {
                let owner = RoomClearanceObstructionID(kind: .floorHole, identifier: hole.id)
                shapes.append(.polygon(
                    corners: hole.polygonCorners,
                    edgeOwners: Array(repeating: owner, count: hole.polygonCorners.count),
                    owner: owner
                ))
            }
        }
        self.shapes = shapes
        self.fixtureBodies = fixtureBodies
    }

    /// True when `point` lies inside a slab outline or on its boundary.
    func isInRoom(_ point: Point) -> Bool {
        outlines.contains { Self.isInsideOrOn(point, ring: $0) }
    }

    static func isInsideOrOn(_ point: Point, ring: [Point]) -> Bool {
        if RoomArchitecturalPlanGeometry.containsStrictly(point, in: ring) {
            return true
        }
        return Geometry.edges(of: ring).contains { edge in
            Geometry.distance(point, Geometry.closestPointOnSegment(point, edge.0, edge.1)) <= Geometry.lengthTolerance
        }
    }

    /// Passage openings are walkable gaps. Glazing and panels fill their opening.
    static func isPassage(_ kind: RoomWallOpeningKind) -> Bool {
        switch kind {
        case .singleSwingDoor, .doubleSwingDoor, .casedPortal:
            return true
        case .storefront, .rxPassThrough, .driveThruWindow:
            return false
        }
    }

    // MARK: Walls

    /// A wall's centerline frame. `u` measures distance from the start node along the wall.
    struct WallFrame {
        let start: Point
        let direction: Point
        let halfThickness: Double

        var normal: Point { Geometry.leftNormal(direction) }

        func point(at u: Double) -> Point {
            Geometry.add(start, Geometry.scale(direction, u))
        }
    }

    static func wallFrame(start: Point, end: Point, thicknessMeters: Double) -> WallFrame? {
        let length = Geometry.distance(start, end)
        guard length > Geometry.lengthTolerance else {
            return nil
        }
        return WallFrame(
            start: start,
            direction: Geometry.scale(Geometry.subtract(end, start), 1 / length),
            halfThickness: thicknessMeters / 2
        )
    }

    private static func wallShapes(_ scene: RoomArchitecturalScene) -> [RoomClearanceShape] {
        let positions = Dictionary(uniqueKeysWithValues: scene.floorNodes.map { ($0.id, $0.position) })
        var degree: [RoomArchitecturalIdentifier: Int] = [:]
        for wall in scene.walls {
            degree[wall.startNodeID, default: 0] += 1
            degree[wall.endNodeID, default: 0] += 1
        }

        var shapes: [RoomClearanceShape] = []
        for wall in scene.walls {
            guard let start = positions[wall.startNodeID],
                  let end = positions[wall.endNodeID],
                  let frame = wallFrame(start: start, end: end, thicknessMeters: wall.thicknessMeters)
            else {
                continue
            }
            let length = Geometry.distance(start, end)
            let owner = RoomClearanceObstructionID(kind: .wall, identifier: wall.id)
            let extendStart = wall.startJoin == .miter && (degree[wall.startNodeID] ?? 0) >= 2 ? frame.halfThickness : 0
            let extendEnd = wall.endJoin == .miter && (degree[wall.endNodeID] ?? 0) >= 2 ? frame.halfThickness : 0

            let cuts = scene.wallOpenings
                .filter { $0.hostWallID == wall.id && isPassage($0.kind) }
                .sorted { ($0.startOffsetMeters, $0.id) < ($1.startOffsetMeters, $1.id) }

            var cursor = -extendStart
            var startOwner = owner
            for opening in cuts {
                let openingOwner = RoomClearanceObstructionID(kind: .opening, identifier: opening.id)
                if let piece = wallPiece(
                    frame,
                    owner: owner,
                    from: cursor,
                    to: opening.startOffsetMeters,
                    startOwner: startOwner,
                    endOwner: openingOwner
                ) {
                    shapes.append(piece)
                }
                cursor = max(cursor, opening.startOffsetMeters + opening.widthMeters)
                startOwner = openingOwner
            }
            if let piece = wallPiece(
                frame,
                owner: owner,
                from: cursor,
                to: length + extendEnd,
                startOwner: startOwner,
                endOwner: owner
            ) {
                shapes.append(piece)
            }
        }
        return shapes
    }

    /// One wall piece between two distances along the centerline. Its caps keep the owner of the
    /// element that ends them, so a cut end reports the opening.
    static func wallPiece(
        _ frame: WallFrame,
        owner: RoomClearanceObstructionID,
        from start: Double,
        to end: Double,
        startOwner: RoomClearanceObstructionID,
        endOwner: RoomClearanceObstructionID
    ) -> RoomClearanceShape? {
        guard end - start > Geometry.lengthTolerance else {
            return nil
        }
        let a = frame.point(at: start)
        let b = frame.point(at: end)
        let offset = Geometry.scale(frame.normal, frame.halfThickness)
        let corners = [
            Geometry.add(a, offset),
            Geometry.add(b, offset),
            Geometry.subtract(b, offset),
            Geometry.subtract(a, offset)
        ]
        return .polygon(corners: corners, edgeOwners: [owner, endOwner, owner, startOwner], owner: owner)
    }

    // MARK: Columns and fixtures

    private static func columnShape(_ column: RoomArchitecturalColumn) -> RoomClearanceShape {
        let owner = RoomClearanceObstructionID(kind: .column, identifier: column.id)
        switch column.section {
        case let .rectangular(section):
            let corners = Geometry.rectangle(
                center: column.center,
                widthMeters: section.widthMeters,
                depthMeters: section.depthMeters,
                rotation: section.rotationRadians
            )
            return .polygon(corners: corners, edgeOwners: Array(repeating: owner, count: 4), owner: owner)
        case let .round(section):
            return .circle(center: column.center, radius: section.diameterMeters / 2, owner: owner)
        }
    }

    /// The body rectangles of a placed fixture in its local frame, as (center, width, depth).
    private static func bodyRectangles(_ fixture: RoomPlacedFixture) -> [(center: Point, width: Double, depth: Double)] {
        switch fixture.variant {
        case let .standard(variant):
            return [(Point(x: 0, z: 0), variant.widthMeters, variant.depthMeters)]
        case let .rxCounter(counter):
            var rectangles = [(center: Point(x: 0, z: 0), width: counter.runLengthMeters, depth: counter.depthMeters)]
            if counter.shape == .lShaped, let returnLength = counter.returnLengthMeters {
                rectangles.append((
                    center: Point(
                        x: counter.runLengthMeters / 2 - counter.depthMeters / 2,
                        z: counter.depthMeters / 2 + returnLength / 2
                    ),
                    width: counter.depthMeters,
                    depth: returnLength
                ))
            }
            return rectangles
        }
    }

    private static func bodyPolygons(_ fixture: RoomPlacedFixture) -> [[Point]] {
        let rotation = fixture.placement.rotationRadians
        return bodyRectangles(fixture).map { part in
            let center = Geometry.add(fixture.placement.center, Geometry.rotate(part.center, rotation: rotation))
            return Geometry.rectangle(center: center, widthMeters: part.width, depthMeters: part.depth, rotation: rotation)
        }
    }
}
