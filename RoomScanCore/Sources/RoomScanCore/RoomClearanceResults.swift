import Foundation

/// The kind of plan element that limits a clearance result. The declaration order is the sort order.
public enum RoomClearanceObstructionKind: String, Codable, Sendable, Equatable, CaseIterable {
    case column
    case fixture
    case floorHole
    case opening
    case swing
    case wall
}

/// A semantic obstruction identity such as `wall:wall.south.west` or `fixture:fixture.safe`.
///
/// Identities sort by kind and then by identifier, so every list of obstructions has one order.
public struct RoomClearanceObstructionID: Codable, Sendable, Hashable, Comparable, CustomStringConvertible {
    public let kind: RoomClearanceObstructionKind
    public let identifier: RoomArchitecturalIdentifier

    public init(kind: RoomClearanceObstructionKind, identifier: RoomArchitecturalIdentifier) {
        self.kind = kind
        self.identifier = identifier
    }

    public var description: String {
        "\(kind.rawValue):\(identifier.rawValue)"
    }

    public static func < (lhs: RoomClearanceObstructionID, rhs: RoomClearanceObstructionID) -> Bool {
        let lhsRank = RoomClearanceObstructionKind.allCases.firstIndex(of: lhs.kind) ?? 0
        let rhsRank = RoomClearanceObstructionKind.allCases.firstIndex(of: rhs.kind) ?? 0
        if lhsRank != rhsRank {
            return lhsRank < rhsRank
        }
        return lhs.identifier < rhs.identifier
    }
}

/// The color of an evaluated result. A not-evaluated result has no color, so it is never green.
public enum RoomClearanceColor: String, Codable, Sendable, Equatable {
    case red
    case amber
    case green
}

/// The distinct label that accompanies a color.
public enum RoomClearanceLabel: String, Codable, Sendable, Equatable {
    /// A public route below 36 inches, or a workflow lane short of its configured minimum.
    case minimumFailure
    /// A public route from exact 36 inches to below 42 inches. It meets the minimum without the warning band.
    case minimumCompliant
    /// A public route from exact 42 inches to below 48 inches.
    case warning
    /// A public route at exact 48 inches and above.
    case optimal
    /// A lane at or above its minimum, a turning space with no positive-area intrusion, or a swing with no collision.
    case pass
    /// A turning space with a positive-area intrusion, or a swing arc that collides.
    case fail
}

/// A segment of the plan in canonical meters, such as a measured clear width or a lane gap.
public struct RoomClearanceSegment: Codable, Sendable, Equatable {
    public let start: RoomArchitecturalPlanPoint
    public let end: RoomArchitecturalPlanPoint

    public init(start: RoomArchitecturalPlanPoint, end: RoomArchitecturalPlanPoint) {
        self.start = start
        self.end = end
    }

    public var lengthMeters: Double {
        RoomClearanceGeometry.distance(start, end)
    }
}

/// The positive-area intrusion of one obstruction into a turning space or a swept arc.
public struct RoomClearanceIntrusion: Codable, Sendable, Equatable {
    public let obstructionID: RoomClearanceObstructionID
    public let areaSquareMeters: Double

    public init(obstructionID: RoomClearanceObstructionID, areaSquareMeters: Double) {
        self.obstructionID = obstructionID
        self.areaSquareMeters = areaSquareMeters
    }
}

/// Why a result was not evaluated. Each reason names the missing or unsupported input.
public enum RoomClearanceDiagnosticReason: String, Codable, Sendable, Equatable, CaseIterable {
    /// A route with fewer than two distinct finite waypoints, or a non-finite circle center.
    case degenerateRoute
    /// A route waypoint leaves the room, or a measuring ray meets no obstruction, so no boundary limits it.
    case openBoundary
    /// The scene has no floor slab, so the room outline is unknown.
    case missingRoomBoundary
    /// A turning circle center lies outside the room, or part of the circle lies outside it.
    case circleOutsideRoomBoundary
    /// A route station is blocked or has zero clear width. Such a route is never an approval.
    case noClearance
    /// The certified enclosure of a route's clear width contains a band threshold, so no band is certified.
    case uncertainWidth
    /// A lane bench or rack is absent from the scene, so the lane has no measurable geometry.
    case missingLaneGeometry
    /// A door's room side cannot be determined because both or neither side of the wall is in the room.
    case unknownRoomSide
    /// A door-bearing fixture has no declared swing.
    case missingSwingParameters
    /// A declared swing does not match the fixture's door count or the opening's leaf layout.
    case unsupportedSwingParameters
    /// A swing arc other than 90 degrees.
    case unsupportedSwingArc
    /// A swing direction the fixture cannot make, such as a fixture door that opens through its own body.
    case unsupportedSwingDirection
    /// The subject is not a door-bearing element, so it has no swing.
    case notSwingingSubject
    /// The identifier does not name a placed element of the kind the check measures.
    case unsupportedSubject
}

/// One explanation for a not-evaluated result. The message is deterministic plain text.
public struct RoomClearanceDiagnostic: Codable, Sendable, Equatable {
    public let reason: RoomClearanceDiagnosticReason
    public let message: String

    public init(reason: RoomClearanceDiagnosticReason, message: String) {
        self.reason = reason
        self.message = message
    }
}

/// The measured values of an evaluated result.
public struct RoomClearanceMeasurement: Sendable, Equatable {
    public let color: RoomClearanceColor
    public let label: RoomClearanceLabel
    /// The measured value in canonical meters: a clear width, a lane separation, a diameter, or a sweep radius.
    public let measuredMeters: Double
    /// The minimum the rule requires, when the rule has one.
    public let requiredMeters: Double?
    /// The lower bound of a public route's warning band. Nil for every other rule.
    public let warningMeters: Double?
    /// Obstructions that limit the result, sorted in identity order.
    public let obstructionIDs: [RoomClearanceObstructionID]
    /// The measured witnesses, such as the gauge across a route or the closest points of a lane.
    public let segments: [RoomClearanceSegment]
    /// Swept or evaluated polygons, in plan coordinates.
    public let polygons: [[RoomArchitecturalPlanPoint]]
    /// Positive-area intrusions, sorted in identity order. Empty when nothing intrudes.
    public let intrusions: [RoomClearanceIntrusion]

    init(
        color: RoomClearanceColor,
        label: RoomClearanceLabel,
        measuredMeters: Double,
        requiredMeters: Double? = nil,
        warningMeters: Double? = nil,
        obstructionIDs: [RoomClearanceObstructionID] = [],
        segments: [RoomClearanceSegment] = [],
        polygons: [[RoomArchitecturalPlanPoint]] = [],
        intrusions: [RoomClearanceIntrusion] = []
    ) {
        self.color = color
        self.label = label
        self.measuredMeters = measuredMeters
        self.requiredMeters = requiredMeters
        self.warningMeters = warningMeters
        self.obstructionIDs = obstructionIDs
        self.segments = segments
        self.polygons = polygons
        self.intrusions = intrusions
    }
}

/// Whether a wall door or a door-bearing fixture is the subject of a swing result.
public enum RoomClearanceSwingSubject: Sendable, Equatable, Hashable {
    case wallOpening(RoomArchitecturalIdentifier)
    case fixture(RoomArchitecturalIdentifier)

    public var identifier: RoomArchitecturalIdentifier {
        switch self {
        case let .wallOpening(identifier), let .fixture(identifier):
            return identifier
        }
    }
}

/// The element that a clearance result describes.
public enum RoomClearanceSubject: Sendable, Equatable {
    case route(RoomArchitecturalIdentifier)
    case turningSpace(RoomArchitecturalIdentifier)
    /// A pharmacist verification bench measured against one drug bay or will-call rack. The rack is
    /// nil when the scene has no rack to pair with the bench.
    case workflowLane(bench: RoomArchitecturalIdentifier, rack: RoomArchitecturalIdentifier?)
    case swing(RoomClearanceSwingSubject)
}

/// Either a measurement or the reasons the geometry could not be measured.
public enum RoomClearanceOutcome: Sendable, Equatable {
    case evaluated(RoomClearanceMeasurement)
    /// Never green. The diagnostics are never empty.
    case notEvaluated([RoomClearanceDiagnostic])
}

/// A clearance result for one subject. Every status carries the planning disclaimer.
public struct RoomClearanceResult: Sendable, Equatable {
    public let subject: RoomClearanceSubject
    public let outcome: RoomClearanceOutcome
    /// The approved planning-assistance disclaimer. It is the same text that scenes carry.
    public let disclaimer: String

    init(subject: RoomClearanceSubject, outcome: RoomClearanceOutcome) {
        self.subject = subject
        self.outcome = outcome
        self.disclaimer = RoomArchitecturalSceneSchema.planningDisclaimer
    }

    public var measurement: RoomClearanceMeasurement? {
        if case let .evaluated(measurement) = outcome {
            return measurement
        }
        return nil
    }

    /// The color of an evaluated result. Nil when the geometry was not evaluated.
    public var color: RoomClearanceColor? {
        measurement?.color
    }

    /// The reasons a result was not evaluated. Empty for an evaluated result.
    public var diagnostics: [RoomClearanceDiagnostic] {
        if case let .notEvaluated(diagnostics) = outcome {
            return diagnostics
        }
        return []
    }

    static func evaluated(_ subject: RoomClearanceSubject, _ measurement: RoomClearanceMeasurement) -> RoomClearanceResult {
        RoomClearanceResult(subject: subject, outcome: .evaluated(measurement))
    }

    static func notEvaluated(_ subject: RoomClearanceSubject, _ diagnostics: [RoomClearanceDiagnostic]) -> RoomClearanceResult {
        precondition(!diagnostics.isEmpty, "A not-evaluated result must explain itself")
        return RoomClearanceResult(subject: subject, outcome: .notEvaluated(diagnostics))
    }
}

/// The fixed clearance thresholds. Each value is `inches × 254 / 10,000` meters, the same exact
/// conversion as `RoomArchitecturalUnits.meters(fromInches:)`.
public enum RoomClearanceThresholds {
    /// Public routes: below this is red.
    public static let publicRouteMinimumMeters = inches(36)
    /// Public routes: from the minimum to below this is amber with the warning label.
    public static let publicRouteWarningMeters = inches(42)
    /// Public routes: this and above is green.
    public static let publicRouteOptimalMeters = inches(48)
    /// Wheelchair turning space diameter, 60 inches (1.524 m).
    public static let turningSpaceDiameterMeters = inches(60)
    /// The configurable range for a workflow lane minimum, in inches.
    public static let workflowLaneMinimumRangeInches: ClosedRange<Double> = 42...48

    static func inches(_ value: Double) -> Double {
        (value * 254) / 10_000
    }
}

/// A configured workflow lane minimum. Construction fails outside the 42 to 48 inch range.
public struct RoomClearanceWorkflowRequirement: Sendable, Equatable {
    /// The configured minimum in canonical meters.
    public let minimumMeters: Double

    public init(minimumInches: Double) throws {
        guard minimumInches.isFinite, RoomClearanceThresholds.workflowLaneMinimumRangeInches.contains(minimumInches) else {
            throw RoomClearanceConfigurationError.workflowMinimumOutOfRange(inches: minimumInches)
        }
        minimumMeters = RoomClearanceThresholds.inches(minimumInches)
    }
}

/// A rejected clearance configuration. Nothing is evaluated with an invalid configuration.
public enum RoomClearanceConfigurationError: Error, Sendable, Equatable {
    case workflowMinimumOutOfRange(inches: Double)
}

/// The planning disclaimer text, exposed for golden checks and host copy.
public enum RoomClearancePlanningDisclaimer {
    public static let text = RoomArchitecturalSceneSchema.planningDisclaimer
}
