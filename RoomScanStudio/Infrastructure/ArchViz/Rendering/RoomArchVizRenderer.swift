import Foundation
import Metal
import MetalKit
import simd
import RoomScanCore

/// Structured result of an offscreen unified PBR viewport render, pairing real PNG bytes with
/// authoritative head/scene identity, renderer settings, and Metal validation state.
struct ArchVizOffscreenRenderOutput: Sendable {
    let pngData: Data
    let width: Int
    let height: Int
    let snapshotIdentity: ArchVizRenderSnapshotIdentity
    let purpose: ArchVizRenderPurpose
    let toneMapping: ArchVizToneMappingMode
    let hdri: RoomHDRI
    let twoPointCorrection: RoomCameraVerticalCorrection
    let sunEnabled: Bool
    let ghostVisible: Bool
    let ghostOpacity: Float?
    let rendererLabel: String
    let backendIdentifier: String
    let metalDeviceName: String
    let metalValidationEnabled: Bool
    let commandBufferStatusRawValue: UInt
    let preparedMeshCount: Int
    let preparedMaterialCount: Int
}

/// Unified Satin/Metal PBR viewport and offscreen renderer.
/// Consumes immutable `ArchVizRenderSnapshot` instances so interactive viewport frames and
/// offline render jobs share identical geometry, materials, lights, and head/scene identity.
final class RoomArchVizRenderer {
    static let rendererLabel = "satin-metal-unified-pbr-viewport"
    static let maxShadowTroffers = 8
    static let maxActiveTroffers = 16
    static let maxActiveStrips = 16
    static let maxActivePendants = 16
    static let maxEmissiveEmitters = 16

    enum InjectedFault: Equatable, Sendable {
        case none
        case metalDeviceUnavailable
        case shaderCompilationFailed(function: String, reason: String)
        case textureCreationFailed(resourceID: String, reason: String)
        case pipelineCreationFailed(pipeline: String, reason: String)
        case accelerationStructureFailed(reason: String)
        case allocationFailed(resource: String, byteCount: Int)
        case commandBufferFailed(stage: String, reason: String)
        case imageWriterFailed(format: String, reason: String)
        case cancelled(operation: String)
    }

    // MARK: - GPU Buffer Layouts (matching RoomArchVizShaders.metal 1:1)

    private struct GPUVertex {
        var position: SIMD4<Float>
        var normal: SIMD4<Float>
        var tangent: SIMD4<Float>
        var uvAndAux: SIMD4<Float>
    }

    private struct GPUGhostVertex {
        var position: SIMD4<Float>
        var normal: SIMD4<Float>
        var color: SIMD4<Float>
    }

    private struct GPUFrameUniforms {
        var viewProjection: simd_float4x4
        var viewMatrix: simd_float4x4
        var invViewProjection: simd_float4x4
        var sunViewProjection: simd_float4x4
        var cameraPosition: SIMD4<Float>
        var sunDirectionAndEnabled: SIMD4<Float>
        var sunColorAndIntensity: SIMD4<Float>
        var environmentParams: SIMD4<Float>
        var viewportAndCounts: SIMD4<Float>
        var auxCounts: SIMD4<Float>
        var ghostParams: SIMD4<Float>
    }

    private struct GPUMaterialUniforms {
        var baseColorTintAndOpacity: SIMD4<Float>
        var pbrFactors: SIMD4<Float>
        var transmissionParams: SIMD4<Float>
        var emissionColorAndNits: SIMD4<Float>
        var uvScaleAndFlags: SIMD4<Float>
    }

    private struct GPUTrofferLight {
        var shadowViewProjection: simd_float4x4
        var centerAndHalfWidth: SIMD4<Float>
        var rightAndHalfLength: SIMD4<Float>
        var forwardAndPower: SIMD4<Float>
        var colorAndShadowIndex: SIMD4<Float>
        var shadowParams: SIMD4<Float>
    }

    private struct GPUStripLight {
        var startAndPower: SIMD4<Float>
        var endAndRadius: SIMD4<Float>
        var colorAndUnused: SIMD4<Float>
    }

    private struct GPUPendantLight {
        var positionAndPower: SIMD4<Float>
        var colorAndRadius: SIMD4<Float>
    }

    private struct GPUEmissiveEmitter {
        var positionAndRadius: SIMD4<Float>
        var radianceAndUnused: SIMD4<Float>
    }

    private struct GPUDrawItem {
        let vertexBuffer: MTLBuffer
        let indexBuffer: MTLBuffer
        let indexStart: Int
        let indexCount: Int
        let materialUniforms: GPUMaterialUniforms
        let albedoTexture: MTLTexture
        let normalTexture: MTLTexture
        let roughnessTexture: MTLTexture
        let isTransmissive: Bool
        let isCeilingShadowExcluded: Bool
    }

    private struct GPUGhostMesh {
        let vertexBuffer: MTLBuffer
        let indexBuffer: MTLBuffer
        let indexCount: Int
    }

    private struct PipelineBundle {
        let shadowPipeline: MTLRenderPipelineState
        let opaquePipeline: MTLRenderPipelineState
        let skyboxPipeline: MTLRenderPipelineState
        let transmissionPipeline: MTLRenderPipelineState
        let ghostPipeline: MTLRenderPipelineState
        let tonemapPipeline: MTLRenderPipelineState
        let bloomExtractPipeline: MTLComputePipelineState
        let bloomBlurHPipeline: MTLComputePipelineState
        let bloomBlurVPipeline: MTLComputePipelineState
        let depthWriteState: MTLDepthStencilState
        let depthReadOnlyLessEqualState: MTLDepthStencilState
        let depthDisabledState: MTLDepthStencilState
        let surfaceSampler: MTLSamplerState
        let envSampler: MTLSamplerState
        let shadowSampler: MTLSamplerState
        let clampLinearMipSampler: MTLSamplerState
    }

    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let library: MTLLibrary
    private let satinAdapter: RoomSatinRendererAdapter
    private let textureLibrary: ArchVizTextureLibrary
    private let pipelines: PipelineBundle
    private let faultInjection: InjectedFault

    init(
        deviceProvider: @escaping () -> MTLDevice? = { MTLCreateSystemDefaultDevice() },
        bundle: Bundle = Bundle(for: ArchVizResourceCatalog.self),
        catalog: ArchVizResourceCatalog? = nil,
        faultInjection: InjectedFault = .none
    ) throws {
        self.faultInjection = faultInjection

        if case .metalDeviceUnavailable = faultInjection {
            throw ArchVizRenderFault.metalDeviceUnavailable
        }
        guard let device = deviceProvider() else {
            throw ArchVizRenderFault.metalDeviceUnavailable
        }
        guard let commandQueue = device.makeCommandQueue() else {
            throw ArchVizRenderFault.commandBufferFailed(stage: "init", reason: "failed to create MTLCommandQueue")
        }
        if case .shaderCompilationFailed(let fn, let reason) = faultInjection {
            throw ArchVizRenderFault.shaderCompilationFailed(function: fn, reason: reason)
        }

        let library: MTLLibrary
        do {
            library = try device.makeDefaultLibrary(bundle: bundle)
        } catch {
            throw ArchVizRenderFault.shaderCompilationFailed(
                function: "default.metallib",
                reason: "failed to load Metal shader library from app bundle: \(error.localizedDescription)"
            )
        }

        let resolvedCatalog: ArchVizResourceCatalog
        if let catalog {
            resolvedCatalog = catalog
        } else {
            do {
                resolvedCatalog = try ArchVizResourceCatalog(bundle: bundle)
            } catch {
                throw ArchVizRenderFault.textureCreationFailed(
                    resourceID: ArchVizResourceCatalog.manifestFileName,
                    reason: "failed to load bundled ArchViz resource catalog: \(error)"
                )
            }
        }

        let textureFault: ArchVizTextureLibrary.InjectedFault
        switch faultInjection {
        case .textureCreationFailed(let id, let reason):
            textureFault = .textureCreationFailed(resourceID: id, reason: reason)
        case .allocationFailed(let resource, let bytes):
            textureFault = .allocationFailed(resource: resource, byteCount: bytes)
        default:
            textureFault = .none
        }

        self.device = device
        self.commandQueue = commandQueue
        self.library = library
        self.satinAdapter = RoomSatinRendererAdapter(
            deviceProvider: { device },
            sampleCount: 1,
            colorPixelFormat: .bgra8Unorm_srgb,
            depthPixelFormat: .depth32Float
        )
        self.textureLibrary = try ArchVizTextureLibrary(
            device: device,
            commandQueue: commandQueue,
            library: library,
            catalog: resolvedCatalog,
            faultInjection: textureFault
        )
        self.pipelines = try Self.makePipelines(device: device, library: library, faultInjection: faultInjection)
    }

    var metalDeviceName: String { device.name }

    static var isMetalValidationEnabled: Bool {
        let env = ProcessInfo.processInfo.environment
        return env["METAL_DEVICE_WRAPPER_TYPE"] == "1" || env["MTL_SHADER_VALIDATION"] == "1"
    }

    /// Validates hardware acceleration structure readiness when requested by path-tracing or fault checks,
    /// translating unsupported/faulted states into a typed `ArchVizRenderFault.accelerationStructureFailed`.
    func validateAccelerationStructureSupport(requireHardwareRT: Bool = false) throws {
        if case .accelerationStructureFailed(let reason) = faultInjection {
            throw ArchVizRenderFault.accelerationStructureFailed(reason: reason)
        }
        if requireHardwareRT && !device.supportsRaytracing {
            throw ArchVizRenderFault.accelerationStructureFailed(
                reason: "Metal device '\(device.name)' does not support hardware ray-tracing acceleration structures"
            )
        }
    }

    /// Renders an immutable composed-scene snapshot offscreen via Satin+Metal and encodes real PNG bytes.
    func renderOffscreen(
        _ snapshot: ArchVizRenderSnapshot,
        width: Int,
        height: Int
    ) throws -> ArchVizOffscreenRenderOutput {
        guard width >= 16, height >= 16, width <= 4096, height <= 4096 else {
            throw ArchVizRenderFault.invalidRenderParameters(
                reason: "offscreen dimensions \(width)x\(height) must be within 16...4096"
            )
        }
        try checkPreRenderFaults(stage: "offscreen-render")

        // Prepare/validate scene geometry & PBR materials through the narrow Satin adapter.
        let satinSummary = try satinAdapter.prepareScene(
            meshes: snapshot.neutralScene.meshes,
            materialsByID: snapshot.materialsByID
        )

        // Allocate shared BGRA8 sRGB output target for CPU readback & PNG encoding.
        let outDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm_srgb,
            width: width,
            height: height,
            mipmapped: false
        )
        outDesc.usage = [.renderTarget, .shaderRead]
        outDesc.storageMode = .shared
        guard let outputTexture = device.makeTexture(descriptor: outDesc) else {
            throw ArchVizRenderFault.allocationFailed(resource: "offscreen-bgra8-target", byteCount: width * height * 4)
        }

        let cmdStatus = try executeRenderGraph(
            snapshot: snapshot,
            satinSummary: satinSummary,
            outputTexture: outputTexture,
            width: width,
            height: height,
            drawableToPresent: nil
        )

        let bytesPerRow = width * 4
        var bgra = [UInt8](repeating: 0, count: bytesPerRow * height)
        outputTexture.getBytes(
            &bgra,
            bytesPerRow: bytesPerRow,
            from: MTLRegionMake2D(0, 0, width, height),
            mipmapLevel: 0
        )

        let writerFault: String?
        if case .imageWriterFailed(_, let reason) = faultInjection {
            writerFault = reason
        } else {
            writerFault = nil
        }
        let pngData = try ArchVizImageCodecAndAnalysis.encodeBGRA8ToPNG(
            bgraBytes: bgra,
            width: width,
            height: height,
            bytesPerRow: bytesPerRow,
            injectWriterFailure: writerFault
        )

        let effectiveGhost = snapshot.effectiveGhostUnderlay
        return ArchVizOffscreenRenderOutput(
            pngData: pngData,
            width: width,
            height: height,
            snapshotIdentity: snapshot.identity,
            purpose: snapshot.purpose,
            toneMapping: snapshot.toneMapping,
            hdri: snapshot.effectiveHDRI,
            twoPointCorrection: snapshot.camera.verticalCorrection,
            sunEnabled: snapshot.sunEnabled,
            ghostVisible: effectiveGhost != nil,
            ghostOpacity: effectiveGhost?.opacity,
            rendererLabel: Self.rendererLabel,
            backendIdentifier: satinSummary.backend.backendIdentifier,
            metalDeviceName: device.name,
            metalValidationEnabled: Self.isMetalValidationEnabled,
            commandBufferStatusRawValue: cmdStatus.rawValue,
            preparedMeshCount: satinSummary.geometries.count,
            preparedMaterialCount: satinSummary.materials.count
        )
    }

    /// Renders an immutable snapshot live into an interactive `MTKView` drawable using the exact same pipeline.
    func render(snapshot: ArchVizRenderSnapshot, into view: MTKView) throws {
        try checkPreRenderFaults(stage: "viewport-draw")
        guard let drawable = view.currentDrawable else { return }
        let width = drawable.texture.width
        let height = drawable.texture.height
        guard width >= 16, height >= 16 else { return }

        let satinSummary = try satinAdapter.prepareScene(
            meshes: snapshot.neutralScene.meshes,
            materialsByID: snapshot.materialsByID
        )
        _ = try executeRenderGraph(
            snapshot: snapshot,
            satinSummary: satinSummary,
            outputTexture: drawable.texture,
            width: width,
            height: height,
            drawableToPresent: drawable
        )
    }

    // MARK: - Render Graph Execution

    private func executeRenderGraph(
        snapshot: ArchVizRenderSnapshot,
        satinSummary: ArchVizPreparedSceneSummary,
        outputTexture: MTLTexture,
        width: Int,
        height: Int,
        drawableToPresent: CAMetalDrawable?
    ) throws -> MTLCommandBufferStatus {
        let envTextures = try textureLibrary.environmentTextures(for: snapshot.effectiveHDRI)
        let (drawItems, emissiveEmitters) = try buildDrawItems(snapshot: snapshot)
        let ghostMesh = try buildGhostMesh(snapshot.effectiveGhostUnderlay)

        let aspect = Float(width) / Float(max(height, 1))
        let viewMat = snapshot.camera.viewMatrix()
        let vpMat = snapshot.camera.viewProjectionMatrix(aspectRatio: aspect)
        let invVP = simd_inverse(vpMat)

        let sunDir = Self.sunDirection(
            azimuthDegrees: snapshot.lightingRig.daylight.sunAzimuthDegrees,
            elevationDegrees: snapshot.lightingRig.daylight.sunElevationDegrees
        )
        let sunVP = Self.makeSunShadowViewProjection(
            sunDir: sunDir,
            boundsMin: satinSummary.sceneBoundsMin,
            boundsMax: satinSummary.sceneBoundsMax
        )
        let sunColor = Self.sunColor(elevationDegrees: snapshot.lightingRig.daylight.sunElevationDegrees)

        let gpuTroffers = Self.buildGPUTrofferLights(from: snapshot.lightingRig.troffers)
        let gpuStrips = Self.buildGPUStripLights(from: snapshot.lightingRig.strips)
        let gpuPendants = Self.buildGPUPendantLights(from: snapshot.lightingRig.pendants)

        let trofferBuffer = try makeStorageBuffer(
            gpuTroffers.isEmpty ? [Self.zeroTroffer] : gpuTroffers,
            label: "troffer-lights"
        )
        let stripBuffer = try makeStorageBuffer(
            gpuStrips.isEmpty ? [Self.zeroStrip] : gpuStrips,
            label: "strip-lights"
        )
        let pendantBuffer = try makeStorageBuffer(
            gpuPendants.isEmpty ? [Self.zeroPendant] : gpuPendants,
            label: "pendant-lights"
        )
        let emissiveBuffer = try makeStorageBuffer(
            emissiveEmitters.isEmpty ? [Self.zeroEmissiveEmitter] : emissiveEmitters,
            label: "emissive-emitters"
        )

        let hasEmissive = !emissiveEmitters.isEmpty
        var frameUniforms = GPUFrameUniforms(
            viewProjection: vpMat,
            viewMatrix: viewMat,
            invViewProjection: invVP,
            sunViewProjection: sunVP,
            cameraPosition: SIMD4<Float>(
                Float(snapshot.camera.position.x),
                Float(snapshot.camera.position.y),
                Float(snapshot.camera.position.z),
                pow(2.0, snapshot.exposureEV)
            ),
            sunDirectionAndEnabled: SIMD4<Float>(sunDir.x, sunDir.y, sunDir.z, snapshot.sunEnabled ? 1.0 : 0.0),
            sunColorAndIntensity: SIMD4<Float>(sunColor.x, sunColor.y, sunColor.z, 7.5),
            environmentParams: SIMD4<Float>(
                snapshot.environmentIntensity,
                snapshot.environmentRotationRadians,
                snapshot.toneMapping.shaderIndex,
                hasEmissive ? 0.28 : 0.0
            ),
            viewportAndCounts: SIMD4<Float>(
                Float(width),
                Float(height),
                Float(gpuTroffers.count),
                Float(gpuStrips.count)
            ),
            auxCounts: SIMD4<Float>(
                Float(gpuPendants.count),
                Float(emissiveEmitters.count),
                0.0022,
                3.2
            ),
            ghostParams: SIMD4<Float>(snapshot.effectiveGhostUnderlay?.opacity ?? 0.0, 0, 0, 0)
        )

        // Allocate intermediate render targets (HDR linear color, depth, shadow maps, background copy, bloom)
        let hdrTex = try makeRenderTarget(pixelFormat: .rgba16Float, width: width, height: height, mipmapped: false, label: "hdr-color")
        let depthTex = try makeRenderTarget(pixelFormat: .depth32Float, width: width, height: height, mipmapped: false, label: "main-depth")
        let sunShadowTex = try makeRenderTarget(pixelFormat: .depth32Float, width: 1024, height: 1024, mipmapped: false, label: "sun-shadow")
        let trofferShadowArray = try makeDepthArrayTarget(width: 512, height: 512, arrayLength: Self.maxShadowTroffers, label: "troffer-shadows")

        let hasTransmissive = drawItems.contains { $0.isTransmissive }
        let bgCopyTex: MTLTexture? = hasTransmissive
            ? try makeRenderTarget(pixelFormat: .rgba16Float, width: width, height: height, mipmapped: true, label: "bg-copy-hdr")
            : nil

        let bloomW = max(8, width / 2)
        let bloomH = max(8, height / 2)
        let bloomA: MTLTexture? = hasEmissive ? try makeComputeTarget(width: bloomW, height: bloomH, label: "bloom-a") : nil
        let bloomB: MTLTexture? = hasEmissive ? try makeComputeTarget(width: bloomW, height: bloomH, label: "bloom-b") : nil

        if case .commandBufferFailed(let stage, let reason) = faultInjection {
            throw ArchVizRenderFault.commandBufferFailed(stage: stage, reason: reason)
        }
        guard let cmdBuf = commandQueue.makeCommandBuffer() else {
            throw ArchVizRenderFault.commandBufferFailed(stage: "frame", reason: "makeCommandBuffer returned nil")
        }

        // Pass 1: Directional sun depth shadow pass
        do {
            let rp = MTLRenderPassDescriptor()
            rp.depthAttachment.texture = sunShadowTex
            rp.depthAttachment.loadAction = .clear
            rp.depthAttachment.storeAction = .store
            rp.depthAttachment.clearDepth = 1.0
            guard let enc = cmdBuf.makeRenderCommandEncoder(descriptor: rp) else {
                throw ArchVizRenderFault.commandBufferFailed(stage: "sun-shadow", reason: "failed to create encoder")
            }
            if snapshot.sunEnabled {
                enc.setRenderPipelineState(pipelines.shadowPipeline)
                enc.setDepthStencilState(pipelines.depthWriteState)
                enc.setCullMode(.none)
                enc.setDepthBias(1.5, slopeScale: 2.0, clamp: 0.01)
                var lightVP = sunVP
                enc.setVertexBytes(&lightVP, length: MemoryLayout<simd_float4x4>.stride, index: 1)
                for item in drawItems where !item.isTransmissive {
                    enc.setVertexBuffer(item.vertexBuffer, offset: 0, index: 0)
                    enc.drawIndexedPrimitives(
                        type: .triangle,
                        indexCount: item.indexCount,
                        indexType: .uint32,
                        indexBuffer: item.indexBuffer,
                        indexBufferOffset: item.indexStart * MemoryLayout<UInt32>.stride
                    )
                }
            }
            enc.endEncoding()
        }

        // Pass 2: Area troffer depth shadow passes (up to 8 slices)
        let shadowTrofferCount = min(gpuTroffers.count, Self.maxShadowTroffers)
        for slice in 0..<Self.maxShadowTroffers {
            let rp = MTLRenderPassDescriptor()
            rp.depthAttachment.texture = trofferShadowArray
            rp.depthAttachment.slice = slice
            rp.depthAttachment.loadAction = .clear
            rp.depthAttachment.storeAction = .store
            rp.depthAttachment.clearDepth = 1.0
            guard let enc = cmdBuf.makeRenderCommandEncoder(descriptor: rp) else {
                throw ArchVizRenderFault.commandBufferFailed(stage: "troffer-shadow-\(slice)", reason: "failed to create encoder")
            }
            if slice < shadowTrofferCount {
                enc.setRenderPipelineState(pipelines.shadowPipeline)
                enc.setDepthStencilState(pipelines.depthWriteState)
                enc.setCullMode(.none)
                enc.setDepthBias(1.0, slopeScale: 1.5, clamp: 0.01)
                var lightVP = gpuTroffers[slice].shadowViewProjection
                enc.setVertexBytes(&lightVP, length: MemoryLayout<simd_float4x4>.stride, index: 1)
                for item in drawItems where !item.isTransmissive && !item.isCeilingShadowExcluded {
                    enc.setVertexBuffer(item.vertexBuffer, offset: 0, index: 0)
                    enc.drawIndexedPrimitives(
                        type: .triangle,
                        indexCount: item.indexCount,
                        indexType: .uint32,
                        indexBuffer: item.indexBuffer,
                        indexBufferOffset: item.indexStart * MemoryLayout<UInt32>.stride
                    )
                }
            }
            enc.endEncoding()
        }

        // Pass 3: Opaque PBR + Skybox pass into linear HDR target
        do {
            let rp = MTLRenderPassDescriptor()
            rp.colorAttachments[0].texture = hdrTex
            rp.colorAttachments[0].loadAction = .clear
            rp.colorAttachments[0].storeAction = .store
            rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
            rp.depthAttachment.texture = depthTex
            rp.depthAttachment.loadAction = .clear
            rp.depthAttachment.storeAction = .store
            rp.depthAttachment.clearDepth = 1.0

            guard let enc = cmdBuf.makeRenderCommandEncoder(descriptor: rp) else {
                throw ArchVizRenderFault.commandBufferFailed(stage: "opaque-pbr", reason: "failed to create encoder")
            }
            enc.setRenderPipelineState(pipelines.opaquePipeline)
            enc.setDepthStencilState(pipelines.depthWriteState)
            enc.setCullMode(.none)
            enc.setVertexBytes(&frameUniforms, length: MemoryLayout<GPUFrameUniforms>.stride, index: 1)
            enc.setFragmentBytes(&frameUniforms, length: MemoryLayout<GPUFrameUniforms>.stride, index: 1)
            enc.setFragmentBuffer(trofferBuffer, offset: 0, index: 3)
            enc.setFragmentBuffer(stripBuffer, offset: 0, index: 4)
            enc.setFragmentBuffer(pendantBuffer, offset: 0, index: 5)
            enc.setFragmentBuffer(emissiveBuffer, offset: 0, index: 6)
            enc.setFragmentTexture(envTextures.irradiance, index: 3)
            enc.setFragmentTexture(envTextures.prefilteredSpecular, index: 4)
            enc.setFragmentTexture(sunShadowTex, index: 5)
            enc.setFragmentTexture(trofferShadowArray, index: 6)
            enc.setFragmentSamplerState(pipelines.surfaceSampler, index: 0)
            enc.setFragmentSamplerState(pipelines.envSampler, index: 1)
            enc.setFragmentSamplerState(pipelines.shadowSampler, index: 2)

            for item in drawItems where !item.isTransmissive {
                var matUniforms = item.materialUniforms
                enc.setVertexBuffer(item.vertexBuffer, offset: 0, index: 0)
                enc.setFragmentBytes(&matUniforms, length: MemoryLayout<GPUMaterialUniforms>.stride, index: 2)
                enc.setFragmentTexture(item.albedoTexture, index: 0)
                enc.setFragmentTexture(item.normalTexture, index: 1)
                enc.setFragmentTexture(item.roughnessTexture, index: 2)
                enc.drawIndexedPrimitives(
                    type: .triangle,
                    indexCount: item.indexCount,
                    indexType: .uint32,
                    indexBuffer: item.indexBuffer,
                    indexBufferOffset: item.indexStart * MemoryLayout<UInt32>.stride
                )
            }

            // Skybox backdrop at depth = 1.0 (only visible through openings / outside walls)
            enc.setRenderPipelineState(pipelines.skyboxPipeline)
            enc.setDepthStencilState(pipelines.depthReadOnlyLessEqualState)
            enc.setFragmentBytes(&frameUniforms, length: MemoryLayout<GPUFrameUniforms>.stride, index: 1)
            enc.setFragmentTexture(envTextures.equirectangular, index: 0)
            enc.setFragmentSamplerState(pipelines.envSampler, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

            enc.endEncoding()
        }

        // Pass 4: Copy opaque+skybox HDR to mipmapped background texture + draw transmissive glass
        if let bgCopyTex {
            guard let blit = cmdBuf.makeBlitCommandEncoder() else {
                throw ArchVizRenderFault.commandBufferFailed(stage: "transmission-bg-copy", reason: "failed to create blit encoder")
            }
            blit.copy(
                from: hdrTex,
                sourceSlice: 0,
                sourceLevel: 0,
                sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                sourceSize: MTLSize(width: width, height: height, depth: 1),
                to: bgCopyTex,
                destinationSlice: 0,
                destinationLevel: 0,
                destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0)
            )
            if bgCopyTex.mipmapLevelCount > 1 {
                blit.generateMipmaps(for: bgCopyTex)
            }
            blit.endEncoding()

            let rp = MTLRenderPassDescriptor()
            rp.colorAttachments[0].texture = hdrTex
            rp.colorAttachments[0].loadAction = .load
            rp.colorAttachments[0].storeAction = .store
            rp.depthAttachment.texture = depthTex
            rp.depthAttachment.loadAction = .load
            rp.depthAttachment.storeAction = .store
            guard let enc = cmdBuf.makeRenderCommandEncoder(descriptor: rp) else {
                throw ArchVizRenderFault.commandBufferFailed(stage: "transmission-pass", reason: "failed to create encoder")
            }
            enc.setRenderPipelineState(pipelines.transmissionPipeline)
            enc.setDepthStencilState(pipelines.depthWriteState)
            enc.setCullMode(.none)
            enc.setVertexBytes(&frameUniforms, length: MemoryLayout<GPUFrameUniforms>.stride, index: 1)
            enc.setFragmentBytes(&frameUniforms, length: MemoryLayout<GPUFrameUniforms>.stride, index: 1)
            enc.setFragmentBuffer(trofferBuffer, offset: 0, index: 3)
            enc.setFragmentBuffer(stripBuffer, offset: 0, index: 4)
            enc.setFragmentBuffer(pendantBuffer, offset: 0, index: 5)
            enc.setFragmentBuffer(emissiveBuffer, offset: 0, index: 6)
            enc.setFragmentTexture(envTextures.irradiance, index: 3)
            enc.setFragmentTexture(envTextures.prefilteredSpecular, index: 4)
            enc.setFragmentTexture(sunShadowTex, index: 5)
            enc.setFragmentTexture(trofferShadowArray, index: 6)
            enc.setFragmentTexture(bgCopyTex, index: 7)
            enc.setFragmentSamplerState(pipelines.surfaceSampler, index: 0)
            enc.setFragmentSamplerState(pipelines.envSampler, index: 1)
            enc.setFragmentSamplerState(pipelines.shadowSampler, index: 2)
            enc.setFragmentSamplerState(pipelines.clampLinearMipSampler, index: 3)

            for item in drawItems where item.isTransmissive {
                var matUniforms = item.materialUniforms
                enc.setVertexBuffer(item.vertexBuffer, offset: 0, index: 0)
                enc.setFragmentBytes(&matUniforms, length: MemoryLayout<GPUMaterialUniforms>.stride, index: 2)
                enc.setFragmentTexture(item.albedoTexture, index: 0)
                enc.setFragmentTexture(item.normalTexture, index: 1)
                enc.setFragmentTexture(item.roughnessTexture, index: 2)
                enc.drawIndexedPrimitives(
                    type: .triangle,
                    indexCount: item.indexCount,
                    indexType: .uint32,
                    indexBuffer: item.indexBuffer,
                    indexBufferOffset: item.indexStart * MemoryLayout<UInt32>.stride
                )
            }
            enc.endEncoding()
        }

        // Pass 5: Emissive HDR Bloom compute pass (adds optical glow halo around emissive lenses/signs)
        var finalBloomTexture = textureLibrary.fallbackBlackBloom
        if let bloomA, let bloomB {
            guard let compute = cmdBuf.makeComputeCommandEncoder() else {
                throw ArchVizRenderFault.commandBufferFailed(stage: "emissive-bloom", reason: "failed to create compute encoder")
            }
            let tg = MTLSize(width: 8, height: 8, depth: 1)
            let groups = MTLSize(
                width: (bloomW + tg.width - 1) / tg.width,
                height: (bloomH + tg.height - 1) / tg.height,
                depth: 1
            )

            compute.setComputePipelineState(pipelines.bloomExtractPipeline)
            compute.setTexture(hdrTex, index: 0)
            compute.setTexture(bloomA, index: 1)
            compute.setSamplerState(pipelines.clampLinearMipSampler, index: 0)
            compute.dispatchThreadgroups(groups, threadsPerThreadgroup: tg)

            for _ in 0..<2 {
                compute.setComputePipelineState(pipelines.bloomBlurHPipeline)
                compute.setTexture(bloomA, index: 0)
                compute.setTexture(bloomB, index: 1)
                compute.setSamplerState(pipelines.clampLinearMipSampler, index: 0)
                compute.dispatchThreadgroups(groups, threadsPerThreadgroup: tg)

                compute.setComputePipelineState(pipelines.bloomBlurVPipeline)
                compute.setTexture(bloomB, index: 0)
                compute.setTexture(bloomA, index: 1)
                compute.setSamplerState(pipelines.clampLinearMipSampler, index: 0)
                compute.dispatchThreadgroups(groups, threadsPerThreadgroup: tg)
            }

            compute.endEncoding()
            finalBloomTexture = bloomA
        }

        // Pass 6: Optional Capture Ghost Underlay pass (viewport-only; excluded from offline final renders)
        if let ghostMesh {
            let rp = MTLRenderPassDescriptor()
            rp.colorAttachments[0].texture = hdrTex
            rp.colorAttachments[0].loadAction = .load
            rp.colorAttachments[0].storeAction = .store
            rp.depthAttachment.texture = depthTex
            rp.depthAttachment.loadAction = .load
            rp.depthAttachment.storeAction = .store
            guard let enc = cmdBuf.makeRenderCommandEncoder(descriptor: rp) else {
                throw ArchVizRenderFault.commandBufferFailed(stage: "ghost-underlay", reason: "failed to create encoder")
            }
            enc.setRenderPipelineState(pipelines.ghostPipeline)
            enc.setDepthStencilState(pipelines.depthReadOnlyLessEqualState)
            enc.setCullMode(.none)
            enc.setDepthBias(-1.0, slopeScale: -1.0, clamp: -0.002)
            enc.setVertexBuffer(ghostMesh.vertexBuffer, offset: 0, index: 0)
            enc.setVertexBytes(&frameUniforms, length: MemoryLayout<GPUFrameUniforms>.stride, index: 1)
            enc.setFragmentBytes(&frameUniforms, length: MemoryLayout<GPUFrameUniforms>.stride, index: 1)
            enc.drawIndexedPrimitives(
                type: .triangle,
                indexCount: ghostMesh.indexCount,
                indexType: .uint32,
                indexBuffer: ghostMesh.indexBuffer,
                indexBufferOffset: 0
            )
            enc.endEncoding()
        }

        // Pass 7: Tone Mapping (AgX / ACES / Linear) -> .bgra8Unorm_srgb output
        do {
            let rp = MTLRenderPassDescriptor()
            rp.colorAttachments[0].texture = outputTexture
            rp.colorAttachments[0].loadAction = .clear
            rp.colorAttachments[0].storeAction = .store
            rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
            guard let enc = cmdBuf.makeRenderCommandEncoder(descriptor: rp) else {
                throw ArchVizRenderFault.commandBufferFailed(stage: "tonemap", reason: "failed to create encoder")
            }
            enc.setRenderPipelineState(pipelines.tonemapPipeline)
            enc.setDepthStencilState(pipelines.depthDisabledState)
            enc.setFragmentBytes(&frameUniforms, length: MemoryLayout<GPUFrameUniforms>.stride, index: 1)
            enc.setFragmentTexture(hdrTex, index: 0)
            enc.setFragmentTexture(finalBloomTexture, index: 1)
            enc.setFragmentSamplerState(pipelines.clampLinearMipSampler, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            enc.endEncoding()
        }

        if let drawableToPresent {
            cmdBuf.present(drawableToPresent)
            cmdBuf.commit()
            return .committed
        }

        cmdBuf.commit()
        cmdBuf.waitUntilCompleted()

        guard cmdBuf.status == .completed, cmdBuf.error == nil else {
            throw ArchVizRenderFault.commandBufferFailed(
                stage: "offscreen-commit",
                reason: cmdBuf.error?.localizedDescription ?? "command buffer exited with status \(cmdBuf.status.rawValue)"
            )
        }
        return cmdBuf.status
    }

    // MARK: - Scene Upload & Light Packing

    private func buildDrawItems(snapshot: ArchVizRenderSnapshot) throws -> ([GPUDrawItem], [GPUEmissiveEmitter]) {
        var drawItems: [GPUDrawItem] = []
        var emissiveEmitters: [GPUEmissiveEmitter] = []

        for sceneMesh in snapshot.neutralScene.meshes {
            let mesh = sceneMesh.mesh
            var gpuVerts: [GPUVertex] = []
            gpuVerts.reserveCapacity(mesh.positions.count)
            for i in 0..<mesh.positions.count {
                let p = mesh.positions[i]
                let n = mesh.normals[i]
                let t = mesh.tangents[i]
                let uv = mesh.uv0[i]
                gpuVerts.append(GPUVertex(
                    position: SIMD4<Float>(Float(p.x), Float(p.y), Float(p.z), 1),
                    normal: SIMD4<Float>(Float(n.x), Float(n.y), Float(n.z), 0),
                    tangent: SIMD4<Float>(Float(t.x), Float(t.y), Float(t.z), Float(t.w)),
                    uvAndAux: SIMD4<Float>(Float(uv.x), Float(uv.y), 0, 0)
                ))
            }

            let vBuf = try makeStorageBuffer(gpuVerts, label: "vbuf:\(mesh.name)")
            let iBuf = try makeStorageBuffer(mesh.indices, label: "ibuf:\(mesh.name)")

            let isCeilingExcluded: Bool
            if case .shell(let shellKind) = sceneMesh.kind {
                switch shellKind {
                case .drywallPanel, .exposedPlenum, .actTile, .actMainTee, .actCrossTee:
                    isCeilingExcluded = true
                case .slab, .coveBase, .rectangularColumn, .roundColumn, .chase, .soffit:
                    isCeilingExcluded = false
                }
            } else {
                isCeilingExcluded = false
            }

            for (subIdx, submesh) in mesh.submeshes.enumerated() {
                guard subIdx < sceneMesh.submeshMaterialIDs.count,
                      let matID = sceneMesh.submeshMaterialIDs[subIdx],
                      let material = snapshot.materialsByID[matID] else {
                    throw ArchVizRenderFault.satinMaterialCreationFailed(
                        finishID: mesh.name,
                        reason: "submesh \(subIdx) references an unresolved material identifier"
                    )
                }

                let albedoTex = try textureLibrary.surfaceTexture(resourceID: material.albedoResourceID.rawValue, role: "albedo")
                let normalTex: MTLTexture
                let hasNormalMap: Float
                if let normalID = material.normal.mapResourceID {
                    normalTex = try textureLibrary.surfaceTexture(resourceID: normalID.rawValue, role: "normal")
                    hasNormalMap = 1.0
                } else {
                    normalTex = textureLibrary.fallbackFlatNormal
                    hasNormalMap = 0.0
                }
                let roughnessTex: MTLTexture
                let hasRoughnessMap: Float
                if let roughID = material.roughness.mapResourceID {
                    roughnessTex = try textureLibrary.surfaceTexture(resourceID: roughID.rawValue, role: "roughness")
                    hasRoughnessMap = 1.0
                } else {
                    roughnessTex = textureLibrary.fallbackUnitRoughness
                    hasRoughnessMap = 0.0
                }

                let tintLinear = Self.srgbToLinear(material.baseColorTint)
                let emissionLinear = Self.srgbToLinear(material.emission.color)
                let emissionScale = Float(max(0.0, material.emission.intensityNits) / 200.0)
                let isTransmissive = material.transmission.amount > 0.01

                let uniforms = GPUMaterialUniforms(
                    baseColorTintAndOpacity: SIMD4<Float>(tintLinear.x, tintLinear.y, tintLinear.z, Float(material.opacity)),
                    pbrFactors: SIMD4<Float>(
                        Float(material.roughness.factor),
                        Float(material.metallic.factor),
                        Float(material.normal.strength),
                        hasNormalMap
                    ),
                    transmissionParams: SIMD4<Float>(
                        Float(material.transmission.amount),
                        Float(material.transmission.indexOfRefraction),
                        Float(material.transmission.roughness),
                        hasRoughnessMap
                    ),
                    emissionColorAndNits: SIMD4<Float>(emissionLinear.x, emissionLinear.y, emissionLinear.z, emissionScale),
                    uvScaleAndFlags: SIMD4<Float>(
                        Float(1.0 / max(material.uvScale.widthMeters, 1e-4)),
                        Float(1.0 / max(material.uvScale.heightMeters, 1e-4)),
                        1.0,
                        0.0
                    )
                )

                drawItems.append(GPUDrawItem(
                    vertexBuffer: vBuf,
                    indexBuffer: iBuf,
                    indexStart: submesh.indexStart,
                    indexCount: submesh.indexCount,
                    materialUniforms: uniforms,
                    albedoTexture: albedoTex,
                    normalTexture: normalTex,
                    roughnessTexture: roughnessTex,
                    isTransmissive: isTransmissive,
                    isCeilingShadowExcluded: isCeilingExcluded
                ))

                if material.emission.intensityNits > 1.0 && emissiveEmitters.count < Self.maxEmissiveEmitters {
                    if let emitter = Self.makeEmissiveEmitter(
                        mesh: mesh,
                        submesh: submesh,
                        emissionLinear: emissionLinear,
                        intensityNits: material.emission.intensityNits
                    ) {
                        emissiveEmitters.append(emitter)
                    }
                }
            }
        }

        return (drawItems, emissiveEmitters)
    }

    private func buildGhostMesh(_ ghost: ArchVizGhostUnderlaySettings?) throws -> GPUGhostMesh? {
        guard let ghost, let mesh = ghost.mesh, !mesh.vertices.isEmpty, !mesh.faces.isEmpty else {
            return nil
        }
        var verts: [GPUGhostVertex] = []
        verts.reserveCapacity(mesh.vertices.count)
        let hasNormals = mesh.normals.count == mesh.vertices.count
        let hasColors = mesh.colors.count == mesh.vertices.count

        for i in 0..<mesh.vertices.count {
            let p = mesh.vertices[i]
            let n = hasNormals ? mesh.normals[i] : SIMD3<Float>(0, 1, 0)
            let c: SIMD3<Float>
            if hasColors {
                let rgb = mesh.colors[i]
                c = SIMD3<Float>(
                    Float(ArchVizDecodedImage.srgbToLinear(rgb.x)),
                    Float(ArchVizDecodedImage.srgbToLinear(rgb.y)),
                    Float(ArchVizDecodedImage.srgbToLinear(rgb.z))
                )
            } else {
                c = SIMD3<Float>(0.1, 0.75, 0.85)
            }
            verts.append(GPUGhostVertex(
                position: SIMD4<Float>(p.x, p.y, p.z, 1),
                normal: SIMD4<Float>(n.x, n.y, n.z, 0),
                color: SIMD4<Float>(c.x, c.y, c.z, 1)
            ))
        }
        let vBuf = try makeStorageBuffer(verts, label: "ghost-vbuf")
        let iBuf = try makeStorageBuffer(mesh.faces, label: "ghost-ibuf")
        return GPUGhostMesh(vertexBuffer: vBuf, indexBuffer: iBuf, indexCount: mesh.faces.count)
    }

    private static func makeEmissiveEmitter(
        mesh: RoomNeutralMesh,
        submesh: RoomNeutralSubmesh,
        emissionLinear: SIMD3<Float>,
        intensityNits: Double
    ) -> GPUEmissiveEmitter? {
        guard submesh.indexCount > 0 else { return nil }
        var minP = SIMD3<Double>(repeating: .greatestFiniteMagnitude)
        var maxP = SIMD3<Double>(repeating: -.greatestFiniteMagnitude)
        var normalSum = SIMD3<Double>(0, 0, 0)
        var visited = Set<UInt32>()

        let end = min(mesh.indices.count, submesh.indexStart + submesh.indexCount)
        for idx in submesh.indexStart..<end {
            let vIdx = mesh.indices[idx]
            if visited.insert(vIdx).inserted {
                let p = mesh.positions[Int(vIdx)]
                minP = simd_min(minP, p)
                maxP = simd_max(maxP, p)
                normalSum += mesh.normals[Int(vIdx)]
            }
        }
        guard !visited.isEmpty else { return nil }
        let center = (minP + maxP) * 0.5
        let extents = maxP - minP
        let radius = max(0.20, simd_length(extents) * 0.35)
        let nLen = simd_length(normalSum)
        let offsetCenter = nLen > 1e-4 ? (center + (normalSum / nLen) * 0.06) : center
        let power = Float(min(max(intensityNits / 120.0, 0.0), 35.0)) * Float(max(0.25, radius * 1.4))
        return GPUEmissiveEmitter(
            positionAndRadius: SIMD4<Float>(Float(offsetCenter.x), Float(offsetCenter.y), Float(offsetCenter.z), Float(radius)),
            radianceAndUnused: SIMD4<Float>(emissionLinear.x * power, emissionLinear.y * power, emissionLinear.z * power, 0)
        )
    }

    private static func buildGPUTrofferLights(from troffers: [RoomLightingTroffer]) -> [GPUTrofferLight] {
        var result: [GPUTrofferLight] = []
        for (idx, troffer) in troffers.prefix(Self.maxActiveTroffers).enumerated() {
            let pitch: RoomArchitecturalCeilingGridPitch = (troffer.size == .twoByFour) ? .twoByFour : .twoByTwo
            let halfW = Float(pitch.widthMeters * 0.5)
            let halfL = Float(pitch.lengthMeters * 0.5)
            let c = Float(cos(troffer.rotationRadians))
            let s = Float(sin(troffer.rotationRadians))
            let rightAxis = SIMD3<Float>(c, 0, s)
            let forwardAxis = SIMD3<Float>(-s, 0, c)

            let avgLux = (troffer.targetLux.minimumLux + troffer.targetLux.maximumLux) * 0.5
            let power = Float(max(avgLux, 0.0) / 18.0)
            let color = kelvinToLinearRGB(troffer.colorTemperatureKelvin)
            let center = SIMD3<Float>(Float(troffer.center.x), Float(troffer.elevationMeters) - 0.015, Float(troffer.center.z))

            let shadowSlice: Float = idx < Self.maxShadowTroffers ? Float(idx) : -1.0
            let nearPlane: Float = 0.08
            let farPlane: Float = max(center.y + 1.5, 5.0)
            let shadowVP = makeTrofferShadowViewProjection(
                center: center,
                nearPlane: nearPlane,
                farPlane: farPlane
            )
            let lightAreaSize = max(Float(pitch.widthMeters), Float(pitch.lengthMeters))

            result.append(GPUTrofferLight(
                shadowViewProjection: shadowVP,
                centerAndHalfWidth: SIMD4<Float>(center.x, center.y, center.z, halfW),
                rightAndHalfLength: SIMD4<Float>(rightAxis.x, rightAxis.y, rightAxis.z, halfL),
                forwardAndPower: SIMD4<Float>(forwardAxis.x, forwardAxis.y, forwardAxis.z, power),
                colorAndShadowIndex: SIMD4<Float>(color.x, color.y, color.z, shadowSlice),
                shadowParams: SIMD4<Float>(nearPlane, farPlane, lightAreaSize, 0)
            ))
        }
        return result
    }

    private static func buildGPUStripLights(from strips: [RoomLightingStrip]) -> [GPUStripLight] {
        strips.prefix(Self.maxActiveStrips).map { strip in
            let color = kelvinToLinearRGB(strip.colorTemperatureKelvin)
            let start = SIMD3<Float>(Float(strip.start.x), Float(strip.elevationMeters), Float(strip.start.z))
            let end = SIMD3<Float>(Float(strip.end.x), Float(strip.elevationMeters), Float(strip.end.z))
            let length = max(simd_length(end - start), 0.1)
            return GPUStripLight(
                startAndPower: SIMD4<Float>(start.x, start.y, start.z, min(6.0, 2.2 * length)),
                endAndRadius: SIMD4<Float>(end.x, end.y, end.z, 0.05),
                colorAndUnused: SIMD4<Float>(color.x, color.y, color.z, 0)
            )
        }
    }

    private static func buildGPUPendantLights(from pendants: [RoomLightingPendant]) -> [GPUPendantLight] {
        pendants.prefix(Self.maxActivePendants).map { pendant in
            let color = kelvinToLinearRGB(pendant.colorTemperatureKelvin)
            let bottomY = Float(pendant.suspendedFromElevationMeters - pendant.cordLengthMeters - pendant.bodyHeightMeters)
            return GPUPendantLight(
                positionAndPower: SIMD4<Float>(Float(pendant.center.x), bottomY, Float(pendant.center.z), 8.5),
                colorAndRadius: SIMD4<Float>(color.x, color.y, color.z, Float(pendant.bodyDiameterMeters * 0.5))
            )
        }
    }

    // MARK: - Shadow & Photometric Math

    private static func sunDirection(azimuthDegrees: Double, elevationDegrees: Double) -> SIMD3<Float> {
        let az = azimuthDegrees * .pi / 180.0
        let el = max(elevationDegrees, 2.0) * .pi / 180.0
        let cosEl = cos(el)
        return simd_normalize(SIMD3<Float>(
            Float(cosEl * sin(az)),
            Float(sin(el)),
            Float(cosEl * cos(az))
        ))
    }

    private static func sunColor(elevationDegrees: Double) -> SIMD3<Float> {
        let t = Float(max(0.0, min(1.0, elevationDegrees / 45.0)))
        let lowWarm = SIMD3<Float>(1.0, 0.62, 0.34)
        let highDaylight = SIMD3<Float>(1.0, 0.96, 0.90)
        return simd_mix(lowWarm, highDaylight, SIMD3<Float>(repeating: t))
    }

    private static func kelvinToLinearRGB(_ kelvin: Int) -> SIMD3<Float> {
        let temp = max(1000.0, min(12000.0, Double(kelvin))) / 100.0
        let r: Double
        let g: Double
        let b: Double
        if temp <= 66.0 {
            r = 255.0
            g = 99.4708025861 * log(temp) - 161.1195681661
            b = temp <= 19.0 ? 0.0 : (138.5177312231 * log(temp - 10.0) - 305.0447927307)
        } else {
            r = 329.698727446 * pow(temp - 60.0, -0.1332047592)
            g = 288.1221695283 * pow(temp - 60.0, -0.0755148492)
            b = 255.0
        }
        let sR = max(0.0, min(1.0, r / 255.0))
        let sG = max(0.0, min(1.0, g / 255.0))
        let sB = max(0.0, min(1.0, b / 255.0))
        return SIMD3<Float>(
            Float(pow(sR, 2.2)),
            Float(pow(sG, 2.2)),
            Float(pow(sB, 2.2))
        )
    }

    private static func srgbToLinear(_ color: RoomPBRColor) -> SIMD3<Float> {
        func conv(_ c: Double) -> Float {
            let clamped = max(0.0, min(1.0, c))
            return clamped <= 0.04045 ? Float(clamped / 12.92) : Float(pow((clamped + 0.055) / 1.055, 2.4))
        }
        return SIMD3<Float>(conv(color.red), conv(color.green), conv(color.blue))
    }

    private static func makeLookAtMatrix(eye: SIMD3<Float>, target: SIMD3<Float>, upHint: SIMD3<Float>) -> simd_float4x4 {
        let f = simd_normalize(target - eye)
        let r = simd_normalize(simd_cross(f, upHint))
        let u = simd_cross(r, f)
        return simd_float4x4(columns: (
            SIMD4<Float>(r.x, u.x, -f.x, 0),
            SIMD4<Float>(r.y, u.y, -f.y, 0),
            SIMD4<Float>(r.z, u.z, -f.z, 0),
            SIMD4<Float>(-simd_dot(r, eye), -simd_dot(u, eye), simd_dot(f, eye), 1)
        ))
    }

    private static func makeSunShadowViewProjection(
        sunDir: SIMD3<Float>,
        boundsMin: SIMD3<Float>,
        boundsMax: SIMD3<Float>
    ) -> simd_float4x4 {
        let center = (boundsMin + boundsMax) * 0.5
        let halfExtent = max(simd_length(boundsMax - boundsMin) * 0.55, 2.0)
        let eye = center + sunDir * (halfExtent * 2.2)
        let upHint: SIMD3<Float> = abs(sunDir.y) > 0.98 ? SIMD3<Float>(0, 0, 1) : SIMD3<Float>(0, 1, 0)
        let view = makeLookAtMatrix(eye: eye, target: center, upHint: upHint)

        let left = -halfExtent
        let right = halfExtent
        let bottom = -halfExtent
        let top = halfExtent
        let near: Float = 0.1
        let far: Float = halfExtent * 4.5

        let ortho = simd_float4x4(columns: (
            SIMD4<Float>(2.0 / (right - left), 0, 0, 0),
            SIMD4<Float>(0, 2.0 / (top - bottom), 0, 0),
            SIMD4<Float>(0, 0, -1.0 / (far - near), 0),
            SIMD4<Float>(-(right + left) / (right - left), -(top + bottom) / (top - bottom), -near / (far - near), 1)
        ))
        return ortho * view
    }

    private static func makeTrofferShadowViewProjection(
        center: SIMD3<Float>,
        nearPlane: Float,
        farPlane: Float
    ) -> simd_float4x4 {
        let view = makeLookAtMatrix(
            eye: center,
            target: center + SIMD3<Float>(0, -1, 0),
            upHint: SIMD3<Float>(0, 0, -1)
        )
        let fovY: Float = 132.0 * .pi / 180.0
        let fy = 1.0 / tan(fovY * 0.5)
        let fx = fy
        let zz = farPlane / (nearPlane - farPlane)
        let zw = (farPlane * nearPlane) / (nearPlane - farPlane)
        let proj = simd_float4x4(columns: (
            SIMD4<Float>(fx, 0, 0, 0),
            SIMD4<Float>(0, fy, 0, 0),
            SIMD4<Float>(0, 0, zz, -1),
            SIMD4<Float>(0, 0, zw, 0)
        ))
        return proj * view
    }

    // MARK: - Buffer, Target & Pipeline Helpers

    private func checkPreRenderFaults(stage: String) throws {
        switch faultInjection {
        case .none:
            return
        case .metalDeviceUnavailable:
            throw ArchVizRenderFault.metalDeviceUnavailable
        case .shaderCompilationFailed(let fn, let reason):
            throw ArchVizRenderFault.shaderCompilationFailed(function: fn, reason: reason)
        case .textureCreationFailed(let id, let reason):
            throw ArchVizRenderFault.textureCreationFailed(resourceID: id, reason: reason)
        case .pipelineCreationFailed(let pipe, let reason):
            throw ArchVizRenderFault.pipelineCreationFailed(pipeline: pipe, reason: reason)
        case .accelerationStructureFailed(let reason):
            throw ArchVizRenderFault.accelerationStructureFailed(reason: reason)
        case .allocationFailed(let resource, let byteCount):
            throw ArchVizRenderFault.allocationFailed(resource: resource, byteCount: byteCount)
        case .commandBufferFailed(let faultStage, let reason):
            throw ArchVizRenderFault.commandBufferFailed(stage: faultStage, reason: reason)
        case .imageWriterFailed:
            return // Handled at PNG write stage
        case .cancelled(let op):
            throw ArchVizRenderFault.cancelled(operation: op)
        }
    }

    private func makeStorageBuffer<T>(_ array: [T], label: String) throws -> MTLBuffer {
        let byteLength = max(MemoryLayout<T>.stride * array.count, 16)
        guard let buffer = device.makeBuffer(bytes: array, length: byteLength, options: [.storageModeShared]) else {
            throw ArchVizRenderFault.allocationFailed(resource: label, byteCount: byteLength)
        }
        return buffer
    }

    private func makeRenderTarget(
        pixelFormat: MTLPixelFormat,
        width: Int,
        height: Int,
        mipmapped: Bool,
        label: String
    ) throws -> MTLTexture {
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: pixelFormat,
            width: width,
            height: height,
            mipmapped: mipmapped
        )
        desc.usage = [.renderTarget, .shaderRead]
        desc.storageMode = .private
        guard let tex = device.makeTexture(descriptor: desc) else {
            throw ArchVizRenderFault.allocationFailed(resource: label, byteCount: width * height * 8)
        }
        return tex
    }

    private func makeDepthArrayTarget(
        width: Int,
        height: Int,
        arrayLength: Int,
        label: String
    ) throws -> MTLTexture {
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .depth32Float,
            width: width,
            height: height,
            mipmapped: false
        )
        desc.textureType = .type2DArray
        desc.arrayLength = arrayLength
        desc.usage = [.renderTarget, .shaderRead]
        desc.storageMode = .private
        guard let tex = device.makeTexture(descriptor: desc) else {
            throw ArchVizRenderFault.allocationFailed(resource: label, byteCount: width * height * 4 * arrayLength)
        }
        return tex
    }

    private func makeComputeTarget(width: Int, height: Int, label: String) throws -> MTLTexture {
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float,
            width: width,
            height: height,
            mipmapped: false
        )
        desc.usage = [.shaderRead, .shaderWrite]
        desc.storageMode = .private
        guard let tex = device.makeTexture(descriptor: desc) else {
            throw ArchVizRenderFault.allocationFailed(resource: label, byteCount: width * height * 8)
        }
        return tex
    }

    private static func makePipelines(
        device: MTLDevice,
        library: MTLLibrary,
        faultInjection: InjectedFault
    ) throws -> PipelineBundle {
        if case .pipelineCreationFailed(let pipe, let reason) = faultInjection {
            throw ArchVizRenderFault.pipelineCreationFailed(pipeline: pipe, reason: reason)
        }

        func function(_ name: String) throws -> MTLFunction {
            guard let fn = library.makeFunction(name: name) else {
                throw ArchVizRenderFault.shaderCompilationFailed(
                    function: name,
                    reason: "Metal function '\(name)' missing from default library"
                )
            }
            return fn
        }

        func renderPipeline(name: String, configure: (MTLRenderPipelineDescriptor) throws -> Void) throws -> MTLRenderPipelineState {
            let desc = MTLRenderPipelineDescriptor()
            desc.label = name
            try configure(desc)
            do {
                return try device.makeRenderPipelineState(descriptor: desc)
            } catch {
                throw ArchVizRenderFault.pipelineCreationFailed(pipeline: name, reason: error.localizedDescription)
            }
        }

        func computePipeline(name: String) throws -> MTLComputePipelineState {
            let fn = try function(name)
            do {
                return try device.makeComputePipelineState(function: fn)
            } catch {
                throw ArchVizRenderFault.pipelineCreationFailed(pipeline: name, reason: error.localizedDescription)
            }
        }

        let shadowPipe = try renderPipeline(name: "archviz-shadow") { desc in
            desc.vertexFunction = try function("archviz_shadow_vertex")
            desc.fragmentFunction = nil
            desc.depthAttachmentPixelFormat = .depth32Float
        }

        let opaquePipe = try renderPipeline(name: "archviz-opaque-pbr") { desc in
            desc.vertexFunction = try function("archviz_pbr_vertex")
            desc.fragmentFunction = try function("archviz_pbr_fragment")
            desc.colorAttachments[0].pixelFormat = .rgba16Float
            desc.depthAttachmentPixelFormat = .depth32Float
        }

        let skyboxPipe = try renderPipeline(name: "archviz-skybox") { desc in
            desc.vertexFunction = try function("archviz_skybox_vertex")
            desc.fragmentFunction = try function("archviz_skybox_fragment")
            desc.colorAttachments[0].pixelFormat = .rgba16Float
            desc.depthAttachmentPixelFormat = .depth32Float
        }

        let transmissionPipe = try renderPipeline(name: "archviz-transmission") { desc in
            desc.vertexFunction = try function("archviz_pbr_vertex")
            desc.fragmentFunction = try function("archviz_transmission_fragment")
            desc.colorAttachments[0].pixelFormat = .rgba16Float
            desc.depthAttachmentPixelFormat = .depth32Float
        }

        let ghostPipe = try renderPipeline(name: "archviz-ghost-underlay") { desc in
            desc.vertexFunction = try function("archviz_ghost_vertex")
            desc.fragmentFunction = try function("archviz_ghost_fragment")
            desc.colorAttachments[0].pixelFormat = .rgba16Float
            desc.colorAttachments[0].isBlendingEnabled = true
            desc.colorAttachments[0].rgbBlendOperation = .add
            desc.colorAttachments[0].alphaBlendOperation = .add
            desc.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
            desc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
            desc.colorAttachments[0].sourceAlphaBlendFactor = .one
            desc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
            desc.depthAttachmentPixelFormat = .depth32Float
        }

        let tonemapPipe = try renderPipeline(name: "archviz-tonemap") { desc in
            desc.vertexFunction = try function("archviz_tonemap_vertex")
            desc.fragmentFunction = try function("archviz_tonemap_fragment")
            desc.colorAttachments[0].pixelFormat = .bgra8Unorm_srgb
        }

        let bloomExtract = try computePipeline(name: "archviz_bloom_extract")
        let bloomBlurH = try computePipeline(name: "archviz_bloom_blur_h")
        let bloomBlurV = try computePipeline(name: "archviz_bloom_blur_v")

        func makeDepthState(compare: MTLCompareFunction, write: Bool, name: String) throws -> MTLDepthStencilState {
            let d = MTLDepthStencilDescriptor()
            d.depthCompareFunction = compare
            d.isDepthWriteEnabled = write
            guard let state = device.makeDepthStencilState(descriptor: d) else {
                throw ArchVizRenderFault.pipelineCreationFailed(pipeline: name, reason: "makeDepthStencilState returned nil")
            }
            return state
        }

        let depthWrite = try makeDepthState(compare: .less, write: true, name: "depth-write")
        let depthReadOnly = try makeDepthState(compare: .lessEqual, write: false, name: "depth-readonly")
        let depthDisabled = try makeDepthState(compare: .always, write: false, name: "depth-disabled")

        func makeSampler(
            s: MTLSamplerAddressMode,
            t: MTLSamplerAddressMode,
            filter: MTLSamplerMinMagFilter = .linear,
            mip: MTLSamplerMipFilter,
            name: String
        ) throws -> MTLSamplerState {
            let desc = MTLSamplerDescriptor()
            desc.sAddressMode = s
            desc.tAddressMode = t
            desc.minFilter = filter
            desc.magFilter = filter
            desc.mipFilter = mip
            guard let sampler = device.makeSamplerState(descriptor: desc) else {
                throw ArchVizRenderFault.pipelineCreationFailed(pipeline: name, reason: "makeSamplerState returned nil")
            }
            return sampler
        }

        let surfaceSampler = try makeSampler(s: .repeat, t: .repeat, mip: .linear, name: "surface-sampler")
        let envSampler = try makeSampler(s: .repeat, t: .clampToEdge, mip: .linear, name: "env-sampler")
        let shadowSampler = try makeSampler(s: .clampToEdge, t: .clampToEdge, filter: .nearest, mip: .notMipmapped, name: "shadow-sampler")
        let clampMipSampler = try makeSampler(s: .clampToEdge, t: .clampToEdge, mip: .linear, name: "clamp-mip-sampler")

        return PipelineBundle(
            shadowPipeline: shadowPipe,
            opaquePipeline: opaquePipe,
            skyboxPipeline: skyboxPipe,
            transmissionPipeline: transmissionPipe,
            ghostPipeline: ghostPipe,
            tonemapPipeline: tonemapPipe,
            bloomExtractPipeline: bloomExtract,
            bloomBlurHPipeline: bloomBlurH,
            bloomBlurVPipeline: bloomBlurV,
            depthWriteState: depthWrite,
            depthReadOnlyLessEqualState: depthReadOnly,
            depthDisabledState: depthDisabled,
            surfaceSampler: surfaceSampler,
            envSampler: envSampler,
            shadowSampler: shadowSampler,
            clampLinearMipSampler: clampMipSampler
        )
    }

    private static let zeroTroffer = GPUTrofferLight(
        shadowViewProjection: matrix_identity_float4x4,
        centerAndHalfWidth: .zero,
        rightAndHalfLength: .zero,
        forwardAndPower: .zero,
        colorAndShadowIndex: SIMD4<Float>(0, 0, 0, -1),
        shadowParams: .zero
    )
    private static let zeroStrip = GPUStripLight(startAndPower: .zero, endAndRadius: .zero, colorAndUnused: .zero)
    private static let zeroPendant = GPUPendantLight(positionAndPower: .zero, colorAndRadius: .zero)
    private static let zeroEmissiveEmitter = GPUEmissiveEmitter(positionAndRadius: .zero, radianceAndUnused: .zero)
}
