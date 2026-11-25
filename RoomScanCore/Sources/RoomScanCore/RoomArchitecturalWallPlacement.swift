import Foundation

/// Where one end of a wall is cut, in the wall's `(u, v)` plane. `u` runs along the centerline from
/// the start node, and `v` runs across the thickness toward the left face. The end is the line
/// `u = offset + slope * v`. A square end has slope 0 at its node. A miter end is the plane through its
/// node, so `slope` is the lean of that plane across the wall.
struct RoomWallEndCut: Equatable {
    let offset: Double
    let slope: Double

    func u(atV v: Double) -> Double {
        offset + slope * v
    }
}

/// A wall's frame and plan outline. The origin is its start node at the base elevation, `along` runs
/// from the start node to the end node, and `left` is the normal on the left of that walk. Openings are
/// measured in this frame, and the wall outline is the strip between the two end cuts.
struct RoomWallPlacement {
    let origin: SIMD3<Double>
    let along: SIMD3<Double>
    let left: SIMD3<Double>
    /// Centerline length between the two nodes.
    let length: Double
    let height: Double
    let halfThickness: Double
    let startCut: RoomWallEndCut
    let endCut: RoomWallEndCut

    /// Square ends moved outward by the given extensions. Used where the outline is a plain box.
    init(
        wall: RoomArchitecturalWall,
        start: RoomArchitecturalPlanPoint,
        end: RoomArchitecturalPlanPoint,
        startExtension: Double,
        endExtension: Double
    ) throws {
        let centerline = ((end.x - start.x) * (end.x - start.x) + (end.z - start.z) * (end.z - start.z)).squareRoot()
        try self.init(
            wall: wall,
            start: start,
            end: end,
            startCut: RoomWallEndCut(offset: -startExtension, slope: 0),
            endCut: RoomWallEndCut(offset: centerline + endExtension, slope: 0)
        )
    }

    /// A wall between two nodes. A nil cut is the square end at that node.
    init(
        wall: RoomArchitecturalWall,
        start: RoomArchitecturalPlanPoint,
        end: RoomArchitecturalPlanPoint,
        startCut: RoomWallEndCut? = nil,
        endCut: RoomWallEndCut? = nil
    ) throws {
        let name = wall.id.rawValue
        let scalars = [
            start.x, start.z, end.x, end.z, wall.baseElevationMeters, wall.heightMeters,
            wall.thicknessMeters
        ]
        guard scalars.allSatisfy(\.isFinite) else {
            throw RoomWallVolumeError.nonFiniteValue(wall: name, path: "wall")
        }
        let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance
        let dx = end.x - start.x
        let dz = end.z - start.z
        let centerlineLength = (dx * dx + dz * dz).squareRoot()
        guard centerlineLength > tolerance, wall.heightMeters > tolerance, wall.thicknessMeters > tolerance else {
            throw RoomWallVolumeError.degenerateWall(wall: name)
        }
        let startOutline = startCut ?? RoomWallEndCut(offset: 0, slope: 0)
        let endOutline = endCut ?? RoomWallEndCut(offset: centerlineLength, slope: 0)
        let cutValues = [startOutline.offset, startOutline.slope, endOutline.offset, endOutline.slope]
        guard cutValues.allSatisfy(\.isFinite) else {
            throw RoomWallVolumeError.nonFiniteValue(wall: name, path: "endCut")
        }

        origin = SIMD3<Double>(start.x, wall.baseElevationMeters, start.z)
        along = SIMD3<Double>(dx / centerlineLength, 0, dz / centerlineLength)
        // The left normal of (dx, dz) is (-dz, dx), the convention Core uses for wall sides.
        left = SIMD3<Double>(-dz / centerlineLength, 0, dx / centerlineLength)
        length = centerlineLength
        height = wall.heightMeters
        halfThickness = wall.thicknessMeters / 2
        self.startCut = startOutline
        self.endCut = endOutline
        for v in [-halfThickness, halfThickness] {
            guard self.endCut.u(atV: v) - self.startCut.u(atV: v) > tolerance else {
                throw RoomWallVolumeError.degenerateWall(wall: name)
            }
        }
    }

    /// The world point at `u` along the centerline, `v` across it toward the left face, and `h`
    /// above the base.
    func point(u: Double, v: Double, h: Double) -> SIMD3<Double> {
        origin + along * u + left * v + SIMD3<Double>(0, 1, 0) * h
    }

    /// The wall coordinates of a world point: along, across, and height above the base. This is the inverse of `point` for
    /// the stored frame. Along and across are the exact Cramer quotients of `[along left]`, each rounded once, so the map is
    /// the correctly rounded inverse. A transpose would only be an inverse for orthonormal axes, and the stored axes are rounded.
    func local(_ world: SIMD3<Double>) -> SIMD3<Double> {
        typealias Exact = RoomClearanceExactArithmetic
        func exact(_ value: Double) -> Exact.Expansion {
            Exact.expansion(value)
        }
        let dx = Exact.difference(exact(world.x), exact(origin.x))
        let dz = Exact.difference(exact(world.z), exact(origin.z))
        let determinant = Exact.difference(Exact.product(exact(along.x), exact(left.z)), Exact.product(exact(left.x), exact(along.z)))
        let u = Exact.difference(Exact.product(dx, exact(left.z)), Exact.product(exact(left.x), dz))
        let v = Exact.difference(Exact.product(exact(along.x), dz), Exact.product(exact(along.z), dx))
        return SIMD3<Double>(
            RoomWallExactSign.roundedQuotient(u, determinant),
            RoomWallExactSign.roundedQuotient(v, determinant),
            world.y - origin.y
        )
    }
}
