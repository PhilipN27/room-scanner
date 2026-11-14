import Foundation
import XCTest
@testable import RoomScanCore

/// Focused controls for the exact free-chord topology that decides constructive closure-limit witnesses.
///
/// Each control states its expected answer from the geometry alone. The orientation controls compare the certified
/// predicate with an integer oracle that uses 128-bit products, so they do not depend on the code under test.
final class RoomClearanceConstructiveTopologyTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint
    private typealias Exact = RoomClearanceExactPoint
    private typealias Predicates = RoomClearanceExactPredicates
    private typealias Topology = RoomClearanceConstructiveTopology
    private typealias Geometry = RoomClearanceGeometry

    private let unitSquare = [
        RouteSceneSupport.point(0, 0),
        RouteSceneSupport.point(1, 0),
        RouteSceneSupport.point(1, 1),
        RouteSceneSupport.point(0, 1)
    ]

    private func p(_ x: Double, _ z: Double) -> Exact {
        Exact(RouteSceneSupport.point(x, z))
    }

    private func polygon(_ corners: [Point], _ name: String) throws -> RoomClearanceShape {
        let owner = RoomClearanceObstructionID(kind: .floorHole, identifier: try RouteSceneSupport.identifier(name))
        return .polygon(corners: corners, edgeOwners: Array(repeating: owner, count: corners.count), owner: owner)
    }

    private func circle(center: Point, radius: Double, _ name: String) throws -> RoomClearanceShape {
        let owner = RoomClearanceObstructionID(kind: .column, identifier: try RouteSceneSupport.identifier(name))
        return .circle(center: center, radius: radius, owner: owner)
    }

    private func isFree(_ first: Exact, _ second: Exact, _ shapes: [RoomClearanceShape]) -> Bool {
        Topology.isFreeChord(first, second, shapes: shapes, isInRoom: { _ in true })
    }

    // MARK: Polygon departure

    func testOutwardDepartureFromShallowEdgeInteriorIsFreeAndInwardIsNot() throws {
        // The edge runs from (0, 0) to (2, 1e-12). Its exact midpoint (1, 5e-13) lies on the line with no rounding.
        let edge = [RouteSceneSupport.point(0, 0), RouteSceneSupport.point(2, 1e-12), RouteSceneSupport.point(2, 1), RouteSceneSupport.point(0, 1)]
        let shapes = [try polygon(edge, "shallow")]
        let onEdge = Exact.along(edge[0], edge[1], 0.5)
        XCTAssertEqual(Predicates.orientation(Exact(edge[0]), Exact(edge[1]), onEdge), 0, "witness must lie exactly on its edge")

        XCTAssertTrue(isFree(onEdge, p(1, -1), shapes), "outward departure below a shallow edge is free")
        XCTAssertTrue(isFree(onEdge, Exact(RouteSceneSupport.point(1, -1e-13)), shapes), "sub-ulp outward departure is free")
        XCTAssertFalse(isFree(onEdge, p(1, 0.5), shapes), "inward departure above a shallow edge is rejected")
    }

    func testWedgeVertexDepartureIsFreeOnlyOutward() throws {
        let shapes = [try polygon(unitSquare, "square")]
        XCTAssertTrue(isFree(p(1, 1), p(2, 2), shapes), "a chord leaving the corner away from the square is free")
        XCTAssertTrue(isFree(p(1, 1), p(0.5, 1.5), shapes), "a chord leaving the corner upward is free")
        XCTAssertFalse(isFree(p(1, 1), p(0, 0), shapes), "a chord entering the square from its corner is rejected")
        XCTAssertFalse(isFree(p(1, 0), p(0.5, 0.5), shapes), "inward departure from a corner is rejected")
    }

    func testCollinearDepartureFromAVertexIsFreeWhenItDoesNotOverlapAnEdge() throws {
        let shapes = [try polygon(unitSquare, "square")]
        XCTAssertTrue(isFree(p(1, 0), p(2, 0), shapes), "a collinear departure past the corner touches nothing")
        XCTAssertFalse(isFree(p(1, 0), p(0.5, 0), shapes), "a departure along the incident edge overlaps it")
    }

    // MARK: Contacts and crossings

    func testImmediateCrossingBeyondANonBoundaryEndpointIsRejected() throws {
        let shapes = [try polygon(unitSquare, "square")]
        XCTAssertFalse(isFree(p(1.5, 0.5), p(-0.5, 0.5), shapes), "both endpoints are outside, but the chord crosses the square")
        XCTAssertTrue(isFree(p(1.5, 0.5), p(1.5, 2), shapes), "a chord that misses the square is free")
    }

    func testOpenInteriorTangencyAtANonEndpointVertexIsRejected() throws {
        let shapes = [try polygon(unitSquare, "square")]
        XCTAssertFalse(isFree(p(0.5, 1.5), p(1.5, 0.5), shapes), "the chord touches the corner (1, 1) at its midpoint")
        XCTAssertTrue(isFree(p(0.5, 1.5), p(1.5, 1.5), shapes), "a chord above the corner is free")
    }

    func testOpenSegmentCollinearOverlapWithAnEdgeIsRejected() throws {
        let shapes = [try polygon(unitSquare, "square")]
        XCTAssertFalse(isFree(p(0.5, 0), p(1.5, 0), shapes), "the chord runs along the bottom edge for positive length")
        // Both endpoints lie off the edge and its midpoint lies beyond it, so only the collinear overlap test rejects it.
        XCTAssertFalse(isFree(p(-10, 0), p(2, 0), shapes), "the chord contains the whole bottom edge")
    }

    func testOppositeEndpointOnlyContactIsFree() throws {
        let shapes = [try polygon(unitSquare, "square")]
        // The chord meets the square only at its far endpoint, the corner (1, 1), and departs outward there.
        XCTAssertTrue(isFree(p(2, 2), p(1, 1), shapes))
    }

    func testLaterCrossingOfAnotherEdgeIsRejected() throws {
        let right = RouteSceneSupport.point(3, 0)
        let second = [right, RouteSceneSupport.point(4, 0), RouteSceneSupport.point(4, 1), RouteSceneSupport.point(3, 1)]
        let shapes = [try polygon(unitSquare, "first"), try polygon(second, "second")]
        XCTAssertFalse(isFree(p(-1, 0.5), p(5, 0.5), shapes), "the chord crosses the first square and then the second")
        XCTAssertFalse(isFree(p(1.5, 0.5), p(5, 0.5), shapes), "the chord crosses only the second square, later on")
        XCTAssertTrue(isFree(p(1.5, 2), p(2.5, 2), shapes), "a chord between the squares is free")
    }

    // MARK: Circles

    func testCircleDepartureIsFreeOutwardAndRejectedInward() throws {
        let shapes = [try circle(center: Point(x: 0, z: 0), radius: 1, "round")]
        XCTAssertTrue(isFree(p(1, 0), p(2, 0), shapes), "outward departure from the circle is free")
        XCTAssertFalse(isFree(p(1, 0), p(-1, 0), shapes), "a diameter departs inward at its first endpoint")
        XCTAssertFalse(isFree(p(1, 0), p(0, 0), shapes), "a chord ending at the center enters the disk")
    }

    func testTangentDepartureFromACircleIsFreeAtSecondOrder() throws {
        let shapes = [try circle(center: Point(x: 0, z: 0), radius: 1, "round")]
        // The tangent at (1, 0) runs up to (1, 0.5), outside the circle. The open chord touches the circle only at
        // its endpoint, so it is free. Endpoints closer than the length tolerance are not used here: two such
        // points form a secant under the tolerance model.
        XCTAssertTrue(isFree(p(1, 0), p(1, 0.5), shapes), "a tangent departure leaves the disk at second order")
        XCTAssertTrue(isFree(p(1, 0), p(1, -0.5), shapes), "the opposite tangent departure is free too")
    }

    func testTangentChordThroughACircleTouchingItsInteriorIsRejected() throws {
        let shapes = [try circle(center: Point(x: 0, z: 0), radius: 1, "round")]
        XCTAssertFalse(isFree(p(1, -1), p(1, 1), shapes), "the tangent touches the circle at (1, 0), inside the chord")
    }

    // MARK: Exactness

    /// An integer oracle for the sign of `bx * cz - bz * cx`. Coordinates are `m * 2^-53` with `m` in `[2^52, 2^53)`,
    /// so each product is an exact 106-bit integer. Its 128-bit form decides the sign without rounding.
    private func exactSign(_ bx: UInt64, _ bz: UInt64, _ cx: UInt64, _ cz: UInt64) -> Int {
        let left = bx.multipliedFullWidth(by: cz)
        let right = bz.multipliedFullWidth(by: cx)
        if left.high != right.high {
            return left.high > right.high ? 1 : -1
        }
        if left.low != right.low {
            return left.low > right.low ? 1 : -1
        }
        return 0
    }

    private func coordinate(_ m: UInt64) -> Double {
        Double(m) * 0x1p-53
    }

    func testOrientationMatchesTheIntegerOracleOnNearDegenerateTriples() {
        var random = RoomClearanceRouteRandom(seed: 20_261_114)
        func mantissa() -> UInt64 {
            (random.next() >> 11) | (1 << 52)
        }
        var roundedWrong = 0
        let origin = Exact(RouteSceneSupport.point(0, 0))
        for _ in 0..<4000 {
            let bx = mantissa()
            let bz = mantissa()
            let cx = mantissa()
            // Put c nearly on the line through the origin and b, then move it by up to three units in the last place.
            let nearZ = (Double(bz) * Double(cx) / Double(bx)).rounded()
            let perturbation = Double(random.index(below: 7) - 3)
            let cz = UInt64(min(max(nearZ + perturbation, Double(1 << 52)), Double((1 << 53) - 1)))

            let expected = exactSign(bx, bz, cx, cz)
            let b = RouteSceneSupport.point(coordinate(bx), coordinate(bz))
            let c = RouteSceneSupport.point(coordinate(cx), coordinate(cz))
            XCTAssertEqual(Predicates.orientation(origin, Exact(b), Exact(c)), expected, "b=(\(bx),\(bz)) c=(\(cx),\(cz))")

            let rounded = coordinate(bx) * coordinate(cz) - coordinate(bz) * coordinate(cx)
            let roundedSign = rounded > 0 ? 1 : (rounded < 0 ? -1 : 0)
            if roundedSign != expected {
                roundedWrong += 1
            }
        }
        XCTAssertGreaterThan(roundedWrong, 0, "the sample must contain cases that rounded doubles get wrong")
    }

    func testAlongPointsStayExactlyOnTheirEdgeLine() {
        var random = RoomClearanceRouteRandom(seed: 20_261_114)
        var roundedOffLine = 0
        for _ in 0..<2000 {
            let start = RouteSceneSupport.point(random.uniform(-3, 3), random.uniform(-3, 3))
            let end = RouteSceneSupport.point(random.uniform(-3, 3), random.uniform(-3, 3))
            let t = random.unit()
            let witness = Exact.along(start, end, t)
            XCTAssertEqual(Predicates.orientation(Exact(start), Exact(end), witness), 0, "t=\(t)")

            let rounded = Geometry.add(start, Geometry.scale(Geometry.subtract(end, start), t))
            if Predicates.orientation(Exact(start), Exact(end), Exact(rounded)) != 0 {
                roundedOffLine += 1
            }
        }
        XCTAssertGreaterThan(roundedOffLine, 0, "rounded interpolation must leave the line for some samples")
    }
}
