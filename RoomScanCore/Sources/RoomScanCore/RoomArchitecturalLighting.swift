import Foundation

/// The five approved HDRI environments, in specification order.
public enum RoomHDRI: String, CaseIterable, Codable, Sendable, Equatable {
    case morning
    case middayClear = "midday-clear"
    case overcastSoft = "overcast-soft"
    case goldenHour = "golden-hour"
    case eveningInteriorShowcase = "evening-interior-showcase"
}

/// The environment image and the directional sun. Angles are in degrees. Azimuth is in [0, 360).
/// Elevation is above the horizon and is in [0, 90].
public struct RoomDaylightSettings: Codable, Sendable, Equatable {
    public let hdri: RoomHDRI
    public let sunAzimuthDegrees: Double
    public let sunElevationDegrees: Double

    public init(hdri: RoomHDRI, sunAzimuthDegrees: Double, sunElevationDegrees: Double) {
        self.hdri = hdri
        self.sunAzimuthDegrees = sunAzimuthDegrees
        self.sunElevationDegrees = sunElevationDegrees
    }

    private enum CodingKeys: String, CodingKey {
        case hdri, sunAzimuthDegrees, sunElevationDegrees
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawHDRI = try container.decode(String.self, forKey: .hdri)
        guard let hdri = RoomHDRI(rawValue: rawHDRI) else {
            throw RoomArchitecturalSceneError.invalid(path: "lightingRig.daylight.hdri", reason: .unsupportedOption)
        }
        self.init(
            hdri: hdri,
            sunAzimuthDegrees: try container.decode(Double.self, forKey: .sunAzimuthDegrees),
            sunElevationDegrees: try container.decode(Double.self, forKey: .sunElevationDegrees)
        )
    }
}

/// ACT module sizes. Each size names the only ceiling variant whose grid it can sit on.
public enum RoomLightingTrofferSize: String, Codable, Sendable, Equatable, Hashable {
    /// A 2 by 4 foot module, 24 inches across the ceiling X axis and 48 inches along Z.
    case twoByFour = "2x4"
    /// A 2 by 2 foot module, 24 inches on both axes.
    case twoByTwo = "2x2"
}

/// The illuminance band a light serves, in lux.
public struct RoomLightingTargetLux: Codable, Sendable, Equatable, Hashable {
    public let minimumLux: Double
    public let maximumLux: Double

    public init(minimumLux: Double, maximumLux: Double) {
        self.minimumLux = minimumLux
        self.maximumLux = maximumLux
    }

    private enum CodingKeys: String, CodingKey {
        case minimumLux, maximumLux
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            minimumLux: try container.decode(Double.self, forKey: .minimumLux),
            maximumLux: try container.decode(Double.self, forKey: .maximumLux)
        )
    }
}

/// A recessed troffer on one full ACT module. Its center is the exact module center, derived from
/// the ceiling grid, and its elevation is the ceiling plane.
public struct RoomLightingTroffer: Codable, Sendable, Equatable {
    public let id: RoomArchitecturalIdentifier
    public let ceilingID: RoomArchitecturalIdentifier
    public let gridRow: Int
    public let gridColumn: Int
    public let size: RoomLightingTrofferSize
    public let center: RoomArchitecturalPlanPoint
    public let elevationMeters: Double
    public let rotationRadians: Double
    public let colorTemperatureKelvin: Int
    public let targetLux: RoomLightingTargetLux

    public init(
        id: RoomArchitecturalIdentifier,
        ceilingID: RoomArchitecturalIdentifier,
        gridRow: Int,
        gridColumn: Int,
        size: RoomLightingTrofferSize,
        center: RoomArchitecturalPlanPoint,
        elevationMeters: Double,
        rotationRadians: Double,
        colorTemperatureKelvin: Int,
        targetLux: RoomLightingTargetLux
    ) {
        self.id = id
        self.ceilingID = ceilingID
        self.gridRow = gridRow
        self.gridColumn = gridColumn
        self.size = size
        self.center = center
        self.elevationMeters = elevationMeters
        self.rotationRadians = rotationRadians
        self.colorTemperatureKelvin = colorTemperatureKelvin
        self.targetLux = targetLux
    }

    private enum CodingKeys: String, CodingKey {
        case id, ceilingID, gridRow, gridColumn, size, center, elevationMeters, rotationRadians
        case colorTemperatureKelvin, targetLux
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(RoomArchitecturalIdentifier.self, forKey: .id),
            ceilingID: try container.decode(RoomArchitecturalIdentifier.self, forKey: .ceilingID),
            gridRow: try container.decode(Int.self, forKey: .gridRow),
            gridColumn: try container.decode(Int.self, forKey: .gridColumn),
            size: try container.decode(RoomLightingTrofferSize.self, forKey: .size),
            center: try container.decode(RoomArchitecturalPlanPoint.self, forKey: .center),
            elevationMeters: try container.decode(Double.self, forKey: .elevationMeters),
            rotationRadians: try container.decode(Double.self, forKey: .rotationRadians),
            colorTemperatureKelvin: try container.decode(Int.self, forKey: .colorTemperatureKelvin),
            targetLux: try container.decode(RoomLightingTargetLux.self, forKey: .targetLux)
        )
    }
}

/// The kind of linear strip light.
public enum RoomLightingStripKind: String, Codable, Sendable, Equatable {
    case underShelf = "under-shelf"
    case underCabinet = "under-cabinet"
}

/// A linear 4000 K strip under a shelf or cabinet. A host fixture is optional and must name a
/// placed fixture in the same scene.
public struct RoomLightingStrip: Codable, Sendable, Equatable {
    public let id: RoomArchitecturalIdentifier
    public let kind: RoomLightingStripKind
    public let start: RoomArchitecturalPlanPoint
    public let end: RoomArchitecturalPlanPoint
    public let elevationMeters: Double
    public let hostFixtureID: RoomArchitecturalIdentifier?
    public let colorTemperatureKelvin: Int

    public init(
        id: RoomArchitecturalIdentifier,
        kind: RoomLightingStripKind,
        start: RoomArchitecturalPlanPoint,
        end: RoomArchitecturalPlanPoint,
        elevationMeters: Double,
        hostFixtureID: RoomArchitecturalIdentifier?,
        colorTemperatureKelvin: Int
    ) {
        self.id = id
        self.kind = kind
        self.start = start
        self.end = end
        self.elevationMeters = elevationMeters
        self.hostFixtureID = hostFixtureID
        self.colorTemperatureKelvin = colorTemperatureKelvin
    }

    private enum CodingKeys: String, CodingKey {
        case id, kind, start, end, elevationMeters, hostFixtureID, colorTemperatureKelvin
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(RoomArchitecturalIdentifier.self, forKey: .id),
            kind: try container.decode(RoomLightingStripKind.self, forKey: .kind),
            start: try container.decode(RoomArchitecturalPlanPoint.self, forKey: .start),
            end: try container.decode(RoomArchitecturalPlanPoint.self, forKey: .end),
            elevationMeters: try container.decode(Double.self, forKey: .elevationMeters),
            hostFixtureID: try container.decodeIfPresent(RoomArchitecturalIdentifier.self, forKey: .hostFixtureID),
            colorTemperatureKelvin: try container.decode(Int.self, forKey: .colorTemperatureKelvin)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(kind, forKey: .kind)
        try container.encode(start, forKey: .start)
        try container.encode(end, forKey: .end)
        try container.encode(elevationMeters, forKey: .elevationMeters)
        try container.encodeIfPresent(hostFixtureID, forKey: .hostFixtureID)
        try container.encode(colorTemperatureKelvin, forKey: .colorTemperatureKelvin)
    }
}

/// A cylindrical pendant hung from a point above the floor by a cord, with its body below the cord.
public struct RoomLightingPendant: Codable, Sendable, Equatable {
    public let id: RoomArchitecturalIdentifier
    public let center: RoomArchitecturalPlanPoint
    public let suspendedFromElevationMeters: Double
    public let cordLengthMeters: Double
    public let bodyDiameterMeters: Double
    public let bodyHeightMeters: Double
    public let colorTemperatureKelvin: Int

    public init(
        id: RoomArchitecturalIdentifier,
        center: RoomArchitecturalPlanPoint,
        suspendedFromElevationMeters: Double,
        cordLengthMeters: Double,
        bodyDiameterMeters: Double,
        bodyHeightMeters: Double,
        colorTemperatureKelvin: Int
    ) {
        self.id = id
        self.center = center
        self.suspendedFromElevationMeters = suspendedFromElevationMeters
        self.cordLengthMeters = cordLengthMeters
        self.bodyDiameterMeters = bodyDiameterMeters
        self.bodyHeightMeters = bodyHeightMeters
        self.colorTemperatureKelvin = colorTemperatureKelvin
    }

    private enum CodingKeys: String, CodingKey {
        case id, center, suspendedFromElevationMeters, cordLengthMeters
        case bodyDiameterMeters, bodyHeightMeters, colorTemperatureKelvin
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(RoomArchitecturalIdentifier.self, forKey: .id),
            center: try container.decode(RoomArchitecturalPlanPoint.self, forKey: .center),
            suspendedFromElevationMeters: try container.decode(Double.self, forKey: .suspendedFromElevationMeters),
            cordLengthMeters: try container.decode(Double.self, forKey: .cordLengthMeters),
            bodyDiameterMeters: try container.decode(Double.self, forKey: .bodyDiameterMeters),
            bodyHeightMeters: try container.decode(Double.self, forKey: .bodyHeightMeters),
            colorTemperatureKelvin: try container.decode(Int.self, forKey: .colorTemperatureKelvin)
        )
    }
}

/// Every authored light and the daylight setting for one scene. Collections are stored in
/// identifier order, so the same rig always encodes to the same bytes.
public struct RoomLightingRig: Codable, Sendable, Equatable {
    public let daylight: RoomDaylightSettings
    public let troffers: [RoomLightingTroffer]
    public let strips: [RoomLightingStrip]
    public let pendants: [RoomLightingPendant]

    /// Stores each collection in identifier order. Validation runs when a scene holds the rig.
    public init(
        daylight: RoomDaylightSettings,
        troffers: [RoomLightingTroffer],
        strips: [RoomLightingStrip],
        pendants: [RoomLightingPendant]
    ) {
        self.daylight = daylight
        self.troffers = troffers.sorted { $0.id < $1.id }
        self.strips = strips.sorted { $0.id < $1.id }
        self.pendants = pendants.sorted { $0.id < $1.id }
    }

    private enum CodingKeys: String, CodingKey {
        case daylight, troffers, strips, pendants
    }

    public init(from decoder: Decoder) throws {
        try decoder.requireClosedKeys(CodingKeys.self)
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let troffers = try container.decode([RoomLightingTroffer].self, forKey: .troffers)
        let strips = try container.decode([RoomLightingStrip].self, forKey: .strips)
        let pendants = try container.decode([RoomLightingPendant].self, forKey: .pendants)
        try RoomArchitecturalCollectionOrder.requireSorted(troffers.map(\.id), path: "lightingRig.troffers")
        try RoomArchitecturalCollectionOrder.requireSorted(strips.map(\.id), path: "lightingRig.strips")
        try RoomArchitecturalCollectionOrder.requireSorted(pendants.map(\.id), path: "lightingRig.pendants")
        self.init(
            daylight: try container.decode(RoomDaylightSettings.self, forKey: .daylight),
            troffers: troffers,
            strips: strips,
            pendants: pendants
        )
    }
}

/// The two approved one-tap lighting presets.
public enum RoomLightingPreset: String, CaseIterable, Sendable, Equatable {
    /// Pharmacist verification: 4000 K troffers at 500 to 750 lux.
    case rxClinical = "rx-clinical"
    /// Retail sales floor: 3500 K troffers at 350 to 500 lux.
    case retailSales = "retail-sales"

    public var colorTemperatureKelvin: Int {
        switch self {
        case .rxClinical: return 4000
        case .retailSales: return 3500
        }
    }

    public var targetLux: RoomLightingTargetLux {
        switch self {
        case .rxClinical: return RoomLightingTargetLux(minimumLux: 500, maximumLux: 750)
        case .retailSales: return RoomLightingTargetLux(minimumLux: 350, maximumLux: 500)
        }
    }
}

/// Lighting rules shared by generation and validation.
public enum RoomLightingRules {
    /// The daylight a new rig starts with: midday clear, sun at 180 degrees and 60 degrees up.
    public static let defaultDaylight = RoomDaylightSettings(hdri: .middayClear, sunAzimuthDegrees: 180, sunElevationDegrees: 60)
    /// The strip color temperature. Under-shelf and under-cabinet strips are always 4000 K.
    public static let stripColorTemperatureKelvin = 4000
    /// The accepted troffer and pendant color temperatures.
    public static let colorTemperatureKelvinRange = 2_700...6_500
    /// The highest accepted target illuminance.
    public static let maximumTargetLux = 10_000.0

    /// The module size a ceiling variant accepts. Non-ACT variants accept no troffers.
    static func trofferSize(for variant: RoomArchitecturalCeilingVariant) -> RoomLightingTrofferSize? {
        switch variant {
        case .actTwoByFour: return .twoByFour
        case .actTwoByTwo: return .twoByTwo
        case .flatDrywall, .exposedPlenum: return nil
        }
    }

    static func gridPitch(for size: RoomLightingTrofferSize) -> RoomArchitecturalCeilingGridPitch {
        switch size {
        case .twoByFour: return .twoByFour
        case .twoByTwo: return .twoByTwo
        }
    }
}

/// Deterministic module geometry for ACT ceilings. Modules index from the footprint's minimum
/// corner. A module is valid only when it lies wholly inside the footprint and off every hole.
enum RoomLightingModuleGeometry {
    private static let lengthTolerance = RoomArchitecturalPlanGeometry.lengthTolerance
    private static let areaTolerance = RoomArchitecturalPlanGeometry.areaTolerance

    struct Rectangle: Equatable {
        let minX: Double
        let maxX: Double
        let minZ: Double
        let maxZ: Double
    }

    static func origin(of footprint: RoomArchitecturalFootprint) -> RoomArchitecturalPlanPoint {
        RoomArchitecturalPlanPoint(
            x: footprint.polygonCorners.map(\.x).min() ?? 0,
            z: footprint.polygonCorners.map(\.z).min() ?? 0
        )
    }

    static func rectangle(
        origin: RoomArchitecturalPlanPoint,
        pitch: RoomArchitecturalCeilingGridPitch,
        row: Int,
        column: Int
    ) -> Rectangle {
        let minX = origin.x + Double(column) * pitch.widthMeters
        let minZ = origin.z + Double(row) * pitch.lengthMeters
        return Rectangle(
            minX: minX,
            maxX: minX + pitch.widthMeters,
            minZ: minZ,
            maxZ: minZ + pitch.lengthMeters
        )
    }

    static func center(of rectangle: Rectangle) -> RoomArchitecturalPlanPoint {
        RoomArchitecturalPlanPoint(
            x: (rectangle.minX + rectangle.maxX) / 2,
            z: (rectangle.minZ + rectangle.maxZ) / 2
        )
    }

    static func isNear(_ a: Double, _ b: Double) -> Bool {
        abs(a - b) <= lengthTolerance
    }

    /// True when the rectangle lies inside the outer ring, does not reach any hole, and is not
    /// split by an edge. Touching edges and corners are allowed.
    static func fits(_ rectangle: Rectangle, in footprint: RoomArchitecturalFootprint) -> Bool {
        let corners = [
            RoomArchitecturalPlanPoint(x: rectangle.minX, z: rectangle.minZ),
            RoomArchitecturalPlanPoint(x: rectangle.maxX, z: rectangle.minZ),
            RoomArchitecturalPlanPoint(x: rectangle.maxX, z: rectangle.maxZ),
            RoomArchitecturalPlanPoint(x: rectangle.minX, z: rectangle.maxZ)
        ]
        let rectangleRing = corners
        let center = center(of: rectangle)
        let outer = footprint.polygonCorners

        guard corners.allSatisfy({ closedContains($0, in: outer) }),
              strictlyInside(center, in: outer),
              !outer.contains(where: { strictlyInsideRectangle($0, rectangle) }),
              !anyProperCrossing(outer, rectangleRing)
        else {
            return false
        }

        for hole in footprint.holes {
            let ring = hole.polygonCorners
            if ring.contains(where: { strictlyInsideRectangle($0, rectangle) })
                || anyProperCrossing(ring, rectangleRing)
                || strictlyInside(center, in: ring) {
                return false
            }
        }
        return true
    }

    private static func strictlyInsideRectangle(_ point: RoomArchitecturalPlanPoint, _ rectangle: Rectangle) -> Bool {
        point.x > rectangle.minX + lengthTolerance && point.x < rectangle.maxX - lengthTolerance
            && point.z > rectangle.minZ + lengthTolerance && point.z < rectangle.maxZ - lengthTolerance
    }

    private static func closedContains(_ point: RoomArchitecturalPlanPoint, in ring: [RoomArchitecturalPlanPoint]) -> Bool {
        onBoundary(point, ring) || strictlyInside(point, in: ring)
    }

    private static func strictlyInside(_ point: RoomArchitecturalPlanPoint, in ring: [RoomArchitecturalPlanPoint]) -> Bool {
        guard !onBoundary(point, ring) else { return false }
        var inside = false
        for (a, b) in edges(ring) where (a.z > point.z) != (b.z > point.z) {
            let crossingX = a.x + (point.z - a.z) * (b.x - a.x) / (b.z - a.z)
            if point.x < crossingX {
                inside.toggle()
            }
        }
        return inside
    }

    private static func onBoundary(_ point: RoomArchitecturalPlanPoint, _ ring: [RoomArchitecturalPlanPoint]) -> Bool {
        edges(ring).contains { edge in
            let (a, b) = edge
            let length = hypot(b.x - a.x, b.z - a.z)
            guard length > 0 else { return false }
            let distance = abs(orientation(a, b, point)) / length
            let withinX = point.x >= min(a.x, b.x) - lengthTolerance && point.x <= max(a.x, b.x) + lengthTolerance
            let withinZ = point.z >= min(a.z, b.z) - lengthTolerance && point.z <= max(a.z, b.z) + lengthTolerance
            return distance <= lengthTolerance && withinX && withinZ
        }
    }

    /// Two ring edges cross at a point interior to both. Shared endpoints and collinear overlaps do not count.
    private static func anyProperCrossing(_ ring: [RoomArchitecturalPlanPoint], _ rectangleRing: [RoomArchitecturalPlanPoint]) -> Bool {
        for (a, b) in edges(ring) {
            for (c, d) in edges(rectangleRing) where properlyCross(a, b, c, d) {
                return true
            }
        }
        return false
    }

    private static func properlyCross(
        _ a: RoomArchitecturalPlanPoint,
        _ b: RoomArchitecturalPlanPoint,
        _ c: RoomArchitecturalPlanPoint,
        _ d: RoomArchitecturalPlanPoint
    ) -> Bool {
        let d1 = orientation(c, d, a)
        let d2 = orientation(c, d, b)
        let d3 = orientation(a, b, c)
        let d4 = orientation(a, b, d)
        return opposite(d1, d2) && opposite(d3, d4)
    }

    private static func opposite(_ x: Double, _ y: Double) -> Bool {
        (x > areaTolerance && y < -areaTolerance) || (x < -areaTolerance && y > areaTolerance)
    }

    private static func orientation(
        _ origin: RoomArchitecturalPlanPoint,
        _ a: RoomArchitecturalPlanPoint,
        _ b: RoomArchitecturalPlanPoint
    ) -> Double {
        (a.x - origin.x) * (b.z - origin.z) - (a.z - origin.z) * (b.x - origin.x)
    }

    private static func edges(_ ring: [RoomArchitecturalPlanPoint]) -> [(RoomArchitecturalPlanPoint, RoomArchitecturalPlanPoint)] {
        ring.indices.map { index in
            (ring[index], ring[(index + 1) % ring.count])
        }
    }
}

/// Generates the one-tap lighting for a scene. The result is a complete ordinary scene, so it
/// validates and commits like any other authored change.
public enum RoomLightingAutoLayout {
    /// Replaces every troffer on every ACT ceiling with the preset's troffers. Strips, pendants,
    /// and daylight keep their authored values. A scene with no ACT ceiling fails closed.
    public static func applyingPreset(_ preset: RoomLightingPreset, to scene: RoomArchitecturalScene) throws -> RoomArchitecturalScene {
        let actCeilings = scene.ceilings.filter { RoomLightingRules.trofferSize(for: $0.variant) != nil }
        guard !actCeilings.isEmpty else {
            throw RoomArchitecturalSceneError.invalid(path: "ceilings", reason: .unsupportedVariant)
        }

        var troffers: [RoomLightingTroffer] = []
        for ceiling in actCeilings {
            troffers += try trofferModules(for: ceiling, preset: preset)
        }

        let authored = scene.lightingRig
        let rig = RoomLightingRig(
            daylight: authored?.daylight ?? RoomLightingRules.defaultDaylight,
            troffers: troffers,
            strips: authored?.strips ?? [],
            pendants: authored?.pendants ?? []
        )
        return try scene.replacingLightingRig(rig)
    }

    /// Full modules only, in row-major order from the footprint's minimum corner.
    private static func trofferModules(
        for ceiling: RoomArchitecturalCeiling,
        preset: RoomLightingPreset
    ) throws -> [RoomLightingTroffer] {
        guard let size = RoomLightingRules.trofferSize(for: ceiling.variant) else { return [] }
        let pitch = RoomLightingRules.gridPitch(for: size)
        let origin = RoomLightingModuleGeometry.origin(of: ceiling.footprint)
        let outer = ceiling.footprint.polygonCorners
        let width = (outer.map(\.x).max() ?? 0) - origin.x
        let depth = (outer.map(\.z).max() ?? 0) - origin.z
        // The tolerance keeps an exact fit, such as 96 inches over 24-inch modules, from rounding down.
        let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance
        let columnCount = Int(((width + tolerance) / pitch.widthMeters).rounded(.down))
        let rowCount = Int(((depth + tolerance) / pitch.lengthMeters).rounded(.down))
        guard rowCount * columnCount <= RoomArchitecturalSceneLimits.maximumCollectionCount else {
            throw RoomArchitecturalSceneError.limitExceeded(path: "ceilings[\(ceiling.id.rawValue)]")
        }

        var troffers: [RoomLightingTroffer] = []
        for row in 0..<max(rowCount, 0) {
            for column in 0..<max(columnCount, 0) {
                let rectangle = RoomLightingModuleGeometry.rectangle(origin: origin, pitch: pitch, row: row, column: column)
                guard RoomLightingModuleGeometry.fits(rectangle, in: ceiling.footprint) else { continue }
                troffers.append(
                    RoomLightingTroffer(
                        id: try RoomArchitecturalIdentifier(validating: "\(ceiling.id.rawValue).troffer.r\(row).c\(column)"),
                        ceilingID: ceiling.id,
                        gridRow: row,
                        gridColumn: column,
                        size: size,
                        center: RoomLightingModuleGeometry.center(of: rectangle),
                        elevationMeters: ceiling.elevationMeters,
                        rotationRadians: 0,
                        colorTemperatureKelvin: preset.colorTemperatureKelvin,
                        targetLux: preset.targetLux
                    )
                )
            }
        }
        return troffers
    }
}
