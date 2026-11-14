import Foundation

/// Evaluates planning clearance for public routes, 60-inch turning spaces, Rx workflow lanes, and
/// door swings.
///
/// Every method derives its geometry from the scene it receives and returns a result that carries
/// the planning disclaimer. Nothing is stored, so identical scenes give identical results, and
/// every obstruction list is sorted in `RoomClearanceObstructionID` order.
///
/// Measurement rules:
/// - A public route's clear width is the narrowest passage across its waypoints. At each station,
///   two rays run perpendicular to the leg, and the width is the sum of their distances to the
///   nearest walls, jambs, columns, fixtures, and holes. The minimum is exact for polygon
///   obstructions. Round columns are refined numerically within each interval.
/// - A turning space passes when its disk has no positive-area intrusion (area above
///   `RoomArchitecturalPlanGeometry.areaTolerance`) and lies inside the room outline.
/// - A workflow lane is the closest distance between a pharmacist bench and one drug bay or
///   will-call rack, measured polygon to polygon.
/// - Public-route bands and workflow-lane minima compare the measured canonical-meter value
///   directly with the exact threshold. No length tolerance is added to a width or distance, so a
///   positive shortfall below a threshold is never approved. Length and area tolerances only govern
///   topology and degeneracy, such as touching edges and zero-width gauges.
/// - A swing is the exact 90 degree sweep of each leaf, with a true arc. It collides when its area
///   overlaps any obstruction or another door's sweep by more than the area tolerance. Inscribed
///   polygons are only reported geometry and never decide a collision.
public enum RoomClearanceValidator {
    typealias Point = RoomArchitecturalPlanPoint
    typealias Geometry = RoomClearanceGeometry

    private static let rackFixtures: Set<RoomPharmacyFixtureID> = [.rxDrugBay, .rxWillCall]

    // MARK: Public routes

    /// Evaluates the clear width of a public route through `waypoints`, in order.
    public static func evaluatePublicRoute(
        id: RoomArchitecturalIdentifier,
        waypoints: [RoomArchitecturalPlanPoint],
        in scene: RoomArchitecturalScene
    ) -> RoomClearanceResult {
        let subject = RoomClearanceSubject.route(id)
        let obstacles = RoomClearanceObstacles(scene: scene)
        guard !obstacles.outlines.isEmpty else {
            return missingBoundary(subject)
        }
        guard waypoints.count >= 2, waypoints.allSatisfy(isFinite) else {
            return notEvaluated(subject, .degenerateRoute, "A route needs at least two finite waypoints.")
        }
        let legs = zip(waypoints, waypoints.dropFirst()).filter { Geometry.distance($0.0, $0.1) > Geometry.lengthTolerance }
        guard !legs.isEmpty else {
            return notEvaluated(subject, .degenerateRoute, "Every route leg has zero length.")
        }
        guard waypoints.allSatisfy(obstacles.isInRoom) else {
            return notEvaluated(subject, .openBoundary, "A route waypoint lies outside the room outline.")
        }

        var best: Clearance?
        for (start, end) in legs {
            switch searchLeg(from: start, to: end, shapes: obstacles.shapes) {
            case .open:
                return notEvaluated(
                    subject,
                    .openBoundary,
                    "A measuring ray meets no wall or obstruction, so the route has no clear-width limit."
                )
            case let .blocked(owners):
                return notEvaluated(subject, .noClearance, "The route is blocked by \(describe(owners)).")
            case let .clear(clearance):
                if best == nil || clearance.width < best!.width {
                    best = clearance
                }
            }
        }
        guard let clearance = best, clearance.width > 0 else {
            return notEvaluated(subject, .noClearance, "The route has zero clear width.")
        }
        return .evaluated(subject, routeMeasurement(clearance))
    }

    /// The public-route band for a clear width in canonical meters. Each threshold is compared
    /// directly. A width equal to a threshold belongs to the higher band, and no tolerance is added
    /// to the width, so no geometric tolerance can move it across a band.
    static func publicRouteBand(widthMeters width: Double) -> (color: RoomClearanceColor, label: RoomClearanceLabel) {
        if width < RoomClearanceThresholds.publicRouteMinimumMeters {
            return (.red, .minimumFailure)
        }
        if width < RoomClearanceThresholds.publicRouteWarningMeters {
            return (.amber, .minimumCompliant)
        }
        if width < RoomClearanceThresholds.publicRouteOptimalMeters {
            return (.amber, .warning)
        }
        return (.green, .optimal)
    }

    private static func routeMeasurement(_ clearance: Clearance) -> RoomClearanceMeasurement {
        let width = clearance.width
        let (color, label) = publicRouteBand(widthMeters: width)
        return RoomClearanceMeasurement(
            color: color,
            label: label,
            measuredMeters: width,
            requiredMeters: RoomClearanceThresholds.publicRouteMinimumMeters,
            warningMeters: RoomClearanceThresholds.publicRouteWarningMeters,
            obstructionIDs: clearance.owners,
            segments: [clearance.segment]
        )
    }

    // MARK: Turning spaces

    /// Evaluates a 60-inch turning circle centered at `center`.
    public static func evaluateTurningSpace(
        id: RoomArchitecturalIdentifier,
        center: RoomArchitecturalPlanPoint,
        in scene: RoomArchitecturalScene
    ) -> RoomClearanceResult {
        evaluateTurning(subject: .turningSpace(id), center: center, scene: scene)
    }

    /// Evaluates the turning circle that the accessible section of a placed Rx counter needs. The
    /// circle is centered on the section and tangent to the counter's customer face.
    public static func evaluateAccessibleCounterTurningSpace(
        fixtureID: RoomArchitecturalIdentifier,
        in scene: RoomArchitecturalScene
    ) -> RoomClearanceResult {
        let subject = RoomClearanceSubject.turningSpace(fixtureID)
        guard let fixture = scene.fixtures.first(where: { $0.id == fixtureID }),
              fixture.fixtureID == .rxCounter,
              case let .rxCounter(counter) = fixture.variant
        else {
            return notEvaluated(subject, .unsupportedSubject, "\(fixtureID.rawValue) is not a placed accessible Rx counter.")
        }
        let radius = RoomClearanceThresholds.turningSpaceDiameterMeters / 2
        let section = counter.accessibleSection
        let local = Point(
            x: -counter.runLengthMeters / 2 + section.startMeters + section.widthMeters / 2,
            z: -counter.depthMeters / 2 - radius
        )
        let center = Geometry.add(fixture.placement.center, Geometry.rotate(local, rotation: fixture.placement.rotationRadians))
        return evaluateTurning(subject: subject, center: center, scene: scene)
    }

    private static func evaluateTurning(
        subject: RoomClearanceSubject,
        center: Point,
        scene: RoomArchitecturalScene
    ) -> RoomClearanceResult {
        let obstacles = RoomClearanceObstacles(scene: scene)
        guard !obstacles.outlines.isEmpty else {
            return missingBoundary(subject)
        }
        guard isFinite(center) else {
            return notEvaluated(subject, .degenerateRoute, "The turning circle center is not finite.")
        }
        guard obstacles.isInRoom(center) else {
            return notEvaluated(subject, .circleOutsideRoomBoundary, "The turning circle center lies outside the room.")
        }

        let radius = RoomClearanceThresholds.turningSpaceDiameterMeters / 2
        let diameter = 2 * radius
        var areas: [RoomClearanceObstructionID: Double] = [:]
        for shape in obstacles.shapes {
            let area = Geometry.intrusionArea(of: shape, centeredAt: center, radius: radius)
            if area > Geometry.areaTolerance {
                areas[shape.owner, default: 0] += area
            }
        }
        for swing in swingObstacles(scene: scene, obstacles: obstacles, excluding: nil) {
            let area = Geometry.intrusionArea(of: swing.sector, centeredAt: center, radius: radius)
            if area > Geometry.areaTolerance {
                areas[swing.owner, default: 0] += area
            }
        }
        let polygon = Geometry.inscribedPolygon(centeredAt: center, radius: radius)
        if !areas.isEmpty {
            let owners = areas.keys.sorted()
            return .evaluated(subject, RoomClearanceMeasurement(
                color: .red,
                label: .fail,
                measuredMeters: diameter,
                requiredMeters: diameter,
                obstructionIDs: owners,
                polygons: [polygon],
                intrusions: owners.map { RoomClearanceIntrusion(obstructionID: $0, areaSquareMeters: areas[$0] ?? 0) }
            ))
        }

        let inside = obstacles.outlines.reduce(0.0) { total, outline in
            total + Geometry.intrusionArea(of: outline, centeredAt: center, radius: radius)
        }
        guard Double.pi * radius * radius - inside <= Geometry.areaTolerance else {
            return notEvaluated(subject, .circleOutsideRoomBoundary, "Part of the turning circle lies outside the room outline.")
        }
        return .evaluated(subject, RoomClearanceMeasurement(
            color: .green,
            label: .pass,
            measuredMeters: diameter,
            requiredMeters: diameter,
            polygons: [polygon]
        ))
    }

    // MARK: Workflow lanes

    /// Evaluates every placed pharmacist bench against every placed drug bay and will-call rack.
    /// A bench with no rack to pair with reports missing lane geometry.
    public static func evaluateWorkflowLanes(
        requirement: RoomClearanceWorkflowRequirement,
        in scene: RoomArchitecturalScene
    ) -> [RoomClearanceResult] {
        let benches = scene.fixtures.filter { $0.fixtureID == .rxWorkstation }.sorted { $0.id < $1.id }
        let racks = scene.fixtures.filter { rackFixtures.contains($0.fixtureID) }.sorted { $0.id < $1.id }
        return benches.flatMap { bench -> [RoomClearanceResult] in
            guard !racks.isEmpty else {
                return [notEvaluated(
                    .workflowLane(bench: bench.id, rack: nil),
                    .missingLaneGeometry,
                    "No drug bay or will-call rack is placed to pair with \(bench.id.rawValue)."
                )]
            }
            return racks.map { evaluateWorkflowLane(bench: bench.id, rack: $0.id, requirement: requirement, in: scene) }
        }
    }

    /// Evaluates one bench against one drug bay or will-call rack.
    public static func evaluateWorkflowLane(
        bench benchID: RoomArchitecturalIdentifier,
        rack rackID: RoomArchitecturalIdentifier,
        requirement: RoomClearanceWorkflowRequirement,
        in scene: RoomArchitecturalScene
    ) -> RoomClearanceResult {
        let subject = RoomClearanceSubject.workflowLane(bench: benchID, rack: rackID)
        guard let bench = scene.fixtures.first(where: { $0.id == benchID && $0.fixtureID == .rxWorkstation }) else {
            return notEvaluated(subject, .missingLaneGeometry, "The pharmacist bench \(benchID.rawValue) is not placed.")
        }
        guard let rack = scene.fixtures.first(where: { $0.id == rackID && rackFixtures.contains($0.fixtureID) }) else {
            return notEvaluated(subject, .missingLaneGeometry, "The drug bay or will-call rack \(rackID.rawValue) is not placed.")
        }
        let obstacles = RoomClearanceObstacles(scene: scene)
        guard let benchBodies = obstacles.fixtureBodies[bench.id], !benchBodies.isEmpty,
              let rackBodies = obstacles.fixtureBodies[rack.id], !rackBodies.isEmpty
        else {
            return notEvaluated(subject, .missingLaneGeometry, "The lane between \(benchID.rawValue) and \(rackID.rawValue) has no footprint.")
        }

        var closest: Geometry.ClosestPair?
        for benchBody in benchBodies {
            for rackBody in rackBodies {
                let pair = Geometry.closestPair(benchBody, rackBody)
                if closest == nil || pair.distance < closest!.distance {
                    closest = pair
                }
            }
        }
        guard let pair = closest, pair.distance.isFinite else {
            return notEvaluated(subject, .missingLaneGeometry, "The lane between \(benchID.rawValue) and \(rackID.rawValue) has no measurable gap.")
        }
        let passed = workflowLanePasses(distanceMeters: pair.distance, minimumMeters: requirement.minimumMeters)
        return .evaluated(subject, RoomClearanceMeasurement(
            color: passed ? .green : .red,
            label: passed ? .pass : .minimumFailure,
            measuredMeters: pair.distance,
            requiredMeters: requirement.minimumMeters,
            obstructionIDs: [RoomClearanceObstructionID(kind: .fixture, identifier: rack.id)],
            segments: [RoomClearanceSegment(start: pair.first, end: pair.second)],
            polygons: benchBodies + rackBodies
        ))
    }

    /// Whether a measured lane separation in canonical meters meets the configured minimum. The
    /// minimum itself passes, and any shortfall fails. No tolerance is added to the distance.
    static func workflowLanePasses(distanceMeters: Double, minimumMeters: Double) -> Bool {
        distanceMeters >= minimumMeters
    }

    // MARK: Swings

    /// Evaluates every door swing in the scene: each swinging wall opening and each door-bearing fixture.
    public static func evaluateSwings(in scene: RoomArchitecturalScene) -> [RoomClearanceResult] {
        let obstacles = RoomClearanceObstacles(scene: scene)
        let plans = RoomClearanceSwingPlanner.plans(scene, obstacles: obstacles)
        return plans.map { swingResult($0, plans: plans, scene: scene, obstacles: obstacles) }
    }

    /// Evaluates one door swing. A non-door subject reports that it does not swing.
    public static func evaluateSwing(
        _ subject: RoomClearanceSwingSubject,
        in scene: RoomArchitecturalScene
    ) -> RoomClearanceResult {
        let obstacles = RoomClearanceObstacles(scene: scene)
        guard let plan = RoomClearanceSwingPlanner.plan(for: subject, scene: scene, obstacles: obstacles) else {
            return notEvaluated(.swing(subject), .unsupportedSubject, "\(subject.identifier.rawValue) is not placed in the scene.")
        }
        let plans = RoomClearanceSwingPlanner.plans(scene, obstacles: obstacles)
        return swingResult(plan, plans: plans, scene: scene, obstacles: obstacles)
    }

    private static func swingResult(
        _ plan: RoomClearanceSwingPlan,
        plans: [RoomClearanceSwingPlan],
        scene: RoomArchitecturalScene,
        obstacles: RoomClearanceObstacles
    ) -> RoomClearanceResult {
        let subject = RoomClearanceSubject.swing(plan.subject)
        switch plan.outcome {
        case let .notEvaluated(diagnostics):
            return .notEvaluated(subject, diagnostics)
        case let .leaves(leaves):
            var shapes = obstacles.shapes
            if case let .fixture(identifier) = plan.subject {
                let owner = RoomClearanceObstructionID(kind: .fixture, identifier: identifier)
                shapes = shapes.filter { $0.owner != owner }
            }
            let otherSwings = swingObstacles(plans: plans, excluding: plan.subject)

            var areas: [RoomClearanceObstructionID: Double] = [:]
            for leaf in leaves {
                let sector = leaf.swept
                for shape in shapes {
                    let area = intersectionArea(of: sector, with: shape)
                    if area > Geometry.areaTolerance {
                        areas[shape.owner, default: 0] += area
                    }
                }
                for swing in otherSwings {
                    let area = Geometry.overlapArea(sector, swing.sector)
                    if area > Geometry.areaTolerance {
                        areas[swing.owner, default: 0] += area
                    }
                }
            }
            let segments = leaves.map { leaf in
                RoomClearanceSegment(start: leaf.hinge, end: Geometry.add(leaf.hinge, Geometry.scale(leaf.open, leaf.radius)))
            }
            let polygons = leaves.map(\.sector)
            let radius = leaves.map(\.radius).max() ?? 0
            if areas.isEmpty {
                return .evaluated(subject, RoomClearanceMeasurement(
                    color: .green,
                    label: .pass,
                    measuredMeters: radius,
                    segments: segments,
                    polygons: polygons
                ))
            }
            let owners = areas.keys.sorted()
            return .evaluated(subject, RoomClearanceMeasurement(
                color: .red,
                label: .fail,
                measuredMeters: radius,
                obstructionIDs: owners,
                segments: segments,
                polygons: polygons,
                intrusions: owners.map { RoomClearanceIntrusion(obstructionID: $0, areaSquareMeters: areas[$0] ?? 0) }
            ))
        }
    }

    /// A door sweep that another subject can collide with. `sector` is the exact swept region.
    private struct SwingObstacle {
        let owner: RoomClearanceObstructionID
        let sector: Geometry.SweptSector
    }

    /// The swept sectors of every evaluated door except `excluded`, owned by their subjects.
    private static func swingObstacles(
        plans: [RoomClearanceSwingPlan],
        excluding excluded: RoomClearanceSwingSubject?
    ) -> [SwingObstacle] {
        plans.flatMap { plan -> [SwingObstacle] in
            guard plan.subject != excluded, case let .leaves(leaves) = plan.outcome else {
                return []
            }
            let owner = RoomClearanceObstructionID(kind: .swing, identifier: plan.subject.identifier)
            return leaves.map { SwingObstacle(owner: owner, sector: $0.swept) }
        }
    }

    private static func swingObstacles(
        scene: RoomArchitecturalScene,
        obstacles: RoomClearanceObstacles,
        excluding excluded: RoomClearanceSwingSubject?
    ) -> [SwingObstacle] {
        swingObstacles(plans: RoomClearanceSwingPlanner.plans(scene, obstacles: obstacles), excluding: excluded)
    }

    /// Positive-area overlap of a swept sector with an obstruction, computed exactly.
    private static func intersectionArea(of sector: Geometry.SweptSector, with shape: RoomClearanceShape) -> Double {
        switch shape {
        case let .polygon(corners, _, _):
            return Geometry.intrusionArea(of: corners, in: sector)
        case let .circle(center, radius, _):
            return Geometry.intrusionArea(of: sector, centeredAt: center, radius: radius)
        }
    }

    // MARK: Route search

    /// One station's clearance: the gauge across the route, the obstructions that limit it, and
    /// the witness segment between the two hit points.
    private struct Clearance {
        let width: Double
        let owners: [RoomClearanceObstructionID]
        let segment: RoomClearanceSegment
        let involvesCircle: Bool
    }

    private enum Station {
        case blocked([RoomClearanceObstructionID])
        case open
        case clear(Clearance)
    }

    private enum LegSearch {
        case open
        case blocked([RoomClearanceObstructionID])
        case clear(Clearance)
    }

    /// One straight route leg. Stations are measured along `direction` from `origin`.
    private struct Leg {
        let origin: Point
        let direction: Point
        let left: Point
        let right: Point
        let length: Double

        init(from start: Point, to end: Point) {
            let span = Geometry.subtract(end, start)
            let spanLength = Geometry.length(span)
            let unitDirection = Geometry.scale(span, 1 / spanLength)
            let leftDirection = Geometry.leftNormal(unitDirection)
            origin = start
            length = spanLength
            direction = unitDirection
            left = leftDirection
            right = Geometry.scale(leftDirection, -1)
        }

        func point(at t: Double) -> Point {
            Geometry.add(origin, Geometry.scale(direction, t))
        }

        func station(at t: Double, shapes: [RoomClearanceShape]) -> Station {
            let probe = point(at: t)
            for shape in shapes where Geometry.contains(probe, in: shape) {
                return .blocked([shape.owner])
            }
            guard let leftHit = Geometry.rayHit(from: probe, direction: left, shapes: shapes),
                  let rightHit = Geometry.rayHit(from: probe, direction: right, shapes: shapes)
            else {
                return .open
            }
            let clearance = Clearance(
                width: leftHit.distance + rightHit.distance,
                owners: Set(leftHit.owners + rightHit.owners).sorted(),
                segment: RoomClearanceSegment(
                    start: Geometry.add(probe, Geometry.scale(left, leftHit.distance)),
                    end: Geometry.add(probe, Geometry.scale(right, rightHit.distance))
                ),
                involvesCircle: leftHit.involvesCircle || rightHit.involvesCircle
            )
            return .clear(clearance)
        }

        /// Every station where the gauge or the blocking state can change, sorted and unique.
        ///
        /// Between two consecutive candidates, the nearest owner on each side is fixed and the route
        /// crosses no obstruction edge, so the gauge is convex there. Its minimum is at a candidate
        /// or in a circle interval refined separately.
        func candidates(shapes: [RoomClearanceShape]) -> [Double] {
            var values: [Double] = [0, length]
            func add(_ t: Double) {
                if t > 0, t < length {
                    values.append(t)
                }
            }
            // Each edge becomes the line s = alpha + beta * t in route coordinates, where s runs along `left`.
            var lines: [(alpha: Double, beta: Double, tMin: Double, tMax: Double)] = []
            for shape in shapes {
                switch shape {
                case let .polygon(corners, _, _):
                    for corner in corners {
                        add(Geometry.dot(Geometry.subtract(corner, origin), direction))
                    }
                    for (start, end) in Geometry.edges(of: corners) {
                        let tStart = Geometry.dot(Geometry.subtract(start, origin), direction)
                        let sStart = Geometry.dot(Geometry.subtract(start, origin), left)
                        let tEnd = Geometry.dot(Geometry.subtract(end, origin), direction)
                        let sEnd = Geometry.dot(Geometry.subtract(end, origin), left)
                        guard abs(tEnd - tStart) > Geometry.lengthTolerance else {
                            continue
                        }
                        let beta = (sEnd - sStart) / (tEnd - tStart)
                        let alpha = sStart - beta * tStart
                        let tMin = min(tStart, tEnd)
                        let tMax = max(tStart, tEnd)
                        guard tMax > 0, tMin < length else {
                            continue
                        }
                        lines.append((alpha, beta, tMin, tMax))
                        if abs(beta) > 1e-15 {
                            add(-alpha / beta)
                        }
                    }
                case let .circle(center, radius, _):
                    let along = Geometry.dot(Geometry.subtract(center, origin), direction)
                    let offset = Geometry.dot(Geometry.subtract(center, origin), left)
                    add(along)
                    add(along - radius)
                    add(along + radius)
                    if abs(offset) < radius {
                        let half = (radius * radius - offset * offset).squareRoot()
                        add(along - half)
                        add(along + half)
                    }
                }
            }
            for first in lines.indices {
                for second in lines.indices where second > first {
                    let denominator = lines[first].beta - lines[second].beta
                    guard abs(denominator) > 1e-15 else {
                        continue
                    }
                    let t = (lines[second].alpha - lines[first].alpha) / denominator
                    let lower = max(lines[first].tMin, lines[second].tMin)
                    let upper = min(lines[first].tMax, lines[second].tMax)
                    if t >= lower, t <= upper {
                        add(t)
                    }
                }
            }
            let sorted = values.sorted()
            var unique: [Double] = []
            for value in sorted where unique.last.map({ value - $0 > 1e-12 }) ?? true {
                unique.append(value)
            }
            return unique
        }
    }

    private static func searchLeg(from start: Point, to end: Point, shapes: [RoomClearanceShape]) -> LegSearch {
        let leg = Leg(from: start, to: end)
        let candidates = leg.candidates(shapes: shapes)
        var readings: [(t: Double, station: Station)] = candidates.map { ($0, leg.station(at: $0, shapes: shapes)) }
        var circleIntervals: [(Double, Double)] = []
        for index in 0..<max(candidates.count - 1, 0) {
            let lower = candidates[index]
            let upper = candidates[index + 1]
            guard upper - lower > 1e-12 else {
                continue
            }
            let middle = (lower + upper) / 2
            let station = leg.station(at: middle, shapes: shapes)
            readings.append((middle, station))
            if case let .clear(clearance) = station, clearance.involvesCircle {
                circleIntervals.append((lower, upper))
            }
        }

        var best: Clearance?
        for reading in readings {
            switch reading.station {
            case let .blocked(owners):
                return .blocked(owners)
            case .open:
                return .open
            case let .clear(clearance):
                if best == nil || clearance.width < best!.width {
                    best = clearance
                }
            }
        }
        for (lower, upper) in circleIntervals {
            if let refined = refineCircleInterval(leg: leg, shapes: shapes, lower: lower, upper: upper),
               best == nil || refined.width < best!.width {
                best = refined
            }
        }
        guard let clearance = best else {
            return .open
        }
        return .clear(clearance)
    }

    /// Minimizes the gauge inside one interval where a round obstruction is nearest. The interval is
    /// sampled first, then the best bracket is narrowed by ternary search.
    private static func refineCircleInterval(
        leg: Leg,
        shapes: [RoomClearanceShape],
        lower: Double,
        upper: Double
    ) -> Clearance? {
        let samples = 16
        var best: Clearance?
        func width(at t: Double) -> Double {
            guard case let .clear(clearance) = leg.station(at: t, shapes: shapes) else {
                return .infinity
            }
            if best == nil || clearance.width < best!.width {
                best = clearance
            }
            return clearance.width
        }
        var sampleWidths: [Double] = []
        for index in 0...samples {
            sampleWidths.append(width(at: lower + (upper - lower) * Double(index) / Double(samples)))
        }
        guard let minimumIndex = sampleWidths.indices.min(by: { sampleWidths[$0] < sampleWidths[$1] }),
              sampleWidths[minimumIndex].isFinite
        else {
            return best
        }
        var low = lower + (upper - lower) * Double(max(minimumIndex - 1, 0)) / Double(samples)
        var high = lower + (upper - lower) * Double(min(minimumIndex + 1, samples)) / Double(samples)
        for _ in 0..<60 {
            let first = low + (high - low) / 3
            let second = high - (high - low) / 3
            if width(at: first) < width(at: second) {
                high = second
            } else {
                low = first
            }
        }
        _ = width(at: (low + high) / 2)
        return best
    }

    // MARK: Helpers

    private static func isFinite(_ point: Point) -> Bool {
        point.x.isFinite && point.z.isFinite
    }

    private static func describe(_ owners: [RoomClearanceObstructionID]) -> String {
        owners.isEmpty ? "an obstruction" : owners.map(\.description).joined(separator: ", ")
    }

    private static func missingBoundary(_ subject: RoomClearanceSubject) -> RoomClearanceResult {
        notEvaluated(subject, .missingRoomBoundary, "The scene has no floor slab, so the room outline is unknown.")
    }

    private static func notEvaluated(
        _ subject: RoomClearanceSubject,
        _ reason: RoomClearanceDiagnosticReason,
        _ message: String
    ) -> RoomClearanceResult {
        .notEvaluated(subject, [RoomClearanceDiagnostic(reason: reason, message: message)])
    }
}
