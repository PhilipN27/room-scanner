import Foundation

/// Evaluates planning clearance for public routes, 60-inch turning spaces, Rx workflow lanes, and
/// door swings.
///
/// Every method derives its geometry from the scene it receives and returns a result that carries
/// the planning disclaimer. Nothing is stored, so identical scenes give identical results, and
/// every obstruction list is sorted in `RoomClearanceObstructionID` order.
///
/// Measurement rules:
/// - A turning space passes when its disk has no positive-area intrusion (area above
///   `RoomArchitecturalPlanGeometry.areaTolerance`) and lies inside the room outline.
/// - A workflow lane is the closest distance between a pharmacist bench and one drug bay or
///   will-call rack, measured polygon to polygon.
/// - A public route's clear width is the minimum length of a valid transversal crosscut of the
///   continuous route polyline. A crosscut has endpoints on obstruction boundaries, endpoints on
///   opposite sides of a route leg, a nonzero length, and an entirely free interior. Perpendicular
///   chords are candidates only. See `RoomClearanceCrosscut`.
/// - A route that touches an obstruction boundary, by a waypoint, a leg end, tangency, a vertex, or
///   flush overlap, is not evaluated with `noClearance`. Positive separation is measured. See
///   `RoomClearanceRouteContact`.
/// - Public-route bands and workflow-lane minima compare the measured canonical-meter value
///   directly with the exact threshold. No length tolerance is added to a width or distance, so a
///   positive shortfall below a threshold is never approved. Length and area tolerances only govern
///   topology and degeneracy, such as touching edges and zero-width gauges.
/// - A public-route width found by root isolation carries a certified enclosure. When that enclosure
///   contains a band threshold, the route is not evaluated with `uncertainWidth`, so no band is
///   approved or refused on a rounded value.
/// - A swing is the exact 90 degree sweep of each leaf, with a true arc. It collides when its area
///   overlaps any obstruction or another door's sweep by more than the area tolerance. Inscribed
///   polygons are only reported geometry and never decide a collision.
public enum RoomClearanceValidator {
    typealias Point = RoomArchitecturalPlanPoint
    typealias Geometry = RoomClearanceGeometry

    private static let rackFixtures: Set<RoomPharmacyFixtureID> = [.rxDrugBay, .rxWillCall]

    /// The public-route band thresholds, in canonical meters, that a certified width must not straddle.
    private static let publicRouteThresholds = [
        RoomClearanceThresholds.publicRouteMinimumMeters,
        RoomClearanceThresholds.publicRouteWarningMeters,
        RoomClearanceThresholds.publicRouteOptimalMeters
    ]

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

        let routeLegs = legs.map { RoomClearanceCrosscut.Leg(from: $0.0, to: $0.1) }
        for leg in routeLegs {
            if let owners = RoomClearanceCrosscut.blockingOwners(of: leg, shapes: obstacles.shapes) {
                return notEvaluated(subject, .noClearance, "The route is blocked by \(describe(owners)).")
            }
        }
        // Touching an obstruction boundary, at a waypoint or along a leg, leaves no width that can be certified.
        let touching = RoomClearanceRouteContact.touchingOwners(legs: routeLegs, shapes: obstacles.shapes)
        if !touching.isEmpty {
            return notEvaluated(subject, .noClearance, "The route touches \(describe(touching)), so no clear width is measured.")
        }
        if let crosscut = RoomClearanceCrosscut.minimum(
            legs: routeLegs,
            shapes: obstacles.shapes,
            isInRoom: obstacles.isInRoom,
            thresholds: publicRouteThresholds
        ) {
            // A certified enclosure that contains a band threshold decides no band. Fail closed rather than
            // guess on which side of the threshold the exact width lies.
            if crosscut.lowerBoundMeters < crosscut.upperBoundMeters,
               publicRouteThresholds.contains(where: { crosscut.lowerBoundMeters <= $0 && $0 <= crosscut.upperBoundMeters }) {
                return notEvaluated(
                    subject,
                    .uncertainWidth,
                    "The clear width is within rounding of a public-route band threshold, so no band is certified."
                )
            }
            return .evaluated(subject, routeMeasurement(crosscut))
        }
        if routeLegs.contains(where: { isOpenAtMidpoint($0, shapes: obstacles.shapes) }) {
            return notEvaluated(
                subject,
                .openBoundary,
                "A measuring ray meets no wall or obstruction, so the route has no clear-width limit."
            )
        }
        return notEvaluated(subject, .noClearance, "The route has no valid crosscut, so its clear width is zero.")
    }

    /// True when a ray from the leg's midpoint, toward either side, meets no obstruction.
    private static func isOpenAtMidpoint(_ leg: RoomClearanceCrosscut.Leg, shapes: [RoomClearanceShape]) -> Bool {
        let midpoint = Geometry.add(leg.origin, Geometry.scale(leg.direction, leg.length / 2))
        let left = Geometry.leftNormal(leg.direction)
        let right = Geometry.scale(left, -1)
        return Geometry.rayHit(from: midpoint, direction: left, shapes: shapes) == nil
            || Geometry.rayHit(from: midpoint, direction: right, shapes: shapes) == nil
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

    private static func routeMeasurement(_ crosscut: RoomClearanceCrosscut.Result) -> RoomClearanceMeasurement {
        let width = crosscut.lengthMeters
        let (color, label) = publicRouteBand(widthMeters: width)
        return RoomClearanceMeasurement(
            color: color,
            label: label,
            measuredMeters: width,
            requiredMeters: RoomClearanceThresholds.publicRouteMinimumMeters,
            warningMeters: RoomClearanceThresholds.publicRouteWarningMeters,
            obstructionIDs: crosscut.owners,
            segments: [crosscut.segment]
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
