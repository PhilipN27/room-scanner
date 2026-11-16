import Foundation
import XCTest
@testable import RoomScanCore

/// Accuracy controls for anchored candidates whose endpoints are computed by rounding.
///
/// A perpendicular or vertex-ray crossing of a polygon edge is computed in doubles, so its stored chord can differ from
/// the exact chord by rounding. The sweeps below place a computed crossing across the rounding window around a
/// threshold. Each exact sign comes from expansions on the stored doubles, independent of the engine's candidate
/// families. A valid crosscut shorter than a threshold proves that the clear width is below it, so the public route must
/// never report a measurement at or above that threshold.
///
/// The sweeps found no evaluated pass with an exactly shorter chord, on the tree before the provenance rule or after it.
/// The unit controls at the end pin that rule: an anchor alone never grants zero margin, and a chord whose endpoints are
/// both stored polygon corners is the only zero-margin candidate.
final class RoomClearanceAnchoredEndpointAccuracyTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint
    private typealias Exact = RoomClearanceExactArithmetic
    private typealias Expansion = Exact.Expansion

    /// An exact point `(x / d, z / d)` with expansion numerators and a nonzero expansion denominator.
    private struct Rational {
        let x: Expansion
        let z: Expansion
        let d: Expansion
    }

    private static let routeLine = 2.63
    private static let apexX = 1.5
    private static let shortStart = 1.5001
    private static let shortfall = 5e-10
    private static let heightStep = 2e-17
    private static let sweepRange = stride(from: -40, through: 40, by: 2)

    // MARK: Exact oracle

    private static func stored(_ point: Point) -> Rational {
        Rational(x: Exact.expansion(point.x), z: Exact.expansion(point.z), d: Exact.expansion(1))
    }

    /// The exact intersection of the line through `origin` with direction `(dx, dz)` and the edge `start`-`end`. The edge
    /// ends must lie strictly on opposite sides of the line. Its point is `(s end - e start) / (s - e)`, where `s` and `e`
    /// are the exact sides of the two ends, so it is the exact crossing `start + s / (s - e) (end - start)`.
    private static func intersection(
        origin: Point,
        dx: Expansion,
        dz: Expansion,
        start: Point,
        end: Point
    ) -> Rational? {
        func side(_ point: Point) -> Expansion {
            let px = Exact.difference(Exact.expansion(point.x), Exact.expansion(origin.x))
            let pz = Exact.difference(Exact.expansion(point.z), Exact.expansion(origin.z))
            return Exact.difference(Exact.product(dx, pz), Exact.product(dz, px))
        }
        let startSide = side(start)
        let endSide = side(end)
        guard Exact.sign(startSide) * Exact.sign(endSide) < 0 else {
            return nil
        }
        return Rational(
            x: Exact.difference(
                Exact.product(startSide, Exact.expansion(end.x)),
                Exact.product(endSide, Exact.expansion(start.x))
            ),
            z: Exact.difference(
                Exact.product(startSide, Exact.expansion(end.z)),
                Exact.product(endSide, Exact.expansion(start.z))
            ),
            d: Exact.difference(startSide, endSide)
        )
    }

    /// The exact sign of `|p - q|² - threshold²`, which is the sign of the chord's exact length minus the threshold. The
    /// difference of the points is `(p.x q.d - q.x p.d, ...) / (p.d q.d)`, and the squared denominator is positive.
    private static func chordSign(_ p: Rational, _ q: Rational, threshold: Double) -> Int {
        let dx = Exact.difference(Exact.product(p.x, q.d), Exact.product(q.x, p.d))
        let dz = Exact.difference(Exact.product(p.z, q.d), Exact.product(q.z, p.d))
        let scale = Exact.product(Exact.expansion(threshold), Exact.product(p.d, q.d))
        let squared = Exact.sum(Exact.product(dx, dx), Exact.product(dz, dz))
        return Exact.sign(Exact.difference(squared, Exact.product(scale, scale)))
    }

    private static func rotate(_ point: Point, about pivot: Point, by angle: Double) -> Point {
        let dx = point.x - pivot.x
        let dz = point.z - pivot.z
        return Point(
            x: pivot.x + cos(angle) * dx - sin(angle) * dz,
            z: pivot.z + sin(angle) * dx + cos(angle) * dz
        )
    }

    // MARK: Closed-form vertex-ray scene

    /// The short-route scene of the supporting-line sub-tolerance tests. Its block corner sees the leg start through the
    /// triangle edge, so the crosscut from the corner through the leg start is a vertex-ray hit on a polygon edge.
    private static func closedFormScene(
        inches: Double,
        height: Double,
        transform: (Point) -> Point
    ) throws -> RoomArchitecturalScene {
        let xr = 1.5 + (try RoomArchitecturalUnits.meters(fromInches: inches) - shortfall)
        let apexZ = routeLine + height
        let triangle = [
            Point(x: apexX, z: apexZ),
            Point(x: 1.09, z: apexZ - 0.41),
            Point(x: 1.09, z: apexZ + 0.41),
        ].map(transform)
        let block = [
            Point(x: xr, z: apexZ),
            Point(x: xr + 0.2, z: apexZ),
            Point(x: xr + 0.2, z: 3.3),
            Point(x: xr, z: 3.3),
        ].map(transform)
        return try RouteSceneSupport.scene(
            outline: RouteSceneSupport.rectangle(minX: 0, minZ: 0, maxX: 6, maxZ: 5.3),
            holes: [(name: "hole.triangle", corners: triangle), (name: "hole.block", corners: block)]
        )
    }

    /// The exact sign of the vertex-ray chord from the block corner through the leg start to the triangle edge.
    private static func closedFormSign(inches: Double, height: Double, transform: (Point) -> Point) throws -> Int {
        let threshold = try RoomArchitecturalUnits.meters(fromInches: inches)
        let xr = 1.5 + (threshold - shortfall)
        let apexZ = routeLine + height
        let corner = transform(Point(x: xr, z: apexZ))
        let start = transform(Point(x: shortStart, z: routeLine))
        let apex = transform(Point(x: apexX, z: apexZ))
        let lower = transform(Point(x: 1.09, z: apexZ - 0.41))
        let line = (
            dx: Exact.difference(Exact.expansion(start.x), Exact.expansion(corner.x)),
            dz: Exact.difference(Exact.expansion(start.z), Exact.expansion(corner.z))
        )
        guard let crossing = intersection(origin: corner, dx: line.dx, dz: line.dz, start: apex, end: lower) else {
            throw XCTSkip("the vertex-ray line does not straddle the triangle edge")
        }
        return chordSign(stored(corner), crossing, threshold: threshold)
    }

    /// The sub-tolerance height at which the vertex-ray chord's exact length crosses the threshold, found by bisection on
    /// doubles. Heights below it have an exact chord shorter than the threshold.
    private static func flipHeight(inches: Double, transform: (Point) -> Point) throws -> Double {
        var low = 4e-10
        var high = 6e-10
        XCTAssertLessThan(try closedFormSign(inches: inches, height: low, transform: transform), 0)
        XCTAssertGreaterThan(try closedFormSign(inches: inches, height: high, transform: transform), 0)
        for _ in 0..<120 {
            let middle = low + (high - low) / 2
            if middle <= low || middle >= high {
                break
            }
            if try closedFormSign(inches: inches, height: middle, transform: transform) < 0 {
                low = middle
            } else {
                high = middle
            }
        }
        return high
    }

    private func assertClosedFormControl(transform: (Point) -> Point, label: String) throws {
        var shorterCount = 0
        for band in [(inches: 36.0, threshold: 36.0), (inches: 42.0, threshold: 42.0), (inches: 48.0, threshold: 48.0)] {
            let threshold = try RoomArchitecturalUnits.meters(fromInches: band.inches)
            let center = try Self.flipHeight(inches: band.inches, transform: transform)
            let route = [transform(Point(x: Self.shortStart, z: Self.routeLine)), transform(Point(x: 1.5005, z: Self.routeLine))]
            for step in Self.sweepRange {
                let height = center + Double(step) * Self.heightStep
                let exactSign = try Self.closedFormSign(inches: band.inches, height: height, transform: transform)
                let scene = try Self.closedFormScene(inches: band.inches, height: height, transform: transform)
                let result = try RouteSceneSupport.evaluate(scene, route)
                let message = "\(label), \(band.inches) inches, height \(height), exact sign \(exactSign)"
                if exactSign < 0 {
                    shorterCount += 1
                    if let measurement = result.measurement {
                        XCTAssertLessThan(measurement.measuredMeters, threshold, message)
                    }
                }
            }
        }
        XCTAssertGreaterThan(shorterCount, 0, "\(label) sweep never reached an exactly shorter chord")
    }

    /// The vertex-ray hit on the triangle edge is computed, so its stored chord can exceed the threshold by rounding while
    /// the exact chord is shorter. Every height in the rounding window must stay uncertain or below the threshold.
    func testVertexRayComputedHitNeverCertifiesAnExactlyShorterChord() throws {
        try assertClosedFormControl(transform: { $0 }, label: "vertex-ray")
    }

    /// The same chord after a rotation about the apex. Its stored coordinates are rotated and rounded, so the rotated
    /// vertex-ray hit is a computed endpoint with its own rounding window.
    func testRotatedVertexRayComputedHitNeverCertifiesAnExactlyShorterChord() throws {
        let pivot = Point(x: Self.apexX, z: Self.routeLine)
        try assertClosedFormControl(transform: { Self.rotate($0, about: pivot, by: 0.3) }, label: "rotated vertex-ray")
    }

    // MARK: Perpendicular wedge scene

    /// A wedge of two slanted holes around a leg of length one. Both holes are cut by the perpendicular through the leg end
    /// `(1, 0)`, and the gap between them there is the narrowest crosscut over the leg, so it is the anchored perpendicular.
    /// Its endpoints are computed crossings of slanted edges. The upper hole's lower edge ends at `(2.2, upperEnd)`.
    private static func wedgeScene(upperEnd: Double) throws -> RoomArchitecturalScene {
        try RouteSceneSupport.scene(
            outline: RouteSceneSupport.rectangle(minX: -1, minZ: -1.8, maxX: 3, maxZ: 1.8),
            holes: [
                (
                    name: "hole.upper",
                    corners: [
                        Point(x: -0.5, z: 0.5),
                        Point(x: 2.2, z: upperEnd),
                        Point(x: 2.2, z: 1.7),
                        Point(x: -0.5, z: 1.7),
                    ]
                ),
                (
                    name: "hole.lower",
                    corners: [
                        Point(x: -0.5, z: -1.6),
                        Point(x: 2.2, z: -1.6),
                        Point(x: 2.2, z: -0.1),
                        Point(x: -0.5, z: -1.4),
                    ]
                ),
            ]
        )
    }

    /// The exact sign of the perpendicular chord at the leg end `(1, 0)`, between the upper and lower wedge edges.
    private static func wedgeSign(upperEnd: Double, threshold: Double) -> Int {
        let apex = Point(x: 1, z: 0)
        let upper = intersection(
            origin: apex,
            dx: Exact.expansion(0),
            dz: Exact.expansion(1),
            start: Point(x: -0.5, z: 0.5),
            end: Point(x: 2.2, z: upperEnd)
        )
        let lower = intersection(
            origin: apex,
            dx: Exact.expansion(0),
            dz: Exact.expansion(1),
            start: Point(x: 2.2, z: -0.1),
            end: Point(x: -0.5, z: -1.4)
        )
        guard let upper, let lower else {
            return 1
        }
        return chordSign(upper, lower, threshold: threshold)
    }

    /// The upper end that places the exact perpendicular chord at the threshold, since the chord is `0.9 + 5/9 upperEnd`.
    private static func wedgeCenter(threshold: Double) -> Double {
        (threshold - 0.9) * 9 / 5
    }

    /// The perpendicular chord's exact length is linear in the upper end, so the leg-end crosscut is computed at the rounding
    /// boundary across the sweep. Its stored chord rounds the two crossings independently.
    func testPerpendicularComputedHitNeverCertifiesAnExactlyShorterChord() throws {
        var shorterCount = 0
        let route = [Point(x: 0, z: 0), Point(x: 1, z: 0)]
        for inches in [36.0, 42.0, 48.0] {
            let threshold = try RoomArchitecturalUnits.meters(fromInches: inches)
            let center = Self.wedgeCenter(threshold: threshold)
            for step in Self.sweepRange {
                let upperEnd = center + Double(step) * 4e-17
                let exactSign = Self.wedgeSign(upperEnd: upperEnd, threshold: threshold)
                let result = try RouteSceneSupport.evaluate(try Self.wedgeScene(upperEnd: upperEnd), route)
                let message = "perpendicular, \(inches) inches, upper end \(upperEnd), exact sign \(exactSign)"
                if exactSign < 0 {
                    shorterCount += 1
                    if let measurement = result.measurement {
                        XCTAssertLessThan(measurement.measuredMeters, threshold, message)
                    }
                }
            }
        }
        XCTAssertGreaterThan(shorterCount, 0, "perpendicular sweep never reached an exactly shorter chord")
    }

    // MARK: Zero-margin provenance

    /// The unit square as one polygon, so its corners are the stored polygon vertices that the provenance rule recognizes.
    private static func unitShapes() throws -> [RoomClearanceShape] {
        let owner = RoomClearanceObstructionID(
            kind: .floorHole,
            identifier: try RoomArchitecturalIdentifier(validating: "hole.unit")
        )
        return [
            .polygon(
                corners: [Point(x: 0, z: 0), Point(x: 1, z: 0), Point(x: 1, z: 1), Point(x: 0, z: 1)],
                edgeOwners: [owner, owner, owner, owner],
                owner: owner
            ),
        ]
    }

    /// An unresolved resolution whose endpoints are the candidate's own, so the provenance rule sees no replacement.
    private static func unresolved(_ first: Point, _ second: Point) -> RoomClearanceCrosscut.AxisResolution {
        RoomClearanceCrosscut.AxisResolution(
            first: first,
            second: second,
            isAxis: false,
            hasExactProvenance: false,
            isExact: false,
            hasConflictingCircle: false
        )
    }

    /// A computed anchored endpoint is a rounded crossing, not a stored corner. Its anchored chord keeps the rounding bound,
    /// because an anchor alone does not prove the endpoint's accuracy. Restoring zero margin for every anchored exact hit
    /// makes this control return zero.
    func testAnchoredChordWithComputedEndpointKeepsItsRoundingMargin() throws {
        let corner = Point(x: 1, z: 1)
        let computed = Point(x: 0.5, z: 0.7071067811865476)
        let connector = RoomClearanceCrosscut.Connector(
            first: computed,
            second: corner,
            uncertainty: 0,
            anchor: Point(x: 0.75, z: 0.5)
        )
        let margin = RoomClearanceCrosscut.certificateMargin(
            of: connector,
            resolution: Self.unresolved(computed, corner),
            shapes: try Self.unitShapes()
        )
        XCTAssertEqual(margin, RoomClearanceCrosscut.rootUncertainty)
    }

    /// An anchored chord whose two endpoints are stored polygon corners has the exact length of those doubles, so it
    /// needs no margin.
    func testAnchoredChordBetweenStoredCornersHasZeroMargin() throws {
        let first = Point(x: 0, z: 0)
        let second = Point(x: 1, z: 1)
        let connector = RoomClearanceCrosscut.Connector(first: first, second: second, uncertainty: 0, anchor: Point(x: 0.5, z: 0.5))
        let margin = RoomClearanceCrosscut.certificateMargin(
            of: connector,
            resolution: Self.unresolved(first, second),
            shapes: try Self.unitShapes()
        )
        XCTAssertEqual(margin, 0)
    }

    /// A non-anchored chord between stored corners keeps the rounding bound. Zero margin only narrows the anchored hits,
    /// so this chord keeps the fail-closed result that it had before the provenance rule.
    func testNonAnchoredChordBetweenStoredCornersKeepsItsRoundingMargin() throws {
        let first = Point(x: 0, z: 0)
        let second = Point(x: 1, z: 1)
        let connector = RoomClearanceCrosscut.Connector(first: first, second: second, uncertainty: 0, anchor: nil)
        let margin = RoomClearanceCrosscut.certificateMargin(
            of: connector,
            resolution: Self.unresolved(first, second),
            shapes: try Self.unitShapes()
        )
        XCTAssertEqual(margin, RoomClearanceCrosscut.rootUncertainty)
    }

    /// A declared rounding bound is never narrowed by stored endpoints, so an interior root keeps its bound.
    func testDeclaredUncertaintyKeepsItsMarginBetweenStoredCorners() throws {
        let first = Point(x: 0, z: 0)
        let second = Point(x: 1, z: 1)
        let connector = RoomClearanceCrosscut.Connector(
            first: first,
            second: second,
            uncertainty: RoomClearanceCrosscut.rootUncertainty,
            anchor: Point(x: 0.5, z: 0.5)
        )
        let margin = RoomClearanceCrosscut.certificateMargin(
            of: connector,
            resolution: Self.unresolved(first, second),
            shapes: try Self.unitShapes()
        )
        XCTAssertEqual(margin, RoomClearanceCrosscut.rootUncertainty)
    }

    /// A resolution that replaces a stored endpoint no longer describes the connector's stored chord, so it keeps the
    /// rounding bound even when the connector itself joins two corners.
    func testReplacedEndpointKeepsItsRoundingMargin() throws {
        let first = Point(x: 0, z: 0)
        let second = Point(x: 1, z: 1)
        let connector = RoomClearanceCrosscut.Connector(
            first: first,
            second: second,
            uncertainty: 0,
            anchor: Point(x: 0.5, z: 0.5)
        )
        let replaced = Point(x: 0, z: 0.0000000000000001)
        let margin = RoomClearanceCrosscut.certificateMargin(
            of: connector,
            resolution: Self.unresolved(replaced, second),
            shapes: try Self.unitShapes()
        )
        XCTAssertEqual(margin, RoomClearanceCrosscut.rootUncertainty)
    }

    /// The rounding margin refuses a stored chord that exceeds 0.9144 m by 5e-14 m, while zero margin certifies it. The
    /// excess is exact on the stored doubles, so only the margin decides whether a computed candidate may use it.
    func testRoundingMarginRefusesAFiveE14ExcessThatZeroMarginCertifies() throws {
        let threshold = try RoomArchitecturalUnits.meters(fromInches: 36)
        let origin = Point(x: 0, z: 0)
        let far = Point(x: threshold + 5e-14, z: 0)
        XCTAssertEqual(
            RoomClearanceCrosscut.certifiedLowerBound(origin, far, thresholds: [threshold]),
            threshold.nextUp
        )
        XCTAssertNil(
            RoomClearanceCrosscut.certifiedLowerBound(
                origin,
                far,
                thresholds: [threshold],
                margin: RoomClearanceCrosscut.rootUncertainty
            )
        )
    }
}
