import Foundation
import XCTest
@testable import RoomScanCore

/// Exact box, overlap, closed-solid, and knee-void oracles for the round-9 Rx counter tests (VAL-MESH-015, round-9 B11).
/// Every comparison is exact. A part that is not an axis-aligned box never passes a box comparison, so an approximate
/// match cannot hide a non-box.
enum RoomPharmacyRxCounterOracle {
    typealias Envelope = RoomPharmacyAssemblyTestSupport.Envelope
    typealias Vector = SIMD3<Double>

    /// The bounds of an axis-aligned box mesh. Nil for any other shape.
    static func box(of mesh: RoomNeutralMesh) -> Envelope? {
        guard Set(mesh.positions).count == 8 else { return nil }
        return RoomPharmacyAssemblyTestSupport.envelope([mesh])
    }

    /// The bounds of an axis-aligned box part. Nil for any other shape.
    static func box(_ part: RoomPharmacyAssemblyPart) -> Envelope? {
        box(of: part.mesh)
    }

    /// The exact box bounds of every part in one component and slot, in build order.
    static func boxes(
        _ parts: [RoomPharmacyAssemblyPart],
        _ component: RoomPharmacySignatureComponent,
        _ slot: RoomPharmacyMaterialSlot
    ) -> [Envelope] {
        RoomPharmacyAssemblyTestSupport.select(parts, component: component, slot: slot).compactMap { box($0) }
    }

    /// Same boxes in any order. Two boxes can share a low edge, so sorting on it is not a stable identity.
    static func assertSameBoxes(
        _ actual: [Envelope],
        _ expected: [Envelope],
        _ message: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(actual.count, expected.count, message, file: file, line: line)
        for expectedBox in expected {
            XCTAssertTrue(actual.contains(expectedBox), "\(message): missing \(expectedBox)", file: file, line: line)
        }
    }

    /// True when two boxes share positive volume. Strict comparisons: touching faces do not count, and nothing is rounded.
    static func exactlyOverlap(_ a: Envelope, _ b: Envelope) -> Bool {
        a.lo.x < b.hi.x && b.lo.x < a.hi.x
            && a.lo.y < b.hi.y && b.lo.y < a.hi.y
            && a.lo.z < b.hi.z && b.lo.z < a.hi.z
    }

    /// True when a storage box can be drawn straight back out through its full rear face. The channel runs from the rear face
    /// `reach` meters back. Every other part must be an exact box, and none may share positive volume with the channel.
    static func exactlyOpenChannel(
        _ storage: RoomPharmacyAssemblyPart,
        among parts: [RoomPharmacyAssemblyPart],
        reach: Double = 3
    ) -> Bool {
        guard let body = box(storage) else { return false }
        let channel = Envelope(
            lo: Vector(body.lo.x, body.lo.y, body.hi.z),
            hi: Vector(body.hi.x, body.hi.y, body.hi.z + reach)
        )
        return parts.filter { $0.mesh.name != storage.mesh.name }.allSatisfy { (other: RoomPharmacyAssemblyPart) in
            box(other).map { !exactlyOverlap($0, channel) } ?? false
        }
    }

    /// Meshes that are not closed, outward solids with positive signed volume and no degenerate triangle.
    static func closedOutwardFailures(_ meshes: [RoomNeutralMesh]) -> [String] {
        meshes.compactMap { (mesh: RoomNeutralMesh) -> String? in
            let report = RoomNeutralMeshValidator.closedSolidReport(mesh)
            let valid = report.isClosedManifold && report.degenerateTriangleCount == 0 && report.signedVolume > 0
            return valid ? nil : "\(mesh.name) is not a closed outward solid"
        }
    }

    /// A box moved by a placement offset with the same additions the placement performs. The elevation is zero, so y stays.
    static func placed(_ box: Envelope, x: Double, z: Double) -> Envelope {
        Envelope(
            lo: Vector(box.lo.x + x, box.lo.y, box.lo.z + z),
            hi: Vector(box.hi.x + x, box.hi.y, box.hi.z + z)
        )
    }

    /// Parts that share volume with the open knee void. The void is the section footprint from the front line to the knee's
    /// back face, from the floor to the knee height, moved by the placement offset.
    static func kneeVoidFailures(
        _ parts: [RoomPharmacyAssemblyPart],
        _ variant: RoomPharmacyRxCounterVariant,
        x: Double = 0,
        z: Double = 0
    ) -> [String] {
        let section = variant.accessibleSection
        let left = section.startMeters - variant.runLengthMeters / 2
        let right = left + section.widthMeters
        let front = -variant.depthMeters / 2
        let knee = Envelope(
            lo: Vector(left, 0, front),
            hi: Vector(right, section.kneeClearanceHeightMeters, front + section.kneeClearanceDepthMeters)
        )
        let voidVolume = placed(knee, x: x, z: z)
        return parts.compactMap { (part: RoomPharmacyAssemblyPart) -> String? in
            guard let body = box(part) else { return "\(part.mesh.name) is not a box" }
            return exactlyOverlap(body, voidVolume) ? "\(part.mesh.name) enters the knee void" : nil
        }
    }
}
