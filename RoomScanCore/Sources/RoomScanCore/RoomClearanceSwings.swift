import Foundation

/// One door subject's swept leaves, or the reasons its swing cannot be measured.
///
/// A leaf is a 90 degree sweep: its closed direction is where the leaf lies, and its open direction
/// is where it ends. A single leaf hinges at one end of its door and a double door has two leaves
/// that meet at the middle. Each leaf's swept volume is a quarter disc.
struct RoomClearanceSwingPlan {
    typealias Point = RoomArchitecturalPlanPoint

    struct Leaf {
        let hinge: Point
        /// Unit direction of the closed leaf.
        let closed: Point
        /// Unit direction of the open leaf, which is 90 degrees from `closed`.
        let open: Point
        let radius: Double

        /// The exact swept region. Every collision decision tests this region.
        var swept: RoomClearanceGeometry.SweptSector {
            RoomClearanceGeometry.SweptSector(hinge: hinge, closed: closed, open: open, radius: radius)
        }

        /// The 256-segment inscribed polygon of the sweep. It is presentation only and never decides a result.
        var sector: [Point] {
            RoomClearanceGeometry.quarterSector(hinge: hinge, closed: closed, open: open, radius: radius)
        }
    }

    enum Outcome {
        case leaves([Leaf])
        case notEvaluated([RoomClearanceDiagnostic])
    }

    let subject: RoomClearanceSwingSubject
    let outcome: Outcome
}

/// Plans every door swing in a scene. Wall doors come from their opening and host wall. Fixture
/// doors come from the placed footprint and the declared swing. Results are in identifier order.
enum RoomClearanceSwingPlanner {
    typealias Point = RoomArchitecturalPlanPoint
    typealias Geometry = RoomClearanceGeometry

    /// Fixture families that have a door count, which is the only fixtures that swing.
    static let doorBearingFixtures: Set<RoomPharmacyFixtureID> = [.waitingCooler, .rxRefrigerator, .rxFreezer, .rxSafe]

    /// The margin beyond a wall face used to test which side of a wall is inside the room.
    static let roomSideMarginMeters = 1e-4

    static func plans(_ scene: RoomArchitecturalScene, obstacles: RoomClearanceObstacles) -> [RoomClearanceSwingPlan] {
        let doorOpenings = scene.wallOpenings
            .filter { isDoor($0.kind) }
            .sorted { $0.id < $1.id }
            .map { plan(for: $0, scene: scene, obstacles: obstacles) }
        let doorFixtures = scene.fixtures
            .filter { doorBearingFixtures.contains($0.fixtureID) }
            .sorted { $0.id < $1.id }
            .map { plan(for: $0) }
        return doorOpenings + doorFixtures
    }

    static func plan(
        for subject: RoomClearanceSwingSubject,
        scene: RoomArchitecturalScene,
        obstacles: RoomClearanceObstacles
    ) -> RoomClearanceSwingPlan? {
        switch subject {
        case let .wallOpening(identifier):
            guard let opening = scene.wallOpenings.first(where: { $0.id == identifier }) else {
                return nil
            }
            return plan(for: opening, scene: scene, obstacles: obstacles)
        case let .fixture(identifier):
            guard let fixture = scene.fixtures.first(where: { $0.id == identifier }) else {
                return nil
            }
            return plan(for: fixture)
        }
    }

    static func isDoor(_ kind: RoomWallOpeningKind) -> Bool {
        switch kind {
        case .singleSwingDoor, .doubleSwingDoor:
            return true
        case .storefront, .rxPassThrough, .driveThruWindow, .casedPortal:
            return false
        }
    }

    // MARK: Wall doors

    private static func plan(
        for opening: RoomWallOpening,
        scene: RoomArchitecturalScene,
        obstacles: RoomClearanceObstacles
    ) -> RoomClearanceSwingPlan {
        let subject = RoomClearanceSwingSubject.wallOpening(opening.id)
        let door: RoomDoorSpecification
        let isDouble: Bool
        switch opening.kind {
        case let .singleSwingDoor(specification):
            door = specification
            isDouble = false
        case let .doubleSwingDoor(specification):
            door = specification
            isDouble = true
        case .storefront, .rxPassThrough, .driveThruWindow, .casedPortal:
            return notEvaluated(subject, .notSwingingSubject, "Opening \(opening.id.rawValue) is not a swinging door.")
        }

        let swing = door.swing
        guard swing.arcDegrees == 90 else {
            return notEvaluated(subject, .unsupportedSwingArc, "Swing arc must be 90 degrees, not \(swing.arcDegrees).")
        }
        guard (swing.side == .doubleLeaf) == isDouble else {
            return notEvaluated(
                subject,
                .unsupportedSwingParameters,
                "Door \(opening.id.rawValue) needs a \(isDouble ? "doubleLeaf" : "leftHand or rightHand") swing side."
            )
        }
        guard let wall = scene.walls.first(where: { $0.id == opening.hostWallID }),
              let start = scene.floorNodes.first(where: { $0.id == wall.startNodeID })?.position,
              let end = scene.floorNodes.first(where: { $0.id == wall.endNodeID })?.position,
              let frame = RoomClearanceObstacles.wallFrame(start: start, end: end, thicknessMeters: wall.thicknessMeters)
        else {
            return notEvaluated(subject, .unsupportedSwingParameters, "Host wall geometry is missing for \(opening.id.rawValue).")
        }
        guard !obstacles.outlines.isEmpty else {
            return notEvaluated(subject, .missingRoomBoundary, "The scene has no floor outline to place the room side.")
        }

        let normal = frame.normal
        let mid = frame.point(at: opening.startOffsetMeters + opening.widthMeters / 2)
        let margin = frame.halfThickness + roomSideMarginMeters
        let plusInside = obstacles.isInRoom(Geometry.add(mid, Geometry.scale(normal, margin)))
        let minusInside = obstacles.isInRoom(Geometry.subtract(mid, Geometry.scale(normal, margin)))
        guard plusInside != minusInside else {
            return notEvaluated(
                subject,
                .unknownRoomSide,
                "Door \(opening.id.rawValue) has no single room side, because both or neither side of its wall is in the room."
            )
        }
        let roomNormal = plusInside ? normal : Geometry.scale(normal, -1)
        let open = swing.direction == .intoRoom ? roomNormal : Geometry.scale(roomNormal, -1)

        let s = opening.startOffsetMeters
        let w = opening.widthMeters
        let leaves: [RoomClearanceSwingPlan.Leaf]
        if isDouble {
            leaves = [
                RoomClearanceSwingPlan.Leaf(hinge: frame.point(at: s), closed: frame.direction, open: open, radius: w / 2),
                RoomClearanceSwingPlan.Leaf(
                    hinge: frame.point(at: s + w),
                    closed: Geometry.scale(frame.direction, -1),
                    open: open,
                    radius: w / 2
                )
            ]
        } else if swing.side == .leftHand {
            leaves = [RoomClearanceSwingPlan.Leaf(hinge: frame.point(at: s), closed: frame.direction, open: open, radius: w)]
        } else {
            leaves = [
                RoomClearanceSwingPlan.Leaf(
                    hinge: frame.point(at: s + w),
                    closed: Geometry.scale(frame.direction, -1),
                    open: open,
                    radius: w
                )
            ]
        }
        return RoomClearanceSwingPlan(subject: subject, outcome: .leaves(leaves))
    }

    // MARK: Fixture doors

    private static func plan(for fixture: RoomPlacedFixture) -> RoomClearanceSwingPlan {
        let subject = RoomClearanceSwingSubject.fixture(fixture.id)
        guard doorBearingFixtures.contains(fixture.fixtureID) else {
            return notEvaluated(subject, .notSwingingSubject, "\(fixture.id.rawValue) has no door to swing.")
        }
        guard case let .standard(variant) = fixture.variant else {
            return notEvaluated(subject, .unsupportedSwingParameters, "\(fixture.id.rawValue) has no standard door geometry.")
        }
        guard let swing = fixture.swing else {
            return notEvaluated(subject, .missingSwingParameters, "\(fixture.id.rawValue) declares no swing.")
        }
        guard swing.arcDegrees == 90 else {
            return notEvaluated(subject, .unsupportedSwingArc, "Swing arc must be 90 degrees, not \(swing.arcDegrees).")
        }
        guard case let .count(doorCount)? = variant.options["doorCount"], doorCount == 1 || doorCount == 2 else {
            return notEvaluated(subject, .unsupportedSwingParameters, "\(fixture.id.rawValue) has no usable doorCount.")
        }
        let isDouble = doorCount == 2
        guard (swing.side == .doubleLeaf) == isDouble else {
            return notEvaluated(
                subject,
                .unsupportedSwingParameters,
                "\(fixture.id.rawValue) with \(doorCount) door(s) needs a \(isDouble ? "doubleLeaf" : "leftHand or rightHand") swing side."
            )
        }
        guard swing.direction == .intoRoom else {
            return notEvaluated(
                subject,
                .unsupportedSwingDirection,
                "A fixture door opens to its front only, because an outOfRoom leaf would sweep through its own body."
            )
        }

        // Local -Z is the front face. The leaves open out of that face, so the front normal is the open direction.
        let rotation = fixture.placement.rotationRadians
        let xAxis = Geometry.rotate(Point(x: 1, z: 0), rotation: rotation)
        let zAxis = Geometry.rotate(Point(x: 0, z: 1), rotation: rotation)
        let front = Geometry.scale(zAxis, -1)
        let frontCenter = Geometry.subtract(fixture.placement.center, Geometry.scale(zAxis, variant.depthMeters / 2))
        let width = variant.widthMeters
        let leftEnd = Geometry.subtract(frontCenter, Geometry.scale(xAxis, width / 2))
        let rightEnd = Geometry.add(frontCenter, Geometry.scale(xAxis, width / 2))

        let leaves: [RoomClearanceSwingPlan.Leaf]
        if isDouble {
            leaves = [
                RoomClearanceSwingPlan.Leaf(hinge: leftEnd, closed: xAxis, open: front, radius: width / 2),
                RoomClearanceSwingPlan.Leaf(hinge: rightEnd, closed: Geometry.scale(xAxis, -1), open: front, radius: width / 2)
            ]
        } else if swing.side == .leftHand {
            leaves = [RoomClearanceSwingPlan.Leaf(hinge: leftEnd, closed: xAxis, open: front, radius: width)]
        } else {
            leaves = [RoomClearanceSwingPlan.Leaf(hinge: rightEnd, closed: Geometry.scale(xAxis, -1), open: front, radius: width)]
        }
        return RoomClearanceSwingPlan(subject: subject, outcome: .leaves(leaves))
    }

    private static func notEvaluated(
        _ subject: RoomClearanceSwingSubject,
        _ reason: RoomClearanceDiagnosticReason,
        _ message: String
    ) -> RoomClearanceSwingPlan {
        RoomClearanceSwingPlan(subject: subject, outcome: .notEvaluated([RoomClearanceDiagnostic(reason: reason, message: message)]))
    }
}
