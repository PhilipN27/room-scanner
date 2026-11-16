import Foundation
import XCTest
@testable import RoomScanCore

/// Stored polygon endpoints classified by their exact expansion signs (m1-route-stored-endpoint-classification-fix).
///
/// Round five found two defects. A stored endpoint within `rootUncertainty` of a supporting or anchored line was treated
/// as on it, although its exact sign was nonzero, so a sub-tolerance step moved the width a band. A flat-family witness
/// took tolerance-extended global line hits, which returned points off the boundary. The expected widths below are exact
/// infimums over stored doubles, computed by `oracle/variant_infimum.py` and `oracle/exact_infimum.py` with Python
/// `Fraction` arithmetic. None of them comes from the engine.
final class RoomClearanceStoredEndpointClassificationTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint
    private typealias Exact = RoomClearanceExactArithmetic
    private typealias Band = (color: RoomClearanceColor, label: RoomClearanceLabel)

    private let routeLine = 2.63
    private let apexX = 1.5
    /// The sub-band accuracy of a public width. The stored coordinates are near 2.4, so one rounding step is about 4e-16.
    /// The defect this guards moves a width by 2e-13 or more, so 2e-15 separates them.
    private let accuracy = 2e-15

    /// The 36, 42, and 48 inch bands at 0.9144, 1.0668, and 1.2192 meters. A width at or above a threshold lands in that
    /// threshold's band, and a width below it lands in the band beneath.
    private let thresholds: [(meters: Double, above: Band, below: Band)] = [
        (0.9144, (.amber, .minimumCompliant), (.red, .minimumFailure)),
        (1.0668, (.amber, .warning), (.amber, .minimumCompliant)),
        (1.2192, (.green, .optimal), (.amber, .warning)),
    ]

    private var centered: [Point] { [p(1.8, 2.63), p(2.1, 2.63)] }
    private var short: [Point] { [p(1.5001, 2.63), p(1.5005, 2.63)] }
    private var vertical: [Point] { [p(1.5005, 2.63), p(1.5005, 0.5)] }

    private func p(_ x: Double, _ z: Double) -> Point {
        RouteSceneSupport.point(x, z)
    }

    /// The round-five scene for threshold `threshold`. The apex sits at `(1.5, 2.63 + apexOffset)`, the lower edge ends at
    /// `(1.09, apexZ - 0.41)`, and the block corner sits at `(1.5 + (threshold - shortfall), 2.63 + cornerOffset)`. The
    /// arithmetic matches the oracle, so every stored double is the same.
    private func makeScene(
        _ threshold: Double,
        shortfall: Double,
        apexOffset: Double,
        cornerOffset: Double
    ) throws -> RoomArchitecturalScene {
        let xr = 1.5 + (threshold - shortfall)
        let apexZ = routeLine + apexOffset
        let cornerZ = routeLine + cornerOffset
        let triangle = [p(apexX, apexZ), p(1.09, apexZ - 0.41), p(1.09, apexZ + 0.41)]
        let block = [p(xr, cornerZ), p(xr + 0.2, cornerZ), p(xr + 0.2, 3.3), p(xr, 3.3)]
        return try RouteSceneSupport.scene(
            outline: RouteSceneSupport.rectangle(minX: 0, minZ: 0, maxX: 6, maxZ: 5.3),
            holes: [(name: "hole.triangle", corners: triangle), (name: "hole.block", corners: block)]
        )
    }

    /// Asserts the public width and band for one scene. Each assertion names its scene in the message.
    private func assertMeasurement(
        _ scene: RoomArchitecturalScene,
        route: [Point],
        expected: Double,
        band: Band,
        _ message: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let measurement = try XCTUnwrap(
            RouteSceneSupport.evaluate(scene, route).measurement,
            message,
            file: file,
            line: line
        )
        XCTAssertEqual(measurement.measuredMeters, expected, accuracy: accuracy, message, file: file, line: line)
        XCTAssertEqual(measurement.color, band.color, message, file: file, line: line)
        XCTAssertEqual(measurement.label, band.label, message, file: file, line: line)
    }

    /// Checks one variant at all three thresholds. `expected` holds one width per threshold, and `aboveThreshold` says
    /// whether each width lies at or above its threshold, which selects the band.
    private func assertVariant(
        _ name: String,
        shortfall: Double,
        apexOffset: Double,
        cornerOffset: Double,
        route: [Point],
        expected: [Double],
        aboveThreshold: [Bool]
    ) throws {
        for (index, threshold) in thresholds.enumerated() {
            let message = "\(name), threshold \(threshold.meters)"
            let scene = try makeScene(threshold.meters, shortfall: shortfall, apexOffset: apexOffset, cornerOffset: cornerOffset)
            try assertMeasurement(
                scene,
                route: route,
                expected: expected[index],
                band: aboveThreshold[index] ? threshold.above : threshold.below,
                message
            )
        }
    }

    // MARK: Supporting line, sub-tolerance heights

    /// M1R5-B2. The apex and block corner sit 5e-13 m above the route line, inside the 1e-12 band. The exact signs are
    /// nonzero, so the lower edge crosses the line and the infimum is 4.4e-13 m above each threshold.
    func testSupportingLineCentreWithFiveTenthsOffsetReturnsExactInfimumsInEveryBand() throws {
        try assertVariant(
            "centered d=5e-13 sf=3e-13",
            shortfall: 3e-13,
            apexOffset: 5e-13,
            cornerOffset: 5e-13,
            route: centered,
            expected: [0.9144000000004441, 1.0668000000003957, 1.2192000000003633],
            aboveThreshold: [true, true, true]
        )
    }

    /// The same centered family at other offsets, shortfalls, a near-corner offset, a mirrored scene, and the reversed
    /// route. Where the infimum lies below its threshold, the band beneath is the correct band.
    func testSupportingLineVariantsReturnExactInfimumsAcrossOffsetsShortfallsAndOrientations() throws {
        try assertVariant(
            "centered d=1e-13 sf=3e-13",
            shortfall: 3e-13,
            apexOffset: 1e-13,
            cornerOffset: 1e-13,
            route: centered,
            expected: [0.9143999999998486, 1.066799999999839, 1.2191999999998326],
            aboveThreshold: [false, false, false]
        )
        try assertVariant(
            "centered d=5e-13 sf=1e-14",
            shortfall: 1e-14,
            apexOffset: 5e-13,
            cornerOffset: 5e-13,
            route: centered,
            expected: [0.9144000000007341, 1.0668000000006856, 1.2192000000006533],
            aboveThreshold: [true, true, true]
        )
        try assertVariant(
            "centered d=5e-13 sf=2e-11",
            shortfall: 2e-11,
            apexOffset: 5e-13,
            cornerOffset: 5e-13,
            route: centered,
            expected: [0.9143999999807443, 1.0667999999806954, 1.219199999980663],
            aboveThreshold: [false, false, false]
        )
        try assertVariant(
            "near-corner apex 5e-13 corner 1e-13 sf=3e-13",
            shortfall: 3e-13,
            apexOffset: 5e-13,
            cornerOffset: 1e-13,
            route: centered,
            expected: [0.9144000000002487, 1.0668000000002391, 1.2192000000002328],
            aboveThreshold: [true, true, true]
        )
        // Mirroring puts the apex below the route line, so the apex and the block face cross the route at its far end.
        // Every triangle-to-block chord is at least the horizontal gap xr - 1.5, and the far-end chord approaches it.
        // The exact infimum is therefore that gap, one band beneath each threshold, not the rising-edge value of
        // the unmirrored scene.
        try assertVariant(
            "mirrored centered d=-5e-13 sf=3e-13",
            shortfall: 3e-13,
            apexOffset: -5e-13,
            cornerOffset: -5e-13,
            route: centered,
            expected: [0.9143999999996999, 1.0667999999997, 1.2191999999997],
            aboveThreshold: [false, false, false]
        )
        try assertVariant(
            "reversed centered d=5e-13 sf=3e-13",
            shortfall: 3e-13,
            apexOffset: 5e-13,
            cornerOffset: 5e-13,
            route: centered.reversed(),
            expected: [0.9144000000004441, 1.0668000000003957, 1.2192000000003633],
            aboveThreshold: [true, true, true]
        )
    }

    // MARK: Anchored short route

    /// M1R5-B2 through the anchored path. The apex offset is 1e-13 and the shortfall is 1e-14, so each width lies about
    /// 9e-14 m above its threshold. The current result sits one band low.
    func testAnchoredShortRouteApexOffsetReturnsThresholdSideWidths() throws {
        try assertVariant(
            "short apex d=1e-13 sf=1e-14",
            shortfall: 1e-14,
            apexOffset: 1e-13,
            cornerOffset: 1e-13,
            route: short,
            expected: [0.9144000000000898, 1.06680000000009, 1.21920000000009],
            aboveThreshold: [true, true, true]
        )
    }

    /// The short route with a 3e-13 shortfall has its infimum 2e-13 m below each threshold, so each band beneath applies.
    func testAnchoredShortRouteBelowThresholdKeepsTheBandBeneath() throws {
        try assertVariant(
            "short apex d=1e-13 sf=3e-13",
            shortfall: 3e-13,
            apexOffset: 1e-13,
            cornerOffset: 1e-13,
            route: short,
            expected: [0.9143999999997998, 1.0667999999998, 1.2191999999998],
            aboveThreshold: [false, false, false]
        )
    }

    // MARK: Vertical flat family, candidate level

    // M1R5-B4 is a candidate defect. Global tolerance-extended line hits gave flat-family proposals that were free but
    // shorter than the real obstacle separation, and their endpoints were not on the stored edges. These tests check the
    // proposals directly, through `RoomClearanceFlatFamilies.connectors`, and they do not read the public vertical width,
    // which `m1-route-exact-closed-leg-membership-fix` owns.
    //
    // For this vertical scene, the flat family proposes no chord at all. Its parallel vertical edges give horizontal
    // chords, and no horizontal chord meets both sides of the leg inside its span. The exact 0.9144-family candidate is
    // the chord from the block corner through the leg origin to the triangle's lower edge. It comes from the connector
    // families, so the candidate check reads the full proposal set and is labelled as such.

    /// At d = shortfall = 5e-10, every free flat-family proposal must be exact on the stored edges and no shorter than the
    /// infimum. The full proposal set must contain the exact candidate, whose rounded length is the exact infimum.
    func testVerticalFlatFamilyCandidatesAtFiveTenthsOffsetAreExactOnStoredEdges() throws {
        try assertFlatCandidates(
            "vertical d=5e-10 sf=5e-10",
            shortfall: 5e-10,
            apexOffset: 5e-10,
            cornerOffset: 5e-10,
            expected: [0.9144000000002737, 1.0668000000002342, 1.219200000000205]
        )
    }

    /// The same family at d = 9e-10 and shortfall = 5e-10, with the same candidate-level assertions.
    func testVerticalFlatFamilyCandidatesAtNinthTenthsOffsetAreExactOnStoredEdges() throws {
        try assertFlatCandidates(
            "vertical d=9e-10 sf=5e-10",
            shortfall: 5e-10,
            apexOffset: 9e-10,
            cornerOffset: 9e-10,
            expected: [0.9144000004004925, 1.0668000004004219, 1.2192000004003691]
        )
    }

    /// For each threshold scene, the flat-family proposals are checked for soundness. Every free one must have authoritative
    /// endpoints on closed stored edges, and none may be shorter than `expected` by more than `accuracy`. A flat-family
    /// chord shorter than the infimum is the M1R5-B4 understatement. The full proposal set, which adds connector and
    /// closure-limit chords, must then contain a free chord within `accuracy` of `expected` with authoritative endpoints.
    /// No public width or crossing rule is used here.
    private func assertFlatCandidates(
        _ name: String,
        shortfall: Double,
        apexOffset: Double,
        cornerOffset: Double,
        expected: [Double],
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let legs = [RoomClearanceCrosscut.Leg(from: vertical[0], to: vertical[1])]
        for (index, threshold) in thresholds.enumerated() {
            let message = "\(name), threshold \(threshold.meters)"
            let scene = try makeScene(threshold.meters, shortfall: shortfall, apexOffset: apexOffset, cornerOffset: cornerOffset)
            let shapes = RoomClearanceObstacles(scene: scene).shapes
            let edges = shapes.flatMap { polygonEdges($0) }
            let flat: [Source] = RoomClearanceFlatFamilies.connectors(shapes, legs: legs).map { pair in
                (pair.0.point, pair.0.provenance, pair.1.point, pair.1.provenance)
            }
            let isFree: (Source) -> Bool = { source in
                RoomClearanceCrosscut.isFreeCrosscut(
                    RoomClearanceEndpoint(point: source.first, provenance: source.firstProvenance),
                    RoomClearanceEndpoint(point: source.second, provenance: source.secondProvenance),
                    shapes: shapes,
                    isInRoom: { _ in true }
                )
            }
            for source in flat where isFree(source) {
                XCTAssertGreaterThanOrEqual(
                    chordLength(source),
                    expected[index] - accuracy,
                    "\(message): a free flat-family chord is shorter than the exact infimum",
                    file: file,
                    line: line
                )
                XCTAssertTrue(
                    endpointIsExact(source.first, source.firstProvenance, edges: edges),
                    "\(message): a flat-family first endpoint must be a stored vertex or an exact crossing on a closed stored edge",
                    file: file,
                    line: line
                )
                XCTAssertTrue(
                    endpointIsExact(source.second, source.secondProvenance, edges: edges),
                    "\(message): a flat-family second endpoint must be a stored vertex or an exact crossing on a closed stored edge",
                    file: file,
                    line: line
                )
            }
            let free = (sourcePairs(shapes: shapes, legs: legs) + flat).filter(isFree)
            let nearest = try XCTUnwrap(
                free.min { abs(chordLength($0) - expected[index]) < abs(chordLength($1) - expected[index]) },
                message,
                file: file,
                line: line
            )
            XCTAssertEqual(chordLength(nearest), expected[index], accuracy: accuracy, message, file: file, line: line)
            XCTAssertTrue(
                endpointIsExact(nearest.first, nearest.firstProvenance, edges: edges),
                "\(message): the first endpoint must be a stored vertex or an exact crossing on a closed stored edge",
                file: file,
                line: line
            )
            XCTAssertTrue(
                endpointIsExact(nearest.second, nearest.secondProvenance, edges: edges),
                "\(message): the second endpoint must be a stored vertex or an exact crossing on a closed stored edge",
                file: file,
                line: line
            )
        }
    }

    private func chordLength(_ source: Source) -> Double {
        RoomClearanceGeometry.distance(source.first, source.second)
    }

    /// One proposed chord with the provenance of each endpoint.
    private typealias Source = (
        first: Point,
        firstProvenance: RoomClearanceEndpointProvenance,
        second: Point,
        secondProvenance: RoomClearanceEndpointProvenance
    )

    /// Every chord the connector and supporting-line paths propose for `legs`, with the provenance of each endpoint.
    private func sourcePairs(shapes: [RoomClearanceShape], legs: [RoomClearanceCrosscut.Leg]) -> [Source] {
        let connectors: [Source] = RoomClearanceCrosscut.connectors(shapes, legs: legs).map { connector in
            (connector.first, connector.firstProvenance, connector.second, connector.secondProvenance)
        }
        let limits: [Source] = RoomClearanceClosureLimits.candidates(legs: legs, shapes: shapes, isInRoom: { _ in true }).map { limit in
            (limit.first, limit.firstProvenance, limit.second, limit.secondProvenance)
        }
        return connectors + limits
    }

    /// True when the source chord has the reported segment as its endpoints, in either order.
    private func connects(_ source: Source, _ segment: RoomClearanceSegment) -> Bool {
        (source.first == segment.start && source.second == segment.end)
            || (source.first == segment.end && source.second == segment.start)
    }

    private func polygonEdges(_ shape: RoomClearanceShape) -> [(Point, Point)] {
        guard case let .polygon(corners, _, _) = shape else {
            return []
        }
        return RoomClearanceGeometry.edges(of: corners)
    }

    /// A stored vertex is a polygon corner, exactly. An exact crossing rounds to the reported point and lies on a closed
    /// stored edge. A computed or planar point is not authoritative, so it fails here.
    private func endpointIsExact(
        _ point: Point,
        _ provenance: RoomClearanceEndpointProvenance,
        edges: [(Point, Point)]
    ) -> Bool {
        switch provenance {
        case .storedVertex:
            return edges.contains { $0.0 == point || $0.1 == point }
        case let .exact(rational):
            return rational.rounded == point && edges.contains { isOnClosedEdgeExactly(rational, $0.0, $0.1) }
        case .circleRoot, .planarEdge, .computed:
            return false
        }
    }

    /// True when the exact rational point lies on the closed segment `start` to `end`. Its cross product with the edge is
    /// exactly zero, and its projection lies between the ends. Every quantity is an exact expansion over the stored doubles.
    private func isOnClosedEdgeExactly(_ point: RoomClearanceRationalPoint, _ start: Point, _ end: Point) -> Bool {
        let edgeX = Exact.difference(Exact.expansion(end.x), Exact.expansion(start.x))
        let edgeZ = Exact.difference(Exact.expansion(end.z), Exact.expansion(start.z))
        let offsetX = Exact.difference(point.x, Exact.product(Exact.expansion(start.x), point.d))
        let offsetZ = Exact.difference(point.z, Exact.product(Exact.expansion(start.z), point.d))
        let cross = Exact.difference(Exact.product(edgeX, offsetZ), Exact.product(edgeZ, offsetX))
        guard Exact.sign(cross) == 0 else {
            return false
        }
        let denominatorSign = Exact.sign(point.d)
        guard denominatorSign != 0 else {
            return false
        }
        // The projection of (point - start) on the edge is dot / d, and it lies in [0, |edge|^2].
        let dot = Exact.sum(Exact.product(offsetX, edgeX), Exact.product(offsetZ, edgeZ))
        let length = Exact.sum(Exact.product(edgeX, edgeX), Exact.product(edgeZ, edgeZ))
        let beyondEnd = Exact.difference(Exact.product(length, point.d), dot)
        return Exact.sign(dot) * denominatorSign >= 0 && Exact.sign(beyondEnd) * denominatorSign >= 0
    }

    // MARK: Direct classifier controls

    /// Points within the rounding band of the line take the sign of their exact expansion. Five nanometers above is +1,
    /// five nanometers below is -1, and only an exact point on the line is 0.
    func testExactLineSideReportsTheExactSignOfSubBandOffsets() {
        let origin = p(0, 0)
        let direction = p(1, 0)
        XCTAssertEqual(RoomClearanceCrosscut.exactLineSide(of: p(0.5, 5e-13), origin: origin, direction: direction), 1)
        XCTAssertEqual(RoomClearanceCrosscut.exactLineSide(of: p(0.5, -5e-13), origin: origin, direction: direction), -1)
        XCTAssertEqual(RoomClearanceCrosscut.exactLineSide(of: p(0.5, 0), origin: origin, direction: direction), 0)
        XCTAssertEqual(RoomClearanceCrosscut.exactLineSide(of: p(0.5, 1e-12), origin: origin, direction: direction), 1)
        XCTAssertEqual(RoomClearanceCrosscut.exactLineSide(of: p(0.5, -1e-12), origin: origin, direction: direction), -1)
    }

    /// Rotated stored geometry has no exact collinearity to recover. Its classifier sign equals the exact `lineSideExpansion`
    /// sign of the stored point, whether that point is inside the band or not.
    func testExactLineSideMatchesTheExactExpansionSignOnRotatedStoredGeometry() {
        let origin = p(0.3, 0.7)
        let angle = 0.7
        let direction = p(cos(angle), sin(angle))
        for along in [0.4, 1.9, -2.2] {
            for offset in [5e-13, -5e-13, 0.0, 3e-13, -2e-12] {
                let base = RoomClearanceGeometry.add(origin, RoomClearanceGeometry.scale(direction, along))
                let normal = RoomClearanceGeometry.leftNormal(direction)
                let point = RoomClearanceGeometry.add(base, RoomClearanceGeometry.scale(normal, offset))
                let expected = Exact.sign(RoomClearanceExactPredicates.lineSideExpansion(
                    origin: origin,
                    direction: direction,
                    point: RoomClearanceExactPoint(point)
                ))
                XCTAssertEqual(
                    RoomClearanceCrosscut.exactLineSide(of: point, origin: origin, direction: direction),
                    expected,
                    "rotated offset \(offset) along \(along)"
                )
            }
        }
    }

    /// An edge that lies 5e-13 above the line is strictly on one side of it. Its endpoints are not snapped onto the line,
    /// so the anchored hits of that line are empty.
    func testEdgeFiveNanometersAboveTheLineIsNotSnappedOntoIt() throws {
        let corners = [p(0, 5e-13), p(1, 5e-13), p(1, 1), p(0, 1)]
        let owner = RoomClearanceObstructionID(kind: .floorHole, identifier: try RouteSceneSupport.identifier("sub.band"))
        let shapes: [RoomClearanceShape] = [.polygon(corners: corners, edgeOwners: Array(repeating: owner, count: 4), owner: owner)]
        let hits = RoomClearanceCrosscut.exactAnchoredLineHits(origin: p(2, 0), direction: p(-1, 0), shapes: shapes)
        XCTAssertTrue(hits.isEmpty, "a sub-band edge on one side of the line contributes no hit, found \(hits.map(\.point))")
    }

    /// The selected witness of the centered +5e-13 scene joins the corner to a strict crossing of the triangle's lower
    /// edge. That crossing is exact, with `.exact` provenance, and its rational point lies on that closed edge. The
    /// witness is one of the proposed chords, so its provenance is the one the family assigned.
    func testSupportingLineCrossingCarriesExactProvenanceOnItsEdge() throws {
        let scene = try makeScene(0.9144, shortfall: 3e-13, apexOffset: 5e-13, cornerOffset: 5e-13)
        let evaluated = try XCTUnwrap(RouteSceneSupport.evaluate(scene, centered).measurement)
        guard let witness = evaluated.segments.first else {
            return XCTFail("the centered route must report a witness segment")
        }
        let shapes = RoomClearanceObstacles(scene: scene).shapes
        let legs = [RoomClearanceCrosscut.Leg(from: centered[0], to: centered[1])]
        let lowerEdge = (p(apexX, routeLine + 5e-13), p(1.09, routeLine + 5e-13 - 0.41))
        let matches = sourcePairs(shapes: shapes, legs: legs).filter { connects($0, witness) }
        XCTAssertFalse(matches.isEmpty, "the selected witness must be a proposed chord with its reported endpoints")
        let carriesCrossing = matches.contains { source in
            [(source.first, source.firstProvenance), (source.second, source.secondProvenance)].contains { point, provenance in
                guard case let .exact(rational) = provenance else {
                    return false
                }
                return rational.rounded == point && isOnClosedEdgeExactly(rational, lowerEdge.0, lowerEdge.1)
            }
        }
        XCTAssertTrue(carriesCrossing, "the witness must carry an exact crossing on the triangle's lower edge")
    }

    // MARK: Edge truth table, exact zeros, and rotated vertex rays

    /// The edge truth table at sub-band heights. Nonzero ends on one exact side contribute nothing. An exact zero
    /// contributes its stored end. Strictly opposite ends contribute one crossing.
    func testEdgeTruthTableFollowsExactSignsAtSubBandHeights() {
        let origin = p(0, 0)
        let direction = p(1, 0)
        let exactDirection = RoomClearanceExactLineHits.exactDirection(of: direction)
        func endpoints(_ start: Point, _ end: Point) -> [RoomClearanceEndpoint] {
            RoomClearanceExactLineHits.edgeEndpoints(
                start: start,
                end: end,
                origin: origin,
                direction: direction,
                exactDirection: exactDirection
            )
        }
        XCTAssertTrue(endpoints(p(0.2, 5e-13), p(0.8, 5e-13)).isEmpty, "both ends +5e-13 are on one exact side")
        XCTAssertTrue(endpoints(p(0.2, -5e-13), p(0.8, -5e-13)).isEmpty, "both ends -5e-13 are on one exact side")
        XCTAssertEqual(endpoints(p(0.2, 5e-13), p(0.8, -5e-13)).count, 1, "strictly opposite ends cross once")
        XCTAssertEqual(endpoints(p(0.2, 0), p(0.8, 5e-13)).count, 1, "one exact zero contributes that end")
        XCTAssertEqual(endpoints(p(0.2, 0), p(0.8, 0)).count, 2, "two exact zeros contribute both ends")
    }

    /// Exact zeros are stored ends. Their coordinates are the stored doubles bit for bit, including a negative zero,
    /// and their provenance is `.storedVertex`, so no snapping or computed copy replaces them.
    func testExactZeroEndpointsKeepTheirStoredBitsAndStoredProvenance() {
        let origin = p(0, 0)
        let direction = p(1, 0)
        let exactDirection = RoomClearanceExactLineHits.exactDirection(of: direction)
        let start = p(0.25, -0.0)
        let end = p(2.5, 0)
        let both = RoomClearanceExactLineHits.edgeEndpoints(
            start: start,
            end: end,
            origin: origin,
            direction: direction,
            exactDirection: exactDirection
        )
        XCTAssertEqual(both.count, 2)
        XCTAssertEqual(both.map(\.provenance), [.storedVertex, .storedVertex])
        XCTAssertEqual(both[0].point.x.bitPattern, start.x.bitPattern)
        XCTAssertEqual(both[0].point.z.bitPattern, (-0.0 as Double).bitPattern, "a negative zero stays negative")
        XCTAssertEqual(both[1].point.x.bitPattern, end.x.bitPattern)
        XCTAssertEqual(both[1].point.z.bitPattern, end.z.bitPattern)

        let one = RoomClearanceExactLineHits.edgeEndpoints(
            start: p(0.25, 0),
            end: p(0.5, 1e-13),
            origin: origin,
            direction: direction,
            exactDirection: exactDirection
        )
        XCTAssertEqual(one.count, 1)
        XCTAssertEqual(one.first?.provenance, RoomClearanceEndpointProvenance.storedVertex)
        XCTAssertEqual(one.first?.point.x.bitPattern, p(0.25, 0).x.bitPattern)
    }

    /// A rotated vertex ray whose rounded sides disagree with its exact sides. Both ends have rounded side +1, so a
    /// rounded classification drops the edge. The exact sides are -1 and +1, so the edge has one exact crossing. The
    /// stored doubles were chosen by a search whose signs were checked with exact Fraction arithmetic.
    func testRotatedVertexRayEdgeCrossesByExactSignsNotRoundedSigns() {
        let origin = p(0.3, 0.7)
        let direction = p(0.7648421872844885, 0.644217687237691)
        let first = p(1.5237474996551816, 1.7307482995803056)
        let second = p(1.3828415122029636, 1.7428107495849854)
        func roundedSide(_ point: Point) -> Double {
            RoomClearanceGeometry.cross(direction, RoomClearanceGeometry.subtract(point, origin))
        }
        XCTAssertGreaterThan(roundedSide(first), 0, "the rounded side of the first end is positive")
        XCTAssertGreaterThan(roundedSide(second), 0, "the rounded side of the second end is positive")
        XCTAssertEqual(RoomClearanceCrosscut.exactLineSide(of: first, origin: origin, direction: direction), -1)
        XCTAssertEqual(RoomClearanceCrosscut.exactLineSide(of: second, origin: origin, direction: direction), 1)

        let endpoints = RoomClearanceExactLineHits.edgeEndpoints(
            start: first,
            end: second,
            origin: origin,
            direction: direction,
            exactDirection: RoomClearanceExactLineHits.exactDirection(of: direction)
        )
        XCTAssertEqual(endpoints.count, 1, "the exact sides are strictly opposite, so the edge crosses once")
        guard case let .exact(crossing) = endpoints.first?.provenance else {
            return XCTFail("the crossing must carry exact provenance")
        }
        XCTAssertEqual(endpoints.first?.point, crossing.rounded)
        XCTAssertTrue(
            RoomClearanceRationalPoint.isStrictlyBetween(crossing, RoomClearanceRationalPoint(first), RoomClearanceRationalPoint(second)),
            "the exact crossing lies strictly inside the stored edge"
        )
    }

    /// Nonzero ends on one exact side contribute no hit, above the line or below it, however small the offset. The
    /// stored ends are not snapped onto the line, so the anchored hits are empty.
    func testSameSideSubBandEdgesContributeNoHitOnEitherSide() throws {
        let owner = RoomClearanceObstructionID(kind: .floorHole, identifier: try RouteSceneSupport.identifier("sub.band"))
        let above: [RoomClearanceShape] = [
            .polygon(corners: [p(0, 5e-13), p(1, 5e-13), p(1, 1), p(0, 1)], edgeOwners: Array(repeating: owner, count: 4), owner: owner)
        ]
        let below: [RoomClearanceShape] = [
            .polygon(corners: [p(0, -5e-13), p(1, -5e-13), p(1, -1), p(0, -1)], edgeOwners: Array(repeating: owner, count: 4), owner: owner)
        ]
        XCTAssertTrue(RoomClearanceCrosscut.exactAnchoredLineHits(origin: p(2, 0), direction: p(-1, 0), shapes: above).isEmpty)
        XCTAssertTrue(RoomClearanceCrosscut.exactAnchoredLineHits(origin: p(2, 0), direction: p(-1, 0), shapes: below).isEmpty)
    }

    // MARK: Exactly collinear stored ends

    /// At zero offset the apex and the block corner lie exactly on the route line. Their width is the exact stored
    /// difference, and the band follows the exact comparison of that difference with each threshold.
    func testExactCollinearStoredEndsReportTheExactStoredWidthAndBand() throws {
        for threshold in thresholds {
            let scene = try makeScene(threshold.meters, shortfall: 0, apexOffset: 0, cornerOffset: 0)
            let corner = 1.5 + threshold.meters
            let exactUnits = try XCTUnwrap(RoomClearanceExactOracle.difference(corner, minus: 1.5))
            let thresholdUnits = try XCTUnwrap(RoomClearanceExactOracle.units(threshold.meters))
            let band = exactUnits >= thresholdUnits ? threshold.above : threshold.below
            try assertMeasurement(
                scene,
                route: centered,
                expected: corner - 1.5,
                band: band,
                "zero offset, threshold \(threshold.meters)"
            )
        }
    }
}
