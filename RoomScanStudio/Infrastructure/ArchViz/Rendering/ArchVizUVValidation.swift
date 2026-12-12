import CoreGraphics
import Foundation
import ImageIO
import simd
import UniformTypeIdentifiers
import RoomScanCore

/// One detected UV1 triangle overlap exceeding the declared UV epsilon.
struct ArchVizUVOverlapPair: Equatable, Sendable, Codable {
    let triangleA: Int
    let triangleB: Int
    let chartA: Int32
    let chartB: Int32
    let penetrationDepth: Double
    let overlapArea: Double
}

/// Complete independent UV1 validation report for VAL-RENDER-014.
struct ArchVizUVValidationReport: Equatable, Sendable, Codable {
    let meshName: String
    let inputDigest: String
    let settingsDigest: String
    let uvCacheKey: String
    let artifactDigest: String
    let vertexCount: Int
    let triangleCount: Int
    let chartCount: Int
    let atlasWidth: Int
    let atlasHeight: Int
    let atlasCount: Int
    let minU: Double
    let maxU: Double
    let minV: Double
    let maxV: Double
    let maxPositionError: Double
    let maxUV0Error: Double
    let minTriangleUVArea: Double
    let totalUVArea: Double
    let overlapPairCount: Int
    let maxObservedOverlapPenetration: Double
    let overlappingPairs: [ArchVizUVOverlapPair]
    let violations: [String]

    var isValid: Bool { violations.isEmpty }
}

/// Independent UV1 geometry, source-attribute preservation, area, digest, and 2D overlap checker.
enum ArchVizUVValidator {
    static let uvRangeTolerance: Double = 1e-6
    static let sourceAttributeTolerance: Double = 1e-6
    static let overlapEpsilon: Double = 1e-5
    private static let spatialGridDimension = 64

    static func validate(
        _ output: ArchVizUVParameterizedMesh,
        against source: RoomNeutralMesh,
        options: ArchVizUVParameterizationOptions,
        parameterizerID: String = ArchVizUVParameterizationOptions.defaultParameterizerID
    ) -> ArchVizUVValidationReport {
        validate(output, against: ArchVizUVMeshInput(source), options: options, parameterizerID: parameterizerID)
    }

    static func validate(
        _ output: ArchVizUVParameterizedMesh,
        against source: ArchVizUVMeshInput,
        options: ArchVizUVParameterizationOptions,
        parameterizerID: String = ArchVizUVParameterizationOptions.defaultParameterizerID
    ) -> ArchVizUVValidationReport {
        var violations: [String] = []

        if output.atlasWidth <= 0 || output.atlasHeight <= 0 {
            violations.append("atlas dimensions must be positive (got \(output.atlasWidth)x\(output.atlasHeight))")
        }
        if output.atlasCount != 1 {
            violations.append("atlasCount must be 1 for single non-overlapping atlas (got \(output.atlasCount))")
        }
        if output.chartCount <= 0 {
            violations.append("chartCount must be positive (got \(output.chartCount))")
        }

        let outVertexCount = output.positions.count
        if outVertexCount == 0 {
            violations.append("output has zero vertices")
        }
        if output.normals.count != outVertexCount ||
           output.tangents.count != outVertexCount ||
           output.uv0.count != outVertexCount ||
           output.uv1.count != outVertexCount ||
           output.sourceVertexIndices.count != outVertexCount ||
           output.chartIndices.count != outVertexCount {
            violations.append("output vertex attribute array counts are inconsistent")
        }

        if output.indices.count != source.indices.count {
            violations.append("output index count \(output.indices.count) differs from source \(source.indices.count)")
        }
        if output.indices.count % 3 != 0 || output.indices.isEmpty {
            violations.append("output index count \(output.indices.count) is empty or not divisible by 3")
        }

        // Check UV1 bounds, finiteness, chart assignment, and per-vertex source position/UV0 preservation.
        var minU = Double.infinity
        var maxU = -Double.infinity
        var minV = Double.infinity
        var maxV = -Double.infinity
        var maxPositionError = 0.0
        var maxUV0Error = 0.0

        let checkVertexCount = min(
            outVertexCount,
            output.uv0.count,
            output.uv1.count,
            output.sourceVertexIndices.count,
            output.chartIndices.count
        )

        var nonFiniteUV1Count = 0
        var outOfRangeUV1Count = 0
        var invalidXrefCount = 0
        var unmappedChartCount = 0
        var positionDriftCount = 0
        var uv0DriftCount = 0

        for i in 0..<checkVertexCount {
            let uv = output.uv1[i]
            if !uv.x.isFinite || !uv.y.isFinite {
                nonFiniteUV1Count += 1
            } else {
                minU = min(minU, uv.x)
                maxU = max(maxU, uv.x)
                minV = min(minV, uv.y)
                maxV = max(maxV, uv.y)
                if uv.x < -uvRangeTolerance || uv.x > 1.0 + uvRangeTolerance ||
                   uv.y < -uvRangeTolerance || uv.y > 1.0 + uvRangeTolerance {
                    outOfRangeUV1Count += 1
                }
            }

            if output.chartIndices[i] < 0 {
                unmappedChartCount += 1
            }

            let xref = Int(output.sourceVertexIndices[i])
            if xref < 0 || xref >= source.positions.count || xref >= source.uv0.count {
                invalidXrefCount += 1
                continue
            }

            let srcPos = source.positions[xref]
            let outPos = output.positions[i]
            let posErr = max(abs(outPos.x - srcPos.x), max(abs(outPos.y - srcPos.y), abs(outPos.z - srcPos.z)))
            if !posErr.isFinite || posErr > sourceAttributeTolerance {
                positionDriftCount += 1
            }
            if posErr.isFinite {
                maxPositionError = max(maxPositionError, posErr)
            }

            let srcUV0 = source.uv0[xref]
            let outUV0 = output.uv0[i]
            let uvErr = max(abs(outUV0.x - srcUV0.x), abs(outUV0.y - srcUV0.y))
            if !uvErr.isFinite || uvErr > sourceAttributeTolerance {
                uv0DriftCount += 1
            }
            if uvErr.isFinite {
                maxUV0Error = max(maxUV0Error, uvErr)
            }
        }

        if nonFiniteUV1Count > 0 {
            violations.append("\(nonFiniteUV1Count) vertices have non-finite UV1 coordinates")
        }
        if outOfRangeUV1Count > 0 {
            violations.append("\(outOfRangeUV1Count) vertices have UV1 outside [0, 1] beyond tolerance \(uvRangeTolerance)")
        }
        if unmappedChartCount > 0 {
            violations.append("\(unmappedChartCount) vertices have unmapped negative chart index")
        }
        if invalidXrefCount > 0 {
            violations.append("\(invalidXrefCount) vertices reference out-of-range source vertices")
        }
        if positionDriftCount > 0 {
            violations.append("\(positionDriftCount) vertices drifted in position beyond \(sourceAttributeTolerance)")
        }
        if uv0DriftCount > 0 {
            violations.append("\(uv0DriftCount) vertices drifted in UV0 beyond \(sourceAttributeTolerance)")
        }

        // Check index validity, per-triangle source geometry preservation, and UV1 triangle area.
        var outOfRangeIndexCount = 0
        for idx in output.indices where Int(idx) >= outVertexCount {
            outOfRangeIndexCount += 1
        }
        if outOfRangeIndexCount > 0 {
            violations.append("\(outOfRangeIndexCount) output indices exceed vertexCount \(outVertexCount)")
        }

        struct UVTriangle {
            let index: Int
            let chart: Int32
            let a: SIMD2<Double>
            let b: SIMD2<Double>
            let c: SIMD2<Double>
            let minX: Double
            let maxX: Double
            let minY: Double
            let maxY: Double
            let area: Double
        }

        var triangles: [UVTriangle] = []
        var minTriangleUVArea = Double.infinity
        var totalUVArea = 0.0
        var zeroAreaTriangleCount = 0
        var mismatchedTriangleAttributeCount = 0

        if outOfRangeIndexCount == 0 && output.indices.count % 3 == 0 && output.indices.count == source.indices.count {
            let triCount = output.indices.count / 3
            triangles.reserveCapacity(triCount)

            for t in 0..<triCount {
                let oi0 = Int(output.indices[t * 3])
                let oi1 = Int(output.indices[t * 3 + 1])
                let oi2 = Int(output.indices[t * 3 + 2])

                // Verify triangle t's 3 vertices preserve source triangle t's positions and UV0s.
                let si0 = Int(source.indices[t * 3])
                let si1 = Int(source.indices[t * 3 + 1])
                let si2 = Int(source.indices[t * 3 + 2])
                if si0 < source.positions.count && si1 < source.positions.count && si2 < source.positions.count &&
                   si0 < source.uv0.count && si1 < source.uv0.count && si2 < source.uv0.count {
                    let triPairs = [(oi0, si0), (oi1, si1), (oi2, si2)]
                    for (oi, si) in triPairs {
                        let pErr = max(
                            abs(output.positions[oi].x - source.positions[si].x),
                            max(abs(output.positions[oi].y - source.positions[si].y),
                                abs(output.positions[oi].z - source.positions[si].z))
                        )
                        let uErr = max(
                            abs(output.uv0[oi].x - source.uv0[si].x),
                            abs(output.uv0[oi].y - source.uv0[si].y)
                        )
                        if !pErr.isFinite || pErr > sourceAttributeTolerance || !uErr.isFinite || uErr > sourceAttributeTolerance {
                            mismatchedTriangleAttributeCount += 1
                        }
                        if pErr.isFinite { maxPositionError = max(maxPositionError, pErr) }
                        if uErr.isFinite { maxUV0Error = max(maxUV0Error, uErr) }
                    }
                }

                let a = output.uv1[oi0]
                var b = output.uv1[oi1]
                var c = output.uv1[oi2]
                guard a.x.isFinite && a.y.isFinite && b.x.isFinite && b.y.isFinite && c.x.isFinite && c.y.isFinite else {
                    zeroAreaTriangleCount += 1
                    continue
                }
                let signed2 = cross2D(b - a, c - a)
                let area = 0.5 * abs(signed2)
                if !area.isFinite || area <= 0.0 {
                    zeroAreaTriangleCount += 1
                    minTriangleUVArea = min(minTriangleUVArea, 0.0)
                    continue
                }
                // Orient CCW for SAT outward normals and Sutherland-Hodgman half-plane clipping.
                if signed2 < 0.0 {
                    swap(&b, &c)
                }
                minTriangleUVArea = min(minTriangleUVArea, area)
                totalUVArea += area
                let minX = min(a.x, min(b.x, c.x))
                let maxX = max(a.x, max(b.x, c.x))
                let minY = min(a.y, min(b.y, c.y))
                let maxY = max(a.y, max(b.y, c.y))
                triangles.append(UVTriangle(
                    index: t,
                    chart: output.chartIndices[oi0],
                    a: a,
                    b: b,
                    c: c,
                    minX: minX,
                    maxX: maxX,
                    minY: minY,
                    maxY: maxY,
                    area: area
                ))
            }
        }

        if mismatchedTriangleAttributeCount > 0 {
            violations.append("\(mismatchedTriangleAttributeCount) triangle corner attributes failed to match source positions/UV0")
        }
        if zeroAreaTriangleCount > 0 {
            violations.append("\(zeroAreaTriangleCount) packed UV1 triangles have zero or non-finite area")
        }

        // Spatial-grid accelerated exact 2D SAT overlap check across all packed UV1 triangles.
        var overlappingPairs: [ArchVizUVOverlapPair] = []
        var maxObservedOverlapPenetration = 0.0

        if !triangles.isEmpty {
            let n = spatialGridDimension
            var grid = [[Int]](repeating: [], count: n * n)
            for idx in 0..<triangles.count {
                let tri = triangles[idx]
                let gx0 = max(0, min(n - 1, Int(floor(tri.minX * Double(n)))))
                let gx1 = max(0, min(n - 1, Int(floor(tri.maxX * Double(n)))))
                let gy0 = max(0, min(n - 1, Int(floor(tri.minY * Double(n)))))
                let gy1 = max(0, min(n - 1, Int(floor(tri.maxY * Double(n)))))
                for gy in gy0...gy1 {
                    let rowBase = gy * n
                    for gx in gx0...gx1 {
                        grid[rowBase + gx].append(idx)
                    }
                }
            }

            var testedPairs = Set<UInt64>()
            for cell in grid where cell.count > 1 {
                for i in 0..<(cell.count - 1) {
                    let idxA = cell[i]
                    let triA = triangles[idxA]
                    for j in (i + 1)..<cell.count {
                        let idxB = cell[j]
                        let lo = min(idxA, idxB)
                        let hi = max(idxA, idxB)
                        let pairKey = (UInt64(lo) << 32) | UInt64(hi)
                        guard testedPairs.insert(pairKey).inserted else { continue }

                        let triB = triangles[idxB]
                        // Fast AABB rejection: if separated along X or Y, triangles cannot overlap.
                        if triA.maxX <= triB.minX + overlapEpsilon ||
                           triB.maxX <= triA.minX + overlapEpsilon ||
                           triA.maxY <= triB.minY + overlapEpsilon ||
                           triB.maxY <= triA.minY + overlapEpsilon {
                            continue
                        }

                        let penetration = trianglePenetrationDepth(
                            (triA.a, triA.b, triA.c),
                            (triB.a, triB.b, triB.c)
                        )
                        if penetration > maxObservedOverlapPenetration {
                            maxObservedOverlapPenetration = penetration
                        }
                        if penetration > overlapEpsilon {
                            let overlapArea = intersectionArea(
                                (triA.a, triA.b, triA.c),
                                (triB.a, triB.b, triB.c)
                            )
                            overlappingPairs.append(ArchVizUVOverlapPair(
                                triangleA: min(triA.index, triB.index),
                                triangleB: max(triA.index, triB.index),
                                chartA: triA.index < triB.index ? triA.chart : triB.chart,
                                chartB: triA.index < triB.index ? triB.chart : triA.chart,
                                penetrationDepth: penetration,
                                overlapArea: overlapArea
                            ))
                        }
                    }
                }
            }
        }

        if !overlappingPairs.isEmpty {
            overlappingPairs.sort { ($0.triangleA, $0.triangleB) < ($1.triangleA, $1.triangleB) }
            violations.append(
                "\(overlappingPairs.count) UV1 triangle pairs overlap beyond epsilon \(overlapEpsilon) (max penetration \(maxObservedOverlapPenetration))"
            )
        }

        // Verify canonical input, settings, cache key, and artifact digests.
        do {
            let chartSettings = try options.canonicalChartSettings(parameterizerID: parameterizerID)
            let expectedIdentity = try RoomUVCacheIdentity(
                meshName: source.name,
                positions: source.positions,
                normals: source.normals,
                tangents: source.tangents,
                uv0: source.uv0,
                indices: source.indices,
                submeshes: source.submeshes,
                settings: chartSettings
            )
            if output.inputDigest != expectedIdentity.inputDigest {
                violations.append("output inputDigest does not match canonical input digest")
            }
            if output.settingsDigest != expectedIdentity.settingsDigest {
                violations.append("output settingsDigest does not match canonical settings digest")
            }
            if output.uvCacheKey != expectedIdentity.cacheKey {
                violations.append("output uvCacheKey does not match canonical cache key")
            }
        } catch {
            violations.append("unable to recompute canonical input/settings digests: \(error)")
        }

        do {
            let expectedArtifactDigest = try RoomBakeCacheIdentity.canonicalUV1ArtifactDigest(
                atlasWidth: output.atlasWidth,
                atlasHeight: output.atlasHeight,
                chartCount: output.chartCount,
                texelsPerUnit: output.texelsPerUnit,
                sourceVertexIndices: output.sourceVertexIndices,
                positions: output.positions,
                normals: output.normals,
                tangents: output.tangents,
                uv0: output.uv0,
                uv1: output.uv1,
                chartIndices: output.chartIndices,
                indices: output.indices,
                submeshes: output.submeshes
            )
            if output.artifactDigest != expectedArtifactDigest {
                violations.append("output artifactDigest does not match recomputed canonical UV1 artifact digest")
            }
        } catch {
            violations.append("unable to recompute canonical UV1 artifact digest: \(error)")
        }

        return ArchVizUVValidationReport(
            meshName: output.meshName,
            inputDigest: output.inputDigest,
            settingsDigest: output.settingsDigest,
            uvCacheKey: output.uvCacheKey,
            artifactDigest: output.artifactDigest,
            vertexCount: outVertexCount,
            triangleCount: output.triangleCount,
            chartCount: output.chartCount,
            atlasWidth: output.atlasWidth,
            atlasHeight: output.atlasHeight,
            atlasCount: output.atlasCount,
            minU: minU.isFinite ? minU : 0.0,
            maxU: maxU.isFinite ? maxU : 0.0,
            minV: minV.isFinite ? minV : 0.0,
            maxV: maxV.isFinite ? maxV : 0.0,
            maxPositionError: maxPositionError,
            maxUV0Error: maxUV0Error,
            minTriangleUVArea: minTriangleUVArea.isFinite ? minTriangleUVArea : 0.0,
            totalUVArea: totalUVArea,
            overlapPairCount: overlappingPairs.count,
            maxObservedOverlapPenetration: maxObservedOverlapPenetration,
            overlappingPairs: overlappingPairs,
            violations: violations
        )
    }

    // MARK: - Exact 2D SAT Penetration & Sutherland-Hodgman Intersection Area

    private static func cross2D(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double {
        a.x * b.y - a.y * b.x
    }

    /// Computes exact Euclidean penetration depth of two CCW 2D triangles via SAT over all 6 outward edge normals.
    /// Negative means strictly disjoint; 0 means touching only at a shared boundary edge or vertex;
    /// positive means overlapping interiors with minimum translation separation distance equal to the return value.
    static func trianglePenetrationDepth(
        _ t1: (SIMD2<Double>, SIMD2<Double>, SIMD2<Double>),
        _ t2: (SIMD2<Double>, SIMD2<Double>, SIMD2<Double>)
    ) -> Double {
        let v1 = [t1.0, t1.1, t1.2]
        let v2 = [t2.0, t2.1, t2.2]
        var minPenetration = Double.infinity

        func testEdges(of polyA: [SIMD2<Double>], against polyB: [SIMD2<Double>]) -> Double {
            var localMin = Double.infinity
            for i in 0..<3 {
                let p = polyA[i]
                let q = polyA[(i + 1) % 3]
                let edge = q - p
                let len = hypot(edge.x, edge.y)
                guard len > 0 else { continue }
                // Outward unit normal for CCW edge p -> q.
                let n = SIMD2<Double>(edge.y / len, -edge.x / len)
                let maxA = max(simd_dot(polyA[0], n), max(simd_dot(polyA[1], n), simd_dot(polyA[2], n)))
                let minB = min(simd_dot(polyB[0], n), min(simd_dot(polyB[1], n), simd_dot(polyB[2], n)))
                let pen = maxA - minB
                if pen < localMin {
                    localMin = pen
                }
            }
            return localMin
        }

        minPenetration = min(minPenetration, testEdges(of: v1, against: v2))
        if minPenetration <= 0.0 {
            return minPenetration
        }
        minPenetration = min(minPenetration, testEdges(of: v2, against: v1))
        return minPenetration
    }

    /// Exact intersection area of two CCW 2D triangles via Sutherland-Hodgman polygon clipping.
    static func intersectionArea(
        _ t1: (SIMD2<Double>, SIMD2<Double>, SIMD2<Double>),
        _ t2: (SIMD2<Double>, SIMD2<Double>, SIMD2<Double>)
    ) -> Double {
        var polygon = [t1.0, t1.1, t1.2]
        let clipEdges = [(t2.0, t2.1), (t2.1, t2.2), (t2.2, t2.0)]

        for (edgeStart, edgeEnd) in clipEdges {
            guard !polygon.isEmpty else { return 0.0 }
            let edgeVec = edgeEnd - edgeStart
            var output: [SIMD2<Double>] = []
            output.reserveCapacity(polygon.count + 1)

            var prev = polygon[polygon.count - 1]
            var prevSide = cross2D(edgeVec, prev - edgeStart)
            for curr in polygon {
                let currSide = cross2D(edgeVec, curr - edgeStart)
                let prevIn = prevSide >= 0.0
                let currIn = currSide >= 0.0

                if currIn {
                    if !prevIn {
                        let denom = prevSide - currSide
                        if abs(denom) > 0 {
                            let t = prevSide / denom
                            output.append(prev + (curr - prev) * t)
                        }
                    }
                    output.append(curr)
                } else if prevIn {
                    let denom = prevSide - currSide
                    if abs(denom) > 0 {
                        let t = prevSide / denom
                        output.append(prev + (curr - prev) * t)
                    }
                }
                prev = curr
                prevSide = currSide
            }
            polygon = output
        }

        guard polygon.count >= 3 else { return 0.0 }
        var sum = 0.0
        for i in 0..<polygon.count {
            let a = polygon[i]
            let b = polygon[(i + 1) % polygon.count]
            sum += a.x * b.y - b.x * a.y
        }
        return 0.5 * abs(sum)
    }
}

/// Renders a deterministic PNG chart visualization of packed UV1 triangles for XCTest evidence attachments.
enum ArchVizUVVisualizationRenderer {
    static func renderPNG(
        mesh: ArchVizUVParameterizedMesh,
        overlappingTriangles: Set<Int> = [],
        size: Int = 1024
    ) throws -> Data {
        guard size >= 64, size <= 4096 else {
            throw ArchVizRenderFault.invalidRenderParameters(reason: "UV visualization size \(size) out of range")
        }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            throw ArchVizRenderFault.imageWriterFailed(format: "PNG", reason: "failed to create CoreGraphics context for UV visualization")
        }

        let dim = CGFloat(size)
        // Dark slate background with subtle [0, 1] grid lines.
        ctx.setFillColor(red: 0.09, green: 0.11, blue: 0.14, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: dim, height: dim))

        ctx.setStrokeColor(red: 0.22, green: 0.26, blue: 0.32, alpha: 0.65)
        ctx.setLineWidth(1.0)
        for step in 1..<8 {
            let coord = dim * CGFloat(step) / 8.0
            ctx.move(to: CGPoint(x: coord, y: 0))
            ctx.addLine(to: CGPoint(x: coord, y: dim))
            ctx.move(to: CGPoint(x: 0, y: coord))
            ctx.addLine(to: CGPoint(x: dim, y: coord))
        }
        ctx.strokePath()

        let triCount = mesh.indices.count / 3
        ctx.setLineWidth(0.75)

        for t in 0..<triCount {
            let i0 = Int(mesh.indices[t * 3])
            let i1 = Int(mesh.indices[t * 3 + 1])
            let i2 = Int(mesh.indices[t * 3 + 2])
            let uv0 = mesh.uv1[i0]
            let uv1 = mesh.uv1[i1]
            let uv2 = mesh.uv1[i2]

            let p0 = CGPoint(x: CGFloat(uv0.x) * dim, y: CGFloat(uv0.y) * dim)
            let p1 = CGPoint(x: CGFloat(uv1.x) * dim, y: CGFloat(uv1.y) * dim)
            let p2 = CGPoint(x: CGFloat(uv2.x) * dim, y: CGFloat(uv2.y) * dim)

            let chart = mesh.chartIndices[i0]
            let (r, g, b): (CGFloat, CGFloat, CGFloat)
            if overlappingTriangles.contains(t) {
                (r, g, b) = (0.95, 0.15, 0.15)
            } else {
                (r, g, b) = chartColor(chartIndex: Int(chart))
            }

            ctx.beginPath()
            ctx.move(to: p0)
            ctx.addLine(to: p1)
            ctx.addLine(to: p2)
            ctx.closePath()
            ctx.setFillColor(red: r, green: g, blue: b, alpha: 0.72)
            ctx.fillPath()

            ctx.beginPath()
            ctx.move(to: p0)
            ctx.addLine(to: p1)
            ctx.addLine(to: p2)
            ctx.closePath()
            ctx.setStrokeColor(red: 0.96, green: 0.98, blue: 1.0, alpha: 0.85)
            ctx.strokePath()
        }

        // Atlas border.
        ctx.setStrokeColor(red: 0.85, green: 0.90, blue: 0.95, alpha: 1.0)
        ctx.setLineWidth(2.0)
        ctx.stroke(CGRect(x: 1, y: 1, width: dim - 2, height: dim - 2))

        guard let cgImage = ctx.makeImage() else {
            throw ArchVizRenderFault.imageWriterFailed(format: "PNG", reason: "failed to extract CGImage for UV visualization")
        }
        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            mutableData,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw ArchVizRenderFault.imageWriterFailed(format: "PNG", reason: "failed to initialize PNG destination")
        }
        CGImageDestinationAddImage(dest, cgImage, nil)
        guard CGImageDestinationFinalize(dest) else {
            throw ArchVizRenderFault.imageWriterFailed(format: "PNG", reason: "failed to finalize PNG data")
        }
        return mutableData as Data
    }

    private static func chartColor(chartIndex: Int) -> (CGFloat, CGFloat, CGFloat) {
        let hue = fmod(Double(max(0, chartIndex)) * 0.6180339887498949, 1.0)
        let sat = 0.62
        let val = 0.82
        let h6 = hue * 6.0
        let sector = Int(floor(h6)) % 6
        let f = h6 - floor(h6)
        let p = val * (1.0 - sat)
        let q = val * (1.0 - f * sat)
        let t = val * (1.0 - (1.0 - f) * sat)
        switch sector {
        case 0: return (CGFloat(val), CGFloat(t), CGFloat(p))
        case 1: return (CGFloat(q), CGFloat(val), CGFloat(p))
        case 2: return (CGFloat(p), CGFloat(val), CGFloat(t))
        case 3: return (CGFloat(p), CGFloat(q), CGFloat(val))
        case 4: return (CGFloat(t), CGFloat(p), CGFloat(val))
        default: return (CGFloat(val), CGFloat(p), CGFloat(q))
        }
    }
}
