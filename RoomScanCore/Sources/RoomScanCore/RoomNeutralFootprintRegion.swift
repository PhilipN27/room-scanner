import Foundation

/// A validated footprint region, triangulated for the shell generators.
enum RoomNeutralFootprintRegion {
    /// `plan` lists the contour corners, then each hole. `triangles` index into `plan`, counterclockwise in (x, z).
    struct Region {
        let plan: [RoomArchitecturalPlanPoint]
        let triangles: [Int]
    }

    /// Validates the footprint with the same rules as extrusion, then triangulates contour minus holes.
    static func make(_ footprint: RoomArchitecturalFootprint, name: String) throws -> Region {
        do {
            try RoomNeutralPolygonExtrusion.requireValidFootprint(footprint)
        } catch let error as RoomNeutralPolygonError {
            throw RoomNeutralMeshError(polygonError: error, name: name)
        }
        let outer = RoomNeutralPolygonExtrusion.counterclockwise(
            RoomNeutralPolygonExtrusion.withoutStraightCorners(footprint.polygonCorners)
        )
        let holes = footprint.holes.map {
            RoomNeutralPolygonExtrusion.clockwise(RoomNeutralPolygonExtrusion.withoutStraightCorners($0.polygonCorners))
        }
        guard let triangles = RoomNeutralPolygonTriangulator.triangulate(outer: outer, holes: holes) else {
            throw RoomNeutralMeshError.invalidMesh(name: name, reason: "footprint triangulation failed")
        }
        return Region(plan: outer + holes.flatMap { $0 }, triangles: triangles)
    }
}

extension RoomNeutralMeshError {
    /// Maps a polygon failure onto the mesh error family, keeping the name of the generated shape.
    init(polygonError error: RoomNeutralPolygonError, name: String) {
        switch error {
        case .tooFewCorners, .duplicateVertex, .degenerateArea:
            self = .degenerateGeometry(name: name)
        case .nonFiniteValue:
            self = .nonFiniteValue(name: name)
        case .limitExceeded:
            self = .limitExceeded(name: name)
        case .selfIntersection, .holeOutsideContour, .holesOverlap, .coordinateOutOfRange,
             .nonPositiveThickness, .invalidPolygon, .triangulationFailed, .solidVerificationFailed:
            self = .invalidMesh(name: name, reason: "\(error)")
        }
    }
}
