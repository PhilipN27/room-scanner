import Foundation

/// A typed failure while generating a pharmacy fixture assembly. Each case names the rule that failed.
public enum RoomPharmacyAssemblyError: Error, Equatable, Sendable {
    /// A generated solid failed the neutral mesh rules.
    case mesh(RoomNeutralMeshError)
    /// A generated polygon or footprint failed the neutral polygon rules.
    case polygon(RoomNeutralPolygonError)
    /// The variant does not match the fixture identifier.
    case unsupportedVariant(RoomPharmacyFixtureID)
    /// A material slot the geometry paints has no assignment on the fixture.
    case unboundSlot(RoomPharmacyMaterialSlot)
}

/// One closed solid of a fixture assembly. It names the signature component it realizes and the
/// catalog material slot that paints it.
public struct RoomPharmacyAssemblyPart: Equatable, Sendable {
    public let component: RoomPharmacySignatureComponent
    public let materialSlot: RoomPharmacyMaterialSlot
    public let mesh: RoomNeutralMesh

    public init(component: RoomPharmacySignatureComponent, materialSlot: RoomPharmacyMaterialSlot, mesh: RoomNeutralMesh) {
        self.component = component
        self.materialSlot = materialSlot
        self.mesh = mesh
    }
}

/// Generates the signature multi-component geometry of a placed pharmacy fixture.
///
/// Parts are built in a fixture-local frame and then placed. Width runs along X, the customer side is
/// at -Z, the base sits at Y = 0, and the footprint is centered on the origin. Placement turns the
/// frame about Y by the placement rotation, then moves it to the plan center and elevation. This is the
/// convention the swing planner uses for each door's front face.
public enum RoomPharmacyFixtureAssembly {
    /// The placed parts of `fixture`, in deterministic build order. Mesh names start with the fixture
    /// identifier, so names stay unique across a scene.
    public static func parts(for fixture: RoomPlacedFixture) throws -> [RoomPharmacyAssemblyPart] {
        let local = try localParts(for: fixture)
        let prefix = fixture.id.rawValue
        do {
            let placed = try local.map { try place($0, prefix: prefix, fixture: fixture) }
            guard fixture.fixtureID == .rxCounter, case let .rxCounter(counter) = fixture.variant else { return placed }
            let realized = try RoomPharmacyRxRearRealization.realize(
                local: local,
                placed: placed,
                counter: counter,
                placement: fixture.placement
            )
            // Adding the placement center can round an authored extent of one ulp or less to zero. The body and top behind
            // the knee are realized above so they stay distinct. Any other counter part whose placed solid collapses has no
            // volume at this placement, so it is omitted here. Every other fixture keeps the generator's rule unchanged.
            return realized.filter { RoomNeutralMeshValidator.closedSolidReport($0.mesh).degenerateTriangleCount == 0 }
        } catch let error as RoomNeutralMeshError {
            throw RoomPharmacyAssemblyError.mesh(error)
        }
    }

    /// The scene material of each submesh of `part`: the fixture's assignment for the part's slot.
    static func submeshMaterialIDs(
        for part: RoomPharmacyAssemblyPart,
        fixture: RoomPlacedFixture
    ) throws -> [RoomArchitecturalIdentifier] {
        if let assignment = fixture.materialAssignments.first(where: { $0.slot == part.materialSlot }) {
            return Array(repeating: assignment.materialID, count: part.mesh.submeshes.count)
        }

        // Literal pre-slot scenes remain unchanged. Resolve their later surfaces from existing assignments only for
        // this generated output; never append compatibility assignments to the source fixture.
        let predecessor: RoomPharmacyMaterialSlot?
        switch (fixture.fixtureID, part.materialSlot) {
        case (.gondolaEndcap, .backer): predecessor = .frame
        case (.gondolaEndcap, .productProxy): predecessor = .shelf
        case (.rxRefrigerator, .ledGlow): predecessor = .interior
        case (.rxCompounding, .taskLight): predecessor = .hood
        default: predecessor = nil
        }
        guard let predecessor,
              let assignment = fixture.materialAssignments.first(where: { $0.slot == predecessor })
        else {
            throw RoomPharmacyAssemblyError.unboundSlot(part.materialSlot)
        }
        return Array(repeating: assignment.materialID, count: part.mesh.submeshes.count)
    }

    static func localParts(for fixture: RoomPlacedFixture) throws -> [RoomPharmacyAssemblyPart] {
        var builder = RoomPharmacyPartBuilder()
        do {
            switch (fixture.fixtureID, fixture.variant) {
            case let (.rxCounter, .rxCounter(counter)):
                try RoomPharmacyRxCounterAssembly.add(counter, to: &builder)
            case let (id, .standard(variant)) where id != .rxCounter:
                try addStandard(id, RoomPharmacyStandardInput(fixtureID: id, variant: variant, swing: fixture.swing), to: &builder)
            default:
                throw RoomPharmacyAssemblyError.unsupportedVariant(fixture.fixtureID)
            }
        } catch let error as RoomNeutralMeshError {
            throw RoomPharmacyAssemblyError.mesh(error)
        } catch let error as RoomNeutralPolygonError {
            throw RoomPharmacyAssemblyError.polygon(error)
        }
        return builder.parts
    }

    private static func addStandard(
        _ id: RoomPharmacyFixtureID,
        _ input: RoomPharmacyStandardInput,
        to builder: inout RoomPharmacyPartBuilder
    ) throws {
        switch id {
        case .gondolaDouble: try RoomPharmacyRetailAssemblies.addDoubleGondola(input, to: &builder)
        case .gondolaEndcap: try RoomPharmacyRetailAssemblies.addEndcap(input, to: &builder)
        case .shelvingWall: try RoomPharmacyRetailAssemblies.addShelvingWall(input, to: &builder)
        case .counterPOS: try RoomPharmacyRetailAssemblies.addPointOfSale(input, to: &builder)
        case .waitingSeating: try RoomPharmacyWaitingAssemblies.addSeating(input, to: &builder)
        case .kioskBP: try RoomPharmacyWaitingAssemblies.addKiosk(input, to: &builder)
        case .waitingCooler: try RoomPharmacyWaitingAssemblies.addCooler(input, to: &builder)
        case .rxConsultation: try RoomPharmacyWaitingAssemblies.addConsultation(input, to: &builder)
        case .rxWillCall: try RoomPharmacyWaitingAssemblies.addWillCall(input, to: &builder)
        case .rxWorkstation: try RoomPharmacyWorkspaceAssemblies.addWorkstation(input, to: &builder)
        case .rxDrugBay: try RoomPharmacyWorkspaceAssemblies.addDrugBay(input, to: &builder)
        case .rxCompounding: try RoomPharmacyWorkspaceAssemblies.addCompounding(input, to: &builder)
        case .rxSink: try RoomPharmacyWorkspaceAssemblies.addSink(input, to: &builder)
        case .rxRefrigerator: try RoomPharmacyColdStorageAssemblies.addRefrigerator(input, to: &builder)
        case .rxFreezer: try RoomPharmacyColdStorageAssemblies.addFreezer(input, to: &builder)
        case .rxSafe: try RoomPharmacyColdStorageAssemblies.addSafe(input, to: &builder)
        case .signageBulkhead: try RoomPharmacySignageAssembly.add(input, to: &builder)
        case .rxCounter: throw RoomPharmacyAssemblyError.unsupportedVariant(id)
        }
    }

    /// Turns a local part into the placed frame and names it with the fixture identifier.
    private static func place(
        _ part: RoomPharmacyAssemblyPart,
        prefix: String,
        fixture: RoomPlacedFixture
    ) throws -> RoomPharmacyAssemblyPart {
        let angle = fixture.placement.rotationRadians
        let cosine = cos(angle)
        let sine = sin(angle)
        func turn(_ value: SIMD3<Double>) -> SIMD3<Double> {
            SIMD3(value.x * cosine + value.z * sine, value.y, -value.x * sine + value.z * cosine)
        }
        let origin = SIMD3(fixture.placement.center.x, fixture.placement.elevationMeters, fixture.placement.center.z)
        let source = part.mesh
        let tangents: [SIMD4<Double>] = source.tangents.map { tangent in
            let turned = turn(SIMD3(tangent.x, tangent.y, tangent.z))
            return SIMD4(turned.x, turned.y, turned.z, tangent.w)
        }
        let mesh = try RoomNeutralMesh(
            name: "\(prefix).\(source.name)",
            positions: source.positions.map { turn($0) + origin },
            normals: source.normals.map(turn),
            tangents: tangents,
            uv0: source.uv0,
            indices: source.indices,
            submeshes: source.submeshes
        )
        return RoomPharmacyAssemblyPart(component: part.component, materialSlot: part.materialSlot, mesh: mesh)
    }
}
