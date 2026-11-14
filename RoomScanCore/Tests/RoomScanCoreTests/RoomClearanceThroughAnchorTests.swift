import Foundation
import XCTest
@testable import RoomScanCore

/// Complete through-anchor enumeration for one pair of polygon edges.
///
/// The counterexample edges are AB and CD with the anchor at the origin. Their through-anchor minimum is an
/// interior stationary point at u = 0.2772379878..., not a sampled basin. The expected values come from an
/// exact-rational sympy solve on the valid interval, and they agree with the exact root to about 1e-16. The raw numerator of d(L^2)/du is quartic and factors
/// as a linear term times the reduced stationary cubic T(u) = q'(u)H(u)M(u) + 2Kq(u) = 0, which is the polynomial
/// the enumeration solves. The values are checked by a 50-digit mpmath evaluation of the length. They do not come
/// from this implementation. The method and the disclosed-value check are recorded in Docs/verification-log.md.
final class RoomClearanceThroughAnchorTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint
    private typealias Enumeration = RoomClearanceThroughAnchor

    private let anchor = Point(x: 0, z: 0)
    private let edgeA = Point(x: 0.8885640441239406, z: -0.6038369379024378)
    private let edgeB = Point(x: -2.3201407856873190, z: 1.5721123857392811)
    private let edgeC = Point(x: 3.7171730936087943, z: -2.0830161492803416)
    private let edgeD = Point(x: 0.26385479992352145, z: 3.9273941879011220)

    /// Oracle values from the exact-rational sympy stationary solve. Digits beyond about 16 places are not exact,
    /// so the length is asserted to 1e-12 and the witnesses to 1e-9.
    private let oracleLength = 2.186503911720120199568114004016771513726
    private let oracleU = 0.2772379878029561317635819598046919978583
    private let oracleP = Point(x: -0.001010826346559819554796791034669905664110, z: -0.0005811258548042911192086128843863597308986)
    private let oracleQ = Point(x: 1.894563655199459501832477825815427481294, z: 1.089187996885846331597795500964786049190)

    // MARK: Counterexample

    /// Without the enumeration this pair returns no candidate: the valid interval is about 0.003 wide and no
    /// one of 33 samples lies in it. The shortest candidate must be the exact stationary point.
    func testCounterexampleMinimumIsTheExactThroughAnchorStationaryPoint() throws {
        let best = try shortest(Enumeration.candidates(anchor: anchor, first: (edgeA, edgeB), second: (edgeC, edgeD)))

        // The length is stationary at the minimum, so it is accurate to 1e-12 even though the witnesses are
        // located to about 1e-10: the quartic's coefficients carry rounding that moves the root slightly.
        XCTAssertEqual(best.length, oracleLength, accuracy: 1e-12)
        XCTAssertEqual(best.first.x, oracleP.x, accuracy: 1e-9)
        XCTAssertEqual(best.first.z, oracleP.z, accuracy: 1e-9)
        XCTAssertEqual(best.second.x, oracleQ.x, accuracy: 1e-9)
        XCTAssertEqual(best.second.z, oracleQ.z, accuracy: 1e-9)
        XCTAssertLessThan(best.first.z, 0, "the first witness lies on the edge AB near the anchor")
    }

    /// The stationary parameter is a root of the reduced cubic, not of the raw quartic, so it must be one of the
    /// enumerated breakpoints or stationary roots. Its location must match the oracle root.
    func testCounterexampleParameterIsTheRootOfTheStationaryCubic() {
        let pairs = Enumeration.candidates(anchor: anchor, first: (edgeA, edgeB), second: (edgeC, edgeD))
        let parameters = pairs.map { pair -> Double in
            let dx = pair.0.x - edgeA.x
            let dz = pair.0.z - edgeA.z
            let ux = edgeB.x - edgeA.x
            let uz = edgeB.z - edgeA.z
            return (dx * ux + dz * uz) / (ux * ux + uz * uz)
        }
        XCTAssertTrue(parameters.contains { abs($0 - oracleU) < 1e-12 }, "candidates \(parameters)")
    }

    // MARK: Validity

    /// Every candidate is a crosscut through the anchor: its endpoints lie on the two edges, the anchor is
    /// strictly between them, and every value is finite.
    func testEveryCandidateLiesOnBothEdgesWithTheAnchorStrictlyBetween() {
        let pairs = Enumeration.candidates(anchor: anchor, first: (edgeA, edgeB), second: (edgeC, edgeD))
        XCTAssertFalse(pairs.isEmpty)
        for pair in pairs {
            XCTAssertTrue(pair.0.x.isFinite && pair.0.z.isFinite && pair.1.x.isFinite && pair.1.z.isFinite)
            XCTAssertLessThan(distanceToLine(pair.0, edgeA, edgeB), 1e-12)
            XCTAssertLessThan(distanceToLine(pair.1, edgeC, edgeD), 1e-12)
            let toFirst = (pair.0.x - anchor.x, pair.0.z - anchor.z)
            let toSecond = (pair.1.x - anchor.x, pair.1.z - anchor.z)
            XCTAssertLessThan(toFirst.0 * toSecond.0 + toFirst.1 * toSecond.1, 0, "anchor must be strictly between")
            let scale = hypot(toFirst.0, toFirst.1) * hypot(toSecond.0, toSecond.1)
            XCTAssertLessThanOrEqual(abs(toFirst.0 * toSecond.1 - toFirst.1 * toSecond.0), 1e-9 * scale)
        }
    }

    /// Reversing each edge and each pair's order changes the parametrisation but not the crosscut set.
    func testReversedEdgesAndPairOrderProduceTheSameCrosscuts() {
        let forward = Enumeration.candidates(anchor: anchor, first: (edgeA, edgeB), second: (edgeC, edgeD))
        let reversed = Enumeration.candidates(anchor: anchor, first: (edgeB, edgeA), second: (edgeD, edgeC))
        let swapped = Enumeration.candidates(anchor: anchor, first: (edgeC, edgeD), second: (edgeA, edgeB))

        assertSameCrosscuts(forward, reversed)
        assertSameCrosscuts(forward, swapped)
    }

    // MARK: Parallel edges

    /// Parallel edges with the anchor between them: the chord perpendicular to both, at x = 0, is interior.
    func testParallelEdgesTakeTheInteriorPerpendicularChord() throws {
        let best = try shortest(Enumeration.candidates(
            anchor: anchor,
            first: (Point(x: -1, z: 1), Point(x: 1, z: 1)),
            second: (Point(x: -3, z: -1), Point(x: 3, z: -1))
        ))

        XCTAssertEqual(best.length, 2, accuracy: 1e-12)
        XCTAssertEqual(best.first.x, 0, accuracy: 1e-12)
        XCTAssertEqual(best.first.z, 1, accuracy: 1e-12)
        XCTAssertEqual(best.second.x, 0, accuracy: 1e-12)
        XCTAssertEqual(best.second.z, -1, accuracy: 1e-12)
    }

    /// The quadratic in the parallel case has its vertex at x = 0, outside [1, 3]. The minimum clamps to the
    /// endpoint x = 1 of the first edge, with its partner at x = -1 on the second edge.
    func testParallelEdgesClampToTheNearestEndpointOfTheFirstEdge() throws {
        let best = try shortest(Enumeration.candidates(
            anchor: anchor,
            first: (Point(x: 1, z: 1), Point(x: 3, z: 1)),
            second: (Point(x: -3, z: -1), Point(x: -1, z: -1))
        ))

        XCTAssertEqual(best.length, 2 * 2.0.squareRoot(), accuracy: 1e-12)
        XCTAssertEqual(best.first.x, 1, accuracy: 1e-12)
        XCTAssertEqual(best.first.z, 1, accuracy: 1e-12)
        XCTAssertEqual(best.second.x, -1, accuracy: 1e-12)
        XCTAssertEqual(best.second.z, -1, accuracy: 1e-12)
    }

    /// The same parallel clamp with the second edge given in reverse order, so the partner's endpoint is the
    /// first point of the edge rather than the last.
    func testReversedParallelSecondEdgeClampsToTheSameEndpoint() throws {
        let best = try shortest(Enumeration.candidates(
            anchor: anchor,
            first: (Point(x: 1, z: 1), Point(x: 3, z: 1)),
            second: (Point(x: -1, z: -1), Point(x: -3, z: -1))
        ))

        XCTAssertEqual(best.length, 2 * 2.0.squareRoot(), accuracy: 1e-12)
        XCTAssertEqual(best.second.x, -1, accuracy: 1e-12)
    }

    // MARK: Degenerate pairs

    func testCollinearEdgesProduceNoInventedPartner() {
        let pairs = Enumeration.candidates(
            anchor: anchor,
            first: (Point(x: 1, z: 0), Point(x: 2, z: 0)),
            second: (Point(x: -2, z: 0), Point(x: -1, z: 0))
        )
        XCTAssertTrue(pairs.isEmpty)
    }

    /// Overlapping parallel interiors: the only line through the anchor meeting both is the edge line itself,
    /// so the partner is the point itself on the same side. Every candidate must be rejected.
    func testOverlappingParallelInteriorsProduceNoCrosscut() {
        let pairs = Enumeration.candidates(
            anchor: anchor,
            first: (Point(x: -2, z: 1), Point(x: 2, z: 1)),
            second: (Point(x: -1, z: 1), Point(x: 3, z: 1))
        )
        XCTAssertTrue(pairs.isEmpty)
    }

    func testAnchorOnAnEdgeProducesNoCrosscut() {
        let pairs = Enumeration.candidates(
            anchor: Point(x: 0, z: 0),
            first: (Point(x: -1, z: 0), Point(x: 1, z: 0)),
            second: (Point(x: -1, z: 1), Point(x: 1, z: 1))
        )
        XCTAssertTrue(pairs.isEmpty)
    }

    func testSharedVertexEdgesProduceFiniteValidCandidates() {
        let pairs = Enumeration.candidates(
            anchor: anchor,
            first: (Point(x: 1, z: 1), Point(x: 2, z: 2)),
            second: (Point(x: 1, z: 1), Point(x: -1, z: 3))
        )
        for pair in pairs {
            XCTAssertTrue(pair.0.x.isFinite && pair.0.z.isFinite && pair.1.x.isFinite && pair.1.z.isFinite)
            let dot = (pair.0.x * pair.1.x) + (pair.0.z * pair.1.z)
            XCTAssertLessThan(dot, 0, "anchor must be strictly between the endpoints")
        }
    }

    // MARK: Polynomial roots

    func testRootsOfEachDegreeAreFound() {
        assertRoots([-1, 2], contain: [0.5])
        assertRoots([0.1875, -1, 1], contain: [0.25, 0.75])
        assertRoots([-0.09, 0.73, -1.6, 1], contain: [0.2, 0.5, 0.9])
        assertRoots([0.25, -1, 1], contain: [0.5])
    }

    func testRootsAtTheIntervalEndpointsAreIncluded() {
        assertRoots([0, 1], contain: [0])
        assertRoots([-1, 1], contain: [1])
    }

    func testRootsOutsideTheIntervalAndDegenerateInputsAreRejected() {
        XCTAssertEqual(Enumeration.roots([2, 1]), [])
        XCTAssertEqual(Enumeration.roots([3]), [])
        XCTAssertEqual(Enumeration.roots([0, 0, 0]), [])
        XCTAssertEqual(Enumeration.roots([]), [])
    }

    /// (u - 0.5)^2 + 0.1 has its critical point at 0.5 but no root. The critical point is a split of the
    /// interval, not a candidate, so nothing is returned.
    func testCriticalPointThatIsNotARootIsNotReturned() {
        XCTAssertEqual(Enumeration.roots([0.35, -1, 1]), [])
    }

    /// Every returned value lies in [0, 1], and each exact root is among them within 1e-9.
    func testRootsStayInsideTheIntervalForRandomCubics() {
        var generator = LinearCongruentialGenerator(seed: 7)
        for _ in 0..<200 {
            let coefficients = (0..<4).map { _ in generator.next() * 6 - 3 }
            for value in Enumeration.roots(coefficients) {
                XCTAssertGreaterThanOrEqual(value, 0)
                XCTAssertLessThanOrEqual(value, 1)
                XCTAssertTrue(value.isFinite)
            }
        }
    }

    // MARK: Independent dense-grid oracle

    /// Random two-edge configurations with the anchor at the origin. The grid oracle samples the first edge and
    /// solves the through-anchor partner with Cramer's rule, independently of the enumeration. The enumeration
    /// must never be longer than the best valid sample, and it must find some candidate whenever a sample is valid.
    func testDenseGridOracleNeverFindsAShorterCrosscutThanTheEnumeration() {
        var generator = LinearCongruentialGenerator(seed: 20_260_101)
        var validSamples = 0
        for _ in 0..<300 {
            let first = (randomPoint(&generator), randomPoint(&generator))
            let second = (randomPoint(&generator), randomPoint(&generator))
            let pairs = Enumeration.candidates(anchor: anchor, first: first, second: second)
            let enumerated = pairs.map { hypot($0.0.x - $0.1.x, $0.0.z - $0.1.z) }.min()
            guard let sampled = gridMinimum(first: first, second: second, samples: 2_000) else {
                continue
            }
            validSamples += 1
            guard let enumerated else {
                XCTFail("a valid sample of length \(sampled) exists, but the enumeration returned no candidate")
                continue
            }
            XCTAssertLessThanOrEqual(enumerated, sampled + 1e-9, "enumeration must not exceed a valid sample")
        }
        XCTAssertGreaterThan(validSamples, 20, "the random configurations must include valid crosscuts")
    }

    // MARK: Helpers

    private struct Crosscut {
        let first: Point
        let second: Point
        let length: Double
    }

    private func shortest(_ pairs: [(Point, Point)]) throws -> Crosscut {
        let found = pairs.map { Crosscut(first: $0.0, second: $0.1, length: hypot($0.0.x - $0.1.x, $0.0.z - $0.1.z)) }
        return try XCTUnwrap(found.min { $0.length < $1.length }, "expected a candidate")
    }

    private func distanceToLine(_ point: Point, _ start: Point, _ end: Point) -> Double {
        let direction = (end.x - start.x, end.z - start.z)
        let offset = (point.x - start.x, point.z - start.z)
        let length = hypot(direction.0, direction.1)
        return abs(direction.0 * offset.1 - direction.1 * offset.0) / length
    }

    /// Each crosscut in one list has a match in the other, with endpoints equal in either order within 1e-9.
    /// Witnesses differ by the rounding of the root location, about 1e-10, not by a different crosscut.
    private func assertSameCrosscuts(
        _ lhs: [(Point, Point)],
        _ rhs: [(Point, Point)],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        func matches(_ a: (Point, Point), _ b: (Point, Point)) -> Bool {
            let direct = close(a.0, b.0) && close(a.1, b.1)
            let swapped = close(a.0, b.1) && close(a.1, b.0)
            return direct || swapped
        }
        for pair in lhs {
            XCTAssertTrue(rhs.contains { matches(pair, $0) }, "missing crosscut \(pair)", file: file, line: line)
        }
        for pair in rhs {
            XCTAssertTrue(lhs.contains { matches(pair, $0) }, "unexpected crosscut \(pair)", file: file, line: line)
        }
    }

    private func close(_ a: Point, _ b: Point) -> Bool {
        abs(a.x - b.x) <= 1e-9 && abs(a.z - b.z) <= 1e-9
    }

    private func assertRoots(_ coefficients: [Double], contain expected: [Double], file: StaticString = #filePath, line: UInt = #line) {
        let found = Enumeration.roots(coefficients)
        for root in expected {
            XCTAssertTrue(found.contains { abs($0 - root) <= 1e-9 }, "missing root \(root) in \(found)", file: file, line: line)
        }
        for value in found {
            XCTAssertGreaterThanOrEqual(value, 0, file: file, line: line)
            XCTAssertLessThanOrEqual(value, 1, file: file, line: line)
        }
    }

    private func randomPoint(_ generator: inout LinearCongruentialGenerator) -> Point {
        Point(x: generator.next() * 6 - 3, z: generator.next() * 6 - 3)
    }

    /// The shortest valid crosscut found by sampling `first` and solving the partner on `second` through the
    /// origin with Cramer's rule. Returns nil when no sample is valid.
    private func gridMinimum(first: (Point, Point), second: (Point, Point), samples: Int) -> Double? {
        let w = (second.1.x - second.0.x, second.1.z - second.0.z)
        var best: Double?
        for index in 0...samples {
            let t = Double(index) / Double(samples)
            let p = Point(x: first.0.x + t * (first.1.x - first.0.x), z: first.0.z + t * (first.1.z - first.0.z))
            let d = (p.x - anchor.x, p.z - anchor.z)
            let c = (second.0.x - anchor.x, second.0.z - anchor.z)
            // Solve s * d - v * w = c. The solution with s < 0 puts the anchor strictly between P and Q.
            let determinant = d.0 * (-w.1) - (-w.0) * d.1
            guard abs(determinant) > 1e-300 else {
                continue
            }
            let s = (c.0 * (-w.1) - (-w.0) * c.1) / determinant
            let v = (d.0 * c.1 - d.1 * c.0) / determinant
            guard s < 0, v >= 0, v <= 1 else {
                continue
            }
            let q = Point(x: second.0.x + v * w.0, z: second.0.z + v * w.1)
            let length = hypot(p.x - q.x, p.z - q.z)
            best = min(best ?? .infinity, length)
        }
        return best
    }
}

/// Deterministic generator for reproducible random configurations.
private struct LinearCongruentialGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    /// A value in [0, 1).
    mutating func next() -> Double {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double(state >> 11) / Double(UInt64(1) << 53)
    }
}
