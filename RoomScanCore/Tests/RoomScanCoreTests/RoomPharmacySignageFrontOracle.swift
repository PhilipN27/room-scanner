import Foundation
@testable import RoomScanCore

/// A test-owned front-view probe for the bulkhead sign labels (VAL-MESH-014, M2-B15).
///
/// The 5-by-7 glyph table is a hand-copied oracle, not an import from production, so an edit to the
/// production face cannot move the expected raster. Each cell is tested with a ray along the viewing
/// direction against the letter triangles, so occupancy comes from the generated mesh itself.
///
/// The exposed face is local -Z. A viewer on that side looks along +Z with up +Y, so screen-right is
/// forward x up, which is -X. Text reads from screen-left to screen-right.
enum RoomPharmacySignageFrontOracle {
    typealias Vector = SIMD3<Double>
    typealias Triangle = (Vector, Vector, Vector)

    static let rowCount = 7
    /// Blank columns between neighboring glyphs in a label.
    static let glyphGap = 1
    static let tolerance = 1e-9

    /// A screen frame. Screen point (u, v) sits at `origin + u * right + v * up`. Rays travel along `forward`.
    struct View {
        let origin: Vector
        let right: Vector
        let up: Vector
        let forward: Vector
    }

    /// The label lattice in screen units. Column k spans u in [left + k * unit, left + (k + 1) * unit].
    /// Row r spans v in [top - (r + 1) * unit, top - r * unit].
    struct Lattice {
        let left: Double
        let top: Double
        let unit: Double
    }

    struct ScreenPoint {
        let u: Double
        let v: Double
    }

    struct Report {
        var mismatches: [String] = []
        var depthFailures: [String] = []
        var frameFailures: [String] = []

        var isClean: Bool { mismatches.isEmpty && depthFailures.isEmpty && frameFailures.isEmpty }
    }

    /// The local frame, seen from the exposed -Z face.
    static let localView = View(
        origin: .zero,
        right: Vector(-1, 0, 0),
        up: Vector(0, 1, 0),
        forward: Vector(0, 0, 1)
    )

    /// The frame of a sign placed at `origin` and turned by `rotation` about Y. The placement turns the exposed
    /// local -Z face to (-sin, 0, -cos), so the viewer stands there and looks along (sin, 0, cos). Screen-right
    /// comes from the cross product, not from the placement formula.
    static func placedView(rotation: Double, origin: Vector) -> View {
        let forward = Vector(sin(rotation), 0, cos(rotation))
        let up = Vector(0, 1, 0)
        return View(origin: origin, right: crossProduct(forward, up), up: up, forward: forward)
    }

    /// The local point under a placed world point: the inverse of the placement turn about Y.
    static func localPoint(ofWorld point: Vector, rotation: Double, origin: Vector) -> Vector {
        let offset = point - origin
        let cosine = cos(rotation)
        let sine = sin(rotation)
        return Vector(offset.x * cosine - offset.z * sine, offset.y, offset.x * sine + offset.z * cosine)
    }

    /// Filled cells of `label`, indexed [row][column]. Row 0 is the top row and column 0 is where reading starts.
    static func raster(for label: String) -> [[Bool]] {
        var rows = Array(repeating: [Bool](), count: rowCount)
        for (index, character) in label.enumerated() {
            guard let glyph = glyphs[character] else {
                preconditionFailure("the test glyph table has no entry for \(character)")
            }
            if index > 0 {
                for row in 0..<rowCount {
                    rows[row] += Array(repeating: false, count: glyphGap)
                }
            }
            for row in 0..<rowCount {
                rows[row] += glyph[row].map { $0 == "#" }
            }
        }
        return rows
    }

    /// A reference sign built from an expected raster, one closed box per horizontal run of filled cells, in
    /// the local frame with its lattice known exactly. Probe self-checks and controls come from this geometry,
    /// never from production output.
    static func referenceSign(
        for expected: [[Bool]],
        cellSize: Double,
        depth: Double
    ) throws -> (letters: [Triangle], lattice: Lattice) {
        var meshes: [RoomNeutralMesh] = []
        for (row, cells) in expected.enumerated() {
            var column = 0
            while column < cells.count {
                guard cells[column] else {
                    column += 1
                    continue
                }
                let start = column
                while column < cells.count, cells[column] {
                    column += 1
                }
                let left = Double(start) * cellSize
                let right = Double(column) * cellSize
                let bottom = Double(rowCount - row - 1) * cellSize
                meshes.append(try RoomNeutralMeshBuilder.box(
                    name: "reference.\(row).\(start)",
                    materialSlot: 0,
                    min: Vector(-right, bottom, 0),
                    max: Vector(-left, bottom + cellSize, depth)
                ))
            }
        }
        let lattice = Lattice(left: 0, top: Double(rowCount) * cellSize, unit: cellSize)
        return (triangles(meshes), lattice)
    }

    static func triangles(_ meshes: [RoomNeutralMesh]) -> [Triangle] {
        var result: [Triangle] = []
        for mesh in meshes {
            for start in stride(from: 0, to: mesh.indices.count, by: 3) {
                result.append((
                    mesh.positions[Int(mesh.indices[start])],
                    mesh.positions[Int(mesh.indices[start + 1])],
                    mesh.positions[Int(mesh.indices[start + 2])]
                ))
            }
        }
        return result
    }

    static func depthRange(of letters: [Triangle]) -> ClosedRange<Double> {
        let zs = points(letters).map(\.z)
        return (zs.min() ?? 0)...(zs.max() ?? 0)
    }

    /// The lattice that the letters' screen extent defines: the left edge of the reading column,
    /// the top of the top row, and one row height of 1/7 of the screen extent.
    static func lattice(of letters: [Triangle], in view: View) -> Lattice {
        let screen = points(letters).map { screenPoint($0, in: view) }
        let top = screen.map(\.v).max() ?? 0
        let bottom = screen.map(\.v).min() ?? 0
        return Lattice(left: screen.map(\.u).min() ?? 0, top: top, unit: (top - bottom) / Double(rowCount))
    }

    static func screenPoint(_ point: Vector, in view: View) -> ScreenPoint {
        let offset = point - view.origin
        return ScreenPoint(u: dotProduct(offset, view.right), v: dotProduct(offset, view.up))
    }

    /// Probes every cell of the expected raster, plus one empty ring around it, along the view direction.
    /// Each occupied cell must cross exactly two surfaces spanning `letterDepth`, and its front surface must
    /// map back into the local letter band at the same screen coordinates.
    static func check(
        expected: [[Bool]],
        letters: [Triangle],
        view: View,
        lattice: Lattice,
        letterDepth: Double,
        localZRange: ClosedRange<Double>,
        toLocal: (Vector) -> Vector
    ) -> Report {
        var report = Report()
        let columns = expected.first?.count ?? 0
        for column in -1...columns {
            for row in -1...rowCount {
                let inside = (0..<rowCount).contains(row) && (0..<columns).contains(column)
                let wanted = inside && expected[row][column]
                let u = lattice.left + (Double(column) + 0.5) * lattice.unit
                let v = lattice.top - (Double(row) + 0.5) * lattice.unit
                let start = view.origin + view.right * u + view.up * v - view.forward
                let hits = crossings(from: start, along: view.forward, through: letters)
                let occupied = !hits.isEmpty
                let cell = "cell(\(column),\(row))"
                if occupied != wanted {
                    report.mismatches.append("\(cell) expected \(wanted), found \(occupied)")
                }
                guard occupied else { continue }
                let span = hits.count >= 2 ? hits[hits.count - 1] - hits[0] : 0
                guard hits.count == 2, abs(span - letterDepth) <= tolerance else {
                    report.depthFailures.append("\(cell) has \(hits.count) crossings spanning \(span)")
                    continue
                }
                let local = toLocal(start + view.forward * hits[0])
                let zInside = local.z >= localZRange.lowerBound - tolerance
                    && local.z <= localZRange.upperBound + tolerance
                let onCell = abs(local.x + u) <= tolerance && abs(local.y - v) <= tolerance
                if !(zInside && onCell) {
                    report.frameFailures.append("\(cell) maps to local \(local)")
                }
            }
        }
        return report
    }

    /// Mirror image of the letters in X. This is the old +X reading basis seen from the exposed face.
    static func mirrored(_ letters: [Triangle]) -> [Triangle] {
        letters.map { triangle in transformed(triangle) { Vector(-$0.x, $0.y, $0.z) } }
    }

    /// The letters collapsed onto their exposed front plane, so no letter has depth.
    static func flattened(_ letters: [Triangle]) -> [Triangle] {
        let frontZ = depthRange(of: letters).lowerBound
        return letters.map { triangle in transformed(triangle) { Vector($0.x, $0.y, frontZ) } }
    }

    /// One solid box covering the whole letter envelope, the generic-box failure mode.
    static func box(around letters: [Triangle]) throws -> [Triangle] {
        let all = points(letters)
        let lo = Vector(all.map(\.x).min() ?? 0, all.map(\.y).min() ?? 0, all.map(\.z).min() ?? 0)
        let hi = Vector(all.map(\.x).max() ?? 0, all.map(\.y).max() ?? 0, all.map(\.z).max() ?? 0)
        let mesh = try RoomNeutralMeshBuilder.box(name: "control.box", materialSlot: 0, min: lo, max: hi)
        return triangles([mesh])
    }

    /// Distances along a ray at which it crosses the triangles. Crossings through shared diagonals are merged.
    static func crossings(from start: Vector, along direction: Vector, through triangles: [Triangle]) -> [Double] {
        var found: [Double] = []
        for triangle in triangles {
            if let distance = rayDistance(from: start, along: direction, to: triangle) {
                found.append(distance)
            }
        }
        found.sort()
        var merged: [Double] = []
        for distance in found {
            if let last = merged.last, distance - last <= 1e-12 { continue }
            merged.append(distance)
        }
        return merged
    }

    /// Moller-Trumbore ray and triangle intersection, returning the distance in front of the ray origin.
    /// Barycentric coordinates admit a 1e-9 margin, so a ray through a shared diagonal hits one of the two
    /// triangles even when rounding pushes the crossing a hair outside both.
    private static func rayDistance(from origin: Vector, along direction: Vector, to triangle: Triangle) -> Double? {
        let (a, b, c) = triangle
        let edge1 = b - a
        let edge2 = c - a
        let p = crossProduct(direction, edge2)
        let determinant = dotProduct(edge1, p)
        guard abs(determinant) > 1e-18 else { return nil }
        let inverse = 1 / determinant
        let s = origin - a
        let u = dotProduct(s, p) * inverse
        guard u >= -1e-9, u <= 1 + 1e-9 else { return nil }
        let q = crossProduct(s, edge1)
        let v = dotProduct(direction, q) * inverse
        guard v >= -1e-9, u + v <= 1 + 1e-9 else { return nil }
        let distance = dotProduct(edge2, q) * inverse
        return distance > 0 ? distance : nil
    }

    private static func points(_ triangles: [Triangle]) -> [Vector] {
        triangles.flatMap { [$0.0, $0.1, $0.2] }
    }

    private static func transformed(_ triangle: Triangle, _ transform: (Vector) -> Vector) -> Triangle {
        (transform(triangle.0), transform(triangle.1), transform(triangle.2))
    }

    private static func dotProduct(_ a: Vector, _ b: Vector) -> Double {
        a.x * b.x + a.y * b.y + a.z * b.z
    }

    private static func crossProduct(_ a: Vector, _ b: Vector) -> Vector {
        Vector(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
    }

    /// The test-owned 5-by-7 face, copied as written. "#" is a filled cell, and row 0 is the top row.
    static let glyphs: [Character: [String]] = [
        "A": [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
        "C": [".###.", "#...#", "#....", "#....", "#....", "#...#", ".###."],
        "D": ["####.", "#...#", "#...#", "#...#", "#...#", "#...#", "####."],
        "E": ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
        "F": ["#####", "#....", "#....", "####.", "#....", "#....", "#...."],
        "H": ["#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
        "I": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "#####"],
        "K": ["#...#", "#..#.", "#.#..", "##...", "#.#..", "#..#.", "#...#"],
        "L": ["#....", "#....", "#....", "#....", "#....", "#....", "#####"],
        "M": ["#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#"],
        "N": ["#...#", "##..#", "#.#.#", "#..##", "#...#", "#...#", "#...#"],
        "O": [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
        "P": ["####.", "#...#", "#...#", "####.", "#....", "#....", "#...."],
        "R": ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"],
        "S": [".####", "#....", "#....", ".###.", "....#", "....#", "####."],
        "T": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."],
        "U": ["#...#", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
        "X": ["#...#", "#...#", ".#.#.", "..#..", ".#.#.", "#...#", "#...#"],
        "Y": ["#...#", "#...#", ".#.#.", "..#..", "..#..", "..#..", "..#.."],
        "Z": ["#####", "....#", "...#.", "..#..", ".#...", "#....", "#####"],
        "-": [".....", ".....", ".....", "#####", ".....", ".....", "....."],
        " ": ["...", "...", "...", "...", "...", "...", "..."],
    ]
}
