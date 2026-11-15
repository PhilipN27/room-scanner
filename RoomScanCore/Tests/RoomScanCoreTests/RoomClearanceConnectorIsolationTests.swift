import Foundation
import XCTest
@testable import RoomScanCore

/// Strict isolation of the connector that supplies the d = 5e-10 centered widths, and the exact topology it depends on.
///
/// The scene is the round-four triangle and block, with the apex `d` above the route line and the block corner `d`
/// above it. The closed-form chord runs from a point `P` on the apex's lower edge to the block corner `Q`, and it passes
/// exactly through the leg's start station. Its lower endpoint lies within the 1e-9 tolerance of the route line, so
/// ordinary crossing rejects it. The closure-limit path approaches it through its own endpoints instead. No
/// supporting-line candidate exists, because the route line crosses only one polygon edge.
///
/// The controls below state each fact separately, so a mutation of one rule fails the claim it supports.
final class RoomClearanceConnectorIsolationTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint

    private let routeLine = 2.63
    private let apexX = 1.5
    private let shortfall = 5e-10
    private let centeredStart = 1.8
    private let centeredEnd = 2.1

    private struct Band {
        let inches: Double
        let color: RoomClearanceColor
        let label: RoomClearanceLabel
    }

    private let bands = [
        Band(inches: 36, color: .amber, label: .minimumCompliant),
        Band(inches: 42, color: .amber, label: .warning),
        Band(inches: 48, color: .green, label: .optimal),
    ]

    private func p(_ x: Double, _ z: Double) -> Point {
        RouteSceneSupport.point(x, z)
    }

    private var centeredLeg: RoomClearanceCrosscut.Leg {
        RoomClearanceCrosscut.Leg(from: p(centeredStart, routeLine), to: p(centeredEnd, routeLine))
    }

    /// The block corner station `xr` for a width `shortfall` below `inches`.
    private func cornerStation(inches: Double) throws -> Double {
        1.5 + (try RoomArchitecturalUnits.meters(fromInches: inches) - shortfall)
    }

    /// The round-four scene. The apex sits `apexOffset` above the route line, and the block corner sits `cornerOffset`
    /// above it.
    private func scene(inches: Double, apexOffset: Double, cornerOffset: Double) throws -> RoomArchitecturalScene {
        let xr = try cornerStation(inches: inches)
        let apexZ = routeLine + apexOffset
        let cornerZ = routeLine + cornerOffset
        let triangle = [p(apexX, apexZ), p(1.09, apexZ - 0.41), p(1.09, apexZ + 0.41)]
        let block = [p(xr, cornerZ), p(xr + 0.2, cornerZ), p(xr + 0.2, 3.3), p(xr, 3.3)]
        return try RouteSceneSupport.scene(
            outline: RouteSceneSupport.rectangle(minX: 0, minZ: 0, maxX: 6, maxZ: 5.3),
            holes: [(name: "hole.triangle", corners: triangle), (name: "hole.block", corners: block)]
        )
    }

    /// The closed-form chord offset `t = W d / (reach - d)` for the centered leg, where `reach = W + apex - start`.
    private func closedFormOffset(inches: Double, height d: Double) throws -> Double {
        let width = try cornerStation(inches: inches) - apexX
        let reach = width + apexX - centeredStart
        return width * d / (reach - d)
    }

    /// True when the connector's endpoints are `first` and `second` in either order, within `accuracy`.
    private func connects(_ connector: RoomClearanceCrosscut.Connector, _ first: Point, _ second: Point) -> Bool {
        let accuracy = 1e-12
        func near(_ a: Point, _ b: Point) -> Bool {
            abs(a.x - b.x) <= accuracy && abs(a.z - b.z) <= accuracy
        }
        return (near(connector.first, first) && near(connector.second, second))
            || (near(connector.first, second) && near(connector.second, first))
    }

    // MARK: Strict isolation at d = 5e-10

    /// Every stated fact about the d = 5e-10 connector, at each threshold on the centered route:
    /// - the connector is a member of the connector family, with endpoints `P` and `Q`;
    /// - ordinary crossing rejects it, because `P` lies within tolerance of the route line;
    /// - it is a free crosscut;
    /// - the closure-limit path admits it through leg index 0;
    /// - no supporting-line candidate supplies it, so the supporting-line list is empty;
    /// - the public width is the closed form, and its band is the one above the threshold.
    func testFiveNanometerConnectorIsStrictlyIsolatedAndSuppliesTheCenteredWidth() throws {
        let d = 5e-10
        let leg = centeredLeg
        for band in bands {
            let message = "centered, \(band.inches) inches, d=\(d)"
            let scene = try scene(inches: band.inches, apexOffset: d, cornerOffset: d)
            let obstacles = RoomClearanceObstacles(scene: scene)
            let t = try closedFormOffset(inches: band.inches, height: d)
            let xr = try cornerStation(inches: band.inches)
            let apexP = p(apexX - t, routeLine + d - t)
            let blockQ = p(xr, routeLine + d)

            let connectors = RoomClearanceCrosscut.connectors(obstacles.shapes, legs: [leg])
            let member = try XCTUnwrap(
                connectors.first { connects($0, apexP, blockQ) },
                "membership: \(message)"
            )
            XCTAssertNil(
                RoomClearanceCrosscut.crossedLeg(member.first, member.second, legs: [leg]),
                "ordinary crossing must reject the connector: \(message)"
            )
            XCTAssertTrue(
                RoomClearanceCrosscut.isFreeCrosscut(member.first, member.second, shapes: obstacles.shapes, isInRoom: obstacles.isInRoom),
                "free space: \(message)"
            )
            XCTAssertEqual(
                RoomClearanceClosureLimits.approachLeg(
                    member.first,
                    member.second,
                    legs: [leg],
                    shapes: obstacles.shapes,
                    isInRoom: obstacles.isInRoom
                ),
                0,
                "closure-limit admission: \(message)"
            )
            XCTAssertTrue(
                RoomClearanceClosureLimits.candidates(legs: [leg], shapes: obstacles.shapes, isInRoom: obstacles.isInRoom).isEmpty,
                "no supporting-line candidate may supply the connector or the public result: \(message)"
            )

            let expected = hypot(xr - apexX + t, t)
            let measurement = try XCTUnwrap(
                RouteSceneSupport.evaluate(scene, [p(centeredStart, routeLine), p(centeredEnd, routeLine)]).measurement,
                message
            )
            XCTAssertEqual(measurement.measuredMeters, expected, accuracy: 1e-12, message)
            XCTAssertEqual(measurement.color, band.color, message)
            XCTAssertEqual(measurement.label, band.label, message)
        }
    }

    // MARK: Leg-disjoint opposite-side connector

    /// At 48 inches and d = 5e-9 the apex-to-corner connector crosses the route line at x = 2.1096, past the leg end at
    /// 2.1. It is leg-disjoint, so ordinary crossing and closure-limit approach both reject it. The closure-limit path
    /// must not clamp its crossing into the leg. At 36 inches the same connector crosses inside the leg, so it is ordinary.
    func testLegDisjointOppositeSideConnectorIsRejectedNotClampedIntoTheLeg() throws {
        let d = 5e-9
        let leg = centeredLeg
        for inches in [36.0, 42.0, 48.0] {
            let message = "opposite sides, \(inches) inches"
            let scene = try scene(inches: inches, apexOffset: d, cornerOffset: -d)
            let obstacles = RoomClearanceObstacles(scene: scene)
            let xr = try cornerStation(inches: inches)
            let apex = p(apexX, routeLine + d)
            let corner = p(xr, routeLine - d)
            let connectors = RoomClearanceCrosscut.connectors(obstacles.shapes, legs: [leg])
            let member = try XCTUnwrap(connectors.first { connects($0, apex, corner) }, "membership: \(message)")
            if inches < 48 {
                XCTAssertEqual(RoomClearanceCrosscut.crossedLeg(member.first, member.second, legs: [leg]), 0, message)
            } else {
                XCTAssertNil(RoomClearanceCrosscut.crossedLeg(member.first, member.second, legs: [leg]), message)
                XCTAssertNil(
                    RoomClearanceClosureLimits.approachLeg(
                        member.first,
                        member.second,
                        legs: [leg],
                        shapes: obstacles.shapes,
                        isInRoom: obstacles.isInRoom
                    ),
                    message
                )
            }
        }
    }

    // MARK: Exact anchored line hits

    /// A line through the apex toward the leg end passes just below the block corner, within tolerance of the block's
    /// left edge. The exact classification of that edge's endpoints is same-side, so the line contributes no block hit.
    func testAnchoredLineThroughTheApexPassingBelowTheBlockCornerHasNoBlockHit() throws {
        let d = 5e-10
        let scene = try scene(inches: 36, apexOffset: d, cornerOffset: d)
        let obstacles = RoomClearanceObstacles(scene: scene)
        let apex = p(apexX, routeLine + d)
        let end = p(centeredEnd, routeLine)
        let offset = RoomClearanceGeometry.subtract(end, apex)
        let direction = RoomClearanceGeometry.scale(offset, 1 / RoomClearanceGeometry.length(offset))
        let hits = RoomClearanceCrosscut.exactAnchoredLineHits(origin: apex, direction: direction, shapes: obstacles.shapes)
        let xr = try cornerStation(inches: 36)
        for hit in hits {
            XCTAssertLessThan(hit.point.x, xr - 1e-3, "no hit on the block's left edge extension, which passes below its corner")
        }
    }

    /// The block corner's line through the leg start crosses the apex's lower edge at the closed-form point `P`. That
    /// edge endpoint crossing is a genuine hit, and it must still be found after the exact classification.
    func testAnchoredLineFromTheBlockCornerThroughTheLegStartHitsTheApexEdge() throws {
        let d = 5e-10
        let scene = try scene(inches: 36, apexOffset: d, cornerOffset: d)
        let obstacles = RoomClearanceObstacles(scene: scene)
        let xr = try cornerStation(inches: 36)
        let corner = p(xr, routeLine + d)
        let start = p(centeredStart, routeLine)
        let offset = RoomClearanceGeometry.subtract(start, corner)
        let direction = RoomClearanceGeometry.scale(offset, 1 / RoomClearanceGeometry.length(offset))
        let hits = RoomClearanceCrosscut.exactAnchoredLineHits(origin: corner, direction: direction, shapes: obstacles.shapes)
        let t = try closedFormOffset(inches: 36, height: d)
        let expected = p(apexX - t, routeLine + d - t)
        XCTAssertTrue(
            hits.contains { abs($0.point.x - expected.x) <= 1e-12 && abs($0.point.z - expected.z) <= 1e-12 },
            "the closed-form apex-edge point must be an exact anchored hit"
        )
    }

    /// Points on the line within the rounding band keep their stored coordinates bit for bit. A collinear edge keeps both
    /// of its stored endpoints. No hit is a computed value that differs from a stored corner.
    func testAnchoredLineHitsKeepStoredCoordinatesOfOnLineEndpointsExactly() throws {
        let corners = [p(0, 0), p(1, 0), p(1, 1), p(0, 1)]
        let owner = RoomClearanceObstructionID(kind: .floorHole, identifier: try RouteSceneSupport.identifier("square"))
        let shapes: [RoomClearanceShape] = [.polygon(corners: corners, edgeOwners: Array(repeating: owner, count: 4), owner: owner)]
        let hits = RoomClearanceCrosscut.exactAnchoredLineHits(origin: p(2, 0), direction: p(-1, 0), shapes: shapes)
        XCTAssertFalse(hits.isEmpty)
        for hit in hits {
            XCTAssertTrue(
                corners.contains { $0.x == hit.point.x && $0.z == hit.point.z }
                    || hit.point.z == 0 && (hit.point.x == 1 || hit.point.x == 0),
                "hit \(hit.point) must be a stored coordinate or an exact crossing"
            )
        }
        let stored = hits.filter { $0.point.z == 0 }.map(\.point)
        XCTAssertTrue(stored.contains(p(1, 0)), "the on-line stored corner (1, 0) is a hit")
        XCTAssertTrue(stored.contains(p(0, 0)), "the on-line stored corner (0, 0) is a hit")
    }

    // MARK: Exact free-space admission

    /// A chord that crosses the square's bottom edge line at x = 1 + 5e-10, beyond the corner (1, 0), misses the square.
    /// Its endpoints relative to the bottom and right edges are same-side, so exact topology admits it. A tolerance
    /// extension of those edges would reject it.
    func testChordPassingFiveNanometersBeyondAnEdgeEndpointIsFree() throws {
        let corners = [p(0, 0), p(1, 0), p(1, 1), p(0, 1)]
        let owner = RoomClearanceObstructionID(kind: .floorHole, identifier: try RouteSceneSupport.identifier("square"))
        let shapes: [RoomClearanceShape] = [.polygon(corners: corners, edgeOwners: Array(repeating: owner, count: 4), owner: owner)]
        let first = p(5e-10, -1)
        let second = p(2 + 5e-10, 1)
        XCTAssertTrue(
            RoomClearanceCrosscut.isFreeCrosscut(first, second, shapes: shapes, isInRoom: { _ in true }),
            "the chord passes beyond (1, 0) and misses the square"
        )
    }

    /// A chord that crosses the square's bottom edge inside its extent is not free, and neither is a chord that enters
    /// the square through the edge's interior.
    func testChordCrossingAnEdgeInsideItsExtentIsNotFree() throws {
        let corners = [p(0, 0), p(1, 0), p(1, 1), p(0, 1)]
        let owner = RoomClearanceObstructionID(kind: .floorHole, identifier: try RouteSceneSupport.identifier("square"))
        let shapes: [RoomClearanceShape] = [.polygon(corners: corners, edgeOwners: Array(repeating: owner, count: 4), owner: owner)]
        XCTAssertFalse(
            RoomClearanceCrosscut.isFreeCrosscut(p(0.5, -1), p(0.5, 1), shapes: shapes, isInRoom: { _ in true }),
            "a chord through the bottom edge's interior is not free"
        )
    }
}
