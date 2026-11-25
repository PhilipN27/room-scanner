import Foundation

/// Typed failures for wall volume generation. Every wall and opening is checked before any solid is
/// built, so a failed call returns no wall volume and no partial output.
public enum RoomWallVolumeError: Error, Equatable, Sendable {
    case nonFiniteValue(wall: String, path: String)
    case degenerateWall(wall: String)
    case missingFloorNode(wall: String)
    case openingHostMismatch(wall: String, opening: String)
    case openingOutsideHost(wall: String, opening: String)
    case openingOutsideHeight(wall: String, opening: String)
    case openingDepthInvalid(wall: String, opening: String)
    case degenerateOpening(wall: String, opening: String)
    case openingsOverlap(wall: String, first: String, second: String)
    case openingsTouchAtCorner(wall: String, first: String, second: String)
    case wallConsumedByOpenings(wall: String)
    case solidVerificationFailed(wall: String)
    /// A wall needs more of a derived-work resource than its limit allows. The check runs before the resource grows.
    case resourceBudgetExceeded(wall: String, resource: RoomGeometryResource, required: Int, limit: Int)
    /// The allocator refused a reservation for a resource of this wall.
    case reservationFailed(wall: String, resource: RoomGeometryResource, count: Int)
    /// A derived count overflowed `Int`, so no limit can be compared with it.
    case derivedWorkOverflow(wall: String, resource: RoomGeometryResource)
    /// The mesh has more vertices than a UInt32 index can name.
    case vertexIndexOverflow(wall: String, vertexCount: Int)
}

/// Material slots of a wall volume. Submesh `slot.rawValue` draws the slot's schema material.
public enum RoomArchitecturalWallSlot: Int, CaseIterable, Sendable {
    /// The face on the left when walking from the start node to the end node.
    case leftFace = 0
    /// The face on the right when walking from the start node to the end node.
    case rightFace = 1
    /// Wall ends, top, bottom, and every opening reveal. The schema declares no reveal finish, so
    /// this slot takes the left-face material.
    case edge = 2
}

/// One closed wall solid with every hosted opening removed.
public struct RoomArchitecturalWallVolume: Equatable, Sendable {
    public let wallID: RoomArchitecturalIdentifier
    public let mesh: RoomNeutralMesh
    /// Schema material for each slot, indexed by `RoomArchitecturalWallSlot.rawValue`.
    public let slotMaterialIDs: [RoomArchitecturalIdentifier]
}

/// Generates closed wall volumes whose hosted openings are real cutouts.
///
/// A wall is the strip between its two nodes, from its base to its base plus height. Each end is cut
/// by the shared miter plane at a node where exactly two walls both declare a miter. That plane
/// passes through the inner corner where the wall faces meet, so the two wall ends meet face to face
/// at any angle and any thickness. Every other end, including a butt join, a free end, and a node
/// with three or more walls, keeps the square cut at its node. An opening removes the full thickness
/// of wall between its sill and head, and the reveals that line the cut have the wall thickness. An
/// opening also removes any part of a neighboring wall that its void reaches, so no wall volume fills
/// a declared opening.
public enum RoomArchitecturalWallVolumes {
    /// One volume per wall in scene order. An invalid wall or opening fails the whole call.
    public static func volumes(
        for scene: RoomArchitecturalScene,
        resources: RoomGeometryResources = .standard
    ) throws -> [RoomArchitecturalWallVolume] {
        let positions = Dictionary(
            scene.floorNodes.map { ($0.id, $0.position) },
            uniquingKeysWith: { first, _ in first }
        )
        let miters = try sharedMiterCuts(scene: scene, positions: positions)

        // Every wall and opening is checked before the first solid is built.
        var hosts: [(wall: RoomArchitecturalWall, placement: RoomWallPlacement)] = []
        for wall in scene.walls {
            guard let start = positions[wall.startNodeID], let end = positions[wall.endNodeID] else {
                throw RoomWallVolumeError.missingFloorNode(wall: wall.id.rawValue)
            }
            let placement = try RoomWallPlacement(
                wall: wall,
                start: start,
                end: end,
                startCut: miters[WallEnd(wallID: wall.id, isStart: true)],
                endCut: miters[WallEnd(wallID: wall.id, isStart: false)]
            )
            hosts.append((wall: wall, placement: placement))
        }
        let placements = Dictionary(
            hosts.map { ($0.wall.id, $0.placement) },
            uniquingKeysWith: { first, _ in first }
        )
        let voids = try scene.wallOpenings.map { opening -> RoomWallVoid in
            guard let host = placements[opening.hostWallID] else {
                throw RoomWallVolumeError.openingHostMismatch(
                    wall: opening.hostWallID.rawValue,
                    opening: opening.id.rawValue
                )
            }
            return try RoomWallVoid(opening: opening, host: host)
        }

        return try hosts.map { host in
            try volume(
                wall: host.wall,
                placement: host.placement,
                openings: scene.wallOpenings.filter { $0.hostWallID == host.wall.id },
                voids: voids,
                resources: resources
            )
        }
    }

    /// One closed wall solid from its nodes, its own openings, and the voids that openings on other
    /// walls cut into it. A nil cut is the square end at that node.
    static func volume(
        wall: RoomArchitecturalWall,
        start: RoomArchitecturalPlanPoint,
        end: RoomArchitecturalPlanPoint,
        openings: [RoomWallOpening],
        startExtension: Double,
        endExtension: Double,
        voids: [RoomWallVoid] = [],
        resources: RoomGeometryResources = .standard
    ) throws -> RoomArchitecturalWallVolume {
        let placement = try RoomWallPlacement(
            wall: wall,
            start: start,
            end: end,
            startExtension: startExtension,
            endExtension: endExtension
        )
        return try volume(wall: wall, placement: placement, openings: openings, voids: voids, resources: resources)
    }

    /// Identifies one end of one wall.
    struct WallEnd: Hashable {
        let wallID: RoomArchitecturalIdentifier
        let isStart: Bool
    }

    /// The miter cut of every wall end at a node shared by exactly two walls, when both walls declare
    /// a miter there. Both walls use one plane through the node, and that plane passes through the
    /// inner corner where the faces of the two walls meet. Unequal thicknesses move that corner off the
    /// centerline bisector, so the corner comes from the faces, not from the centerlines.
    static func sharedMiterCuts(
        scene: RoomArchitecturalScene,
        positions: [RoomArchitecturalIdentifier: RoomArchitecturalPlanPoint]
    ) throws -> [WallEnd: RoomWallEndCut] {
        var incident: [RoomArchitecturalIdentifier: [(wall: RoomArchitecturalWall, isStart: Bool)]] = [:]
        for wall in scene.walls {
            incident[wall.startNodeID, default: []].append((wall, true))
            incident[wall.endNodeID, default: []].append((wall, false))
        }

        var cuts: [WallEnd: RoomWallEndCut] = [:]
        for node in incident.keys.sorted() {
            guard let ends = incident[node], ends.count == 2, let nodePoint = positions[node] else { continue }
            let joins = ends.map { $0.isStart ? $0.wall.startJoin : $0.wall.endJoin }
            guard joins.allSatisfy({ $0 == .miter }) else { continue }

            // Unit direction from the node into each wall, in the plan, with the wall's half thickness.
            var legs: [MiterLeg] = []
            for end in ends {
                let other = end.isStart ? end.wall.endNodeID : end.wall.startNodeID
                guard let otherPoint = positions[other] else {
                    throw RoomWallVolumeError.missingFloorNode(wall: end.wall.id.rawValue)
                }
                let dx = otherPoint.x - nodePoint.x
                let dz = otherPoint.z - nodePoint.z
                let length = (dx * dx + dz * dz).squareRoot()
                guard length > RoomArchitecturalPlanGeometry.lengthTolerance else {
                    throw RoomWallVolumeError.degenerateWall(wall: end.wall.id.rawValue)
                }
                legs.append(MiterLeg(
                    direction: SIMD2<Double>(dx / length, dz / length),
                    halfThickness: end.wall.thicknessMeters / 2
                ))
            }
            let shared = try miterNormal(legs, wall: ends[0].wall.id.rawValue)

            for (index, end) in ends.enumerated() {
                // The plane keeps each wall's own body: its direction points to the kept side.
                let body = SIMD3<Double>(legs[index].direction.x, 0, legs[index].direction.y)
                let keep = (body * shared).sum() > 0 ? shared : -shared
                let wall = end.wall
                guard let start = positions[wall.startNodeID], let finish = positions[wall.endNodeID] else {
                    throw RoomWallVolumeError.missingFloorNode(wall: wall.id.rawValue)
                }
                let dx = finish.x - start.x
                let dz = finish.z - start.z
                let length = (dx * dx + dz * dz).squareRoot()
                let along = SIMD3<Double>(dx / length, 0, dz / length)
                let left = SIMD3<Double>(-dz / length, 0, dx / length)
                // The plane is u = offset + slope * v in the wall's frame. Its normal is `keep`.
                let slope = -(left * keep).sum() / (along * keep).sum()
                let offset = end.isStart ? 0 : length
                cuts[WallEnd(wallID: wall.id, isStart: end.isStart)] = RoomWallEndCut(offset: offset, slope: slope)
            }
        }
        return cuts
    }

    /// One wall leaving a node: its unit plan direction from the node, and its half thickness.
    private struct MiterLeg {
        let direction: SIMD2<Double>
        let halfThickness: Double
    }

    /// The world normal, in (x, 0, z), of the miter plane at a node where two walls meet. The plane
    /// passes through the inner corner and, by symmetry, through the outer corner on the other side of
    /// the node. Walls with no inner corner, because their legs are parallel or they have no thickness,
    /// use the centerline difference. That difference is perpendicular to the walls when they run
    /// straight through, and it is undefined when they overlap.
    private static func miterNormal(_ legs: [MiterLeg], wall: String) throws -> SIMD3<Double> {
        if let inner = innerCorner(legs[0], legs[1]) {
            let length = (inner * inner).sum().squareRoot()
            if length > 1e-12 {
                return SIMD3<Double>(-inner.y / length, 0, inner.x / length)
            }
        }
        let first = SIMD3<Double>(legs[0].direction.x, 0, legs[0].direction.y)
        let second = SIMD3<Double>(legs[1].direction.x, 0, legs[1].direction.y)
        let difference = second - first
        let size = (difference * difference).sum().squareRoot()
        guard size > 1e-9 else {
            throw RoomWallVolumeError.degenerateWall(wall: wall)
        }
        return difference / size
    }

    /// The inner corner of a miter, relative to the node. Each leg contributes the face that faces the
    /// other leg, and the corner is where those two faces meet. Nil when the legs are parallel.
    private static func innerCorner(_ a: MiterLeg, _ b: MiterLeg) -> SIMD2<Double>? {
        let normalA = SIMD2<Double>(-a.direction.y, a.direction.x)
        let normalB = SIMD2<Double>(-b.direction.y, b.direction.x)
        let determinant = normalA.x * normalB.y - normalA.y * normalB.x
        guard abs(determinant) > 1e-9 else { return nil }
        // A face lies on the side of its leg that points toward the other leg.
        let offsetA = ((normalA * b.direction).sum() > 0 ? 1.0 : -1.0) * a.halfThickness
        let offsetB = ((normalB * a.direction).sum() > 0 ? 1.0 : -1.0) * b.halfThickness
        // Cramer's rule for normalA . p = offsetA and normalB . p = offsetB.
        return SIMD2<Double>(
            (offsetA * normalB.y - normalA.y * offsetB) / determinant,
            (normalA.x * offsetB - offsetA * normalB.x) / determinant
        )
    }

    private static func volume(
        wall: RoomArchitecturalWall,
        placement: RoomWallPlacement,
        openings: [RoomWallOpening],
        voids: [RoomWallVoid],
        resources: RoomGeometryResources
    ) throws -> RoomArchitecturalWallVolume {
        let name = wall.id.rawValue
        let ownCuts = try validatedCuts(openings, wall: wall, placement: placement)
        // Only voids that reach this wall are cut into it, so an unrelated opening never changes its solid.
        let outline = placement.exactPlan
        let top = RoomClearanceExactArithmetic.expansion(placement.height)
        let neighborCuts = voids
            .filter { $0.hostID != wall.id }
            .sorted { $0.opening.id < $1.opening.id }
            .map { $0.cut(in: placement) }
            .filter { RoomClearanceExactArithmetic.sign($0.h1) > 0 && RoomWallExactSign.compare($0.h0, top) < 0 }
            .filter { RoomWallExactSign.overlaps(outline, $0.plan) }
        let solid = try RoomArchitecturalWallLattice(name: name, placement: placement, resources: resources)
            .build(cuts: ownCuts + neighborCuts)

        // The cell volume is the expectation: the mesh must enclose exactly the cells that remain.
        let report = RoomNeutralMeshValidator.closedSolidReport(solid.mesh)
        guard report.isClosedManifold,
              report.isOutwardOriented,
              abs(report.signedVolume - solid.volume) <= 1e-9 * max(1, abs(solid.volume))
        else {
            throw RoomWallVolumeError.solidVerificationFailed(wall: name)
        }
        return RoomArchitecturalWallVolume(
            wallID: wall.id,
            mesh: solid.mesh,
            slotMaterialIDs: [wall.leftFaceMaterialID, wall.rightFaceMaterialID, wall.leftFaceMaterialID]
        )
    }

    /// Checks each opening against its host and against the others, then returns its cut in the
    /// wall's plan. Openings are ordered by identifier so the result never depends on input order.
    private static func validatedCuts(
        _ openings: [RoomWallOpening],
        wall: RoomArchitecturalWall,
        placement: RoomWallPlacement
    ) throws -> [RoomWallVolumeCut] {
        let name = wall.id.rawValue
        let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance
        let ordered = openings.sorted { $0.id < $1.id }
        for opening in ordered {
            let values = [
                opening.startOffsetMeters, opening.widthMeters, opening.sillHeightMeters,
                opening.headHeightMeters, opening.ledgeDepthMeters
            ]
            guard values.allSatisfy(\.isFinite) else {
                throw RoomWallVolumeError.nonFiniteValue(wall: name, path: "opening[\(opening.id.rawValue)]")
            }
        }

        // Extents of each opening in the wall's elevation, for the overlap and touch checks.
        var elevations: [(id: String, u0: Double, u1: Double, h0: Double, h1: Double)] = []
        for opening in ordered {
            let id = opening.id.rawValue
            guard opening.hostWallID == wall.id else {
                throw RoomWallVolumeError.openingHostMismatch(wall: name, opening: id)
            }
            guard opening.widthMeters > tolerance,
                  opening.headHeightMeters > opening.sillHeightMeters + tolerance
            else {
                throw RoomWallVolumeError.degenerateOpening(wall: name, opening: id)
            }
            let start = opening.startOffsetMeters
            let end = start + opening.widthMeters
            guard start >= -tolerance, end <= placement.length + tolerance else {
                throw RoomWallVolumeError.openingOutsideHost(wall: name, opening: id)
            }
            guard opening.sillHeightMeters >= 0,
                  opening.headHeightMeters <= placement.height + tolerance
            else {
                throw RoomWallVolumeError.openingOutsideHeight(wall: name, opening: id)
            }
            guard opening.ledgeDepthMeters >= 0 else {
                throw RoomWallVolumeError.openingDepthInvalid(wall: name, opening: id)
            }
            elevations.append((id, start, end, opening.sillHeightMeters, min(opening.headHeightMeters, placement.height)))
        }

        for first in elevations.indices {
            for second in elevations.indices where second > first {
                let a = elevations[first]
                let b = elevations[second]
                let overlapU = min(a.u1, b.u1) - max(a.u0, b.u0)
                let overlapH = min(a.h1, b.h1) - max(a.h0, b.h0)
                if overlapU > tolerance, overlapH > tolerance {
                    throw RoomWallVolumeError.openingsOverlap(wall: name, first: a.id, second: b.id)
                }
                // Two openings that meet at a single point pinch the surface, so they are rejected.
                // Shared jambs and shared sills meet along a line and stay valid.
                if overlapU >= -tolerance, overlapH >= -tolerance, overlapU <= tolerance, overlapH <= tolerance {
                    throw RoomWallVolumeError.openingsTouchAtCorner(wall: name, first: a.id, second: b.id)
                }
            }
        }
        return ordered.map { RoomWallVoid.ownCut($0, in: placement) }
    }
}

/// The solid one hosted opening removes from its host wall. Its eight corners are stored exactly, as (u, v, h) in the host's
/// frame, so the cut in any wall is the exact convex plan outline of those corners in that wall.
struct RoomWallVoid {
    typealias Exact = RoomClearanceExactArithmetic

    /// One corner of the box in the host's frame, with exact coordinates.
    struct Corner {
        let u: Exact.Expansion
        let v: Exact.Expansion
        let h: Exact.Expansion
    }

    let opening: RoomWallOpening
    let hostID: RoomArchitecturalIdentifier
    /// The host's frame, in which the corners are stored.
    let host: RoomWallPlacement
    let corners: [Corner]

    init(opening: RoomWallOpening, host: RoomWallPlacement) throws {
        let values = [
            opening.startOffsetMeters, opening.widthMeters, opening.sillHeightMeters, opening.headHeightMeters
        ]
        guard values.allSatisfy(\.isFinite) else {
            throw RoomWallVolumeError.nonFiniteValue(
                wall: opening.hostWallID.rawValue,
                path: "opening[\(opening.id.rawValue)]"
            )
        }
        self.opening = opening
        hostID = opening.hostWallID
        self.host = host
        let start = Exact.expansion(opening.startOffsetMeters)
        let end = Exact.sum(start, Exact.expansion(opening.widthMeters))
        let sides = [Exact.expansion(-host.halfThickness), Exact.expansion(host.halfThickness)]
        let levels = [Exact.expansion(opening.sillHeightMeters), Exact.expansion(opening.headHeightMeters)]
        var corners: [Corner] = []
        for u in [start, end] {
            for v in sides {
                for h in levels {
                    corners.append(Corner(u: u, v: v, h: h))
                }
            }
        }
        self.corners = corners
    }

    /// The cut this void makes in `placement`'s wall: its exact plan outline and its exact height range.
    func cut(in placement: RoomWallPlacement) -> RoomWallVolumeCut {
        let local = corners.map { localPoint($0, in: placement) }
        let heights = local.map(\.height)
        return RoomWallVolumeCut(
            name: opening.id.rawValue,
            plan: RoomWallExactSign.convexHull(local.map(\.plan)),
            h0: heights.min { RoomWallExactSign.compare($0, $1) < 0 } ?? [],
            h1: heights.max { RoomWallExactSign.compare($0, $1) < 0 } ?? []
        )
    }

    /// The exact plan point and height of a host corner in the frame of `placement`. The host maps a corner to the world as
    /// `origin + along * u + left * v + up * h`, and the placement maps the world back. Both maps are exact.
    private func localPoint(
        _ corner: Corner,
        in placement: RoomWallPlacement
    ) -> (plan: RoomWallExactPoint, height: Exact.Expansion) {
        func e(_ value: Double) -> Exact.Expansion {
            Exact.expansion(value)
        }
        let worldX = Exact.sum(
            Exact.sum(e(host.origin.x), Exact.product(e(host.along.x), corner.u)),
            Exact.product(e(host.left.x), corner.v)
        )
        let worldZ = Exact.sum(
            Exact.sum(e(host.origin.z), Exact.product(e(host.along.z), corner.u)),
            Exact.product(e(host.left.z), corner.v)
        )
        let worldY = Exact.sum(e(host.origin.y), corner.h)
        let dx = Exact.difference(worldX, e(placement.origin.x))
        let dz = Exact.difference(worldZ, e(placement.origin.z))
        // The exact inverse of the placement's frame matrix `[along left]`, by Cramer's rule. The determinant rides as the
        // homogeneous w, so no quotient is taken and the map inverts the host's exact map for any stored frame.
        let ax = e(placement.along.x)
        let az = e(placement.along.z)
        let lx = e(placement.left.x)
        let lz = e(placement.left.z)
        let determinant = Exact.difference(Exact.product(ax, lz), Exact.product(lx, az))
        let along = Exact.difference(Exact.product(lz, dx), Exact.product(lx, dz))
        let across = Exact.difference(Exact.product(ax, dz), Exact.product(az, dx))
        return (RoomWallExactPoint(x: along, z: across, w: determinant), Exact.difference(worldY, e(placement.origin.y)))
    }

    /// The cut of an own opening in its host's frame: the full thickness between sill and head.
    static func ownCut(_ opening: RoomWallOpening, in placement: RoomWallPlacement) -> RoomWallVolumeCut {
        let start = Exact.expansion(opening.startOffsetMeters)
        let end = Exact.sum(start, Exact.expansion(opening.widthMeters))
        let half = placement.halfThickness
        return RoomWallVolumeCut(
            name: opening.id.rawValue,
            plan: [
                RoomWallExactPoint(x: start, z: Exact.expansion(-half)),
                RoomWallExactPoint(x: end, z: Exact.expansion(-half)),
                RoomWallExactPoint(x: end, z: Exact.expansion(half)),
                RoomWallExactPoint(x: start, z: Exact.expansion(half))
            ],
            h0: Exact.expansion(opening.sillHeightMeters),
            h1: Exact.expansion(min(opening.headHeightMeters, placement.height))
        )
    }
}
