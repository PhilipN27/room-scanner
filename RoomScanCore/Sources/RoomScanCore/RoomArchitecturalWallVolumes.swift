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
    /// An opening on another wall reaches this wall, but the two walls are neither perpendicular nor
    /// parallel, so the opening's void is not an axis-aligned box in this wall's frame.
    case openingIntersectsObliqueWall(wall: String, opening: String)
    case wallConsumedByOpenings(wall: String)
    case solidVerificationFailed(wall: String)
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
/// A wall is a box from its start node to its end node, between its base and base plus height. Each
/// opening removes the full thickness of wall over its width, between its sill and head, and the
/// reveals that line the cut have the wall thickness. A miter end at a node shared by two or more
/// walls extends by half the thickness, the rule the clearance model uses. An opening also removes
/// any part of a neighboring wall that its void reaches, so no wall volume fills a declared opening.
/// Two walls at a right angle overlap in their corner square, and other corners keep the clearance
/// model's approximation.
public enum RoomArchitecturalWallVolumes {
    /// One volume per wall in scene order. An invalid wall or opening fails the whole call.
    public static func volumes(for scene: RoomArchitecturalScene) throws -> [RoomArchitecturalWallVolume] {
        let positions = Dictionary(
            scene.floorNodes.map { ($0.id, $0.position) },
            uniquingKeysWith: { first, _ in first }
        )
        var degree: [RoomArchitecturalIdentifier: Int] = [:]
        for wall in scene.walls {
            degree[wall.startNodeID, default: 0] += 1
            degree[wall.endNodeID, default: 0] += 1
        }

        // Every wall and opening is checked before the first solid is built.
        var hosts: [(wall: RoomArchitecturalWall, placement: RoomWallPlacement)] = []
        for wall in scene.walls {
            guard let start = positions[wall.startNodeID], let end = positions[wall.endNodeID] else {
                throw RoomWallVolumeError.missingFloorNode(wall: wall.id.rawValue)
            }
            let halfThickness = wall.thicknessMeters / 2
            let placement = try RoomWallPlacement(
                wall: wall,
                start: start,
                end: end,
                startExtension: joinExtension(
                    wall.startJoin,
                    node: wall.startNodeID,
                    degree: degree,
                    halfThickness: halfThickness
                ),
                endExtension: joinExtension(
                    wall.endJoin,
                    node: wall.endNodeID,
                    degree: degree,
                    halfThickness: halfThickness
                )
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
                voids: voids
            )
        }
    }

    /// The extra length a wall end gains at a node. Only a miter join at a node shared by two or more
    /// walls extends, by half the thickness.
    static func joinExtension(
        _ join: RoomArchitecturalWallJoin,
        node: RoomArchitecturalIdentifier,
        degree: [RoomArchitecturalIdentifier: Int],
        halfThickness: Double
    ) -> Double {
        join == .miter && (degree[node] ?? 0) >= 2 ? halfThickness : 0
    }

    /// One closed wall solid from its nodes, its miter extensions, its own openings, and the voids
    /// that openings on other walls cut into it.
    static func volume(
        wall: RoomArchitecturalWall,
        start: RoomArchitecturalPlanPoint,
        end: RoomArchitecturalPlanPoint,
        openings: [RoomWallOpening],
        startExtension: Double,
        endExtension: Double,
        voids: [RoomWallVoid] = []
    ) throws -> RoomArchitecturalWallVolume {
        let placement = try RoomWallPlacement(
            wall: wall,
            start: start,
            end: end,
            startExtension: startExtension,
            endExtension: endExtension
        )
        return try volume(wall: wall, placement: placement, openings: openings, voids: voids)
    }

    private static func volume(
        wall: RoomArchitecturalWall,
        placement: RoomWallPlacement,
        openings: [RoomWallOpening],
        voids: [RoomWallVoid]
    ) throws -> RoomArchitecturalWallVolume {
        let name = wall.id.rawValue
        let ownCuts = try validatedCuts(openings, wall: wall, placement: placement)
        let neighborCuts = try cuts(
            from: voids.filter { $0.hostID != wall.id },
            in: placement,
            wallName: name
        )
        let solid = try RoomArchitecturalWallLattice(name: name, placement: placement)
            .build(cuts: ownCuts + neighborCuts)

        // The grid volume is the expectation: the mesh must enclose exactly the cells that remain.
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

    /// Checks each opening against its host and against the others, then measures it on the wall's
    /// elevation. Openings are ordered by identifier so the result never depends on input order.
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

        var cuts: [RoomWallVolumeCut] = []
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
            cuts.append(
                RoomWallVolumeCut(
                    name: id,
                    u0: max(start, 0),
                    u1: min(end, placement.length),
                    v0: -placement.halfThickness,
                    v1: placement.halfThickness,
                    h0: opening.sillHeightMeters,
                    h1: min(opening.headHeightMeters, placement.height)
                )
            )
        }

        for first in cuts.indices {
            for second in cuts.indices where second > first {
                let a = cuts[first]
                let b = cuts[second]
                let horizontal = a.u0 < b.u1 - tolerance && b.u0 < a.u1 - tolerance
                let vertical = a.h0 < b.h1 - tolerance && b.h0 < a.h1 - tolerance
                if horizontal && vertical {
                    throw RoomWallVolumeError.openingsOverlap(wall: name, first: a.name, second: b.name)
                }
            }
        }
        return cuts
    }

    /// The cuts that openings on other walls make in this wall. A void counts only where it overlaps
    /// this wall's box with a positive measure. A void that is not an axis-aligned box in this wall's
    /// frame cannot be cut from it, so it fails the call.
    private static func cuts(
        from voids: [RoomWallVoid],
        in placement: RoomWallPlacement,
        wallName: String
    ) throws -> [RoomWallVolumeCut] {
        let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance
        var cuts: [RoomWallVolumeCut] = []
        for wallVoid in voids.sorted(by: { $0.opening.id < $1.opening.id }) {
            let local = wallVoid.corners.map { placement.local($0) }
            let (u0, u1) = bounds(local.map(\.x))
            let (v0, v1) = bounds(local.map(\.y))
            let (h0, h1) = bounds(local.map(\.z))
            let overlaps = u1 > placement.uLower + tolerance && u0 < placement.uUpper - tolerance
                && v1 > -placement.halfThickness + tolerance && v0 < placement.halfThickness - tolerance
                && h1 > tolerance && h0 < placement.height - tolerance
            guard overlaps else { continue }

            let lows = [u0, v0, h0]
            let highs = [u1, v1, h1]
            let isBox = local.allSatisfy { corner in
                let coordinates = [corner.x, corner.y, corner.z]
                return (0..<3).allSatisfy { axis in
                    abs(coordinates[axis] - lows[axis]) <= 1e-9 || abs(coordinates[axis] - highs[axis]) <= 1e-9
                }
            }
            guard isBox else {
                throw RoomWallVolumeError.openingIntersectsObliqueWall(
                    wall: wallName,
                    opening: wallVoid.opening.id.rawValue
                )
            }
            cuts.append(
                RoomWallVolumeCut(
                    name: wallVoid.opening.id.rawValue,
                    u0: u0,
                    u1: u1,
                    v0: v0,
                    v1: v1,
                    h0: h0,
                    h1: h1
                )
            )
        }
        return cuts
    }

    /// The smallest and largest value in a non-empty list.
    private static func bounds(_ values: [Double]) -> (Double, Double) {
        values.reduce((Double.infinity, -Double.infinity)) { (min($0.0, $1), max($0.1, $1)) }
    }
}

/// The world-space box one hosted opening removes from its host wall, given by its eight corners.
struct RoomWallVoid {
    let opening: RoomWallOpening
    let hostID: RoomArchitecturalIdentifier
    let corners: [SIMD3<Double>]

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
        let us = [opening.startOffsetMeters, opening.startOffsetMeters + opening.widthMeters]
        let vs = [-host.halfThickness, host.halfThickness]
        let hs = [opening.sillHeightMeters, opening.headHeightMeters]
        var corners: [SIMD3<Double>] = []
        for u in us {
            for v in vs {
                for h in hs {
                    corners.append(host.point(u: u, v: v, h: h))
                }
            }
        }
        self.corners = corners
    }
}

/// A wall's frame. The origin is its start node at the base elevation, `along` runs from the start
/// node to the end node, and `left` is the normal on the left of that walk. Openings, and the voids
/// that neighbors cut into a wall, are measured in this frame.
struct RoomWallPlacement {
    let origin: SIMD3<Double>
    let along: SIMD3<Double>
    let left: SIMD3<Double>
    /// Centerline length between the two nodes.
    let length: Double
    let height: Double
    let halfThickness: Double
    /// Lower and upper distances along the centerline, measured from the start node. Miter
    /// extensions move the ends past the nodes.
    let uLower: Double
    let uUpper: Double

    init(
        wall: RoomArchitecturalWall,
        start: RoomArchitecturalPlanPoint,
        end: RoomArchitecturalPlanPoint,
        startExtension: Double,
        endExtension: Double
    ) throws {
        let name = wall.id.rawValue
        let scalars = [
            start.x, start.z, end.x, end.z, wall.baseElevationMeters, wall.heightMeters,
            wall.thicknessMeters, startExtension, endExtension
        ]
        guard scalars.allSatisfy(\.isFinite) else {
            throw RoomWallVolumeError.nonFiniteValue(wall: name, path: "wall")
        }
        let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance
        let dx = end.x - start.x
        let dz = end.z - start.z
        let centerlineLength = (dx * dx + dz * dz).squareRoot()
        guard centerlineLength > tolerance, wall.heightMeters > tolerance, wall.thicknessMeters > tolerance,
              startExtension >= 0, endExtension >= 0
        else {
            throw RoomWallVolumeError.degenerateWall(wall: name)
        }
        origin = SIMD3<Double>(start.x, wall.baseElevationMeters, start.z)
        along = SIMD3<Double>(dx / centerlineLength, 0, dz / centerlineLength)
        left = SIMD3<Double>(-dz / centerlineLength, 0, dx / centerlineLength)
        length = centerlineLength
        height = wall.heightMeters
        halfThickness = wall.thicknessMeters / 2
        uLower = -startExtension
        uUpper = centerlineLength + endExtension
    }

    /// The world point at `u` along the centerline, `v` across it toward the left face, and `h`
    /// above the base.
    func point(u: Double, v: Double, h: Double) -> SIMD3<Double> {
        origin + along * u + left * v + SIMD3<Double>(0, 1, 0) * h
    }

    /// The wall coordinates of a world point: along, across, and height above the base.
    func local(_ world: SIMD3<Double>) -> SIMD3<Double> {
        let offset = world - origin
        return SIMD3<Double>((offset * along).sum(), (offset * left).sum(), world.y - origin.y)
    }
}
