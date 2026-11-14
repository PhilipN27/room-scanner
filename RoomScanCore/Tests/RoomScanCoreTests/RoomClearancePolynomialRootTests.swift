import Foundation
import XCTest
@testable import RoomScanCore

/// Root isolation for the stationary polynomials of the circle families, in double-double arithmetic.
///
/// A sign change finds every simple root. An even-multiplicity root, such as the double root of a squared
/// stationary polynomial or a tangency, changes no sign, so `candidateRoots` also returns the real roots of each
/// derivative. Those extra points are candidate parameters only. Every candidate is rebuilt from the geometry,
/// so the contract under test is that every true root in the interval is included. These tests fail when the
/// derivative step is removed or the arithmetic loses a low-order term.
final class RoomClearancePolynomialRootTests: XCTestCase {
    typealias Number = RoomClearanceDoubleDouble
    typealias Polynomial = RoomClearancePolynomialRoots.Polynomial

    /// The product of linear factors (u - root) with leading coefficient one, in ascending order.
    private func product(_ roots: [Double]) -> Polynomial {
        roots.reduce([Number(1)]) { current, root in
            RoomClearancePolynomialRoots.multiply(current, [Number(-root), Number(1)])
        }
    }

    private func assertIncludes(_ roots: [Double], _ expected: Double, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(
            roots.contains { abs($0 - expected) < 1e-12 },
            "root \(expected) is missing from \(roots)",
            file: file,
            line: line
        )
    }

    func testSimpleRootsInTheIntervalAreIncluded() {
        let roots = RoomClearancePolynomialRoots.candidateRoots(product([0.25, 0.75, 2]), in: 0, 1)

        assertIncludes(roots, 0.25)
        assertIncludes(roots, 0.75)
        XCTAssertTrue(roots.allSatisfy { $0 >= 0 && $0 <= 1 }, "candidates must lie in the interval, got \(roots)")
    }

    /// A double root changes no sign. It is a root of the derivative, so it is a candidate.
    func testDoubleRootIsIncluded() {
        let roots = RoomClearancePolynomialRoots.candidateRoots(product([0.5, 0.5, 0.125]), in: 0, 1)

        assertIncludes(roots, 0.5)
        assertIncludes(roots, 0.125)
    }

    /// A double root at an irrational point. (u^2 - 2)^2 = u^4 - 4u^2 + 4 has a double root at sqrt(2). Its derivative
    /// root is found by bisection, which stops one double away from sqrt(2), where the polynomial keeps its sign.
    /// Only the derivative root keeps the double root, so this fails when the derivative step is removed.
    func testIrrationalDoubleRootIsIncluded() {
        let squared: Polynomial = [Number(4), Number(0), Number(-4), Number(0), Number(1)]
        let roots = RoomClearancePolynomialRoots.candidateRoots(squared, in: 0, 2)

        assertIncludes(roots, 2.0.squareRoot())
    }

    /// A tangency at the interval's end is included through the boundary knot.
    func testBoundaryDoubleRootIsIncluded() {
        let roots = RoomClearancePolynomialRoots.candidateRoots(product([1, 1, 0.5]), in: 0, 1)

        assertIncludes(roots, 1)
        assertIncludes(roots, 0.5)
    }

    /// Two real roots 1e-7 apart keep their order, and both are found.
    func testNearbyRootsAreSeparatedAndIncluded() {
        let close = 0.3352063395
        let other = close - 1e-7
        let roots = RoomClearancePolynomialRoots.candidateRoots(product([other, close]), in: 0, 1)

        XCTAssertTrue(roots.contains { abs($0 - other) < 1e-15 }, "missing \(other) in \(roots)")
        XCTAssertTrue(roots.contains { abs($0 - close) < 1e-15 }, "missing \(close) in \(roots)")
    }

    /// The sum 1e16 + 1 - 1e16 is 1 in double-double arithmetic, which double precision cannot keep.
    func testDoubleDoubleKeepsTheLowOrderTerm() {
        let sum = Number(1e16) + Number(1) - Number(1e16)

        XCTAssertEqual(sum.doubleValue, 1)
        XCTAssertFalse(sum.isZero)
    }

    /// The exact square of 1 + 2^-30 is 1 + 2^-29 + 2^-60. The low term 2^-60 is kept in the error part.
    func testDoubleDoubleProductKeepsItsRoundingError() {
        let a = 1 + 0x1p-30
        let remainder = Number(a) * Number(a) - Number(1 + 0x1p-29)

        XCTAssertEqual(remainder.doubleValue, 0x1p-60, accuracy: 0)
        XCTAssertFalse(remainder.isZero)
    }
}
