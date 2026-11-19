import Foundation

/// A fully decoded Radiance RGBE environment in linear radiance units.
struct ArchVizRadianceImage {
    let id: String
    let width: Int
    let height: Int
    /// Interleaved linear RGB, `width * height * 3` values, row-major from the top scanline.
    let pixels: [Float]
    let maximumChannel: Float
    let meanLuminance: Double
}

/// Decodes the flat-header, new-style RLE Radiance files shipped in the ArchViz library.
///
/// The decoder rejects every structural deviation instead of guessing: unknown FORMAT
/// values, malformed scanline headers, runs that overrun a scanline, truncated data,
/// and trailing bytes after the final scanline all throw.
enum ArchVizRadianceDecoder {
    static func decode(_ data: Data, id: String) throws -> ArchVizRadianceImage {
        let bytes = [UInt8](data)
        var cursor = 0

        func malformed(_ reason: String) -> ArchVizResourceError {
            .malformedContainer(id: id, reason: reason)
        }

        func readLine() throws -> String {
            guard let end = bytes[cursor...].firstIndex(of: 0x0A) else {
                throw malformed("Radiance header line is unterminated")
            }
            let line = String(decoding: bytes[cursor..<end], as: UTF8.self)
            cursor = end + 1
            return line
        }

        var header: [String] = []
        while true {
            let line = try readLine()
            if line.isEmpty { break }
            header.append(line)
        }
        guard let magic = header.first, magic.hasPrefix("#?RADIANCE") || magic.hasPrefix("#?RGBE") else {
            throw malformed("missing Radiance magic")
        }
        guard header.filter({ $0.hasPrefix("FORMAT=") }) == ["FORMAT=32-bit_rle_rgbe"] else {
            throw malformed("unsupported Radiance FORMAT")
        }

        let resolution = try readLine().split(separator: " ")
        guard resolution.count == 4,
              resolution[0] == "-Y",
              resolution[2] == "+X",
              let height = Int(resolution[1]),
              let width = Int(resolution[3]),
              height > 0,
              width >= 8, width <= 32767 else {
            throw malformed("unsupported Radiance resolution line")
        }

        var rgbe = [UInt8](repeating: 0, count: width * height * 4)
        for row in 0..<height {
            guard cursor + 4 <= bytes.count,
                  bytes[cursor] == 2, bytes[cursor + 1] == 2,
                  bytes[cursor + 2] & 0x80 == 0 else {
                throw malformed("invalid RLE scanline header at row \(row)")
            }
            let encodedWidth = Int(bytes[cursor + 2]) << 8 | Int(bytes[cursor + 3])
            guard encodedWidth == width else {
                throw malformed("scanline width differs from the resolution line at row \(row)")
            }
            cursor += 4
            let rowBase = row * width * 4
            for channel in 0..<4 {
                var x = 0
                while x < width {
                    guard cursor < bytes.count else {
                        throw malformed("truncated RLE data at row \(row)")
                    }
                    let count = Int(bytes[cursor])
                    cursor += 1
                    if count > 128 {
                        let run = count - 128
                        guard run > 0, x + run <= width, cursor < bytes.count else {
                            throw malformed("invalid RLE run at row \(row)")
                        }
                        let value = bytes[cursor]
                        cursor += 1
                        for index in 0..<run {
                            rgbe[rowBase + (x + index) * 4 + channel] = value
                        }
                        x += run
                    } else {
                        guard count > 0, x + count <= width, cursor + count <= bytes.count else {
                            throw malformed("invalid RLE literal at row \(row)")
                        }
                        for index in 0..<count {
                            rgbe[rowBase + (x + index) * 4 + channel] = bytes[cursor + index]
                        }
                        cursor += count
                        x += count
                    }
                }
            }
        }
        guard cursor == bytes.count else {
            throw malformed("trailing bytes follow the final scanline")
        }

        let pixelCount = width * height
        var pixels = [Float](repeating: 0, count: pixelCount * 3)
        var maximum: Float = 0
        var luminanceSum = 0.0
        for index in 0..<pixelCount {
            let exponent = Int(rgbe[index * 4 + 3])
            guard exponent != 0 else { continue }
            let scale = Double(sign: .plus, exponent: exponent - 136, significand: 1.0)
            let red = (Double(rgbe[index * 4]) + 0.5) * scale
            let green = (Double(rgbe[index * 4 + 1]) + 0.5) * scale
            let blue = (Double(rgbe[index * 4 + 2]) + 0.5) * scale
            pixels[index * 3] = Float(red)
            pixels[index * 3 + 1] = Float(green)
            pixels[index * 3 + 2] = Float(blue)
            maximum = max(maximum, Float(red), Float(green), Float(blue))
            luminanceSum += 0.2126 * red + 0.7152 * green + 0.0722 * blue
        }
        return ArchVizRadianceImage(
            id: id,
            width: width,
            height: height,
            pixels: pixels,
            maximumChannel: maximum,
            meanLuminance: luminanceSum / Double(pixelCount)
        )
    }
}
