import Foundation

/// A closed ring of footprint vertices, stored as consecutive global indices.
struct RoomNeutralPolygonRing: Equatable {
    let offset: Int
    let count: Int

    var indices: Range<Int> {
        offset..<(offset + count)
    }

    func next(_ vertex: Int) -> Int {
        offset + (vertex - offset + 1) % count
    }

    func previous(_ vertex: Int) -> Int {
        offset + (vertex - offset + count - 1) % count
    }
}

/// Joins every hole to the contour, producing one merged ring that ear clipping can triangulate.
///
/// A bridge joins a hole vertex to a vertex already on the merged ring. It is accepted only when it
/// lies inside the footprint, crosses or touches no edge, and runs along no edge at either end. A
/// bridge that runs along an edge leaves a flat corner, and a vertex that touches another edge would
/// hide a vertex from ear clipping. A ring vertex may take more than one bridge. The bridge then
/// attaches to the copy whose interior angle contains it.
enum RoomNeutralPolygonBridges {
    /// Returns the merged ring as global indices, with each hole spliced in after its bridge end. Holes
    /// join in the order of their leftmost vertex, so the result does not depend on declaration order.
    /// Returns nil when some hole has no admissible bridge.
    static func mergedRing(
        points: [RoomArchitecturalPlanPoint],
        rings: [RoomNeutralPolygonRing]
    ) -> [Int]? {
        var planner = Planner(points: points, rings: rings)
        return planner.merge()
    }
}

/// State for one merge. Obstacles hold every boundary edge and every bridge chosen so far.
private struct Planner {
    private let points: [RoomArchitecturalPlanPoint]
    private let rings: [RoomNeutralPolygonRing]
    private let ringPoints: [[RoomArchitecturalPlanPoint]]
    private var sequence: [Int]
    private var obstacles: [(Int, Int)]
    /// Vertices already on the merged ring, in the order they joined.
    private var onRing: [Int]

    init(points: [RoomArchitecturalPlanPoint], rings: [RoomNeutralPolygonRing]) {
        self.points = points
        self.rings = rings
        ringPoints = rings.map { ring in ring.indices.map { points[$0] } }
        var edges: [(Int, Int)] = []
        for ring in rings {
            for vertex in ring.indices {
                edges.append((vertex, ring.next(vertex)))
            }
        }
        obstacles = edges
        sequence = Array(rings[0].indices)
        onRing = Array(rings[0].indices)
    }

    mutating func merge() -> [Int]? {
        let holes = rings.indices.dropFirst().sorted { first, second in
            lessInXZ(leftmost(rings[first]), leftmost(rings[second]))
        }
        for position in holes {
            guard splice(position) else {
                return nil
            }
        }
        return sequence
    }

    /// Joins the hole at `position` to the merged ring. Returns false when no admissible bridge exists.
    private mutating func splice(_ position: Int) -> Bool {
        let ring = rings[position]
        for holeVertex in ring.indices.sorted(by: { lessInXZ($0, $1) }) {
            let origin = points[holeVertex]
            let candidates = onRing.sorted { first, second in
                let firstDistance = RoomArchitecturalPlanGeometry.distance(origin, points[first])
                let secondDistance = RoomArchitecturalPlanGeometry.distance(origin, points[second])
                return firstDistance != secondDistance ? firstDistance < secondDistance : first < second
            }
            for ringVertex in candidates {
                guard let after = attachment(holeVertex, ringVertex) else {
                    continue
                }
                // Walk the whole hole from its bridge end, then return to the bridge end and the ring vertex.
                var inserted: [Int] = []
                var vertex = holeVertex
                repeat {
                    inserted.append(vertex)
                    vertex = ring.next(vertex)
                } while vertex != holeVertex
                inserted.append(holeVertex)
                inserted.append(ringVertex)
                sequence.insert(contentsOf: inserted, at: after + 1)
                obstacles.append((holeVertex, ringVertex))
                onRing.append(contentsOf: ring.indices)
                return true
            }
        }
        return false
    }

    /// The position in the merged ring after which a bridge from `holeVertex` to `ringVertex` splices in,
    /// or nil when the bridge is not admissible.
    private func attachment(_ holeVertex: Int, _ ringVertex: Int) -> Int? {
        let start = points[holeVertex]
        let end = points[ringVertex]
        for (first, second) in obstacles {
            if first == holeVertex || second == holeVertex || first == ringVertex || second == ringVertex {
                // An edge that meets the bridge at an end must not lie on the bridge line.
                let other = first == holeVertex || first == ringVertex ? second : first
                if isOnLine(points[other], start, end) {
                    return nil
                }
            } else if RoomArchitecturalPlanGeometry.segmentsTouchOrCross(start, end, points[first], points[second]) {
                return nil
            }
        }

        // With no crossings, the open bridge lies wholly inside or wholly outside the footprint.
        let middle = RoomArchitecturalPlanPoint(x: (start.x + end.x) / 2, z: (start.z + end.z) / 2)
        guard RoomArchitecturalPlanGeometry.containsStrictly(middle, in: ringPoints[0]),
              !ringPoints.dropFirst().contains(where: { RoomArchitecturalPlanGeometry.containsStrictly(middle, in: $0) })
        else {
            return nil
        }

        // Choose the copy of the ring vertex whose interior angle contains the bridge.
        let count = sequence.count
        for position in sequence.indices where sequence[position] == ringVertex {
            let previous = points[sequence[(position + count - 1) % count]]
            let next = points[sequence[(position + 1) % count]]
            if locallyInside(vertex: end, previous: previous, next: next, toward: start) {
                return position
            }
        }
        return nil
    }

    /// The interior-angle test used by ear clipping: the segment from `vertex` toward `target` starts
    /// into the angle between `previous` and `next`.
    private func locallyInside(
        vertex: RoomArchitecturalPlanPoint,
        previous: RoomArchitecturalPlanPoint,
        next: RoomArchitecturalPlanPoint,
        toward target: RoomArchitecturalPlanPoint
    ) -> Bool {
        if turn(previous, vertex, next) < 0 {
            return turn(vertex, target, next) >= 0 && turn(vertex, previous, target) >= 0
        }
        return turn(vertex, target, previous) < 0 || turn(vertex, next, target) < 0
    }

    /// Twice the signed area of a, b, c in the plan. Negative for a counterclockwise turn at b.
    private func turn(
        _ a: RoomArchitecturalPlanPoint,
        _ b: RoomArchitecturalPlanPoint,
        _ c: RoomArchitecturalPlanPoint
    ) -> Double {
        (b.z - a.z) * (c.x - b.x) - (b.x - a.x) * (c.z - b.z)
    }

    private func isOnLine(
        _ point: RoomArchitecturalPlanPoint,
        _ start: RoomArchitecturalPlanPoint,
        _ end: RoomArchitecturalPlanPoint
    ) -> Bool {
        let length = RoomArchitecturalPlanGeometry.distance(start, end)
        guard length > 0 else {
            return true
        }
        let offLine = abs(RoomArchitecturalPlanGeometry.cross(start, end, point)) / length
        return offLine <= RoomArchitecturalPlanGeometry.lengthTolerance
    }

    private func leftmost(_ ring: RoomNeutralPolygonRing) -> Int {
        ring.indices.min { lessInXZ($0, $1) } ?? ring.offset
    }

    /// Orders vertices by x, then z, then index.
    private func lessInXZ(_ first: Int, _ second: Int) -> Bool {
        let a = points[first]
        let b = points[second]
        if a.x != b.x {
            return a.x < b.x
        }
        if a.z != b.z {
            return a.z < b.z
        }
        return first < second
    }
}
