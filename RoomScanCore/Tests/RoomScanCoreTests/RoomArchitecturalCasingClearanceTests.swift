import Foundation
import XCTest
@testable import RoomScanCore

/// Casing beside an adjacent portal. Casing never occupies another declared opening's clear volume.
/// Casing that only touches a sibling's clear boundary, or clears it, keeps its full box.
final class RoomArchitecturalCasingClearanceTests: XCTestCase {
    private typealias Scenes = RoomArchitecturalSceneFixtures

    /// Half of the 6 in wall, in meters.
    private let halfThickness = 0.0762
    /// Casing reaches this far from the centerline: half the wall plus the 3/4 in projection.
    private let casingReach = 0.0762 + RoomOpeningProfile.casingProjectionMeters

    func testCasingAtASharedJambStaysOutOfTheAdjacentPortal() throws {
        let scene = try wallScene([
            try portal("portal.a", offset: 12, width: 36, casing: 3.5),
            try portal("portal.b", offset: 48, width: 36, casing: 0)
        ])
        let casing = try casingMeshes("portal.a", in: scene)
        XCTAssertEqual(casing.count, 4, "casing-left, two casing-right slivers beyond the wall faces, and casing-head")
        for piece in casing {
            let report = RoomNeutralMeshValidator.closedSolidReport(piece.mesh)
            XCTAssertTrue(report.isClosedManifold && report.isOutwardOriented, "clipped casing must stay a closed solid")
        }
        // The second portal's clear volume spans 48 to 84 in, through the wall, from the floor to 84 in.
        for u in stride(from: 48.5, through: 83.5, by: 5) {
            for v in [-0.05, -0.02, 0.0, 0.02, 0.05] {
                for h in [1.0, 20.0, 40.0, 60.0, 83.0] {
                    let point = SIMD3(try Scenes.inches(u), try Scenes.inches(h), v)
                    XCTAssertEqual(occupied(point, in: casing), false, "casing enters the adjacent portal at \(point)")
                }
            }
        }
        // The part of the casing that projects past the wall faces stays on the shared jamb.
        XCTAssertEqual(occupied(SIMD3(try Scenes.inches(49), try Scenes.inches(40), halfThickness + 0.004), in: casing), true)
        XCTAssertEqual(occupied(SIMD3(try Scenes.inches(50), try Scenes.inches(40), -(halfThickness + 0.004)), in: casing), true)
        // The casing on the far side of the first portal is unchanged.
        XCTAssertEqual(occupied(SIMD3(try Scenes.inches(10), try Scenes.inches(40), 0), in: casing), true)
    }

    func testCasingTouchingAnAdjacentClearBoundaryKeepsItsFullBox() throws {
        let scene = try wallScene([
            try portal("portal.a", offset: 12, width: 36, casing: 3.5),
            try portal("portal.c", offset: 51.5, width: 32.5, casing: 0)
        ])
        let casing = try casingMeshes("portal.a", in: scene)
        XCTAssertEqual(casing.count, 3)
        let right = try bounds(casingMesh(named: "casing-right", "portal.a", in: scene))
        XCTAssertEqual(right.min.x, try Scenes.inches(48), accuracy: 1e-12)
        XCTAssertEqual(right.max.x, try Scenes.inches(51.5), accuracy: 1e-12)
        XCTAssertEqual(right.max.z, casingReach, accuracy: 1e-12)
        XCTAssertEqual(occupied(SIMD3(try Scenes.inches(50), try Scenes.inches(40), 0), in: casing), true)
    }

    func testHighSillNeighborClipsCasingOnlyWhereItsClearVolumeIsOccupied() throws {
        let scene = try wallScene([
            try portal("portal.a", offset: 12, width: 36, casing: 3.5),
            try portal("portal.b", offset: 48, width: 36, sill: 36, casing: 0)
        ])
        let casing = try casingMeshes("portal.a", in: scene)
        // Below the neighbor's sill the casing is whole.
        XCTAssertEqual(occupied(SIMD3(try Scenes.inches(49), try Scenes.inches(20), 0), in: casing), true)
        // Above the sill, inside the neighbor's clear volume, there is no casing.
        XCTAssertEqual(occupied(SIMD3(try Scenes.inches(49), try Scenes.inches(40), 0), in: casing), false)
        XCTAssertEqual(occupied(SIMD3(try Scenes.inches(50), try Scenes.inches(60), 0), in: casing), false)
        // The projecting part past the wall face stays.
        XCTAssertEqual(occupied(SIMD3(try Scenes.inches(49), try Scenes.inches(40), halfThickness + 0.004), in: casing), true)
    }

    /// Casing that reaches a 90 degree miter is cut back to the resolved face of its wall. The part past the
    /// miter lies inside the neighboring wall, so it is removed, and the part on this wall's side stays.
    func testCasingAtACornerStopsAtTheResolvedMiterFace() throws {
        let scene = try Scenes.makeScene(
            floorNodes: [
                try Scenes.node("node.origin", 0, 0),
                try Scenes.node("node.east", 96, 0),
                try Scenes.node("node.north", 0, 96)
            ],
            walls: [
                try Scenes.wall("wall.east", from: "node.origin", to: "node.east"),
                try Scenes.wall("wall.north", from: "node.origin", to: "node.north")
            ],
            wallOpenings: [try portal("portal.corner", offset: 3.5, width: 36, casing: 3.5, host: "wall.east")]
        )
        let casing = try casingMeshes("portal.corner", in: scene)
        XCTAssertFalse(casing.isEmpty)
        // The miter runs from (-3, -3) to (3, 3) in, so points with z above x lie past it.
        XCTAssertEqual(occupied(SIMD3(try Scenes.inches(0.5), try Scenes.inches(40), try Scenes.inches(3.3)), in: casing), false)
        XCTAssertEqual(occupied(SIMD3(try Scenes.inches(3.4), try Scenes.inches(40), try Scenes.inches(3.3)), in: casing), true)
        XCTAssertEqual(occupied(SIMD3(try Scenes.inches(0.5), try Scenes.inches(40), try Scenes.inches(-3.3)), in: casing), true)
    }

    // MARK: - Scenes and probes

    private func wallScene(_ openings: [RoomWallOpening]) throws -> RoomArchitecturalScene {
        try Scenes.makeScene(
            floorNodes: [try Scenes.node("node.a", 0, 0), try Scenes.node("node.b", 96, 0)],
            walls: [try Scenes.wall("wall.shared", from: "node.a", to: "node.b")],
            wallOpenings: openings
        )
    }

    /// A casing portal on `wall.shared`, with its width in inches, and a casing width in inches.
    private func portal(
        _ name: String,
        offset: Double,
        width: Double,
        sill: Double = 0,
        casing: Double,
        host: String = "wall.shared"
    ) throws -> RoomWallOpening {
        try Scenes.opening(
            name,
            host: host,
            offsetInches: offset,
            widthInches: width,
            sillInches: sill,
            headInches: 84,
            kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: try Scenes.inches(casing)))
        )
    }

    private func casingMeshes(_ openingName: String, in scene: RoomArchitecturalScene) throws -> [(name: String, mesh: RoomNeutralMesh)] {
        let opening = try XCTUnwrap(scene.wallOpenings.first { $0.id.rawValue == openingName })
        return try RoomOpeningAssemblies.assembly(for: opening, in: scene).components(of: .casing).map {
            (name: $0.mesh.name, mesh: $0.mesh)
        }
    }

    private func casingMesh(named member: String, _ openingName: String, in scene: RoomArchitecturalScene) throws -> RoomNeutralMesh {
        let meshes = try casingMeshes(openingName, in: scene)
        return try XCTUnwrap(meshes.first { $0.name.hasSuffix(member) }?.mesh)
    }

    /// True when any casing solid contains the point. Fails the test when a probe is undecided.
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
