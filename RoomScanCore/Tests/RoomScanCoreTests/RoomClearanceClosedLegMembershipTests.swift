import Foundation
import XCTest
@testable import RoomScanCore

/// Exact closed-leg membership for mixed-sign zero-offset limits and terminal crosscuts (m1-route-exact-closed-leg-membership-fix).
///
/// Round five found two false widths. A chord with one endpoint exactly on a leg's supporting line was approached through a
/// clamped fraction, so its crossing could lie beyond the leg and still set the width (M1R5-B1 and M1R5-B3). An ordinary
/// first or last crossing also accepted a station a tolerance beyond its leg end. The expected widths below are exact
/// infimums computed by `oracle/chord_oracle.py` and `oracle/chord_variants.py` in the readiness directory. They take the
/// chord from the block corner through the leg's near end and cut it at the triangle edge, with Python `Fraction`
/// arithmetic over the same stored doubles. None of them comes from the engine.
final class RoomClearanceClosedLegMembershipTests: XCTestCase {
    private typealias Point = RoomArchitecturalPlanPoint
    private typealias Band = (color: RoomClearanceColor, label: RoomClearanceLabel)

    /// The sub-band accuracy of a public width. The stored coordinates are near 2.4, so one rounding step is about 4e-16.
    private let accuracy = 2e-15
    private let routeLine = 2.63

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

    /// The round-five scene for one threshold. The apex sits at `(1.5, 2.63 + apexOffset)`, the lower edge ends at
    /// `(1.09, apexZ - 0.41)`, and the block corner sits at `(1.5 + (threshold - shortfall), 2.63 + cornerOffset)`.
    /// `rotation` turns every scene point about the origin, `mirrored` reflects it about `x = 3`, and `walled` adds the
    /// room's wall boundary to an unrotated, unmirrored scene.
    private func makeScene(
        _ threshold: Double,
        shortfall: Double,
        apexOffset: Double,
        cornerOffset: Double,
        rotation: Double = 0,
        walled: Bool = false,
        mirrored: Bool = false
    ) throws -> RoomArchitecturalScene {
        let xr = 1.5 + (threshold - shortfall)
        let apexZ = routeLine + apexOffset
        let cornerZ = routeLine + cornerOffset
        let triangle = [p(1.5, apexZ), p(1.09, apexZ - 0.41), p(1.09, apexZ + 0.41)]
        let block = [p(xr, cornerZ), p(xr + 0.2, cornerZ), p(xr + 0.2, 3.3), p(xr, 3.3)]
        let outline = RouteSceneSupport.rectangle(minX: 0, minZ: 0, maxX: 6, maxZ: 5.3)
        let holes = [(name: "hole.triangle", corners: triangle), (name: "hole.block", corners: block)]
        if rotation == 0, !mirrored {
            if walled {
                return try RouteSceneSupport.walledScene(outline: outline, holes: holes)
            }
            return try RouteSceneSupport.scene(outline: outline, holes: holes)
        }
        let placed = holes.map { (name: $0.name, corners: $0.corners.map { place($0, rotation: rotation, mirrored: mirrored) }) }
        return try RouteSceneSupport.scene(
            outline: outline.map { place($0, rotation: rotation, mirrored: mirrored) },
            holes: placed
        )
    }

    /// Reflects `point` about the line `x = 3` when `mirrored`, then turns it about the origin by `rotation`. The reflection
    /// is one IEEE subtraction, the same as `oracle/mirrored_vertical.py`, so the mirrored stored doubles match the oracle.
    private func place(_ point: Point, rotation: Double, mirrored: Bool) -> Point {
        let reflected = mirrored ? Point(x: 3.0 - point.x, z: point.z) : point
        guard rotation != 0 else {
            return reflected
        }
        return Point(
            x: reflected.x * cos(rotation) - reflected.z * sin(rotation),
            z: reflected.x * sin(rotation) + reflected.z * cos(rotation)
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
        aboveThreshold: [Bool],
        rotation: Double = 0,
        walled: Bool = false,
        mirrored: Bool = false
    ) throws {
        for (index, threshold) in thresholds.enumerated() {
            let message = "\(name), threshold \(threshold.meters)"
            let scene = try makeScene(
                threshold.meters,
                shortfall: shortfall,
                apexOffset: apexOffset,
                cornerOffset: cornerOffset,
                rotation: rotation,
                walled: walled,
                mirrored: mirrored
            )
            let placedRoute = route.map { place($0, rotation: rotation, mirrored: mirrored) }
            try assertMeasurement(
                scene,
                route: placedRoute,
                expected: expected[index],
                band: aboveThreshold[index] ? threshold.above : threshold.below,
                message
            )
        }
    }

    // MARK: Apex on the supporting line, block corner above it (M1R5-B1)

    /// The apex is exactly on the route line, and the block corner sits 3e-8 m above it. The false chord from the apex to
    /// the corner is 0.9143999900 m, which is one shortfall below the threshold. Its crossing lies at the apex, one station
    /// before the leg origin, so it is not a crossing of the leg. The infimum is the chord through the leg origin.
    func testApexOnLineCentredAtThreeE8ReturnsExactInfimumsInEveryBand() throws {
        try assertVariant(
            "centered d=3e-8 sf=1e-8",
            shortfall: 1e-8,
            apexOffset: 0,
            cornerOffset: 3e-8,
            route: centered,
            expected: [0.91440000464843917299, 1.06680000173709036851, 1.21919999979112363150],
            aboveThreshold: [true, true, false]
        )
    }

    func testApexOnLineCentredAtFiveE8ReturnsExactInfimumsInEveryBand() throws {
        try assertVariant(
            "centered d=5e-8 sf=1e-8",
            shortfall: 1e-8,
            apexOffset: 0,
            cornerOffset: 5e-8,
            route: centered,
            expected: [0.91440001441406769886, 1.06680000956181899915, 1.21920000631854067384],
            aboveThreshold: [true, true, true]
        )
    }

    /// The reversed route ends at the same near point, so its infimum is the same chord.
    func testApexOnLineReversedRouteReturnsTheSameInfimum() throws {
        try assertVariant(
            "reversed centered d=3e-8 sf=1e-8",
            shortfall: 1e-8,
            apexOffset: 0,
            cornerOffset: 3e-8,
            route: centered.reversed(),
            expected: [0.91440000464843917299, 1.06680000173709036851, 1.21919999979112363150],
            aboveThreshold: [true, true, false]
        )
    }

    /// The walled room adds the outline's wall boundary, which lies far from the route, so the infimum is unchanged.
    func testApexOnLineWalledRoomReturnsTheSameInfimum() throws {
        try assertVariant(
            "walled centered d=3e-8 sf=1e-8",
            shortfall: 1e-8,
            apexOffset: 0,
            cornerOffset: 3e-8,
            route: centered,
            expected: [0.91440000464843917299, 1.06680000173709036851, 1.21919999979112363150],
            aboveThreshold: [true, true, false],
            walled: true
        )
    }

    /// The whole scene turned by 0.3 and -0.7 radians. Its apex is no longer exactly on the line, so the rounded stored
    /// signs decide the case, and the infimum is the same as the unrotated scene.
    func testApexOnLineRotatedScenesReturnTheSameInfimum() throws {
        for angle in [0.3, -0.7] {
            try assertVariant(
                "rotated \(angle) rad centered d=3e-8 sf=1e-8",
                shortfall: 1e-8,
                apexOffset: 0,
                cornerOffset: 3e-8,
                route: centered,
                expected: [0.91440000464843917299, 1.06680000173709036851, 1.21919999979112363150],
                aboveThreshold: [true, true, false],
                rotation: angle
            )
        }
    }

    /// The short route starts at 1.5001, which is 1e-4 past the apex. Its infimum is the chord through that start, so it
    /// lies one shortfall below each threshold. That differs from the centered chord.
    func testApexOnLineShortRouteReturnsTheChordThroughItsStart() throws {
        try assertVariant(
            "short d=3e-8 sf=1e-8",
            shortfall: 1e-8,
            apexOffset: 0,
            cornerOffset: 3e-8,
            route: short,
            expected: [0.9143999900032814, 1.0667999900028127, 1.219199990002461],
            aboveThreshold: [false, false, false]
        )
    }

    // MARK: Block edge on the supporting line (M1R5-B1 companion)

    /// The block's bottom edge lies exactly on the route line, and the apex is 3e-8 m above it. The chord from the apex to
    /// the block corner is 0.9143999900 m, and it crosses the line at the corner, outside the leg. The infimum runs along
    /// the route line from the triangle's lower-edge crossing to the corner.
    func testBlockEdgeOnLineAtThreeE8ReturnsExactInfimumsInEveryBand() throws {
        try assertVariant(
            "block edge on line d=3e-8 sf=1e-8",
            shortfall: 1e-8,
            apexOffset: 3e-8,
            cornerOffset: 0,
            route: centered,
            expected: [0.91440001999999953597, 1.06680001999999962692, 1.21920001999999971787],
            aboveThreshold: [true, true, true]
        )
    }

    func testBlockEdgeOnLineAtFiveE8ReturnsExactInfimumsInEveryBand() throws {
        try assertVariant(
            "block edge on line d=5e-8 sf=1e-8",
            shortfall: 1e-8,
            apexOffset: 5e-8,
            cornerOffset: 0,
            route: centered,
            expected: [0.91440003999999985851, 1.06680003999999994946, 1.21920004000000004041],
            aboveThreshold: [true, true, true]
        )
    }

    // MARK: Near-corner supporting-line analog

    /// The apex is on the route line and the corner sits 1e-10 m above it. The shortfalls of 1e-11 and 2e-11 are below the
    /// rounding of the route coordinates, so only exact arithmetic separates the true infimum from the false chord.
    func testNearCornerAnalogAtOneE11ShortfallReturnsExactInfimumsInEveryBand() throws {
        try assertVariant(
            "near-corner d=1e-10 sf=1e-11",
            shortfall: 1e-11,
            apexOffset: 0,
            cornerOffset: 1e-10,
            route: centered,
            expected: [0.91440000003882826451, 1.06680000002912334089, 1.21920000002263684280],
            aboveThreshold: [true, true, true]
        )
    }

    func testNearCornerAnalogAtTwoE11ShortfallReturnsExactInfimumsInEveryBand() throws {
        try assertVariant(
            "near-corner d=1e-10 sf=2e-11",
            shortfall: 2e-11,
            apexOffset: 0,
            cornerOffset: 1e-10,
            route: centered,
            expected: [0.91440000002882826369, 1.06680000001912334007, 1.21920000001263684197],
            aboveThreshold: [true, true, true]
        )
    }

    // MARK: Integrated vertical scene

    /// The vertical leg starts at `(1.5005, 2.63)`, and the apex and corner sit `d` above the route line. The chord from the
    /// corner through the leg start is the exact infimum. Its nearer false neighbour from the apex is rejected.
    func testVerticalSceneAtFiveTenthsReturnsExactInfimumsInEveryBand() throws {
        try assertVariant(
            "vertical d=5e-10 sf=5e-10",
            shortfall: 5e-10,
            apexOffset: 5e-10,
            cornerOffset: 5e-10,
            route: vertical,
            expected: [0.9144000000002737, 1.0668000000002342, 1.219200000000205],
            aboveThreshold: [true, true, true]
        )
    }

    func testVerticalSceneAtNinthTenthsReturnsExactInfimumsInEveryBand() throws {
        try assertVariant(
            "vertical d=9e-10 sf=5e-10",
            shortfall: 5e-10,
            apexOffset: 9e-10,
            cornerOffset: 9e-10,
            route: vertical,
            expected: [0.9144000004004925, 1.0668000004004219, 1.2192000004003691],
            aboveThreshold: [true, true, true]
        )
    }

    // MARK: Integrated vertical scene, multi-leg variants

    /// A short leg from `1.5001` to `1.5005` turns down, or turns diagonally down-left. The first origin `1.5001` carries the
    /// infimum, because its chord is shorter than the chord through the interior waypoint `1.5005`, which is the second
    /// leg's origin in both variants. The reversed route ends its last leg at `1.5001`, so that exact end carries it.
    private var shortThenDown: [Point] { [p(1.5001, 2.63), p(1.5005, 2.63), p(1.5005, 0.5)] }
    private var shortThenDiagonal: [Point] { [p(1.5001, 2.63), p(1.5005, 2.63), p(1.4, 0.5)] }
    private var reversedShortThenDown: [Point] { [p(1.5005, 0.5), p(1.5005, 2.63), p(1.5001, 2.63)] }

    /// Checks a short-first route at `d = 5e-10` and `d = 9e-10`. The expected widths are the Fraction infimums through the
    /// first origin `1.5001` in `oracle/vertical_variants.py`. The mirrored oracle in `oracle/mirrored_vertical.py` gives
    /// the same digits.
    private func assertShortStartVariant(
        _ name: String,
        route: [Point],
        rotation: Double = 0,
        mirrored: Bool = false
    ) throws {
        try assertVariant(
            "\(name) d=5e-10",
            shortfall: 5e-10,
            apexOffset: 5e-10,
            cornerOffset: 5e-10,
            route: route,
            expected: [0.9144000000000548, 1.0668000000000466, 1.219200000000041],
            aboveThreshold: [true, true, true],
            rotation: rotation,
            mirrored: mirrored
        )
        try assertVariant(
            "\(name) d=9e-10",
            shortfall: 5e-10,
            apexOffset: 9e-10,
            cornerOffset: 9e-10,
            route: route,
            expected: [0.9144000004000986, 1.0668000004000842, 1.2192000004000736],
            aboveThreshold: [true, true, true],
            rotation: rotation,
            mirrored: mirrored
        )
    }

    func testVerticalShortThenDownReturnsTheShortStartInfimumInEveryBand() throws {
        try assertShortStartVariant("short then down", route: shortThenDown)
    }

    func testVerticalShortThenDiagonalReturnsTheShortStartInfimumInEveryBand() throws {
        try assertShortStartVariant("short then diagonal", route: shortThenDiagonal)
    }

    func testVerticalReversedShortRouteReturnsTheShortStartInfimumInEveryBand() throws {
        try assertShortStartVariant("reversed short then down", route: reversedShortThenDown)
    }

    func testVerticalShortThenDownRotatedReturnsTheSameInfimum() throws {
        try assertShortStartVariant("short then down rotated 0.3", route: shortThenDown, rotation: 0.3)
        try assertShortStartVariant("short then down rotated -0.7", route: shortThenDown, rotation: -0.7)
    }

    func testVerticalShortThenDownMirroredReturnsTheSameInfimum() throws {
        try assertShortStartVariant("short then down mirrored", route: shortThenDown, mirrored: true)
    }

    /// The single vertical leg reversed ends exactly at the origin `1.5005`, so that end is included and carries the infimum.
    func testVerticalSceneReversedReturnsTheLegOriginInfimum() throws {
        try assertVariant(
            "reversed vertical d=5e-10",
            shortfall: 5e-10,
            apexOffset: 5e-10,
            cornerOffset: 5e-10,
            route: [p(1.5005, 0.5), p(1.5005, 2.63)],
            expected: [0.9144000000002737, 1.0668000000002342, 1.219200000000205],
            aboveThreshold: [true, true, true]
        )
        try assertVariant(
            "reversed vertical d=9e-10",
            shortfall: 5e-10,
            apexOffset: 9e-10,
            cornerOffset: 9e-10,
            route: [p(1.5005, 0.5), p(1.5005, 2.63)],
            expected: [0.9144000004004925, 1.0668000004004219, 1.2192000004003691],
            aboveThreshold: [true, true, true]
        )
    }

    // MARK: Candidate level

    /// The false chord from the apex to the block corner must not be an approach to the leg, however the leg is approached.
    func testApexToCornerChordIsNotApproachedThroughItsOutOfLegApex() throws {
        let scene = try makeScene(0.9144, shortfall: 1e-8, apexOffset: 0, cornerOffset: 3e-8)
        let obstacles = RoomClearanceObstacles(scene: scene)
        let leg = RoomClearanceCrosscut.Leg(from: centered[0], to: centered[1])
        let apex = p(1.5, 2.63)
        let corner = p(1.5 + (0.9144 - 1e-8), 2.63 + 3e-8)
        XCTAssertNil(RoomClearanceClosureLimits.approachLeg(
            RoomClearanceEndpoint.stored(apex),
            RoomClearanceEndpoint.stored(corner),
            legs: [leg],
            shapes: obstacles.shapes,
            isInRoom: obstacles.isInRoom
        ))
        XCTAssertNil(RoomClearanceClosureLimits.approachLeg(
            RoomClearanceEndpoint.stored(corner),
            RoomClearanceEndpoint.stored(apex),
            legs: [leg],
            shapes: obstacles.shapes,
            isInRoom: obstacles.isInRoom
        ), "reversed endpoint order")
    }

    /// The near-corner analog has the same false apex-to-corner chord, one shortfall below the threshold. Both shortfalls
    /// below the coordinate rounding are checked, in both endpoint orders for `approachLeg`.
    func testNearCornerApexToCornerChordIsNotAClosureCandidate() throws {
        for shortfall in [1e-11, 2e-11] {
            let scene = try makeScene(0.9144, shortfall: shortfall, apexOffset: 0, cornerOffset: 1e-10)
            let obstacles = RoomClearanceObstacles(scene: scene)
            let leg = RoomClearanceCrosscut.Leg(from: centered[0], to: centered[1])
            let apex = p(1.5, 2.63)
            let corner = p(1.5 + (0.9144 - shortfall), 2.63 + 1e-10)
            XCTAssertNil(RoomClearanceClosureLimits.approachLeg(
                RoomClearanceEndpoint.stored(apex),
                RoomClearanceEndpoint.stored(corner),
                legs: [leg],
                shapes: obstacles.shapes,
                isInRoom: obstacles.isInRoom
            ), "shortfall \(shortfall)")
            XCTAssertNil(RoomClearanceClosureLimits.approachLeg(
                RoomClearanceEndpoint.stored(corner),
                RoomClearanceEndpoint.stored(apex),
                legs: [leg],
                shapes: obstacles.shapes,
                isInRoom: obstacles.isInRoom
            ), "shortfall \(shortfall), reversed endpoint order")
            let limits = RoomClearanceClosureLimits.candidates(legs: [leg], shapes: obstacles.shapes, isInRoom: obstacles.isInRoom)
            XCTAssertFalse(
                limits.contains { candidate in
                    (candidate.first == apex && candidate.second == corner) || (candidate.first == corner && candidate.second == apex)
                },
                "no closure candidate may join the apex to the block corner, shortfall \(shortfall)"
            )
        }
    }

    // MARK: Mixed-sign zero-offset station membership

    /// The apex is exactly on the route line at `apexX`, and the corner is 3e-8 m above the line. The leg runs from 1.8 to 2.1.
    /// Only an apex whose exact station lies in the closed leg may approach it. One representable step before the origin is
    /// out of the leg, and the origin and one step inside it are in. Callers check each case in both endpoint orders by
    /// passing `reversed` as false and then true.
    private func mixedSignApproach(apexX: Double, cornerX: Double = 2.5, reversed: Bool = false) throws -> Int? {
        let triangle = [p(apexX, routeLine), p(1.39, routeLine - 0.41), p(1.39, routeLine + 0.41)]
        let block = [p(cornerX, routeLine + 3e-8), p(2.7, routeLine + 3e-8), p(2.7, 3.3), p(cornerX, 3.3)]
        let scene = try RouteSceneSupport.scene(
            outline: RouteSceneSupport.rectangle(minX: 0, minZ: 0, maxX: 6, maxZ: 5.3),
            holes: [(name: "hole.triangle", corners: triangle), (name: "hole.block", corners: block)]
        )
        let obstacles = RoomClearanceObstacles(scene: scene)
        let leg = RoomClearanceCrosscut.Leg(from: centered[0], to: centered[1])
        let apex = RoomClearanceEndpoint.stored(p(apexX, routeLine))
        let corner = RoomClearanceEndpoint.stored(p(cornerX, routeLine + 3e-8))
        return RoomClearanceClosureLimits.approachLeg(
            reversed ? corner : apex,
            reversed ? apex : corner,
            legs: [leg],
            shapes: obstacles.shapes,
            isInRoom: obstacles.isInRoom
        )
    }

    func testZeroSignApexOneStepBeforeTheLegOriginIsRejected() throws {
        let outside = 1.8.nextDown
        XCTAssertNil(try mixedSignApproach(apexX: outside), "exact station before the origin")
        XCTAssertNil(try mixedSignApproach(apexX: outside, reversed: true), "exact station before the origin, reversed")
    }

    func testZeroSignApexExactlyAtTheLegOriginIsAccepted() throws {
        XCTAssertEqual(try mixedSignApproach(apexX: 1.8), 0, "exact origin is a closed-leg end")
        XCTAssertEqual(try mixedSignApproach(apexX: 1.8, reversed: true), 0, "exact origin is a closed-leg end, reversed")
    }

    func testZeroSignApexOneStepInsideTheLegOriginIsAccepted() throws {
        XCTAssertEqual(try mixedSignApproach(apexX: 1.8.nextUp), 0, "representable station just inside the leg")
        XCTAssertEqual(try mixedSignApproach(apexX: 1.8.nextUp, reversed: true), 0, "representable station just inside, reversed")
    }

    /// The apex sits on the route line 1e-12 inside the far end, and the block corner sits beyond the end. Their projections
    /// overlap in 1e-12, which is below the length tolerance. The exact overlap is positive and the apex station lies in the
    /// closed leg, so the approach is admitted. A rounded tolerance test on the overlap would reject it.
    func testZeroSignApexJustInsideTheFarEndWithOverlapBelowTheToleranceIsAdmitted() throws {
        XCTAssertEqual(try mixedSignApproach(apexX: 2.1 - 1e-12, cornerX: 2.5), 0, "overlap below the length tolerance")
        XCTAssertEqual(
            try mixedSignApproach(apexX: 2.1 - 1e-12, cornerX: 2.5, reversed: true),
            0,
            "overlap below the length tolerance, reversed"
        )
    }

    /// The apex sits on the route line 1 to 12 representable steps inside the far end. Each has an approach that crosses the
    /// leg inside its end, so each is admitted. The nearby aims must reach the scale of one step at this coordinate, or
    /// the apex one or two steps inside is rejected.
    func testZeroSignApexRepresentableStepsInsideTheFarEndAreAdmitted() throws {
        var apexX = 2.1
        for step in 1...12 {
            apexX = apexX.nextDown
            XCTAssertEqual(try mixedSignApproach(apexX: apexX, cornerX: 2.5), 0, "\(step) representable steps inside the far end")
            XCTAssertEqual(
                try mixedSignApproach(apexX: apexX, cornerX: 2.5, reversed: true),
                0,
                "\(step) representable steps inside the far end, reversed"
            )
        }
    }

    /// The apex exactly at the far end, 2.1, has no positive projected overlap with the leg: the corner projects beyond the
    /// end, so the overlap is the single point 2.1. Every local approach of the apex crosses the line beyond the far end,
    /// so no approach exists. This is the correct behaviour, not a tolerance decision. The apex one representable step
    /// beyond the end is rejected for the same reason.
    func testZeroSignApexExactlyAtTheFarEndHasNoPositiveOverlapAndIsRejected() throws {
        XCTAssertNil(try mixedSignApproach(apexX: 2.1), "apex exactly at the far end, no positive overlap")
        XCTAssertNil(try mixedSignApproach(apexX: 2.1, reversed: true), "apex exactly at the far end, reversed")
    }

    func testZeroSignApexJustBeyondTheFarEndIsRejected() throws {
        let beyond = 2.1.nextUp
        XCTAssertNil(try mixedSignApproach(apexX: beyond), "representable station just beyond the far end")
        XCTAssertNil(try mixedSignApproach(apexX: beyond, reversed: true), "representable station just beyond, reversed")
    }

    // MARK: Independent discriminator for the approach tolerance (M6)

    /// A chord from the leg's far end `(1, 0)` to the block corner `(0.9, 0.5)` projects onto the leg over `[0.9, 1]`, so it
    /// has positive overlap. Every valid approach crosses the leg's line strictly beyond the far end, so none is admitted.
    /// A tolerance membership test accepts the station `1 + 7.8125e-10`, which is exactly `7.8125e-10` beyond the end and
    /// within the length tolerance. The Fraction witness that reaches it is the offset `s = 1666667/938666920000000` along
    /// the triangle's edge from `(1, 0)` and `e = 1e-7` along the block edge from `(0.9, 0.5)`, as checked independently in
    /// `oracle/m6_discriminator.py`. The mutant must fail here in both endpoint orders.
    func testApproachStationBeyondTheFarEndByAToleranceStepIsRejectedInBothOrders() throws {
        let scene = try RouteSceneSupport.scene(
            outline: RouteSceneSupport.rectangle(minX: 0, minZ: -1, maxX: 2, maxZ: 1),
            holes: [
                (name: "hole.triangle", corners: [p(1, 0), p(1.3, -0.4), p(0.5, 0)]),
                (name: "hole.block", corners: [p(0.9, 0.5), p(0.9, 0.8), p(0.5, 0.8), p(0.5, 0.5)]),
            ]
        )
        let obstacles = RoomClearanceObstacles(scene: scene)
        let leg = RoomClearanceCrosscut.Leg(from: RouteSceneSupport.point(0, 0), to: RouteSceneSupport.point(1, 0))
        let farEnd = RoomClearanceEndpoint.stored(p(1, 0))
        let blockCorner = RoomClearanceEndpoint.stored(p(0.9, 0.5))
        XCTAssertNil(RoomClearanceClosureLimits.approachLeg(
            farEnd,
            blockCorner,
            legs: [leg],
            shapes: obstacles.shapes,
            isInRoom: obstacles.isInRoom
        ), "far-end chord, approached only beyond the end")
        XCTAssertNil(RoomClearanceClosureLimits.approachLeg(
            blockCorner,
            farEnd,
            legs: [leg],
            shapes: obstacles.shapes,
            isInRoom: obstacles.isInRoom
        ), "far-end chord, reversed endpoint order")
    }

    // MARK: Terminal crosscuts keep exact closed-leg membership

    /// A two-leg route from `(0, 0)` to `(1, 0)` and then to `(1, 1)`. The first leg starts at the origin and the last leg
    /// ends at `(1, 1)`. Both terminal ends are exact, so a crossing beyond either end is rejected however small the gap.
    private let terminalLegs = [
        RoomClearanceCrosscut.Leg(from: RouteSceneSupport.point(0, 0), to: RouteSceneSupport.point(1, 0)),
        RoomClearanceCrosscut.Leg(from: RouteSceneSupport.point(1, 0), to: RouteSceneSupport.point(1, 1)),
    ]

    private func crossed(_ first: Point, _ second: Point) -> Int? {
        RoomClearanceCrosscut.crossedLeg(first, second, legs: terminalLegs)
    }

    func testFirstLegCrossingOneToleranceBandBehindItsOriginIsRejected() {
        XCTAssertNil(crossed(p(-1e-12, 1), p(-1e-12, -1)), "crossing 1e-12 behind the route start")
        XCTAssertNil(crossed(p(-1e-12, -1), p(-1e-12, 1)), "reversed endpoint order")
    }

    func testFirstLegCrossingExactlyAtItsOriginIsAccepted() {
        XCTAssertEqual(crossed(p(0, 1), p(0, -1)), 0, "exact route start")
        XCTAssertEqual(crossed(p(0, -1), p(0, 1)), 0, "exact route start, reversed")
    }

    func testFirstLegCrossingJustInsideItsOriginIsAccepted() {
        let inside = 0x1p-52
        XCTAssertEqual(crossed(p(inside, 1), p(inside, -1)), 0, "representable station just inside the route start")
        XCTAssertEqual(crossed(p(inside, -1), p(inside, 1)), 0, "reversed endpoint order")
    }

    func testLastLegCrossingOneToleranceBandBeyondItsEndIsRejected() {
        let beyond = 1 + 1e-12
        XCTAssertNil(crossed(p(0.5, beyond), p(1.5, beyond)), "crossing 1e-12 beyond the route end")
        XCTAssertNil(crossed(p(1.5, beyond), p(0.5, beyond)), "reversed endpoint order")
    }

    func testLastLegCrossingExactlyAtItsEndIsAccepted() {
        XCTAssertEqual(crossed(p(0.5, 1), p(1.5, 1)), 1, "exact route end")
        XCTAssertEqual(crossed(p(1.5, 1), p(0.5, 1)), 1, "exact route end, reversed")
    }

    /// The last station representable inside the end is accepted, and the first representable station beyond it is not.
    func testLastLegCrossingAtRepresentableNeighboursOfItsEndIsDecidedExactly() {
        let inside = 1.0.nextDown
        let outside = 1.0.nextUp
        XCTAssertEqual(crossed(p(0.5, inside), p(1.5, inside)), 1, "just inside the route end")
        XCTAssertEqual(crossed(p(1.5, inside), p(0.5, inside)), 1, "just inside the route end, reversed")
        XCTAssertNil(crossed(p(0.5, outside), p(1.5, outside)), "just beyond the route end")
        XCTAssertNil(crossed(p(1.5, outside), p(0.5, outside)), "just beyond the route end, reversed")
    }

    // MARK: Rational provenance of exact chord points

    /// The exact point `(k x, k z) / k`, with the numerators and the common denominator `k` each an exact expansion.
    private func scaled(_ point: Point, by k: Double) -> RoomClearanceRationalPoint {
        RoomClearanceRationalPoint(
            x: RoomClearanceExactArithmetic.product(RoomClearanceExactArithmetic.expansion(k), RoomClearanceExactArithmetic.expansion(point.x)),
            z: RoomClearanceExactArithmetic.product(RoomClearanceExactArithmetic.expansion(k), RoomClearanceExactArithmetic.expansion(point.z)),
            d: RoomClearanceExactArithmetic.expansion(k)
        )
    }

    /// Chords across the leg `(0, 0)` to `(1, 0)`, with their expected membership. They cover the exact ends, representable
    /// neighbours just inside and just outside each end, and a perpendicular chord.
    private let membershipCases: [(name: String, first: Point, second: Point, expected: Bool)] = [
        ("exact origin", RouteSceneSupport.point(0, 1), RouteSceneSupport.point(0, -1), true),
        ("representable neighbour just inside the origin", RouteSceneSupport.point(0x1p-52, 1), RouteSceneSupport.point(0x1p-52, -1), true),
        ("representable neighbour just outside the origin", RouteSceneSupport.point(-0x1p-52, 1), RouteSceneSupport.point(-0x1p-52, -1), false),
        ("exact end", RouteSceneSupport.point(1, 1), RouteSceneSupport.point(1, -1), true),
        ("representable neighbour just inside the end", RouteSceneSupport.point(1.0.nextDown, 1), RouteSceneSupport.point(1.0.nextDown, -1), true),
        ("representable neighbour just outside the end", RouteSceneSupport.point(1.0.nextUp, 1), RouteSceneSupport.point(1.0.nextUp, -1), false),
    ]

    /// A rational chord point classifies exactly like its stored point for every nonzero denominator, including nonunit and
    /// negative ones, and for mixed denominators on the two endpoints. The cases cover the exact leg ends, representable
    /// neighbours just inside and just outside each end, and both endpoint orders.
    func testScaledDenominatorRationalChordsClassifyLikeTheirStoredValues() {
        let leg = RoomClearanceCrosscut.Leg(from: RouteSceneSupport.point(0, 0), to: RouteSceneSupport.point(1, 0))
        let denominators: [Double] = [1, 3, -3, -7, 0.5]
        for testCase in membershipCases {
            XCTAssertEqual(
                RoomClearanceClosureLimits.crossesClosedLeg(testCase.first, testCase.second, leg: leg),
                testCase.expected,
                "stored \(testCase.name)"
            )
            XCTAssertEqual(
                RoomClearanceClosureLimits.crossesClosedLeg(testCase.second, testCase.first, leg: leg),
                testCase.expected,
                "stored \(testCase.name), reversed"
            )
            for first in denominators {
                for second in denominators {
                    let rationalFirst = scaled(testCase.first, by: first)
                    let rationalSecond = scaled(testCase.second, by: second)
                    let message = "\(testCase.name), denominators \(first) and \(second)"
                    XCTAssertEqual(
                        RoomClearanceClosureLimits.crossesClosedLeg(rationalFirst, rationalSecond, leg: leg),
                        testCase.expected,
                        message
                    )
                    XCTAssertEqual(
                        RoomClearanceClosureLimits.crossesClosedLeg(rationalSecond, rationalFirst, leg: leg),
                        testCase.expected,
                        "\(message), reversed"
                    )
                }
            }
        }
    }

    /// Exact isometries with stored double coordinates: quarter and half turns and reflections, which only swap and negate
    /// coordinates. A leg and its chords moved by one of them keep their membership, so every expectation is unchanged.
    /// The leg is also taken in both orientations, and each chord is checked stored and with non-unit or negative
    /// denominators, in both endpoint orders.
    private let exactIsometries: [(name: String, apply: (Point) -> Point)] = [
        ("identity", { $0 }),
        ("quarter turn", { Point(x: -$0.z, z: $0.x) }),
        ("half turn", { Point(x: -$0.x, z: -$0.z) }),
        ("reflection in the leg line", { Point(x: $0.x, z: -$0.z) }),
        ("reflection across the diagonal", { Point(x: $0.z, z: $0.x) }),
    ]

    func testExactIsometriesKeepRationalChordMembership() {
        let denominators: [Double] = [1, -3, 0.5]
        for isometry in exactIsometries {
            let origin = isometry.apply(RouteSceneSupport.point(0, 0))
            let end = isometry.apply(RouteSceneSupport.point(1, 0))
            for leg in [
                RoomClearanceCrosscut.Leg(from: origin, to: end),
                RoomClearanceCrosscut.Leg(from: end, to: origin),
            ] {
                for testCase in membershipCases {
                    let first = isometry.apply(testCase.first)
                    let second = isometry.apply(testCase.second)
                    let message = "\(isometry.name), \(testCase.name)"
                    XCTAssertEqual(
                        RoomClearanceClosureLimits.crossesClosedLeg(first, second, leg: leg),
                        testCase.expected,
                        message
                    )
                    XCTAssertEqual(
                        RoomClearanceClosureLimits.crossesClosedLeg(second, first, leg: leg),
                        testCase.expected,
                        "\(message), reversed"
                    )
                    for firstDenominator in denominators {
                        for secondDenominator in denominators {
                            let rationalFirst = scaled(first, by: firstDenominator)
                            let rationalSecond = scaled(second, by: secondDenominator)
                            let scaledMessage = "\(message), denominators \(firstDenominator) and \(secondDenominator)"
                            XCTAssertEqual(
                                RoomClearanceClosureLimits.crossesClosedLeg(rationalFirst, rationalSecond, leg: leg),
                                testCase.expected,
                                scaledMessage
                            )
                            XCTAssertEqual(
                                RoomClearanceClosureLimits.crossesClosedLeg(rationalSecond, rationalFirst, leg: leg),
                                testCase.expected,
                                "\(scaledMessage), reversed"
                            )
                        }
                    }
                }
            }
        }
    }
}
