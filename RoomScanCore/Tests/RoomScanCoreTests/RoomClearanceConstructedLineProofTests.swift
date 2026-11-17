import Foundation
import XCTest
@testable import RoomScanCore

/// Exact constructed-line proofs for anchors on family chords whose rounded endpoints miss the anchor
/// (m1-route-anchor-chord-membership-fix).
///
/// A circle-edge or through-anchor family builds its chord from the anchor and an exact original parameter, so the chord
/// passes through the anchor exactly even when its stored doubles round it off. Such a chord is trusted only with its exact
/// construction line and closed-interval certificate, and only on the endpoint records it certified. These controls use real
/// family output in every endpoint and leg order, and they check that a same-line proof outside the original chord, and a
/// proof reused on other endpoints, are not trusted.
final class RoomClearanceConstructedLineProofTests: XCTestCase {
    private typealias Support = RoomClearanceTestSupport
    private typealias Crosscut = RoomClearanceCrosscut
    private typealias Point = RoomArchitecturalPlanPoint

    /// A family chord through its anchor whose proof is the exact construction line, not the stored chord or a rational pair.
    private struct ConstructedChord {
        let connector: Crosscut.Connector
        let anchor: RoomClearanceCertifiedAnchor
        let line: RoomClearanceLineCertificate
    }

    private func isCircleRoot(_ provenance: RoomClearanceEndpointProvenance) -> Bool {
        if case .circleRoot = provenance {
            return true
        }
        return false
    }

    /// The first connector through `station` whose anchor is a constructed line that the stored chord does not place on the
    /// station exactly, and which `accepts` selects. The stored chord must miss the station, or the control proves nothing.
    private func constructedChord(
        in connectors: [Crosscut.Connector],
        through station: Point,
        accepts: (Crosscut.Connector) -> Bool
    ) -> ConstructedChord? {
        for connector in connectors where connector.anchor?.point == station && accepts(connector) {
            guard let anchor = connector.anchor, case let .constructedLine(line) = anchor.proof else {
                continue
            }
            let storedSign = RoomClearanceExactPredicates.orientation(
                RoomClearanceExactPoint(connector.first),
                RoomClearanceExactPoint(connector.second),
                RoomClearanceExactPoint(station)
            )
            guard storedSign != 0 else {
                continue
            }
            return ConstructedChord(connector: connector, anchor: anchor, line: line)
        }
        return nil
    }

    // MARK: Circle-edge family

    /// Scenario A of the circle route: the station `(100, 60)` inches is an end of a leg along `z = 60`, and the minimum chord
    /// runs from an interior point of the floor-hole edge at `z = 70` through the station to the column. The control legs run
    /// west from the station to `(0, 60)`. The rounded chord then crosses `z = 60` just past the station, outside those legs,
    /// so only the constructed-line proof places the crossing at the station.
    private func circleEdgeScene() throws -> RoomArchitecturalScene {
        let edge = RoomArchitecturalFootprintHole(
            id: try Support.identifier("hole.edge"),
            kind: .obstruction,
            polygonCorners: try [(80.0, 70.0), (130, 70), (130, 72), (80, 72)].map { try Support.point($0.0, $0.1) }
        )
        return try Support.room(
            floorHoles: [edge],
            columns: [try Support.roundColumn("column.round", centerX: 92, centerZ: 46, diameterInches: 18)]
        )
    }

    /// The station crosscut of a circle-edge chord must be a crossing in both chord orders and both leg orders. Without the
    /// constructed-line proof, the rounded chord misses the station, so the anchor is not trusted.
    func testCircleEdgeConstructedLineDecidesTheStationCrossingInEveryOrder() throws {
        let station = try Support.point(100, 60)
        let end = try Support.point(0, 60)
        let obstacles = RoomClearanceObstacles(scene: try circleEdgeScene())
        let legs = [Crosscut.Leg(from: station, to: end)]
        let reversedLegs = [Crosscut.Leg(from: end, to: station)]
        let chord = try XCTUnwrap(
            constructedChord(
                in: Crosscut.connectors(obstacles.shapes, legs: legs),
                through: station
            ) { connector in
                isCircleRoot(connector.firstProvenance) != isCircleRoot(connector.secondProvenance)
            },
            "a circle-edge chord through the station whose stored chord misses it"
        )
        XCTAssertTrue(isCircleRoot(chord.connector.firstProvenance) || isCircleRoot(chord.connector.secondProvenance))
        XCTAssertTrue(chord.line.placesAnchorOnChord, "the certificate places the station on the original chord")

        let first = chord.connector.first
        let second = chord.connector.second
        XCTAssertEqual(Crosscut.crossedLeg(first, second, legs: legs, certifiedAnchor: chord.anchor), 0, "circle-edge proof, chord order")
        XCTAssertEqual(Crosscut.crossedLeg(second, first, legs: legs, certifiedAnchor: chord.anchor), 0, "circle-edge proof, reversed chord")
        XCTAssertEqual(Crosscut.crossedLeg(first, second, legs: reversedLegs, certifiedAnchor: chord.anchor), 0, "circle-edge proof, reversed leg")
        XCTAssertEqual(Crosscut.crossedLeg(second, first, legs: reversedLegs, certifiedAnchor: chord.anchor), 0, "circle-edge proof, reversed chord and leg")
        XCTAssertNil(Crosscut.crossedLeg(first, second, legs: legs), "without the proof, the stored chord does not cross the station leg")
        // The raw point is trusted only as stored-double membership, which this chord fails.
        XCTAssertEqual(
            Crosscut.crossedLeg(first, second, legs: legs, certifiedAnchor: .reported(station)),
            Crosscut.crossedLeg(first, second, legs: legs),
            "a raw station that the stored chord misses is not trusted"
        )
    }

    // MARK: Through-anchor family

    /// The scaled two-edge counterexample of the terminal station: the leg from `-0.013` inch to the anchor at `(120, 60)`
    /// inches ends at the anchor, and the minimum chord has computed interior endpoints on both edges.
    private func counterexampleScene() throws -> RoomArchitecturalScene {
        let scale = 13.0
        func scaled(_ x: Double, _ z: Double) throws -> Point {
            try Support.point(120 + scale * x, 60 + scale * z)
        }
        let holeA = try [
            scaled(0.8885640441239406, -0.6038369379024378),
            scaled(-2.3201407856873190, 1.5721123857392811),
            scaled(-2.6007690810665399, 1.1582914584862569),
            scaled(0.60793574874471968, -1.017657865155462),
        ]
        let holeB = try [
            scaled(3.7171730936087943, -2.0830161492803416),
            scaled(0.26385479992352145, 3.9273941879011220),
            scaled(0.69739107735196016, 4.1764851274262116),
            scaled(4.150709371037233, -1.833925209755252),
        ]
        return try Support.room(floorHoles: [
            RoomArchitecturalFootprintHole(id: try Support.identifier("hole.a"), kind: .obstruction, polygonCorners: holeA),
            RoomArchitecturalFootprintHole(id: try Support.identifier("hole.b"), kind: .obstruction, polygonCorners: holeB),
        ])
    }

    /// The through-anchor chord between the two counterexample edges, with computed endpoints on both, must decide the terminal
    /// crossing at the anchor in both chord orders and both leg orders, through its constructed line alone.
    func testThroughAnchorConstructedLineDecidesTheTerminalCrossingInEveryOrder() throws {
        let scale = 13.0
        let anchor = try Support.point(120, 60)
        // The leg runs east from the anchor, so the rounded crossing, which lies at or west of the anchor, is outside it.
        let eastEnd = try Support.point(120 + 0.001 * scale, 60)
        let obstacles = RoomClearanceObstacles(scene: try counterexampleScene())
        let legs = [Crosscut.Leg(from: anchor, to: eastEnd)]
        let reversedLegs = [Crosscut.Leg(from: eastEnd, to: anchor)]
        let chord = try XCTUnwrap(
            constructedChord(
                in: Crosscut.connectors(obstacles.shapes, legs: legs),
                through: anchor
            ) { connector in
                connector.firstProvenance == .computed && connector.secondProvenance == .computed
            },
            "an interior through-anchor chord whose stored chord misses the terminal anchor"
        )
        XCTAssertTrue(chord.line.placesAnchorOnChord, "the certificate places the anchor on the original chord")

        let first = chord.connector.first
        let second = chord.connector.second
        XCTAssertEqual(Crosscut.crossedLeg(first, second, legs: legs, certifiedAnchor: chord.anchor), 0, "through-anchor proof, chord order")
        XCTAssertEqual(Crosscut.crossedLeg(second, first, legs: legs, certifiedAnchor: chord.anchor), 0, "through-anchor proof, reversed chord")
        XCTAssertEqual(Crosscut.crossedLeg(first, second, legs: reversedLegs, certifiedAnchor: chord.anchor), 0, "through-anchor proof, reversed leg")
        XCTAssertEqual(Crosscut.crossedLeg(second, first, legs: reversedLegs, certifiedAnchor: chord.anchor), 0, "through-anchor proof, reversed chord and leg")
        XCTAssertNil(Crosscut.crossedLeg(first, second, legs: legs), "without the proof, the stored chord does not cross the terminal leg")
    }

    // MARK: Mixed through-anchor chord

    /// A through-anchor chord whose first endpoint is interior and whose second endpoint is the stored start of the second
    /// edge gets no constructed line. The first edge runs `(0,1)->(1,0)`, the anchor is `(1,1)`, and the second edge runs
    /// `(2.5,2.5)->(4,1)`. The exact line through the anchor and the first point `(0.5,0.5)` meets the second edge at its
    /// stored start, on the opposite ray and inside the closed edge, so the exact certificate would hold. The family's own
    /// definition makes that endpoint a stored vertex, so the chord is mixed and only stored-double membership may decide it.
    func testMixedStoredAndComputedThroughAnchorNeverReceivesAConstructedLine() throws {
        let anchor = Point(x: 1, z: 1)
        let first = (Point(x: 0, z: 1), Point(x: 1, z: 0))
        let second = (Point(x: 2.5, z: 2.5), Point(x: 4, z: 1))
        let mixed = try XCTUnwrap(
            RoomClearanceThroughAnchor.provenancedCandidates(anchor: anchor, first: first, second: second).first {
                $0.firstParameter > 0 && $0.firstParameter < 1 && $0.secondParameter == 0
            },
            "an interior first endpoint with a stored second endpoint"
        )
        let start = RoomClearanceAnchorLine.edgePoint(from: first.0, to: first.1, parameter: mixed.firstParameter)
        let direction = RoomClearanceAnchorLine.direction(from: anchor, to: start)
        let startSide = try XCTUnwrap(RoomClearanceAnchorLine.side(of: start, origin: anchor, direction: direction))
        let partner = try XCTUnwrap(
            RoomClearanceAnchorLine.partnerSide(origin: anchor, direction: direction, edgeStart: second.0, edgeEnd: second.1),
            "the exact partner on the second edge"
        )
        XCTAssertLessThan(startSide * partner.side, 0, "the exact partner lies on the opposite ray")
        XCTAssertTrue(partner.isWithinEdge, "the exact partner lies in the closed second edge")
        XCTAssertNil(
            Crosscut.throughAnchorLine(anchor: anchor, first: first, second: second, candidate: mixed),
            "a mixed chord is never certified by its construction line"
        )
    }

    // MARK: Negative controls

    /// A proof whose certificate lies on the original line but outside the closed original chord is not trusted. The same holds
    /// for a certificate whose two endpoints are on one side of the anchor. Each is the same line, so only the interval or the
    /// sides differ, and neither places the anchor on the chord.
    func testSameLineProofOutsideTheOriginalChordIsRejected() throws {
        let station = try Support.point(100, 60)
        let end = try Support.point(0, 60)
        let obstacles = RoomClearanceObstacles(scene: try circleEdgeScene())
        let legs = [Crosscut.Leg(from: station, to: end)]
        let chord = try XCTUnwrap(
            constructedChord(in: Crosscut.connectors(obstacles.shapes, legs: legs), through: station) { connector in
                isCircleRoot(connector.firstProvenance) != isCircleRoot(connector.secondProvenance)
            },
            "a circle-edge constructed-line chord"
        )
        let first = chord.connector.first
        let second = chord.connector.second
        let unanchored = Crosscut.crossedLeg(first, second, legs: legs)
        let line = chord.line
        let outsideInterval = RoomClearanceLineCertificate(
            direction: line.direction,
            firstSide: line.firstSide,
            secondSide: line.secondSide,
            isWithinClosedInterval: false
        )
        let sameSide = RoomClearanceLineCertificate(
            direction: line.direction,
            firstSide: 1,
            secondSide: 1,
            isWithinClosedInterval: true
        )
        for rejected in [outsideInterval, sameSide] {
            XCTAssertFalse(rejected.placesAnchorOnChord, "the forged certificate must not place the anchor")
            let proof = RoomClearanceCertifiedAnchor(point: station, proof: .constructedLine(rejected), chord: chord.anchor.chord)
            XCTAssertEqual(Crosscut.crossedLeg(first, second, legs: legs, certifiedAnchor: proof), unanchored, "same-line forgery")
            XCTAssertEqual(Crosscut.crossedLeg(second, first, legs: legs, certifiedAnchor: proof), unanchored, "same-line forgery, reversed")
            XCTAssertFalse(proof.isOnStoredChord(first, second), "the forged proof must not place the station on its chord")
        }
    }

    /// A constructed-line proof is bound to the endpoint records it certified. Replacing an endpoint, even by a nearby point,
    /// withdraws it, so the anchor is ignored for the replaced chord in crossings and in closure approaches.
    func testReboundEndpointWithdrawsTheConstructedLineProof() throws {
        let station = try Support.point(100, 60)
        let end = try Support.point(0, 60)
        let obstacles = RoomClearanceObstacles(scene: try circleEdgeScene())
        let legs = [Crosscut.Leg(from: station, to: end)]
        let chord = try XCTUnwrap(
            constructedChord(in: Crosscut.connectors(obstacles.shapes, legs: legs), through: station) { connector in
                isCircleRoot(connector.firstProvenance) != isCircleRoot(connector.secondProvenance)
            },
            "a circle-edge constructed-line chord"
        )
        let first = chord.connector.first
        let rebound = Point(x: chord.connector.second.x, z: chord.connector.second.z + 1e-9)
        XCTAssertEqual(
            Crosscut.crossedLeg(first, rebound, legs: legs, certifiedAnchor: chord.anchor),
            Crosscut.crossedLeg(first, rebound, legs: legs),
            "the proof must not decide a chord with a replaced endpoint"
        )

        let firstRecord = RoomClearanceEndpoint(point: first, provenance: chord.connector.firstProvenance)
        let secondRecord = RoomClearanceEndpoint(point: chord.connector.second, provenance: chord.connector.secondProvenance)
        let reboundRecord = RoomClearanceEndpoint(point: rebound, provenance: .computed)
        XCTAssertFalse(
            chord.anchor.isOnExactChord(firstRecord, reboundRecord),
            "a replaced endpoint record withdraws the proof"
        )
        XCTAssertTrue(
            chord.anchor.isOnExactChord(firstRecord, secondRecord),
            "the original endpoint records keep the proof"
        )
        XCTAssertTrue(
            chord.anchor.isOnExactChord(secondRecord, firstRecord),
            "the original endpoint records keep the proof in reversed order"
        )
        XCTAssertEqual(
            RoomClearanceClosureLimits.approachLeg(
                firstRecord,
                reboundRecord,
                certifiedAnchor: chord.anchor,
                legs: legs,
                shapes: obstacles.shapes,
                isInRoom: obstacles.isInRoom
            ),
            RoomClearanceClosureLimits.approachLeg(
                firstRecord,
                reboundRecord,
                certifiedAnchor: nil,
                legs: legs,
                shapes: obstacles.shapes,
                isInRoom: obstacles.isInRoom
            ),
            "a closure approach to a replaced chord ignores the original proof"
        )
    }
}
