import Foundation
@testable import RoomScanCore

/// Meter-built scenes for the route waypoint and contact tests.
///
/// `RoomClearanceTestSupport.room` builds inch coordinates on a fixed origin. The reproduced route scenes need
/// negative and off-grid canonical meters, so these scenes place the slab, floor holes, and columns directly in
/// meters. Floor holes stand in for wall and obstruction polygons. Their owners are floor holes, which the
/// clearance model treats the same way as any other obstruction boundary.
enum RouteSceneSupport {
    typealias Point = RoomArchitecturalPlanPoint

    static func point(_ x: Double, _ z: Double) -> Point {
        Point(x: x, z: z)
    }

    static func identifier(_ value: String) throws -> RoomArchitecturalIdentifier {
        try RoomArchitecturalIdentifier(validating: value)
    }

    /// Counterclockwise corners of an axis-aligned rectangle.
    static func rectangle(minX: Double, minZ: Double, maxX: Double, maxZ: Double) -> [Point] {
        [point(minX, minZ), point(maxX, minZ), point(maxX, maxZ), point(minX, maxZ)]
    }

    /// A slab over `outline` with named floor holes and columns. The default outline is 8 by 6 meters.
    static func scene(
        outline: [Point] = rectangle(minX: -4, minZ: -3, maxX: 4, maxZ: 3),
        holes: [(name: String, corners: [Point])] = [],
        columns: [RoomArchitecturalColumn] = []
    ) throws -> RoomArchitecturalScene {
        let footprintHoles = try holes.map { hole in
            RoomArchitecturalFootprintHole(
                id: try identifier(hole.name),
                kind: .obstruction,
                polygonCorners: hole.corners
            )
        }
        let footprint = RoomArchitecturalFootprint(polygonCorners: outline, holes: footprintHoles)
        let slab = try RoomArchitecturalSceneFixtures.slab("slab.floor", footprint: footprint)
        return try RoomArchitecturalSceneFixtures.makeScene(slabs: [slab], columns: columns)
    }

    /// A slab over `outline` with one 6 inch miter-joined wall on every outline edge, as in a real room. The walls are
    /// the room boundary obstructions that crosscuts measure to, so a route in a walled room always has them. Nodes
    /// sit exactly on the outline corners, which keeps the wall centerlines on the outline.
    static func walledScene(
        outline: [Point],
        holes: [(name: String, corners: [Point])] = [],
        columns: [RoomArchitecturalColumn] = []
    ) throws -> RoomArchitecturalScene {
        let footprintHoles = try holes.map { hole in
            RoomArchitecturalFootprintHole(
                id: try identifier(hole.name),
                kind: .obstruction,
                polygonCorners: hole.corners
            )
        }
        let footprint = RoomArchitecturalFootprint(polygonCorners: outline, holes: footprintHoles)
        let slab = try RoomArchitecturalSceneFixtures.slab("slab.floor", footprint: footprint)
        let nodes = try outline.indices.map { index in
            RoomArchitecturalFloorNode(id: try identifier("node.\(index)"), position: outline[index])
        }
        let walls = try outline.indices.map { index in
            try RoomArchitecturalSceneFixtures.wall(
                "wall.\(index)",
                from: "node.\(index)",
                to: "node.\((index + 1) % outline.count)"
            )
        }
        return try RoomArchitecturalSceneFixtures.makeScene(
            floorNodes: nodes,
            walls: walls,
            slabs: [slab],
            columns: columns
        )
    }

    /// A round column whose center and diameter are canonical meters.
    static func roundColumn(_ name: String, center: Point, diameterMeters: Double) throws -> RoomArchitecturalColumn {
        try RoomClearanceTestSupport.roundColumn(name, centerMeters: center, diameterMeters: diameterMeters)
    }

    /// An axis-aligned rectangular column whose center and size are canonical meters.
    static func rectangularColumn(_ name: String, center: Point, widthMeters: Double, depthMeters: Double) throws -> RoomArchitecturalColumn {
        RoomArchitecturalColumn(
            id: try identifier(name),
            section: .rectangular(RoomArchitecturalRectangularSection(
                widthMeters: widthMeters,
                depthMeters: depthMeters,
                rotationRadians: 0
            )),
            center: center,
            baseElevationMeters: 0,
            heightMeters: try RoomArchitecturalUnits.meters(fromInches: 96),
            materialID: try identifier(RoomArchitecturalSceneFixtures.metalMaterial)
        )
    }

    static func routeID() throws -> RoomArchitecturalIdentifier {
        try identifier("route.main")
    }

    static func evaluate(_ scene: RoomArchitecturalScene, _ waypoints: [Point]) throws -> RoomClearanceResult {
        RoomClearanceValidator.evaluatePublicRoute(id: try routeID(), waypoints: waypoints, in: scene)
    }
}
