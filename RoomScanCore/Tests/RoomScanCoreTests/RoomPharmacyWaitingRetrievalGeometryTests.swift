import Foundation
import XCTest
@testable import RoomScanCore

/// Consultation routes and open Will-Call bays (VAL-MESH-010). Every oracle reads generated triangles or point
/// containment in generated closed solids. The consultation route is a 36-inch box from the entrance opening to the
/// desk face through the full route depth, and no solid may occupy any part of it. Will-Call numerals are rasterized
/// from the exposed -Z face, where screen-right is -X and screen-up is +Y, and must read in row and column order from
/// the top left. Bays stand on their floors, and rails and the pickup ledge are carried by the carcass.
final class RoomPharmacyWaitingRetrievalGeometryTests: XCTestCase {
    private typealias O = RoomPharmacyRetrievalOracle
    private typealias Support = RoomPharmacyAssemblyTestSupport
    private typealias Part = RoomPharmacyAssemblyPart
    private typealias Vector = SIMD3<Double>
    private typealias Box = (lo: Vector, hi: Vector)

    /// Required clear route width and door height, in inches.
    private let entranceInches = 36.0
    private let doorInches = 80.0
    private let partitionInches = 1.5
    private let thinInches = 0.75
    private let oneInch = 1.0
    /// Will-Call depth is not varied in these tests, so it keeps the catalog default.
    private let willCallDepthInches = 18.0

    private func inch(_ value: Double) throws -> Double {
        try O.inches(value)
    }

    /// The least depth that holds `pairs` seating pairs of 24 inches end to end, with 2-inch gaps between pairs, a
    /// 1-inch clearance at each end, and both 1.5-inch partitions. Two pairs need 55 inches.
    private func minimumDepthInches(pairs: Int) -> Double {
        24 * Double(pairs) + 2 * Double(pairs - 1) + 2 * (oneInch + partitionInches)
    }

    private func consultation(
        width: Double = 96,
        depth: Double = 72,
        height: Double = 72,
        enclosure: String = "half-enclosed",
        pairs: Int = 2
    ) throws -> [Part] {
        let variant = try Support.standard(
            .rxConsultation,
            width: width,
            depth: depth,
            height: height,
            options: ["enclosure": .choice(enclosure), "seatCount": .count(pairs)]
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

    // MARK: - Route from the entrance to the desk

    /// The route is the box between the entrance plane and the desk face, as wide as the entrance and as high as the
    /// booth. The entrance is the gap between the outermost front-band panels (the jambs), so the oracle reads the
    /// opening from generated meshes rather than production constants. Any solid that occupies the box fails, and so
    /// does one that encloses it. A full-height booth starts the route behind its front panel, so the door leaf stays
    /// outside the interior route.
    private func routeFailures(_ parts: [Part], depth: Double, height: Double, fullHeight: Bool) throws -> [String] {
        let halfD = try inch(depth) / 2
        let top = try inch(height)
        let panel = try inch(partitionInches)
        let required = try inch(entranceInches)
        let tol = Support.tolerance
        var failures: [String] = []

        let band = frontBand(parts, halfD: halfD, panel: panel).sorted { $0.lo.x < $1.lo.x }
        let expectedPanels = fullHeight ? 3 : 2
        guard band.count == expectedPanels, let jambLeft = band.first, let jambRight = band.last else {
            return ["front band has \(band.count) panels, expected \(expectedPanels)"]
        }
        let opening = jambRight.lo.x - jambLeft.hi.x
        if abs(opening - required) > tol {
            failures.append("entrance opening is \(opening) meters, expected \(required)")
        }
        guard let desk = Support.envelope(Support.select(parts, component: .consultationDesk, slot: .counterTop).map(\.mesh)) else {
            return failures + ["desk counter top is missing"]
        }
        let start = fullHeight ? -halfD + panel : -halfD
        if desk.lo.z <= start + tol {
            failures.append("desk face is not beyond the entrance")
        }
        let route: Box = (Vector(jambLeft.hi.x, 0, start), Vector(jambRight.lo.x, top, desk.lo.z))
        for part in O.occupants(parts, lo: route.lo, hi: route.hi) {
            failures.append("\(part.mesh.name) blocks the 36-inch route to the desk")
        }
        return failures
    }

    func testHalfEnclosedConsultationKeepsA36InchRouteFromEntranceToDeskThroughTheFullDepth() throws {
        for width in [60.0, 96, 120] {
            for depth in [48.0, 55, 72, 96] {
                for height in [36.0, 72, 96] {
                    for pairs in [1, 2] where depth >= minimumDepthInches(pairs: pairs) {
                        let label = "width \(width) depth \(depth) height \(height) pairs \(pairs)"
                        let parts = try consultation(width: width, depth: depth, height: height, pairs: pairs)
                        XCTAssertEqual(try routeFailures(parts, depth: depth, height: height, fullHeight: false), [], label)
                    }
                }
            }
        }
    }

    func testRouteOracleRejectsASealedFrontAndANarrowedStation() throws {
        let width = 60.0, depth = 48.0, height = 72.0
        let parts = try consultation(width: width, depth: depth, height: height, pairs: 1)
        XCTAssertEqual(try routeFailures(parts, depth: depth, height: height, fullHeight: false), [], "control")

        let halfW = try inch(width) / 2
        let halfD = try inch(depth) / 2
        let panel = try inch(partitionInches)
        let sealedFront = try O.box(
            "partitionPanels.panel.sealed",
            lo: Vector(-halfW + panel, 0, -halfD),
            hi: Vector(halfW - panel, try inch(height), -halfD + panel)
        )
        let sealed = parts + [Part(component: .partitionPanels, materialSlot: .panel, mesh: sealedFront)]
        XCTAssertFalse(try routeFailures(sealed, depth: depth, height: height, fullHeight: false).isEmpty, "sealed front")

        // A 0.25-inch panel at an interior station leaves 35.75 inches of clear route beside the right jamb.
        let band = frontBand(parts, halfD: halfD, panel: panel).sorted { $0.lo.x < $1.lo.x }
        let jambEdge = try XCTUnwrap(band.last).lo.x
        let narrowing = try O.box(
            "partitionPanels.panel.narrowing",
            lo: Vector(jambEdge - inch(0.25), 0, -inch(0.5)),
            hi: Vector(jambEdge, try inch(height), inch(0.5))
        )
        let narrowed = parts + [Part(component: .partitionPanels, materialSlot: .panel, mesh: narrowing)]
        XCTAssertFalse(try routeFailures(narrowed, depth: depth, height: height, fullHeight: false).isEmpty, "narrowed station")
    }

    // MARK: - Full-height door

    /// The full-height front has a 36-by-80-inch aperture between two jambs. The aperture holds exactly one solid,
    /// the leaf, which stands clear of the jambs, head, and floor. Privacy glazing fills the front above the door.
    /// The interior route must also stay open behind the leaf.
    private func doorFailures(_ parts: [Part], depth: Double, height: Double) throws -> [String] {
        let halfD = try inch(depth) / 2
        let door = try inch(doorInches)
        let top = try inch(height)
        let panel = try inch(partitionInches)
        let gap = try inch(0.25)
        let required = try inch(entranceInches)
        let tol = Support.tolerance
        var failures: [String] = []

        let band = frontBand(parts, halfD: halfD, panel: panel).sorted { $0.lo.x < $1.lo.x }
        guard band.count == 3, let jambLeft = band.first, let jambRight = band.last else {
            return ["front band has \(band.count) panels, expected two jambs and one leaf"]
        }
        let apertureLo = jambLeft.hi.x
        let apertureHi = jambRight.lo.x
        if abs(apertureHi - apertureLo - required) > tol {
            failures.append("door aperture is \(apertureHi - apertureLo) meters, expected \(required)")
        }
        let aperture: Box = (Vector(apertureLo, 0, -halfD), Vector(apertureHi, door, -halfD + panel))
        let occupants = O.occupants(parts, lo: aperture.lo, hi: aperture.hi)
        if occupants.count != 1 {
            failures.append("door aperture holds \(occupants.count) solids, expected one leaf")
        }
        if let leaf = occupants.first, let envelope = Support.envelope([leaf.mesh]) {
            if leaf.component != .partitionPanels || leaf.materialSlot != .panel {
                failures.append("aperture solid \(leaf.mesh.name) is not a partition leaf")
            }
            if envelope.lo.x < apertureLo + gap - tol || envelope.hi.x > apertureHi - gap + tol {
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
        for jamb in [jambLeft, jambRight] where abs(jamb.hi.y - door) > tol {
            failures.append("jambs do not run from the floor to the 80-inch head")
        }

        let glass = Support.select(parts, component: .frostedGlassScreen, slot: .glass).compactMap { Support.envelope([$0.mesh]) }
        let header = glass.filter { abs($0.lo.y - door) < tol && abs($0.hi.y - top) < tol }
        if header.isEmpty {
            failures.append("no privacy glazing above the door")
        }
        for pane in header where !(pane.lo.x <= apertureLo + tol && pane.hi.x >= apertureHi - tol) {
            failures.append("privacy glazing does not span the door")
        }
        for pane in glass where volumeOverlaps(pane, aperture) {
            failures.append("glazing fills the door aperture")
        }
        let route = try routeFailures(parts, depth: depth, height: height, fullHeight: true)
        return failures + route
    }

    func testFullHeightConsultationHasADoorApertureSeparateLeafPrivacyGlazingAndAnOpenRoute() throws {
        for width in [60.0, 96, 120] {
            for depth in [48.0, 55, 72, 96] {
                for height in [84.0, 96] {
                    for pairs in [1, 2] where depth >= minimumDepthInches(pairs: pairs) {
                        let label = "width \(width) depth \(depth) height \(height) pairs \(pairs)"
                        let parts = try consultation(width: width, depth: depth, height: height, enclosure: "full-height", pairs: pairs)
                        XCTAssertEqual(try doorFailures(parts, depth: depth, height: height), [], label)
                    }
                }
            }
        }
    }

    func testSealedAndSingleGlassFullHeightFrontsFailTheDoorOracle() throws {
        let width = 96.0, depth = 72.0, height = 84.0
        let parts = try consultation(width: width, depth: depth, height: height, enclosure: "full-height")
        XCTAssertEqual(try doorFailures(parts, depth: depth, height: height), [], "control")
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
        XCTAssertFalse(try doorFailures(sealed, depth: depth, height: height).isEmpty, "sealed front")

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
        XCTAssertFalse(try doorFailures(singleGlass, depth: depth, height: height).isEmpty, "single glass front")
    }

    // MARK: - Will-Call bays

    private struct Bay {
        let number: Int
        let x: (Double, Double)
        let y: (Double, Double)
    }

    /// The declared rack grid: one column per 12 inches and a 10-inch base and crown. Seen from the exposed -Z face,
    /// screen-right is -X, so column 1 is the bay at the largest X. Bays are numbered left to right from the top row,
    /// so the top-left bay as seen from the front is number 1.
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
                let right = halfW - side - Double(column) * columnWidth
                bays.append(Bay(
                    number: (rows - 1 - row) * columns + column + 1,
                    x: (right - columnWidth, right),
                    y: (base + Double(row) * rowHeight, base + Double(row + 1) * rowHeight)
                ))
            }
        }
        return bays
    }

    /// Each bay center stays empty in its middle third, while the floor under it, the crown over it, the back
    /// behind it, and the divider on its -X side remain as solids.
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
                failures.append("bay \(bay.number) has no divider on its -X side")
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

    /// True when a triangle on the exposed face covers a point seen from -Z. The exposed face is the plane at the
    /// numeral's lowest Z. Seen from that face, screen-right is -X and screen-up is +Y.
    private func exposedFaceCovers(_ mesh: RoomNeutralMesh, screenX: Double, y: Double, exposedZ: Double) -> Bool {
        O.triangles(mesh).contains { triangle in
            let (a, b, c) = triangle
            guard [a, b, c].allSatisfy({ abs($0.z - exposedZ) < Support.tolerance }) else { return false }
            return inTriangle((-screenX, y), a, b, c)
        }
    }

    /// Reads a numeral from its exposed face as a 3-by-5 pixel raster: 0.35-inch pixels, 0.15-inch gaps, and 1.65
    /// inches from one digit to the next. Screen-left is the largest X, so the first digit is the one at largest X.
    private func decodeNumeral(_ mesh: RoomNeutralMesh) throws -> Int? {
        let pixel = try inch(0.35)
        let gap = try inch(0.15)
        let advance = try inch(1.65)
        guard let box = Support.envelope([mesh]) else { return nil }
        let screenLeft = -box.hi.x
        let digits = Int(((box.size.x - (3 * pixel + 2 * gap)) / advance).rounded()) + 1
        var value = 0
        for digit in 0..<digits {
            var rows: [String] = []
            for row in 0..<5 {
                let y = box.lo.y + Double(4 - row) * (pixel + gap) + pixel / 2
                var line = ""
                for column in 0..<3 {
                    let screenX = screenLeft + Double(digit) * advance + Double(column) * (pixel + gap) + pixel / 2
                    line += exposedFaceCovers(mesh, screenX: screenX, y: y, exposedZ: box.lo.z) ? "#" : "."
                }
                rows.append(line)
            }
            guard let glyph = Self.glyphs[rows.joined(separator: "/")] else { return nil }
            value = value * 10 + glyph
        }
        return value
    }

    func testWillCallNumeralsReadFromTheExposedFaceInRowAndColumnOrder() throws {
        let cases: [(width: Double, height: Double, rows: Int)] = [(48, 72, 2), (96, 72, 4), (144, 60, 6)]
        for testCase in cases {
            let label = "width \(testCase.width) height \(testCase.height) rows \(testCase.rows)"
            let parts = try willCall(width: testCase.width, height: testCase.height, rows: testCase.rows)
            let grid = try bays(width: testCase.width, height: testCase.height, rows: testCase.rows)
            let numerals = Support.select(parts, component: .numberedCubbies, slot: .trim)
            XCTAssertEqual(numerals.count, grid.count, "\(label) one numeral per bay")
            let topLeft = grid.max { ($0.y.1, $0.x.1) < ($1.y.1, $1.x.1) }
            XCTAssertEqual(topLeft?.number, 1, "\(label) the top-left bay seen from the exposed face is numbered 1")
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
                // The numeral stands on the top face of its bay floor and sits inside its bay's exposed edges.
                let bay = grid.first { candidate in
                    candidate.x.0 < envelope.lo.x
                        && envelope.hi.x <= candidate.x.1 - inset + Support.tolerance
                        && abs(candidate.y.0 + thin / 2 - envelope.lo.y) < Support.tolerance
                }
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
