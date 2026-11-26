import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-MESH-007 for the neutral scene generator. A malformed scene, a failed stage, or an invalid
/// output mesh returns a typed error and no nodes, meshes, or digest. A failed regeneration leaves the
/// caller's prior output unchanged, and valid inputs beside each failure still succeed.
final class RoomNeutralSceneGeneratorFailureTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures

    private func pharmacy() throws -> RoomArchitecturalScene {
        try Fixtures.pharmacyBay()
    }

    /// A single 96-inch wall from `node.a` to `node.b`, carrying the supplied openings. The scene declares
    /// the canonical opening materials, because every opening component binds to one of them.
    private func wallScene(openings: [RoomWallOpening] = []) throws -> RoomArchitecturalScene {
        try Fixtures.makeScene(
            materials: Fixtures.standardMaterials() + RoomOpeningMaterialBindings.canonicalMaterials(),
            floorNodes: [try Fixtures.node("node.a", 0, 0), try Fixtures.node("node.b", 96, 0)],
            walls: [try Fixtures.wall("wall.ab", from: "node.a", to: "node.b")],
            wallOpenings: openings
        )
    }

    private var zeroCasing: RoomWallOpeningKind {
        .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: 0))
    }

    /// A cased portal on `wall.ab`. Casing is given in inches, and zero casing emits no trim.
    private func portal(_ name: String, offset: Double, width: Double, casing: Double = 0) throws -> RoomWallOpening {
        try Fixtures.opening(
            name,
            host: "wall.ab",
            offsetInches: offset,
            widthInches: width,
            kind: .casedPortal(RoomCasedPortalSpecification(casingWidthMeters: try Fixtures.inches(casing)))
        )
    }

    private func footprint(_ widthInches: Double, _ depthInches: Double) throws -> RoomArchitecturalFootprint {
        RoomArchitecturalFootprint(polygonCorners: try Fixtures.rectangle(widthInches: widthInches, depthInches: depthInches))
    }

    /// Asserts that building the scene fails with the schema reason, so generation never starts.
    private func assertSceneRejects(
        _ reason: RoomArchitecturalValidationReason,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ build: () throws -> RoomArchitecturalScene
    ) {
        XCTAssertThrowsError(try build(), file: file, line: line) { error in
            guard let sceneError = error as? RoomArchitecturalSceneError,
                  case let .invalid(_, actual) = sceneError
            else {
                return XCTFail("expected an invalid-scene error, got \(error)", file: file, line: line)
            }
            XCTAssertEqual(actual, reason, file: file, line: line)
        }
    }

    /// Asserts that generation fails with exactly `expected`, which means no output is returned.
    private func assertGenerationFails(
        _ scene: RoomArchitecturalScene,
        with expected: RoomNeutralSceneError,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertThrowsError(try RoomNeutralSceneGenerator.generate(scene), file: file, line: line) { error in
            XCTAssertEqual(error as? RoomNeutralSceneError, expected, file: file, line: line)
        }
    }

    /// Asserts that output assembly rejects the parts with an `invalidOutput` error carrying `reason`.
    private func assertOutputRejects(
        _ parts: [RoomNeutralScenePart],
        reason: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let materialIDs = Set(try pharmacy().materials.map(\.id))
        XCTAssertThrowsError(
            try RoomNeutralSceneGenerator.assemble(parts, materialIDs: materialIDs),
            file: file,
            line: line
        ) { error in
            guard case let .invalidOutput(_, actual)? = error as? RoomNeutralSceneError else {
                return XCTFail("expected invalidOutput, got \(error)", file: file, line: line)
            }
            XCTAssertEqual(actual, reason, file: file, line: line)
        }
    }

    /// The first wall part of the pharmacy scene, before any mutation.
    private func wallPart() throws -> RoomNeutralScenePart {
        let parts = try RoomNeutralSceneGenerator.collectParts(try pharmacy(), faults: { _ in nil })
        return try XCTUnwrap(parts.first { $0.kind.rank == 0 })
    }

    /// The part with `mutate` applied to a copy of its mesh.
    private func mutated(_ part: RoomNeutralScenePart, _ mutate: (inout RoomNeutralMesh) -> Void) -> RoomNeutralScenePart {
        var mesh = part.mesh
        mutate(&mesh)
        return RoomNeutralScenePart(
            kind: part.kind,
            mesh: mesh,
            submeshMaterialIDs: part.submeshMaterialIDs,
            isClosedSolid: part.isClosedSolid,
            nodeName: part.nodeName
        )
    }

    /// Changes the index count of the last submesh by `delta`, so submesh coverage stays exact.
    private func adjustLastSubmesh(_ mesh: inout RoomNeutralMesh, by delta: Int) {
        let last = mesh.submeshes[mesh.submeshes.count - 1]
        mesh.submeshes[mesh.submeshes.count - 1] = RoomNeutralSubmesh(
            materialSlot: last.materialSlot,
            indexStart: last.indexStart,
            indexCount: last.indexCount + delta
        )
    }

    /// Removes the last triangle and keeps submesh coverage exact.
    private func dropLastTriangle(_ mesh: inout RoomNeutralMesh) {
        mesh.indices.removeLast(3)
        adjustLastSubmesh(&mesh, by: -3)
    }

    // MARK: Scene construction rejects malformed elements before generation starts

    func testSceneInitializerRejectsMalformedElementsBeforeGeneration() throws {
        let nodes = [try Fixtures.node("node.a", 0, 0), try Fixtures.node("node.b", 96, 0)]
        let wall = try Fixtures.wall("wall.ab", from: "node.a", to: "node.b")
        let square = try footprint(96, 96)

        assertSceneRejects(.nonPositiveValue) {
            try Fixtures.makeScene(
                floorNodes: nodes,
                walls: [try Fixtures.wall("wall.ab", from: "node.a", to: "node.b", thicknessInches: 0)]
            )
        }
        assertSceneRejects(.nonPositiveValue) {
            try Fixtures.makeScene(slabs: [try Fixtures.slab("slab.floor", footprint: square, thicknessInches: 0)])
        }
        assertSceneRejects(.nonFiniteValue) {
            try Fixtures.makeScene(slabs: [try Fixtures.slab("slab.floor", footprint: square, elevationMeters: .nan)])
        }
        assertSceneRejects(.polygonTooFewCorners) {
            try Fixtures.makeScene(slabs: [
                try Fixtures.slab(
                    "slab.floor",
                    footprint: RoomArchitecturalFootprint(polygonCorners: try Fixtures.points([(0, 0), (96, 0)]))
                )
            ])
        }
        assertSceneRejects(.polygonDuplicateVertex) {
            try Fixtures.makeScene(slabs: [
                try Fixtures.slab(
                    "slab.floor",
                    footprint: RoomArchitecturalFootprint(
                        polygonCorners: try Fixtures.points([(0, 0), (96, 0), (96, 0), (96, 96), (0, 96)])
                    )
                )
            ])
        }
        assertSceneRejects(.openingOutsideHost) {
            try Fixtures.makeScene(
                floorNodes: nodes,
                walls: [wall],
                wallOpenings: [try portal("opening.far", offset: 84, width: 36)]
            )
        }
        assertSceneRejects(.openingOverlapsOpening) {
            try Fixtures.makeScene(
                floorNodes: nodes,
                walls: [wall],
                wallOpenings: [
                    try portal("opening.a", offset: 12, width: 36),
                    try portal("opening.b", offset: 24, width: 36)
                ]
            )
        }
    }

    // MARK: Builder failures on schema-valid scenes stop generation with the owning family's error

    func testCasingThatOverhangsTheWallStartIsAnOpeningError() throws {
        assertGenerationFails(
            try wallScene(openings: [try portal("opening.portal", offset: 0, width: 36, casing: 3.5)]),
            with: .openings(.memberDoesNotFit(opening: "opening.portal", member: "casing"))
        )
    }

    func testCasingThatOverhangsTheWallEndIsAnOpeningError() throws {
        assertGenerationFails(
            try wallScene(openings: [try portal("opening.end", offset: 60, width: 36, casing: 3.5)]),
            with: .openings(.memberDoesNotFit(opening: "opening.end", member: "casing"))
        )
    }

    func testOpeningsTouchingOnlyAtACornerReturnTypedWallError() throws {
        let low = try Fixtures.opening(
            "opening.a", host: "wall.ab", offsetInches: 0, widthInches: 36, headInches: 36, kind: zeroCasing
        )
        let high = try Fixtures.opening(
            "opening.b", host: "wall.ab", offsetInches: 36, widthInches: 36, sillInches: 36, headInches: 84, kind: zeroCasing
        )
        assertGenerationFails(
            try wallScene(openings: [low, high]),
            with: .wallVolumes(.openingsTouchAtCorner(wall: "wall.ab", first: "opening.a", second: "opening.b"))
        )
    }

    func testCeilingBeyondTheModuleLimitStopsWithTypedShellError() throws {
        let act = try Fixtures.material("mat.ceiling.act", resource: "cc0.test.act")
        let ceiling = try RoomArchitecturalCeiling(
            id: Fixtures.identifier("ceiling.act.big"),
            variant: .actTwoByFour,
            footprint: footprint(2400, 2400),
            elevationMeters: Fixtures.inches(108),
            gridPitch: .twoByFour,
            materialID: Fixtures.identifier("mat.ceiling.act")
        )
        let scene = try Fixtures.makeScene(materials: Fixtures.standardMaterials() + [act], ceilings: [ceiling])
        assertGenerationFails(scene, with: .shell(.limitExceeded(name: "ceiling.act.big")))
    }

    // MARK: Injected stage faults and failed regeneration

    /// The output a caller keeps between regenerations. Only a successful generation replaces the held value.
    private struct HeldOutput {
        private(set) var output: RoomNeutralSceneOutput
        /// The digest recorded when `output` was accepted, so a comparison checks the held value itself.
        private(set) var acceptedDigest: String

        init(_ output: RoomNeutralSceneOutput) {
            self.output = output
            acceptedDigest = output.digest
        }

        /// Runs one regeneration. A failure keeps the held value and returns its error.
        mutating func regenerate(_ attempt: () throws -> RoomNeutralSceneOutput) -> Error? {
            do {
                let next = try attempt()
                output = next
                acceptedDigest = next.digest
                return nil
            } catch {
                return error
            }
        }
    }

    func testInjectedStageFaultReturnsItsTypedErrorAtEveryStage() throws {
        let scene = try pharmacy()
        let faults: [RoomNeutralSceneStage: RoomNeutralSceneError] = [
            .walls: .wallVolumes(.solidVerificationFailed(wall: "injected.wall")),
            .shell: .shell(.limitExceeded(name: "injected.shell")),
            .openings: .openings(.limitExceeded(opening: "injected.opening", member: "transom")),
            .fixtures: .fixtures(.unboundSlot(.handle)),
            .validation: .invalidOutput(name: "injected.mesh", reason: "injected validation failure")
        ]
        XCTAssertEqual(Set(faults.keys), Set(RoomNeutralSceneStage.allCases))
        for stage in RoomNeutralSceneStage.allCases {
            let expected = try XCTUnwrap(faults[stage])
            XCTAssertThrowsError(
                try RoomNeutralSceneGenerator.generate(scene, faults: { $0 == stage ? expected : nil }),
                stage.rawValue
            ) { error in
                XCTAssertEqual(error as? RoomNeutralSceneError, expected, stage.rawValue)
            }
        }
        _ = try RoomNeutralSceneGenerator.generate(scene, faults: { _ in nil })
    }

    func testFailedRegenerationPreservesPriorOutputAndDigest() throws {
        let valid = try pharmacy()
        let otherScene = try wallScene(openings: [])
        var held = HeldOutput(try RoomNeutralSceneGenerator.generate(valid))
        let priorOutput = held.output
        let priorDigest = held.acceptedDigest
        let failures: [(String, () throws -> RoomNeutralSceneOutput)] = [
            ("casing overhang", {
                try RoomNeutralSceneGenerator.generate(
                    try self.wallScene(openings: [try self.portal("opening.portal", offset: 0, width: 36, casing: 3.5)])
                )
            }),
            ("injected shell fault", {
                try RoomNeutralSceneGenerator.generate(valid, faults: { stage in
                    stage == .shell ? .shell(.nonFiniteValue(name: "injected")) : nil
                })
            }),
            ("wall over its plan-cell limit", {
                try RoomNeutralSceneGenerator.generate(valid, resources: RoomGeometryResources(limits: [.planCells: 1]))
            }),
            ("refused cell-band buffer", {
                try RoomNeutralSceneGenerator.generate(
                    valid,
                    resources: RoomGeometryResources(allocator: { resource, _ in resource != .cellBands })
                )
            })
        ]
        for (label, attempt) in failures {
            XCTAssertNotNil(held.regenerate(attempt), label)
            XCTAssertEqual(held.output, priorOutput, label)
            XCTAssertEqual(held.output.digest, priorDigest, label)
            XCTAssertEqual(held.acceptedDigest, priorDigest, label)
        }
        // A success replaces the held value, so the unchanged values above are not constants.
        XCTAssertNil(held.regenerate { try RoomNeutralSceneGenerator.generate(otherScene) })
        XCTAssertNotEqual(held.acceptedDigest, priorDigest)
        // A fault-free retry of the prior input reproduces the prior valid output exactly.
        XCTAssertNil(held.regenerate { try RoomNeutralSceneGenerator.generate(valid) })
        XCTAssertEqual(held.output, priorOutput)
        XCTAssertEqual(held.acceptedDigest, priorDigest)
    }

    // MARK: Output validation rejects every invalid mesh before any output exists

    func testInvalidOutputMeshesAreRejectedWithTypedReasons() throws {
        let base = try wallPart()
        try assertOutputRejects([mutated(base) { mesh in
            let start = UInt32(mesh.positions.count)
            mesh.positions += [SIMD3(0, 10, 0), SIMD3(1, 10, 0), SIMD3(2, 10, 0)]
            mesh.normals += Array(repeating: SIMD3(0, 1, 0), count: 3)
            mesh.tangents += Array(repeating: SIMD4(1, 0, 0, 1), count: 3)
            mesh.uv0 += Array(repeating: SIMD2(0, 0), count: 3)
            mesh.indices += [start, start + 1, start + 2]
            adjustLastSubmesh(&mesh, by: 3)
        }], reason: "degenerate triangle")
        try assertOutputRejects([mutated(base) { $0.positions[0].x = .nan }],
                                reason: "position is non-finite or out of range")
        try assertOutputRejects([mutated(base) { $0.normals[0] = SIMD3(.infinity, 0, 0) }],
                                reason: "attribute is non-finite or out of range")
        try assertOutputRejects([mutated(base) { mesh in
            let outside = UInt32(mesh.positions.count)
            mesh.indices[0] = outside
        }], reason: "index out of range")
        try assertOutputRejects([mutated(base) { mesh in
            let count = mesh.indices.count + 3
            mesh.submeshes = [RoomNeutralSubmesh(materialSlot: 0, indexStart: 0, indexCount: count)]
        }], reason: "submesh range out of bounds")
        try assertOutputRejects([mutated(base) { dropLastTriangle(&$0) }], reason: "open or non-manifold edges")
        try assertOutputRejects([mutated(base) { mesh in
            for start in stride(from: 0, to: mesh.indices.count, by: 3) {
                mesh.indices.swapAt(start + 1, start + 2)
            }
        }], reason: "inverted or zero-volume solid")
        try assertOutputRejects([mutated(base) { $0.normals[0] = SIMD3(0, 2, 0) }],
                                reason: "normal is not unit length")
        let unknown = try Fixtures.identifier("mat.missing")
        try assertOutputRejects([
            RoomNeutralScenePart(
                kind: base.kind,
                mesh: base.mesh,
                submeshMaterialIDs: Array(repeating: unknown, count: base.submeshMaterialIDs.count),
                isClosedSolid: true
            )
        ], reason: "material mat.missing is not in the scene")
        try assertOutputRejects([base, base], reason: "duplicate node name")
    }

    /// An open surface, such as an exposed plenum, may keep boundary edges. Declared closed, it may not.
    func testOpenSurfaceMayKeepBoundaryEdgesOnlyWhenNotDeclaredClosed() throws {
        let base = try wallPart()
        let dropped = mutated(base) { dropLastTriangle(&$0) }
        let open = RoomNeutralScenePart(
            kind: dropped.kind,
            mesh: dropped.mesh,
            submeshMaterialIDs: dropped.submeshMaterialIDs,
            isClosedSolid: false
        )
        let output = try RoomNeutralSceneGenerator.assemble(
            [open],
            materialIDs: Set(try pharmacy().materials.map(\.id))
        )
        XCTAssertEqual(output.meshes.count, 1)
        XCTAssertFalse(output.meshes[0].isClosedSolid)
        try assertOutputRejects([dropped], reason: "open or non-manifold edges")
    }

    // MARK: Output certifies every welded island of a closed part

    /// A closed part whose smaller island is inverted fails output assembly, even though its total volume is positive.
    func testOutputRejectsReversedSmallerIslandInsideOneClosedPart() throws {
        let mesh = try RoomNeutralIslandFixtures.combined("island.reversed", [
            try RoomNeutralIslandFixtures.box("island.large", min: SIMD3(0, 0, 0), max: SIMD3(2, 2, 2)),
            RoomNeutralIslandFixtures.inverted(try RoomNeutralIslandFixtures.box(
                "island.small", min: SIMD3(10, 0, 0), max: SIMD3(11, 1, 1)
            ))
        ])
        try assertOutputRejects([try closedPart(mesh)], reason: "inverted or zero-volume solid")
    }

    /// A zero-volume closed island fails output assembly beside a positive island.
    func testOutputRejectsZeroVolumeIslandBesideAPositiveIsland() throws {
        let mesh = try RoomNeutralIslandFixtures.combined("island.zero", [
            try RoomNeutralIslandFixtures.box("island.large", min: SIMD3(0, 0, 0), max: SIMD3(2, 2, 2)),
            try RoomNeutralIslandFixtures.zeroVolumePillow("island.pillow", at: SIMD3(10, 0, 0))
        ])
        try assertOutputRejects([try closedPart(mesh)], reason: "inverted or zero-volume solid")
    }

    /// Two outward islands in one closed part still assemble, so the rule rejects only the inverted island.
    func testOutputAcceptsDisjointOutwardIslandsInOneClosedPart() throws {
        let mesh = try RoomNeutralIslandFixtures.combined("island.outward", [
            try RoomNeutralIslandFixtures.box("island.large", min: SIMD3(0, 0, 0), max: SIMD3(2, 2, 2)),
            try RoomNeutralIslandFixtures.box("island.small", min: SIMD3(10, 0, 0), max: SIMD3(11, 1, 1))
        ])
        let output = try RoomNeutralSceneGenerator.assemble(
            [try closedPart(mesh)],
            materialIDs: Set(try pharmacy().materials.map(\.id))
        )
        XCTAssertEqual(output.meshes.map(\.mesh.name), ["island.outward"])
        XCTAssertTrue(output.meshes[0].isClosedSolid)
    }

    // MARK: Shells that touch at one welded vertex are certified separately

    /// The inverted shell of a mixed pair fails output assembly, even though the pair sharing one vertex totals +7 m³.
    func testOutputRejectsReversedShellTouchingOutwardShellAtOneVertex() throws {
        let mesh = try RoomNeutralIslandFixtures.combined("shells.vertex.reversed", [
            try RoomNeutralIslandFixtures.box("shell.large", min: SIMD3(0, 0, 0), max: SIMD3(2, 2, 2)),
            RoomNeutralIslandFixtures.inverted(try RoomNeutralIslandFixtures.box(
                "shell.small", min: SIMD3(2, 2, 2), max: SIMD3(3, 3, 3)
            ))
        ])
        try assertOutputRejects([try closedPart(mesh)], reason: "inverted or zero-volume solid")
    }

    /// Two outward shells that touch at one vertex still assemble as one closed part.
    func testOutputAcceptsOutwardShellsTouchingAtOneVertex() throws {
        let mesh = try RoomNeutralIslandFixtures.combined("shells.vertex.outward", [
            try RoomNeutralIslandFixtures.box("shell.large", min: SIMD3(0, 0, 0), max: SIMD3(2, 2, 2)),
            try RoomNeutralIslandFixtures.box("shell.small", min: SIMD3(2, 2, 2), max: SIMD3(3, 3, 3))
        ])
        let output = try RoomNeutralSceneGenerator.assemble(
            [try closedPart(mesh)],
            materialIDs: Set(try pharmacy().materials.map(\.id))
        )
        XCTAssertEqual(output.meshes.map(\.mesh.name), ["shells.vertex.outward"])
        XCTAssertTrue(output.meshes[0].isClosedSolid)
    }

    private func closedPart(_ mesh: RoomNeutralMesh) throws -> RoomNeutralScenePart {
        RoomNeutralScenePart(
            kind: .wall,
            mesh: mesh,
            submeshMaterialIDs: [try Fixtures.identifier("mat.wall.paint")],
            isClosedSolid: true
        )
    }

    // MARK: Submesh partitions, tangent frames, and material bindings are checked at output

    private func box(_ name: String = "output.box") throws -> RoomNeutralMesh {
        try RoomNeutralMeshBuilder.box(name: name, materialSlot: 0, min: SIMD3(0, 0, 0), max: SIMD3(1, 1, 1))
    }

    /// The closed box part with its single submesh replaced by `ranges`, all bound to slot 0.
    private func partitioned(_ ranges: [(start: Int, count: Int)]) throws -> RoomNeutralScenePart {
        let base = try closedPart(try box())
        var mesh = base.mesh
        mesh.submeshes = ranges.map { RoomNeutralSubmesh(materialSlot: 0, indexStart: $0.start, indexCount: $0.count) }
        return RoomNeutralScenePart(
            kind: base.kind,
            mesh: mesh,
            submeshMaterialIDs: Array(repeating: base.submeshMaterialIDs[0], count: ranges.count),
            isClosedSolid: base.isClosedSolid,
            nodeName: base.nodeName
        )
    }

    func testOutputRejectsOverlappingGappedAndUnalignedSubmeshPartitions() throws {
        try assertOutputRejects([try partitioned([(0, 18), (0, 18)])], reason: "submeshes overlap")
        try assertOutputRejects([try partitioned([(0, 18), (9, 18)])], reason: "submeshes overlap")
        try assertOutputRejects([try partitioned([(0, 12), (18, 18)])], reason: "submeshes leave a gap")
        try assertOutputRejects([try partitioned([(0, 18)])], reason: "submeshes do not cover all indices")
        try assertOutputRejects([try partitioned([(0, 4), (4, 32)])], reason: "submesh range is not triangle aligned")
    }

    /// Unit tangent parallel to its unit normal passes the length rule but spans no bitangent.
    func testOutputRejectsParallelUnitTangentFrame() throws {
        let materialIDs = Set(try pharmacy().materials.map(\.id))
        let base = try closedPart(try box())
        try assertOutputRejects([mutated(base) { mesh in
            let normal = mesh.normals[0]
            mesh.tangents[0] = SIMD4(normal.x, normal.y, normal.z, 1)
        }], reason: "tangent frame is not orthogonal to its normal")
        XCTAssertNoThrow(try RoomNeutralSceneGenerator.assemble([base], materialIDs: materialIDs), "sharp box frames pass")
    }

    /// Every submesh needs a declared material. ACT tees have no exception: they draw the declared grid record.
    func testOutputRequiresDeclaredMaterialsForEverySubmesh() throws {
        let materialIDs = Set(try pharmacy().materials.map(\.id))
        let mesh = try box()
        let fixtureKind = RoomNeutralScenePart.Kind.fixture(try Fixtures.identifier("fixture.a"), .steelBody)
        let rejected: [(String, RoomNeutralScenePart.Kind)] = [
            ("wall", .wall),
            ("slab", .shell(.slab)),
            ("drywall panel", .shell(.drywallPanel)),
            ("ACT tile", .shell(.actTile)),
            ("ACT main tee", .shell(.actMainTee)),
            ("ACT cross tee", .shell(.actCrossTee)),
            ("fixture", fixtureKind)
        ]
        for (label, kind) in rejected {
            let part = RoomNeutralScenePart(kind: kind, mesh: mesh, submeshMaterialIDs: [nil], isClosedSolid: true)
            XCTAssertThrowsError(try RoomNeutralSceneGenerator.assemble([part], materialIDs: materialIDs), label) { error in
                XCTAssertEqual(
                    error as? RoomNeutralSceneError,
                    .invalidOutput(name: mesh.name, reason: "submesh has no declared material"),
                    label
                )
            }
        }
        let opening = RoomNeutralScenePart(kind: .opening(.jamb), mesh: mesh, submeshMaterialIDs: [nil], isClosedSolid: true)
        XCTAssertThrowsError(try RoomNeutralSceneGenerator.assemble([opening], materialIDs: materialIDs)) { error in
            XCTAssertEqual(error as? RoomNeutralSceneError, .openingMaterial(.unboundSubmesh(mesh: mesh.name)))
        }
    }

    // MARK: Valid boundary controls beside each failure still succeed

    func testValidBoundaryControlsBesideEachFailureStillSucceed() throws {
        let controls: [(String, RoomArchitecturalScene)] = [
            ("casing exactly meets the wall start", try wallScene(openings: [
                try portal("opening.start", offset: 3.5, width: 36, casing: 3.5)
            ])),
            ("casing exactly meets the wall end", try wallScene(openings: [
                try portal("opening.end", offset: 56.5, width: 36, casing: 3.5)
            ])),
            ("casing-free portal flush with the wall start", try wallScene(openings: [
                try portal("opening.flush", offset: 0, width: 36)
            ])),
            ("openings share a full-height jamb", try wallScene(openings: [
                try portal("opening.a", offset: 0, width: 36),
                try portal("opening.b", offset: 36, width: 36)
            ])),
            ("head exactly at the wall height", try wallScene(openings: [
                try Fixtures.opening(
                    "opening.top", host: "wall.ab", offsetInches: 24, widthInches: 36, headInches: 96, kind: zeroCasing
                )
            ]))
        ]
        for (label, scene) in controls {
            XCTAssertNoThrow(try RoomNeutralSceneGenerator.generate(scene), label)
        }
    }
}
