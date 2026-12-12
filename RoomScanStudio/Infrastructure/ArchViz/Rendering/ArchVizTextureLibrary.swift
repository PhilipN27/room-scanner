import CoreGraphics
import Foundation
import ImageIO
import Metal
import RoomScanCore

/// GPU-ready IBL bundle derived from a verified bundled Radiance RGBE environment.
struct ArchVizEnvironmentTextures {
    let hdri: RoomHDRI
    let resourceID: String
    let equirectangular: MTLTexture
    let irradiance: MTLTexture
    let prefilteredSpecular: MTLTexture
}

/// Loads verified local CC0 surface PNGs and Radiance HDRIs into Metal textures and
/// precomputes diffuse irradiance and GGX prefiltered specular IBL maps on the GPU.
final class ArchVizTextureLibrary {
    enum InjectedFault: Equatable, Sendable {
        case none
        case textureCreationFailed(resourceID: String, reason: String)
        case allocationFailed(resource: String, byteCount: Int)
        case shaderCompilationFailed(function: String, reason: String)
        case pipelineCreationFailed(pipeline: String, reason: String)
        case commandBufferFailed(stage: String, reason: String)
    }

    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let library: MTLLibrary
    private let catalog: ArchVizResourceCatalog
    private let faultInjection: InjectedFault

    private var surfaceTextureCache: [String: MTLTexture] = [:]
    private var environmentCache: [RoomHDRI: ArchVizEnvironmentTextures] = [:]
    private var irradiancePipeline: MTLComputePipelineState?
    private var prefilterPipeline: MTLComputePipelineState?
    private var envSampler: MTLSamplerState?

    let fallbackWhiteAlbedo: MTLTexture
    let fallbackFlatNormal: MTLTexture
    let fallbackUnitRoughness: MTLTexture
    let fallbackBlackBloom: MTLTexture

    init(
        device: MTLDevice,
        commandQueue: MTLCommandQueue,
        library: MTLLibrary,
        catalog: ArchVizResourceCatalog,
        faultInjection: InjectedFault = .none
    ) throws {
        self.device = device
        self.commandQueue = commandQueue
        self.library = library
        self.catalog = catalog
        self.faultInjection = faultInjection

        self.fallbackWhiteAlbedo = try Self.makeSolidTexture(
            device: device,
            pixelFormat: .rgba8Unorm_srgb,
            bytes: [255, 255, 255, 255],
            label: "fallback-white-albedo"
        )
        self.fallbackFlatNormal = try Self.makeSolidTexture(
            device: device,
            pixelFormat: .rgba8Unorm,
            bytes: [128, 128, 255, 255],
            label: "fallback-flat-normal"
        )
        self.fallbackUnitRoughness = try Self.makeSolidTexture(
            device: device,
            pixelFormat: .r8Unorm,
            bytes: [255],
            label: "fallback-unit-roughness"
        )
        self.fallbackBlackBloom = try Self.makeSolidFloat16Texture(
            device: device,
            label: "fallback-black-bloom"
        )
    }

    /// Loads and caches a verified bundled PNG surface texture with generated mipmaps.
    func surfaceTexture(resourceID: String, role: String) throws -> MTLTexture {
        if case .textureCreationFailed(let faultID, let reason) = faultInjection,
           faultID == "*" || faultID == resourceID {
            throw ArchVizRenderFault.textureCreationFailed(resourceID: resourceID, reason: reason)
        }
        if case .allocationFailed(let resource, let bytes) = faultInjection,
           resource == "*" || resource == resourceID {
            throw ArchVizRenderFault.allocationFailed(resource: resource, byteCount: bytes)
        }

        let cacheKey = "\(role):\(resourceID)"
        if let cached = surfaceTextureCache[cacheKey] {
            return cached
        }

        let record: ArchVizResourceRecord
        let data: Data
        do {
            record = try catalog.record(for: resourceID)
            data = try catalog.verifiedData(for: resourceID)
        } catch {
            throw ArchVizRenderFault.textureCreationFailed(
                resourceID: resourceID,
                reason: "catalog verification failed: \(error)"
            )
        }

        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(
                  source,
                  0,
                  [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
              ) else {
            throw ArchVizRenderFault.textureCreationFailed(
                resourceID: resourceID,
                reason: "ImageIO failed to decode verified PNG bytes"
            )
        }

        let width = cgImage.width
        let height = cgImage.height
        guard width > 0, height > 0, width == record.format.width, height == record.format.height else {
            throw ArchVizRenderFault.textureCreationFailed(
                resourceID: resourceID,
                reason: "decoded PNG dimensions \(width)x\(height) disagree with manifest"
            )
        }

        let texture: MTLTexture
        if role == "roughness" {
            var grayPixels = [UInt8](repeating: 255, count: width * height)
            guard let ctx = CGContext(
                data: &grayPixels,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else {
                throw ArchVizRenderFault.textureCreationFailed(resourceID: resourceID, reason: "grayscale CGContext failed")
            }
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

            let desc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .r8Unorm,
                width: width,
                height: height,
                mipmapped: true
            )
            desc.usage = [.shaderRead]
            desc.storageMode = .shared
            guard let tex = device.makeTexture(descriptor: desc) else {
                throw ArchVizRenderFault.allocationFailed(resource: resourceID, byteCount: width * height)
            }
            tex.replace(
                region: MTLRegionMake2D(0, 0, width, height),
                mipmapLevel: 0,
                withBytes: grayPixels,
                bytesPerRow: width
            )
            texture = tex
        } else {
            let bytesPerRow = width * 4
            var rgbaPixels = [UInt8](repeating: 255, count: bytesPerRow * height)
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            guard let ctx = CGContext(
                data: &rgbaPixels,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            ) else {
                throw ArchVizRenderFault.textureCreationFailed(resourceID: resourceID, reason: "RGBA CGContext failed")
            }
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

            let pixelFormat: MTLPixelFormat = (role == "albedo") ? .rgba8Unorm_srgb : .rgba8Unorm
            let desc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: pixelFormat,
                width: width,
                height: height,
                mipmapped: true
            )
            desc.usage = [.shaderRead]
            desc.storageMode = .shared
            guard let tex = device.makeTexture(descriptor: desc) else {
                throw ArchVizRenderFault.allocationFailed(resource: resourceID, byteCount: bytesPerRow * height)
            }
            tex.replace(
                region: MTLRegionMake2D(0, 0, width, height),
                mipmapLevel: 0,
                withBytes: rgbaPixels,
                bytesPerRow: bytesPerRow
            )
            texture = tex
        }

        try generateMipmaps(for: texture, stage: "surface-mipmap:\(resourceID)")
        surfaceTextureCache[cacheKey] = texture
        return texture
    }

    /// Loads, caches, and GPU-prefilters a bundled Radiance `.hdr` environment map for IBL and skybox.
    func environmentTextures(for hdri: RoomHDRI) throws -> ArchVizEnvironmentTextures {
        let resourceID = Self.resourceID(for: hdri)
        if case .textureCreationFailed(let faultID, let reason) = faultInjection,
           faultID == "*" || faultID == resourceID {
            throw ArchVizRenderFault.textureCreationFailed(resourceID: resourceID, reason: reason)
        }
        if case .allocationFailed(let resource, let bytes) = faultInjection,
           resource == "*" || resource == resourceID {
            throw ArchVizRenderFault.allocationFailed(resource: resource, byteCount: bytes)
        }

        if let cached = environmentCache[hdri] {
            return cached
        }

        let radiance: ArchVizRadianceImage
        do {
            radiance = try catalog.decodeEnvironment(for: resourceID)
        } catch {
            throw ArchVizRenderFault.textureCreationFailed(
                resourceID: resourceID,
                reason: "failed to decode bundled Radiance HDRI: \(error)"
            )
        }

        let width = radiance.width
        let height = radiance.height
        let pixelCount = width * height
        var rgba32 = [Float](repeating: 1.0, count: pixelCount * 4)
        for i in 0..<pixelCount {
            let r = radiance.pixels[i * 3]
            let g = radiance.pixels[i * 3 + 1]
            let b = radiance.pixels[i * 3 + 2]
            rgba32[i * 4] = r.isFinite ? max(r, 0) : 0
            rgba32[i * 4 + 1] = g.isFinite ? max(g, 0) : 0
            rgba32[i * 4 + 2] = b.isFinite ? max(b, 0) : 0
            rgba32[i * 4 + 3] = 1.0
        }

        let equirectDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba32Float,
            width: width,
            height: height,
            mipmapped: false
        )
        equirectDesc.usage = [.shaderRead]
        equirectDesc.storageMode = .shared
        guard let equirectTex = device.makeTexture(descriptor: equirectDesc) else {
            throw ArchVizRenderFault.allocationFailed(resource: resourceID, byteCount: pixelCount * 16)
        }
        equirectTex.replace(
            region: MTLRegionMake2D(0, 0, width, height),
            mipmapLevel: 0,
            withBytes: rgba32,
            bytesPerRow: width * 16
        )

        let (irradianceTex, prefilteredTex) = try precomputeIBL(from: equirectTex, resourceID: resourceID)
        let bundle = ArchVizEnvironmentTextures(
            hdri: hdri,
            resourceID: resourceID,
            equirectangular: equirectTex,
            irradiance: irradianceTex,
            prefilteredSpecular: prefilteredTex
        )
        environmentCache[hdri] = bundle
        return bundle
    }

    static func resourceID(for hdri: RoomHDRI) -> String {
        switch hdri {
        case .morning: return "builtin.hdri.morning"
        case .middayClear: return "builtin.hdri.midday-clear"
        case .overcastSoft: return "builtin.hdri.overcast-soft"
        case .goldenHour: return "builtin.hdri.golden-hour"
        case .eveningInteriorShowcase: return "builtin.hdri.evening-interior-showcase"
        }
    }

    private func precomputeIBL(from equirect: MTLTexture, resourceID: String) throws -> (MTLTexture, MTLTexture) {
        let irrPipe = try ensureIrradiancePipeline()
        let prePipe = try ensurePrefilterPipeline()
        let sampler = try ensureEnvSampler()

        let irrDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float,
            width: 64,
            height: 32,
            mipmapped: false
        )
        irrDesc.usage = [.shaderRead, .shaderWrite]
        irrDesc.storageMode = .private
        guard let irrTex = device.makeTexture(descriptor: irrDesc) else {
            throw ArchVizRenderFault.allocationFailed(resource: "\(resourceID).irradiance", byteCount: 64 * 32 * 8)
        }

        let preWidth = 128
        let preHeight = 64
        let preDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float,
            width: preWidth,
            height: preHeight,
            mipmapped: true
        )
        preDesc.mipmapLevelCount = 6
        preDesc.usage = [.shaderRead, .shaderWrite]
        preDesc.storageMode = .private
        guard let preTex = device.makeTexture(descriptor: preDesc) else {
            throw ArchVizRenderFault.allocationFailed(resource: "\(resourceID).prefilter", byteCount: preWidth * preHeight * 12)
        }

        if case .commandBufferFailed(let stage, let reason) = faultInjection {
            throw ArchVizRenderFault.commandBufferFailed(stage: stage, reason: reason)
        }

        guard let cmdBuf = commandQueue.makeCommandBuffer(),
              let encoder = cmdBuf.makeComputeCommandEncoder() else {
            throw ArchVizRenderFault.commandBufferFailed(stage: "ibl-precompute", reason: "failed to allocate command buffer/encoder")
        }

        // Irradiance compute dispatch
        encoder.setComputePipelineState(irrPipe)
        encoder.setTexture(equirect, index: 0)
        encoder.setTexture(irrTex, index: 1)
        encoder.setSamplerState(sampler, index: 0)
        let tg = MTLSize(width: 8, height: 8, depth: 1)
        let irrGroups = MTLSize(
            width: (irrTex.width + tg.width - 1) / tg.width,
            height: (irrTex.height + tg.height - 1) / tg.height,
            depth: 1
        )
        encoder.dispatchThreadgroups(irrGroups, threadsPerThreadgroup: tg)

        // Prefiltered specular mip chain
        encoder.setComputePipelineState(prePipe)
        encoder.setTexture(equirect, index: 0)
        encoder.setSamplerState(sampler, index: 0)
        let mipCount = preTex.mipmapLevelCount
        for mip in 0..<mipCount {
            let mipW = max(1, preWidth >> mip)
            let mipH = max(1, preHeight >> mip)
            guard let sliceView = preTex.makeTextureView(
                pixelFormat: preTex.pixelFormat,
                textureType: .type2D,
                levels: mip..<(mip + 1),
                slices: 0..<1
            ) else {
                encoder.endEncoding()
                throw ArchVizRenderFault.textureCreationFailed(
                    resourceID: "\(resourceID).prefilter.mip\(mip)",
                    reason: "failed to create mip texture view"
                )
            }
            var roughness = Float(mip) / Float(max(mipCount - 1, 1))
            encoder.setTexture(sliceView, index: 1)
            encoder.setBytes(&roughness, length: MemoryLayout<Float>.stride, index: 0)
            let mipGroups = MTLSize(
                width: (mipW + tg.width - 1) / tg.width,
                height: (mipH + tg.height - 1) / tg.height,
                depth: 1
            )
            encoder.dispatchThreadgroups(mipGroups, threadsPerThreadgroup: tg)
        }

        encoder.endEncoding()
        cmdBuf.commit()
        cmdBuf.waitUntilCompleted()

        guard cmdBuf.status == .completed, cmdBuf.error == nil else {
            throw ArchVizRenderFault.commandBufferFailed(
                stage: "ibl-precompute",
                reason: cmdBuf.error?.localizedDescription ?? "command buffer status \(cmdBuf.status.rawValue)"
            )
        }
        return (irrTex, preTex)
    }

    private func generateMipmaps(for texture: MTLTexture, stage: String) throws {
        guard texture.mipmapLevelCount > 1 else { return }
        if case .commandBufferFailed(let faultStage, let reason) = faultInjection {
            throw ArchVizRenderFault.commandBufferFailed(stage: faultStage, reason: reason)
        }
        guard let cmdBuf = commandQueue.makeCommandBuffer(),
              let blit = cmdBuf.makeBlitCommandEncoder() else {
            throw ArchVizRenderFault.commandBufferFailed(stage: stage, reason: "failed to create blit encoder")
        }
        blit.generateMipmaps(for: texture)
        blit.endEncoding()
        cmdBuf.commit()
        cmdBuf.waitUntilCompleted()
        guard cmdBuf.status == .completed, cmdBuf.error == nil else {
            throw ArchVizRenderFault.commandBufferFailed(
                stage: stage,
                reason: cmdBuf.error?.localizedDescription ?? "status \(cmdBuf.status.rawValue)"
            )
        }
    }

    private func ensureIrradiancePipeline() throws -> MTLComputePipelineState {
        if let irradiancePipeline { return irradiancePipeline }
        if case .shaderCompilationFailed(let fn, let reason) = faultInjection {
            throw ArchVizRenderFault.shaderCompilationFailed(function: fn, reason: reason)
        }
        if case .pipelineCreationFailed(let pipe, let reason) = faultInjection {
            throw ArchVizRenderFault.pipelineCreationFailed(pipeline: pipe, reason: reason)
        }
        guard let fn = library.makeFunction(name: "archviz_ibl_irradiance") else {
            throw ArchVizRenderFault.shaderCompilationFailed(
                function: "archviz_ibl_irradiance",
                reason: "shader function not found in Metal library"
            )
        }
        do {
            let pipe = try device.makeComputePipelineState(function: fn)
            self.irradiancePipeline = pipe
            return pipe
        } catch {
            throw ArchVizRenderFault.pipelineCreationFailed(pipeline: "archviz_ibl_irradiance", reason: error.localizedDescription)
        }
    }

    private func ensurePrefilterPipeline() throws -> MTLComputePipelineState {
        if let prefilterPipeline { return prefilterPipeline }
        if case .shaderCompilationFailed(let fn, let reason) = faultInjection {
            throw ArchVizRenderFault.shaderCompilationFailed(function: fn, reason: reason)
        }
        if case .pipelineCreationFailed(let pipe, let reason) = faultInjection {
            throw ArchVizRenderFault.pipelineCreationFailed(pipeline: pipe, reason: reason)
        }
        guard let fn = library.makeFunction(name: "archviz_ibl_prefilter") else {
            throw ArchVizRenderFault.shaderCompilationFailed(
                function: "archviz_ibl_prefilter",
                reason: "shader function not found in Metal library"
            )
        }
        do {
            let pipe = try device.makeComputePipelineState(function: fn)
            self.prefilterPipeline = pipe
            return pipe
        } catch {
            throw ArchVizRenderFault.pipelineCreationFailed(pipeline: "archviz_ibl_prefilter", reason: error.localizedDescription)
        }
    }

    private func ensureEnvSampler() throws -> MTLSamplerState {
        if let envSampler { return envSampler }
        let desc = MTLSamplerDescriptor()
        desc.sAddressMode = .repeat
        desc.tAddressMode = .clampToEdge
        desc.minFilter = .linear
        desc.magFilter = .linear
        desc.mipFilter = .linear
        guard let s = device.makeSamplerState(descriptor: desc) else {
            throw ArchVizRenderFault.pipelineCreationFailed(pipeline: "ibl-sampler", reason: "failed to create sampler state")
        }
        self.envSampler = s
        return s
    }

    private static func makeSolidTexture(
        device: MTLDevice,
        pixelFormat: MTLPixelFormat,
        bytes: [UInt8],
        label: String
    ) throws -> MTLTexture {
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: pixelFormat,
            width: 1,
            height: 1,
            mipmapped: false
        )
        desc.usage = [.shaderRead]
        desc.storageMode = .shared
        guard let tex = device.makeTexture(descriptor: desc) else {
            throw ArchVizRenderFault.allocationFailed(resource: label, byteCount: bytes.count)
        }
        tex.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: bytes, bytesPerRow: bytes.count)
        return tex
    }

    private static func makeSolidFloat16Texture(device: MTLDevice, label: String) throws -> MTLTexture {
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float,
            width: 1,
            height: 1,
            mipmapped: false
        )
        desc.usage = [.shaderRead]
        desc.storageMode = .shared
        guard let tex = device.makeTexture(descriptor: desc) else {
            throw ArchVizRenderFault.allocationFailed(resource: label, byteCount: 8)
        }
        let zeros: [UInt16] = [0, 0, 0, 0]
        tex.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: zeros, bytesPerRow: 8)
        return tex
    }
}
