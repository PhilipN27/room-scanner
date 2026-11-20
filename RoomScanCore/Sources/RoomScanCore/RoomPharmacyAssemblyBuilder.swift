import Foundation

/// Converts inches to canonical meters through the exact architectural factor.
func pharmacyInches(_ value: Double) -> Double {
    RoomPharmacyConstant.meters(inches: value)
}

/// Evenly spaced levels from `low` to `high`. A single level sits halfway between them.
func pharmacyLevels(count: Int, from low: Double, to high: Double) -> [Double] {
    guard count > 0 else { return [] }
    guard count > 1 else { return [(low + high) / 2] }
    let step = (high - low) / Double(count - 1)
    return (0..<count).map { low + Double($0) * step }
}

/// The whole number of times `ratio` fits, rounded down. A ratio within 1e-9 of a whole number counts as
/// that whole number, so binary conversion error cannot drop a column at an exact multiple.
func pharmacyFloorCount(_ ratio: Double) -> Int {
    Int((ratio + 1e-9).rounded(.down))
}

/// The nearest whole count, with a halfway ratio rounded up. Halves get the same tolerance as
/// `pharmacyFloorCount`, so an exact 5.5 in inches stays 6 after conversion to meters.
func pharmacyNearestCount(_ ratio: Double) -> Int {
    Int((ratio + 0.5 + 1e-9).rounded(.down))
}

/// The resolved dimensions and options of a standard variant. Options that a hand-built variant omits
/// take the catalog default, so every family reads one complete set.
struct RoomPharmacyStandardInput {
    let fixtureID: RoomPharmacyFixtureID
    let width: Double
    let depth: Double
    let height: Double
    /// The side a door-bearing fixture declares for its swing, or nil when it declares none.
    let swingSide: RoomDoorSwingSide?
    private let options: [String: RoomPharmacyOptionValue]

    init(fixtureID: RoomPharmacyFixtureID, variant: RoomPharmacyStandardVariant, swing: RoomDoorSwing? = nil) {
        self.fixtureID = fixtureID
        width = variant.widthMeters
        depth = variant.depthMeters
        height = variant.heightMeters
        swingSide = swing?.side
        var merged: [String: RoomPharmacyOptionValue] = [:]
        if case let .standard(defaults) = RoomPharmacyFixtureCatalog.defaultVariant(for: fixtureID) {
            merged = defaults.options
        }
        merged.merge(variant.options) { _, supplied in supplied }
        options = merged
    }

    /// The door leaves of this fixture, derived from its width, door count, and declared handing.
    var doorLayout: RoomPharmacyDoorLayout {
        RoomPharmacyDoorLayout.make(fixtureID: fixtureID, width: width, doorCount: count("doorCount"), side: swingSide)
    }

    /// Catalog validation guarantees every key a family reads, so the fallbacks never apply.
    func count(_ key: String) -> Int {
        if case let .count(value)? = options[key] { return value }
        return 0
    }

    func choice(_ key: String) -> String {
        if case let .choice(value)? = options[key] { return value }
        return ""
    }

    func flag(_ key: String) -> Bool {
        if case let .flag(value)? = options[key] { return value }
        return false
    }
}

/// Accumulates one fixture's solids in fixture-local meters. Each part takes the next name for its
/// component and slot, so names stay unique and deterministic in build order.
struct RoomPharmacyPartBuilder {
    private(set) var parts: [RoomPharmacyAssemblyPart] = []
    private var counts: [String: Int] = [:]

    /// One axis-aligned closed box.
    mutating func box(
        _ component: RoomPharmacySignatureComponent,
        _ slot: RoomPharmacyMaterialSlot,
        x: (Double, Double),
        y: (Double, Double),
        z: (Double, Double)
    ) throws {
        let name = nextName(component, slot)
        let mesh = try RoomNeutralMeshBuilder.box(
            name: name,
            materialSlot: 0,
            min: SIMD3(x.0, y.0, z.0),
            max: SIMD3(x.1, y.1, z.1)
        )
        append(component, slot, mesh)
    }

    /// Several boxes merged into one mesh. The boxes must not touch, or the merged solid stops being closed.
    mutating func merged(
        _ component: RoomPharmacySignatureComponent,
        _ slot: RoomPharmacyMaterialSlot,
        boxes: [(lo: SIMD3<Double>, hi: SIMD3<Double>)]
    ) throws {
        guard !boxes.isEmpty else { return }
        let name = nextName(component, slot)
        var merger = RoomPharmacyMeshMerger()
        for box in boxes {
            merger.append(try RoomNeutralMeshBuilder.box(name: name, materialSlot: 0, min: box.lo, max: box.hi))
        }
        append(component, slot, try merger.mesh(name: name))
    }

    /// A closed prism swept from a planar profile. The profile must lie in a plane perpendicular to `sweep`.
    mutating func prism(
        _ component: RoomPharmacySignatureComponent,
        _ slot: RoomPharmacyMaterialSlot,
        profile: [SIMD3<Double>],
        sweep: SIMD3<Double>
    ) throws {
        let mesh = try RoomNeutralProfilePrism.make(
            name: nextName(component, slot),
            profile: profile,
            sweep: sweep,
            slots: RoomNeutralPolygonMaterialSlots()
        )
        append(component, slot, mesh)
    }

    /// A closed extrusion of a plan footprint, which may carry holes.
    mutating func extrusion(
        _ component: RoomPharmacySignatureComponent,
        _ slot: RoomPharmacyMaterialSlot,
        footprint: RoomArchitecturalFootprint,
        bottom: Double,
        height: Double
    ) throws {
        let mesh = try RoomNeutralPolygonExtrusion.extrude(
            name: nextName(component, slot),
            footprint: footprint,
            bottomElevationMeters: bottom,
            heightMeters: height,
            materialSlots: RoomNeutralPolygonMaterialSlots()
        )
        append(component, slot, mesh)
    }

    private mutating func nextName(_ component: RoomPharmacySignatureComponent, _ slot: RoomPharmacyMaterialSlot) -> String {
        let key = "\(component.rawValue).\(slot.rawValue)"
        let index = counts[key, default: 0]
        counts[key] = index + 1
        return "\(key).\(index)"
    }

    private mutating func append(
        _ component: RoomPharmacySignatureComponent,
        _ slot: RoomPharmacyMaterialSlot,
        _ mesh: RoomNeutralMesh
    ) {
        parts.append(RoomPharmacyAssemblyPart(component: component, materialSlot: slot, mesh: mesh))
    }
}

/// Joins closed solids into one mesh with a single submesh. Each solid keeps its own vertices, so
/// sharp edges keep their normals.
struct RoomPharmacyMeshMerger {
    private var positions: [SIMD3<Double>] = []
    private var normals: [SIMD3<Double>] = []
    private var tangents: [SIMD4<Double>] = []
    private var uv0: [SIMD2<Double>] = []
    private var indices: [UInt32] = []

    mutating func append(_ mesh: RoomNeutralMesh) {
        let base = UInt32(positions.count)
        positions += mesh.positions
        normals += mesh.normals
        tangents += mesh.tangents
        uv0 += mesh.uv0
        indices += mesh.indices.map { $0 + base }
    }

    func mesh(name: String) throws -> RoomNeutralMesh {
        try RoomNeutralMesh(
            name: name,
            positions: positions,
            normals: normals,
            tangents: tangents,
            uv0: uv0,
            indices: indices,
            submeshes: [RoomNeutralSubmesh(materialSlot: 0, indexStart: 0, indexCount: indices.count)]
        )
    }
}

/// The plane a profile lies in. `xy` sits at constant Z and sweeps along Z. `yz` sits at constant X and
/// sweeps along X. Profile points are (u, v): `xy` maps them to (x, y), and `yz` maps them to (z, y).
enum RoomPharmacyPlane {
    case xy(z: Double)
    case yz(x: Double)

    func point(_ uv: SIMD2<Double>) -> SIMD3<Double> {
        switch self {
        case let .xy(z): return SIMD3(uv.x, uv.y, z)
        case let .yz(x): return SIMD3(x, uv.y, uv.x)
        }
    }

    /// The sweep vector for a solid `depth` meters thick. It is perpendicular to the plane.
    func sweep(_ depth: Double) -> SIMD3<Double> {
        switch self {
        case .xy: return SIMD3(0, 0, depth)
        case .yz: return SIMD3(depth, 0, 0)
        }
    }
}

extension RoomPharmacyPartBuilder {
    /// A closed solid swept from a planar profile on `plane`.
    mutating func slab(
        _ component: RoomPharmacySignatureComponent,
        _ slot: RoomPharmacyMaterialSlot,
        plane: RoomPharmacyPlane,
        profile: [SIMD2<Double>],
        depth: Double
    ) throws {
        try prism(component, slot, profile: profile.map(plane.point), sweep: plane.sweep(depth))
    }

    /// A thick polyline on `plane`, built as one closed quad prism per segment. Neighboring segments meet
    /// at their ends, so each segment stays its own closed solid.
    mutating func tube(
        _ component: RoomPharmacySignatureComponent,
        _ slot: RoomPharmacyMaterialSlot,
        plane: RoomPharmacyPlane,
        centerline: [SIMD2<Double>],
        thickness: Double,
        depth: Double
    ) throws {
        let half = thickness / 2
        for index in 0..<(centerline.count - 1) {
            let start = centerline[index]
            let end = centerline[index + 1]
            let direction = end - start
            let length = (direction.x * direction.x + direction.y * direction.y).squareRoot()
            let normal = SIMD2(-direction.y, direction.x) * (half / length)
            try slab(
                component,
                slot,
                plane: plane,
                profile: [start + normal, end + normal, end - normal, start - normal],
                depth: depth
            )
        }
    }
}

/// A rectangular void in a plan footprint. The name orders holes inside the footprint.
func pharmacyVoid(_ name: String, x: (Double, Double), z: (Double, Double)) throws -> RoomArchitecturalFootprintHole {
    RoomArchitecturalFootprintHole(
        id: try RoomArchitecturalIdentifier(validating: name),
        kind: .void,
        polygonCorners: pharmacyRectangle(x: x, z: z)
    )
}

/// The corners of an axis-aligned plan rectangle in counterclockwise order.
func pharmacyRectangle(x: (Double, Double), z: (Double, Double)) -> [RoomArchitecturalPlanPoint] {
    [
        RoomArchitecturalPlanPoint(x: x.0, z: z.0),
        RoomArchitecturalPlanPoint(x: x.1, z: z.0),
        RoomArchitecturalPlanPoint(x: x.1, z: z.1),
        RoomArchitecturalPlanPoint(x: x.0, z: z.1),
    ]
}
