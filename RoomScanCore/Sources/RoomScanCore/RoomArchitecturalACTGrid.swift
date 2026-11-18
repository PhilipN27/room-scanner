import Foundation

/// ACT grids for 2-by-4 and 2-by-2 ceilings.
///
/// The grid is centered in the outline's bounding box. A module is emitted only when it lies wholly inside
/// the footprint region, so no tile crosses a hole, notch, or slanted edge. Each tile is a closed box. Main
/// and cross tees are closed T-section prisms laid along every module edge that borders an emitted module.
enum RoomArchitecturalACTGrid {
    /// Bounds the module lattice before any tile or tee is built.
    static let maximumModuleCount = 4_096
    /// Tile thickness of 5/8 in.
    static let tileThicknessMeters = 0.015875
    /// Tee flange width of 15/16 in.
    static let teeFlangeWidthMeters = 0.0238125
    /// Tee flange height of 1/8 in.
    static let teeFlangeHeightMeters = 0.003175
    /// Tee web thickness of 1/8 in.
    static let teeWebThicknessMeters = 0.003175
    /// Tee height of 1 1/2 in.
    static let teeHeightMeters = 0.0381

    /// Tees carry the metal-frame slot, distinct from the tile slot.
    private static let teeSlots = RoomNeutralPolygonMaterialSlots(top: 1, bottom: 1, wall: 1, reveal: 1)

    static func components(
        for ceiling: RoomArchitecturalCeiling,
        pitch: RoomArchitecturalCeilingGridPitch
    ) throws -> [RoomArchitecturalShellComponent] {
        let name = ceiling.id.rawValue
        let region = try RoomNeutralFootprintRegion.make(ceiling.footprint, name: name)
        let plan = region.plan
        let triangles = stride(from: 0, to: region.triangles.count, by: 3).map { start in
            PlanTriangle(
                plan[region.triangles[start]],
                plan[region.triangles[start + 1]],
                plan[region.triangles[start + 2]]
            )
        }

        var minX = plan[0].x
        var maxX = plan[0].x
        var minZ = plan[0].z
        var maxZ = plan[0].z
        for point in plan {
            minX = min(minX, point.x)
            maxX = max(maxX, point.x)
            minZ = min(minZ, point.z)
            maxZ = max(maxZ, point.z)
        }
        let moduleX = pitch.widthMeters
        let moduleZ = pitch.lengthMeters
        // The epsilon absorbs rounding in the quotient, so an exact fit keeps its last module.
        let columnQuotient = ((maxX - minX) / moduleX + 1e-9).rounded(.down)
        let rowQuotient = ((maxZ - minZ) / moduleZ + 1e-9).rounded(.down)
        guard columnQuotient * rowQuotient <= Double(maximumModuleCount) else {
            throw RoomNeutralMeshError.limitExceeded(name: name)
        }
        let columns = Int(columnQuotient)
        let rows = Int(rowQuotient)
        guard columns > 0, rows > 0 else {
            return []
        }

        let originX = minX + (maxX - minX - Double(columns) * moduleX) / 2
        let originZ = minZ + (maxZ - minZ - Double(rows) * moduleZ) / 2
        let moduleArea = moduleX * moduleZ
        var kept = [[Bool]](repeating: [Bool](repeating: false, count: columns), count: rows)
        for row in 0..<rows {
            for column in 0..<columns {
                let rectangle = PlanRectangle(
                    minX: originX + Double(column) * moduleX,
                    maxX: originX + Double(column + 1) * moduleX,
                    minZ: originZ + Double(row) * moduleZ,
                    maxZ: originZ + Double(row + 1) * moduleZ
                )
                // Triangles tile the region without overlap, so their clipped areas sum to the covered part.
                let covered = triangles.reduce(0.0) { $0 + $1.overlapArea(with: rectangle) }
                kept[row][column] = covered >= moduleArea * (1 - 1e-12)
            }
        }

        let elevation = ceiling.elevationMeters
        var result: [RoomArchitecturalShellComponent] = []
        for row in 0..<rows {
            for column in 0..<columns where kept[row][column] {
                let lower = SIMD3<Double>(originX + Double(column) * moduleX, elevation, originZ + Double(row) * moduleZ)
                let upper = SIMD3<Double>(lower.x + moduleX, elevation + tileThicknessMeters, lower.z + moduleZ)
                let mesh = try RoomNeutralMeshBuilder.box(
                    name: "\(name).tile.\(column).\(row)",
                    materialSlot: 0,
                    min: lower,
                    max: upper
                )
                result.append(RoomArchitecturalShellMeshes.makeComponent(.actTile, mesh, ceiling.materialID, closed: true))
            }
        }
        for row in 0..<rows {
            for line in 0...columns {
                let borders = (line > 0 && kept[row][line - 1]) || (line < columns && kept[row][line])
                guard borders else {
                    continue
                }
                let z = originZ + Double(row) * moduleZ
                let section = teeSection(center: originX + Double(line) * moduleX, elevation: elevation)
                let profile = section.map { SIMD3<Double>($0.lateral, $0.height, z) }
                let mesh = try RoomNeutralProfilePrism.make(
                    name: "\(name).main.\(line).\(row)",
                    profile: profile,
                    sweep: SIMD3<Double>(0, 0, moduleZ),
                    slots: teeSlots
                )
                result.append(RoomArchitecturalShellMeshes.makeComponent(.actMainTee, mesh, nil, closed: true))
            }
        }
        for line in 0...rows {
            for column in 0..<columns {
                let borders = (line > 0 && kept[line - 1][column]) || (line < rows && kept[line][column])
                guard borders else {
                    continue
                }
                let x = originX + Double(column) * moduleX
                let section = teeSection(center: originZ + Double(line) * moduleZ, elevation: elevation)
                let profile = section.map { SIMD3<Double>(x, $0.height, $0.lateral) }
                let mesh = try RoomNeutralProfilePrism.make(
                    name: "\(name).cross.\(line).\(column)",
                    profile: profile,
                    sweep: SIMD3<Double>(moduleX, 0, 0),
                    slots: teeSlots
                )
                result.append(RoomArchitecturalShellMeshes.makeComponent(.actCrossTee, mesh, nil, closed: true))
            }
        }
        return result
    }

    /// The inverted-T section of a tee: a flange at the ceiling plane under a web, centered on `center`.
    private static func teeSection(center: Double, elevation: Double) -> [(lateral: Double, height: Double)] {
        let flange = teeFlangeWidthMeters / 2
        let web = teeWebThicknessMeters / 2
        let flangeTop = elevation + teeFlangeHeightMeters
        let top = elevation + teeHeightMeters
        return [
            (center - flange, elevation),
            (center + flange, elevation),
            (center + flange, flangeTop),
            (center + web, flangeTop),
            (center + web, top),
            (center - web, top),
            (center - web, flangeTop),
            (center - flange, flangeTop)
        ]
    }
}

private struct PlanRectangle {
    let minX: Double
    let maxX: Double
    let minZ: Double
    let maxZ: Double
}

private struct PlanTriangle {
    let corners: [RoomArchitecturalPlanPoint]
    let minX: Double
    let maxX: Double
    let minZ: Double
    let maxZ: Double

    init(_ a: RoomArchitecturalPlanPoint, _ b: RoomArchitecturalPlanPoint, _ c: RoomArchitecturalPlanPoint) {
        corners = [a, b, c]
        minX = min(a.x, b.x, c.x)
        maxX = max(a.x, b.x, c.x)
        minZ = min(a.z, b.z, c.z)
        maxZ = max(a.z, b.z, c.z)
    }

    /// Area of this triangle inside the rectangle, found by clipping against its four edges.
    func overlapArea(with rectangle: PlanRectangle) -> Double {
        guard maxX > rectangle.minX, minX < rectangle.maxX, maxZ > rectangle.minZ, minZ < rectangle.maxZ else {
            return 0
        }
        var polygon = corners
        polygon = clipPolygon(polygon) { $0.x - rectangle.minX }
        polygon = clipPolygon(polygon) { rectangle.maxX - $0.x }
        polygon = clipPolygon(polygon) { $0.z - rectangle.minZ }
        polygon = clipPolygon(polygon) { rectangle.maxZ - $0.z }
        return abs(RoomArchitecturalPlanGeometry.doubledSignedArea(polygon)) / 2
    }
}

/// Sutherland-Hodgman clip keeping the part where `distance` is nonnegative.
private func clipPolygon(
    _ polygon: [RoomArchitecturalPlanPoint],
    distance: (RoomArchitecturalPlanPoint) -> Double
) -> [RoomArchitecturalPlanPoint] {
    guard let last = polygon.last else {
        return []
    }
    var output: [RoomArchitecturalPlanPoint] = []
    var previous = last
    var previousDistance = distance(last)
    for current in polygon {
        let currentDistance = distance(current)
        if currentDistance >= 0 {
            if previousDistance < 0 {
                output.append(crossing(previous, current, previousDistance, currentDistance))
            }
            output.append(current)
        } else if previousDistance >= 0 {
            output.append(crossing(previous, current, previousDistance, currentDistance))
        }
        previous = current
        previousDistance = currentDistance
    }
    return output
}

private func crossing(
    _ a: RoomArchitecturalPlanPoint,
    _ b: RoomArchitecturalPlanPoint,
    _ distanceA: Double,
    _ distanceB: Double
) -> RoomArchitecturalPlanPoint {
    let t = distanceA / (distanceA - distanceB)
    return RoomArchitecturalPlanPoint(x: a.x + (b.x - a.x) * t, z: a.z + (b.z - a.z) * t)
}
