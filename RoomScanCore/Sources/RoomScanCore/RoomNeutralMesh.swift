import Foundation

/// Typed failures for neutral mesh generation. Generators throw these before any output is built,
/// so a failed call never returns a partial mesh.
public enum RoomNeutralMeshError: Error, Equatable, Sendable {
    case degenerateGeometry(name: String)
    case nonFiniteValue(name: String)
    case invalidMesh(name: String, reason: String)
    case limitExceeded(name: String)
}

/// One contiguous index range bound to one material slot.
public struct RoomNeutralSubmesh: Equatable, Sendable {
    public let materialSlot: Int
    public let indexStart: Int
    public let indexCount: Int

    public init(materialSlot: Int, indexStart: Int, indexCount: Int) {
        self.materialSlot = materialSlot
        self.indexStart = indexStart
        self.indexCount = indexCount
    }
}

/// Indexed triangle mesh with per-vertex normals, tangents (xyz plus handedness w), and physical
/// UV0 in meters. Vertices are not shared across hard edges, so normals stay sharp.
public struct RoomNeutralMesh: Equatable, Sendable {
    public let name: String
    public internal(set) var positions: [SIMD3<Double>]
    public internal(set) var normals: [SIMD3<Double>]
    public internal(set) var tangents: [SIMD4<Double>]
    public internal(set) var uv0: [SIMD2<Double>]
    public internal(set) var indices: [UInt32]
    public internal(set) var submeshes: [RoomNeutralSubmesh]

    public init(
        name: String,
        positions: [SIMD3<Double>],
        normals: [SIMD3<Double>],
        tangents: [SIMD4<Double>],
        uv0: [SIMD2<Double>],
        indices: [UInt32],
        submeshes: [RoomNeutralSubmesh]
    ) throws {
        let vertexCount = positions.count
        guard normals.count == vertexCount, tangents.count == vertexCount, uv0.count == vertexCount else {
            throw RoomNeutralMeshError.invalidMesh(name: name, reason: "attribute counts differ")
        }
        guard indices.count % 3 == 0 else {
            throw RoomNeutralMeshError.invalidMesh(name: name, reason: "index count is not a multiple of three")
        }
        let finite = positions.allSatisfy(isFinite3) && normals.allSatisfy(isFinite3)
            && tangents.allSatisfy { isFinite3(SIMD3($0.x, $0.y, $0.z)) && $0.w.isFinite }
            && uv0.allSatisfy { $0.x.isFinite && $0.y.isFinite }
        guard finite else { throw RoomNeutralMeshError.nonFiniteValue(name: name) }
        guard indices.allSatisfy({ Int($0) < vertexCount }) else {
            throw RoomNeutralMeshError.invalidMesh(name: name, reason: "index out of range")
        }
        if let reason = RoomNeutralSubmeshPartition.failure(submeshes, indexCount: indices.count) {
            throw RoomNeutralMeshError.invalidMesh(name: name, reason: reason)
        }
        self.name = name
        self.positions = positions
        self.normals = normals
        self.tangents = tangents
        self.uv0 = uv0
        self.indices = indices
        self.submeshes = submeshes
    }

    public var triangleCount: Int { indices.count / 3 }

    /// SHA-256 over the canonical little-endian bit patterns of every attribute, index, and submesh.
    public var digest: String {
        var bytes = Data()
        func append(_ value: UInt64) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { bytes.append(contentsOf: $0) }
        }
        func append(_ value: Double) { append(value.bitPattern) }
        append(UInt64(name.utf8.count))
        bytes.append(contentsOf: Array(name.utf8))
        for p in positions { append(p.x); append(p.y); append(p.z) }
        for n in normals { append(n.x); append(n.y); append(n.z) }
        for t in tangents { append(t.x); append(t.y); append(t.z); append(t.w) }
        for uv in uv0 { append(uv.x); append(uv.y) }
        for index in indices { append(UInt64(index)) }
        for submesh in submeshes {
            append(UInt64(bitPattern: Int64(submesh.materialSlot)))
            append(UInt64(submesh.indexStart))
            append(UInt64(submesh.indexCount))
        }
        return RoomSHA256.hexDigest(of: bytes)
    }
}

/// Result of positional-weld closed-solid inspection.
public struct RoomNeutralClosedSolidReport: Equatable, Sendable {
    public let boundaryEdgeCount: Int
    public let nonManifoldEdgeCount: Int
    public let degenerateTriangleCount: Int
    /// True only when the welds are consistently wound and every edge-connected island encloses positive volume.
    public let isOutwardOriented: Bool
    /// The sum of `islandVolumes`. A positive total alone does not certify orientation.
    public let signedVolume: Double
    /// The signed volume of each edge-connected island, in order of first appearance in the index buffer.
    public let islandVolumes: [Double]

    public var isClosedManifold: Bool {
        boundaryEdgeCount == 0 && nonManifoldEdgeCount == 0 && degenerateTriangleCount == 0
    }
}

public enum RoomNeutralMeshValidator {
    /// The exact identity of a position: the bit patterns of its coordinates, with negative zero folded into zero. Two
    /// positions weld only when every coordinate is the same double.
    private struct WeldKey: Hashable {
        let x: UInt64
        let y: UInt64
        let z: UInt64

        init(_ p: SIMD3<Double>) {
            x = RoomNeutralMeshValidator.canonicalBits(p.x)
            y = RoomNeutralMeshValidator.canonicalBits(p.y)
            z = RoomNeutralMeshValidator.canonicalBits(p.z)
        }
    }

    /// The bit pattern of a coordinate, with negative zero stored as positive zero.
    private static func canonicalBits(_ value: Double) -> UInt64 {
        (value == 0 ? 0 : value).bitPattern
    }

    private struct Edge: Hashable {
        let low: Int
        let high: Int
    }

    /// A non-degenerate triangle: the positions of its three corners.
    private struct Face {
        let p0: SIMD3<Double>
        let p1: SIMD3<Double>
        let p2: SIMD3<Double>
    }

    /// Welds vertices by exact position, then checks each undirected edge for two opposite-direction incidences.
    /// Triangles that share a welded edge form one island, and each island's signed volume is certified separately.
    /// Shells that meet only at a welded vertex stay separate islands, so one cannot offset another's inverted volume.
    public static func closedSolidReport(_ mesh: RoomNeutralMesh) -> RoomNeutralClosedSolidReport {
        var weldIDs: [WeldKey: Int] = [:]
        var welded: [Int] = []
        welded.reserveCapacity(mesh.positions.count)
        for p in mesh.positions {
            let key = WeldKey(p)
            if let id = weldIDs[key] {
                welded.append(id)
            } else {
                let id = weldIDs.count
                weldIDs[key] = id
                welded.append(id)
            }
        }

        var incidences: [Edge: [(from: Int, to: Int)]] = [:]
        var edgeFaces: [Edge: Int] = [:]
        var islands = WeldedIslands(elementCount: mesh.indices.count / 3)
        var faces: [Face] = []
        var degenerate = 0
        var triangle = 0
        while triangle + 2 < mesh.indices.count {
            let a = welded[Int(mesh.indices[triangle])]
            let b = welded[Int(mesh.indices[triangle + 1])]
            let c = welded[Int(mesh.indices[triangle + 2])]
            triangle += 3
            let p0 = mesh.positions[Int(mesh.indices[triangle - 3])]
            let p1 = mesh.positions[Int(mesh.indices[triangle - 2])]
            let p2 = mesh.positions[Int(mesh.indices[triangle - 1])]
            // Degenerate means welding repeats an index, or the triangle has exactly zero area. The double cross
            // product is trusted only when its sine is clearly nonzero (above 1e-12, far beyond rounding). Anything
            // flatter is decided in exact arithmetic, so a shallow nonzero face is never called degenerate.
            let edgeA = p1 - p0
            let edgeB = p2 - p0
            let doubledArea = cross3(edgeA, edgeB)
            let nearlyFlat = dot3(doubledArea, doubledArea) <= 1e-24 * dot3(edgeA, edgeA) * dot3(edgeB, edgeB)
            let degenerateFace = nearlyFlat && isExactlyFlat(p0, p1, p2)
            if a == b || b == c || c == a || degenerateFace {
                degenerate += 1
                continue
            }
            let face = faces.count
            faces.append(Face(p0: p0, p1: p1, p2: p2))
            for (from, to) in [(a, b), (b, c), (c, a)] {
                let edge = Edge(low: min(from, to), high: max(from, to))
                // Faces join an island only through a shared welded edge, never through a shared vertex alone.
                if let other = edgeFaces[edge] {
                    islands.join(other, face)
                } else {
                    edgeFaces[edge] = face
                }
                incidences[edge, default: []].append((from, to))
            }
        }

        // Each island's volume is summed exactly, six times over, so its sign and magnitude hold however far the island
        // sits from the world origin. Each island is rounded once, after its exact sum.
        var islandIndex: [Int: Int] = [:]
        var islandSixfold: [RoomClearanceExactArithmetic.Expansion] = []
        for (faceIndex, face) in faces.enumerated() {
            let root = islands.root(of: faceIndex)
            let index: Int
            if let known = islandIndex[root] {
                index = known
            } else {
                index = islandSixfold.count
                islandIndex[root] = index
                islandSixfold.append([])
            }
            islandSixfold[index] = RoomClearanceExactArithmetic.sum(
                islandSixfold[index],
                exactSixfoldVolume(face.p0, face.p1, face.p2)
            )
        }
        let islandVolumes = islandSixfold.map { RoomClearanceExactArithmetic.rounded($0) / 6.0 }
        let totalSixfold = islandSixfold.reduce([]) { RoomClearanceExactArithmetic.sum($0, $1) }

        var boundary = 0
        var nonManifold = 0
        var consistent = true
        for (_, uses) in incidences {
            switch uses.count {
            case 1:
                boundary += 1
            case 2:
                if !(uses[0].from == uses[1].to && uses[0].to == uses[1].from) {
                    consistent = false
                }
            default:
                nonManifold += 1
                consistent = false
            }
        }

        // Orientation is certified island by island, so a large outward island cannot hide an inverted one.
        let outward = consistent && !islandSixfold.isEmpty
            && islandSixfold.allSatisfy { RoomClearanceExactArithmetic.sign($0) > 0 }
        return RoomNeutralClosedSolidReport(
            boundaryEdgeCount: boundary,
            nonManifoldEdgeCount: nonManifold,
            degenerateTriangleCount: degenerate,
            isOutwardOriented: outward,
            signedVolume: RoomClearanceExactArithmetic.rounded(totalSixfold) / 6.0,
            islandVolumes: islandVolumes
        )
    }

    /// Six times the signed volume of the tetrahedron from the origin through three stored positions, p0 · (p1 x p2),
    /// as an exact expansion. Stored coordinates are exact doubles, so no translation is needed.
    private static func exactSixfoldVolume(
        _ p0: SIMD3<Double>,
        _ p1: SIMD3<Double>,
        _ p2: SIMD3<Double>
    ) -> RoomClearanceExactArithmetic.Expansion {
        typealias Exact = RoomClearanceExactArithmetic
        func exact(_ value: Double) -> Exact.Expansion {
            Exact.expansion(value)
        }
        let crossX = Exact.difference(Exact.product(exact(p1.y), exact(p2.z)), Exact.product(exact(p1.z), exact(p2.y)))
        let crossY = Exact.difference(Exact.product(exact(p1.z), exact(p2.x)), Exact.product(exact(p1.x), exact(p2.z)))
        let crossZ = Exact.difference(Exact.product(exact(p1.x), exact(p2.y)), Exact.product(exact(p1.y), exact(p2.x)))
        return Exact.sum(
            Exact.sum(Exact.product(exact(p0.x), crossX), Exact.product(exact(p0.y), crossY)),
            Exact.product(exact(p0.z), crossZ)
        )
    }

    /// True when the three positions are collinear in exact arithmetic. Each coordinate difference, and each
    /// product of differences, is an exact expansion, so the sign of every cross component is certified.
    private static func isExactlyFlat(_ p0: SIMD3<Double>, _ p1: SIMD3<Double>, _ p2: SIMD3<Double>) -> Bool {
        typealias Exact = RoomClearanceExactArithmetic
        func exactDifference(_ a: Double, _ b: Double) -> Exact.Expansion {
            Exact.difference(Exact.expansion(a), Exact.expansion(b))
        }
        let ax = exactDifference(p1.x, p0.x)
        let ay = exactDifference(p1.y, p0.y)
        let az = exactDifference(p1.z, p0.z)
        let bx = exactDifference(p2.x, p0.x)
        let by = exactDifference(p2.y, p0.y)
        let bz = exactDifference(p2.z, p0.z)
        let components = [
            Exact.difference(Exact.product(ay, bz), Exact.product(az, by)),
            Exact.difference(Exact.product(az, bx), Exact.product(ax, bz)),
            Exact.difference(Exact.product(ax, by), Exact.product(ay, bx))
        ]
        return components.allSatisfy { Exact.sign($0) == 0 }
    }
}

/// The partition rule for submesh ranges: they tile the index buffer exactly, each on triangle boundaries.
enum RoomNeutralSubmeshPartition {
    /// The first rule the ranges break, or nil when they partition `indexCount` indices exactly. Each range is
    /// bounds-checked before any sum, so no input overflows. A zero-count range covers no index, so it stays legal.
    static func failure(_ submeshes: [RoomNeutralSubmesh], indexCount: Int) -> String? {
        for submesh in submeshes {
            guard submesh.indexStart >= 0, submesh.indexCount >= 0,
                  submesh.indexCount <= indexCount, submesh.indexStart <= indexCount - submesh.indexCount
            else {
                return "submesh range out of bounds"
            }
            guard submesh.indexStart % 3 == 0, submesh.indexCount % 3 == 0 else {
                return "submesh range is not triangle aligned"
            }
        }
        var cursor = 0
        for submesh in submeshes.filter({ $0.indexCount > 0 }).sorted(by: { $0.indexStart < $1.indexStart }) {
            if submesh.indexStart < cursor { return "submeshes overlap" }
            if submesh.indexStart > cursor { return "submeshes leave a gap" }
            cursor += submesh.indexCount
        }
        return cursor == indexCount ? nil : "submeshes do not cover all indices"
    }
}

/// Deterministic builders for neutral geometry. Each face is emitted with its own four vertices,
/// so normals stay sharp at box edges.
public enum RoomNeutralMeshBuilder {
    public static func box(
        name: String,
        materialSlot: Int,
        min lo: SIMD3<Double>,
        max hi: SIMD3<Double>
    ) throws -> RoomNeutralMesh {
        let bounds = [lo.x, lo.y, lo.z, hi.x, hi.y, hi.z]
        guard bounds.allSatisfy({ $0.isFinite }) else {
            throw RoomNeutralMeshError.nonFiniteValue(name: name)
        }
        let size = hi - lo
        guard size.x > 0, size.y > 0, size.z > 0 else {
            throw RoomNeutralMeshError.degenerateGeometry(name: name)
        }
        let corners: [SIMD3<Double>] = [
            SIMD3(lo.x, lo.y, lo.z), SIMD3(hi.x, lo.y, lo.z), SIMD3(hi.x, hi.y, lo.z), SIMD3(lo.x, hi.y, lo.z),
            SIMD3(lo.x, lo.y, hi.z), SIMD3(hi.x, lo.y, hi.z), SIMD3(hi.x, hi.y, hi.z), SIMD3(lo.x, hi.y, hi.z)
        ]
        // Each quad is counter-clockwise when seen from outside, so the triangles wind outward.
        let faces: [(quad: [Int], normal: SIMD3<Double>, tangent: SIMD3<Double>)] = [
            ([0, 3, 2, 1], SIMD3(0, 0, -1), SIMD3(1, 0, 0)),
            ([4, 5, 6, 7], SIMD3(0, 0, 1), SIMD3(1, 0, 0)),
            ([0, 4, 7, 3], SIMD3(-1, 0, 0), SIMD3(0, 0, 1)),
            ([1, 2, 6, 5], SIMD3(1, 0, 0), SIMD3(0, 0, 1)),
            ([0, 1, 5, 4], SIMD3(0, -1, 0), SIMD3(1, 0, 0)),
            ([3, 7, 6, 2], SIMD3(0, 1, 0), SIMD3(1, 0, 0))
        ]
        var positions: [SIMD3<Double>] = []
        var normals: [SIMD3<Double>] = []
        var tangents: [SIMD4<Double>] = []
        var uvs: [SIMD2<Double>] = []
        var indices: [UInt32] = []
        for face in faces {
            let base = UInt32(positions.count)
            // Bitangent follows the glTF convention cross(normal, tangent) * w, so w is +1 here.
            let bitangent = cross3(face.normal, face.tangent)
            for corner in face.quad {
                let p = corners[corner]
                positions.append(p)
                normals.append(face.normal)
                tangents.append(SIMD4(face.tangent.x, face.tangent.y, face.tangent.z, 1))
                // Physical UV0: coordinates in meters along the face tangent frame.
                uvs.append(SIMD2(dot3(p, face.tangent), dot3(p, bitangent)))
            }
            indices.append(contentsOf: [base, base + 1, base + 2, base, base + 2, base + 3])
        }
        return try RoomNeutralMesh(
            name: name,
            positions: positions,
            normals: normals,
            tangents: tangents,
            uv0: uvs,
            indices: indices,
            submeshes: [RoomNeutralSubmesh(materialSlot: materialSlot, indexStart: 0, indexCount: indices.count)]
        )
    }
}

private func isFinite3(_ v: SIMD3<Double>) -> Bool {
    v.x.isFinite && v.y.isFinite && v.z.isFinite
}

private func dot3(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double {
    (a * b).sum()
}

private func cross3(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
    SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}

/// Union-find over face indices, so faces that share a welded edge land in one island.
private struct WeldedIslands {
    private var parent: [Int]

    init(elementCount: Int) {
        parent = Array(0..<elementCount)
    }

    mutating func join(_ a: Int, _ b: Int) {
        let rootA = root(of: a)
        let rootB = root(of: b)
        if rootA != rootB {
            parent[max(rootA, rootB)] = min(rootA, rootB)
        }
    }

    mutating func root(of vertex: Int) -> Int {
        var current = vertex
        while parent[current] != current {
            parent[current] = parent[parent[current]]
            current = parent[current]
        }
        return current
    }
}
