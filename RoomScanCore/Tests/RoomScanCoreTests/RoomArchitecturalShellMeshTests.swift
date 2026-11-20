import Foundation
import XCTest
@testable import RoomScanCore

/// Shell-family oracles: contours, elevations, sections, closed-solid topology, and physical UV0.
/// Expected values come from fixture geometry and closed-form areas, never from generator output.
final class RoomArchitecturalShellMeshTests: XCTestCase {
    private typealias Shell = RoomArchitecturalShellMeshes
    private typealias Fixtures = NeutralPolygonFixtures
    private typealias Point = RoomArchitecturalPlanPoint

    private func id(_ raw: String) throws -> RoomArchitecturalIdentifier {
        try Fixtures.identifier(raw)
    }

    private func pt(_ x: Double, _ z: Double) -> Point {
        Point(x: x, z: z)
    }

    /// Contour 3.0 m by 2.4 m with a 1.2 m by 1.2 m notch removed, carrying one square hole.
    private func lShapedFootprint() throws -> RoomArchitecturalFootprint {
        try Fixtures.footprint(
            [pt(0, 0), pt(3.0, 0), pt(3.0, 1.2), pt(1.8, 1.2), pt(1.8, 2.4), pt(0, 2.4)],
            holes: [(id: "hole.shaft", corners: [pt(0.4, 0.4), pt(1.0, 0.4), pt(1.0, 1.0), pt(0.4, 1.0)])]
        )
    }

    func testSlabKeepsLShapedHoledContourBelowItsTopSurface() throws {
        let footprint = try lShapedFootprint()
        let material = try id("mat.test.finish")
        let slab = RoomArchitecturalSlab(
            id: try id("slab.floor"),
            footprint: footprint,
            elevationMeters: 0.1,
            thicknessMeters: 0.15,
            materialID: material
        )
        let components = try Shell.slab(slab)
        XCTAssertEqual(components.map(\.kind), [.slab])
        XCTAssertEqual(components[0].materialID, material)
        let mesh = components[0].mesh
        Fixtures.assertClosedPrism(mesh, area: Fixtures.expectedArea(footprint), height: 0.15)
        let box = bounds(mesh)
        XCTAssertEqual(box.min.y, -0.05, accuracy: 1e-12)
        XCTAssertEqual(box.max.y, 0.1, accuracy: 1e-12)
        assertVertices(mesh, contain: footprint.polygonCorners, atHeight: 0.1)
        assertVertices(mesh, contain: footprint.holes[0].polygonCorners, atHeight: 0.1)
        // Physical UV0: every top-cap vertex carries its plan position in meters.
        let capCount = footprint.polygonCorners.count + footprint.holes[0].polygonCorners.count
        for index in 0..<capCount {
            XCTAssertEqual(mesh.uv0[index].x, mesh.positions[index].x, accuracy: 1e-12)
            XCTAssertEqual(mesh.uv0[index].y, mesh.positions[index].z, accuracy: 1e-12)
        }
        assertUnitFrames(mesh)
    }

    func testPerimeterSoffitSpansExactBottomAndTopElevations() throws {
        let outer = [pt(0, 0), pt(3.0, 0), pt(3.0, 2.4), pt(0, 2.4)]
        let inner = [pt(0.3, 0.3), pt(2.7, 0.3), pt(2.7, 2.1), pt(0.3, 2.1)]
        let footprint = try Fixtures.footprint(outer, holes: [(id: "hole.void", corners: inner)])
        let soffit = RoomArchitecturalSoffit(
            id: try id("soffit.perimeter"),
            kind: .bulkhead,
            footprint: footprint,
            bottomElevationMeters: 2.1336,
            topElevationMeters: 2.4384,
            materialID: try id("mat.test.finish")
        )
        let components = try Shell.soffit(soffit)
        XCTAssertEqual(components.map(\.kind), [.soffit])
        let mesh = components[0].mesh
        Fixtures.assertClosedPrism(mesh, area: Fixtures.expectedArea(footprint), height: 2.4384 - 2.1336)
        let box = bounds(mesh)
        XCTAssertEqual(box.min.y, 2.1336, accuracy: 1e-12)
        XCTAssertEqual(box.max.y, 2.4384, accuracy: 1e-12)
        assertVertices(mesh, contain: outer, atHeight: 2.1336)
        assertVertices(mesh, contain: outer, atHeight: 2.4384)
        assertVertices(mesh, contain: inner, atHeight: 2.1336)
        assertUnitFrames(mesh)
    }

    func testChaseSectionMatchesFootprintBaseAndHeight() throws {
        let footprint = try Fixtures.footprint([pt(0, 0), pt(0.6096, 0), pt(0.6096, 0.3048), pt(0, 0.3048)])
        let chase = RoomArchitecturalChase(
            id: try id("chase.wet"),
            kind: .wetWall,
            footprint: footprint,
            baseElevationMeters: 0.2,
            heightMeters: 2.4384,
            materialID: try id("mat.test.finish")
        )
        let components = try Shell.chase(chase)
        XCTAssertEqual(components.map(\.kind), [.chase])
        let mesh = components[0].mesh
        Fixtures.assertClosedPrism(mesh, area: 0.6096 * 0.3048, height: 2.4384)
        let box = bounds(mesh)
        XCTAssertEqual(box.min.y, 0.2, accuracy: 1e-12)
        XCTAssertEqual(box.max.y, 0.2 + 2.4384, accuracy: 1e-12)
        XCTAssertEqual(box.max.x - box.min.x, 0.6096, accuracy: 1e-12)
        XCTAssertEqual(box.max.z - box.min.z, 0.3048, accuracy: 1e-12)
    }

    func testFlatDrywallCeilingIsClosedPanelOfDeclaredThicknessAtElevation() throws {
        let footprint = try lShapedFootprint()
        let ceiling = RoomArchitecturalCeiling(
            id: try id("ceiling.drywall"),
            variant: .flatDrywall,
            footprint: footprint,
            elevationMeters: 2.4384,
            gridPitch: nil,
            materialID: try id("mat.test.finish")
        )
        let components = try Shell.ceiling(ceiling)
        XCTAssertEqual(components.map(\.kind), [.drywallPanel])
        XCTAssertTrue(components[0].isClosedSolid)
        XCTAssertEqual(components[0].materialID, ceiling.materialID)
        let thickness = Shell.drywallThicknessMeters
        let mesh = components[0].mesh
        Fixtures.assertClosedPrism(mesh, area: Fixtures.expectedArea(footprint), height: thickness)
        let box = bounds(mesh)
        XCTAssertEqual(box.min.y, 2.4384, accuracy: 1e-12)
        XCTAssertEqual(box.max.y, 2.4384 + thickness, accuracy: 1e-12)
        assertVertices(mesh, contain: footprint.polygonCorners, atHeight: 2.4384)
    }

    func testExposedPlenumIsOpenDownFacingContourWithoutThickness() throws {
        let footprint = try lShapedFootprint()
        let ceiling = RoomArchitecturalCeiling(
            id: try id("ceiling.plenum"),
            variant: .exposedPlenum,
            footprint: footprint,
            elevationMeters: 2.7432,
            gridPitch: nil,
            materialID: try id("mat.test.finish")
        )
        let components = try Shell.ceiling(ceiling)
        XCTAssertEqual(components.map(\.kind), [.exposedPlenum])
        XCTAssertFalse(components[0].isClosedSolid)
        let mesh = components[0].mesh
        let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
        XCTAssertEqual(report.nonManifoldEdgeCount, 0)
        // Six contour edges and four hole edges each border the open face exactly once.
        XCTAssertEqual(report.boundaryEdgeCount, 10)
        XCTAssertEqual(Set(mesh.positions.map(\.y)), [2.7432])
        let triangles = Fixtures.allTriangles(mesh)
        for triangle in triangles {
            XCTAssertEqual(Fixtures.faceNormal(mesh, triangle).y, -1, accuracy: 1e-12)
        }
        XCTAssertEqual(Fixtures.projectedArea(mesh, triangles), Fixtures.expectedArea(footprint), accuracy: 1e-9)
    }

    func testRectangularColumnMatchesWidthDepthAndRotation() throws {
        let theta = Double.pi / 6
        let column = RoomArchitecturalColumn(
            id: try id("column.rect"),
            section: .rectangular(RoomArchitecturalRectangularSection(
                widthMeters: 0.3048,
                depthMeters: 0.1524,
                rotationRadians: theta
            )),
            center: pt(1.0, 2.0),
            baseElevationMeters: 0,
            heightMeters: 2.4384,
            materialID: try id("mat.test.finish")
        )
        let components = try Shell.column(column)
        XCTAssertEqual(components.map(\.kind), [.rectangularColumn])
        let mesh = components[0].mesh
        Fixtures.assertClosedPrism(mesh, area: 0.3048 * 0.1524, height: 2.4384)

        let corners = distinctPlanPoints(mesh, atHeight: 2.4384)
        XCTAssertEqual(corners.count, 4)
        let centerX = corners.map(\.x).reduce(0, +) / 4
        let centerZ = corners.map(\.y).reduce(0, +) / 4
        XCTAssertEqual(centerX, 1.0, accuracy: 1e-12)
        XCTAssertEqual(centerZ, 2.0, accuracy: 1e-12)

        // The width axis follows the schema's rotation convention, local X maps to (cos θ, 0, -sin θ).
        var widthEdges = 0
        var depthEdges = 0
        for index in corners.indices {
            let edge = corners[(index + 1) % 4] - corners[index]
            let length = Fixtures.length2(edge)
            if abs(length - 0.3048) < 1e-12 {
                widthEdges += 1
                let direction = edge / length
                XCTAssertEqual(abs(direction.x * cos(theta) - direction.y * sin(theta)), 1, accuracy: 1e-12)
            } else {
                XCTAssertEqual(length, 0.1524, accuracy: 1e-12)
                depthEdges += 1
            }
        }
        XCTAssertEqual(widthEdges, 2)
        XCTAssertEqual(depthEdges, 2)
    }

    func testRoundColumnMatchesDiameterAndClosedFacetedSection() throws {
        let diameter = 0.3048
        let column = RoomArchitecturalColumn(
            id: try id("column.round"),
            section: .round(RoomArchitecturalRoundSection(diameterMeters: diameter)),
            center: pt(1.0, 2.0),
            baseElevationMeters: 0,
            heightMeters: 2.4384,
            materialID: try id("mat.test.finish")
        )
        let components = try Shell.column(column)
        XCTAssertEqual(components.map(\.kind), [.roundColumn])
        let mesh = components[0].mesh
        let segments = Shell.roundColumnSegments
        XCTAssertEqual(segments % 4, 0)
        let count = Double(segments)
        let radius = diameter / 2
        // A regular N-gon inscribed in the circle has area (N/2) r² sin(2π/N).
        let polygonArea = count / 2 * radius * radius * sin(2 * Double.pi / count)
        Fixtures.assertClosedPrism(mesh, area: polygonArea, height: 2.4384)
        let box = bounds(mesh)
        XCTAssertEqual(box.max.x - box.min.x, diameter, accuracy: 1e-12)
        XCTAssertEqual(box.max.z - box.min.z, diameter, accuracy: 1e-12)
        XCTAssertEqual((box.max.x + box.min.x) / 2, 1.0, accuracy: 1e-12)
        XCTAssertEqual((box.max.z + box.min.z) / 2, 2.0, accuracy: 1e-12)
        assertUnitFrames(mesh)
    }

    func testZeroWidthColumnIsDegenerateWhileTinyPositiveWidthSucceeds() throws {
        let material = try id("mat.test.finish")
        let columnID = try id("column.edge")
        func column(width: Double) -> RoomArchitecturalColumn {
            RoomArchitecturalColumn(
                id: columnID,
                section: .rectangular(RoomArchitecturalRectangularSection(
                    widthMeters: width,
                    depthMeters: 0.1524,
                    rotationRadians: 0
                )),
                center: pt(0, 0),
                baseElevationMeters: 0,
                heightMeters: 2.4384,
                materialID: material
            )
        }
        assertShellError({ try Shell.column(column(width: 0)) }, isDegenerate)
        let tiny = try Shell.column(column(width: 1e-6))
        XCTAssertEqual(tiny.count, 1)
        XCTAssertTrue(RoomNeutralMeshValidator.closedSolidReport(tiny[0].mesh).isClosedManifold)
    }

    func testNonFiniteElevationFailsBeforeAnyComponentIsReturned() throws {
        let ceiling = RoomArchitecturalCeiling(
            id: try id("ceiling.bad"),
            variant: .flatDrywall,
            footprint: try lShapedFootprint(),
            elevationMeters: .nan,
            gridPitch: nil,
            materialID: try id("mat.test.finish")
        )
        assertShellError({ try Shell.ceiling(ceiling) }, isNonFinite)
    }

    func testSoffitWithInvertedElevationsIsDegenerate() throws {
        let soffit = RoomArchitecturalSoffit(
            id: try id("soffit.inverted"),
            kind: .loweredSoffit,
            footprint: try Fixtures.footprint([pt(0, 0), pt(1, 0), pt(1, 1), pt(0, 1)]),
            bottomElevationMeters: 2.4384,
            topElevationMeters: 2.1336,
            materialID: try id("mat.test.finish")
        )
        assertShellError({ try Shell.soffit(soffit) }, isDegenerate)
    }

    func testFailedRegenerationLeavesThePriorValidOutputUnchanged() throws {
        let material = try id("mat.test.finish")
        let valid = RoomArchitecturalCeiling(
            id: try id("ceiling.stable"),
            variant: .flatDrywall,
            footprint: try lShapedFootprint(),
            elevationMeters: 2.4384,
            gridPitch: nil,
            materialID: material
        )
        let before = try Shell.ceiling(valid).map { $0.mesh.digest }
        let broken = RoomArchitecturalCeiling(
            id: valid.id,
            variant: .flatDrywall,
            footprint: valid.footprint,
            elevationMeters: .nan,
            gridPitch: nil,
            materialID: material
        )
        XCTAssertThrowsError(try Shell.ceiling(broken))
        let after = try Shell.ceiling(valid).map { $0.mesh.digest }
        XCTAssertEqual(before, after)
    }

    func testAngledConcaveContourWithHoleExtrudesExactlyInEveryExtrudedFamily() throws {
        let footprint = try angledFootprint()
        let material = try id("mat.test.finish")
        let slab = RoomArchitecturalSlab(
            id: try id("slab.angled"),
            footprint: footprint,
            elevationMeters: 0.1,
            thicknessMeters: 0.15,
            materialID: material
        )
        assertExtrudedFootprint(try Shell.slab(slab), kind: .slab, footprint: footprint, bottom: -0.05, height: 0.15)

        let soffit = RoomArchitecturalSoffit(
            id: try id("soffit.angled"),
            kind: .loweredSoffit,
            footprint: footprint,
            bottomElevationMeters: 2.1336,
            topElevationMeters: 2.4384,
            materialID: material
        )
        assertExtrudedFootprint(try Shell.soffit(soffit), kind: .soffit, footprint: footprint, bottom: 2.1336, height: 0.3048)

        let chase = RoomArchitecturalChase(
            id: try id("chase.angled"),
            kind: .plumbing,
            footprint: footprint,
            baseElevationMeters: 0.2,
            heightMeters: 2.4384,
            materialID: material
        )
        assertExtrudedFootprint(try Shell.chase(chase), kind: .chase, footprint: footprint, bottom: 0.2, height: 2.4384)

        let drywall = RoomArchitecturalCeiling(
            id: try id("ceiling.angled"),
            variant: .flatDrywall,
            footprint: footprint,
            elevationMeters: 2.4384,
            gridPitch: nil,
            materialID: material
        )
        assertExtrudedFootprint(
            try Shell.ceiling(drywall),
            kind: .drywallPanel,
            footprint: footprint,
            bottom: 2.4384,
            height: Shell.drywallThicknessMeters
        )

        let plenum = RoomArchitecturalCeiling(
            id: try id("ceiling.angled.plenum"),
            variant: .exposedPlenum,
            footprint: footprint,
            elevationMeters: 2.7432,
            gridPitch: nil,
            materialID: material
        )
        let open = try Shell.ceiling(plenum)
        XCTAssertEqual(open.map(\.kind), [.exposedPlenum])
        let openTriangles = Fixtures.allTriangles(open[0].mesh)
        XCTAssertEqual(
            Fixtures.projectedArea(open[0].mesh, openTriangles),
            Fixtures.expectedArea(footprint),
            accuracy: 1e-9
        )
        XCTAssertEqual(RoomNeutralMeshValidator.closedSolidReport(open[0].mesh).boundaryEdgeCount, 8)
    }

    func testPharmacySceneComponentsAreClosedOrderedAndDeterministic() throws {
        let scene = try RoomArchitecturalSceneFixtures.pharmacyBay()
        let components = try Shell.components(for: scene)
        let again = try Shell.components(for: scene)
        XCTAssertEqual(components, again)
        // Inventory of the pharmacy bay: one floor slab, one drywall panel, the 2 by 4 ACT bay, one bulkhead,
        // two columns, one chase, and cove runs. The ACT bay has 8 full modules and 8 margin strips, so 16 tiles.
        // Five main lines by four bands and five cross lines by four bands each carry a flange and a web.
        let counts = Dictionary(grouping: components) { $0.kind }.mapValues(\.count)
        XCTAssertEqual(counts[.slab], 1)
        XCTAssertEqual(counts[.drywallPanel], 1)
        XCTAssertEqual(counts[.actTile], 16)
        XCTAssertEqual(counts[.actMainTee], 40)
        XCTAssertEqual(counts[.actCrossTee], 40)
        XCTAssertEqual(counts[.soffit], 1)
        XCTAssertEqual(counts[.rectangularColumn], 1)
        XCTAssertEqual(counts[.roundColumn], 1)
        XCTAssertEqual(counts[.chase], 1)
        XCTAssertNotNil(counts[.coveBase])
        XCTAssertNil(counts[.exposedPlenum])
        let ranks = components.map { familyRank($0.kind) }
        XCTAssertEqual(ranks, ranks.sorted())
        assertClosed(components)
        for component in components {
            assertUnitFrames(component.mesh)
            XCTAssertEqual(component.mesh.submeshes.reduce(0) { $0 + $1.indexCount }, component.mesh.indices.count)
        }
    }

    /// Concave contour with a slanted triangular hole. No edge is axis-aligned, and the reflex vertex
    /// sits at (1.8, 0.6).
    private func angledFootprint() throws -> RoomArchitecturalFootprint {
        try Fixtures.footprint(
            [pt(0, 0), pt(3.0, 0), pt(3.6, 1.2), pt(1.8, 0.6), pt(0, 2.4)],
            holes: [(id: "hole.angled", corners: [pt(0.6, 0.4), pt(1.2, 0.4), pt(0.9, 0.9)])]
        )
    }

    /// A closed prism over `footprint`: exact area and height, both contour and hole corners at both
    /// faces, and unit frames at every vertex.
    private func assertExtrudedFootprint(
        _ components: [RoomArchitecturalShellComponent],
        kind: RoomArchitecturalShellComponentKind,
        footprint: RoomArchitecturalFootprint,
        bottom: Double,
        height: Double,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(components.map(\.kind), [kind], file: file, line: line)
        guard let mesh = components.first?.mesh else {
            return
        }
        Fixtures.assertClosedPrism(mesh, area: Fixtures.expectedArea(footprint), height: height)
        let box = bounds(mesh)
        XCTAssertEqual(box.min.y, bottom, accuracy: 1e-12, file: file, line: line)
        XCTAssertEqual(box.max.y, bottom + height, accuracy: 1e-12, file: file, line: line)
        assertVertices(mesh, contain: footprint.polygonCorners, atHeight: bottom, file: file, line: line)
        assertVertices(mesh, contain: footprint.polygonCorners, atHeight: bottom + height, file: file, line: line)
        for hole in footprint.holes {
            assertVertices(mesh, contain: hole.polygonCorners, atHeight: bottom, file: file, line: line)
            assertVertices(mesh, contain: hole.polygonCorners, atHeight: bottom + height, file: file, line: line)
        }
        assertUnitFrames(mesh, file: file, line: line)
    }

    // MARK: Helpers

    private func familyRank(_ kind: RoomArchitecturalShellComponentKind) -> Int {
        switch kind {
        case .slab: return 0
        case .drywallPanel, .exposedPlenum, .actTile, .actMainTee, .actCrossTee: return 1
        case .soffit: return 2
        case .rectangularColumn, .roundColumn: return 3
        case .chase: return 4
        case .coveBase: return 5
        }
    }

    private func bounds(_ mesh: RoomNeutralMesh) -> (min: SIMD3<Double>, max: SIMD3<Double>) {
        var lower = mesh.positions[0]
        var upper = mesh.positions[0]
        for position in mesh.positions {
            lower = pointwiseMin(lower, position)
            upper = pointwiseMax(upper, position)
        }
        return (lower, upper)
    }

    private func distinctPlanPoints(_ mesh: RoomNeutralMesh, atHeight y: Double) -> [SIMD2<Double>] {
        var result: [SIMD2<Double>] = []
        for position in mesh.positions where abs(position.y - y) < 1e-12 {
            let point = SIMD2(position.x, position.z)
            if !result.contains(where: { Fixtures.length2($0 - point) < 1e-12 }) {
                result.append(point)
            }
        }
        return result
    }

    private func assertVertices(
        _ mesh: RoomNeutralMesh,
        contain corners: [Point],
        atHeight y: Double,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        for corner in corners {
            let found = mesh.positions.contains {
                abs($0.x - corner.x) < 1e-12 && abs($0.z - corner.z) < 1e-12 && abs($0.y - y) < 1e-12
            }
            XCTAssertTrue(found, "missing corner (\(corner.x), \(corner.z)) at y=\(y)", file: file, line: line)
        }
    }

    private func assertUnitFrames(_ mesh: RoomNeutralMesh, file: StaticString = #filePath, line: UInt = #line) {
        for index in mesh.positions.indices {
            let normal = mesh.normals[index]
            let tangent = mesh.tangents[index]
            let direction = SIMD3(tangent.x, tangent.y, tangent.z)
            XCTAssertEqual(Fixtures.length(normal), 1, accuracy: 1e-12, file: file, line: line)
            XCTAssertEqual(Fixtures.length(direction), 1, accuracy: 1e-12, file: file, line: line)
            XCTAssertEqual(Fixtures.dot(normal, direction), 0, accuracy: 1e-12, file: file, line: line)
            XCTAssertEqual(abs(tangent.w), 1, file: file, line: line)
        }
    }

    private func assertClosed(
        _ components: [RoomArchitecturalShellComponent],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        for component in components where component.isClosedSolid {
            let report = RoomNeutralMeshValidator.closedSolidReport(component.mesh)
            XCTAssertTrue(report.isClosedManifold, "\(component.mesh.name) is not a closed manifold", file: file, line: line)
            XCTAssertTrue(report.isOutwardOriented, "\(component.mesh.name) is inward or inconsistent", file: file, line: line)
            XCTAssertGreaterThan(report.signedVolume, 0, file: file, line: line)
        }
    }

    private func assertShellError(
        _ expression: () throws -> [RoomArchitecturalShellComponent],
        _ check: (RoomNeutralMeshError) -> Bool,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertThrowsError(try expression(), file: file, line: line) { error in
            guard let typed = error as? RoomNeutralMeshError else {
                XCTFail("untyped error: \(error)", file: file, line: line)
                return
            }
            XCTAssertTrue(check(typed), "unexpected error: \(typed)", file: file, line: line)
        }
    }

    private func isDegenerate(_ error: RoomNeutralMeshError) -> Bool {
        if case .degenerateGeometry = error { return true }
        return false
    }

    private func isNonFinite(_ error: RoomNeutralMeshError) -> Bool {
        if case .nonFiniteValue = error { return true }
        return false
    }
}
