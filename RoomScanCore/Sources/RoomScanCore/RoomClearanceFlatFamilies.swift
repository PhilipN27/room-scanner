import Foundation

/// Route-leg witnesses for flat crosscut families, from a deterministic cell decomposition.
///
/// Parallel polygon edges with unit normal n span a family of chords perpendicular to both. Every chord in the
/// family has the same length, the distance between the two edge lines, so the family is flat along a route leg.
/// The chord through the leg point at station s is the free interval of the line through that point in direction
/// n. Along the leg, that line changes only where it meets a vertex or is tangent to a circle. These stations come
/// from the domain corners and third-feature corners, and the leg endpoints add the route stations.
///
/// The decomposition gives two kinds of witnesses:
/// - an endpoint witness, the chord through each station, which is where a cell boundary is;
/// - an open-cell witness, the chord through the midpoint of each open interval between consecutive stations.
///
/// Inside an open cell, the line set is fixed, so every chord has the same length and validity. The midpoint
/// stands for the whole cell. Completeness comes from the decomposition, and the midpoint is only a representative.
enum RoomClearanceFlatFamilies {
    typealias Point = RoomArchitecturalPlanPoint
    typealias Geometry = RoomClearanceGeometry

    private static let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance
    /// Unit directions whose cross product is below this are parallel, as in `RoomClearanceCrosscut`.
    private static let parallelTolerance = 1e-9

    /// Chord witnesses for every flat family of the shapes along every route leg. Each pair is
    /// (endpoint on one boundary, endpoint on another) with its provenance, and the caller validates every pair in the
    /// original geometry.
    static func connectors(
        _ shapes: [RoomClearanceShape],
        legs: [RoomClearanceCrosscut.Leg]
    ) -> [(RoomClearanceEndpoint, RoomClearanceEndpoint)] {
        var vertices: [Point] = []
        var edges: [(Point, Point)] = []
        var circles: [(center: Point, radius: Double)] = []
        for shape in shapes {
            switch shape {
            case let .polygon(corners, _, _):
                vertices += corners
                edges += Geometry.edges(of: corners).filter { Geometry.distance($0.0, $0.1) > tolerance }
            case let .circle(center, radius, _):
                circles.append((center, radius))
            }
        }

        var pairs: [(RoomClearanceEndpoint, RoomClearanceEndpoint)] = []
        for normal in familyNormals(edges) {
            for leg in legs {
                pairs += legWitnesses(
                    normal: normal,
                    leg: leg,
                    shapes: shapes,
                    vertices: vertices,
                    circles: circles
                )
            }
        }
        return pairs
    }

    /// The unit normals of the edge directions that have a parallel edge on another line. Each direction appears
    /// once, so a family is enumerated once however many edges share its direction.
    private static func familyNormals(_ edges: [(Point, Point)]) -> [Point] {
        var normals: [Point] = []
        for (index, first) in edges.enumerated() {
            guard let unitSpan = Geometry.unit(Geometry.subtract(first.1, first.0)) else {
                continue
            }
            var hasOffsetPartner = false
            for (otherIndex, other) in edges.enumerated() where otherIndex != index {
                guard let otherUnit = Geometry.unit(Geometry.subtract(other.1, other.0)),
                      abs(Geometry.cross(unitSpan, otherUnit)) <= parallelTolerance
                else {
                    continue
                }
                if abs(Geometry.cross(unitSpan, Geometry.subtract(other.0, first.0))) > tolerance {
                    hasOffsetPartner = true
                    break
                }
            }
            guard hasOffsetPartner else {
                continue
            }
            let normal = Geometry.leftNormal(unitSpan)
            if !normals.contains(where: { abs(Geometry.cross($0, normal)) <= parallelTolerance }) {
                normals.append(normal)
            }
        }
        return normals
    }

    /// The endpoint and open-cell chord witnesses of one family along one leg.
    private static func legWitnesses(
        normal: Point,
        leg: RoomClearanceCrosscut.Leg,
        shapes: [RoomClearanceShape],
        vertices: [Point],
        circles: [(center: Point, radius: Double)]
    ) -> [(RoomClearanceEndpoint, RoomClearanceEndpoint)] {
        // The leg point at station s is origin + s * direction. A leg parallel to the chord direction has no
        // chord that crosses it, so it contributes nothing.
        let slope = Geometry.cross(leg.direction, normal)
        guard abs(slope) > parallelTolerance else {
            return []
        }
        // The line through the leg point at station s, in direction n, contains a vertex w at s = cross(w - O, n) / slope.
        // It is tangent to a circle (c, r) at s = (cross(c - O, n) -/+ r) / slope.
        let origin = leg.origin
        var stations: [Double] = [0, leg.length]
        for vertex in vertices {
            stations.append(Geometry.cross(Geometry.subtract(vertex, origin), normal) / slope)
        }
        for circle in circles {
            let offset = Geometry.cross(Geometry.subtract(circle.center, origin), normal)
            stations.append((offset - circle.radius) / slope)
            stations.append((offset + circle.radius) / slope)
        }
        let cells = distinctStations(stations, length: leg.length)

        var witnessStations = cells
        for (low, high) in zip(cells, cells.dropFirst()) where high - low > tolerance {
            witnessStations.append((low + high) / 2)
        }

        let exactNormal = RoomClearanceExactLineHits.exactDirection(of: normal)
        var pairs: [(RoomClearanceEndpoint, RoomClearanceEndpoint)] = []
        for station in witnessStations {
            let point = Geometry.add(origin, Geometry.scale(leg.direction, station))
            let hits = lineHits(origin: point, normal: normal, exactNormal: exactNormal, shapes: shapes)
            // A hit on the leg point itself means the route touches an obstacle there, so no crosscut crosses it.
            guard hits.allSatisfy({ abs($0.parameter) > tolerance }) else {
                continue
            }
            if let below = hits.last(where: { $0.parameter < 0 }), let above = hits.first(where: { $0.parameter > 0 }) {
                pairs.append((below.endpoint, above.endpoint))
            }
        }
        return pairs
    }

    /// The boundary hits of the line through `origin` in direction `normal`, sorted by parameter. Each polygon edge
    /// contributes through the exact line hits, so its endpoints are stored or exact crossings. Each circle contributes its
    /// roots as in `RoomClearanceCrosscut.lineHits`, with computed provenance.
    private static func lineHits(
        origin: Point,
        normal: Point,
        exactNormal: RoomClearanceExactLineHits.ExactDirection,
        shapes: [RoomClearanceShape]
    ) -> [RoomClearanceExactLineHits.Hit] {
        var hits: [RoomClearanceExactLineHits.Hit] = []
        for shape in shapes {
            switch shape {
            case let .polygon(corners, _, _):
                hits += RoomClearanceExactLineHits.polygonHits(
                    origin: origin,
                    direction: normal,
                    exactDirection: exactNormal,
                    corners: corners
                )
            case .circle:
                for root in RoomClearanceCrosscut.lineHits(origin: origin, direction: normal, shapes: [shape]) {
                    hits.append(RoomClearanceExactLineHits.Hit(parameter: root.parameter, endpoint: .computed(root.point)))
                }
            }
        }
        return hits.sorted { $0.parameter < $1.parameter }
    }

    /// Sorted, deduplicated stations clipped to the leg. The leg endpoints are always present.
    private static func distinctStations(_ stations: [Double], length: Double) -> [Double] {
        let clipped = stations
            .filter { $0.isFinite && $0 >= -tolerance && $0 <= length + tolerance }
            .map { min(max($0, 0), length) }
            .sorted()
        var distinct: [Double] = []
        for station in clipped where distinct.last.map({ station - $0 > tolerance }) ?? true {
            distinct.append(station)
        }
        return distinct
    }
}
