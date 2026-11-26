import Foundation
import XCTest
@testable import RoomScanCore

/// Functional geometry for M2-B13: POS bag wells and terminal clearance, tandem center arms and seat apertures,
/// the wall-kiosk plate and cuff arms, pegboard and slatwall backers, and endcap backer and product-proxy options.
///
/// Measurements read generated mesh positions. Occupancy and contact come from the test-owned oracles in
/// `RoomPharmacyRetrievalOracle`, and expected dimensions are written in inches here rather than read from the builder.
/// Each oracle returns labeled failures. The mutation tests run one case inventory against the current assemblies,
/// which must pass, and against mutated copies, which must fail with the targeted label.
final class RoomPharmacyRetailWaitingFunctionalGeometryTests: XCTestCase {
    typealias O = RoomPharmacyRetrievalOracle
    typealias Support = RoomPharmacyAssemblyTestSupport
    typealias Part = RoomPharmacyAssemblyPart
    typealias Envelope = RoomPharmacyAssemblyTestSupport.Envelope
    typealias Vector = SIMD3<Double>

    private struct PointOfSaleCase {
        let width: Double
        let wells: Int
        let side: String

        var label: String { "\(width) in, \(wells) well(s), \(side) terminal" }
    }

    private struct EndcapCase {
        let width: Double
        let shelves: Int
        let backer: String
        let proxies: Bool

        var label: String { "\(width) in, \(shelves) shelves, \(backer), proxies \(proxies)" }
    }

    private let tolerance = Support.tolerance
    private static let posWidths: [Double] = (36...96).map(Double.init) + [36.5, 47.25, 95.75]
    private static let posMutantCases: [PointOfSaleCase] = [
        PointOfSaleCase(width: 36, wells: 1, side: "right"),
        PointOfSaleCase(width: 36, wells: 2, side: "right"),
        PointOfSaleCase(width: 36, wells: 2, side: "left"),
        PointOfSaleCase(width: 48, wells: 1, side: "left"),
        PointOfSaleCase(width: 96, wells: 2, side: "right"),
    ]
    private static let endcapCases: [EndcapCase] = [
        EndcapCase(width: 36, shelves: 2, backer: "slatwall", proxies: true),
        EndcapCase(width: 36, shelves: 2, backer: "pegboard", proxies: true),
        EndcapCase(width: 48, shelves: 3, backer: "slatwall", proxies: true),
        EndcapCase(width: 36, shelves: 2, backer: "slatwall", proxies: false),
    ]

    // MARK: Measurement helpers

    private func inch(_ value: Double) throws -> Double {
        try Support.inch(value)
    }

    private func box(_ part: Part) throws -> Envelope {
        try XCTUnwrap(Support.envelope([part.mesh]), part.mesh.name)
    }

    private func signedVolume(_ part: Part) -> Double {
        RoomNeutralMeshValidator.closedSolidReport(part.mesh).signedVolume
    }

    /// The face area two boxes share. Zero when they overlap in volume or do not meet on a whole face.
    private func sharedFaceArea(_ a: Envelope, _ b: Envelope) -> Double {
        if Support.overlaps(a, b) { return 0 }
        for axis in 0..<3 {
            let touching = abs(a.hi[axis] - b.lo[axis]) <= tolerance || abs(b.hi[axis] - a.lo[axis]) <= tolerance
            guard touching else { continue }
            var area = 1.0
            for other in 0..<3 where other != axis {
                let overlap = min(a.hi[other], b.hi[other]) - max(a.lo[other], b.lo[other])
                guard overlap > tolerance else { return 0 }
                area *= overlap
            }
            return area
        }
        return 0
    }

    /// The total face area where `part` meets the other parts. A part that touches nothing has zero contact.
    private func contactArea(of part: Part, among parts: [Part]) throws -> Double {
        let own = try box(part)
        var total = 0.0
        for other in parts where other.mesh.name != part.mesh.name {
            let neighbor = try box(other)
            total += sharedFaceArea(own, neighbor)
        }
        return total
    }

    /// Labeled pairs of parts whose boxes share positive volume.
    private func overlappingPairs(_ parts: [Part]) throws -> [String] {
        let boxes = try parts.map { try box($0) }
        var failures: [String] = []
        for first in parts.indices {
            for second in parts.indices where second > first && Support.overlaps(boxes[first], boxes[second]) {
                failures.append("overlap: \(parts[first].mesh.name) and \(parts[second].mesh.name)")
            }
        }
        return failures
    }

    private func occupantNames(_ parts: [Part], lo: Vector, hi: Vector) -> [String] {
        O.occupants(parts, lo: lo, hi: hi).map(\.mesh.name)
    }

    // MARK: Point of sale

    private func pointOfSaleCases() -> [PointOfSaleCase] {
        var cases: [PointOfSaleCase] = []
        for width in Self.posWidths {
            for wells in [1, 2] {
                for side in ["left", "right"] {
                    cases.append(PointOfSaleCase(width: width, wells: wells, side: side))
                }
            }
        }
        return cases
    }

    private func pointOfSaleParts(_ item: PointOfSaleCase) throws -> [Part] {
        let variant = try Support.standard(
            .counterPOS,
            width: item.width,
            options: ["terminalSide": .choice(item.side), "bagWellCount": .count(item.wells)]
        )
        return try Support.parts(.counterPOS, variant: variant)
    }

    private func counterTop(_ parts: [Part]) throws -> Envelope {
        try XCTUnwrap(Support.envelope(Support.select(parts, component: .registerStand, slot: .counterTop).map(\.mesh)))
    }

    /// The bag-well floors: the one well part per well that lies flat on the counter top.
    private func wellFloors(_ parts: [Part]) throws -> [Part] {
        let top = try counterTop(parts)
        let thin = try inch(0.75)
        var floors: [Part] = []
        for part in parts where part.component == .bagWell {
            let envelope = try box(part)
            if abs(envelope.lo.y - top.hi.y) <= tolerance, abs(envelope.hi.y - (top.hi.y + thin)) <= tolerance {
                floors.append(part)
            }
        }
        return floors
    }

    /// Bag-well oracle. Each floor is 8 by 10 inches and rests on the counter top over its whole footprint. The cavity
    /// 0.75 to 6 inches above the top must be empty, and the floor and rim samples must be solid.
    private func bagWellFailures(_ parts: [Part], wells: Int) throws -> [String] {
        var failures: [String] = []
        let thin = try inch(0.75)
        let rim = try inch(6)
        let width = try inch(8)
        let length = try inch(10)
        let top = try counterTop(parts)
        let bagWells = parts.filter { $0.component == .bagWell }
        if bagWells.count != 5 * wells {
            failures.append("bag well parts: \(bagWells.count), expected \(5 * wells)")
        }
        let bins = try wellFloors(parts)
        if bins.count != wells {
            failures.append("well floors: \(bins.count), expected \(wells)")
        }
        failures += try overlappingPairs(parts)
        for bin in bins {
            let envelope = try box(bin)
            let name = bin.mesh.name
            if abs(envelope.size.x - width) > tolerance || abs(envelope.size.z - length) > tolerance {
                failures.append("\(name) is not 8 by 10 inches")
            }
            if sharedFaceArea(envelope, top) < envelope.size.x * envelope.size.z - 1e-12 {
                failures.append("\(name) does not rest on the counter top")
            }
            let cavityLo = Vector(envelope.lo.x + thin, top.hi.y + thin, envelope.lo.z + thin)
            let cavityHi = Vector(envelope.hi.x - thin, top.hi.y + rim, envelope.hi.z - thin)
            let occupied = occupantNames(parts, lo: cavityLo, hi: cavityHi)
            if !occupied.isEmpty {
                failures.append("cavity of \(name) is occupied by \(occupied.joined(separator: ", "))")
            }
            let mid = (envelope.lo + envelope.hi) * 0.5
            let rimMid = top.hi.y + rim / 2
            let samples: [(String, Vector)] = [
                ("floor", Vector(mid.x, top.hi.y + thin / 2, mid.z)),
                ("left rim", Vector(envelope.lo.x + thin / 2, rimMid, mid.z)),
                ("right rim", Vector(envelope.hi.x - thin / 2, rimMid, mid.z)),
                ("front rim", Vector(mid.x, rimMid, envelope.lo.z + thin / 2)),
                ("back rim", Vector(mid.x, rimMid, envelope.hi.z - thin / 2)),
            ]
            for (label, point) in samples where !bagWells.contains(where: { O.contains($0.mesh, point) }) {
                failures.append("\(label) of \(name) is open")
            }
        }
        return failures
    }

    /// Terminal oracle. No bag-well triangle or solid may enter a payment-terminal mount part, and no well may share
    /// volume with one.
    private func terminalFailures(_ parts: [Part]) throws -> [String] {
        var failures: [String] = []
        let wells = parts.filter { $0.component == .bagWell }
        let mounts = parts.filter { $0.component == .paymentTerminalMount }
        if mounts.count != 3 {
            failures.append("terminal mount parts: \(mounts.count), expected 3")
        }
        for mount in mounts {
            let envelope = try box(mount)
            let name = mount.mesh.name
            for well in O.partsTouchingBox(wells, lo: envelope.lo, hi: envelope.hi) {
                failures.append("well triangles of \(well.mesh.name) enter terminal mount \(name)")
            }
            for well in wells {
                let wellBox = try box(well)
                if Support.overlaps(wellBox, envelope) {
                    failures.append("well \(well.mesh.name) overlaps terminal mount \(name)")
                }
            }
        }
        return failures
    }

    /// Mutant: each bin gets a solid fill over its whole cavity, so the bin is a closed block, not an open well.
    private func solidWells(_ parts: [Part]) throws -> [Part] {
        let thin = try inch(0.75)
        let rim = try inch(6)
        var mutant = parts
        for (index, bin) in try wellFloors(parts).enumerated() {
            let envelope = try box(bin)
            let fill = try O.box(
                "bagWell.interior.solid.\(index)",
                lo: Vector(envelope.lo.x + thin, envelope.lo.y + thin, envelope.lo.z + thin),
                hi: Vector(envelope.hi.x - thin, envelope.lo.y + rim, envelope.hi.z - thin)
            )
            mutant.append(Part(component: .bagWell, materialSlot: .interior, mesh: fill))
        }
        return mutant
    }

    /// Mutant: every well moves so its center lines up with the terminal mount, which puts it inside the mount.
    private func wellsShiftedIntoTerminal(_ parts: [Part]) throws -> [Part] {
        let mount = try XCTUnwrap(Support.envelope(Support.meshes(parts, .paymentTerminalMount)))
        let bin = try XCTUnwrap(parts.first { $0.component == .bagWell })
        let envelope = try box(bin)
        let shift = Vector((mount.lo.x + mount.hi.x) / 2 - (envelope.lo.x + envelope.hi.x) / 2, 0, 0)
        var mutant: [Part] = []
        for part in parts {
            guard part.component == .bagWell else {
                mutant.append(part)
                continue
            }
            let moved = try O.mapped(part.mesh) { $0 + shift }
            mutant.append(Part(component: part.component, materialSlot: part.materialSlot, mesh: moved))
        }
        return mutant
    }

    func testPointOfSaleBagWellsAreOpenBinsWithEmptyCentersAtEverySupportedLayout() throws {
        for item in pointOfSaleCases() {
            let parts = try pointOfSaleParts(item)
            XCTAssertEqual(try bagWellFailures(parts, wells: item.wells), [], item.label)
        }
    }

    func testPointOfSaleBagWellsStayClearOfTheTerminalMountAtEverySupportedLayout() throws {
        for item in pointOfSaleCases() {
            let parts = try pointOfSaleParts(item)
            XCTAssertEqual(try terminalFailures(parts), [], item.label)
        }
    }

    func testSolidWellMutantFailsTheEmptyCenterOracleAndTheControlPasses() throws {
        for item in Self.posMutantCases {
            let parts = try pointOfSaleParts(item)
            XCTAssertEqual(try bagWellFailures(parts, wells: item.wells), [], "control \(item.label)")
            let failures = try bagWellFailures(try solidWells(parts), wells: item.wells)
            XCTAssertTrue(failures.contains { $0.hasPrefix("cavity of") }, "solid well mutant \(item.label): \(failures)")
        }
    }

    func testOverlappingTerminalMutantFailsTheMountOracleAndTheControlPasses() throws {
        for item in Self.posMutantCases {
            let parts = try pointOfSaleParts(item)
            XCTAssertEqual(try terminalFailures(parts), [], "control \(item.label)")
            let failures = try terminalFailures(try wellsShiftedIntoTerminal(parts))
            XCTAssertTrue(failures.contains { $0.contains("terminal mount") }, "overlapping terminal mutant \(item.label): \(failures)")
        }
    }

    // MARK: Tandem seating

    private func seatingParts(seats: Int, width: Double) throws -> [Part] {
        let variant = try Support.standard(.waitingSeating, width: width, options: ["seatCount": .count(seats)])
        return try Support.parts(.waitingSeating, variant: variant)
    }

    /// Seating oracle. Parts may not overlap, every arm and backrest must have a positive-face contact path to a
    /// floor-grounded part, and every seat aperture above a shell must hold no solid. Edge-only contact is not support.
    private func seatingFailures(_ parts: [Part], seats: Int) throws -> [String] {
        var failures = try overlappingPairs(parts)
        let arms = parts.filter { $0.component == .chairArms }
        if arms.count != seats + 1 {
            failures.append("chair arms: \(arms.count), expected \(seats + 1)")
        }

        let envelopes = try parts.map { try box($0) }
        var grounded = Set(parts.indices.filter { abs(envelopes[$0].lo.y) <= tolerance })
        var changed = true
        while changed {
            changed = false
            for candidate in parts.indices where !grounded.contains(candidate) {
                for support in grounded {
                    if sharedFaceArea(envelopes[candidate], envelopes[support]) > 0 {
                        grounded.insert(candidate)
                        changed = true
                        break
                    }
                }
            }
        }
        for (index, part) in parts.enumerated()
        where (part.component == .chairArms || part.component == .backrests) && !grounded.contains(index) {
            failures.append("\(part.mesh.name) has no positive-area grounded support path")
        }

        let overall = try XCTUnwrap(Support.envelope(parts.map(\.mesh)))
        for shell in parts where shell.component == .tandemSeatShells {
            let seat = try box(shell)
            let occupied = occupantNames(
                parts,
                lo: Vector(seat.lo.x, seat.hi.y, seat.lo.z),
                hi: Vector(seat.hi.x, overall.hi.y, seat.hi.z)
            )
            if !occupied.isEmpty {
                failures.append("aperture over \(shell.mesh.name) is occupied by \(occupied.joined(separator: ", "))")
            }
        }
        return failures
    }

    /// Mutant: each interior arm is narrowed to its original 1.5-inch width, which leaves a gap to both backrests.
    private func floatingArms(_ parts: [Part]) throws -> [Part] {
        let overall = try XCTUnwrap(Support.envelope(parts.map(\.mesh)))
        var mutant: [Part] = []
        for part in parts {
            let envelope = try box(part)
            let interior = part.component == .chairArms
                && envelope.lo.x > overall.lo.x + tolerance
                && envelope.hi.x < overall.hi.x - tolerance
            guard interior else {
                mutant.append(part)
                continue
            }
            let center = (envelope.lo.x + envelope.hi.x) / 2
            let narrowed = try O.mapped(part.mesh) { Vector(center + ($0.x - center) / 2, $0.y, $0.z) }
            mutant.append(Part(component: part.component, materialSlot: part.materialSlot, mesh: narrowed))
        }
        return mutant
    }

    func testTandemCenterArmsBearOnBackrestsAndKeepEverySeatApertureOpen() throws {
        // Tandem seats need 24 inches of clear width each, so 4 seats start at 96 inches.
        for (seats, width) in [(2, 48.0), (2, 96.0), (3, 72.0), (3, 96.0), (4, 96.0)] {
            let parts = try seatingParts(seats: seats, width: width)
            XCTAssertEqual(try seatingFailures(parts, seats: seats), [], "\(seats) seats, \(width) in")
        }
    }

    func testFloatingTandemArmMutantFailsTheContactOracleAndTheControlPasses() throws {
        for (seats, width) in [(2, 48.0), (3, 72.0), (4, 96.0)] {
            let parts = try seatingParts(seats: seats, width: width)
            XCTAssertEqual(try seatingFailures(parts, seats: seats), [], "control \(seats) seats, \(width) in")
            let failures = try seatingFailures(try floatingArms(parts), seats: seats)
            XCTAssertTrue(failures.contains { $0.contains("grounded support path") }, "floating arm mutant \(seats) seats: \(failures)")
        }
    }

    // MARK: Kiosk

    private func kioskParts(mounting: String, cuffs: Int) throws -> [Part] {
        let variant = try Support.standard(
            .kioskBP,
            options: ["mounting": .choice(mounting), "bpCuffCount": .count(cuffs)]
        )
        return try Support.parts(.kioskBP, variant: variant)
    }

    /// Kiosk oracle. Parts may not overlap. The mount piece must share a face with the housing, and every cuff part must
    /// share a face with the housing or with another cuff part.
    private func kioskFailures(_ parts: [Part], cuffs: Int) throws -> [String] {
        var failures = try overlappingPairs(parts)
        let housing = parts.filter { $0.component == .kioskHousing && $0.materialSlot == .housing }
        let mounts = parts.filter { $0.component == .kioskHousing && $0.materialSlot == .trim }
        let cuffParts = parts.filter { $0.component == .bpCuffArm }
        if housing.count != 1 || mounts.count != 1 || cuffParts.count != 2 * cuffs {
            failures.append("kiosk parts: \(housing.count) housing, \(mounts.count) mount, \(cuffParts.count) cuff parts")
            return failures
        }
        if try contactArea(of: mounts[0], among: housing) <= 0 {
            failures.append("\(mounts[0].mesh.name) does not meet the housing")
        }
        let carriers = housing + cuffParts
        for cuff in cuffParts {
            if try contactArea(of: cuff, among: carriers) <= 0 {
                failures.append("\(cuff.mesh.name) is not carried by the housing or an arm")
            }
        }
        return failures
    }

    /// Mutant: the wall plate stops 0.25 inches short of the housing back, the gap a plate of the original depth left.
    private func floatingPlate(_ parts: [Part]) throws -> [Part] {
        let thin = try inch(0.75)
        var mutant: [Part] = []
        for part in parts {
            guard part.component == .kioskHousing, part.materialSlot == .trim else {
                mutant.append(part)
                continue
            }
            let envelope = try box(part)
            let plate = try O.box(
                part.mesh.name,
                lo: Vector(envelope.lo.x, envelope.lo.y, envelope.hi.z - thin),
                hi: envelope.hi
            )
            mutant.append(Part(component: part.component, materialSlot: part.materialSlot, mesh: plate))
        }
        return mutant
    }

    func testWallMountPlateConnectsToTheKioskHousingAndCuffArmsBearOnIt() throws {
        for mounting in ["freestanding", "wall-mount"] {
            for cuffs in [1, 2] {
                let parts = try kioskParts(mounting: mounting, cuffs: cuffs)
                XCTAssertEqual(try kioskFailures(parts, cuffs: cuffs), [], "\(mounting), \(cuffs) cuff(s)")
            }
        }
    }

    func testFloatingWallPlateMutantFailsTheConnectionOracleAndTheControlPasses() throws {
        for cuffs in [1, 2] {
            let parts = try kioskParts(mounting: "wall-mount", cuffs: cuffs)
            XCTAssertEqual(try kioskFailures(parts, cuffs: cuffs), [], "control wall-mount, \(cuffs) cuff(s)")
            let failures = try kioskFailures(try floatingPlate(parts), cuffs: cuffs)
            XCTAssertTrue(failures.contains { $0.contains("does not meet the housing") }, "floating plate mutant \(cuffs) cuff(s): \(failures)")
        }
    }

    // MARK: Gondola backers

    private func gondolaParts(backer: String) throws -> [Part] {
        let variant = try Support.standard(
            .gondolaDouble,
            width: 48,
            depth: 36,
            height: 72,
            options: ["backer": .choice(backer)]
        )
        return try Support.parts(.gondolaDouble, variant: variant)
    }

    /// Backer oracle for a 48 by 36 by 72 inch double gondola. The backer is one closed board between the uprights,
    /// centered on the spine. Pegboard is a quarter-inch flat board. Slatwall is three-quarter-inch stock with a
    /// 0.5-by-0.25-inch groove on each face in every 4-inch module. Groove centers are open at mid-groove depth, and
    /// lands stay solid there. The grooves are notches, so the board stays solid at its core.
    private func gondolaBackerFailures(_ parts: [Part], kind: String) throws -> [String] {
        let backers = parts.filter { $0.component == .backer }
        guard backers.count == 1, let backer = backers.first else {
            return ["\(kind) backer parts: \(backers.count), expected 1"]
        }
        var failures: [String] = []
        let envelope = try box(backer)
        let halfW = try inch(48) / 2
        let panel = try inch(1.5)
        let plinth = try inch(4)
        let top = try inch(72)
        let thickness = try inch(kind == "slatwall" ? 0.75 : 0.25)
        let span = try inch(45)
        let height = try inch(68)
        if abs(envelope.lo.x - (-halfW + panel)) > tolerance || abs(envelope.hi.x - (halfW - panel)) > tolerance {
            failures.append("\(kind) backer does not span the run between the uprights")
        }
        if abs(envelope.lo.y - plinth) > tolerance || abs(envelope.hi.y - top) > tolerance {
            failures.append("\(kind) backer does not rise from the deck to the top")
        }
        if abs(envelope.size.z - thickness) > tolerance || abs(envelope.lo.z + envelope.hi.z) > tolerance {
            failures.append("\(kind) backer is not \(thickness) m thick and centered on the spine")
        }
        let grooveArea = try inch(0.25) * inch(0.5)
        let expectedVolume = kind == "slatwall"
            ? span * (thickness * height - 17 * 2 * grooveArea)
            : span * thickness * height
        if abs(signedVolume(backer) - expectedVolume) > 1e-12 {
            failures.append("\(kind) backer volume is not \(expectedVolume) cubic meters")
        }

        let probe = try inch(0.25)
        let pitch = try inch(4)
        let grooveCenters = try (0..<17).map { try inch(6) + Double($0) * pitch }
        let landCenters = try [inch(4.875), inch(71.125)] + (0..<16).map { try inch(8) + Double($0) * pitch }
        for sign in [1.0, -1.0] {
            let z = sign * probe
            if kind == "slatwall" {
                for center in grooveCenters where O.contains(backer.mesh, Vector(0, center, z)) {
                    failures.append("slatwall groove at \(center) is solid on face \(sign)")
                }
                for center in landCenters where !O.contains(backer.mesh, Vector(0, center, z)) {
                    failures.append("slatwall land at \(center) is open on face \(sign)")
                }
            } else {
                for center in grooveCenters + landCenters where O.contains(backer.mesh, Vector(0, center, z)) {
                    failures.append("pegboard is solid at \(center) beyond its quarter-inch face on \(sign)")
                }
            }
        }
        if kind == "slatwall" {
            for center in grooveCenters where !O.contains(backer.mesh, Vector(0, center, 0)) {
                failures.append("slatwall groove at \(center) is cut through the board")
            }
        }
        return failures
    }

    func testPegboardAndSlatwallDoubleGondolaBackersMeasureDistinctGeometry() throws {
        let pegboard = try gondolaParts(backer: "pegboard")
        let slatwall = try gondolaParts(backer: "slatwall")
        XCTAssertEqual(try gondolaBackerFailures(pegboard, kind: "pegboard"), [])
        XCTAssertEqual(try gondolaBackerFailures(slatwall, kind: "slatwall"), [])
        let peg = try XCTUnwrap(pegboard.first { $0.component == .backer })
        let slat = try XCTUnwrap(slatwall.first { $0.component == .backer })
        XCTAssertNotEqual(peg.mesh.digest, slat.mesh.digest, "the two backers are distinct meshes")
        XCTAssertGreaterThan(signedVolume(slat), signedVolume(peg), "grooved slatwall stock is not a flat board")
    }

    func testIgnoredDoubleGondolaBackerMutantFailsTheBackerOracleAndTheControlPasses() throws {
        for kind in ["pegboard", "slatwall"] {
            let parts = try gondolaParts(backer: kind)
            XCTAssertEqual(try gondolaBackerFailures(parts, kind: kind), [], "control \(kind)")
            let other = try gondolaParts(backer: kind == "pegboard" ? "slatwall" : "pegboard")
            let otherBacker = try XCTUnwrap(other.first { $0.component == .backer })
            let mutant = parts.map { $0.component == .backer ? otherBacker : $0 }
            let failures = try gondolaBackerFailures(mutant, kind: kind)
            XCTAssertFalse(failures.isEmpty, "ignored \(kind) option")
        }
    }

    // MARK: Endcap options

    private func endcapParts(_ item: EndcapCase) throws -> [Part] {
        let variant = try Support.standard(
            .gondolaEndcap,
            width: item.width,
            depth: 36,
            height: 72,
            options: [
                "backer": .choice(item.backer),
                "shelfCount": .count(item.shelves),
                "productProxies": .flag(item.proxies),
            ]
        )
        return try Support.parts(.gondolaEndcap, variant: variant)
    }

    /// Endcap oracle. The connector keeps the run's 36-inch depth and 72-inch height. The backer closes the back face
    /// across the interior, and every shelf stops at the backer. Each shelf is 1 inch thick with product proxies on
    /// its back half when the option is on, and those proxies stand against the backer.
    private func endcapFailures(_ parts: [Part], _ item: EndcapCase) throws -> [String] {
        var failures: [String] = []
        let halfW = try inch(item.width) / 2
        let halfD = try inch(36) / 2
        let height = try inch(72)
        let thickness = try inch(item.backer == "slatwall" ? 0.75 : 0.25)
        let thin = try inch(0.75)
        let panel = try inch(1.5)
        let proxySize = try inch(5)
        let interiorLo = -halfW + panel
        let interiorHi = halfW - thin
        let backFace = halfD - thickness
        let columns = item.width == 36 ? 4 : 5
        let backers = parts.filter { $0.component == .backer }
        let shelves = parts.filter { $0.component == .endcapShelves && $0.materialSlot == .shelf }
        let proxies = parts.filter { $0.component == .productProxies }
        let connectors = parts.filter { $0.component == .runConnector }

        if backers.count != 1 {
            failures.append("endcap backer parts: \(backers.count), expected 1")
        }
        if let backer = backers.first {
            let envelope = try box(backer)
            let backerBox = envelope
            if abs(envelope.lo.x - interiorLo) > tolerance || abs(envelope.hi.x - interiorHi) > tolerance {
                failures.append("endcap backer does not span the interior between connector and end panel")
            }
            if abs(envelope.lo.y) > tolerance || abs(envelope.hi.y - height) > tolerance {
                failures.append("endcap backer does not span the full height")
            }
            if abs(envelope.lo.z - backFace) > tolerance || abs(envelope.hi.z - halfD) > tolerance {
                failures.append("endcap backer is not on the back face")
            }
            let grooveArea = try inch(0.25) * inch(0.5)
            let interiorWidth = interiorHi - interiorLo
            let expectedVolume = item.backer == "slatwall"
                ? interiorWidth * (thickness * height - 18 * 2 * grooveArea)
                : interiorWidth * thickness * height
            if abs(signedVolume(backer) - expectedVolume) > 1e-12 {
                failures.append("endcap backer volume is not \(expectedVolume) cubic meters")
            }
            for shelf in shelves {
                let shelfBox = try box(shelf)
                if abs(shelfBox.hi.z - backFace) > tolerance {
                    failures.append("\(shelf.mesh.name) does not stop at the backer")
                }
                if sharedFaceArea(shelfBox, backerBox) <= 0 {
                    failures.append("\(shelf.mesh.name) does not meet the backer")
                }
            }
            for proxy in proxies {
                let proxyBox = try box(proxy)
                if sharedFaceArea(proxyBox, backerBox) <= 0 {
                    failures.append("\(proxy.mesh.name) does not stand against the backer")
                }
            }
        }
        if shelves.count != item.shelves {
            failures.append("endcap shelves: \(shelves.count), expected \(item.shelves)")
        }
        let run = try inch(36)
        if let connector = connectors.first, connectors.count == 1 {
            let envelope = try box(connector)
            if abs(envelope.size.z - run) > tolerance || abs(envelope.size.y - height) > tolerance {
                failures.append("connector is not the run's 36-inch depth and 72-inch height")
            }
        } else {
            failures.append("endcap connector parts: \(connectors.count), expected 1")
        }
        if item.proxies {
            if proxies.count != item.shelves * columns {
                failures.append("endcap product proxies: \(proxies.count), expected \(item.shelves * columns)")
            }
        } else if !proxies.isEmpty {
            failures.append("endcap product proxies: \(proxies.count) with the option off")
        }
        for proxy in proxies {
            let envelope = try box(proxy)
            if abs(envelope.size.y - proxySize) > tolerance {
                failures.append("\(proxy.mesh.name) is not 5 inches tall")
            }
            if envelope.lo.x < interiorLo - tolerance || envelope.hi.x > interiorHi + tolerance {
                failures.append("\(proxy.mesh.name) leaves the interior")
            }
            if try contactArea(of: proxy, among: shelves) <= 0 {
                failures.append("\(proxy.mesh.name) rests on no shelf")
            }
        }
        failures += try overlappingPairs(backers + shelves + proxies)
        return failures
    }

    func testEndcapBackerAndProductProxyOptionsChangeMeasuredGeometry() throws {
        for item in Self.endcapCases {
            let parts = try endcapParts(item)
            XCTAssertEqual(try endcapFailures(parts, item), [], item.label)
        }
        let slatwall = try endcapParts(EndcapCase(width: 36, shelves: 2, backer: "slatwall", proxies: true))
        let pegboard = try endcapParts(EndcapCase(width: 36, shelves: 2, backer: "pegboard", proxies: true))
        let bare = try endcapParts(EndcapCase(width: 36, shelves: 2, backer: "slatwall", proxies: false))
        XCTAssertNotEqual(Support.digest(slatwall), Support.digest(pegboard), "the backer option changes the endcap")
        XCTAssertNotEqual(Support.digest(slatwall), Support.digest(bare), "the proxy option changes the endcap")
        XCTAssertTrue(Support.meshes(bare, .productProxies).isEmpty)
        XCTAssertEqual(
            Support.digest(bare),
            Support.digest(slatwall.filter { $0.component != .productProxies }),
            "turning proxies off removes only the proxy solids"
        )
        let defaults = try Support.parts(.gondolaEndcap)
        XCTAssertEqual(Support.meshes(defaults, .productProxies).count, 8, "the default endcap stocks two shelves of four proxies")
    }

    func testIgnoredEndcapOptionMutantFailsTheEndcapOracleAndTheControlPasses() throws {
        for item in Self.endcapCases {
            let parts = try endcapParts(item)
            XCTAssertEqual(try endcapFailures(parts, item), [], "control \(item.label)")
            let mutant = parts.filter { $0.component != .backer && $0.component != .productProxies }
            let failures = try endcapFailures(mutant, item)
            XCTAssertTrue(failures.contains { $0.contains("endcap backer parts") }, "ignored backer \(item.label): \(failures)")
            if item.proxies {
                XCTAssertTrue(failures.contains { $0.contains("endcap product proxies") }, "ignored proxies \(item.label): \(failures)")
            }
        }
    }
}
