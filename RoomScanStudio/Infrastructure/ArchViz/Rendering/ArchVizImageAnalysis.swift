import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Decoded RGBA8 sRGB image pixels read back from an actual encoded PNG/JPEG payload via ImageIO/CoreGraphics.
struct ArchVizDecodedImage: Equatable, Sendable {
    let width: Int
    let height: Int
    /// Interleaved RGBA bytes (`width * height * 4`), row-major from top-left, in sRGB space.
    let rgbaBytes: [UInt8]

    /// Converts an sRGB 8-bit channel value [0, 255] to exact IEC 61966-2-1 linear luminance space [0, 1].
    static func srgbToLinear(_ byte: UInt8) -> Double {
        let c = Double(byte) / 255.0
        if c <= 0.04045 {
            return c / 12.92
        }
        return pow((c + 0.055) / 1.055, 2.4)
    }

    func normalizedSRGB(x: Int, y: Int) -> SIMD3<Double> {
        let idx = (y * width + x) * 4
        return SIMD3<Double>(
            Double(rgbaBytes[idx]) / 255.0,
            Double(rgbaBytes[idx + 1]) / 255.0,
            Double(rgbaBytes[idx + 2]) / 255.0
        )
    }

    func linearRGB(x: Int, y: Int) -> SIMD3<Double> {
        let idx = (y * width + x) * 4
        return SIMD3<Double>(
            Self.srgbToLinear(rgbaBytes[idx]),
            Self.srgbToLinear(rgbaBytes[idx + 1]),
            Self.srgbToLinear(rgbaBytes[idx + 2])
        )
    }

    func linearLuminance(x: Int, y: Int) -> Double {
        let c = linearRGB(x: x, y: y)
        return 0.2126 * c.x + 0.7152 * c.y + 0.0722 * c.z
    }
}

/// Rectangular pixel mask in top-left pixel coordinates `[minX..<maxX, minY..<maxY]`.
struct ArchVizPixelMask: Equatable, Sendable {
    let name: String
    let minX: Int
    let minY: Int
    let maxX: Int
    let maxY: Int

    var pixelCount: Int {
        max(0, maxX - minX) * max(0, maxY - minY)
    }

    func clamped(width: Int, height: Int) -> ArchVizPixelMask {
        let x0 = max(0, min(minX, width))
        let y0 = max(0, min(minY, height))
        let x1 = max(x0, min(maxX, width))
        let y1 = max(y0, min(maxY, height))
        return ArchVizPixelMask(name: name, minX: x0, minY: y0, maxX: x1, maxY: y1)
    }
}

/// Decoded-pixel quality statistics required by VAL-RENDER-008.
struct ArchVizDecodedImageMetrics: Equatable, Sendable {
    let width: Int
    let height: Int
    let totalPixels: Int
    let validFinitePixelCount: Int
    let validFiniteRatio: Double
    let meanLinearLuminance: Double
    let luminanceStandardDeviation: Double
    let distinctQuantizedRGBCount: Int
    let clippedBlackRatio: Double
    let clippedWhiteRatio: Double

    /// Evaluates the VAL-RENDER-008 acceptance gate; returns list of unmet criteria (empty when passing).
    func valRender008Violations(expectedWidth: Int, expectedHeight: Int) -> [String] {
        var issues: [String] = []
        if width != expectedWidth || height != expectedHeight {
            issues.append("dimensions \(width)x\(height) != expected \(expectedWidth)x\(expectedHeight)")
        }
        if validFiniteRatio < 0.95 {
            issues.append("validFiniteRatio \(validFiniteRatio) < 0.95")
        }
        if !(0.02...0.95).contains(meanLinearLuminance) {
            issues.append("meanLinearLuminance \(meanLinearLuminance) outside [0.02, 0.95]")
        }
        if luminanceStandardDeviation < 0.03 {
            issues.append("luminanceStandardDeviation \(luminanceStandardDeviation) < 0.03")
        }
        if distinctQuantizedRGBCount < 1_000 {
            issues.append("distinctQuantizedRGBCount \(distinctQuantizedRGBCount) < 1000")
        }
        return issues
    }
}

/// Comparison statistics between two decoded images inside a declared mask.
struct ArchVizMaskComparisonMetrics: Equatable, Sendable {
    let maskName: String
    let pixelCount: Int
    let meanAbsoluteRGBDifference: Double
    let meanEuclideanRGBDistance: Double
    let fractionExceedingDistanceThreshold: Double
    let distanceThreshold: Double
}

/// Measured vertical edge extracted directly from decoded image pixels (VAL-RENDER-011).
struct ArchVizMeasuredVerticalEdge: Equatable, Sendable {
    let label: String
    let topY: Int
    let bottomY: Int
    let topX: Double
    let bottomX: Double
    let sampleCount: Int
    let absoluteXDriftPixels: Double
    let driftPer1000HeightPixels: Double
}

/// Penumbra analysis statistics inside a shadow mask (VAL-RENDER-035).
struct ArchVizPenumbraStatistics: Equatable, Sendable {
    let maskName: String
    let pixelCount: Int
    let minLuminanceRatio: Double
    let maxLuminanceRatio: Double
    let intermediatePixelCount: Int
    let intermediatePixelFraction: Double
    let distinctIntermediateLevels: Int
}

/// CPU PNG encoder, ImageIO/CoreGraphics decoder, and deterministic image quality oracles.
enum ArchVizImageCodecAndAnalysis {
    /// Encodes tightly packed BGRA8 sRGB pixels (matching `.bgra8Unorm_srgb`) into real PNG data.
    static func encodeBGRA8ToPNG(
        bgraBytes: [UInt8],
        width: Int,
        height: Int,
        bytesPerRow: Int,
        injectWriterFailure: String? = nil
    ) throws -> Data {
        if let reason = injectWriterFailure {
            throw ArchVizRenderFault.imageWriterFailed(format: "png", reason: reason)
        }
        guard width > 0, height > 0, bytesPerRow >= width * 4, bgraBytes.count >= bytesPerRow * height else {
            throw ArchVizRenderFault.imageWriterFailed(format: "png", reason: "invalid BGRA buffer dimensions")
        }
        let srgbSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(
            rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
        )
        let data = Data(bgraBytes)
        guard let provider = CGDataProvider(data: data as CFData),
              let cgImage = CGImage(
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bitsPerPixel: 32,
                  bytesPerRow: bytesPerRow,
                  space: srgbSpace,
                  bitmapInfo: bitmapInfo,
                  provider: provider,
                  decode: nil,
                  shouldInterpolate: false,
                  intent: .defaultIntent
              ) else {
            throw ArchVizRenderFault.imageWriterFailed(format: "png", reason: "failed to construct CGImage from GPU readback")
        }

        let mutableData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            mutableData,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw ArchVizRenderFault.imageWriterFailed(format: "png", reason: "failed to create PNG CGImageDestination")
        }
        CGImageDestinationAddImage(destination, cgImage, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw ArchVizRenderFault.imageWriterFailed(format: "png", reason: "CGImageDestinationFinalize returned false")
        }
        let encoded = mutableData as Data
        guard encoded.count > 8 else {
            throw ArchVizRenderFault.imageWriterFailed(format: "png", reason: "encoded PNG output is empty")
        }
        return encoded
    }

    /// Decodes actual PNG/JPEG bytes on CPU through ImageIO and CoreGraphics into sRGB RGBA8 pixels.
    static func decodeImage(_ data: Data) throws -> ArchVizDecodedImage {
        guard !data.isEmpty,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) >= 1,
              let cgImage = CGImageSourceCreateImageAtIndex(
                  source,
                  0,
                  [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
              ) else {
            throw ArchVizRenderFault.emptyOrInvalidOutput(reason: "ImageIO failed to decode encoded image bytes")
        }

        let width = cgImage.width
        let height = cgImage.height
        guard width > 0, height > 0 else {
            throw ArchVizRenderFault.emptyOrInvalidOutput(reason: "decoded image has zero dimensions")
        }

        let bytesPerRow = width * 4
        var rgba = [UInt8](repeating: 0, count: bytesPerRow * height)
        let srgbSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let context = CGContext(
            data: &rgba,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: srgbSpace,
            bitmapInfo: bitmapInfo
        ) else {
            throw ArchVizRenderFault.emptyOrInvalidOutput(reason: "failed to allocate CPU RGBA8 decode context")
        }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return ArchVizDecodedImage(width: width, height: height, rgbaBytes: rgba)
    }

    static func computeMetrics(_ image: ArchVizDecodedImage) -> ArchVizDecodedImageMetrics {
        let total = image.width * image.height
        guard total > 0 else {
            return ArchVizDecodedImageMetrics(
                width: 0, height: 0, totalPixels: 0, validFinitePixelCount: 0, validFiniteRatio: 0,
                meanLinearLuminance: 0, luminanceStandardDeviation: 0, distinctQuantizedRGBCount: 0,
                clippedBlackRatio: 1, clippedWhiteRatio: 0
            )
        }

        var lumSum = 0.0
        var lumSqSum = 0.0
        var validCount = 0
        var blackCount = 0
        var whiteCount = 0
        var distinctColors = Set<UInt32>()
        distinctColors.reserveCapacity(min(total, 32768))

        for idx in 0..<total {
            let base = idx * 4
            let r = image.rgbaBytes[base]
            let g = image.rgbaBytes[base + 1]
            let b = image.rgbaBytes[base + 2]
            let a = image.rgbaBytes[base + 3]

            let linR = ArchVizDecodedImage.srgbToLinear(r)
            let linG = ArchVizDecodedImage.srgbToLinear(g)
            let linB = ArchVizDecodedImage.srgbToLinear(b)
            let lum = 0.2126 * linR + 0.7152 * linG + 0.0722 * linB
            if lum.isFinite && a > 0 {
                validCount += 1
                lumSum += lum
                lumSqSum += lum * lum
            }
            if r == 0 && g == 0 && b == 0 { blackCount += 1 }
            if r == 255 && g == 255 && b == 255 { whiteCount += 1 }
            let packed = (UInt32(r) << 16) | (UInt32(g) << 8) | UInt32(b)
            distinctColors.insert(packed)
        }

        let mean = validCount > 0 ? lumSum / Double(validCount) : 0.0
        let variance = validCount > 0 ? max(0.0, (lumSqSum / Double(validCount)) - mean * mean) : 0.0
        return ArchVizDecodedImageMetrics(
            width: image.width,
            height: image.height,
            totalPixels: total,
            validFinitePixelCount: validCount,
            validFiniteRatio: Double(validCount) / Double(total),
            meanLinearLuminance: mean,
            luminanceStandardDeviation: sqrt(variance),
            distinctQuantizedRGBCount: distinctColors.count,
            clippedBlackRatio: Double(blackCount) / Double(total),
            clippedWhiteRatio: Double(whiteCount) / Double(total)
        )
    }

    static func compare(
        _ lhs: ArchVizDecodedImage,
        _ rhs: ArchVizDecodedImage,
        in mask: ArchVizPixelMask,
        distanceThreshold: Double = 0.03
    ) -> ArchVizMaskComparisonMetrics {
        precondition(lhs.width == rhs.width && lhs.height == rhs.height, "Comparison images must share dimensions")
        let clamped = mask.clamped(width: lhs.width, height: lhs.height)
        let count = clamped.pixelCount
        guard count > 0 else {
            return ArchVizMaskComparisonMetrics(
                maskName: mask.name,
                pixelCount: 0,
                meanAbsoluteRGBDifference: 0,
                meanEuclideanRGBDistance: 0,
                fractionExceedingDistanceThreshold: 0,
                distanceThreshold: distanceThreshold
            )
        }

        var maeSum = 0.0
        var distSum = 0.0
        var exceeding = 0

        for y in clamped.minY..<clamped.maxY {
            for x in clamped.minX..<clamped.maxX {
                let a = lhs.normalizedSRGB(x: x, y: y)
                let b = rhs.normalizedSRGB(x: x, y: y)
                let diff = a - b
                let mae = (abs(diff.x) + abs(diff.y) + abs(diff.z)) / 3.0
                let dist = sqrt(diff.x * diff.x + diff.y * diff.y + diff.z * diff.z)
                maeSum += mae
                distSum += dist
                if dist > distanceThreshold {
                    exceeding += 1
                }
            }
        }

        return ArchVizMaskComparisonMetrics(
            maskName: mask.name,
            pixelCount: count,
            meanAbsoluteRGBDifference: maeSum / Double(count),
            meanEuclideanRGBDistance: distSum / Double(count),
            fractionExceedingDistanceThreshold: Double(exceeding) / Double(count),
            distanceThreshold: distanceThreshold
        )
    }

    static func meanLinearLuminance(_ image: ArchVizDecodedImage, in mask: ArchVizPixelMask) -> Double {
        let clamped = mask.clamped(width: image.width, height: image.height)
        let count = clamped.pixelCount
        guard count > 0 else { return 0 }
        var sum = 0.0
        for y in clamped.minY..<clamped.maxY {
            for x in clamped.minX..<clamped.maxX {
                sum += image.linearLuminance(x: x, y: y)
            }
        }
        return sum / Double(count)
    }

    /// Extracts an actual architectural vertical edge directly from decoded pixel intensities by locating
    /// the strongest horizontal gradient peak on each scanline within a search band around `expectedX(y)`
    /// and fitting a linear regression line x(y) to compute true sub-pixel top-to-bottom x drift.
    static func measureVerticalEdge(
        in image: ArchVizDecodedImage,
        label: String,
        yStart: Int,
        yEnd: Int,
        searchXRange: ClosedRange<Int>
    ) -> ArchVizMeasuredVerticalEdge? {
        let minY = max(1, min(yStart, image.height - 2))
        let maxY = max(minY + 4, min(yEnd, image.height - 2))
        let minX = max(2, min(searchXRange.lowerBound, image.width - 3))
        let maxX = max(minX + 2, min(searchXRange.upperBound, image.width - 3))

        var samples: [(y: Double, x: Double)] = []
        samples.reserveCapacity(maxY - minY + 1)

        for y in minY...maxY {
            var bestX = minX
            var bestGrad = -1.0
            var gradients = [Double](repeating: 0, count: maxX - minX + 1)
            for x in minX...maxX {
                let left = image.linearLuminance(x: x - 1, y: y)
                let right = image.linearLuminance(x: x + 1, y: y)
                let grad = abs(right - left)
                gradients[x - minX] = grad
                if grad > bestGrad {
                    bestGrad = grad
                    bestX = x
                }
            }
            guard bestGrad > 0.015 else { continue }
            // Sub-pixel parabolic refinement around peak gradient
            var refinedX = Double(bestX)
            let localIdx = bestX - minX
            if localIdx > 0 && localIdx + 1 < gradients.count {
                let gL = gradients[localIdx - 1]
                let gC = gradients[localIdx]
                let gR = gradients[localIdx + 1]
                let denom = gL - 2.0 * gC + gR
                if abs(denom) > 1e-6 {
                    let delta = max(-0.5, min(0.5, 0.5 * (gL - gR) / denom))
                    refinedX += delta
                }
            }
            samples.append((y: Double(y), x: refinedX))
        }

        guard samples.count >= 8 else { return nil }

        // Ordinary least squares line fit x(y) = a + b * y
        let n = Double(samples.count)
        let meanY = samples.reduce(0.0) { $0 + $1.y } / n
        let meanX = samples.reduce(0.0) { $0 + $1.x } / n
        var cov = 0.0
        var varY = 0.0
        for s in samples {
            let dy = s.y - meanY
            cov += dy * (s.x - meanX)
            varY += dy * dy
        }
        guard varY > 1e-6 else { return nil }
        let slope = cov / varY
        let intercept = meanX - slope * meanY

        let topY = Int(samples.first!.y)
        let bottomY = Int(samples.last!.y)
        let topX = intercept + slope * Double(topY)
        let bottomX = intercept + slope * Double(bottomY)
        let absDrift = abs(bottomX - topX)
        let spanHeight = max(Double(bottomY - topY), 1.0)
        // Drift normalized per 1,000 pixels of image height
        let driftPer1000 = (absDrift / spanHeight) * 1000.0

        return ArchVizMeasuredVerticalEdge(
            label: label,
            topY: topY,
            bottomY: bottomY,
            topX: topX,
            bottomX: bottomX,
            sampleCount: samples.count,
            absoluteXDriftPixels: absDrift,
            driftPer1000HeightPixels: driftPer1000
        )
    }

    /// Evaluates whether a shadow mask under an area troffer contains genuine soft nonbinary penumbra pixels.
    /// Compares troffer-on minus troffer-off contribution inside the shadow mask, normalizing each pixel's
    /// troffer radiance to `[0, 1]` between shadow umbra and lit receiver regions.
    static func analyzeTrofferPenumbra(
        trofferOff: ArchVizDecodedImage,
        trofferOn: ArchVizDecodedImage,
        shadowMask: ArchVizPixelMask,
        litReceiverMask: ArchVizPixelMask
    ) -> ArchVizPenumbraStatistics {
        let clampedShadow = shadowMask.clamped(width: trofferOn.width, height: trofferOn.height)
        let clampedLit = litReceiverMask.clamped(width: trofferOn.width, height: trofferOn.height)

        // Compute average troffer-added linear luminance in the unoccluded lit receiver region
        var litDeltaSum = 0.0
        var litCount = 0
        for y in clampedLit.minY..<clampedLit.maxY {
            for x in clampedLit.minX..<clampedLit.maxX {
                let delta = max(0.0, trofferOn.linearLuminance(x: x, y: y) - trofferOff.linearLuminance(x: x, y: y))
                litDeltaSum += delta
                litCount += 1
            }
        }
        let litReference = max(litCount > 0 ? litDeltaSum / Double(litCount) : 0.0, 1e-6)

        var minRatio = Double.greatestFiniteMagnitude
        var maxRatio = 0.0
        var intermediateCount = 0
        var distinctBuckets = Set<Int>()
        let totalShadow = clampedShadow.pixelCount

        for y in clampedShadow.minY..<clampedShadow.maxY {
            for x in clampedShadow.minX..<clampedShadow.maxX {
                let delta = max(0.0, trofferOn.linearLuminance(x: x, y: y) - trofferOff.linearLuminance(x: x, y: y))
                let ratio = min(1.5, delta / litReference)
                minRatio = min(minRatio, ratio)
                maxRatio = max(maxRatio, ratio)
                // Intermediate penumbra band strictly away from binary 0 (umbra) and 1 (fully lit)
                if ratio > 0.12 && ratio < 0.88 {
                    intermediateCount += 1
                    distinctBuckets.insert(Int((ratio * 40.0).rounded()))
                }
            }
        }

        if totalShadow == 0 {
            minRatio = 0
        }

        return ArchVizPenumbraStatistics(
            maskName: shadowMask.name,
            pixelCount: totalShadow,
            minLuminanceRatio: minRatio,
            maxLuminanceRatio: maxRatio,
            intermediatePixelCount: intermediateCount,
            intermediatePixelFraction: totalShadow > 0 ? Double(intermediateCount) / Double(totalShadow) : 0.0,
            distinctIntermediateLevels: distinctBuckets.count
        )
    }
}
