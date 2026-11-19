import Foundation
import XCTest
@testable import RoomScanCore

/// Independent oracles for wall volumes and their joins. A miter comes from the faces of the two walls at
/// a node, never from the centerline bisector. Each face lies half a thickness to one side of its
/// centerline. The inner corner of a joint joins the two faces that face each other, and the outer corner
/// joins the two far faces. The miter plane passes through both corners. Equal thicknesses put both
/// corners on the angle bisector, but unequal thicknesses do not.
enum RoomWallVolumeOracle {
    typealias Probe = RoomWallVolumeProbes
    typealias End = (wall: RoomArchitecturalWall, isStart: Bool)

    /// Scene lookups that fail because the fixture is wrong, not because the generator is.
    enum Failure: Error {
        case missingNode(String)
        case missingWall(String)
    }

    /// One wall leaving a node. `direction` is the unit plan (x, z) direction from the node into the wall.
    struct Leg: Equatable {
        let direction: SIMD2<Double>
        let halfThickness: Double
    }

    /// The corners of a joint in plan (x, z), relative to its node.
    struct Corners: Equatable {
        let inner: SIMD2<Double>
        let outer: SIMD2<Double>
    }

    /// The corners of a miter between two legs. Nil when the legs run straight through or coincide.
    static func corners(_ a: Leg, _ b: Leg) -> Corners? {
        guard abs(cross(a.direction, b.direction)) > 1e-9 else { return nil }
        let normalA = leftNormal(a.direction)
        let normalB = leftNormal(b.direction)
        // The face of a leg that faces the other leg lies on the side the other leg points toward.
        let sideA: Double = dot(normalA, b.direction) > 0 ? 1 : -1
        let sideB: Double = dot(normalB, a.direction) > 0 ? 1 : -1
        let offsetA = sideA * a.halfThickness
        let offsetB = sideB * b.halfThickness
        return Corners(
            inner: solve(normalA, offsetA, normalB, offsetB),
            outer: solve(normalA, -offsetA, normalB, -offsetB)
        )
    }

    /// The world normal, in (x, 0, z), of the miter plane at one end of `wall`, pointing into the wall's
    /// own body. Nil for a square end: the node is not a two-wall miter.
    static func keep(of wall: RoomArchitecturalWall, atStart: Bool, in scene: RoomArchitecturalScene) throws -> SIMD3<Double>? {
        let node = atStart ? wall.startNodeID : wall.endNodeID
        let ends = incidentEnds(of: node, in: scene)
        let joins = ends.map { $0.isStart ? $0.wall.startJoin : $0.wall.endJoin }
        guard ends.count == 2, joins.allSatisfy({ $0 == .miter }) else { return nil }
        let origin = try position(node, in: scene)
        let legs = try ends.map { try leg(of: $0, at: origin, in: scene) }
        guard let joint = corners(legs[0], legs[1]),
              let index = ends.firstIndex(where: { $0.wall.id == wall.id && $0.isStart == atStart })
        else { return nil }
        let normal = SIMD2<Double>(-joint.inner.y, joint.inner.x)
        let sign: Double = dot(normal, legs[index].direction) > 0 ? 1 : -1
        return SIMD3<Double>(normal.x * sign, 0, normal.y * sign)
    }

    /// The probe frame of `wall`, with the miter plane at each of its nodes.
    static func frame(of wall: RoomArchitecturalWall, in scene: RoomArchitecturalScene) throws -> Probe.Frame {
        Probe.Frame(
            start: try position(wall.startNodeID, in: scene),
            end: try position(wall.endNodeID, in: scene),
            baseElevation: wall.baseElevationMeters,
            height: wall.heightMeters,
            thickness: wall.thicknessMeters,
            startKeep: try keep(of: wall, atStart: true, in: scene),
            endKeep: try keep(of: wall, atStart: false, in: scene)
        )
    }

    /// The probe frame of the wall named `name`.
    static func frame(named name: String, in scene: RoomArchitecturalScene) throws -> Probe.Frame {
        guard let wall = scene.walls.first(where: { $0.id.rawValue == name }) else {
            throw Failure.missingWall(name)
        }
        return try frame(of: wall, in: scene)
    }

    /// The boxes that bound `wall`'s solid, as declared: its own openings, and each neighbor's opening
    /// that reaches the wall, measured in the wall's frame.
    static func declaredBoxes(for wall: RoomArchitecturalWall, in scene: RoomArchitecturalScene) throws -> [Probe.Box] {
        let own = try frame(of: wall, in: scene)
        return try scene.wallOpenings.map { opening -> Probe.Box in
            if opening.hostWallID == wall.id {
                return Probe.Box.hosted(declared(opening), thickness: own.thickness)
            }
            let host = try frame(named: opening.hostWallID.rawValue, in: scene)
            return Probe.Box.projected(declared(opening), host: host, into: own)
        }
    }

    /// The declared opening in the probe's units.
    static func declared(_ opening: RoomWallOpening) -> Probe.Opening {
        Probe.Opening(
            offset: opening.startOffsetMeters,
            width: opening.widthMeters,
            sill: opening.sillHeightMeters,
            head: opening.headHeightMeters
        )
    }

    /// The plan position of a node.
    static func position(_ id: RoomArchitecturalIdentifier, in scene: RoomArchitecturalScene) throws -> RoomArchitecturalPlanPoint {
        guard let node = scene.floorNodes.first(where: { $0.id == id }) else {
            throw Failure.missingNode(id.rawValue)
        }
        return node.position
    }

    /// Every wall end at `node`, in scene order.
    static func incidentEnds(of node: RoomArchitecturalIdentifier, in scene: RoomArchitecturalScene) -> [End] {
        var ends: [End] = []
        for wall in scene.walls {
            if wall.startNodeID == node { ends.append((wall, true)) }
            if wall.endNodeID == node { ends.append((wall, false)) }
        }
        return ends
    }

    /// The leg of one wall end, measured from the node at `origin`.
    static func leg(of end: End, at origin: RoomArchitecturalPlanPoint, in scene: RoomArchitecturalScene) throws -> Leg {
        let far = try position(end.isStart ? end.wall.endNodeID : end.wall.startNodeID, in: scene)
        let dx = far.x - origin.x
        let dz = far.z - origin.z
        let length = (dx * dx + dz * dz).squareRoot()
        return Leg(direction: SIMD2<Double>(dx / length, dz / length), halfThickness: end.wall.thicknessMeters / 2)
    }

    /// Plan points, relative to `origin` (x, z), of the triangles whose faces point along `normal` (x, z)
    /// and whose plane passes through `origin`. A miter cap or a square end is one such plane.
    static func capPlanPoints(of mesh: RoomNeutralMesh, normal: SIMD2<Double>, origin: SIMD2<Double>) -> [SIMD2<Double>] {
        var points: [SIMD2<Double>] = []
        var first = 0
        while first + 2 < mesh.indices.count {
            let corners = (0..<3).map { Int(mesh.indices[first + $0]) }
            first += 3
            let onCap = corners.allSatisfy { index in
                let normalOfVertex = mesh.normals[index]
                return abs(normalOfVertex.y) < 1e-9
                    && abs(abs(dot(SIMD2<Double>(normalOfVertex.x, normalOfVertex.z), normal)) - 1) < 1e-9
            }
            guard onCap else { continue }
            for index in corners {
                let position = mesh.positions[index]
                let p = SIMD2<Double>(position.x - origin.x, position.z - origin.y)
                if abs(dot(p, normal)) <= 1e-9 {
                    points.append(p)
                }
            }
        }
        return points
    }

    static func leftNormal(_ direction: SIMD2<Double>) -> SIMD2<Double> {
        SIMD2<Double>(-direction.y, direction.x)
    }

    static func dot(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double {
        a.x * b.x + a.y * b.y
    }

    static func cross(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double {
        a.x * b.y - a.y * b.x
    }

    /// The plan point p with `normalA . p = offsetA` and `normalB . p = offsetB`, by Cramer's rule.
    static func solve(
        _ normalA: SIMD2<Double>,
        _ offsetA: Double,
        _ normalB: SIMD2<Double>,
        _ offsetB: Double
    ) -> SIMD2<Double> {
        let determinant = cross(normalA, normalB)
        return SIMD2<Double>(
            (offsetA * normalB.y - normalA.y * offsetB) / determinant,
            (normalA.x * offsetB - offsetA * normalB.x) / determinant
        )
    }
}

extension XCTestCase {
    /// Every wall's volume must match its declared box minus the declared cuts, with measured reveals.
    func assertWallsMatchDeclaredGeometry(
        _ scene: RoomArchitecturalScene,
        volumes: [RoomArchitecturalWallVolume],
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        XCTAssertEqual(volumes.map(\.wallID), scene.walls.map(\.id), file: file, line: line)
        for wall in scene.walls {
            let volume = try XCTUnwrap(volumes.first { $0.wallID == wall.id }, file: file, line: line)
            let frame = try RoomWallVolumeOracle.frame(of: wall, in: scene)
            let boxes = try RoomWallVolumeOracle.declaredBoxes(for: wall, in: scene)
            assertDeclaredWallVolume(volume, frame: frame, boxes: boxes, file: file, line: line)
            assertMeasuredOpenings(volume.mesh, frame: frame, boxes: boxes, file: file, line: line)
        }
    }

    /// Every declared opening must stay empty in the union of all wall volumes, not only in its host.
    /// Samples sit near both jambs as well as across the cut, because a neighbor's corner reaches the
    /// jamb first.
    func assertOpeningsStayEmpty(
        in scene: RoomArchitecturalScene,
        volumes: [RoomArchitecturalWallVolume],
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        var violations: [String] = []
        for opening in scene.wallOpenings {
            let host = try RoomWallVolumeOracle.frame(named: opening.hostWallID.rawValue, in: scene)
            let probe = RoomWallVolumeOracle.declared(opening)
            let half = host.thickness / 2
            var us = (0..<6).map { probe.offset + (Double($0) + 0.5137) / 6 * probe.width }
            us += [probe.offset + 1e-4, probe.offset + probe.width - 1e-4]
            for u in us {
                for j in 0..<6 {
                    let h = probe.sill + (Double(j) + 0.4127) / 6 * (probe.head - probe.sill)
                    for v in [-half + 0.0002, 0.0001234, half - 0.0002] {
                        let world = host.point(u: u, v: v, h: h)
                        for volume in volumes where RoomWallVolumeProbes.occupancy(world, in: volume.mesh) != false {
                            violations.append("\(opening.id.rawValue) at u \(u), h \(h): \(volume.wallID.rawValue)")
                        }
                    }
                }
            }
        }
        XCTAssertTrue(
            violations.isEmpty,
            "\(violations.count) probes inside openings are occupied, first: \(violations.prefix(5))",
            file: file,
            line: line
        )
    }

    /// The miter cap of each wall end at `node` lies on the plane through the node and both face
    /// corners, and spans exactly from the outer corner to the inner corner. The corners come from the
    /// matching-face oracle, so an end cut along the centerline bisector fails here.
    func assertMiterCapsMeetFaceCorners(
        _ scene: RoomArchitecturalScene,
        volumes: [RoomArchitecturalWallVolume],
        node: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let nodeID = try RoomArchitecturalSceneFixtures.identifier(node)
        let origin = try RoomWallVolumeOracle.position(nodeID, in: scene)
        let center = SIMD2<Double>(origin.x, origin.z)
        let ends = RoomWallVolumeOracle.incidentEnds(of: nodeID, in: scene)
        XCTAssertEqual(ends.count, 2, file: file, line: line)
        let legs = try ends.map { try RoomWallVolumeOracle.leg(of: $0, at: origin, in: scene) }
        let joint = try XCTUnwrap(RoomWallVolumeOracle.corners(legs[0], legs[1]), file: file, line: line)
        let length = (joint.inner.x * joint.inner.x + joint.inner.y * joint.inner.y).squareRoot()
        let normal = SIMD2<Double>(-joint.inner.y, joint.inner.x) / length
        for end in ends {
            let volume = try XCTUnwrap(volumes.first { $0.wallID == end.wall.id }, file: file, line: line)
            let cap = RoomWallVolumeOracle.capPlanPoints(of: volume.mesh, normal: normal, origin: center)
            XCTAssertGreaterThan(cap.count, 0, "no miter cap in \(end.wall.id.rawValue)", file: file, line: line)
            // Position along the miter line, measured from the node toward the inner corner.
            let spans = cap.map { RoomWallVolumeOracle.dot($0, joint.inner) / length }
            XCTAssertEqual(spans.min() ?? .nan, -length, accuracy: 1e-9, "outer end of \(end.wall.id.rawValue)", file: file, line: line)
            XCTAssertEqual(spans.max() ?? .nan, length, accuracy: 1e-9, "inner end of \(end.wall.id.rawValue)", file: file, line: line)
            for (label, corner) in [("inner", joint.inner), ("outer", joint.outer)] {
                let found = cap.contains { point in
                    let difference = point - corner
                    return (difference.x * difference.x + difference.y * difference.y).squareRoot() < 1e-9
                }
                XCTAssertTrue(found, "\(end.wall.id.rawValue) cap lacks the \(label) face corner", file: file, line: line)
            }
        }
    }

    /// The solid wherever a wall corner is occupied equals the union of the declared wall outlines, so
    /// no shoulder is exposed or filled. Samples sit in a square around the node at mid-height.
    func assertCornerUnionMatchesFaces(
        _ scene: RoomArchitecturalScene,
        volumes: [RoomArchitecturalWallVolume],
        node: String,
        window: Double = 0.3,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let origin = try RoomWallVolumeOracle.position(try RoomArchitecturalSceneFixtures.identifier(node), in: scene)
        let frames = try scene.walls.map { try RoomWallVolumeOracle.frame(of: $0, in: scene) }
        let steps = 48
        var disagreements: [String] = []
        for i in 0...steps {
            for j in 0...steps {
                // Offsets keep samples off the planes that outlines and caps share.
                let x = origin.x - window + (Double(i) + 0.3713) / Double(steps) * 2 * window
                let z = origin.z - window + (Double(j) + 0.6197) / Double(steps) * 2 * window
                let world = SIMD3<Double>(x, 1, z)
                let declared = frames.contains { frame in
                    let local = frame.local(world)
                    return local.z > 0 && local.z < frame.height && frame.containsPlan(u: local.x, v: local.y)
                }
                var observed = false
                var ambiguous = false
                for volume in volumes {
                    guard let answer = RoomWallVolumeProbes.occupancy(world, in: volume.mesh) else {
                        ambiguous = true
                        continue
                    }
                    observed = observed || answer
                }
                if ambiguous || observed != declared {
                    disagreements.append("(\(x), \(z)): declared \(declared), observed \(observed), ambiguous \(ambiguous)")
                }
            }
        }
        XCTAssertTrue(
            disagreements.isEmpty,
            "\(disagreements.count) corner probes disagree, first: \(disagreements.prefix(5))",
            file: file,
            line: line
        )
    }
}
