import Foundation
import XCTest
@testable import RoomScanCore

/// ACT grid oracles: exact module pitch, full-module-only placement, hole and notch exclusion,
/// distinct tile and T-bar components, and physical UV0 on every tile.
final class RoomArchitecturalACTCeilingTests: XCTestCase {
    private typealias Shell = RoomArchitecturalShellMeshes
    private typealias Fixtures = NeutralPolygonFixtures
    private typealias Point = RoomArchitecturalPlanPoint

    private let elevation = 2.7432
    /// 5/8 in tile thickness.
    private let tileThickness = 0.015875
    /// 15/16 in flange width, 1/8 in flange height, 1/8 in web thickness, 1 1/2 in web height.
    private let flangeWidth = 0.0238125
    private let flangeHeight = 0.003175
    private let webThickness = 0.003175
    private let teeHeight = 0.0381

    private func id(_ raw: String) throws -> RoomArchitecturalIdentifier {
        try Fixtures.identifier(raw)
    }

    private func pt(_ x: Double, _ z: Double) -> Point {
        Point(x: x, z: z)
    }

    private func rectangle(_ width: Double, _ depth: Double) -> [Point] {
        [pt(0, 0), pt(width, 0), pt(width, depth), pt(0, depth)]
    }

    private func ceiling(
        variant: RoomArchitecturalCeilingVariant,
        pitch: RoomArchitecturalCeilingGridPitch?,
        outer: [Point],
        holes: [(id: String, corners: [Point])] = []
    ) throws -> RoomArchitecturalCeiling {
        RoomArchitecturalCeiling(
            id: try id("ceiling.act"),
            variant: variant,
            footprint: try Fixtures.footprint(outer, holes: holes),
            elevationMeters: elevation,
            gridPitch: pitch,
            materialID: try id("mat.test.finish")
        )
    }

    private func ofKind(
        _ components: [RoomArchitecturalShellComponent],
        _ kind: RoomArchitecturalShellComponentKind
    ) -> [RoomArchitecturalShellComponent] {
        components.filter { $0.kind == kind }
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

    /// Distinct values in ascending order, merging values within a nanometer.
    private func distinct(_ values: [Double]) -> [Double] {
        var result: [Double] = []
        for value in values.sorted() where result.last.map({ abs($0 - value) > 1e-9 }) ?? true {
            result.append(value)
        }
        return result
    }

    /// Plan corners of the top face: every vertex sitting at the component's maximum height.
    private func topCorners(_ component: RoomArchitecturalShellComponent) -> [Point] {
        let mesh = component.mesh
        let top = mesh.positions.map(\.y).max() ?? 0
        return mesh.positions.filter { $0.y == top }.map { pt(Double($0.x), Double($0.z)) }
    }

    func testTwoByFourCeilingEmitsExactPitchTilesAndTBarsFromFullModules() throws {
        // 2.4384 m by 3.048 m holds 4 by 2 full modules of 0.6096 m by 1.2192 m, centered in the outline.
        let material = try id("mat.test.finish")
        let all = try Shell.ceiling(ceiling(variant: .actTwoByFour, pitch: .twoByFour, outer: rectangle(2.4384, 3.048)))
        let tiles = ofKind(all, .actTile)
        let mains = ofKind(all, .actMainTee)
        let crosses = ofKind(all, .actCrossTee)
        XCTAssertEqual(tiles.count, 8)
        XCTAssertEqual(mains.count, 10)
        XCTAssertEqual(crosses.count, 12)
        XCTAssertEqual(all.count, 30)

        for tile in tiles {
            let box = bounds(tile.mesh)
            XCTAssertEqual(box.max.x - box.min.x, 0.6096, accuracy: 1e-12)
            XCTAssertEqual(box.max.z - box.min.z, 1.2192, accuracy: 1e-12)
            XCTAssertEqual(box.min.y, elevation, accuracy: 1e-12)
            XCTAssertEqual(box.max.y, elevation + tileThickness, accuracy: 1e-12)
            Fixtures.assertClosedPrism(tile.mesh, area: 0.6096 * 1.2192, height: tileThickness)
            XCTAssertEqual(tile.materialID, material)
            XCTAssertEqual(Set(tile.mesh.submeshes.map(\.materialSlot)), [0])
            let corners = topCorners(tile)
            let u = corners.map(\.x)
            let v = corners.map(\.z)
            XCTAssertEqual(u.max()! - u.min()!, 0.6096, accuracy: 1e-12)
            XCTAssertEqual(v.max()! - v.min()!, 1.2192, accuracy: 1e-12)
        }

        for tee in mains {
            let box = bounds(tee.mesh)
            XCTAssertEqual(box.max.z - box.min.z, 1.2192, accuracy: 1e-12)
            XCTAssertEqual(box.max.x - box.min.x, flangeWidth, accuracy: 1e-12)
            XCTAssertEqual(box.max.y - box.min.y, teeHeight, accuracy: 1e-12)
            Fixtures.assertClosedPrism(tee.mesh, area: teeArea, height: 1.2192)
            XCTAssertNil(tee.materialID)
            XCTAssertEqual(Set(tee.mesh.submeshes.map(\.materialSlot)), [1])
        }

        for tee in crosses {
            let box = bounds(tee.mesh)
            XCTAssertEqual(box.max.x - box.min.x, 0.6096, accuracy: 1e-12)
            XCTAssertEqual(box.max.z - box.min.z, flangeWidth, accuracy: 1e-12)
            XCTAssertEqual(box.max.y - box.min.y, teeHeight, accuracy: 1e-12)
            Fixtures.assertClosedPrism(tee.mesh, area: teeArea, height: 0.6096)
            XCTAssertNil(tee.materialID)
        }

        // Module edges sit on one lattice: four X columns and two Z rows, centered in the outline.
        let minX = distinct(tiles.map { bounds($0.mesh).min.x })
        XCTAssertEqual(minX.count, 4)
        XCTAssertEqual(minX[0], 0, accuracy: 1e-12)
        for (lower, upper) in zip(minX, minX.dropFirst()) {
            XCTAssertEqual(upper - lower, 0.6096, accuracy: 1e-12)
        }
        let minZ = distinct(tiles.map { bounds($0.mesh).min.z })
        XCTAssertEqual(minZ.count, 2)
        XCTAssertEqual(minZ[0], 0.3048, accuracy: 1e-12)
        XCTAssertEqual(minZ[1] - minZ[0], 1.2192, accuracy: 1e-12)
    }

    func testTwoByTwoCeilingUsesSquareModulesAndMatchingTeeCounts() throws {
        // 1.2192 m square holds 2 by 2 modules of 0.6096 m.
        let all = try Shell.ceiling(ceiling(variant: .actTwoByTwo, pitch: .twoByTwo, outer: rectangle(1.2192, 1.2192)))
        let tiles = ofKind(all, .actTile)
        XCTAssertEqual(tiles.count, 4)
        XCTAssertEqual(ofKind(all, .actMainTee).count, 6)
        XCTAssertEqual(ofKind(all, .actCrossTee).count, 6)
        for tile in tiles {
            let box = bounds(tile.mesh)
            XCTAssertEqual(box.max.x - box.min.x, 0.6096, accuracy: 1e-12)
            XCTAssertEqual(box.max.z - box.min.z, 0.6096, accuracy: 1e-12)
            Fixtures.assertClosedPrism(tile.mesh, area: 0.6096 * 0.6096, height: tileThickness)
        }
        for tee in ofKind(all, .actMainTee) {
            let box = bounds(tee.mesh)
            XCTAssertEqual(box.max.z - box.min.z, 0.6096, accuracy: 1e-12)
        }
        for tee in ofKind(all, .actCrossTee) {
            let box = bounds(tee.mesh)
            XCTAssertEqual(box.max.x - box.min.x, 0.6096, accuracy: 1e-12)
        }
    }

    func testModulesOverlappingAHoleAreOmittedAndNeverOverlapIt() throws {
        let hole = (id: "hole.shaft", corners: [pt(0.9, 1.2), pt(1.5, 1.2), pt(1.5, 1.8), pt(0.9, 1.8)])
        let all = try Shell.ceiling(ceiling(
            variant: .actTwoByFour,
            pitch: .twoByFour,
            outer: rectangle(2.4384, 3.048),
            holes: [hole]
        ))
        let tiles = ofKind(all, .actTile)
        XCTAssertEqual(tiles.count, 4)
        XCTAssertEqual(distinct(tiles.map { bounds($0.mesh).min.x }).map { round($0 * 1e4) / 1e4 }, [0, 1.8288])
        XCTAssertEqual(ofKind(all, .actMainTee).count, 8)
        XCTAssertEqual(ofKind(all, .actCrossTee).count, 6)
        for tile in tiles {
            let box = bounds(tile.mesh)
            let overlapsHole = box.min.x < 1.5 - 1e-9 && box.max.x > 0.9 + 1e-9
                && box.min.z < 1.8 - 1e-9 && box.max.z > 1.2 + 1e-9
            XCTAssertFalse(overlapsHole)
        }
    }

    func testNotchedLShapedOutlineKeepsOnlyModulesInsideIt() throws {
        let outline = [pt(0, 0), pt(2.4384, 0), pt(2.4384, 1.8288), pt(1.2192, 1.8288), pt(1.2192, 3.048), pt(0, 3.048)]
        let tiles = ofKind(try Shell.ceiling(ceiling(variant: .actTwoByFour, pitch: .twoByFour, outer: outline)), .actTile)
        // The bottom row keeps four modules. The top row keeps the two left modules, which clear the notch.
        XCTAssertEqual(tiles.count, 6)
        for tile in tiles {
            let box = bounds(tile.mesh)
            let inNotch = box.min.x < 2.4384 - 1e-9 && box.max.x > 1.2192 + 1e-9
                && box.min.z < 3.048 - 1e-9 && box.max.z > 1.8288 + 1e-9
            XCTAssertFalse(inNotch)
        }
    }

    func testAngledOutlineKeepsEveryTileInsideTheSlantedContour() throws {
        let outline = [pt(0, 0), pt(2.4, 0), pt(3.0, 1.8), pt(0.6, 1.8)]
        let tiles = ofKind(try Shell.ceiling(ceiling(variant: .actTwoByFour, pitch: .twoByFour, outer: outline)), .actTile)
        XCTAssertFalse(tiles.isEmpty)
        for tile in tiles {
            for corner in topCorners(tile) {
                XCTAssertTrue(Fixtures.contains(corner, in: outline), "tile corner outside the slanted contour")
            }
        }
    }

    func testFootprintSmallerThanOneModuleEmitsNoGridComponents() throws {
        let all = try Shell.ceiling(ceiling(variant: .actTwoByTwo, pitch: .twoByTwo, outer: rectangle(0.3, 0.3)))
        XCTAssertTrue(all.isEmpty)
    }

    func testCeilingWithMissingOrMismatchedGridPitchFails() throws {
        let outline = rectangle(2.4384, 3.048)
        assertShellError({ try Shell.ceiling(try self.ceiling(variant: .actTwoByFour, pitch: nil, outer: outline)) }, isInvalidMesh)
        assertShellError({
            try Shell.ceiling(try self.ceiling(variant: .actTwoByFour, pitch: .twoByTwo, outer: outline))
        }, isInvalidMesh)
        assertShellError({
            try Shell.ceiling(try self.ceiling(variant: .flatDrywall, pitch: .twoByFour, outer: outline))
        }, isInvalidMesh)
    }

    func testOversizedCeilingFailsWithLimitBeforeBuildingModules() throws {
        let outline = rectangle(100, 100)
        assertShellError({
            try Shell.ceiling(try self.ceiling(variant: .actTwoByTwo, pitch: .twoByTwo, outer: outline))
        }, isLimitExceeded)
    }

    private var teeArea: Double {
        flangeWidth * flangeHeight + webThickness * (teeHeight - flangeHeight)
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

    private func isInvalidMesh(_ error: RoomNeutralMeshError) -> Bool {
        if case .invalidMesh = error { return true }
        return false
    }

    private func isLimitExceeded(_ error: RoomNeutralMeshError) -> Bool {
        if case .limitExceeded = error { return true }
        return false
    }
}
