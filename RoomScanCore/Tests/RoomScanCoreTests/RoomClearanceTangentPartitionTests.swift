import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-027 and VAL-CORE-029: exact convex partitions at tangent contacts.
///
/// Every expected area is a closed form written in this file, not a value copied from the partition code.
/// The lens and circular-segment forms are the standard two-circle and single-chord formulas. Tangent
/// configurations are built from exact geometry and checked at the seam of the arc parameter as well.
final class RoomClearanceTangentPartitionTests: XCTestCase {
    private typealias Geometry = RoomClearanceGeometry
    private typealias Bound = RoomClearanceGeometry.ConvexBound
    private typealias Sector = RoomClearanceGeometry.SweptSector
    typealias Support = RoomClearanceTestSupport

    private let areaAccuracy = 1e-12
    private let diagonal = 1 / 2.0.squareRoot()

    private func point(_ x: Double, _ z: Double) -> RoomArchitecturalPlanPoint {
        RoomArchitecturalPlanPoint(x: x, z: z)
    }

    /// The exact 45 degree bisector of the unit quarter sector at the origin.
    private var bisector: RoomArchitecturalPlanPoint {
        point(diagonal, diagonal)
    }

    private func scaled(_ p: RoomArchitecturalPlanPoint, _ factor: Double) -> RoomArchitecturalPlanPoint {
        point(p.x * factor, p.z * factor)
    }

    private func rotated(_ p: RoomArchitecturalPlanPoint, by angle: Double) -> RoomArchitecturalPlanPoint {
        point(p.x * cos(angle) - p.z * sin(angle), p.x * sin(angle) + p.z * cos(angle))
    }

    /// The quarter sector at the origin, closed along +x and open along +z.
    private func unitQuarter(radius: Double = 1) -> Sector {
        Sector(hinge: point(0, 0), closed: point(1, 0), open: point(0, 1), radius: radius)
    }

    private func rotated(_ sector: Sector, by angle: Double) -> Sector {
        Sector(
            hinge: rotated(sector.hinge, by: angle),
            closed: rotated(sector.closed, by: angle),
            open: rotated(sector.open, by: angle),
            radius: sector.radius
        )
    }

    /// Rotations that move a tangent point through every quadrant and onto the arc seam at angle zero.
    private var seamRotations: [Double] {
        [0, Double.pi / 4, Double.pi / 2, Double.pi, 3 * Double.pi / 2, 2 * Double.pi - 1e-13, 1e-13]
    }

    // MARK: Circle and line tangency

    func testExternalCircleTangencyHasNoPositiveArea() {
        for angle in seamRotations {
            let first = point(0, 0)
            let second = rotated(point(2, 0), by: angle)
            let area = Geometry.convexIntersectionArea([
                .disk(center: first, radius: 1),
                .disk(center: second, radius: 1)
            ])
            XCTAssertEqual(area, 0, accuracy: areaAccuracy, "external circles at rotation \(angle)")
        }
    }

    func testInternalCircleTangencyKeepsTheContainedDiskAtEverySeam() {
        // The unit disk touches the inside of the radius-2 disk at one point, so the unit disk is contained.
        for angle in seamRotations {
            let outer = Bound.disk(center: point(0, 0), radius: 2)
            let inner = Bound.disk(center: rotated(point(1, 0), by: angle), radius: 1)
            XCTAssertEqual(Geometry.convexIntersectionArea([outer, inner]), Double.pi, accuracy: areaAccuracy, "rotation \(angle)")
            XCTAssertEqual(Geometry.convexIntersectionArea([inner, outer]), Double.pi, accuracy: areaAccuracy, "reversed, rotation \(angle)")

            // A half-plane tangent to both circles at the same point adds a duplicate breakpoint, not area.
            let contact = Bound.halfPlane(origin: rotated(point(2, 0), by: angle), normal: rotated(point(-1, 0), by: angle))
            XCTAssertEqual(
                Geometry.convexIntersectionArea([outer, inner, contact]),
                Double.pi,
                accuracy: areaAccuracy,
                "shared contact, rotation \(angle)"
            )
        }
    }

    func testLineTangencyContributesOneBreakpointOnEachSide() {
        let upper = Bound.halfPlane(origin: point(0, 0), normal: point(0, 1))
        let lower = Bound.halfPlane(origin: point(0, 0), normal: point(0, -1))
        for angle in seamRotations {
            let rotatedUpper = Bound.halfPlane(origin: point(0, 0), normal: rotated(point(0, 1), by: angle))
            let rotatedLower = Bound.halfPlane(origin: point(0, 0), normal: rotated(point(0, -1), by: angle))
            let inside = Bound.disk(center: rotated(point(0, 1), by: angle), radius: 1)
            let outside = Bound.disk(center: rotated(point(0, -1), by: angle), radius: 1)
            XCTAssertEqual(Geometry.convexIntersectionArea([inside, rotatedUpper]), Double.pi, accuracy: areaAccuracy, "inside tangent, rotation \(angle)")
            XCTAssertEqual(Geometry.convexIntersectionArea([outside, rotatedUpper]), 0, accuracy: areaAccuracy, "outside tangent, rotation \(angle)")
            XCTAssertEqual(Geometry.convexIntersectionArea([inside, rotatedLower]), 0, accuracy: areaAccuracy, "inside disk, outside half-plane, rotation \(angle)")
        }
        XCTAssertEqual(Geometry.convexIntersectionArea([.disk(center: point(0, 1), radius: 1), upper]), Double.pi, accuracy: areaAccuracy)
        XCTAssertEqual(Geometry.convexIntersectionArea([.disk(center: point(0, -1), radius: 1), upper]), 0, accuracy: areaAccuracy)
        XCTAssertEqual(Geometry.convexIntersectionArea([.disk(center: point(0, 1), radius: 1), lower]), 0, accuracy: areaAccuracy)

        // The tangent point (0, 0) is also where the line x = 0 crosses the circle. The left half disk is pi / 2.
        let left = Bound.halfPlane(origin: point(0, 0), normal: point(-1, 0))
        XCTAssertEqual(
            Geometry.convexIntersectionArea([.disk(center: point(0, 1), radius: 1), upper, left]),
            Double.pi / 2,
            accuracy: areaAccuracy
        )
    }

    func testCornerContactDeduplicatesCoincidentBreakpoints() {
        // The disk touches z = 0 at (0.5, 0). A diagonal line passes through that same point and cuts a
        // 90 degree minor segment away. The duplicate breakpoint must not drop any piece of the loop.
        let radius = 0.1
        let center = point(0.5, radius)
        let floor = Bound.halfPlane(origin: point(0, 0), normal: point(0, 1))
        let diagonalLine = Bound.halfPlane(origin: point(0.5, 0), normal: point(-diagonal, diagonal))
        let segment = radius * radius / 2 * (Double.pi / 2 - 1)
        let expected = Double.pi * radius * radius - segment
        for angle in seamRotations {
            let rotatedCenter = rotated(center, by: angle)
            let rotatedFloor = Bound.halfPlane(origin: rotated(point(0, 0), by: angle), normal: rotated(point(0, 1), by: angle))
            let rotatedDiagonal = Bound.halfPlane(
                origin: rotated(point(0.5, 0), by: angle),
                normal: rotated(point(-diagonal, diagonal), by: angle)
            )
            let disk = Bound.disk(center: rotatedCenter, radius: radius)
            XCTAssertEqual(
                Geometry.convexIntersectionArea([disk, rotatedFloor, rotatedDiagonal]),
                expected,
                accuracy: areaAccuracy,
                "corner contact, rotation \(angle)"
            )
        }
        XCTAssertEqual(
            Geometry.convexIntersectionArea([.disk(center: center, radius: radius), floor, diagonalLine]),
            expected,
            accuracy: areaAccuracy
        )
    }

    // MARK: Arc tangency at the 45 degree bisector

    func testInteriorBisectorTangencyKeepsTheContainedDisk() {
        let radius = 0.2
        let disk = Bound.disk(center: scaled(bisector, 1 - radius), radius: radius)
        let sector = unitQuarter()
        XCTAssertEqual(Geometry.intrusionArea(of: sector, centeredAt: scaled(bisector, 1 - radius), radius: radius), Double.pi * radius * radius, accuracy: areaAccuracy)
        // The quarter hinged at the contact center with the same orientation lies inside the unit quarter.
        let contactQuarter = Sector(hinge: scaled(bisector, 1 - radius), closed: point(1, 0), open: point(0, 1), radius: radius)
        XCTAssertEqual(Geometry.overlapArea(sector, contactQuarter), Double.pi * radius * radius / 4, accuracy: areaAccuracy)
        XCTAssertEqual(Geometry.convexIntersectionArea(sector.bounds + [disk]), Double.pi * radius * radius, accuracy: areaAccuracy)
    }

    func testExteriorBisectorTangencyPassesWithZeroArea() {
        for radius in [0.05, 0.2] {
            let center = scaled(bisector, 1 + radius)
            XCTAssertEqual(
                Geometry.intrusionArea(of: unitQuarter(), centeredAt: center, radius: radius),
                0,
                accuracy: areaAccuracy,
                "radius \(radius)"
            )
        }
    }

    func testBisectorEpsilonDisplacementsMatchLensClosedForms() {
        let radius = 0.2
        let epsilon = 1e-4
        let sector = unitQuarter()

        // Moving the disk into the sweep by epsilon creates a lens, whose area is material.
        let inward = scaled(bisector, 1 + radius - epsilon)
        let inwardArea = Geometry.intrusionArea(of: sector, centeredAt: inward, radius: radius)
        XCTAssertEqual(inwardArea, Geometry.diskOverlapArea(sector.hinge, 1, inward, radius), accuracy: areaAccuracy)
        XCTAssertGreaterThan(inwardArea, 1e-7)

        // Moving it away by epsilon leaves no positive area.
        let outward = scaled(bisector, 1 + radius + epsilon)
        XCTAssertEqual(Geometry.intrusionArea(of: sector, centeredAt: outward, radius: radius), 0, accuracy: areaAccuracy)

        // An interior tangency moved outward by epsilon loses the cap that crosses the arc.
        let insideOut = scaled(bisector, 1 - radius + epsilon)
        let insideOutArea = Geometry.intrusionArea(of: sector, centeredAt: insideOut, radius: radius)
        XCTAssertEqual(insideOutArea, Geometry.diskOverlapArea(sector.hinge, 1, insideOut, radius), accuracy: areaAccuracy)
        XCTAssertLessThan(insideOutArea, Double.pi * radius * radius - 1e-7)

        // Moving an interior tangency further inside keeps the full contained disk.
        let deeper = scaled(bisector, 1 - radius - epsilon)
        XCTAssertEqual(Geometry.intrusionArea(of: sector, centeredAt: deeper, radius: radius), Double.pi * radius * radius, accuracy: areaAccuracy)
    }

    // MARK: Leaf-line tangency

    func testLeafLineTangencyMatchesCapClosedForms() {
        // Both leaf lines of the unit quarter: the closed leaf is z = 0 and the open leaf is x = 0.
        let radius = 0.1
        let epsilon = 1e-4
        let sector = unitQuarter()
        let cap = Support.circularSegmentArea(radius: radius, depth: radius - epsilon)
        let disk = Double.pi * radius * radius
        let cases: [(name: String, center: RoomArchitecturalPlanPoint, expected: Double)] = [
            ("closed leaf, interior tangency", point(0.5, radius), disk),
            ("closed leaf, exterior tangency", point(0.5, -radius), 0),
            ("closed leaf, interior moved out", point(0.5, radius - epsilon), disk - cap),
            ("closed leaf, exterior moved in", point(0.5, -radius + epsilon), cap),
            ("open leaf, interior tangency", point(radius, 0.5), disk),
            ("open leaf, exterior tangency", point(-radius, 0.5), 0),
            ("open leaf, interior moved out", point(radius - epsilon, 0.5), disk - cap),
            ("open leaf, exterior moved in", point(-radius + epsilon, 0.5), cap)
        ]
        for testCase in cases {
            XCTAssertEqual(
                Geometry.intrusionArea(of: sector, centeredAt: testCase.center, radius: radius),
                testCase.expected,
                accuracy: areaAccuracy,
                testCase.name
            )
        }
    }

    func testEpsilonIntrusionAboveAreaToleranceIsMeasuredAndSubToleranceIsNotClamped() {
        let radius = 0.1
        let sector = unitQuarter()

        // A displacement of 1e-8 m gives a positive area below areaTolerance. Geometry must return it unclamped.
        let tiny = Support.circularSegmentArea(radius: radius, depth: radius - 1e-8)
        let tinyArea = Geometry.intrusionArea(of: sector, centeredAt: point(0.5, -radius + 1e-8), radius: radius)
        XCTAssertGreaterThan(tinyArea, 0)
        XCTAssertLessThan(tinyArea, Geometry.areaTolerance)
        XCTAssertEqual(tinyArea, tiny, accuracy: 1e-14)

        // A displacement of 1e-6 m is material and must exceed areaTolerance.
        let material = Support.circularSegmentArea(radius: radius, depth: radius - 1e-6)
        let materialArea = Geometry.intrusionArea(of: sector, centeredAt: point(0.5, -radius + 1e-6), radius: radius)
        XCTAssertGreaterThan(materialArea, Geometry.areaTolerance)
        XCTAssertEqual(materialArea, material, accuracy: 1e-13)
    }

    // MARK: Sector pairs

    func testIdenticalSectorsReturnOneQuarterArea() {
        let quarter = unitQuarter()
        XCTAssertEqual(Geometry.overlapArea(quarter, quarter), Double.pi / 4, accuracy: areaAccuracy)
        XCTAssertEqual(Geometry.overlapArea(quarter, unitQuarter(radius: 1)), Double.pi / 4, accuracy: areaAccuracy)
        XCTAssertEqual(Geometry.overlapArea(unitQuarter(radius: 2), unitQuarter(radius: 2)), Double.pi, accuracy: areaAccuracy)
    }

    func testNestedAndSharedHingeSectorsMatchClosedForms() {
        let quarter = unitQuarter()
        // A smaller quarter with the same hinge and orientation lies entirely inside the larger one.
        let small = unitQuarter(radius: 0.5)
        XCTAssertEqual(Geometry.overlapArea(quarter, small), Double.pi * 0.25 / 4, accuracy: areaAccuracy)
        XCTAssertEqual(Geometry.overlapArea(small, quarter), Double.pi * 0.25 / 4, accuracy: areaAccuracy)

        // A larger sector whose hinge sits on the inward bisector touches the unit arc from inside at the bisector.
        // Its quarter contains the unit quarter, so the overlap is the whole unit quarter.
        let outer = Sector(hinge: scaled(bisector, -0.5), closed: point(1, 0), open: point(0, 1), radius: 1.5)
        XCTAssertEqual(Geometry.overlapArea(quarter, outer), Double.pi / 4, accuracy: areaAccuracy)
        XCTAssertEqual(Geometry.overlapArea(outer, quarter), Double.pi / 4, accuracy: areaAccuracy)
    }

    func testOppositeAndAdjacentQuartersAroundOneHingeHaveNoArea() {
        let quarter = unitQuarter()
        let opposite = Sector(hinge: point(0, 0), closed: point(-1, 0), open: point(0, -1), radius: 1)
        let adjacentUpperLeft = Sector(hinge: point(0, 0), closed: point(0, 1), open: point(-1, 0), radius: 1)
        let adjacentLowerRight = Sector(hinge: point(0, 0), closed: point(0, -1), open: point(1, 0), radius: 1)
        let largerOpposite = Sector(hinge: point(0, 0), closed: point(-1, 0), open: point(0, -1), radius: 2)
        XCTAssertEqual(Geometry.overlapArea(quarter, opposite), 0, accuracy: areaAccuracy)
        XCTAssertEqual(Geometry.overlapArea(opposite, quarter), 0, accuracy: areaAccuracy)
        XCTAssertEqual(Geometry.overlapArea(quarter, largerOpposite), 0, accuracy: areaAccuracy)
        XCTAssertEqual(Geometry.overlapArea(quarter, adjacentUpperLeft), 0, accuracy: areaAccuracy)
        XCTAssertEqual(Geometry.overlapArea(quarter, adjacentLowerRight), 0, accuracy: areaAccuracy)
    }

    func testOpposingSectorContactsMatchClosedForms() {
        let quarter = unitQuarter()
        // The second sector faces back at the first. Its arc touches the first arc externally at the bisector.
        func facingSector(hingeScale: Double) -> Sector {
            Sector(hinge: scaled(bisector, 2 * hingeScale), closed: point(-1, 0), open: point(0, -1), radius: 1)
        }
        XCTAssertEqual(Geometry.overlapArea(quarter, facingSector(hingeScale: 1)), 0, accuracy: areaAccuracy)

        // Moving the facing hinge in by epsilon creates a lens centered on the bisector.
        let epsilon = 1e-4
        let overlapping = facingSector(hingeScale: 1 - epsilon / 2)
        XCTAssertEqual(
            Geometry.overlapArea(quarter, overlapping),
            Geometry.diskOverlapArea(quarter.hinge, 1, overlapping.hinge, 1),
            accuracy: areaAccuracy
        )
        XCTAssertEqual(Geometry.overlapArea(quarter, facingSector(hingeScale: 1 + epsilon / 2)), 0, accuracy: areaAccuracy)

        // A small sector whose closed leaf tip touches the open leaf line of the unit quarter from inside.
        let inside = Sector(hinge: point(0.25, 0.5), closed: point(-1, 0), open: point(0, 1), radius: 0.25)
        XCTAssertEqual(Geometry.overlapArea(quarter, inside), Double.pi * 0.25 * 0.25 / 4, accuracy: areaAccuracy)

        // The same tip touching from outside leaves zero area. Moving it in by epsilon keeps half the cap,
        // because the upper quarter cuts the cap at its horizontal diameter.
        let outside = Sector(hinge: point(-0.25, 0.5), closed: point(1, 0), open: point(0, 1), radius: 0.25)
        XCTAssertEqual(Geometry.overlapArea(quarter, outside), 0, accuracy: areaAccuracy)
        let movedIn = Sector(hinge: point(-0.25 + epsilon, 0.5), closed: point(1, 0), open: point(0, 1), radius: 0.25)
        XCTAssertEqual(
            Geometry.overlapArea(quarter, movedIn),
            Support.circularSegmentArea(radius: 0.25, depth: 0.25 - epsilon) / 2,
            accuracy: areaAccuracy
        )
    }

    // MARK: Sixty inch turning circle

    func testSixtyInchTurningCircleGeometricMatrixMatchesClosedForms() {
        // A 60 inch turning circle against a 2 m sweep, so the circle fits wholly inside the quarter at each contact.
        let radius = RoomClearanceThresholds.turningSpaceDiameterMeters / 2
        let sweep = 2.0
        let epsilon = 1e-4
        let sector = Sector(hinge: point(0, 0), closed: point(1, 0), open: point(0, 1), radius: sweep)
        let disk = Double.pi * radius * radius
        let cap = Support.circularSegmentArea(radius: radius, depth: radius - epsilon)

        let arcInside = scaled(bisector, sweep - radius)
        XCTAssertEqual(Geometry.intrusionArea(of: sector, centeredAt: arcInside, radius: radius), disk, accuracy: areaAccuracy, "arc internal")
        let arcOutside = scaled(bisector, sweep + radius)
        XCTAssertEqual(Geometry.intrusionArea(of: sector, centeredAt: arcOutside, radius: radius), 0, accuracy: areaAccuracy, "arc external")
        let arcOutsideIn = scaled(bisector, sweep + radius - epsilon)
        XCTAssertEqual(
            Geometry.intrusionArea(of: sector, centeredAt: arcOutsideIn, radius: radius),
            Geometry.diskOverlapArea(sector.hinge, sweep, arcOutsideIn, radius),
            accuracy: areaAccuracy,
            "arc external moved in"
        )
        let arcInsideOut = scaled(bisector, sweep - radius + epsilon)
        XCTAssertEqual(
            Geometry.intrusionArea(of: sector, centeredAt: arcInsideOut, radius: radius),
            Geometry.diskOverlapArea(sector.hinge, sweep, arcInsideOut, radius),
            accuracy: areaAccuracy,
            "arc internal moved out"
        )

        let openInside = point(radius, 0.9)
        XCTAssertEqual(Geometry.intrusionArea(of: sector, centeredAt: openInside, radius: radius), disk, accuracy: areaAccuracy, "open leaf internal")
        let openOutside = point(-radius, 0.9)
        XCTAssertEqual(Geometry.intrusionArea(of: sector, centeredAt: openOutside, radius: radius), 0, accuracy: areaAccuracy, "open leaf external")
        XCTAssertEqual(
            Geometry.intrusionArea(of: sector, centeredAt: point(-radius + epsilon, 0.9), radius: radius),
            Support.circularSegmentArea(radius: radius, depth: radius - epsilon),
            accuracy: areaAccuracy,
            "open leaf external moved in"
        )
        XCTAssertEqual(
            Geometry.intrusionArea(of: sector, centeredAt: point(0.9, radius), radius: radius),
            disk,
            accuracy: areaAccuracy,
            "closed leaf internal"
        )
        XCTAssertEqual(Geometry.intrusionArea(of: sector, centeredAt: point(0.9, -radius), radius: radius), 0, accuracy: areaAccuracy, "closed leaf external")
        XCTAssertEqual(
            Geometry.intrusionArea(of: sector, centeredAt: point(0.9, -radius + epsilon), radius: radius),
            cap,
            accuracy: areaAccuracy,
            "closed leaf external moved in"
        )
    }
}
