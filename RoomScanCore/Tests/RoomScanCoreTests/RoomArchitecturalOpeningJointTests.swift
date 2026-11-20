import Foundation
import XCTest
@testable import RoomScanCore

/// Section and joint oracles for storefront, Rx pass-through, and drive-thru openings.
///
/// Each member is read back from its own mesh and projected into its host wall's frame with the basis below,
/// so the generator's boxes are never their own expected values. Each test writes its expected numbers in
/// inches from the opening parameters it sets.
final class RoomArchitecturalOpeningJointTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures
    private let inch = 0.0254
    private let wallHost = "wall.host"
    /// Overlap or gap below this length, in meters, is coincidence rather than shared volume or a gap.
    private let geometryTolerance = 1e-10

    /// A host wall in plan, in inches, from `start` to `end`. The hosts cover an axis-aligned wall, an oblique
    /// wall, and a wall that runs in the -X direction.
    private enum Host: CaseIterable {
        case eastward
        case diagonal
        case westward

        var start: SIMD2<Double> {
            self == .westward ? SIMD2<Double>(240, 0) : SIMD2<Double>(0, 0)
        }

        var end: SIMD2<Double> {
            switch self {
            case .eastward: return SIMD2<Double>(240, 0)
            case .diagonal: return SIMD2<Double>(240, 120)
            case .westward: return SIMD2<Double>(0, 0)
            }
        }

        /// The unit direction of the wall in plan. The wall's `u` axis runs along it.
        var along: SIMD2<Double> {
            let delta = end - start
            return delta / (delta * delta).sum().squareRoot()
        }
    }

    /// One member in its host frame, in meters: `u` along the wall from its start, `v` across it, and `h` up.
    private struct FrameBox {
        let name: String
        let kind: RoomOpeningComponentKind
        let low: SIMD3<Double>
        let high: SIMD3<Double>
    }

    /// The clear outline of an opening in its host frame, in meters.
    private struct Outline {
        let u0: Double
        let u1: Double
        let h0: Double
        let h1: Double
    }

    // MARK: Builders

    private func scene(_ host: Host, _ openings: [RoomWallOpening]) throws -> RoomArchitecturalScene {
        try Fixtures.makeScene(
            floorNodes: [
                try Fixtures.node("node.a", host.start.x, host.start.y),
                try Fixtures.node("node.b", host.end.x, host.end.y)
            ],
            walls: [try Fixtures.wall(wallHost, from: "node.a", to: "node.b", heightInches: 120)],
            wallOpenings: openings
        )
    }

    private func opening(
        _ name: String,
        offset: Double = 24,
        width: Double,
        sill: Double = 0,
        head: Double,
        ledge: Double = 0,
        kind: RoomWallOpeningKind
    ) throws -> RoomWallOpening {
        try Fixtures.opening(
            name,
            host: wallHost,
            offsetInches: offset,
            widthInches: width,
            sillInches: sill,
            headInches: head,
            ledgeInches: ledge,
            kind: kind
        )
    }

    private func storefront(spacing: Double = 36, transom: Double? = 72) -> RoomWallOpeningKind {
        .storefront(RoomStorefrontSpecification(
            frame: .aluminumStorefront,
            glazing: .clear,
            mullionSpacingMeters: spacing * inch,
            transomHeightMeters: transom.map { $0 * inch }
        ))
    }

    private func passThrough(glazing: RoomOpeningGlazing = .frosted) -> RoomWallOpeningKind {
        .rxPassThrough(RoomRxPassThroughSpecification(role: .pickUp, glazing: glazing))
    }

    private func driveThru(glazing: RoomOpeningGlazing = .security) -> RoomWallOpeningKind {
        .driveThruWindow(RoomDriveThruWindowSpecification(glazing: glazing))
    }

    /// Places one opening on `host` and returns its assembly with each member projected into the host frame.
    private func placed(
        _ opening: RoomWallOpening,
        on host: Host
    ) throws -> (assembly: RoomOpeningAssembly, boxes: [FrameBox]) {
        let assembly = try XCTUnwrap(RoomOpeningAssemblies.assemblies(for: scene(host, [opening])).first)
        return (assembly, frameBoxes(assembly, host: host))
    }

    /// Projects every member into the host frame from the wall's start point. Each member must be a closed box
    /// in that frame, so its mesh has to fill its own extent exactly.
    private func frameBoxes(_ assembly: RoomOpeningAssembly, host: Host) -> [FrameBox] {
        let origin = host.start * inch
        let along = host.along
        let left = SIMD2<Double>(-along.y, along.x)
        let prefix = "\(assembly.openingID.rawValue)."
        return assembly.components.map { component in
            var low = SIMD3<Double>(repeating: .infinity)
            var high = SIMD3<Double>(repeating: -.infinity)
            for point in component.mesh.positions {
                let relative = SIMD2<Double>(point.x, point.z) - origin
                let local = SIMD3<Double>((relative * along).sum(), (relative * left).sum(), point.y)
                low = pointwiseMin(low, local)
                high = pointwiseMax(high, local)
            }
            let report = RoomNeutralMeshValidator.closedSolidReport(component.mesh)
            let size = high - low
            XCTAssertTrue(report.isClosedManifold, "\(component.mesh.name) has open or shared edges")
            XCTAssertTrue(report.isOutwardOriented, "\(component.mesh.name) is inward oriented")
            XCTAssertEqual(
                report.signedVolume,
                size.x * size.y * size.z,
                accuracy: 1e-12,
                "\(component.mesh.name) does not fill its own extent"
            )
            return FrameBox(
                name: String(component.mesh.name.dropFirst(prefix.count)),
                kind: component.kind,
                low: low,
                high: high
            )
        }
    }

    private func member(_ boxes: [FrameBox], _ name: String) throws -> FrameBox {
        try XCTUnwrap(boxes.first { $0.name == name }, "missing member \(name)")
    }

    // MARK: Oracles

    /// Checks a member's extent in inches along the wall, across it, and up. `v` spans the member's depth.
    private func assertExtent(
        _ box: FrameBox,
        u: (Double, Double),
        v: (Double, Double),
        h: (Double, Double),
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let expected = [u, v, h]
        for axis in 0..<3 {
            XCTAssertEqual(box.low[axis], expected[axis].0 * inch, accuracy: 1e-9, "\(box.name) min \(axis)", file: file, line: line)
            XCTAssertEqual(box.high[axis], expected[axis].1 * inch, accuracy: 1e-9, "\(box.name) max \(axis)", file: file, line: line)
        }
    }

    /// No two members overlap in all three axes by more than the tolerance, so no two share volume.
    private func assertNoSharedVolume(_ boxes: [FrameBox], file: StaticString = #filePath, line: UInt = #line) {
        for (index, first) in boxes.enumerated() {
            for second in boxes[(index + 1)...] {
                let overlap = pointwiseMin(first.high, second.high) - pointwiseMax(first.low, second.low)
                if overlap.x > geometryTolerance, overlap.y > geometryTolerance, overlap.z > geometryTolerance {
                    XCTFail("\(first.name) and \(second.name) share volume \(overlap)", file: file, line: line)
                }
            }
        }
    }

    /// The area, in square meters, of the face two members share when they touch face to face. Zero when they
    /// do not touch.
    private func contactArea(_ a: FrameBox, _ b: FrameBox) -> Double {
        let high = pointwiseMin(a.high, b.high)
        let low = pointwiseMax(a.low, b.low)
        var area = 0.0
        for axis in 0..<3 {
            let touching = abs(a.high[axis] - b.low[axis]) <= geometryTolerance
                || abs(b.high[axis] - a.low[axis]) <= geometryTolerance
            guard touching else { continue }
            let lengths = (0..<3).filter { $0 != axis }.map { high[$0] - low[$0] }
            guard lengths.allSatisfy({ $0 > geometryTolerance }) else { continue }
            area += lengths[0] * lengths[1]
        }
        return area
    }

    private func assertContact(
        _ boxes: [FrameBox],
        _ first: String,
        _ second: String,
        squareInches expected: Double,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let a = try member(boxes, first)
        let b = try member(boxes, second)
        XCTAssertEqual(
            contactArea(a, b),
            expected * inch * inch,
            accuracy: 1e-12,
            "\(first) meets \(second)",
            file: file,
            line: line
        )
    }

    /// On the mid-plane `v = 0`, each probe inside the clear outline belongs to exactly one member, and each
    /// probe outside it belongs to none. Probes sit a sixteenth of an inch off every eighth-inch boundary, so no
    /// probe lies on a declared face.
    private func assertMidPlaneTilesOutlineOnce(
        _ boxes: [FrameBox],
        outline: Outline,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let step = 0.5 * inch
        let margin = 2 * inch
        let offset = inch / 16
        var probes = 0
        var misses = 0
        var samples: [String] = []
        var u = outline.u0 - margin + offset
        while u < outline.u1 + margin {
            var h = outline.h0 - margin + offset
            while h < outline.h1 + margin {
                let owners = boxes.reduce(0) { count, box in
                    let inside = box.low.x < u && u < box.high.x
                        && box.low.y < 0 && 0 < box.high.y
                        && box.low.z < h && h < box.high.z
                    return inside ? count + 1 : count
                }
                let insideOutline = u > outline.u0 && u < outline.u1 && h > outline.h0 && h < outline.h1
                let expected = insideOutline ? 1 : 0
                probes += 1
                if owners != expected {
                    misses += 1
                    if samples.count < 5 {
                        samples.append("(u \(u / inch), h \(h / inch)) in \(owners) members, expected \(expected)")
                    }
                }
                h += step
            }
            u += step
        }
        XCTAssertEqual(misses, 0, "\(misses) of \(probes) mid-plane probes miscounted: \(samples)", file: file, line: line)
    }

    /// Each member's face toward the viewer projects to its own u-by-h rectangle. For a glazed opening these
    /// rectangles tile the clear outline exactly once: a gap lowers the sum, and a duplicated exterior patch raises it.
    private func assertFrontFacesTileOutline(
        _ boxes: [FrameBox],
        outline: Outline,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let projected = boxes.reduce(0.0) { sum, box in
            sum + (box.high.x - box.low.x) * (box.high.z - box.low.z)
        }
        let clear = (outline.u1 - outline.u0) * (outline.h1 - outline.h0)
        XCTAssertEqual(projected, clear, accuracy: 1e-12, "front faces must tile the clear outline", file: file, line: line)
    }

    // MARK: Storefront

    func testStorefrontMembersTileTheOutlineOnceOnEveryHost() throws {
        let outline = Outline(u0: 24 * inch, u1: 144 * inch, h0: 0, h1: 90 * inch)
        let transoms: [Double?] = [72, nil]
        for host in Host.allCases {
            for transom in transoms {
                let (assembly, boxes) = try placed(
                    opening("store.main", width: 120, head: 90, kind: storefront(transom: transom)),
                    on: host
                )
                // Without a transom: 2 jambs, sill, header, 3 mullions, and 4 panes. With one: 4 transom segments and 8 panes.
                XCTAssertEqual(assembly.components.count, transom == nil ? 11 : 19, "\(host) transom \(String(describing: transom))")
                assertNoSharedVolume(boxes)
                assertMidPlaneTilesOutlineOnce(boxes, outline: outline)
                assertFrontFacesTileOutline(boxes, outline: outline)
            }
        }
    }

    func testStorefrontTransomsAndMullionsMeetOnlyAtDeclaredFaces() throws {
        for host in Host.allCases {
            let (_, boxes) = try placed(opening("store.main", width: 120, head: 90, kind: storefront()), on: host)
            // A transom segment ends at the mullion faces beside it. It is 4-1/2 in deep and 2 in tall.
            try assertContact(boxes, "mullion-1", "transom-1", squareInches: 9)
            try assertContact(boxes, "mullion-1", "transom-2", squareInches: 9)
            try assertContact(boxes, "transom-1", "transom-2", squareInches: 0)
            // Panes stop at the transom above and below, and at the mullion faces beside them.
            try assertContact(boxes, "pane-lower-1", "transom-1", squareInches: 33 * 0.25)
            try assertContact(boxes, "pane-upper-1", "transom-1", squareInches: 33 * 0.25)
            try assertContact(boxes, "pane-lower-1", "mullion-1", squareInches: 69 * 0.25)
            // Jambs, sill, and header meet each other and the mullions at their own faces.
            try assertContact(boxes, "jamb-left", "sill", squareInches: 9)
            try assertContact(boxes, "mullion-1", "sill", squareInches: 9)
            try assertContact(boxes, "mullion-1", "header", squareInches: 9)
        }
    }

    func testSameCountPitchPlacesMullionsAtConfiguredStations() throws {
        let at36 = try placed(opening("store.main", width: 120, head: 90, kind: storefront(spacing: 36)), on: .eastward)
        let at32 = try placed(opening("store.main", width: 120, head: 90, kind: storefront(spacing: 32)), on: .eastward)
        // The opening starts at 24 in. Three full bays at 36 in put the mullions at 60, 96, and 132 in, and the
        // remainder bay runs from 132 in to the far jamb, so its pane is 9 in wide.
        assertExtent(try member(at36.boxes, "mullion-1"), u: (59, 61), v: (-2.25, 2.25), h: (2, 88))
        assertExtent(try member(at36.boxes, "mullion-2"), u: (95, 97), v: (-2.25, 2.25), h: (2, 88))
        assertExtent(try member(at36.boxes, "mullion-3"), u: (131, 133), v: (-2.25, 2.25), h: (2, 88))
        assertExtent(try member(at36.boxes, "pane-lower-4"), u: (133, 142), v: (-0.125, 0.125), h: (2, 71))
        // Three full bays at 32 in put the mullions at 56, 88, and 120 in. The remainder bay is 24 in, so its pane is 21 in.
        assertExtent(try member(at32.boxes, "mullion-1"), u: (55, 57), v: (-2.25, 2.25), h: (2, 88))
        assertExtent(try member(at32.boxes, "mullion-2"), u: (87, 89), v: (-2.25, 2.25), h: (2, 88))
        assertExtent(try member(at32.boxes, "mullion-3"), u: (119, 121), v: (-2.25, 2.25), h: (2, 88))
        assertExtent(try member(at32.boxes, "pane-lower-4"), u: (121, 142), v: (-0.125, 0.125), h: (2, 71))
        XCTAssertNotEqual(at36.assembly.digest, at32.assembly.digest)
        XCTAssertNotEqual(
            at36.assembly.components(of: .mullion).map(\.mesh.digest),
            at32.assembly.components(of: .mullion).map(\.mesh.digest)
        )
        let repeated = try placed(opening("store.main", width: 120, head: 90, kind: storefront(spacing: 36)), on: .eastward)
        XCTAssertEqual(repeated.assembly, at36.assembly)
    }

    func testRemainderBayIsTheOnlyUnevenBayAndNarrowRemainderFailsClosed() throws {
        // A pitch of 120 in is one bay with no mullion. A pitch of 60 in is two exact bays with no remainder.
        let single = try placed(
            opening("store.one", width: 120, head: 90, kind: storefront(spacing: 120, transom: nil)),
            on: .eastward
        )
        XCTAssertEqual(single.assembly.components(of: .mullion).count, 0)
        assertExtent(try member(single.boxes, "pane-1"), u: (26, 142), v: (-0.125, 0.125), h: (2, 88))
        let exact = try placed(
            opening("store.two", width: 120, head: 90, kind: storefront(spacing: 60, transom: nil)),
            on: .eastward
        )
        assertExtent(try member(exact.boxes, "mullion-1"), u: (83, 85), v: (-2.25, 2.25), h: (2, 88))
        assertExtent(try member(exact.boxes, "pane-2"), u: (85, 142), v: (-0.125, 0.125), h: (2, 88))

        // At 118 in pitch the second mullion stands at 142 in, on the far jamb's inner face, so it projects into the jamb.
        // At 117 in it meets that face exactly, which leaves the remainder pane zero width.
        let host = try scene(.eastward, [])
        let overlapping = try opening("store.overlap", width: 120, head: 90, kind: storefront(spacing: 118, transom: nil))
        XCTAssertThrowsError(try RoomOpeningAssemblies.assembly(for: overlapping, in: host)) { error in
            XCTAssertEqual(error as? RoomOpeningAssemblyError, .memberDoesNotFit(opening: "store.overlap", member: "mullion-1"))
        }
        let zeroPane = try opening("store.narrow", width: 120, head: 90, kind: storefront(spacing: 117, transom: nil))
        XCTAssertThrowsError(try RoomOpeningAssemblies.assembly(for: zeroPane, in: host)) { error in
            XCTAssertEqual(error as? RoomOpeningAssemblyError, .memberDoesNotFit(opening: "store.narrow", member: "pane-2"))
        }
    }

    func testBayCountLimitAdmitsTheMaximumThenFailsClosed() throws {
        let limit = Double(RoomOpeningProfile.maximumBaysPerOpening)
        let host = try scene(.eastward, [])
        // 256 bays pass the bay-count gate. The first mullion then stands 0.47 in from the start, inside the jamb.
        let atLimit = try opening("store.atLimit", width: 120, head: 90, kind: storefront(spacing: 120 / limit, transom: nil))
        XCTAssertThrowsError(try RoomOpeningAssemblies.assembly(for: atLimit, in: host)) { error in
            XCTAssertEqual(error as? RoomOpeningAssemblyError, .memberDoesNotFit(opening: "store.atLimit", member: "mullion-1"))
        }
        // 257 bays exceed the limit, so generation stops before any member is built.
        let overLimit = try opening(
            "store.overLimit",
            width: 120,
            head: 90,
            kind: storefront(spacing: 120 / (limit + 1), transom: nil)
        )
        XCTAssertThrowsError(try RoomOpeningAssemblies.assembly(for: overLimit, in: host)) { error in
            XCTAssertEqual(
                error as? RoomOpeningAssemblyError,
                .limitExceeded(opening: "store.overLimit", member: "mullion")
            )
        }
    }

    // MARK: Pass-throughs and drive-thru windows

    func testRxPassThroughLedgeTerminatesAtJambsAndSitsOnSill() throws {
        let outline = Outline(u0: 24 * inch, u1: 60 * inch, h0: 36 * inch, h1: 72 * inch)
        for host in Host.allCases {
            let (_, boxes) = try placed(
                opening("rx.pickup", width: 36, sill: 36, head: 72, ledge: 12, kind: passThrough()),
                on: host
            )
            assertNoSharedVolume(boxes)
            assertMidPlaneTilesOutlineOnce(boxes, outline: outline)
            assertFrontFacesTileOutline(boxes, outline: outline)
            // The ledge runs between the jambs, projects 12 in beyond each face, and is 1-1/2 in thick.
            assertExtent(try member(boxes, "ledge"), u: (26, 58), v: (-15, 15), h: (38, 39.5))
            // The ledge stops at each jamb's inner face. It meets the jamb over 4-1/2 in of depth and 1-1/2 in of height.
            try assertContact(boxes, "ledge", "jamb-left", squareInches: 4.5 * 1.5)
            try assertContact(boxes, "ledge", "jamb-right", squareInches: 4.5 * 1.5)
            // The ledge sits on the sill across the 32 in clear width, and the 3/8 in frosted pane sits on the ledge.
            try assertContact(boxes, "ledge", "sill", squareInches: 32 * 4.5)
            try assertContact(boxes, "glazing", "ledge", squareInches: 32 * 0.375)
        }
    }

    func testRxPassThroughWithoutLedgeSetsGlazingOnSill() throws {
        let outline = Outline(u0: 24 * inch, u1: 60 * inch, h0: 36 * inch, h1: 72 * inch)
        for host in Host.allCases {
            let (_, boxes) = try placed(
                opening("rx.flat", width: 36, sill: 36, head: 72, ledge: 0, kind: passThrough()),
                on: host
            )
            XCTAssertEqual(boxes.map(\.name), ["jamb-left", "jamb-right", "sill", "header", "glazing"])
            assertNoSharedVolume(boxes)
            assertMidPlaneTilesOutlineOnce(boxes, outline: outline)
            assertFrontFacesTileOutline(boxes, outline: outline)
            try assertContact(boxes, "glazing", "sill", squareInches: 32 * 0.375)
        }
    }

    func testDriveThruLedgeTerminatesAtJambsOnEveryHost() throws {
        let outline = Outline(u0: 24 * inch, u1: 60 * inch, h0: 30 * inch, h1: 80 * inch)
        for host in Host.allCases {
            let (_, boxes) = try placed(
                opening("drive.window", width: 36, sill: 30, head: 80, ledge: 6, kind: driveThru()),
                on: host
            )
            assertNoSharedVolume(boxes)
            assertMidPlaneTilesOutlineOnce(boxes, outline: outline)
            assertFrontFacesTileOutline(boxes, outline: outline)
            // A 6 in ledge projects 9 in from the center plane, and the security glass is 1/2 in thick.
            assertExtent(try member(boxes, "ledge"), u: (26, 58), v: (-9, 9), h: (32, 33.5))
            try assertContact(boxes, "ledge", "jamb-left", squareInches: 4.5 * 1.5)
            try assertContact(boxes, "ledge", "jamb-right", squareInches: 4.5 * 1.5)
            try assertContact(boxes, "ledge", "sill", squareInches: 32 * 4.5)
            try assertContact(boxes, "glazing", "ledge", squareInches: 32 * 0.5)
        }
    }

    func testGenerationRepeatsAndIgnoresOpeningOrderOnEveryHost() throws {
        for host in Host.allCases {
            let store = try opening("store.main", width: 120, head: 90, kind: storefront())
            let rx = try opening("rx.pickup", offset: 170, width: 36, sill: 36, head: 72, ledge: 12, kind: passThrough())
            let forward = try RoomOpeningAssemblies.assemblies(for: scene(host, [store, rx]))
            let reversed = try RoomOpeningAssemblies.assemblies(for: scene(host, [rx, store]))
            XCTAssertEqual(forward, reversed, "\(host)")
            XCTAssertEqual(forward, try RoomOpeningAssemblies.assemblies(for: scene(host, [store, rx])), "\(host)")
            XCTAssertEqual(forward.map(\.openingID.rawValue), ["rx.pickup", "store.main"])
        }
    }
}
