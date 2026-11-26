import Foundation
import XCTest
@testable import RoomScanCore

/// Round-7 M2-B08 casing intrusion. A casing box may not occupy any positive-area part of a sibling's clear volume,
/// however small that part is. Exact touching at the sibling's clear boundary stays valid, and keeps the full box.
final class RoomArchitecturalCasingIntrusionTests: XCTestCase {
    private typealias Scenes = RoomArchitecturalSceneFixtures

    /// The sibling starts 2^-38 m inside the first portal's right casing, which ends at 51.5 in. The overlap is 2^-38 m
    /// times the 6 in wall depth, about 5.5e-13 m^2. The former 1e-12 m^2 cutoff treated that intrusion as contact.
    func testSubMicrometerSiblingIntrusionRemovesTheCasingSliver() throws {
        let edge = try Scenes.inches(51.5)
        let scene = try wallScene([
            try portal("portal.a", offset: 12, width: 36, casing: 3.5),
            try portal(meters: "portal.b", offset: edge - 0x1p-38, widthInches: 32.5)
        ])
        let casing = try casingMeshes("portal.a", in: scene)
        XCTAssertFalse(casing.isEmpty)
        for piece in casing {
            let report = RoomNeutralMeshValidator.closedSolidReport(piece.mesh)
            XCTAssertTrue(report.isClosedManifold && report.isOutwardOriented, "clipped casing must stay a closed solid")
        }
        // The section point lies inside the casing box and inside the sibling's clear volume.
        XCTAssertEqual(occupied(SIMD3(edge - 0x1p-39, 1.0, 0), in: casing), false)
        XCTAssertEqual(occupied(SIMD3(edge - 0x1p-41, 0.5, 0.03), in: casing), false)
        XCTAssertEqual(occupied(SIMD3(edge - 0x1p-38 + 0x1p-44, 1.0, 0), in: casing), false)
        // Left of the sibling's start, inside the casing box, the casing stays.
        XCTAssertEqual(occupied(SIMD3(edge - 0x1p-38 - 0x1p-44, 1.0, 0), in: casing), true)
        XCTAssertEqual(occupied(SIMD3(edge - 0x1p-37, 1.0, 0), in: casing), true)
        // The casing on the far side of the first portal is unchanged.
        XCTAssertEqual(occupied(SIMD3(try Scenes.inches(49), try Scenes.inches(40), 0), in: casing), true)
    }

    /// The sibling's clear boundary is exactly the casing's outer edge. That contact has zero area, so the full box stays.
    func testExactTouchingSiblingKeepsTheCasingBoxWhole() throws {
        let edge = try Scenes.inches(51.5)
        let scene = try wallScene([
            try portal("portal.a", offset: 12, width: 36, casing: 3.5),
            try portal(meters: "portal.b", offset: edge, widthInches: 32.5)
        ])
        let casing = try casingMeshes("portal.a", in: scene)
        let right = try XCTUnwrap(casing.first { $0.name.hasSuffix("casing-right") }).mesh
        let bounds = bounds(right)
        XCTAssertEqual(bounds.max.x, edge, accuracy: 1e-12)
        XCTAssertEqual(occupied(SIMD3(edge - 0x1p-39, 1.0, 0), in: casing), true)
    }

    // MARK: - Scenes and probes

    private func wallScene(_ openings: [RoomWallOpening]) throws -> RoomArchitecturalScene {
        try Scenes.makeScene(
            floorNodes: [try Scenes.node("node.a", 0, 0), try Scenes.node("node.b", 96, 0)],
            walls: [try Scenes.wall("wall.shared", from: "node.a", to: "node.b")],
            wallOpenings: openings
        )
    }

    /// A casing portal on `wall.shared`, with its offset and width in inches.
    private func portal(_ name: String, offset: Double, width: Double, casing: Double) throws -> RoomWallOpening {
        try Scenes.opening(
            name,
            host: "wall.shared",
            offsetInches: offset,
            widthInches: width,
            headInches: 84,
            kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: try Scenes.inches(casing)))
        )
    }

    /// A zero-casing portal on `wall.shared`, with its offset in meters, so its start can sit between inch values.
    private func portal(meters name: String, offset: Double, widthInches: Double) throws -> RoomWallOpening {
        RoomWallOpening(
            id: try Scenes.identifier(name),
            hostWallID: try Scenes.identifier("wall.shared"),
            startOffsetMeters: offset,
            widthMeters: try Scenes.inches(widthInches),
            sillHeightMeters: 0,
            headHeightMeters: try Scenes.inches(84),
            ledgeDepthMeters: 0,
            kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: 0))
        )
    }

    private func casingMeshes(_ openingName: String, in scene: RoomArchitecturalScene) throws -> [(name: String, mesh: RoomNeutralMesh)] {
        let opening = try XCTUnwrap(scene.wallOpenings.first { $0.id.rawValue == openingName })
        return try RoomOpeningAssemblies.assembly(for: opening, in: scene).components(of: .casing).map {
            (name: $0.mesh.name, mesh: $0.mesh)
        }
    }

    /// True when any casing solid contains the point. Reports a failure when a probe is undecided.
    private func occupied(_ point: SIMD3<Double>, in casing: [(name: String, mesh: RoomNeutralMesh)]) -> Bool? {
        var result = false
        for piece in casing {
            guard let inside = RoomWallVolumeProbes.occupancy(point, in: piece.mesh) else {
                XCTFail("undecided probe at \(point)")
                return nil
            }
            result = result || inside
        }
        return result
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
}
