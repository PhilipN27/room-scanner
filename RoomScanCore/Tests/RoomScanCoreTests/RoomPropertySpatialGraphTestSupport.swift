import Foundation
@testable import RoomScanCore

/// Shared fixtures and independent oracles for the multi-room registration contract.
/// Oracles use closed-form rigid-motion arithmetic rather than the production inverse or composition.
enum RoomPropertySpatialGraphTestSupport {
    typealias Fixtures = RoomArchitecturalSceneFixtures
    typealias Point = (x: Double, y: Double, z: Double)

    static let digestPlaceholder = String(repeating: "a", count: 64)
    static let identityValues: [Double] = [
        1, 0, 0, 0,
        0, 1, 0, 0,
        0, 0, 1, 0,
        0, 0, 0, 1,
    ]

    static var identity: RoomTransform4x4 {
        RoomTransform4x4(columnMajorValues: identityValues)
    }

    static func identifier(_ value: String) throws -> RoomArchitecturalIdentifier {
        try RoomArchitecturalIdentifier(validating: value)
    }

    /// Yaw about the vertical axis followed by an x/z translation. Column-major, so
    /// the planar map is (x, z) -> (cos x + sin z, -sin x + cos z).
    static func rigid(yaw: Double, x: Double, z: Double) -> RoomTransform4x4 {
        let cosine = cos(yaw)
        let sine = sin(yaw)
        return RoomTransform4x4(columnMajorValues: [
            cosine, 0, -sine, 0,
            0, 1, 0, 0,
            sine, 0, cosine, 0,
            x, 0, z, 1,
        ])
    }

    static func apply(_ transform: RoomTransform4x4, to point: Point) -> Point {
        let m = transform.columnMajorValues
        return (
            m[0] * point.x + m[4] * point.y + m[8] * point.z + m[12],
            m[1] * point.x + m[5] * point.y + m[9] * point.z + m[13],
            m[2] * point.x + m[6] * point.y + m[10] * point.z + m[14]
        )
    }

    /// Inverse of a rigid transform: transpose the rotation and negate the rotated translation.
    static func inverseRigid(_ transform: RoomTransform4x4) -> RoomTransform4x4 {
        let m = transform.columnMajorValues
        let tx = m[12]
        let ty = m[13]
        let tz = m[14]
        return RoomTransform4x4(columnMajorValues: [
            m[0], m[4], m[8], 0,
            m[1], m[5], m[9], 0,
            m[2], m[6], m[10], 0,
            -(m[0] * tx + m[1] * ty + m[2] * tz),
            -(m[4] * tx + m[5] * ty + m[6] * tz),
            -(m[8] * tx + m[9] * ty + m[10] * tz),
            1,
        ])
    }

    /// A 12 ft by 10 ft room from the production factory with the named openings placed.
    /// Each opening is 36 inches wide, starts 12 inches from its host wall's start node, and is cased.
    static func roomScene(sceneID: String, openings: [(id: String, wall: String)]) throws -> RoomArchitecturalScene {
        var scene = try RoomArchitecturalRoomFactory.scene(
            for: .rectangular(widthInches: 144, depthInches: 120, ceilingHeightInches: 96),
            sceneID: sceneID
        )
        for opening in openings {
            let placed = try Fixtures.opening(
                opening.id,
                host: opening.wall,
                offsetInches: 12,
                widthInches: 36,
                headInches: 84,
                kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: try Fixtures.inches(3)))
            )
            scene = try RoomArchitecturalSceneEditor.setOpening(placed, in: scene)
        }
        return scene
    }

    static func sceneSHA256(_ scene: RoomArchitecturalScene) throws -> String {
        try RoomArchitecturalSceneCodec.sha256(of: scene)
    }
}
