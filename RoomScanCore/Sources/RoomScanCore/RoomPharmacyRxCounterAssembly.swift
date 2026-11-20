import Foundation

/// The accessible Rx counter family (VAL-MESH-010, VAL-MESH-015).
///
/// X runs along the main run, centered on the run. The customer side is at Z = -depth/2, the base sits
/// at Y = 0, and an L-shaped return leg runs from the back line toward +Z at the far end of the run. That
/// is the footprint the clearance body uses. The 42-inch transaction tops and the accessible section are
/// separate solids joined by a vertical step. The accessible top is one cap over the knee volume, at least
/// one inch thick, or a top behind the knee volume when the knee height equals the section height. The knee
/// and approach volumes hold no part of the counter.
enum RoomPharmacyRxCounterAssembly {
    private static let topThickness = pharmacyInches(1.5)
    private static let panel = pharmacyInches(0.75)
    private static let glassThickness = pharmacyInches(0.25)

    static func add(_ counter: RoomPharmacyRxCounterVariant, to builder: inout RoomPharmacyPartBuilder) throws {
        let half = counter.runLengthMeters / 2
        let depth = counter.depthMeters
        let front = -depth / 2
        let back = depth / 2
        let section = counter.accessibleSection
        let left = section.startMeters - half
        let right = left + section.widthMeters
        // The main run reaches the far end in both shapes, so the corner square belongs to the run and the return
        // leg stands behind it, matching the clearance body.
        let mainEnd = half
        let tolerance = RoomPharmacyConstant.geometryToleranceMeters

        // Transaction runs on each side of the section, then the L return leg behind the far end of the run.
        var runs: [(x: (Double, Double), z: (Double, Double))] = []
        if right < mainEnd - tolerance {
            runs.append((x: (right, mainEnd), z: (front, back)))
        }
        if left > -half + tolerance {
            runs.append((x: (-half, left), z: (front, back)))
        }
        if let returnLength = counter.returnLengthMeters {
            runs.append((x: (half - depth, half), z: (back, back + returnLength)))
        }
        // The first run carries the under-counter storage and the privacy divider. Clamped insets keep a narrow run valid.
        for (index, run) in runs.enumerated() {
            try addTransactionRun(x: run.x, z: run.z, counter: counter, carriesStorage: index == 0, to: &builder)
        }
        try addAccessibleSection(section, x: (left, right), front: front, back: back, to: &builder)
    }

    /// A transaction run at the 42-inch level: a top on a carcass whose end panels stand to the step.
    private static func addTransactionRun(
        x: (Double, Double),
        z: (Double, Double),
        counter: RoomPharmacyRxCounterVariant,
        carriesStorage: Bool,
        to builder: inout RoomPharmacyPartBuilder
    ) throws {
        let level = counter.transactionLevelMeters
        let bodyTop = level - topThickness
        let width = x.1 - x.0
        // A run narrower than two end panels shares them, so no panel is wider than half the run.
        let endPanel = min(panel, width / 2)
        try builder.box(.transactionTop, .counterTop, x: x, y: (bodyTop, level), z: z)
        try builder.box(.transactionTop, .frame, x: (x.0, x.0 + endPanel), y: (0, bodyTop), z: z)
        try builder.box(.transactionTop, .frame, x: (x.1 - endPanel, x.1), y: (0, bodyTop), z: z)
        try builder.box(.transactionTop, .frame, x: x, y: (0, bodyTop), z: (z.0, z.0 + panel))
        try builder.box(.transactionTop, .frame, x: x, y: (0, bodyTop), z: (z.1 - panel, z.1))
        guard carriesStorage else { return }
        // Insets shrink for a narrow run and the back face shrinks for shallow storage, so no box inverts.
        let inset = min(panel, width / 4)
        let backFace = min(panel, counter.storageDepthMeters / 2)
        try builder.box(
            .underCounterStorage,
            .interior,
            x: (x.0 + inset, x.1 - inset),
            y: (2 * panel, bodyTop - panel),
            z: (z.1 - counter.storageDepthMeters, z.1 - backFace)
        )
        try builder.box(
            .privacyDivider,
            .glass,
            x: x,
            y: (level, counter.privacyDividerHeightMeters),
            z: (z.1 - glassThickness, z.1)
        )
    }

    /// The accessible section: a body that stops behind the knee volume, under a top at the declared height. When any
    /// height lies above the knee, the cap spans the full section depth over the knee volume, up to the top thickness
    /// thick (one inch above a 34/33 knee). When the knee height equals the section height, no cap fits, so the top
    /// stands behind the knee volume and the knee void stays open to the top.
    private static func addAccessibleSection(
        _ section: RoomPharmacyAccessibleSection,
        x: (Double, Double),
        front: Double,
        back: Double,
        to builder: inout RoomPharmacyPartBuilder
    ) throws {
        let height = section.heightMeters
        let knee = section.kneeClearanceHeightMeters
        let kneeBack = front + section.kneeClearanceDepthMeters
        let tolerance = RoomPharmacyConstant.geometryToleranceMeters
        let capThickness = min(topThickness, height - knee)
        if capThickness > tolerance {
            let capBottom = height - capThickness
            try builder.box(.accessibleSection, .frame, x: x, y: (0, capBottom), z: (kneeBack, back))
            try builder.box(.accessibleSection, .accessibleTop, x: x, y: (capBottom, height), z: (front, back))
        } else {
            let bodyTop = height - topThickness
            try builder.box(.accessibleSection, .frame, x: x, y: (0, bodyTop), z: (kneeBack, back))
            try builder.box(.accessibleSection, .accessibleTop, x: x, y: (bodyTop, height), z: (kneeBack, back))
        }
    }
}
