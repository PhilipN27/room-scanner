import Foundation

/// A point or direction in meters, as plain components.
typealias RoomPropertyVector = (x: Double, y: Double, z: Double)

/// Finite affine helpers for registered room transforms. Storage is column-major, so element
/// (row, column) lives at `column * 4 + row`. Every helper is pure and order-stable.
enum RoomPropertySpatialTransforms {
    static let identityValues: [Double] = [
        1, 0, 0, 0,
        0, 1, 0, 0,
        0, 0, 1, 0,
        0, 0, 0, 1,
    ]
    /// Matches the affine tolerance used by room quality validation.
    static let affineTolerance = 1e-9
    static let translationBound = 10_000.0
    static let determinantThreshold = 1e-9

    /// Rejects malformed, non-finite, non-affine, out-of-bounds, and singular transforms as distinct cases.
    static func requireUsable(_ transform: RoomTransform4x4, roomProjectID: String) throws {
        let m = transform.columnMajorValues
        guard m.count == 16 else {
            throw RoomPropertySpatialGraphError.invalidValue(
                path: "rooms.roomToProperty",
                reason: "Transforms must contain 16 column-major values."
            )
        }
        guard m.allSatisfy(\.isFinite) else {
            throw RoomPropertySpatialGraphError.nonFiniteTransform(roomProjectID: roomProjectID)
        }
        guard abs(m[3]) <= affineTolerance, abs(m[7]) <= affineTolerance, abs(m[11]) <= affineTolerance,
              abs(m[15] - 1) <= affineTolerance,
              abs(m[12]) <= translationBound, abs(m[13]) <= translationBound, abs(m[14]) <= translationBound
        else {
            throw RoomPropertySpatialGraphError.invalidValue(
                path: "rooms.roomToProperty",
                reason: "Transforms must be affine with bounded translation."
            )
        }
        guard abs(determinant(linear(m))) > determinantThreshold else {
            throw RoomPropertySpatialGraphError.singularTransform(roomProjectID: roomProjectID)
        }
    }

    static func isLowercaseSHA256(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    /// Column-major product `a * b`: `b` applies first, then `a`.
    static func multiply(_ a: [Double], _ b: [Double]) -> [Double] {
        var result = [Double](repeating: 0, count: 16)
        for column in 0..<4 {
            for row in 0..<4 {
                var sum = 0.0
                for k in 0..<4 {
                    sum += a[k * 4 + row] * b[column * 4 + k]
                }
                result[column * 4 + row] = sum
            }
        }
        return result
    }

    /// Inverse of an affine transform through the cofactor formula for its 3x3 part.
    static func inverse(_ transform: RoomTransform4x4) throws -> RoomTransform4x4 {
        let m = transform.columnMajorValues
        let a = linear(m)
        let det = determinant(a)
        guard det.isFinite, abs(det) > determinantThreshold else {
            throw RoomPropertySpatialGraphError.invalidValue(path: "rooms.roomToProperty", reason: "Singular transforms have no inverse.")
        }
        let (p, q, r) = (a[0][0], a[0][1], a[0][2])
        let (s, t, u) = (a[1][0], a[1][1], a[1][2])
        let (v, w, x) = (a[2][0], a[2][1], a[2][2])
        let adjugate = [
            [t * x - u * w, r * w - q * x, q * u - r * t],
            [u * v - s * x, p * x - r * v, r * s - p * u],
            [s * w - t * v, q * v - p * w, p * t - q * s],
        ]
        var values = [Double](repeating: 0, count: 16)
        for row in 0..<3 {
            for column in 0..<3 {
                values[column * 4 + row] = adjugate[row][column] / det
            }
        }
        let tx = m[12]
        let ty = m[13]
        let tz = m[14]
        for row in 0..<3 {
            let inverseRow = adjugate[row]
            values[12 + row] = -(inverseRow[0] * tx + inverseRow[1] * ty + inverseRow[2] * tz) / det
        }
        values[15] = 1
        return RoomTransform4x4(columnMajorValues: values)
    }

    static func linear(_ m: [Double]) -> [[Double]] {
        (0..<3).map { row in (0..<3).map { column in m[column * 4 + row] } }
    }

    static func determinant(_ a: [[Double]]) -> Double {
        a[0][0] * (a[1][1] * a[2][2] - a[1][2] * a[2][1])
            - a[0][1] * (a[1][0] * a[2][2] - a[1][2] * a[2][0])
            + a[0][2] * (a[1][0] * a[2][1] - a[1][1] * a[2][0])
    }

    static func applyPoint(_ m: [Double], _ p: RoomPropertyVector) -> RoomPropertyVector {
        (
            m[0] * p.x + m[4] * p.y + m[8] * p.z + m[12],
            m[1] * p.x + m[5] * p.y + m[9] * p.z + m[13],
            m[2] * p.x + m[6] * p.y + m[10] * p.z + m[14]
        )
    }

    static func applyLinear(_ m: [Double], _ v: RoomPropertyVector) -> RoomPropertyVector {
        (
            m[0] * v.x + m[4] * v.y + m[8] * v.z,
            m[1] * v.x + m[5] * v.y + m[9] * v.z,
            m[2] * v.x + m[6] * v.y + m[10] * v.z
        )
    }
}

// MARK: - Traversal

extension RoomPropertySpatialGraphV1 {
    /// The registered room-to-property transform, or `nil` when the room has no registration.
    public func registeredTransform(for roomProjectID: String) -> RoomTransform4x4? {
        rooms.first { $0.roomProjectID == roomProjectID }?.roomToProperty
    }

    /// The transform from `source` room coordinates into `target` room coordinates along registered portals.
    /// Returns `nil` when no registered portal path connects them. Throws when `source` is unregistered.
    public func traversalTransform(from source: String, to target: String) throws -> RoomTransform4x4? {
        try traversalTransforms(from: source)[target]
    }

    /// Every room reachable from `root` through registered portals, each mapped from root coordinates.
    ///
    /// A breadth-first search visits neighbors in sorted identifier order and composes each room once from
    /// its tree parent. A closing portal to an already-visited room is ignored, so a cycle is never applied
    /// twice. Results depend only on the registrations and portals, not on the order they were supplied in.
    public func traversalTransforms(from root: String) throws -> [String: RoomTransform4x4] {
        guard registeredTransform(for: root) != nil else {
            throw RoomPropertySpatialGraphError.unregisteredRoom(roomProjectID: root)
        }
        var forward: [String: [Double]] = [:]
        var inverse: [String: [Double]] = [:]
        for registration in rooms {
            let values = registration.roomToProperty.columnMajorValues
            forward[registration.roomProjectID] = values
            inverse[registration.roomProjectID] = try RoomPropertySpatialTransforms.inverse(registration.roomToProperty).columnMajorValues
        }

        var neighbors: [String: [String]] = [:]
        for portal in portals where forward[portal.firstRoomProjectID] != nil && forward[portal.secondRoomProjectID] != nil {
            neighbors[portal.firstRoomProjectID, default: []].append(portal.secondRoomProjectID)
            neighbors[portal.secondRoomProjectID, default: []].append(portal.firstRoomProjectID)
        }
        neighbors = neighbors.mapValues { $0.sorted() }

        var composed: [String: [Double]] = [root: RoomPropertySpatialTransforms.identityValues]
        var frontier = [root]
        var cursor = 0
        while cursor < frontier.count {
            let current = frontier[cursor]
            cursor += 1
            for next in neighbors[current] ?? [] where composed[next] == nil {
                // Neighbors are registered rooms, so both lookups succeed.
                guard let nextInverse = inverse[next],
                      let currentForward = forward[current],
                      let currentComposed = composed[current]
                else { continue }
                // One portal edge: current room coordinates -> property -> next room coordinates.
                let edge = RoomPropertySpatialTransforms.multiply(nextInverse, currentForward)
                composed[next] = RoomPropertySpatialTransforms.multiply(edge, currentComposed)
                frontier.append(next)
            }
        }
        return composed.mapValues { RoomTransform4x4(columnMajorValues: $0) }
    }
}
