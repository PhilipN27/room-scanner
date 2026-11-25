import Foundation

/// Material slots for the four submeshes of an extruded footprint.
public struct RoomNeutralPolygonMaterialSlots: Equatable, Sendable {
    public var top: Int
    public var bottom: Int
    public var wall: Int
    public var reveal: Int

    public init(top: Int = 0, bottom: Int = 0, wall: Int = 0, reveal: Int = 0) {
        self.top = top
        self.bottom = bottom
        self.wall = wall
        self.reveal = reveal
    }
}

/// Closed prism extrusion of a footprint with optional holes, from `bottomElevationMeters` up by
/// `heightMeters`.
///
/// Submeshes run in this order: top cap (+Y), bottom cap (-Y), outer walls, then the reveal walls
/// that line each hole. The reveal submesh is omitted when there are no holes. Caps and walls use
/// separate vertices, so every face keeps a sharp normal. UV0 is in meters: caps use plan (x, z),
/// and walls use distance along the wall and world height. The output is built only after every
/// check passes, and the finished solid is verified before it is returned.
public enum RoomNeutralPolygonExtrusion {
    /// Bounds the total corners of the contour and holes, so triangulation cost stays bounded.
    public static let maximumTotalCorners = 4_096

    public static func extrude(
        name: String,
        footprint: RoomArchitecturalFootprint,
        bottomElevationMeters: Double,
        heightMeters: Double,
        materialSlots: RoomNeutralPolygonMaterialSlots
    ) throws -> RoomNeutralMesh {
        try requireValidExtrusion(bottomElevationMeters: bottomElevationMeters, heightMeters: heightMeters)
        try requireValidFootprint(footprint)

        let outer = counterclockwise(withoutStraightCorners(footprint.polygonCorners))
        let holes = footprint.holes.map { clockwise(withoutStraightCorners($0.polygonCorners)) }
        let plan = outer + holes.flatMap { $0 }
        guard let triangles = RoomNeutralPolygonTriangulator.triangulate(outer: outer, holes: holes) else {
            throw RoomNeutralPolygonError.triangulationFailed(path: "footprint")
        }

        // Each triangle must wind counterclockwise, and together their exact areas must equal the exact area of the
        // contour minus its holes. The check repeats the triangulator's exact test on its output.
        guard RoomNeutralPolygonTriangulator.coversRegionExactly(triangles, points: plan, outer: outer, holes: holes) else {
            throw RoomNeutralPolygonError.triangulationFailed(path: "footprint")
        }

        let bottom = bottomElevationMeters
        let top = bottomElevationMeters + heightMeters
        var buffers = MeshBuffers()

        // Cap vertices: one set at the top, then one at the bottom, both indexed like `plan`.
        for point in plan {
            buffers.append(
                position: SIMD3(point.x, top, point.z),
                normal: SIMD3(0, 1, 0),
                tangent: SIMD4(1, 0, 0, -1),
                uv: SIMD2(point.x, point.z)
            )
        }
        let bottomBase = UInt32(plan.count)
        for point in plan {
            buffers.append(
                position: SIMD3(point.x, bottom, point.z),
                normal: SIMD3(0, -1, 0),
                tangent: SIMD4(1, 0, 0, 1),
                uv: SIMD2(point.x, point.z)
            )
        }

        let capIndexCount = triangles.count
        for t in stride(from: 0, to: triangles.count, by: 3) {
            // The top faces +Y, so its triangles wind clockwise in plan: swap the last two corners.
            buffers.indices.append(contentsOf: [
                UInt32(triangles[t]), UInt32(triangles[t + 2]), UInt32(triangles[t + 1])
            ])
        }
        for t in stride(from: 0, to: triangles.count, by: 3) {
            buffers.indices.append(contentsOf: [
                bottomBase + UInt32(triangles[t]),
                bottomBase + UInt32(triangles[t + 1]),
                bottomBase + UInt32(triangles[t + 2])
            ])
        }

        let outerWallStart = buffers.indices.count
        appendWalls(outer, bottom: bottom, top: top, into: &buffers)
        let outerWallCount = buffers.indices.count - outerWallStart
        let revealStart = buffers.indices.count
        for hole in holes {
            appendWalls(hole, bottom: bottom, top: top, into: &buffers)
        }
        let revealCount = buffers.indices.count - revealStart

        var submeshes = [
            RoomNeutralSubmesh(materialSlot: materialSlots.top, indexStart: 0, indexCount: capIndexCount),
            RoomNeutralSubmesh(
                materialSlot: materialSlots.bottom,
                indexStart: capIndexCount,
                indexCount: capIndexCount
            ),
            RoomNeutralSubmesh(
                materialSlot: materialSlots.wall,
                indexStart: 2 * capIndexCount,
                indexCount: outerWallCount
            )
        ]
        if revealCount > 0 {
            submeshes.append(
                RoomNeutralSubmesh(materialSlot: materialSlots.reveal, indexStart: revealStart, indexCount: revealCount)
            )
        }

        let mesh = try RoomNeutralMesh(
            name: name,
            positions: buffers.positions,
            normals: buffers.normals,
            tangents: buffers.tangents,
            uv0: buffers.uv0,
            indices: buffers.indices,
            submeshes: submeshes
        )
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        // The exact region area times the stored height, rounded once. A float area drifts for a far-field footprint.
        let region = RoomNeutralPolygonTriangulator.exactDoubledRegionArea(outer: outer, holes: holes)
        let storedHeight = RoomClearanceExactArithmetic.difference(
            RoomClearanceExactArithmetic.expansion(top),
            RoomClearanceExactArithmetic.expansion(bottom)
        )
        let expectedVolume = RoomClearanceExactArithmetic.rounded(
            RoomClearanceExactArithmetic.product(region, storedHeight).map { $0 / 2 }
        )
        guard report.isClosedManifold,
              report.isOutwardOriented,
              abs(report.signedVolume - expectedVolume) <= 1e-9 * max(1, abs(expectedVolume))
        else {
            throw RoomNeutralPolygonError.solidVerificationFailed(path: "footprint")
        }
        return mesh
    }

    /// Two triangles per edge. Each edge gets four new vertices, so the walls keep sharp normals.
    private static func appendWalls(
        _ ring: [RoomArchitecturalPlanPoint],
        bottom: Double,
        top: Double,
        into buffers: inout MeshBuffers
    ) {
        for index in ring.indices {
            let start = ring[index]
            let end = ring[(index + 1) % ring.count]
            let dx = end.x - start.x
            let dz = end.z - start.z
            let length = (dx * dx + dz * dz).squareRoot()
            let tx = dx / length
            let tz = dz / length
            // Each ring has the solid on its left (counterclockwise contour, clockwise hole), so the
            // right-hand normal points out of the material: away from it on the contour, into the void on a hole.
            let normal = SIMD3<Double>(tz, 0, -tx)
            // cross(normal, tangent) is -Y, so w = -1 makes the bitangent +Y and V rises with height.
            let tangent = SIMD4<Double>(tx, 0, tz, -1)
            let base = UInt32(buffers.positions.count)
            for (point, height) in [(start, bottom), (end, bottom), (end, top), (start, top)] {
                buffers.append(
                    position: SIMD3(point.x, height, point.z),
                    normal: normal,
                    tangent: tangent,
                    uv: SIMD2(point.x * tx + point.z * tz, height)
                )
            }
            buffers.indices.append(contentsOf: [base, base + 2, base + 1, base, base + 3, base + 2])
        }
    }

    private static func requireValidExtrusion(bottomElevationMeters: Double, heightMeters: Double) throws {
        guard bottomElevationMeters.isFinite else {
            throw RoomNeutralPolygonError.nonFiniteValue(path: "bottomElevationMeters")
        }
        guard heightMeters.isFinite else {
            throw RoomNeutralPolygonError.nonFiniteValue(path: "heightMeters")
        }
        guard heightMeters > 0 else {
            throw RoomNeutralPolygonError.nonPositiveThickness(path: "heightMeters")
        }
        let bound = RoomArchitecturalUnits.maximumAbsoluteMeters
        guard abs(bottomElevationMeters) <= bound else {
            throw RoomNeutralPolygonError.coordinateOutOfRange(path: "bottomElevationMeters")
        }
        guard abs(bottomElevationMeters + heightMeters) <= bound else {
            throw RoomNeutralPolygonError.coordinateOutOfRange(path: "heightMeters")
        }
    }

    static func requireValidFootprint(_ footprint: RoomArchitecturalFootprint) throws {
        // Count first: the shared validator compares every hole edge with every other, which is quadratic.
        let totalCorners = footprint.polygonCorners.count
            + footprint.holes.reduce(0) { $0 + $1.polygonCorners.count }
        guard totalCorners <= maximumTotalCorners else {
            throw RoomNeutralPolygonError.limitExceeded(path: "footprint")
        }
        do {
            try RoomArchitecturalSceneValidation.validateFootprint(footprint, path: "footprint")
        } catch let error as RoomArchitecturalSceneError {
            throw RoomNeutralPolygonError(sceneError: error)
        }
    }

    /// Drops corners that lie exactly on the segment between their neighbors. They add no area, and a wall
    /// could not match an edge that skips them. A corner with any nonzero turn is kept, however shallow.
    static func withoutStraightCorners(
        _ ring: [RoomArchitecturalPlanPoint]
    ) -> [RoomArchitecturalPlanPoint] {
        var current = ring
        var changed = true
        while changed && current.count > 3 {
            changed = false
            let count = current.count
            var kept: [RoomArchitecturalPlanPoint] = []
            for index in 0..<count {
                let before = current[(index + count - 1) % count]
                let corner = current[index]
                let after = current[(index + 1) % count]
                if isStraightCorner(before: before, corner: corner, after: after) {
                    changed = true
                } else {
                    kept.append(corner)
                }
            }
            if kept.count >= 3 {
                current = kept
            } else {
                changed = false
            }
        }
        return current
    }

    /// True when `corner` lies exactly on the segment from `before` to `after`, with its neighbors on opposite
    /// sides. Exact predicates decide both tests, so no absolute area cutoff can erase a real bend.
    private static func isStraightCorner(
        before: RoomArchitecturalPlanPoint,
        corner: RoomArchitecturalPlanPoint,
        after: RoomArchitecturalPlanPoint
    ) -> Bool {
        let exactCorner = RoomClearanceExactPoint(corner)
        let exactBefore = RoomClearanceExactPoint(before)
        let exactAfter = RoomClearanceExactPoint(after)
        return RoomClearanceExactPredicates.orientation(exactCorner, exactBefore, exactAfter) == 0
            && RoomClearanceExactPredicates.dotSign(exactCorner, exactBefore, exactCorner, exactAfter) < 0
    }

    /// Reverses the ring when its exact signed area is negative, so it winds counterclockwise.
    static func counterclockwise(_ ring: [RoomArchitecturalPlanPoint]) -> [RoomArchitecturalPlanPoint] {
        RoomClearanceExactArithmetic.sign(RoomNeutralPolygonTriangulator.exactDoubledArea(ring)) < 0
            ? Array(ring.reversed()) : ring
    }

    /// Reverses the ring when its exact signed area is positive, so it winds clockwise.
    static func clockwise(_ ring: [RoomArchitecturalPlanPoint]) -> [RoomArchitecturalPlanPoint] {
        RoomClearanceExactArithmetic.sign(RoomNeutralPolygonTriangulator.exactDoubledArea(ring)) > 0
            ? Array(ring.reversed()) : ring
    }
}

/// Growing vertex and index arrays for one extruded solid.
private struct MeshBuffers {
    var positions: [SIMD3<Double>] = []
    var normals: [SIMD3<Double>] = []
    var tangents: [SIMD4<Double>] = []
    var uv0: [SIMD2<Double>] = []
    var indices: [UInt32] = []

    /// Appends one vertex and returns its index.
    @discardableResult
    mutating func append(
        position: SIMD3<Double>,
        normal: SIMD3<Double>,
        tangent: SIMD4<Double>,
        uv: SIMD2<Double>
    ) -> UInt32 {
        positions.append(position)
        normals.append(normal)
        tangents.append(tangent)
        uv0.append(uv)
        return UInt32(positions.count - 1)
    }
}
