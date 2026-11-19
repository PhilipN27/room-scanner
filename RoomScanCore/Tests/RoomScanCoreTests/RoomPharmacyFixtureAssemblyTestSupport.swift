import Foundation
import XCTest
@testable import RoomScanCore

/// Measurements and inventory checks for generated pharmacy assemblies. Every measurement reads the
/// generated mesh positions, so a generator that only records its parameters cannot pass.
enum RoomPharmacyAssemblyTestSupport {
    typealias Part = RoomPharmacyAssemblyPart
    typealias Component = RoomPharmacySignatureComponent
    typealias Slot = RoomPharmacyMaterialSlot
    typealias Vector = SIMD3<Double>

    static let tolerance = 1e-9

    struct Envelope: Equatable {
        let lo: Vector
        let hi: Vector

        var size: Vector { hi - lo }
    }

    static func inch(_ value: Double) throws -> Double {
        try RoomArchitecturalUnits.meters(fromInches: value)
    }

    static func fixture(
        _ id: RoomPharmacyFixtureID,
        variant: RoomPharmacyFixtureVariant? = nil,
        name: String = "fixture.test",
        x: Double = 0,
        z: Double = 0,
        rotation: Double = 0,
        swing: RoomDoorSwing? = nil,
        material: String = RoomPharmacyFixtureTestSupport.finishMaterial,
        materials: [RoomPharmacyMaterialAssignment]? = nil
    ) throws -> RoomPlacedFixture {
        try RoomPlacedFixture(
            id: RoomPharmacyFixtureTestSupport.identifier(name),
            fixtureID: id,
            placement: RoomPlacedFixturePlacement(
                center: RoomArchitecturalPlanPoint(x: try inch(x), z: try inch(z)),
                elevationMeters: 0,
                rotationRadians: rotation
            ),
            variant: variant ?? RoomPharmacyFixtureCatalog.defaultVariant(for: id),
            materialAssignments: try materials ?? RoomPharmacyFixtureTestSupport.assignments(for: id, material: material),
            swing: swing
        )
    }

    static func standard(
        _ id: RoomPharmacyFixtureID,
        width: Double? = nil,
        depth: Double? = nil,
        height: Double? = nil,
        options: [String: RoomPharmacyOptionValue] = [:]
    ) throws -> RoomPharmacyFixtureVariant {
        try RoomPharmacyFixtureTestSupport.variant(
            id,
            widthInches: width,
            depthInches: depth,
            heightInches: height,
            options: options
        )
    }

    /// The depth of a standard variant in meters, or nil for a variant of another family.
    static func depth(of variant: RoomPharmacyFixtureVariant) -> Double? {
        guard case let .standard(standard) = variant else { return nil }
        return standard.depthMeters
    }

    static func parts(_ id: RoomPharmacyFixtureID, variant: RoomPharmacyFixtureVariant? = nil) throws -> [Part] {
        try RoomPharmacyFixtureAssembly.parts(for: fixture(id, variant: variant))
    }

    static func envelope(_ meshes: [RoomNeutralMesh]) -> Envelope? {
        var lo = Vector(repeating: .infinity)
        var hi = Vector(repeating: -.infinity)
        for mesh in meshes {
            for position in mesh.positions {
                lo = pointwiseMin(lo, position)
                hi = pointwiseMax(hi, position)
            }
        }
        return lo.x.isFinite ? Envelope(lo: lo, hi: hi) : nil
    }

    static func meshes(_ parts: [Part], _ component: Component) -> [RoomNeutralMesh] {
        parts.filter { $0.component == component }.map(\.mesh)
    }

    static func select(_ parts: [Part], component: Component, slot: Slot) -> [Part] {
        parts.filter { $0.component == component && $0.materialSlot == slot }
    }

    static func envelope(_ parts: [Part], _ component: Component) -> Envelope? {
        envelope(meshes(parts, component))
    }

    static func minY(_ mesh: RoomNeutralMesh) -> Double {
        mesh.positions.map(\.y).min() ?? 0
    }

    static func maxY(_ mesh: RoomNeutralMesh) -> Double {
        mesh.positions.map(\.y).max() ?? 0
    }

    static func maxZ(_ mesh: RoomNeutralMesh) -> Double {
        mesh.positions.map(\.z).max() ?? 0
    }

    /// Distinct vertex heights, which separate a flat box (two levels) from a sloped or stepped solid.
    static func levelCount(_ mesh: RoomNeutralMesh) -> Int {
        Set(mesh.positions.map { Int(($0.y * 1_000_000).rounded()) }).count
    }

    /// True when two envelopes share positive volume. Touching faces do not count.
    static func overlaps(_ a: Envelope, _ b: Envelope) -> Bool {
        let lo = pointwiseMax(a.lo, b.lo)
        let hi = pointwiseMin(a.hi, b.hi)
        return lo.x + tolerance < hi.x && lo.y + tolerance < hi.y && lo.z + tolerance < hi.z
    }

    /// True when a flat face at `height` covers the plan point (x, z).
    static func capCovers(_ meshes: [RoomNeutralMesh], x: Double, z: Double, height: Double) -> Bool {
        for mesh in meshes {
            for start in stride(from: 0, to: mesh.indices.count, by: 3) {
                let a = mesh.positions[Int(mesh.indices[start])]
                let b = mesh.positions[Int(mesh.indices[start + 1])]
                let c = mesh.positions[Int(mesh.indices[start + 2])]
                guard [a, b, c].allSatisfy({ abs($0.y - height) < tolerance }) else { continue }
                if pointInTriangle(x, z, a, b, c) {
                    return true
                }
            }
        }
        return false
    }

    private static func pointInTriangle(_ x: Double, _ z: Double, _ a: Vector, _ b: Vector, _ c: Vector) -> Bool {
        func side(_ p: Vector, _ q: Vector) -> Double {
            (q.x - p.x) * (z - p.z) - (q.z - p.z) * (x - p.x)
        }
        let s1 = side(a, b)
        let s2 = side(b, c)
        let s3 = side(c, a)
        let hasNegative = s1 < 0 || s2 < 0 || s3 < 0
        let hasPositive = s1 > 0 || s2 > 0 || s3 > 0
        return !(hasNegative && hasPositive)
    }

    /// Every catalog check a family must pass: its components and slots match the catalog exactly, and
    /// every mesh is a closed outward solid. A generic box cannot pass these checks.
    static func inventoryFailures(_ id: RoomPharmacyFixtureID, _ parts: [Part]) -> [String] {
        let entry = RoomPharmacyFixtureCatalog.entry(for: id)
        var failures: [String] = []
        let components = Set(parts.map(\.component))
        if components != Set(entry.signatureComponents) {
            failures.append("components \(components.map(\.rawValue).sorted()) do not match the catalog")
        }
        if Set(parts.map(\.materialSlot)) != Set(entry.materialSlots) {
            failures.append("material slots do not match the catalog")
        }
        for part in parts {
            let report = RoomNeutralMeshValidator.closedSolidReport(part.mesh)
            if !report.isClosedManifold || !(report.signedVolume > 0) {
                failures.append("\(part.mesh.name) is not a closed outward solid")
            }
        }
        return failures
    }

    static func genericBox(_ component: Component, _ slot: Slot) throws -> Part {
        Part(
            component: component,
            materialSlot: slot,
            mesh: try RoomNeutralMeshBuilder.box(
                name: "control.box",
                materialSlot: 0,
                min: Vector(-0.5, 0, -0.5),
                max: Vector(0.5, 1, 0.5)
            )
        )
    }

    static func digest(_ parts: [Part]) -> String {
        let lines = parts.map { "\($0.component.rawValue)|\($0.materialSlot.rawValue)|\($0.mesh.name)|\($0.mesh.digest)" }
        return RoomSHA256.hexDigest(of: Data(lines.joined(separator: "\n").utf8))
    }
}
