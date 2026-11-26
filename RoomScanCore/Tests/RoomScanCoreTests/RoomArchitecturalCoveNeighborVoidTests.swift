import Foundation
import XCTest
@testable import RoomScanCore

/// Round-7 M2-B08.2. A neighboring portal's clear volume removes the cove of the other wall where that volume reaches
/// the cove band, and only there. The probes sit in wall A's outboard cove band, outside wall B's body, so the cove is
/// the only solid at each probe when no portal is declared.
final class RoomArchitecturalCoveNeighborVoidTests: XCTestCase {
    private typealias Scenes = RoomArchitecturalSceneFixtures

    private let sectionY = 0.0508
    /// On A's outboard cove band (z in -0.0752 to -0.0625) and on A's side of the miter x - 3 + 5.75 z = 0.
    /// Its wall B coordinates are (u, v) = (0.0625, 0.2), inside the portal's footprint (0.03125 to 0.53125, across -0.25 to 0.25).
    private let probe = SIMD3<Double>(2.8025, 0.0508, -0.07)
    /// The same cove band, 0.3 m along from the probe, which lies outside the portal's footprint.
    private let control = SIMD3<Double>(2.5, 0.0508, -0.07)

    func testNeighborPortalClearsTheCoveOnlyWhereItsVolumeReachesTheBand() throws {
        let bare = try scene(openings: [])
        XCTAssertEqual(try occupancy(probe, in: bare, kind: .shell(.coveBase)), true, "the cove is the only solid at the probe")
        XCTAssertEqual(try occupancy(probe, in: bare, kind: .wall), false, "no wall body reaches the probe")

        let portal = try neighborPortal()
        let withPortal = try scene(openings: [portal])
        XCTAssertEqual(try occupancy(probe, in: withPortal, kind: .shell(.coveBase)), false, "the neighbor clear volume clears the cove")
        XCTAssertEqual(try occupancy(control, in: withPortal, kind: .shell(.coveBase)), true, "the cove outside the footprint stays")
        XCTAssertEqual(try occupancy(control, in: bare, kind: .shell(.coveBase)), true)
    }

    /// The portal removes only its own footprint. The same band just before the portal's start edge along B keeps its cove.
    /// That point is (2.9, -0.07) m, with B coordinates (u, v) = (0.004, 0.122), so u is below the 0.03125 m start.
    func testNeighborPortalLeavesTheSameBandBeyondItsStartEdge() throws {
        let withPortal = try scene(openings: [try neighborPortal()])
        let beyond = SIMD3<Double>(2.9, sectionY, -0.07)
        XCTAssertEqual(try occupancy(beyond, in: withPortal, kind: .shell(.coveBase)), true)
    }

    // MARK: - Scenes

    /// A (0, 0) to (3, 0) m, 0.125 m thick, with a 4 in cove. B (3, 0) to (1.5, 2) m, 0.5 m thick, without a cove.
    /// Both are 3 m high and mitered at (3, 0).
    private func scene(openings: [RoomWallOpening]) throws -> RoomArchitecturalScene {
        try RoomWallCornerScenes.scene(
            nodes: [
                try RoomWallCornerScenes.node("node.a", 0, 0),
                try RoomWallCornerScenes.node("node.b", 3, 0),
                try RoomWallCornerScenes.node("node.c", 1.5, 2)
            ],
            walls: [
                try wall("wall.a", from: "node.a", to: "node.b", thickness: 0.125, cove: try Scenes.coveBase()),
                try wall("wall.b", from: "node.b", to: "node.c", thickness: 0.5, cove: nil)
            ],
            openings: openings
        )
    }

    private func wall(
        _ name: String,
        from start: String,
        to end: String,
        thickness: Double,
        cove: RoomArchitecturalCoveBase?
    ) throws -> RoomArchitecturalWall {
        RoomArchitecturalWall(
            id: try Scenes.identifier(name),
            startNodeID: try Scenes.identifier(start),
            endNodeID: try Scenes.identifier(end),
            baseElevationMeters: 0,
            heightMeters: 3,
            thicknessMeters: thickness,
            startJoin: .miter,
            endJoin: .miter,
            leftFaceMaterialID: try Scenes.identifier(Scenes.finishMaterial),
            rightFaceMaterialID: try Scenes.identifier(Scenes.finishMaterial),
            coveBase: cove
        )
    }

    /// A zero-casing floor portal on B, 0.5 m wide and 2 m high, starting 0.03125 m along B from its start node.
    private func neighborPortal() throws -> RoomWallOpening {
        RoomWallOpening(
            id: try Scenes.identifier("portal.b.floor"),
            hostWallID: try Scenes.identifier("wall.b"),
            startOffsetMeters: 0x1p-5,
            widthMeters: 0.5,
            sillHeightMeters: 0,
            headHeightMeters: 2,
            ledgeDepthMeters: 0,
            kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: 0))
        )
    }

    // MARK: - Occupancy

    /// True when any generated mesh of the kind contains the point. Fails the test when a probe is undecided.
    private func occupancy(_ point: SIMD3<Double>, in scene: RoomArchitecturalScene, kind: RoomNeutralSceneMeshKind) throws -> Bool? {
        let output = try RoomNeutralSceneGenerator.generate(scene)
        var result = false
        for entry in output.meshes where entry.kind == kind {
            guard let inside = RoomWallVolumeProbes.occupancy(point, in: entry.mesh) else {
                XCTFail("undecided probe at \(point) in \(entry.mesh.name)")
                return nil
            }
            result = result || inside
        }
        return result
    }
}
