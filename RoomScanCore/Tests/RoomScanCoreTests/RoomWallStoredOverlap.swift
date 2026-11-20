import Foundation
import XCTest
@testable import RoomScanCore

/// The plan overlap of an opening's void with a neighbor wall, clipped from the stored Double frames in 38-digit decimal
/// arithmetic. Each stored Double converts to a decimal with relative error below 1e-37, and every sign decision is made on
/// those decimals. The clipping does not use the wall's Double outline, and it does not assume the ideal 60 degree formula.
/// Its accuracy is far below the shortfalls that the join tests use, so the area it returns is the stored-geometry area.
enum RoomWallStoredOverlap {
    typealias Probe = RoomWallVolumeProbes
    typealias Oracle = RoomWallVolumeOracle

    /// The clipped plan area in square meters, and a witness point at mid-height strictly inside the overlap.
    struct Result {
        let area: Decimal
        let point: SIMD3<Double>
    }

    /// A plan point in decimal (x, z).
    private struct Point {
        var x: Decimal
        var z: Decimal
    }

    /// A half-plane `normal . p >= offset` in plan coordinates.
    private struct Plane {
        let normal: Point
        let offset: Decimal
    }

    /// The overlap of the void of `openingName` with the outline of `neighbor`, both taken from `scene`.
    static func overlap(of openingName: String, inWall neighbor: String, in scene: RoomArchitecturalScene) throws -> Result {
        let opening = try XCTUnwrap(scene.wallOpenings.first { $0.id.rawValue == openingName })
        let host = try Oracle.frame(named: opening.hostWallID.rawValue, in: scene)
        let frame = try Oracle.frame(named: neighbor, in: scene)
        let declared = Oracle.declared(opening)

        // The void is the rectangle of the host's plan between its offset and its end, across the full thickness.
        let halfHost = decimal(host.thickness / 2)
        let start = decimal(declared.offset)
        let end = start + decimal(declared.width)
        let corners = [(start, -halfHost), (end, -halfHost), (end, halfHost), (start, halfHost)]
        let polygon = corners.map { neighborPoint(host: host, u: $0.0, v: $0.1, frame: frame) }
        let planes = frame.planes.map { plane in
            Plane(normal: Point(x: decimal(plane.normal.x), z: decimal(plane.normal.y)), offset: decimal(plane.offset))
        }
        let clipped = planes.reduce(polygon) { clip($0, by: $1) }
        let area = magnitude(signedArea(clipped))

        let count = Decimal(clipped.count)
        let centerU = clipped.reduce(Decimal(0)) { $0 + $1.x } / count
        let centerV = clipped.reduce(Decimal(0)) { $0 + $1.z } / count
        let low = max(declared.sill, 0)
        let high = min(declared.head, frame.height)
        return Result(area: area, point: frame.point(u: double(centerU), v: double(centerV), h: (low + high) / 2))
    }

    /// The plan point of a host-frame coordinate, expressed in the neighbor's frame, all in decimal.
    private static func neighborPoint(host: Probe.Frame, u: Decimal, v: Decimal, frame: Probe.Frame) -> Point {
        let worldX = decimal(host.origin.x) + decimal(host.along.x) * u + decimal(host.left.x) * v
        let worldZ = decimal(host.origin.z) + decimal(host.along.z) * u + decimal(host.left.z) * v
        let dx = worldX - decimal(frame.origin.x)
        let dz = worldZ - decimal(frame.origin.z)
        return Point(
            x: dx * decimal(frame.along.x) + dz * decimal(frame.along.z),
            z: dx * decimal(frame.left.x) + dz * decimal(frame.left.z)
        )
    }

    /// Sutherland-Hodgman clip of a convex polygon by one half-plane.
    private static func clip(_ polygon: [Point], by plane: Plane) -> [Point] {
        var output: [Point] = []
        for index in polygon.indices {
            let a = polygon[index]
            let b = polygon[(index + 1) % polygon.count]
            let gapA = gap(a, plane)
            let gapB = gap(b, plane)
            if gapA >= 0 {
                output.append(a)
            }
            if (gapA > 0 && gapB < 0) || (gapA < 0 && gapB > 0) {
                let t = gapA / (gapA - gapB)
                output.append(Point(x: a.x + (b.x - a.x) * t, z: a.z + (b.z - a.z) * t))
            }
        }
        return output
    }

    private static func gap(_ point: Point, _ plane: Plane) -> Decimal {
        plane.normal.x * point.x + plane.normal.z * point.z - plane.offset
    }

    private static func signedArea(_ polygon: [Point]) -> Decimal {
        var twice: Decimal = 0
        for index in polygon.indices {
            let a = polygon[index]
            let b = polygon[(index + 1) % polygon.count]
            twice += a.x * b.z - b.x * a.z
        }
        return twice / 2
    }

    /// The exact binary value of a normal double, as a decimal with about 38 significant digits.
    static func decimal(_ value: Double) -> Decimal {
        guard value != 0 else { return 0 }
        precondition(value.isNormal, "stored geometry is normal")
        let bits = (UInt64(1) << 52) | value.magnitude.significandBitPattern
        let result = (Decimal(string: String(bits)) ?? 0) * power2(Int(value.magnitude.exponent) - 52)
        return value < 0 ? -result : result
    }

    /// The nearest double to a decimal, for reporting and for points.
    static func double(_ value: Decimal) -> Double {
        NSDecimalNumber(decimal: value).doubleValue
    }

    private static func power2(_ exponent: Int) -> Decimal {
        var result: Decimal = 1
        if exponent >= 0 {
            for _ in 0..<exponent {
                result *= 2
            }
        } else {
            for _ in 0..<(-exponent) {
                result /= 2
            }
        }
        return result
    }

    /// The overlap of the void of `openingName` with the outline of `neighbor` as exact homogeneous corners. The void and the
    /// outline planes are taken from the stored Double frame and opening, and each clip is done in expansion arithmetic, so
    /// no crossing is rounded. The crossing of a segment with a plane is the projective point `gb * a - ga * b`, which lies on
    /// both lines without a division.
    static func exactOverlapCorners(
        of openingName: String,
        inWall neighbor: String,
        in scene: RoomArchitecturalScene
    ) throws -> [RoomWallExactPoint] {
        typealias Exact = RoomClearanceExactArithmetic
        func e(_ value: Double) -> Exact.Expansion {
            Exact.expansion(value)
        }
        let opening = try XCTUnwrap(scene.wallOpenings.first { $0.id.rawValue == openingName })
        let host = try Oracle.frame(named: opening.hostWallID.rawValue, in: scene)
        let frame = try Oracle.frame(named: neighbor, in: scene)
        let declared = Oracle.declared(opening)

        let u0 = e(declared.offset)
        let u1 = Exact.sum(e(declared.offset), e(declared.width))
        let v0 = e(-host.thickness / 2)
        let v1 = e(host.thickness / 2)
        var polygon: [RoomWallExactPoint] = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)].map { u, v in
            let worldX = Exact.sum(Exact.sum(e(host.origin.x), Exact.product(e(host.along.x), u)), Exact.product(e(host.left.x), v))
            let worldZ = Exact.sum(Exact.sum(e(host.origin.z), Exact.product(e(host.along.z), u)), Exact.product(e(host.left.z), v))
            let dx = Exact.difference(worldX, e(frame.origin.x))
            let dz = Exact.difference(worldZ, e(frame.origin.z))
            return RoomWallExactPoint(
                x: Exact.sum(Exact.product(dx, e(frame.along.x)), Exact.product(dz, e(frame.along.z))),
                z: Exact.sum(Exact.product(dx, e(frame.left.x)), Exact.product(dz, e(frame.left.z)))
            )
        }
        for plane in frame.planes {
            polygon = clipExact(polygon, normalX: e(plane.normal.x), normalZ: e(plane.normal.y), offset: e(plane.offset))
        }
        return polygon
    }

    /// Sutherland-Hodgman clip of a homogeneous polygon by `nx * x + nz * z >= c`, decided exactly.
    private static func clipExact(
        _ polygon: [RoomWallExactPoint],
        normalX: RoomClearanceExactArithmetic.Expansion,
        normalZ: RoomClearanceExactArithmetic.Expansion,
        offset: RoomClearanceExactArithmetic.Expansion
    ) -> [RoomWallExactPoint] {
        typealias Exact = RoomClearanceExactArithmetic
        // The plane function is linear in homogeneous coordinates, and its real sign is its sign times the sign of w.
        func g(_ p: RoomWallExactPoint) -> Exact.Expansion {
            Exact.difference(Exact.sum(Exact.product(normalX, p.x), Exact.product(normalZ, p.z)), Exact.product(offset, p.w))
        }
        var output: [RoomWallExactPoint] = []
        for index in polygon.indices {
            let a = polygon[index]
            let b = polygon[(index + 1) % polygon.count]
            let ga = g(a)
            let gb = g(b)
            let sideA = Exact.sign(ga) * Exact.sign(a.w)
            let sideB = Exact.sign(gb) * Exact.sign(b.w)
            if sideA >= 0 {
                output.append(a)
            }
            if sideA * sideB < 0 {
                output.append(RoomWallExactPoint(
                    x: Exact.difference(Exact.product(gb, a.x), Exact.product(ga, b.x)),
                    z: Exact.difference(Exact.product(gb, a.z), Exact.product(ga, b.z)),
                    w: Exact.difference(Exact.product(gb, a.w), Exact.product(ga, b.w))
                ))
            }
        }
        return output.indices.compactMap { index -> RoomWallExactPoint? in
            let next = output[(index + 1) % output.count]
            return RoomWallExactSign.coincides(output[index], next) && output.count > 1 ? nil : output[index]
        }
    }

    /// True when a triangle with exact homogeneous corners has area exactly `shortfall^2 / 2`. Twice the signed area is
    /// `S / W`, where `W` is the product of the three w and `S` is the sum of each cross product times the opposite w.
    /// Then `S - d^2 W = 0` (or `S + d^2 W = 0` for the opposite orientation) is the exact equality, with no rounding.
    static func exactlyHalfSquare(_ corners: [RoomWallExactPoint], shortfall d: Double) -> Bool {
        guard corners.count == 3 else { return false }
        typealias Exact = RoomClearanceExactArithmetic
        let a = corners[0]
        let b = corners[1]
        let c = corners[2]
        func cross(_ p: RoomWallExactPoint, _ q: RoomWallExactPoint) -> Exact.Expansion {
            Exact.difference(Exact.product(p.x, q.z), Exact.product(q.x, p.z))
        }
        let numerator = Exact.sum(
            Exact.sum(Exact.product(cross(a, b), c.w), Exact.product(cross(b, c), a.w)),
            Exact.product(cross(c, a), b.w)
        )
        let denominator = Exact.product(Exact.product(a.w, b.w), c.w)
        guard Exact.sign(denominator) != 0 else { return false }
        let square = Exact.product(Exact.expansion(d * d), denominator)
        return Exact.sign(Exact.difference(numerator, square)) == 0 || Exact.sign(Exact.sum(numerator, square)) == 0
    }

    private static func magnitude(_ value: Decimal) -> Decimal {
        value < 0 ? -value : value
    }
}
