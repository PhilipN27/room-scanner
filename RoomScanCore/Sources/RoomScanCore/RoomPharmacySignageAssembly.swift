import Foundation

/// The backlit bulkhead sign family (VAL-MESH-014).
///
/// A label is set in a 5-by-7 stroke face. Each stroke is a plan rectangle extruded forward from the
/// faceplate, so every letter is a closed solid with real depth. The faceplate, the light source, and
/// the bulkhead cabinet are separate solids, so the plaque and the lit slot have distinct materials.
enum RoomPharmacySignageAssembly {
    private static let faceThickness = pharmacyInches(0.5)
    private static let letterDepth = pharmacyInches(0.75)
    private static let margin = pharmacyInches(3)
    private static let inset = pharmacyInches(1)
    private static let glyphRows = 7
    private static let thin = pharmacyInches(0.75)

    static func add(_ input: RoomPharmacyStandardInput, to builder: inout RoomPharmacyPartBuilder) throws {
        let hw = input.width / 2
        let hd = input.depth / 2
        let height = input.height
        let label = input.choice("signText")
        let halo = input.choice("illumination") == "halo-lit"
        let litBack = -hd + faceThickness
        let litFront = litBack + pharmacyInches(0.5)

        try builder.box(.backlitFaceplate, .faceplate, x: (-hw, hw), y: (0, height), z: (-hd, litBack))
        if halo {
            // A halo ring: four light bars around the perimeter behind the faceplate.
            try builder.box(.backlitFaceplate, .lightPanel, x: (-hw, hw), y: (height - inset, height), z: (litBack, litFront))
            try builder.box(.backlitFaceplate, .lightPanel, x: (-hw, hw), y: (0, inset), z: (litBack, litFront))
            try builder.box(.backlitFaceplate, .lightPanel, x: (-hw, -hw + inset), y: (inset, height - inset), z: (litBack, litFront))
            try builder.box(.backlitFaceplate, .lightPanel, x: (hw - inset, hw), y: (inset, height - inset), z: (litBack, litFront))
        } else {
            try builder.box(.backlitFaceplate, .lightPanel, x: (-hw + inset, hw - inset), y: (inset, height - inset), z: (litBack, litFront))
        }
        try builder.box(.bulkheadBox, .trim, x: (-hw, hw), y: (0, height), z: (litFront, hd))

        if input.choice("mounting") == "wall-plaque" {
            for x in [-hw + inset, hw - inset] {
                for y in [inset, height - inset] {
                    try builder.box(
                        .mountingBracket,
                        .trim,
                        x: (x - inset / 2, x + inset / 2),
                        y: (y - inset / 2, y + inset / 2),
                        z: (hd, hd + thin)
                    )
                }
            }
        } else {
            for x in [-hw + pharmacyInches(3), hw - pharmacyInches(3)] {
                try builder.box(
                    .mountingBracket,
                    .trim,
                    x: (x - thin / 2, x + thin / 2),
                    y: (height * 0.25, height * 0.75),
                    z: (hd, hd + thin)
                )
            }
        }

        let glyphs = try label.map { try glyph(for: $0) }
        let totalColumns = glyphs.reduce(0) { $0 + $1[0].count + 1 } - 1
        let unit = min(
            (input.width - 2 * margin) / Double(totalColumns),
            (height - 2 * margin) / Double(glyphRows)
        )
        // Reading runs toward -X. A viewer on the exposed -Z face sees screen-right as -X, so the first glyph
        // sits at the largest X and the label reads left to right.
        let originX = Double(totalColumns) * unit / 2
        let originY = (height - Double(glyphRows) * unit) / 2
        var column = 0
        for rows in glyphs {
            for stroke in strokes(rows) {
                let x = (
                    originX - Double(column + stroke.columns.upperBound) * unit,
                    originX - Double(column + stroke.columns.lowerBound) * unit
                )
                let y = (
                    originY + Double(glyphRows - stroke.rows.upperBound) * unit,
                    originY + Double(glyphRows - stroke.rows.lowerBound) * unit
                )
                try builder.slab(
                    .channelLetters,
                    .letter,
                    plane: .xy(z: -hd - letterDepth),
                    profile: [SIMD2(x.0, y.0), SIMD2(x.1, y.0), SIMD2(x.1, y.1), SIMD2(x.0, y.1)],
                    depth: letterDepth
                )
            }
            column += rows[0].count + 1
        }
    }

    private struct GlyphStroke {
        let columns: Range<Int>
        let rows: Range<Int>
    }

    private static func glyph(for character: Character) throws -> [String] {
        guard let rows = strokeFont[character] else {
            throw RoomPharmacyAssemblyError.unsupportedVariant(.signageBulkhead)
        }
        return rows
    }

    /// Greedy rectangles that cover each filled cell exactly once. Rows run top to bottom, as written.
    private static func strokes(_ rows: [String]) -> [GlyphStroke] {
        let cells = rows.map { Array($0) }
        var covered = cells.map { $0.map { _ in false } }
        var result: [GlyphStroke] = []
        func filled(_ row: Int, _ column: Int) -> Bool {
            cells[row][column] == "#" && !covered[row][column]
        }
        for row in cells.indices {
            for column in cells[row].indices where filled(row, column) {
                var end = column
                while end < cells[row].count, filled(row, end) {
                    end += 1
                }
                var bottom = row + 1
                while bottom < cells.count, (column..<end).allSatisfy({ filled(bottom, $0) }) {
                    bottom += 1
                }
                for r in row..<bottom {
                    for c in column..<end {
                        covered[r][c] = true
                    }
                }
                result.append(GlyphStroke(columns: column..<end, rows: row..<bottom))
            }
        }
        return result
    }

    /// The label face. Each glyph has seven rows, and "#" marks a filled cell.
    private static let strokeFont: [Character: [String]] = [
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
