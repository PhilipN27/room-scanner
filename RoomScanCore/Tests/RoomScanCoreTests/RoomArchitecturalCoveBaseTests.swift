import Foundation
import XCTest
@testable import RoomScanCore

/// Cove-base oracles: presence only when declared, exact 0.1016 m height, wall-face placement,
/// opening gaps, and vinyl or wood selection that changes material only.
final class RoomArchitecturalCoveBaseTests: XCTestCase {
    private typealias Shell = RoomArchitecturalShellMeshes
    private typealias Fixtures = NeutralPolygonFixtures
    private typealias Scenes = RoomArchitecturalSceneFixtures

    /// The wall is 96 in (2.4384 m) long and 6 in (0.1524 m) thick, so each face sits 0.0762 m from the centerline.
    private let length = 2.4384
    private let faceOffset = 0.0762
    private let projection = Shell.coveProjectionMeters
    private let height = RoomArchitecturalCoveBase.nominalHeightMeters

    private var door: RoomWallOpeningKind {
        .singleSwingDoor(RoomDoorSpecification(
            frame: .hollowMetal,
            swing: RoomDoorSwing(side: .leftHand, direction: .intoRoom, arcDegrees: 90)
        ))
    }

    private var rxPassThrough: RoomWallOpeningKind {
        .rxPassThrough(RoomRxPassThroughSpecification(role: .pickUp, glazing: .security))
    }

    private func scene(cove: RoomArchitecturalCoveBase?, openings: [RoomWallOpening] = []) throws -> RoomArchitecturalScene {
        try Scenes.makeScene(
            floorNodes: [try Scenes.node("node.a", 0, 0), try Scenes.node("node.b", 96, 0)],
            walls: [try Scenes.wall("wall.cove", from: "node.a", to: "node.b", coveBase: cove)],
            wallOpenings: openings
        )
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

    func testWallWithoutCoveDeclarationEmitsNoCoveComponents() throws {
        XCTAssertTrue(try Shell.components(for: scene(cove: nil)).isEmpty)
    }

    func testDeclaredCoveEmitsOneClosedRunPerFaceAtExactHeight() throws {
        let cove = try Scenes.coveBase(heightInches: 4)
        let all = try Shell.components(for: scene(cove: cove))
        XCTAssertEqual(all.map(\.kind), [.coveBase, .coveBase])
        for component in all {
            XCTAssertTrue(component.isClosedSolid)
            XCTAssertEqual(component.materialID, cove.materialID)
            let box = bounds(component.mesh)
            XCTAssertEqual(box.min.y, 0, accuracy: 0)
            XCTAssertEqual(box.max.y - box.min.y, height, accuracy: 0)
            Fixtures.assertClosedPrism(component.mesh, area: projection * height, height: length)
        }
        // A wall walking along +X has its left face on +Z. The left run comes first, then the right.
        let left = bounds(all[0].mesh)
        let right = bounds(all[1].mesh)
        XCTAssertEqual(left.min.z, faceOffset, accuracy: 1e-12)
        XCTAssertEqual(left.max.z, faceOffset + projection, accuracy: 1e-12)
        XCTAssertEqual(right.min.z, -faceOffset - projection, accuracy: 1e-12)
        XCTAssertEqual(right.max.z, -faceOffset, accuracy: 1e-12)
        XCTAssertEqual(left.max.x - left.min.x, length, accuracy: 1e-12)
    }

    func testVinylAndWoodSelectionChangesOnlyTheMaterialAssignment() throws {
        let vinyl = RoomArchitecturalCoveBase(
            kind: .vinyl,
            heightMeters: height,
            materialID: try RoomArchitecturalIdentifier(validating: "mat.test.cove")
        )
        let wood = RoomArchitecturalCoveBase(
            kind: .wood,
            heightMeters: height,
            materialID: try RoomArchitecturalIdentifier(validating: "mat.test.metal")
        )
        let vinylParts = try Shell.components(for: scene(cove: vinyl))
        let woodParts = try Shell.components(for: scene(cove: wood))
        XCTAssertEqual(vinylParts.count, woodParts.count)
        for (vinylPart, woodPart) in zip(vinylParts, woodParts) {
            XCTAssertEqual(vinylPart.mesh.positions, woodPart.mesh.positions)
            XCTAssertEqual(vinylPart.mesh.normals, woodPart.mesh.normals)
            XCTAssertEqual(vinylPart.mesh.uv0, woodPart.mesh.uv0)
            XCTAssertEqual(vinylPart.mesh.indices, woodPart.mesh.indices)
            XCTAssertEqual(vinylPart.mesh.submeshes, woodPart.mesh.submeshes)
            XCTAssertNotEqual(vinylPart.materialID, woodPart.materialID)
            XCTAssertTrue(vinylPart.mesh.name.contains("vinyl"))
            XCTAssertTrue(woodPart.mesh.name.contains("wood"))
        }
    }

    func testDoorOpeningRemovesCoveOnlyWhereItsSillIsBelowTheCoveTop() throws {
        let doorOpening = try Scenes.opening(
            "opening.door",
            host: "wall.cove",
            offsetInches: 12,
            widthInches: 36,
            kind: door
        )
        let all = try Shell.components(for: scene(cove: try Scenes.coveBase(), openings: [doorOpening]))
        // Each face keeps the run before the door (0 to 1 ft) and the run after it (4 ft to the end).
        XCTAssertEqual(all.count, 4)
        let runs = all.map { bounds($0.mesh) }
        XCTAssertEqual(runs[0].min.x, 0, accuracy: 1e-12)
        XCTAssertEqual(runs[0].max.x, 0.3048, accuracy: 1e-12)
        XCTAssertEqual(runs[1].min.x, 1.2192, accuracy: 1e-12)
        XCTAssertEqual(runs[1].max.x, length, accuracy: 1e-12)
        XCTAssertEqual(runs[2].min.x, 0, accuracy: 1e-12)
        XCTAssertEqual(runs[3].max.x, length, accuracy: 1e-12)
    }

    func testOpeningWhoseSillClearsTheCoveTopLeavesTheCoveContinuous() throws {
        let window = try Scenes.opening(
            "opening.rx",
            host: "wall.cove",
            offsetInches: 12,
            widthInches: 36,
            sillInches: 42,
            headInches: 84,
            ledgeInches: 1,
            kind: rxPassThrough
        )
        let all = try Shell.components(for: scene(cove: try Scenes.coveBase(), openings: [window]))
        XCTAssertEqual(all.count, 2)
        for component in all {
            let box = bounds(component.mesh)
            XCTAssertEqual(box.min.x, 0, accuracy: 1e-12)
            XCTAssertEqual(box.max.x, length, accuracy: 1e-12)
        }
    }

    func testPharmacyBayCoveSkipsThePortalOpeningOnItsWall() throws {
        let coves = try Shell.components(for: try Scenes.pharmacyBay()).filter { $0.kind == .coveBase }
        // The portal spans 12 to 48 in on this wall, which leaves a run before and after it on each face.
        // The west node is a 90 degree miter, so the room-side run starts at 3 in and the outside run at -3.5 in.
        // At the east node three walls meet, so this wall keeps its square end. The partition body cuts the
        // room-side run back to its face at 96 - 4.75 / 2 in, and the outside run reaches the node.
        let runs = coves.map { bounds($0.mesh) }
        let before = try RoomArchitecturalUnits.meters(fromInches: 12)
        let after = try RoomArchitecturalUnits.meters(fromInches: 48)
        let roomStart = try RoomArchitecturalUnits.meters(fromInches: 3)
        let outsideStart = try -RoomArchitecturalUnits.meters(fromInches: 3.5)
        let partitionFace = try RoomArchitecturalUnits.meters(fromInches: 96 - 4.75 / 2)
        let node = try RoomArchitecturalUnits.meters(fromInches: 96)
        let leading = runs.filter { abs($0.max.x - before) <= 1e-12 }
        let trailing = runs.filter { abs($0.min.x - after) <= 1e-12 }
        XCTAssertEqual(coves.count, 4)
        XCTAssertEqual(leading.count, 2)
        XCTAssertEqual(trailing.count, 2)
        for (run, expected) in zip(leading.map(\.min.x).sorted(), [outsideStart, roomStart]) {
            XCTAssertEqual(run, expected, accuracy: 1e-12)
        }
        for (run, expected) in zip(trailing.map(\.max.x).sorted(), [partitionFace, node]) {
            XCTAssertEqual(run, expected, accuracy: 1e-12)
        }
    }
}
