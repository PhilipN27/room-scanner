import Foundation

/// A closed box in one wall's frame. `u` runs along the centerline from the start node, `v` runs across
/// the wall toward the left face, and `h` rises above the base elevation.
struct RoomOpeningBox: Equatable {
    let u0: Double
    let u1: Double
    let v0: Double
    let v1: Double
    let h0: Double
    let h1: Double

    init(u0: Double, u1: Double, v0: Double, v1: Double, h0: Double, h1: Double) {
        self.u0 = u0
        self.u1 = u1
        self.v0 = v0
        self.v1 = v1
        self.h0 = h0
        self.h1 = h1
    }

    /// A box centered across the wall, `depth` thick.
    init(u0: Double, u1: Double, h0: Double, h1: Double, depth: Double) {
        self.init(u0: u0, u1: u1, v0: -depth / 2, v1: depth / 2, h0: h0, h1: h1)
    }

    /// True when every extent is longer than the length tolerance.
    var hasPositiveSize: Bool {
        let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance
        return u1 - u0 > tolerance && v1 - v0 > tolerance && h1 - h0 > tolerance
    }
}

/// One component to build: its kind, material slot, and closed box.
struct RoomOpeningMember: Equatable {
    let name: String
    let kind: RoomOpeningComponentKind
    let slot: RoomOpeningMaterialSlot
    let box: RoomOpeningBox
}

/// The family metadata and members of one opening, before any mesh is built.
struct RoomOpeningDraft: Equatable {
    let family: RoomOpeningAssemblyFamily
    let swing: RoomDoorSwing?
    let frame: RoomOpeningFrame?
    let glazing: RoomOpeningGlazing?
    let passThroughRole: RoomRxPassThroughRole?
    let members: [RoomOpeningMember]
}

/// Frame, leaf, glazing, and trim sizes in meters. Each value drives generated geometry, so a frame or
/// glazing edit changes the measured members. Inch equivalents are noted for review.
enum RoomOpeningProfile {
    /// Storefront jamb, mullion, and transom face width, and the height of a sill and header. 2 in.
    static let storefrontMemberMeters = 0.0508
    /// Storefront and window members are at most 4-1/2 in deep, and never deeper than the wall.
    static let storefrontDepthMeters = 0.1143
    /// Gap between a closed leaf and its frame. 1/8 in.
    static let leafClearanceMeters = 0.003175
    /// Gap between a closed leaf and the floor. 1/2 in.
    static let leafUndercutMeters = 0.0127
    /// Trim projection beyond each wall face. 3/4 in.
    static let casingProjectionMeters = 0.01905
    /// Counter ledge thickness. 1-1/2 in.
    static let ledgeThicknessMeters = 0.0381
    /// Most storefront bays one opening may have. A finer grid fails with `limitExceeded`.
    static let maximumBaysPerOpening = 256

    /// Jamb face width and leaf thickness of a door frame. Nil for a frame a door cannot have.
    static func doorProfile(_ frame: RoomOpeningFrame) -> (jambWidth: Double, leafThickness: Double)? {
        switch frame {
        case .hollowMetal: return (jambWidth: 0.0508, leafThickness: 0.04445)
        case .wood: return (jambWidth: 0.0635, leafThickness: 0.04445)
        case .glass: return (jambWidth: 0.0254, leafThickness: 0.0127)
        case .aluminumStorefront: return nil
        }
    }

    /// Glass thickness: clear 1/4 in, frosted 3/8 in, security laminate 1/2 in.
    static func glassThicknessMeters(_ glazing: RoomOpeningGlazing) -> Double {
        switch glazing {
        case .clear: return 0.00635
        case .frosted: return 0.009525
        case .security: return 0.0127
        }
    }
}

/// An opening measured in its host wall's frame, after its numeric parameters pass their checks.
private struct RoomOpeningExtent {
    let name: String
    let u0: Double
    let u1: Double
    /// The authored width. V1 validation compares a storefront pitch against it.
    let widthMeters: Double
    let sill: Double
    let head: Double
    let ledgeDepth: Double
    /// Full wall thickness.
    let thickness: Double
    let wallLength: Double
    let wallHeight: Double

    init(opening: RoomWallOpening, host: RoomWallPlacement) throws {
        let name = opening.id.rawValue
        let numbers: [(path: String, value: Double)] = [
            ("startOffsetMeters", opening.startOffsetMeters),
            ("widthMeters", opening.widthMeters),
            ("sillHeightMeters", opening.sillHeightMeters),
            ("headHeightMeters", opening.headHeightMeters),
            ("ledgeDepthMeters", opening.ledgeDepthMeters)
        ]
        if let bad = numbers.first(where: { !$0.value.isFinite }) {
            throw RoomOpeningAssemblyError.nonFiniteValue(opening: name, path: bad.path)
        }
        let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance
        guard opening.widthMeters > tolerance else {
            throw RoomOpeningAssemblyError.invalidParameter(opening: name, path: "widthMeters")
        }
        guard opening.sillHeightMeters >= 0 else {
            throw RoomOpeningAssemblyError.invalidParameter(opening: name, path: "sillHeightMeters")
        }
        guard opening.headHeightMeters - opening.sillHeightMeters > tolerance else {
            throw RoomOpeningAssemblyError.invalidParameter(opening: name, path: "headHeightMeters")
        }
        guard opening.ledgeDepthMeters >= 0 else {
            throw RoomOpeningAssemblyError.invalidParameter(opening: name, path: "ledgeDepthMeters")
        }
        let end = opening.startOffsetMeters + opening.widthMeters
        guard opening.startOffsetMeters >= -tolerance,
              end <= host.length + tolerance,
              opening.headHeightMeters <= host.height + tolerance
        else {
            throw RoomOpeningAssemblyError.memberDoesNotFit(opening: name, member: "opening")
        }
        self.name = name
        u0 = opening.startOffsetMeters
        u1 = end
        widthMeters = opening.widthMeters
        sill = opening.sillHeightMeters
        head = opening.headHeightMeters
        ledgeDepth = opening.ledgeDepthMeters
        thickness = host.halfThickness * 2
        wallLength = host.length
        wallHeight = host.height
    }

    /// The member with its size checked, so an empty or inverted box fails before any mesh exists.
    func member(
        _ label: String,
        _ kind: RoomOpeningComponentKind,
        _ slot: RoomOpeningMaterialSlot,
        _ box: RoomOpeningBox
    ) throws -> RoomOpeningMember {
        guard box.hasPositiveSize else {
            throw RoomOpeningAssemblyError.memberDoesNotFit(opening: name, member: label)
        }
        return RoomOpeningMember(name: label, kind: kind, slot: slot, box: box)
    }

    func invalid(_ path: String) -> RoomOpeningAssemblyError {
        RoomOpeningAssemblyError.invalidParameter(opening: name, path: path)
    }

    func nonFinite(_ path: String) -> RoomOpeningAssemblyError {
        RoomOpeningAssemblyError.nonFiniteValue(opening: name, path: path)
    }

    func doesNotFit(_ label: String) -> RoomOpeningAssemblyError {
        RoomOpeningAssemblyError.memberDoesNotFit(opening: name, member: label)
    }
}

/// Builds the members of each opening family from its own specification. A family reads only its own
/// parameters, so an edit moves or resizes only the members that parameter drives.
enum RoomOpeningFamilyBuilder {
    static func draft(for opening: RoomWallOpening, host: RoomWallPlacement) throws -> RoomOpeningDraft {
        let extent = try RoomOpeningExtent(opening: opening, host: host)
        switch opening.kind {
        case let .singleSwingDoor(spec):
            return try door(spec, leaves: 1, extent)
        case let .doubleSwingDoor(spec):
            return try door(spec, leaves: 2, extent)
        case let .storefront(spec):
            return try storefront(spec, extent)
        case let .rxPassThrough(spec):
            return try window(extent, family: .rxPassThrough, glazing: spec.glazing, role: spec.role)
        case let .driveThruWindow(spec):
            return try window(extent, family: .driveThruWindow, glazing: spec.glazing, role: nil)
        case let .casedPortal(spec):
            return try casedPortal(spec, extent)
        }
    }

    /// The slot of a door's jambs and header. Hollow metal takes the metal frame, wood takes the wood frame, and a glass
    /// frame takes clear glass. A storefront never has a door profile, so it never reaches this helper.
    private static func doorFrameSlot(_ frame: RoomOpeningFrame) -> RoomOpeningMaterialSlot {
        switch frame {
        case .hollowMetal: return .frame
        case .aluminumStorefront: return .storefrontFrame
        case .wood: return .woodFrame
        case .glass: return .glazing
        }
    }

    /// The slot of a door leaf. Hollow metal takes the metal leaf, wood takes the wood leaf, and a glass-frame leaf
    /// takes clear glass.
    private static func doorLeafSlot(_ frame: RoomOpeningFrame) -> RoomOpeningMaterialSlot {
        switch frame {
        case .hollowMetal: return .metalLeaf
        case .wood, .aluminumStorefront: return .leaf
        case .glass: return .glazing
        }
    }

    /// The slot of a pane. Each glazing finish keeps its own record, so clear, frosted, and security glass never share one.
    private static func paneSlot(_ glazing: RoomOpeningGlazing) -> RoomOpeningMaterialSlot {
        switch glazing {
        case .clear: return .glazing
        case .frosted: return .frostedGlazing
        case .security: return .securityGlazing
        }
    }

    /// A jamb pair, a head, and one or two closed leaves. A glass-frame leaf draws the glazing slot.
    private static func door(
        _ spec: RoomDoorSpecification,
        leaves: Int,
        _ x: RoomOpeningExtent
    ) throws -> RoomOpeningDraft {
        // V1 family rule: a door stands on the finished floor, so its sill is exactly zero.
        guard x.sill == 0 else {
            throw x.invalid("sillHeightMeters")
        }
        let isDouble = leaves == 2
        guard (spec.swing.side == .doubleLeaf) == isDouble else {
            throw x.invalid("swing.side")
        }
        // Finite is checked first, then the exact v1 arc, matching scene validation.
        guard spec.swing.arcDegrees.isFinite else {
            throw x.nonFinite("swing.arcDegrees")
        }
        guard spec.swing.arcDegrees == RoomDoorSwing.supportedArcDegrees else {
            throw x.invalid("swing.arcDegrees")
        }
        guard let profile = RoomOpeningProfile.doorProfile(spec.frame) else {
            throw x.invalid("frame")
        }
        let jamb = profile.jambWidth
        let clearLow = x.u0 + jamb
        let clearHigh = x.u1 - jamb
        let middle = (clearLow + clearHigh) / 2
        let gap = RoomOpeningProfile.leafClearanceMeters
        let leafBottom = x.sill + RoomOpeningProfile.leafUndercutMeters
        let leafTop = x.head - jamb - gap
        let frameSlot = doorFrameSlot(spec.frame)
        let leafSlot = doorLeafSlot(spec.frame)
        let spans: [(Double, Double)] = isDouble
            ? [(clearLow + gap, middle - gap), (middle + gap, clearHigh - gap)]
            : [(clearLow + gap, clearHigh - gap)]

        var members = [
            try x.member(
                "jamb-left", .jamb, frameSlot,
                RoomOpeningBox(u0: x.u0, u1: x.u0 + jamb, h0: x.sill, h1: x.head, depth: x.thickness)
            ),
            try x.member(
                "jamb-right", .jamb, frameSlot,
                RoomOpeningBox(u0: x.u1 - jamb, u1: x.u1, h0: x.sill, h1: x.head, depth: x.thickness)
            ),
            try x.member(
                "header", .header, frameSlot,
                RoomOpeningBox(u0: clearLow, u1: clearHigh, h0: x.head - jamb, h1: x.head, depth: x.thickness)
            )
        ]
        for (index, span) in spans.enumerated() {
            let box = RoomOpeningBox(
                u0: span.0,
                u1: span.1,
                h0: leafBottom,
                h1: leafTop,
                depth: profile.leafThickness
            )
            members.append(try x.member("leaf-\(index + 1)", .leaf, leafSlot, box))
        }
        return RoomOpeningDraft(
            family: isDouble ? .doubleSwingDoor : .singleSwingDoor,
            swing: spec.swing,
            frame: spec.frame,
            glazing: nil,
            passThroughRole: nil,
            members: members
        )
    }

    /// Jambs, a sill, and a header frame the glazing. Mullions stand on stations one configured pitch apart
    /// from the start jamb, so every bay but the last is exactly one pitch wide and the last is the remainder.
    /// A transom divides into one segment per bay, each ending at the mullion faces beside it. Every pane sits
    /// between mullion faces and transom faces, so no two members share volume.
    private static func storefront(_ spec: RoomStorefrontSpecification, _ x: RoomOpeningExtent) throws -> RoomOpeningDraft {
        // V1 family rule: a storefront stands on the finished floor, so its sill is exactly zero.
        guard x.sill == 0 else {
            throw x.invalid("sillHeightMeters")
        }
        guard spec.frame == .aluminumStorefront else {
            throw x.invalid("frame")
        }
        guard spec.mullionSpacingMeters.isFinite else {
            throw x.nonFinite("mullionSpacingMeters")
        }
        guard spec.mullionSpacingMeters > 0 else {
            throw x.invalid("mullionSpacingMeters")
        }
        // V1 family rule: the pitch lies in (0, width + tolerance], the interval scene validation enforces.
        guard spec.mullionSpacingMeters <= x.widthMeters + RoomArchitecturalPlanGeometry.lengthTolerance else {
            throw x.invalid("mullionSpacingMeters")
        }
        let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance
        let member = RoomOpeningProfile.storefrontMemberMeters
        let depth = min(x.thickness, RoomOpeningProfile.storefrontDepthMeters)
        let pitch = spec.mullionSpacingMeters
        let width = x.u1 - x.u0
        // The bay count is the ceiling of width over pitch, so a remainder of up to one pitch becomes the last bay.
        let bayCount = (width / pitch - tolerance).rounded(.up)
        guard bayCount <= Double(RoomOpeningProfile.maximumBaysPerOpening) else {
            throw RoomOpeningAssemblyError.limitExceeded(opening: x.name, member: "mullion")
        }
        let bays = max(1, Int(bayCount))
        let low = x.u0 + member
        let high = x.u1 - member
        let sillTop = x.sill + member
        let headBottom = x.head - member
        // The glass edges of one bay, clipped to the jamb inner faces at the two ends of the opening.
        func bayLeft(_ index: Int) -> Double {
            index == 0 ? low : x.u0 + Double(index) * pitch + member / 2
        }
        func bayRight(_ index: Int) -> Double {
            index == bays - 1 ? high : x.u0 + Double(index + 1) * pitch - member / 2
        }

        var members = [
            try x.member(
                "jamb-left", .jamb, .storefrontFrame,
                RoomOpeningBox(u0: x.u0, u1: x.u0 + member, h0: x.sill, h1: x.head, depth: depth)
            ),
            try x.member(
                "jamb-right", .jamb, .storefrontFrame,
                RoomOpeningBox(u0: x.u1 - member, u1: x.u1, h0: x.sill, h1: x.head, depth: depth)
            ),
            try x.member(
                "sill", .sill, .storefrontFrame,
                RoomOpeningBox(u0: low, u1: high, h0: x.sill, h1: sillTop, depth: depth)
            ),
            try x.member(
                "header", .header, .storefrontFrame,
                RoomOpeningBox(u0: low, u1: high, h0: headBottom, h1: x.head, depth: depth)
            )
        ]

        var rows: [(label: String, bottom: Double, top: Double)] = [("", sillTop, headBottom)]
        if let transom = spec.transomHeightMeters {
            guard transom.isFinite else {
                throw x.nonFinite("transomHeightMeters")
            }
            guard transom > x.sill, transom < x.head else {
                throw x.invalid("transomHeightMeters")
            }
            let bottom = transom - member / 2
            let top = transom + member / 2
            guard bottom >= sillTop - tolerance, top <= headBottom + tolerance else {
                throw x.doesNotFit("transom")
            }
            for index in 0..<bays {
                let box = RoomOpeningBox(u0: bayLeft(index), u1: bayRight(index), h0: bottom, h1: top, depth: depth)
                members.append(try x.member("transom-\(index + 1)", .transom, .storefrontFrame, box))
            }
            rows = [("lower", sillTop, bottom), ("upper", top, headBottom)]
        }

        for index in 1..<bays {
            let center = x.u0 + Double(index) * pitch
            let box = RoomOpeningBox(
                u0: center - member / 2,
                u1: center + member / 2,
                h0: sillTop,
                h1: headBottom,
                depth: depth
            )
            // A mullion must stand inside the jamb inner faces, so a pitch finer than its own face fails here.
            guard box.u0 >= low - tolerance, box.u1 <= high + tolerance else {
                throw x.doesNotFit("mullion-\(index)")
            }
            members.append(try x.member("mullion-\(index)", .mullion, .storefrontFrame, box))
        }

        let thickness = RoomOpeningProfile.glassThicknessMeters(spec.glazing)
        for row in rows {
            let suffix = row.label.isEmpty ? "" : "-\(row.label)"
            for bay in 0..<bays {
                let box = RoomOpeningBox(u0: bayLeft(bay), u1: bayRight(bay), h0: row.bottom, h1: row.top, depth: thickness)
                members.append(try x.member("pane\(suffix)-\(bay + 1)", .glazing, paneSlot(spec.glazing), box))
            }
        }
        return RoomOpeningDraft(
            family: .storefront,
            swing: nil,
            frame: spec.frame,
            glazing: spec.glazing,
            passThroughRole: nil,
            members: members
        )
    }

    /// Jambs, a sill, and a header frame one glass pane, drawn in the storefront profile and frame slot. A declared
    /// ledge projects from both wall faces above the sill, ends at the jamb inner faces, and the pane sits on top of it.
    private static func window(
        _ x: RoomOpeningExtent,
        family: RoomOpeningAssemblyFamily,
        glazing: RoomOpeningGlazing,
        role: RoomRxPassThroughRole?
    ) throws -> RoomOpeningDraft {
        let member = RoomOpeningProfile.storefrontMemberMeters
        let depth = min(x.thickness, RoomOpeningProfile.storefrontDepthMeters)
        let low = x.u0 + member
        let high = x.u1 - member
        let sillTop = x.sill + member
        var members = [
            try x.member(
                "jamb-left", .jamb, .storefrontFrame,
                RoomOpeningBox(u0: x.u0, u1: x.u0 + member, h0: x.sill, h1: x.head, depth: depth)
            ),
            try x.member(
                "jamb-right", .jamb, .storefrontFrame,
                RoomOpeningBox(u0: x.u1 - member, u1: x.u1, h0: x.sill, h1: x.head, depth: depth)
            ),
            try x.member(
                "sill", .sill, .storefrontFrame,
                RoomOpeningBox(u0: low, u1: high, h0: x.sill, h1: sillTop, depth: depth)
            ),
            try x.member(
                "header", .header, .storefrontFrame,
                RoomOpeningBox(u0: low, u1: high, h0: x.head - member, h1: x.head, depth: depth)
            )
        ]
        var glassBottom = sillTop
        if x.ledgeDepth > 0 {
            let halfDepth = x.thickness / 2 + x.ledgeDepth
            let ledgeTop = sillTop + RoomOpeningProfile.ledgeThicknessMeters
            let box = RoomOpeningBox(
                u0: low,
                u1: high,
                v0: -halfDepth,
                v1: halfDepth,
                h0: sillTop,
                h1: ledgeTop
            )
            members.append(try x.member("ledge", .ledge, .ledge, box))
            glassBottom = ledgeTop
        }
        let pane = RoomOpeningBox(
            u0: low,
            u1: high,
            h0: glassBottom,
            h1: x.head - member,
            depth: RoomOpeningProfile.glassThicknessMeters(glazing)
        )
        members.append(try x.member("glazing", .glazing, paneSlot(glazing), pane))
        return RoomOpeningDraft(
            family: family,
            swing: nil,
            frame: nil,
            glazing: glazing,
            passThroughRole: role,
            members: members
        )
    }

    /// Casing trim around the opening, proud of both wall faces. A cased portal has no leaf and no glazing.
    /// A zero casing width emits no members.
    private static func casedPortal(_ spec: RoomCasedPortalSpecification, _ x: RoomOpeningExtent) throws -> RoomOpeningDraft {
        let width = spec.casingWidthMeters
        guard width.isFinite else {
            throw x.nonFinite("casingWidthMeters")
        }
        guard width >= 0 else {
            throw x.invalid("casingWidthMeters")
        }
        var members: [RoomOpeningMember] = []
        if width > 0 {
            let tolerance = RoomArchitecturalPlanGeometry.lengthTolerance
            guard x.u0 - width >= -tolerance,
                  x.u1 + width <= x.wallLength + tolerance,
                  x.head + width <= x.wallHeight + tolerance
            else {
                throw x.doesNotFit("casing")
            }
            let halfDepth = x.thickness / 2 + RoomOpeningProfile.casingProjectionMeters
            members = [
                try x.member(
                    "casing-left", .casing, .casing,
                    RoomOpeningBox(u0: x.u0 - width, u1: x.u0, v0: -halfDepth, v1: halfDepth, h0: x.sill, h1: x.head)
                ),
                try x.member(
                    "casing-right", .casing, .casing,
                    RoomOpeningBox(u0: x.u1, u1: x.u1 + width, v0: -halfDepth, v1: halfDepth, h0: x.sill, h1: x.head)
                ),
                try x.member(
                    "casing-head", .casing, .casing,
                    RoomOpeningBox(
                        u0: x.u0 - width,
                        u1: x.u1 + width,
                        v0: -halfDepth,
                        v1: halfDepth,
                        h0: x.head,
                        h1: x.head + width
                    )
                )
            ]
        }
        return RoomOpeningDraft(
            family: .casedPortal,
            swing: nil,
            frame: nil,
            glazing: nil,
            passThroughRole: nil,
            members: members
        )
    }
}
