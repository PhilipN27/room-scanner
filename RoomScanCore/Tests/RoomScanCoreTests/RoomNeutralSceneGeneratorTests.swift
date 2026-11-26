import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-MESH-001, 002, and 003 for the neutral scene generator: determinism, finite attributes, closed
/// solids, and physical UV0. Expected values come from declared sizes and from the mesh's own geometry.
final class RoomNeutralSceneGeneratorTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures

    private func pharmacy() throws -> RoomArchitecturalScene {
        try Fixtures.pharmacyBay()
    }

    /// A floor slab of the given plan size, with one material for its top and sides.
    private func floorScene(widthInches: Double, depthInches: Double, material: RoomPBRMaterial) throws -> RoomArchitecturalScene {
        try Fixtures.makeScene(
            materials: [material],
            slabs: [
                try Fixtures.slab(
                    "slab.floor",
                    footprint: RoomArchitecturalFootprint(
                        polygonCorners: try Fixtures.rectangle(widthInches: widthInches, depthInches: depthInches),
                        holes: []
                    ),
                    material: material.id.rawValue
                )
            ]
        )
    }

    /// The extent in UV0 of the upward-facing triangles of a mesh, in meters.
    private func topExtent(_ mesh: RoomNeutralMesh) -> (u: Double, v: Double) {
        var lower = SIMD2<Double>(.infinity, .infinity)
        var upper = SIMD2<Double>(-.infinity, -.infinity)
        for (index, normal) in mesh.normals.enumerated() where normal.y > 1 - 1e-12 {
            lower = pointwiseMin(lower, mesh.uv0[index])
            upper = pointwiseMax(upper, mesh.uv0[index])
        }
        return (upper.x - lower.x, upper.y - lower.y)
    }

    // MARK: VAL-MESH-001

    func testPharmacyEmitsEveryFamilyWithNodesAndIdentityTransforms() throws {
        let scene = try pharmacy()
        let output = try RoomNeutralSceneGenerator.generate(scene)
        XCTAssertEqual(output.nodes.count, output.meshes.count)
        XCTAssertEqual(output.nodes.map(\.meshIndex), Array(output.meshes.indices))
        XCTAssertEqual(
            output.meshes.map(family),
            output.meshes.map(family).sorted(),
            "walls come first, then shell components, then opening components"
        )
        XCTAssertEqual(output.meshes.filter { $0.kind == .wall }.count, scene.walls.count)
        XCTAssertTrue(output.nodes.allSatisfy { $0.transform == .identity })
        XCTAssertEqual(Set(output.nodes.map(\.name)).count, output.nodes.count, "node names are unique")
        for kind: RoomArchitecturalShellComponentKind in [.slab, .actTile, .coveBase] {
            XCTAssertTrue(output.meshes.contains { $0.kind == .shell(kind) }, "\(kind.rawValue) is generated")
        }
        XCTAssertTrue(output.meshes.contains { family($0) == 2 }, "opening components are generated")
    }

    func testRepeatedGenerationFromIdenticalCanonicalBytesIsIdentical() throws {
        let bytes = try RoomArchitecturalSceneCodec.encode(try pharmacy())
        let first = try RoomNeutralSceneGenerator.generate(try RoomArchitecturalSceneCodec.decode(bytes))
        let second = try RoomNeutralSceneGenerator.generate(try RoomArchitecturalSceneCodec.decode(bytes))
        XCTAssertEqual(first.digest, second.digest)
        XCTAssertEqual(first, second)
        XCTAssertEqual(first.meshes.map(\.mesh.digest), second.meshes.map(\.mesh.digest))
    }

    /// Shuffled-input control: the same generated parts, reversed and rotated, produce the same output.
    func testShuffledPartOrderCannotChangeOutputOrDigest() throws {
        let scene = try pharmacy()
        let materialIDs = Set(scene.materials.map(\.id))
        let parts = try RoomNeutralSceneGenerator.collectParts(scene, faults: { _ in nil })
        let canonical = try RoomNeutralSceneGenerator.assemble(parts, materialIDs: materialIDs)
        XCTAssertEqual(canonical, try RoomNeutralSceneGenerator.generate(scene))

        let reversed = try RoomNeutralSceneGenerator.assemble(Array(parts.reversed()), materialIDs: materialIDs)
        let rotated = try RoomNeutralSceneGenerator.assemble(
            Array(parts.dropFirst(parts.count / 3) + parts.prefix(parts.count / 3)),
            materialIDs: materialIDs
        )
        XCTAssertEqual(reversed, canonical)
        XCTAssertEqual(rotated, canonical)
        XCTAssertEqual(reversed.digest, canonical.digest)
    }

    func testEveryAttributeIsFiniteAndEveryIndexAndSubmeshResolves() throws {
        let output = try RoomNeutralSceneGenerator.generate(try pharmacy())
        XCTAssertFalse(output.meshes.isEmpty)
        for entry in output.meshes {
            let mesh = entry.mesh
            XCTAssertTrue(mesh.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }, mesh.name)
            XCTAssertTrue(mesh.uv0.allSatisfy { $0.x.isFinite && $0.y.isFinite }, mesh.name)
            XCTAssertTrue(mesh.normals.allSatisfy { abs(length($0) - 1) <= 1e-9 }, "unit normals in \(mesh.name)")
            XCTAssertTrue(
                mesh.tangents.allSatisfy { abs(length(SIMD3($0.x, $0.y, $0.z)) - 1) <= 1e-9 && abs(abs($0.w) - 1) <= 1e-12 },
                "unit tangent bases in \(mesh.name)"
            )
            XCTAssertEqual(mesh.indices.count % 3, 0, mesh.name)
            XCTAssertTrue(mesh.indices.allSatisfy { Int($0) < mesh.positions.count }, "indices resolve in \(mesh.name)")
            XCTAssertEqual(mesh.submeshes.reduce(0) { $0 + $1.indexCount }, mesh.indices.count, mesh.name)
            XCTAssertEqual(entry.submeshMaterialIDs.count, mesh.submeshes.count, mesh.name)
        }
    }

    /// Every opening submesh carries a non-nil material that the scene declares. The opening count keeps
    /// the check from passing vacuously when no opening submesh is visited.
    func testMaterialReferencesResolveToSceneMaterials() throws {
        let scene = try pharmacy()
        let known = Set(scene.materials.map(\.id))
        var openingSubmeshes = 0
        for entry in try RoomNeutralSceneGenerator.generate(scene).meshes {
            var isOpening = false
            if case .opening = entry.kind { isOpening = true }
            for binding in entry.submeshMaterialIDs {
                if isOpening { openingSubmeshes += 1 }
                guard let id = binding else {
                    if isOpening { XCTFail("opening submesh in \(entry.mesh.name) has no material") }
                    continue
                }
                XCTAssertTrue(known.contains(id), "\(id.rawValue) in \(entry.mesh.name)")
            }
        }
        XCTAssertGreaterThan(openingSubmeshes, 0, "the pharmacy bay has opening submeshes to check")
    }

    // MARK: VAL-MESH-002

    func testEveryClosedSolidIsWatertightOutwardAndHasVolume() throws {
        let output = try RoomNeutralSceneGenerator.generate(try pharmacy())
        let closed = output.meshes.filter(\.isClosedSolid)
        XCTAssertGreaterThan(closed.count, 0)
        for entry in closed {
            let report = RoomNeutralMeshValidator.closedSolidReport(entry.mesh)
            XCTAssertEqual(report.boundaryEdgeCount, 0, "open edges in \(entry.mesh.name)")
            XCTAssertEqual(report.nonManifoldEdgeCount, 0, "non-manifold edges in \(entry.mesh.name)")
            XCTAssertEqual(report.degenerateTriangleCount, 0, "degenerate triangles in \(entry.mesh.name)")
            XCTAssertTrue(report.isOutwardOriented, "inward winding in \(entry.mesh.name)")
            XCTAssertGreaterThan(report.signedVolume, 0, "zero volume in \(entry.mesh.name)")
        }
    }

    /// Deliberate mutations of a valid wall must each fail the closed-solid rules.
    func testRemovedFlippedCollapsedAndSliverFacesFailTheClosedSolidRules() throws {
        let output = try RoomNeutralSceneGenerator.generate(try pharmacy())
        let wall = try XCTUnwrap(output.meshes.first { $0.kind == .wall }).mesh
        XCTAssertTrue(RoomNeutralMeshValidator.closedSolidReport(wall).isClosedManifold)

        var removed = wall
        removed.indices.removeLast(3)
        XCTAssertGreaterThan(RoomNeutralMeshValidator.closedSolidReport(removed).boundaryEdgeCount, 0, "a removed face opens the solid")

        var flipped = wall
        flipped.indices.swapAt(0, 1)
        let flippedReport = RoomNeutralMeshValidator.closedSolidReport(flipped)
        XCTAssertFalse(flippedReport.isOutwardOriented && flippedReport.isClosedManifold, "a flipped face is inconsistent")

        var collapsed = wall
        collapsed.positions = collapsed.positions.map { SIMD3($0.x, $0.y, 0) }
        let collapsedReport = RoomNeutralMeshValidator.closedSolidReport(collapsed)
        XCTAssertFalse(collapsedReport.isOutwardOriented, "a flat solid has no volume")
        XCTAssertEqual(collapsedReport.signedVolume, 0, accuracy: 1e-12)

        var sliver = wall
        let base = UInt32(sliver.positions.count)
        sliver.positions += [SIMD3(0, 10, 0), SIMD3(1, 10, 0), SIMD3(2, 10, 0)]
        sliver.normals += Array(repeating: SIMD3(0, 1, 0), count: 3)
        sliver.tangents += Array(repeating: SIMD4(1, 0, 0, 1), count: 3)
        sliver.uv0 += Array(repeating: SIMD2(0, 0), count: 3)
        sliver.indices += [base, base + 1, base + 2]
        XCTAssertGreaterThan(
            RoomNeutralMeshValidator.closedSolidReport(sliver).degenerateTriangleCount,
            0,
            "a zero-area triangle with distinct indices is degenerate"
        )
    }

    // MARK: VAL-MESH-003

    /// Every triangle edge keeps its world length in UV0, so UV is physical meters on each planar face.
    func testUVZeroIsPhysicalMetersOnEveryFace() throws {
        for entry in try RoomNeutralSceneGenerator.generate(try pharmacy()).meshes {
            let mesh = entry.mesh
            var mismatch: String?
            var index = 0
            while index + 2 < mesh.indices.count, mismatch == nil {
                let ids = [Int(mesh.indices[index]), Int(mesh.indices[index + 1]), Int(mesh.indices[index + 2])]
                index += 3
                for (a, b) in [(0, 1), (1, 2), (2, 0)] {
                    let worldLength = length(mesh.positions[ids[b]] - mesh.positions[ids[a]])
                    let uvLength = (mesh.uv0[ids[b]] - mesh.uv0[ids[a]]).length
                    if abs(worldLength - uvLength) > 1e-9 {
                        mismatch = "world \(worldLength) m, UV \(uvLength) m"
                        break
                    }
                }
            }
            XCTAssertNil(mismatch, "UV0 is not physical meters in \(mesh.name): \(mismatch ?? "")")
        }
    }

    /// Golden measurements: a 24-inch tile is one 0.6096 m square, a 90 by 96 inch LVP floor holds
    /// 12 by 2 planks of 7.5 by 48 inches, and every 2-by-4 ACT cell measures 0.6096 by 1.2192 m.
    func testDeclaredTileLVPAndACTSizesMeasureInUVZero() throws {
        let tile = try Fixtures.material("mat.tile.24in", resource: "cc0.tile")
        let plank = RoomPBRMaterial.opaque(
            id: try Fixtures.identifier("mat.plank.lvp"),
            displayName: "LVP plank",
            albedoResourceID: try Fixtures.identifier("cc0.plank"),
            uvScale: RoomArchitecturalUVScale(widthMeters: 0.1905, heightMeters: 1.2192)
        )

        let tileOutput = try RoomNeutralSceneGenerator.generate(try floorScene(widthInches: 24, depthInches: 24, material: tile))
        let tileFloor = try XCTUnwrap(tileOutput.meshes.first { $0.kind == .shell(.slab) }).mesh
        XCTAssertEqual(topExtent(tileFloor).u, 0.6096, accuracy: 1e-12)
        XCTAssertEqual(topExtent(tileFloor).v, 0.6096, accuracy: 1e-12)

        let plankScene = try floorScene(widthInches: 90, depthInches: 96, material: plank)
        let plankFloor = try XCTUnwrap(
            try RoomNeutralSceneGenerator.generate(plankScene).meshes.first { $0.kind == .shell(.slab) }
        ).mesh
        let extent = topExtent(plankFloor)
        XCTAssertEqual(extent.u / 0.1905, 12, accuracy: 1e-9, "twelve planks across 90 inches")
        XCTAssertEqual(extent.v / 1.2192, 2, accuracy: 1e-9, "two plank lengths along 96 inches")

        let act = try pharmacy()
        let cells = try RoomNeutralSceneGenerator.generate(act).meshes.filter { $0.kind == .shell(.actTile) }
        XCTAssertGreaterThan(cells.count, 0)
        // Whole modules measure 0.6096 by 1.2192 m. The bay's margin strips measure 0.6096 by 0.3048 m.
        var fullModules = 0
        for cell in cells {
            let measured = topExtent(cell.mesh)
            let short = min(measured.u, measured.v)
            let long = max(measured.u, measured.v)
            let isFullModule = abs(short - 0.6096) <= 1e-9 && abs(long - 1.2192) <= 1e-9
            let isMarginStrip = abs(short - 0.3048) <= 1e-9 && abs(long - 0.6096) <= 1e-9
            XCTAssertTrue(isFullModule || isMarginStrip, "\(cell.mesh.name) measures \(short) by \(long)")
            if isFullModule {
                fullModules += 1
            }
        }
        XCTAssertEqual(fullModules, 8, "four columns by two full rows")
        XCTAssertEqual(cells.count - fullModules, 8, "four columns by two margin strips")
    }

    /// Changing only the material reference keeps every position, normal, tangent, and UV0 unchanged.
    func testMaterialOnlyChangeKeepsGeometricUVScaleAndTangents() throws {
        let tile = try Fixtures.material("mat.tile.24in", resource: "cc0.tile")
        let plank = RoomPBRMaterial.opaque(
            id: try Fixtures.identifier("mat.plank.lvp"),
            displayName: "LVP plank",
            albedoResourceID: try Fixtures.identifier("cc0.plank"),
            uvScale: RoomArchitecturalUVScale(widthMeters: 0.1905, heightMeters: 1.2192)
        )
        let withTile = try RoomNeutralSceneGenerator.generate(try floorScene(widthInches: 90, depthInches: 96, material: tile))
        let withPlank = try RoomNeutralSceneGenerator.generate(try floorScene(widthInches: 90, depthInches: 96, material: plank))
        let tileFloor = try XCTUnwrap(withTile.meshes.first { $0.kind == .shell(.slab) })
        let plankFloor = try XCTUnwrap(withPlank.meshes.first { $0.kind == .shell(.slab) })
        XCTAssertEqual(tileFloor.submeshMaterialIDs.first ?? nil, tile.id)
        XCTAssertEqual(plankFloor.submeshMaterialIDs.first ?? nil, plank.id)
        XCTAssertEqual(tileFloor.mesh, plankFloor.mesh, "geometry and UV0 do not depend on the material reference")
        XCTAssertEqual(tileFloor.mesh.uv0, plankFloor.mesh.uv0)
        XCTAssertEqual(tileFloor.mesh.tangents, plankFloor.mesh.tangents)
    }

    /// A live factory record rebound at the calibrated porcelain repeat changes only its declared scale. The generated
    /// slab keeps its positions, indices, UV0, and tangents, and it draws the rebound record.
    func testLiveRecordRebindAtDifferentRepeatKeepsPositionsIndicesUV0AndTangents() throws {
        let materials = try RoomArchitecturalRoomFactory.Palette.materials()
        let live = try XCTUnwrap(materials.first { $0.id.rawValue == RoomArchitecturalRoomFactory.Palette.paintMaterialID })
        let repeated = RoomPBRMaterial.opaque(
            id: live.id,
            displayName: live.displayName,
            albedoResourceID: live.albedoResourceID,
            uvScale: RoomArchitecturalResourceRepeat.porcelainMotifRepeat
        )
        XCTAssertNotEqual(repeated.uvScale, live.uvScale)
        let original = try RoomNeutralSceneGenerator.generate(try floorScene(widthInches: 90, depthInches: 96, material: live))
        let rebound = try RoomNeutralSceneGenerator.generate(try floorScene(widthInches: 90, depthInches: 96, material: repeated))
        let before = try XCTUnwrap(original.meshes.first { $0.kind == .shell(.slab) })
        let after = try XCTUnwrap(rebound.meshes.first { $0.kind == .shell(.slab) })
        XCTAssertEqual(after.mesh.positions, before.mesh.positions)
        XCTAssertEqual(after.mesh.indices, before.mesh.indices)
        XCTAssertEqual(after.mesh.uv0, before.mesh.uv0)
        XCTAssertEqual(after.mesh.tangents, before.mesh.tangents)
        XCTAssertEqual(before.submeshMaterialIDs.first ?? nil, live.id)
        XCTAssertEqual(after.submeshMaterialIDs.first ?? nil, repeated.id)
    }

    // MARK: Node identity is injective across wall, opening, and fixture source IDs

    /// A wall named `entry.jamb-left` hosts the door `entry`, and a wall named `fixture.a.steelBody.steel.0` stands
    /// beside the safe `fixture.a`. Every list is given in the supplied order, which the scene initializer normalizes.
    private func collisionScene(reversed: Bool) throws -> RoomArchitecturalScene {
        let door = RoomWallOpeningKind.singleSwingDoor(
            RoomDoorSpecification(
                frame: .hollowMetal,
                swing: RoomDoorSwing(side: .leftHand, direction: .intoRoom, arcDegrees: 90)
            )
        )
        func ordered<T>(_ values: [T]) -> [T] { reversed ? Array(values.reversed()) : values }
        let materials = try Fixtures.standardMaterials()
            + [try Fixtures.material("mat.wall.paint", resource: "cc0.test.paint")]
            + RoomOpeningMaterialBindings.canonicalMaterials()
        return try Fixtures.makeScene(
            materials: materials,
            floorNodes: ordered([
                try Fixtures.node("node.a", 0, 0),
                try Fixtures.node("node.b", 96, 0),
                try Fixtures.node("node.c", 0, 48),
                try Fixtures.node("node.d", 96, 48)
            ]),
            walls: ordered([
                try Fixtures.wall("entry.jamb-left", from: "node.a", to: "node.b"),
                try Fixtures.wall("fixture.a.steelBody.steel.0", from: "node.c", to: "node.d")
            ]),
            wallOpenings: ordered([
                try Fixtures.opening("entry", host: "entry.jamb-left", offsetInches: 12, widthInches: 36, kind: door)
            ]),
            fixtures: [try Fixtures.bayPlaced(.rxSafe, name: "fixture.a")]
        )
    }

    func testDottedWallAndDoorIDsGenerateDistinctSourceLinkedNodes() throws {
        let output = try RoomNeutralSceneGenerator.generate(try collisionScene(reversed: false))
        let names = output.nodes.map(\.name)
        XCTAssertEqual(Set(names).count, names.count, "node names are unique")
        XCTAssertTrue(names.contains("wall/entry.jamb-left"), "the wall names its own source")
        XCTAssertTrue(names.contains { $0.hasPrefix("opening/entry/") }, "the door names its own source")
    }

    func testSafeFixtureIDAndDottedWallIDGenerateDistinctSourceLinkedNodes() throws {
        let output = try RoomNeutralSceneGenerator.generate(try collisionScene(reversed: false))
        let names = output.nodes.map(\.name)
        XCTAssertEqual(Set(names).count, names.count, "node names are unique")
        let wall = try XCTUnwrap(output.nodes.first { $0.name == "wall/fixture.a.steelBody.steel.0" })
        let steelBody = try XCTUnwrap(output.nodes.first { $0.name == "fixture/fixture.a/steelBody.steel.0" })
        XCTAssertEqual(output.meshes[wall.meshIndex].mesh.name, "fixture.a.steelBody.steel.0")
        XCTAssertEqual(output.meshes[steelBody.meshIndex].mesh.name, "fixture.a.steelBody.steel.0")
    }

    /// Genuinely permuted construction: the same elements in reverse order encode to the same bytes and generate the
    /// same canonical output and digest, on repeated generation as well.
    func testPermutedSceneConstructionGivesEqualCanonicalOutputAndDigest() throws {
        let forward = try collisionScene(reversed: false)
        let backward = try collisionScene(reversed: true)
        XCTAssertEqual(try RoomArchitecturalSceneCodec.encode(forward), try RoomArchitecturalSceneCodec.encode(backward))
        let first = try RoomNeutralSceneGenerator.generate(forward)
        XCTAssertEqual(first, try RoomNeutralSceneGenerator.generate(backward))
        XCTAssertEqual(first.digest, try RoomNeutralSceneGenerator.generate(backward).digest)
        XCTAssertEqual(first, try RoomNeutralSceneGenerator.generate(forward), "repeated generation is identical")
    }

    private func family(_ mesh: RoomNeutralSceneMesh) -> Int {
        switch mesh.kind {
        case .wall: return 0
        case .shell: return 1
        case .opening: return 2
        case .fixture: return 3
        }
    }
}

private func length(_ vector: SIMD3<Double>) -> Double {
    (vector * vector).sum().squareRoot()
}

private extension SIMD2 where Scalar == Double {
    var length: Double {
        (self * self).sum().squareRoot()
    }
}

private func pointwiseMin(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> SIMD2<Double> {
    SIMD2(Swift.min(a.x, b.x), Swift.min(a.y, b.y))
}

private func pointwiseMax(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> SIMD2<Double> {
    SIMD2(Swift.max(a.x, b.x), Swift.max(a.y, b.y))
}
