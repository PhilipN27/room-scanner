import CoreGraphics
import CryptoKit
import Foundation
import ImageIO

/// Reads the bundled ArchViz CC0 library from local files only.
///
/// The reviewed manifest supplies each resource's file, byte count, SHA-256 digest,
/// format class, and physical scale. Every read verifies those values before decoding.
/// A missing, truncated, or altered file throws a typed error. The catalog never
/// fetches a remote URL and never substitutes a placeholder.
final class ArchVizResourceCatalog {
    static let manifestResourceName = "ArchVizResourceManifest"
    static let manifestFileName = "ArchVizResourceManifest.json"
    /// The reviewed surface-container set is ASTC, KTX2, or PNG. This build decodes PNG only.
    static let surfaceContainer = "png"
    static let surfaceContainerReason = "surface textures must use ASTC, KTX2, or PNG, and this build decodes PNG only"
    private static let pngSignature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
    private static let jpegSignature: [UInt8] = [0xFF, 0xD8, 0xFF]

    let manifest: ArchVizResourceManifest
    private let directoryURL: URL
    private let recordsByID: [String: ArchVizResourceRecord]

    convenience init(bundle: Bundle) throws {
        guard let manifestURL = bundle.url(
            forResource: Self.manifestResourceName,
            withExtension: "json"
        ) else {
            throw ArchVizResourceError.manifestUnreadable(reason: "the manifest is not in the app bundle")
        }
        try self.init(manifestURL: manifestURL)
    }

    init(manifestURL: URL) throws {
        let manifest = try Self.readManifest(at: manifestURL)
        var records: [String: ArchVizResourceRecord] = [:]
        for record in manifest.resources {
            guard records.updateValue(record, forKey: record.id) == nil else {
                throw ArchVizResourceError.manifestUnreadable(reason: "duplicate resource identity \(record.id)")
            }
        }
        self.manifest = manifest
        self.directoryURL = manifestURL.deletingLastPathComponent()
        self.recordsByID = records
    }

    func record(for id: String) throws -> ArchVizResourceRecord {
        guard let record = recordsByID[id] else {
            throw ArchVizResourceError.unknownResource(id: id)
        }
        return record
    }

    /// Returns the file bytes only after the size and SHA-256 digest match the manifest.
    func verifiedData(for id: String) throws -> Data {
        let record = try record(for: id)
        let url = directoryURL.appendingPathComponent(record.file, isDirectory: false)
        guard FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url) else {
            throw ArchVizResourceError.missingFile(id: id)
        }
        guard data.count == record.byteCount else {
            throw ArchVizResourceError.byteCountMismatch(id: id, expected: record.byteCount, actual: data.count)
        }
        guard Self.sha256Hex(data) == record.sha256 else {
            throw ArchVizResourceError.digestMismatch(id: id)
        }
        return data
    }

    /// Fully decodes a PNG surface texture and checks its dimensions and channel count against the manifest.
    /// A JPEG or any other payload throws a typed error, and no placeholder is returned.
    func decodeTexture(for id: String) throws -> ArchVizDecodedTexture {
        let record = try record(for: id)
        guard record.format.container == Self.surfaceContainer else {
            throw ArchVizResourceError.malformedContainer(id: id, reason: Self.surfaceContainerReason)
        }
        let data = try verifiedData(for: id)
        let bytes = [UInt8](data)
        guard bytes.starts(with: Self.pngSignature) else {
            let reason = bytes.starts(with: Self.jpegSignature)
                ? "JPEG content is not an approved surface format"
                : "PNG signature is missing"
            throw ArchVizResourceError.malformedContainer(id: id, reason: reason)
        }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) == 1,
              (CGImageSourceGetType(source) as String?) == "public.png",
              let decoded = CGImageSourceCreateImageAtIndex(
                  source,
                  0,
                  [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
              ) else {
            throw ArchVizResourceError.decodeFailed(id: id)
        }
        guard decoded.width == record.format.width, decoded.height == record.format.height else {
            throw ArchVizResourceError.dimensionMismatch(
                id: id,
                expectedWidth: record.format.width,
                expectedHeight: record.format.height,
                actualWidth: decoded.width,
                actualHeight: decoded.height
            )
        }
        let isMonochrome = record.format.channels == "gray8"
        guard isMonochrome || record.format.channels == "rgb8" else {
            throw ArchVizResourceError.malformedContainer(id: id, reason: "unsupported channel class")
        }
        // Drawing into a context of the declared channel layout forces the pixel decode.
        let colorSpace = isMonochrome ? CGColorSpaceCreateDeviceGray() : CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = isMonochrome ? CGImageAlphaInfo.none.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue
        guard let context = CGContext(
            data: nil,
            width: decoded.width,
            height: decoded.height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            throw ArchVizResourceError.decodeFailed(id: id)
        }
        context.draw(decoded, in: CGRect(x: 0, y: 0, width: decoded.width, height: decoded.height))
        guard context.makeImage() != nil else {
            throw ArchVizResourceError.decodeFailed(id: id)
        }
        let expectedModel: CGColorSpaceModel = isMonochrome ? .monochrome : .rgb
        guard decoded.colorSpace?.model == expectedModel else {
            throw ArchVizResourceError.malformedContainer(id: id, reason: "decoded color model differs from the manifest")
        }
        return ArchVizDecodedTexture(
            id: id,
            width: decoded.width,
            height: decoded.height,
            channelCount: isMonochrome ? 1 : 3
        )
    }

    /// Fully decodes a Radiance RGBE environment and checks its declared resolution.
    func decodeEnvironment(for id: String) throws -> ArchVizRadianceImage {
        let record = try record(for: id)
        guard record.format.container == "radiance-rgbe" else {
            throw ArchVizResourceError.malformedContainer(id: id, reason: "environment containers must be Radiance RGBE")
        }
        let data = try verifiedData(for: id)
        let image = try ArchVizRadianceDecoder.decode(data, id: id)
        guard image.width == record.format.width, image.height == record.format.height else {
            throw ArchVizResourceError.dimensionMismatch(
                id: id,
                expectedWidth: record.format.width,
                expectedHeight: record.format.height,
                actualWidth: image.width,
                actualHeight: image.height
            )
        }
        return image
    }

    static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func readManifest(at url: URL) throws -> ArchVizResourceManifest {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw ArchVizResourceError.manifestUnreadable(reason: "the manifest cannot be read")
        }
        do {
            return try JSONDecoder().decode(ArchVizResourceManifest.self, from: data)
        } catch {
            throw ArchVizResourceError.manifestUnreadable(reason: "the manifest does not match the reviewed schema")
        }
    }
}

struct ArchVizDecodedTexture: Equatable {
    let id: String
    let width: Int
    let height: Int
    let channelCount: Int
}

enum ArchVizResourceError: Error, Equatable {
    case manifestUnreadable(reason: String)
    case unknownResource(id: String)
    case missingFile(id: String)
    case byteCountMismatch(id: String, expected: Int, actual: Int)
    case digestMismatch(id: String)
    case malformedContainer(id: String, reason: String)
    case decodeFailed(id: String)
    case dimensionMismatch(id: String, expectedWidth: Int, expectedHeight: Int, actualWidth: Int, actualHeight: Int)
}

/// Mirrors ArchVizResourceManifest.json. Only fields the app reads are modeled.
struct ArchVizResourceManifest: Decodable, Equatable {
    let schemaVersion: Int
    let licenseFile: String
    let resources: [ArchVizResourceRecord]
    let finishes: [ArchVizFinishRecord]
    let hdris: [ArchVizHDRIRecord]
}

struct ArchVizResourceRecord: Decodable, Equatable {
    let id: String
    let role: String
    let file: String
    let byteCount: Int
    let sha256: String
    let format: ArchVizFormat
    let license: ArchVizLicense
    let physicalScale: ArchVizPhysicalScale
    /// Present on environment maps: the reviewed lighting category and its retained provider metadata.
    let environmentReview: ArchVizEnvironmentReview?
}

/// The reviewed lighting category of an HDRI. Surface records do not carry one.
struct ArchVizEnvironmentReview: Decodable, Equatable {
    let category: String
    let setting: String
    let lightSource: String
    let timeOfDay: String
    let providerTags: [String]
}

struct ArchVizFormat: Decodable, Equatable {
    let container: String
    let width: Int
    let height: Int
    let channels: String
    let colorInterpretation: String
}

struct ArchVizLicense: Decodable, Equatable {
    let spdx: String
    let url: String
}

/// Surface records carry meters and a basis. Environment records carry equirectangular geometry instead.
struct ArchVizPhysicalScale: Decodable, Equatable {
    let kind: String?
    let widthMeters: Double?
    let heightMeters: Double?
    let basis: String?
    let motifGrid: ArchVizMotifGrid?
    let equirectangularWidthPixels: Int?
    let equirectangularHeightPixels: Int?
    let horizontalDegrees: Double?
    let verticalDegrees: Double?
}

/// The measured motif count of a calibrated sheet: whole pattern cells across and down its declared repeat.
struct ArchVizMotifGrid: Decodable, Equatable {
    let columns: Int
    let rows: Int
    let motifWidthMeters: Double
    let motifHeightMeters: Double
}

struct ArchVizFinishRecord: Decodable, Equatable {
    let finishID: String
    let displayName: String
    let albedoResourceID: String
    let normalResourceID: String?
    let roughnessResourceID: String?
    let matchKind: String
    let matchNote: String
    let uvScaleMeters: ArchVizUVScale
}

struct ArchVizUVScale: Decodable, Equatable {
    let width: Double
    let height: Double
}

struct ArchVizHDRIRecord: Decodable, Equatable {
    let hdri: String
    let label: String
    let resourceID: String
    let file: String
}
