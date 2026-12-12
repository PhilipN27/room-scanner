import XCTest
import simd
import RoomScanCore
@testable import RoomScanStudio

final class ArchVizDependencyAdapterTests: XCTestCase {
    private func makeUnitBoxMesh(name: String = "unit-box") throws -> RoomNeutralMesh {
        // 6 faces * 4 vertices = 24 unshared vertices, 12 triangles = 36 indices.
        let faceSpecs: [(normal: SIMD3<Double>, tangent: SIMD4<Double>, corners: [SIMD3<Double>])] = [
            (SIMD3(0, 0, 1), SIMD4(1, 0, 0, 1), [SIMD3(0, 0, 1), SIMD3(1, 0, 1), SIMD3(1, 1, 1), SIMD3(0, 1, 1)]),
            (SIMD3(0, 0, -1), SIMD4(-1, 0, 0, 1), [SIMD3(1, 0, 0), SIMD3(0, 0, 0), SIMD3(0, 1, 0), SIMD3(1, 1, 0)]),
            (SIMD3(1, 0, 0), SIMD4(0, 0, -1, 1), [SIMD3(1, 0, 1), SIMD3(1, 0, 0), SIMD3(1, 1, 0), SIMD3(1, 1, 1)]),
            (SIMD3(-1, 0, 0), SIMD4(0, 0, 1, 1), [SIMD3(0, 0, 0), SIMD3(0, 0, 1), SIMD3(0, 1, 1), SIMD3(0, 1, 0)]),
            (SIMD3(0, 1, 0), SIMD4(1, 0, 0, 1), [SIMD3(0, 1, 1), SIMD3(1, 1, 1), SIMD3(1, 1, 0), SIMD3(0, 1, 0)]),
            (SIMD3(0, -1, 0), SIMD4(1, 0, 0, 1), [SIMD3(0, 0, 0), SIMD3(1, 0, 0), SIMD3(1, 0, 1), SIMD3(0, 0, 1)]),
        ]

        var positions: [SIMD3<Double>] = []
        var normals: [SIMD3<Double>] = []
        var tangents: [SIMD4<Double>] = []
        var uv0: [SIMD2<Double>] = []
        var indices: [UInt32] = []
        let quadUVs: [SIMD2<Double>] = [SIMD2(0, 0), SIMD2(1, 0), SIMD2(1, 1), SIMD2(0, 1)]

        for face in faceSpecs {
            let base = UInt32(positions.count)
            for (idx, corner) in face.corners.enumerated() {
                positions.append(corner)
                normals.append(face.normal)
                tangents.append(face.tangent)
                uv0.append(quadUVs[idx])
            }
            indices.append(contentsOf: [base, base + 1, base + 2, base, base + 2, base + 3])
        }

        return try RoomNeutralMesh(
            name: name,
            positions: positions,
            normals: normals,
            tangents: tangents,
            uv0: uv0,
            indices: indices,
            submeshes: [RoomNeutralSubmesh(materialSlot: 0, indexStart: 0, indexCount: indices.count)]
        )
    }

    private func makeTestMaterial() throws -> RoomPBRMaterial {
        let id = try RoomArchitecturalIdentifier(validating: "mat.test.epoxy")
        let albedoID = try RoomArchitecturalIdentifier(validating: "builtin.floor.epoxy-proxy-concrete")
        let uvScale = try RoomArchitecturalUVScale(widthMeters: 2.4384, heightMeters: 2.4384)
        return RoomPBRMaterial(
            id: id,
            displayName: "Test Clinical Epoxy",
            uvScale: uvScale,
            albedoResourceID: albedoID,
            baseColorTint: RoomPBRColor(red: 0.9, green: 0.92, blue: 0.94),
            normal: RoomPBRNormalChannel(strength: 1.0, mapResourceID: nil),
            roughness: RoomPBRScalarChannel(factor: 0.35, mapResourceID: nil),
            metallic: RoomPBRScalarChannel(factor: 0.05, mapResourceID: nil),
            opacity: 1.0,
            transmission: RoomPBRTransmission(indexOfRefraction: 1.52, amount: 0.0, roughness: 0.0),
            emission: RoomPBREmission(color: RoomPBRColor(red: 1.0, green: 0.95, blue: 0.9), intensityNits: 120.0, mapResourceID: nil)
        )
    }

    // MARK: - VAL-RENDER-001 & VAL-RENDER-003: Satin adapter boundary & typed fault translation

    func testSatinAdapterDescribesBackendAndPreparesGeometryAndMaterial() throws {
        let adapter: any ArchVizSceneRenderAdapting = RoomSatinRendererAdapter()
        let descriptor = try adapter.describeBackend()

        XCTAssertEqual(descriptor.backendIdentifier, RoomSatinRendererAdapter.backendIdentifier)
        XCTAssertEqual(descriptor.pinnedRevision, "a91c469f517cef1946d5ed4dd9771df4843a30ef")
        XCTAssertFalse(descriptor.metalDeviceName.isEmpty)
        XCTAssertEqual(descriptor.sampleCount, 1)

        let box = try makeUnitBoxMesh()
        let geomSummary = try adapter.prepareGeometry(from: box)
        XCTAssertEqual(geomSummary.meshName, "unit-box")
        XCTAssertEqual(geomSummary.sourceMeshDigest, box.digest)
        XCTAssertEqual(geomSummary.vertexCount, 24)
        XCTAssertEqual(geomSummary.indexCount, 36)
        XCTAssertEqual(geomSummary.triangleCount, 12)
        XCTAssertEqual(geomSummary.submeshCount, 1)
        XCTAssertEqual(geomSummary.boundsMin.x, 0, accuracy: 1e-5)
        XCTAssertEqual(geomSummary.boundsMax.x, 1, accuracy: 1e-5)

        let pbr = try makeTestMaterial()
        let matSummary = try adapter.prepareMaterial(from: pbr, finishID: "finish.floor.seamless-clinical-epoxy")
        XCTAssertEqual(matSummary.finishID, "finish.floor.seamless-clinical-epoxy")
        XCTAssertEqual(matSummary.metallic, 0.05, accuracy: 1e-5)
        XCTAssertEqual(matSummary.roughness, 0.35, accuracy: 1e-5)
        XCTAssertEqual(matSummary.indexOfRefraction, 1.52, accuracy: 1e-5)
    }

    func testSatinAdapterTranslatesInjectedFaultsToTypedRenderFaults() throws {
        let box = try makeUnitBoxMesh()
        let pbr = try makeTestMaterial()

        let unavailableAdapter = RoomSatinRendererAdapter(deviceProvider: { nil })
        XCTAssertThrowsError(try unavailableAdapter.describeBackend()) { error in
            XCTAssertEqual(error as? ArchVizRenderFault, .metalDeviceUnavailable)
        }

        let contextFaultAdapter = RoomSatinRendererAdapter(faultInjection: .contextCreationFailed("forced context failure"))
        XCTAssertThrowsError(try contextFaultAdapter.describeBackend()) { error in
            XCTAssertEqual(error as? ArchVizRenderFault, .satinContextCreationFailed(reason: "forced context failure"))
        }

        let geometryFaultAdapter = RoomSatinRendererAdapter(faultInjection: .geometryConversionFailed("forced buffer error"))
        XCTAssertThrowsError(try geometryFaultAdapter.prepareGeometry(from: box)) { error in
            XCTAssertEqual(
                error as? ArchVizRenderFault,
                .satinGeometryConversionFailed(meshName: "unit-box", reason: "forced buffer error")
            )
        }

        let materialFaultAdapter = RoomSatinRendererAdapter(faultInjection: .materialCreationFailed("forced shader failure"))
        XCTAssertThrowsError(try materialFaultAdapter.prepareMaterial(from: pbr, finishID: "finish.test")) { error in
            XCTAssertEqual(
                error as? ArchVizRenderFault,
                .satinMaterialCreationFailed(finishID: "finish.test", reason: "forced shader failure")
            )
        }

        let vendorFaultAdapter = RoomSatinRendererAdapter(
            faultInjection: .vendorRuntimeError(stage: "pipeline", message: "vendor pipeline boom")
        )
        XCTAssertThrowsError(try vendorFaultAdapter.prepareGeometry(from: box)) { error in
            guard let fault = error as? ArchVizRenderFault else {
                XCTFail("Expected ArchVizRenderFault, got \(type(of: error)): \(error)")
                return
            }
            XCTAssertEqual(fault, .satinRenderBackendFailed(stage: "pipeline", reason: "vendor pipeline boom"))
        }
    }

    // MARK: - VAL-RENDER-006: Narrow, memory-safe, app-typed xatlas wrapper

    func testXAtlasAdapterGeneratesValidOwnedUV1AndPreservesSourceAttributes() throws {
        let box = try makeUnitBoxMesh(name: "pharmacy-counter-box")
        let adapter: any ArchVizUVParameterizing = RoomXAtlasUVAdapter()
        let result = try adapter.parameterize(box, options: ArchVizUVParameterizationOptions(resolution: 256, padding: 2))

        XCTAssertEqual(result.meshName, "pharmacy-counter-box")
        XCTAssertEqual(result.sourceMeshDigest, box.digest)
        XCTAssertGreaterThan(result.atlasWidth, 0)
        XCTAssertGreaterThan(result.atlasHeight, 0)
        XCTAssertGreaterThan(result.chartCount, 0)
        XCTAssertGreaterThanOrEqual(result.vertexCount, box.positions.count)
        XCTAssertEqual(result.indices.count, box.indices.count)
        XCTAssertEqual(result.submeshes, box.submeshes)
        XCTAssertEqual(result.uv1.count, result.vertexCount)
        XCTAssertEqual(result.chartIndices.count, result.vertexCount)

        // Verify all UV1 coordinates are finite and normalized within [0, 1], and source attributes match xref.
        for i in 0..<result.vertexCount {
            let xref = Int(result.sourceVertexIndices[i])
            XCTAssertEqual(result.positions[i], box.positions[xref])
            XCTAssertEqual(result.normals[i], box.normals[xref])
            XCTAssertEqual(result.tangents[i], box.tangents[xref])
            XCTAssertEqual(result.uv0[i], box.uv0[xref])
            XCTAssertTrue(result.uv1[i].x.isFinite && result.uv1[i].y.isFinite)
            XCTAssertGreaterThanOrEqual(result.uv1[i].x, 0.0)
            XCTAssertLessThanOrEqual(result.uv1[i].x, 1.0)
            XCTAssertGreaterThanOrEqual(result.uv1[i].y, 0.0)
            XCTAssertLessThanOrEqual(result.uv1[i].y, 1.0)
        }

        // Verify distinct UV1 coordinates exist (not collapsed to a single point).
        let uniqueUVs = Set(result.uv1.map { "\($0.x.bitPattern):\($0.y.bitPattern)" })
        XCTAssertGreaterThan(uniqueUVs.count, 4)
    }

    func testXAtlasAdapterTranslatesInjectedAndInvalidFaultsWithoutPartialOutput() throws {
        let box = try makeUnitBoxMesh(name: "fault-box")

        let cases: [(RoomXAtlasUVAdapter.InjectedFault, ArchVizRenderFault)] = [
            (.atlasCreateNull, .uvAllocationFailed(meshName: "fault-box")),
            (.outputAllocationFailure, .uvAllocationFailed(meshName: "fault-box")),
            (.addMeshFailure, .uvParameterizationFailed(meshName: "fault-box", reason: "xatlas AddMesh failed")),
            (.emptyOutput, .uvOutputValidationFailed(meshName: "fault-box", reason: "xatlas produced empty output")),
            (.nonFiniteOutput, .uvOutputValidationFailed(meshName: "fault-box", reason: "xatlas produced non-finite UV coordinates")),
            (.cancelled, .uvParameterizationCancelled(meshName: "fault-box")),
            (.cppException, .uvParameterizationFailed(meshName: "fault-box", reason: "xatlas internal C++ wrapper failure")),
        ]

        for (injected, expected) in cases {
            let adapter = RoomXAtlasUVAdapter(faultInjection: injected)
            XCTAssertThrowsError(try adapter.parameterize(box)) { error in
                XCTAssertEqual(error as? ArchVizRenderFault, expected, "Mismatch for injected fault \(injected)")
            }
        }

        // Invalid options fail closed.
        let normalAdapter = RoomXAtlasUVAdapter()
        let badOptions = ArchVizUVParameterizationOptions(resolution: 32768, padding: 2)
        XCTAssertThrowsError(try normalAdapter.parameterize(box, options: badOptions)) { error in
            XCTAssertEqual(
                error as? ArchVizRenderFault,
                .invalidMeshInput(meshName: "fault-box", reason: "invalid mesh input or options")
            )
        }

        // Empty mesh fails closed before invoking xatlas.
        let emptyMesh = try RoomNeutralMesh(
            name: "empty-mesh",
            positions: [],
            normals: [],
            tangents: [],
            uv0: [],
            indices: [],
            submeshes: []
        )
        XCTAssertThrowsError(try normalAdapter.parameterize(emptyMesh)) { error in
            XCTAssertEqual(
                error as? ArchVizRenderFault,
                .invalidMeshInput(meshName: "empty-mesh", reason: "mesh has no vertices or triangle indices")
            )
        }
    }
}
