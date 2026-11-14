import Foundation
import XCTest
@testable import RoomScanCore

/// Route-anchored circle families checked against brute-force minima.
///
/// Each row is a random anchor between a circle and an edge, or between two circles, with its exact minimum
/// chord length. The expected lengths come from an independent mpmath oracle at 60 digits. That oracle scans
/// every chord through the anchor directly, by ray and circle intersection, and refines each minimum by
/// golden-section search. It uses no stationary polynomial, so these rows test the algebraic enumeration
/// against a separate method. Rows that are not finite (no chord through the anchor) are excluded.
final class RoomClearanceCircleFamilyTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint
    private typealias Geometry = RoomClearanceGeometry

    /// A rounding allowance for the exact minimum: the family is built in double-double roots, and each length
    /// is a double-precision distance of about one meter, so the computed minimum is far inside this bound.
    private static let accuracy = 1e-12

    private let edgeRows: [(anchor: Point, circle: (center: Point, radius: Double), edge: (Point, Point), expected: Double)] = [
        (anchor: Point(x: 0.231531, z: 0.414062), circle: (Point(x: 0.986375, z: 0.895407), 0.257141), edge: (Point(x: -0.64792, z: -0.373544), Point(x: -0.163375, z: 0.395084)), expected: 1.2334505124714383),
        (anchor: Point(x: -0.000308, z: 0.187099), circle: (Point(x: -1.102954, z: 0.342163), 0.366638), edge: (Point(x: 1.371984, z: 0.056259), Point(x: 0.278793, z: 0.0908)), expected: 1.0897917897857505),
        (anchor: Point(x: -0.483257, z: 0.313704), circle: (Point(x: 0.624306, z: 0.558182), 0.115084), edge: (Point(x: -1.82905, z: 0.152223), Point(x: -1.486054, z: 0.386183)), expected: 2.453094811650424),
        (anchor: Point(x: -0.145857, z: 0.1652), circle: (Point(x: -0.241608, z: 0.383038), 0.578717), edge: (Point(x: 0.710425, z: -0.171599), Point(x: 0.497712, z: -0.51767)), expected: 1.6428734214609138),
        (anchor: Point(x: 0.366682, z: 0.319822), circle: (Point(x: 0.678324, z: 0.656948), 0.12417), edge: (Point(x: 0.081459, z: -0.141037), Point(x: -1.059301, z: -0.073714)), expected: 0.9041284686014592),
        (anchor: Point(x: 0.046902, z: -0.367276), circle: (Point(x: 0.351096, z: 0.159901), 0.064035), edge: (Point(x: 0.752255, z: -1.497144), Point(x: -0.339041, z: -0.918862)), expected: 1.213090688731906),
        (anchor: Point(x: 0.168244, z: -0.14186), circle: (Point(x: 0.646608, z: 0.13385), 0.187464), edge: (Point(x: -0.5737, z: -0.925325), Point(x: -0.341514, z: -0.589354)), expected: 1.0667426843401195),
        (anchor: Point(x: 0.462121, z: 0.197365), circle: (Point(x: 1.202951, z: -0.25586), 0.495159), edge: (Point(x: 0.34899, z: 0.363327), Point(x: 0.257093, z: 0.450913)), expected: 0.6493483577086043),
        (anchor: Point(x: -0.112583, z: 0.388678), circle: (Point(x: -0.37889, z: 1.224457), 0.49816), edge: (Point(x: 0.42638, z: -0.326184), Point(x: 0.163136, z: -0.510824)), expected: 1.291733311609449),
        (anchor: Point(x: 0.29894, z: -0.200625), circle: (Point(x: 0.073364, z: -0.363915), 0.624299), edge: (Point(x: 1.7034, z: 0.167785), Point(x: 0.872858, z: 0.048963)), expected: 1.519252453119536),
        (anchor: Point(x: 0.358986, z: -0.404682), circle: (Point(x: -0.021178, z: -0.5261), 0.23077), edge: (Point(x: 0.581822, z: -0.167264), Point(x: 1.36234, z: 0.188633)), expected: 0.5494934912227268),
        (anchor: Point(x: 0.068959, z: -0.357394), circle: (Point(x: 1.224227, z: -0.399284), 0.198651), edge: (Point(x: -1.063014, z: -0.108567), Point(x: -0.982364, z: -0.445388)), expected: 2.0333087987556295),
        (anchor: Point(x: 0.391517, z: -0.247098), circle: (Point(x: 0.88141, z: -1.076418), 0.353708), edge: (Point(x: 0.175042, z: 0.281793), Point(x: 0.171463, z: 0.872449)), expected: 1.1994188532396532),
        (anchor: Point(x: -0.198632, z: 0.099352), circle: (Point(x: -1.113251, z: -0.173981), 0.108907), edge: (Point(x: 1.0758, z: 0.580057), Point(x: 0.105343, z: 0.106517)), expected: 1.3838780205778738),
        (anchor: Point(x: -0.267226, z: -0.314172), circle: (Point(x: 0.103047, z: -0.569528), 0.114147), edge: (Point(x: -0.94568, z: 0.319382), Point(x: -0.589747, z: 0.847723)), expected: 1.2801049725386633),
        (anchor: Point(x: -0.441488, z: 0.152885), circle: (Point(x: -1.530818, z: 0.400986), 0.281955), edge: (Point(x: 0.464422, z: 0.122867), Point(x: 0.021082, z: 0.069296)), expected: 1.3087414910156063),
        (anchor: Point(x: -0.246384, z: -0.178276), circle: (Point(x: -1.080673, z: 0.287449), 0.248638), edge: (Point(x: 0.988323, z: -0.847903), Point(x: 0.315178, z: -1.361041)), expected: 2.0648252024763463),
    ]

    private let circleRows: [(anchor: Point, first: (center: Point, radius: Double), second: (center: Point, radius: Double), expected: Double)] = [
        (anchor: Point(x: 0.051788, z: -0.35363), first: (Point(x: 0.134614, z: -0.665295), 0.162497), second: (Point(x: -0.261336, z: 0.69417), 0.466453), expected: 0.7872420948418442),
        (anchor: Point(x: -0.342739, z: -0.314627), first: (Point(x: 0.74039, z: -0.735045), 0.269908), second: (Point(x: -0.791926, z: -0.240407), 0.308968), expected: 1.042749086828917),
        (anchor: Point(x: -0.278919, z: 0.211089), first: (Point(x: -0.03851, z: -0.734606), 0.168585), second: (Point(x: -0.496532, z: 0.698669), 0.204925), expected: 1.1472274099293363),
        (anchor: Point(x: 0.122596, z: -0.029807), first: (Point(x: 0.819065, z: -0.303316), 0.234465), second: (Point(x: -0.721247, z: -0.052202), 0.163823), expected: 1.3114503959084172),
        (anchor: Point(x: -0.406425, z: 0.219191), first: (Point(x: -0.659729, z: -0.471187), 0.257649), second: (Point(x: -0.155386, z: 1.025209), 0.253062), expected: 1.069875219544778),
        (anchor: Point(x: 0.189296, z: 0.02718), first: (Point(x: 0.280059, z: 0.001099), 0.446404), second: (Point(x: -0.286916, z: 0.309953), 0.130455), expected: 0.960259757606991),
        (anchor: Point(x: 0.159475, z: -0.394851), first: (Point(x: -0.621931, z: 0.333719), 0.389469), second: (Point(x: 0.437575, z: -0.729982), 0.286616), expected: 0.8294354775462225),
    ]

    /// Every chord from the family is genuine, and the shortest one is the oracle's minimum. Each candidate's
    /// first endpoint is on the circle, its second endpoint is on the edge, and the anchor lies between them.
    func testEdgeFamilyMinimumMatchesOracleForEveryRow() throws {
        for (index, row) in edgeRows.enumerated() {
            let candidates = RoomClearanceCircleAnchor.edgeCandidates(anchor: row.anchor, circle: row.circle, edge: row.edge)
            let lengths = candidates.map { Geometry.distance($0.0, $0.1) }
            let shortest = try XCTUnwrap(lengths.min(), "row \(index) has no candidate")
            XCTAssertEqual(shortest, row.expected, accuracy: Self.accuracy, "row \(index) minimum")
            for length in lengths {
                XCTAssertGreaterThanOrEqual(length, row.expected - Self.accuracy, "row \(index) has a chord below the minimum")
            }
            let best = try XCTUnwrap(candidates.min { Geometry.distance($0.0, $0.1) < Geometry.distance($1.0, $1.1) })
            XCTAssertEqual(Geometry.distance(best.0, row.circle.center), row.circle.radius, accuracy: Self.accuracy, "row \(index) circle end")
            let onEdge = Geometry.closestPointOnSegment(best.1, row.edge.0, row.edge.1)
            XCTAssertEqual(Geometry.distance(best.1, onEdge), 0, accuracy: Self.accuracy, "row \(index) edge end")
            assertAnchorBetween(row.anchor, best.0, best.1, row: index)
        }
    }

    /// The same check for two circles. Each candidate's first endpoint is on the first circle, its second on the second.
    func testCircleFamilyMinimumMatchesOracleForEveryRow() throws {
        for (index, row) in circleRows.enumerated() {
            let candidates = RoomClearanceCircleAnchor.circleCandidates(anchor: row.anchor, first: row.first, second: row.second)
            let lengths = candidates.map { Geometry.distance($0.0, $0.1) }
            let shortest = try XCTUnwrap(lengths.min(), "row \(index) has no candidate")
            XCTAssertEqual(shortest, row.expected, accuracy: Self.accuracy, "row \(index) minimum")
            for length in lengths {
                XCTAssertGreaterThanOrEqual(length, row.expected - Self.accuracy, "row \(index) has a chord below the minimum")
            }
            let best = try XCTUnwrap(candidates.min { Geometry.distance($0.0, $0.1) < Geometry.distance($1.0, $1.1) })
            XCTAssertEqual(Geometry.distance(best.0, row.first.center), row.first.radius, accuracy: Self.accuracy, "row \(index) first end")
            XCTAssertEqual(Geometry.distance(best.1, row.second.center), row.second.radius, accuracy: Self.accuracy, "row \(index) second end")
            assertAnchorBetween(row.anchor, best.0, best.1, row: index)
        }
    }

    /// A tangent chord is a zero of the discriminant, a breakpoint of the family. The unit circle, the anchor (3, 0),
    /// and the tangent point T = (1/3, 2 sqrt(2)/3) give the tangent line through the anchor. The vertical edge at
    /// x = 17/3 crosses that line at E = (17/3, -2 sqrt(2)/3), and the anchor is the midpoint of T and E.
    func testTangentChordThroughAnchorIsACandidate() {
        let root2 = 2.0.squareRoot()
        let anchor = Point(x: 3, z: 0)
        let circle = (center: Point(x: 0, z: 0), radius: 1.0)
        let tangent = Point(x: 1.0 / 3.0, z: 2 * root2 / 3)
        let crossing = Point(x: 17.0 / 3.0, z: -2 * root2 / 3)
        let candidates = RoomClearanceCircleAnchor.edgeCandidates(
            anchor: anchor,
            circle: circle,
            edge: (Point(x: 17.0 / 3.0, z: -2), Point(x: 17.0 / 3.0, z: 2))
        )

        let tangentChord = candidates.first {
            Geometry.distance($0.0, tangent) < Self.accuracy && Geometry.distance($0.1, crossing) < Self.accuracy
        }
        XCTAssertNotNil(tangentChord, "no candidate touches the circle at the tangent point, got \(candidates)")
        if let tangentChord {
            XCTAssertEqual(Geometry.distance(tangentChord.0, tangentChord.1), 2 * Geometry.distance(anchor, tangent), accuracy: Self.accuracy)
            assertAnchorBetween(anchor, tangentChord.0, tangentChord.1, row: -1)
        }
    }

    /// The anchor lies strictly between the two endpoints: they are on one line through it, on opposite sides.
    private func assertAnchorBetween(_ anchor: Point, _ first: Point, _ second: Point, row: Int) {
        let toFirst = Geometry.subtract(first, anchor)
        let toSecond = Geometry.subtract(second, anchor)
        XCTAssertEqual(Geometry.cross(toFirst, toSecond), 0, accuracy: 1e-12, "row \(row) is not collinear with the anchor")
        XCTAssertLessThan(Geometry.dot(toFirst, toSecond), 0, "row \(row) does not put the anchor between its ends")
    }
}
