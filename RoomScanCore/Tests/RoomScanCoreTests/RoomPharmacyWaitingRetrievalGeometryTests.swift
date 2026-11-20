import Foundation
import XCTest
@testable import RoomScanCore

/// Consultation entrances and open Will-Call bays (VAL-MESH-010). Every oracle reads generated triangles or
/// point containment in generated closed solids: a 36-inch entrance with nothing in its throat, a full-height
/// 36-by-80-inch door aperture holding one separate leaf with privacy glazing above it, Will-Call bay centers that
/// stay empty while floors, dividers, and backs remain, numerals that read in row and column order and stand on
/// their bay floor, and rails that are carried by the carcass.
final class RoomPharmacyWaitingRetrievalGeometryTests: XCTestCase {
    private typealias O = RoomPharmacyRetrievalOracle
    private typealias Support = RoomPharmacyAssemblyTestSupport
    private typealias Part = RoomPharmacyAssemblyPart
    private typealias Vector = SIMD3<Double>
    private typealias Box = (lo: Vector, hi: Vector)

    /// Required clear entrance width, door height, and throat depth, in inches. Nothing may stand in the throat.
    private let entranceInches = 36.0
    private let doorInches = 80.0
    private let throatInches = 12.0
    private let partitionInches = 1.5
    private let thinInches = 0.75
    private let oneInch = 1.0
    /// Will-Call depth is not varied in these tests, so it keeps the catalog default.
    private let willCallDepthInches = 18.0

    private func inch(_ value: Double) throws -> Double {
        try O.inches(value)
    }

    private func consultation(
        width: Double = 96,
        depth: Double = 72,
        height: Double = 72,
        enclosure: String = "half-enclosed",
        seats: Int = 2
    ) throws -> [Part] {
        let variant = try Support.standard(
            .rxConsultation,
            width: width,
            depth: depth,
            height: height,
            options: ["enclosure": .choice(enclosure), "seatCount": .count(seats)]
        )
        return try Support.parts(.rxConsultation, variant: variant)
    }

    private func willCall(width: Double = 96, height: Double = 72, rows: Int = 4) throws -> [Part] {
        let variant = try Support.standard(
            .rxWillCall,
            width: width,
            height: height,
            options: ["cubbyRows": .count(rows), "hangingBagRailCount": .count(2)]
        )
        return try Support.parts(.rxWillCall, variant: variant)
    }

    /// True when the envelope overlaps the box with positive volume.
    private func volumeOverlaps(_ envelope: Support.Envelope, _ box: Box) -> Bool {
        let tol = Support.tolerance
        return envelope.lo.x < box.hi.x - tol && envelope.hi.x > box.lo.x + tol
            && envelope.lo.y < box.hi.y - tol && envelope.hi.y > box.lo.y + tol
            && envelope.lo.z < box.hi.z - tol && envelope.hi.z > box.lo.z + tol
    }

    /// Front-band partitions lie in the front plane and run from the floor. Their envelopes are measured from mesh
    /// positions.
    private func frontBand(_ parts: [Part], halfD: Double, panel: Double) -> [Support.Envelope] {
        parts.compactMap { part -> Support.Envelope? in
            guard part.component == .partitionPanels, let envelope = Support.envelope([part.mesh]) else { return nil }
            let onFront = abs(envelope.lo.z + halfD) < Support.tolerance
                && abs(envelope.hi.z - (-halfD + panel)) < Support.tolerance
            return onFront ? envelope : nil
        }
    }

    // MARK: - Half-enclosed entrance

    /// The half-enclosed front has two jambs that leave one clear 36-inch entrance. No part may stand in the
    /// entrance throat, and the glazing above the jambs must not cross the opening or overlap a wall.
    private func entranceFailures(_ parts: [Part], depth: Double) throws -> [String] {
        let halfD = try inch(depth) / 2
        let half = try inch(entranceInches) / 2
        let door = try inch(doorInches)
        let throatDepth = try inch(throatInches)
        let panel = try inch(partitionInches)
        let tol = Support.tolerance
        var failures: [String] = []

        let throat: Box = (Vector(-half, 0, -halfD), Vector(half, door, -halfD + throatDepth))
        for part in O.occupants(parts, lo: throat.lo, hi: throat.hi) {
            failures.append("\(part.mesh.name) blocks the entrance throat")
        }

        let jambs = frontBand(parts, halfD: halfD, panel: panel)
        let left = jambs.filter { $0.hi.x <= tol }
        let right = jambs.filter { $0.lo.x >= -tol }
        if jambs.count != 2 || left.count != 1 || right.count != 1 {
            failures.append("front band has \(jambs.count) panels, expected two jambs around one entrance")
        } else {
            let opening = right[0].lo.x - left[0].hi.x
            if abs(opening - 2 * half) > tol {
                failures.append("entrance opening is \(opening) meters, expected \(2 * half)")
            }
        }

        let walls = parts.filter { $0.component == .partitionPanels }
        let glass = Support.select(parts, component: .frostedGlassScreen, slot: .glass).compactMap { Support.envelope([$0.mesh]) }
        if glass.isEmpty {
            failures.append("no frosted privacy glazing")
        }
        for pane in glass {
            if !(pane.hi.x <= -half + tol || pane.lo.x >= half - tol) {
                failures.append("privacy glazing crosses the entrance")
            }
            if !O.partsTouchingBox(walls, lo: pane.lo, hi: pane.hi).isEmpty {
                failures.append("privacy glazing overlaps a wall")
            }
        }
        return failures
    }

    func testHalfEnclosedConsultationKeepsAnOpenThirtySixInchEntranceAcrossTheCatalogRange() throws {
        for width in [60.0, 96, 120] {
            for depth in [48.0, 72, 96] {
                for height in [36.0, 72, 96] {
                    for seats in [1, 2] {
                        let label = "width \(width) depth \(depth) height \(height) seats \(seats)"
                        let parts = try consultation(width: width, depth: depth, height: height, seats: seats)
                        XCTAssertEqual(try entranceFailures(parts, depth: depth), [], label)
                    }
                }
            }
        }
    }

    func testSealedHalfEnclosedFrontFailsTheEntranceOracle() throws {
        let width = 96.0, depth = 72.0, height = 72.0
        let parts = try consultation(width: width, depth: depth, height: height)
        XCTAssertEqual(try entranceFailures(parts, depth: depth), [], "control")
        let halfW = try inch(width) / 2
        let halfD = try inch(depth) / 2
        let panel = try inch(partitionInches)
        let sealedFront = try O.box(
            "partitionPanels.panel.sealed",
            lo: Vector(-halfW + panel, 0, -halfD),
            hi: Vector(halfW - panel, try inch(height), -halfD + panel)
        )
        let mutated = parts + [Part(component: .partitionPanels, materialSlot: .panel, mesh: sealedFront)]
        XCTAssertFalse(try entranceFailures(mutated, depth: depth).isEmpty, "sealed front")
    }

    // MARK: - Full-height door

    /// The full-height front has a 36-by-80-inch aperture between two jambs. The aperture holds exactly one solid,
    /// the leaf, which stands clear of the jambs, head, and floor. Privacy glazing fills the front above the door.
    private func doorFailures(_ parts: [Part], width: Double, depth: Double, height: Double) throws -> [String] {
        _ = width
        let halfD = try inch(depth) / 2
        let half = try inch(entranceInches) / 2
        let door = try inch(doorInches)
        let top = try inch(height)
        let panel = try inch(partitionInches)
        let gap = try inch(0.25)
        let tol = Support.tolerance
        var failures: [String] = []

        let aperture: Box = (Vector(-half, 0, -halfD), Vector(half, door, -halfD + panel))
        let occupants = O.occupants(parts, lo: aperture.lo, hi: aperture.hi)
        if occupants.count != 1 {
            failures.append("door aperture holds \(occupants.count) solids, expected one leaf")
        }
        if let leaf = occupants.first, let envelope = Support.envelope([leaf.mesh]) {
            if leaf.component != .partitionPanels || leaf.materialSlot != .panel {
                failures.append("aperture solid \(leaf.mesh.name) is not a partition leaf")
            }
            if envelope.lo.x < -half + gap - tol || envelope.hi.x > half - gap + tol {
                failures.append("door leaf touches a jamb")
            }
            if envelope.hi.y > door - gap + tol {
                failures.append("door leaf touches the head")
            }
            if envelope.lo.y < gap - tol {
                failures.append("door leaf touches the floor")
            }
            if abs(envelope.lo.z + halfD) > tol || abs(envelope.hi.z - (-halfD + panel)) > tol {
                failures.append("door leaf is not in the front plane")
            }
        }

        let front = frontBand(parts, halfD: halfD, panel: panel)
        let jambs = front.filter { $0.hi.x <= -half + tol || $0.lo.x >= half - tol }
        if jambs.count != 2 || jambs.contains(where: { abs($0.hi.y - door) > tol }) {
            failures.append("jambs do not run from the floor to the 80-inch head")
        }

        let glass = Support.select(parts, component: .frostedGlassScreen, slot: .glass).compactMap { Support.envelope([$0.mesh]) }
        let header = glass.filter { abs($0.lo.y - door) < tol && abs($0.hi.y - top) < tol }
        if header.isEmpty {
            failures.append("no privacy glazing above the door")
        }
        for pane in header where !(pane.lo.x <= -half + tol && pane.hi.x >= half - tol) {
            failures.append("privacy glazing does not span the door")
        }
        for pane in glass where volumeOverlaps(pane, aperture) {
            failures.append("glazing fills the door aperture")
        }
        return failures
    }

    func testFullHeightConsultationHasADoorApertureSeparateLeafAndPrivacyGlazing() throws {
        for width in [60.0, 96, 120] {
            for depth in [48.0, 72, 96] {
                for height in [84.0, 96] {
                    for seats in [1, 2] {
                        let label = "width \(width) depth \(depth) height \(height) seats \(seats)"
                        let parts = try consultation(width: width, depth: depth, height: height, enclosure: "full-height", seats: seats)
                        XCTAssertEqual(try doorFailures(parts, width: width, depth: depth, height: height), [], label)
                    }
                }
            }
        }
    }

    func testSealedAndSingleGlassFullHeightFrontsFailTheDoorOracle() throws {
        let width = 96.0, depth = 72.0, height = 84.0
        let parts = try consultation(width: width, depth: depth, height: height, enclosure: "full-height")
        XCTAssertEqual(try doorFailures(parts, width: width, depth: depth, height: height), [], "control")
        let halfW = try inch(width) / 2
        let halfD = try inch(depth) / 2
        let panel = try inch(partitionInches)

        // A sealed front: a solid panel across the whole front behind the door.
        let sealedFront = try O.box(
            "partitionPanels.panel.sealed",
            lo: Vector(-halfW + panel, 0, -halfD),
            hi: Vector(halfW - panel, try inch(height), -halfD + panel)
        )
        let sealed = parts + [Part(component: .partitionPanels, materialSlot: .panel, mesh: sealedFront)]
        XCTAssertFalse(try doorFailures(sealed, width: width, depth: depth, height: height).isEmpty, "sealed front")

        // The old single-glass front: the front band and leaf are replaced by one floor-to-top glass pane.
        let front = frontBand(parts, halfD: halfD, panel: panel)
        let kept = parts.filter { part in
            guard part.component == .partitionPanels, let envelope = Support.envelope([part.mesh]) else { return true }
            return !front.contains(envelope)
        }
        let pane = try O.box(
            "frostedGlassScreen.glass.single",
            lo: Vector(-halfW + panel, 0, -halfD),
            hi: Vector(halfW - panel, try inch(height), -halfD + inch(0.25))
        )
        let singleGlass = kept + [Part(component: .frostedGlassScreen, materialSlot: .glass, mesh: pane)]
        XCTAssertFalse(try doorFailures(singleGlass, width: width, depth: depth, height: height).isEmpty, "single glass front")
    }

    // MARK: - Will-Call bays

    private struct Bay {
        let number: Int
        let x: (Double, Double)
        let y: (Double, Double)
    }

    /// The declared rack grid: one column per 12 inches, a 10-inch base and crown, and bays numbered from the
    /// top-left in reading order.
    private func bays(width: Double, height: Double, rows: Int) throws -> [Bay] {
        let halfW = try inch(width) / 2
        let columns = Int((width / 12).rounded())
        let side = try inch(partitionInches)
        let usable = try inch(width) - 2 * side
        let columnWidth = usable / Double(columns)
        let base = try inch(10)
        let rowHeight = (try inch(height) - 2 * base) / Double(rows)
        var bays: [Bay] = []
        for row in 0..<rows {
            for column in 0..<columns {
                let left = -halfW + side + Double(column) * columnWidth
                bays.append(Bay(
                    number: (rows - 1 - row) * columns + column + 1,
                    x: (left, left + columnWidth),
                    y: (base + Double(row) * rowHeight, base + Double(row + 1) * rowHeight)
                ))
            }
        }
        return bays
    }

    /// Each bay center stays empty in its middle third, while the floor under it, the crown over it, the back
    /// behind it, and the divider on its left remain as solids.
    private func cubbyFailures(_ parts: [Part], width: Double, height: Double, rows: Int) throws -> [String] {
        let halfW = try inch(width) / 2
        let halfD = try inch(willCallDepthInches) / 2
        let thin = try inch(thinInches)
        let side = try inch(partitionInches)
        let one = try inch(oneInch)
        var failures: [String] = []
        for bay in try bays(width: width, height: height, rows: rows) {
            let cx = (bay.x.0 + bay.x.1) / 2
            let cy = (bay.y.0 + bay.y.1) / 2
            let cellWidth = bay.x.1 - bay.x.0
            let cellHeight = bay.y.1 - bay.y.0
            let centerLo = Vector(cx - cellWidth / 6, cy - cellHeight / 6, -halfD)
            let centerHi = Vector(cx + cellWidth / 6, cy + cellHeight / 6, halfD - thin)
            for part in O.occupants(parts, lo: centerLo, hi: centerHi) {
                failures.append("bay \(bay.number) center holds \(part.mesh.name)")
            }
            for fx in [0.3, 0.5, 0.7] {
                for fy in [0.3, 0.5, 0.7] {
                    let point = Vector(
                        centerLo.x + fx * (centerHi.x - centerLo.x),
                        centerLo.y + fy * (centerHi.y - centerLo.y),
                        centerLo.z + 0.5 * (centerHi.z - centerLo.z)
                    )
                    if parts.contains(where: { O.contains($0.mesh, point) }) {
                        failures.append("bay \(bay.number) center encloses a solid")
                    }
                }
            }
            if !parts.contains(where: { O.contains($0.mesh, Vector(cx, bay.y.0, -halfD + one)) }) {
                failures.append("bay \(bay.number) has no floor")
            }
            if !parts.contains(where: { O.contains($0.mesh, Vector(cx, bay.y.1, -halfD + one)) }) {
                failures.append("bay \(bay.number) has no crown")
            }
            if !parts.contains(where: { O.contains($0.mesh, Vector(cx, cy, halfD - thin / 2)) }) {
                failures.append("bay \(bay.number) has no back")
            }
            if bay.x.0 > -halfW + side + Support.tolerance,
               !parts.contains(where: { O.contains($0.mesh, Vector(bay.x.0, cy, 0)) }) {
                failures.append("bay \(bay.number) has no divider on its left")
            }
        }
        return failures
    }

    func testWillCallBayCentersAreEmptyWhileFloorsDividersAndBacksRemain() throws {
        for width in [48.0, 96, 144] {
            for height in [60.0, 84] {
                for rows in [2, 6] {
                    let label = "width \(width) height \(height) rows \(rows)"
                    let parts = try willCall(width: width, height: height, rows: rows)
                    XCTAssertEqual(try cubbyFailures(parts, width: width, height: height, rows: rows), [], label)
                }
            }
        }
    }

    func testFilledBayFailsTheCubbyOracle() throws {
        let width = 96.0, height = 72.0, rows = 4
        let parts = try willCall(width: width, height: height, rows: rows)
        XCTAssertEqual(try cubbyFailures(parts, width: width, height: height, rows: rows), [], "control")
        let first = try XCTUnwrap(bays(width: width, height: height, rows: rows).first)
        let halfD = try inch(willCallDepthInches) / 2
        let filled = try O.box(
            "numberedCubbies.interior.filled",
            lo: Vector(first.x.0 + inch(1), first.y.0 + inch(1.5), -halfD + inch(1.5)),
            hi: Vector(first.x.1 - inch(1), first.y.1 - inch(1.5), halfD - inch(1.5))
        )
        let mutated = parts + [Part(component: .numberedCubbies, materialSlot: .interior, mesh: filled)]
        XCTAssertFalse(try cubbyFailures(mutated, width: width, height: height, rows: rows).isEmpty, "filled bay")
    }

    // MARK: - Numerals

    private static let glyphs: [String: Int] = [
        "###/#.#/#.#/#.#/###": 0,
        ".#./##./.#./.#./###": 1,
        "###/..#/###/#../###": 2,
        "###/..#/###/..#/###": 3,
        "#.#/#.#/###/..#/..#": 4,
        "###/#../###/..#/###": 5,
        "###/#../###/#.#/###": 6,
        "###/..#/..#/..#/..#": 7,
        "###/#.#/###/#.#/###": 8,
        "###/#.#/###/..#/###": 9,
    ]

    private func inTriangle(_ point: (Double, Double), _ a: Vector, _ b: Vector, _ c: Vector) -> Bool {
        func side(_ p1: (Double, Double), _ p2: (Double, Double), _ p3: (Double, Double)) -> Double {
            (p1.0 - p3.0) * (p2.1 - p3.1) - (p2.0 - p3.0) * (p1.1 - p3.1)
        }
        let d1 = side(point, (a.x, a.y), (b.x, b.y))
        let d2 = side(point, (b.x, b.y), (c.x, c.y))
        let d3 = side(point, (c.x, c.y), (a.x, a.y))
        let hasNegative = d1 < 0 || d2 < 0 || d3 < 0
        let hasPositive = d1 > 0 || d2 > 0 || d3 > 0
        return !(hasNegative && hasPositive)
    }

    /// True when a plan point lies on a glyph face: a triangle whose normal points along Z covers the point.
    private func onGlyph(_ mesh: RoomNeutralMesh, _ x: Double, _ y: Double) -> Bool {
        O.triangles(mesh).contains { triangle in
            let (a, b, c) = triangle
            let normal = O.cross(b - a, c - a)
            let length = O.dot(normal, normal).squareRoot()
            guard length > 1e-15, abs(normal.z) / length > 0.5 else { return false }
            return inTriangle((x, y), a, b, c)
        }
    }

    /// Reads a numeral built from 3-by-5 pixels: 0.35-inch pixels, 0.15-inch gaps, and 0.3-inch between digits.
    private func decodeNumeral(_ mesh: RoomNeutralMesh) throws -> Int? {
        let pixel = try inch(0.35)
        let gap = try inch(0.15)
        let advance = try inch(1.65)
        guard let box = Support.envelope([mesh]) else { return nil }
        let digits = Int(((box.size.x - (3 * pixel + 2 * gap)) / advance).rounded()) + 1
        var value = 0
        for digit in 0..<digits {
            var rows: [String] = []
            for row in 0..<5 {
                let y = box.lo.y + Double(4 - row) * (pixel + gap) + pixel / 2
                var line = ""
                for column in 0..<3 {
                    let x = box.lo.x + Double(digit) * advance + Double(column) * (pixel + gap) + pixel / 2
                    line += onGlyph(mesh, x, y) ? "#" : "."
                }
                rows.append(line)
            }
            guard let glyph = Self.glyphs[rows.joined(separator: "/")] else { return nil }
            value = value * 10 + glyph
        }
        return value
    }

    func testWillCallNumeralsReadInRowAndColumnOrderAndStandOnTheirBayFloors() throws {
        let cases: [(width: Double, height: Double, rows: Int)] = [(48, 72, 2), (96, 72, 4), (144, 60, 6)]
        for testCase in cases {
            let label = "width \(testCase.width) height \(testCase.height) rows \(testCase.rows)"
            let parts = try willCall(width: testCase.width, height: testCase.height, rows: testCase.rows)
            let grid = try bays(width: testCase.width, height: testCase.height, rows: testCase.rows)
            let numerals = Support.select(parts, component: .numberedCubbies, slot: .trim)
            XCTAssertEqual(numerals.count, grid.count, "\(label) one numeral per bay")
            let thin = try inch(thinInches)
            let inset = try inch(0.5)
            let pixel = try inch(0.35)
            var built: [Int] = []
            for numeral in numerals {
                let value = try decodeNumeral(numeral.mesh)
                built.append(value ?? -1)
                guard let envelope = Support.envelope([numeral.mesh]) else {
                    XCTFail("\(label) numeral has no triangles")
                    continue
                }
                // The numeral stands on the top face of its bay floor, half a shelf thickness above the row line.
                let bay = grid.first { abs($0.x.0 + inset - envelope.lo.x) < Support.tolerance && abs($0.y.0 + thin / 2 - envelope.lo.y) < Support.tolerance }
                XCTAssertEqual(value, bay?.number, "\(label) numeral at \(envelope.lo) reads its bay number")
                // A probe across the numeral's bottom face, inside its footprint, meets the floor shelf beneath it.
                let contact = O.partsTouchingBox(
                    parts,
                    lo: Vector(envelope.lo.x + pixel / 4, envelope.lo.y - pixel / 4, envelope.lo.z + pixel / 4),
                    hi: Vector(envelope.hi.x - pixel / 4, envelope.lo.y + pixel / 4, envelope.hi.z - pixel / 4)
                )
                XCTAssertTrue(
                    contact.contains { $0.component == .numberedCubbies && $0.materialSlot == .interior },
                    "\(label) numeral stands on the bay floor"
                )
            }
            XCTAssertEqual(built, Array(1...grid.count), "\(label) numerals read 1 through \(grid.count) in build order")
        }
    }

    // MARK: - Rails and ledge

    /// Rails and the pickup ledge stand flush with the carcass front and are carried by both side frames.
    private func supportFailures(_ parts: [Part], width: Double, depth: Double) throws -> [String] {
        let halfW = try inch(width) / 2
        let halfD = try inch(depth) / 2
        let side = try inch(partitionInches)
        let minimumContact = try inch(0.5)
        var failures: [String] = []
        for part in parts where part.component == .hangingBagRails || part.component == .pickupLedge {
            guard let envelope = Support.envelope([part.mesh]) else {
                failures.append("\(part.mesh.name) has no triangles")
                continue
            }
            if abs(envelope.hi.z + halfD) > Support.tolerance {
                failures.append("\(part.mesh.name) is not flush with the carcass front")
            }
            let left = min(envelope.hi.x, -halfW + side) - max(envelope.lo.x, -halfW)
            let right = min(envelope.hi.x, halfW) - max(envelope.lo.x, halfW - side)
            if min(left, right) < minimumContact {
                failures.append("\(part.mesh.name) is not carried by both side frames")
            }
        }
        return failures
    }

    func testHangingRailsAndPickupLedgeAreCarriedByTheCarcass() throws {
        for width in [48.0, 96, 144] {
            let parts = try willCall(width: width, height: 72, rows: 4)
            XCTAssertEqual(Support.meshes(parts, .hangingBagRails).count, 2)
            XCTAssertFalse(Support.meshes(parts, .pickupLedge).isEmpty)
            XCTAssertEqual(try supportFailures(parts, width: width, depth: willCallDepthInches), [], "width \(width)")
        }
    }

    func testDetachedRailsAndUnsupportedLedgeFailTheSupportOracle() throws {
        let width = 96.0
        let parts = try willCall(width: width, height: 72, rows: 4)
        XCTAssertEqual(try supportFailures(parts, width: width, depth: willCallDepthInches), [], "control")
        let standoff = try inch(2.25)
        let detached = try parts.map { part -> Part in
            guard part.component == .hangingBagRails else { return part }
            let mesh = try O.mapped(part.mesh) { Vector($0.x, $0.y, $0.z - standoff) }
            return Part(component: part.component, materialSlot: part.materialSlot, mesh: mesh)
        }
        XCTAssertFalse(try supportFailures(detached, width: width, depth: willCallDepthInches).isEmpty, "detached rails")

        // A ledge that spans only the interior width touches neither side frame.
        let halfW = try inch(width) / 2
        let halfD = try inch(willCallDepthInches) / 2
        let side = try inch(partitionInches)
        let floating = try parts.map { part -> Part in
            guard part.component == .pickupLedge else { return part }
            let mesh = try O.box(
                part.mesh.name,
                lo: Vector(-halfW + side, try inch(30), -halfD - inch(3)),
                hi: Vector(halfW - side, try inch(31.5), -halfD)
            )
            return Part(component: part.component, materialSlot: part.materialSlot, mesh: mesh)
        }
        XCTAssertFalse(try supportFailures(floating, width: width, depth: willCallDepthInches).isEmpty, "unsupported ledge")
    }
}
