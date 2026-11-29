import Foundation

/// The accessible Rx counter family (VAL-MESH-010, VAL-MESH-015).
///
/// X runs along the main run, centered on the run. The customer side is at Z = -depth/2, the base sits
/// at Y = 0, and an L-shaped return leg runs from the back line toward +Z at the far end of the run. That
/// is the footprint the clearance body uses. The 42-inch transaction tops and the accessible section are
/// separate solids joined by a vertical step. The accessible top is one cap over the knee volume, up to 1.5 inches
/// thick and no thicker than the gap above the knee, or a top behind the knee volume when no gap remains above it. The knee
/// and approach volumes hold no part of the counter. No two panels share volume, and the under-counter
/// storage opens to the pharmacy side at the back of its run: the return leg for an L, otherwise the first run.
///
/// Each step follows its authored operands. A section start above zero emits a left run, a knee height below the section
/// height leaves a cap, and a knee depth shallower than the counter leaves a body behind the knee. A positive storage depth
/// emits its bin at its authored coordinates. Only the calculated right remainder takes the residue bound. A box whose
/// coordinates round to no extent emits nothing here, and the fixture placement drops a part whose solid collapses at
/// its placement center.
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
        // The same tests validation applies, so each run emitted here is one that validation accepted.
        let rightRemainder = RoomPharmacyRxResidue.rightRemainder(
            runLengthMeters: counter.runLengthMeters,
            sectionStartMeters: section.startMeters,
            sectionWidthMeters: section.widthMeters
        )

        // Transaction runs on each side of the section, then the L return leg behind the far end of the run.
        var runs: [(x: (Double, Double), z: (Double, Double))] = []
        if RoomPharmacyRxResidue.isPositive(rightRemainder) {
            runs.append((x: (right, mainEnd), z: (front, back)))
        }
        if RoomPharmacyRxResidue.leftRunIsEmitted(runLengthMeters: counter.runLengthMeters, sectionStartMeters: section.startMeters) {
            runs.append((x: (-half, left), z: (front, back)))
        }
        if let returnLength = counter.returnLengthMeters {
            runs.append((x: (half - depth, half), z: (back, back + returnLength)))
        }
        // The storage run carries the under-counter storage and the privacy divider. An L's first run can back onto the
        // return leg, which would enclose the bin, so the return leg carries the storage: its far end faces the pharmacy side.
        let storageRun = counter.returnLengthMeters == nil ? 0 : runs.count - 1
        for (index, run) in runs.enumerated() {
            try addTransactionRun(x: run.x, z: run.z, counter: counter, carriesStorage: index == storageRun, to: &builder)
        }
        try addAccessibleSection(section, depth: depth, x: (left, right), front: front, back: back, to: &builder)
    }

    /// A transaction run at the 42-inch level. The end panels take the full depth, and the front and rear panels fill
    /// only the interior between them, so no two panels overlap. The storage run carries the storage bin and its privacy
    /// divider. Its rear panel is a header only, so the bin's rear face is an open retrieval opening to the pharmacy side.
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
        // End panels take at most a quarter of the run, so a one-inch remainder keeps a clear interior for storage.
        let endPanel = min(panel, width / 4)
        let interior = (x.0 + endPanel, x.1 - endPanel)
        try addBox(&builder, .transactionTop, .counterTop, x: x, y: (bodyTop, level), z: z)
        try addBox(&builder, .transactionTop, .frame, x: (x.0, x.0 + endPanel), y: (0, bodyTop), z: z)
        try addBox(&builder, .transactionTop, .frame, x: (x.1 - endPanel, x.1), y: (0, bodyTop), z: z)
        try addBox(&builder, .transactionTop, .frame, x: interior, y: (0, bodyTop), z: (z.0, z.0 + panel))
        guard carriesStorage else {
            try addBox(&builder, .transactionTop, .frame, x: interior, y: (0, bodyTop), z: (z.1 - panel, z.1))
            return
        }
        // The header closes the top of the rear opening. The bin runs from its knee-side face back to the rear face,
        // so the rear face is the retrieval opening, and the bin stays above the open base.
        try addBox(&builder, .transactionTop, .frame, x: interior, y: (bodyTop - panel, bodyTop), z: (z.1 - panel, z.1))
        try addBox(
            &builder,
            .underCounterStorage,
            .interior,
            x: interior,
            y: (2 * panel, bodyTop - panel),
            z: (z.1 - counter.storageDepthMeters, z.1)
        )
        try addBox(
            &builder,
            .privacyDivider,
            .glass,
            x: x,
            y: (level, counter.privacyDividerHeightMeters),
            z: (z.1 - glassThickness, z.1)
        )
    }

    /// The accessible section: a body that stops behind the knee volume, under a top at the declared height. When any
    /// height lies above the knee, the cap spans the full section depth over the knee volume, up to the top thickness
    /// thick (one inch above a 34/33 knee). When the knee runs the full depth, no body fits behind it, so the cap has
    /// no body and joins the step by side contact with the adjacent transaction run. When no gap remains above the knee,
    /// no cap fits, so the top stands behind the knee volume and the knee void stays open to the top.
    private static func addAccessibleSection(
        _ section: RoomPharmacyAccessibleSection,
        depth: Double,
        x: (Double, Double),
        front: Double,
        back: Double,
        to builder: inout RoomPharmacyPartBuilder
    ) throws {
        let height = section.heightMeters
        let knee = section.kneeClearanceHeightMeters
        let kneeBack = front + section.kneeClearanceDepthMeters
        // Both comparisons read authored operands, so neither takes the residue bound.
        let hasBehindKnee = section.kneeClearanceDepthMeters < depth
        if height > knee {
            let capBottom = height - min(topThickness, height - knee)
            if hasBehindKnee {
                try addBox(&builder, .accessibleSection, .frame, x: x, y: (0, capBottom), z: (kneeBack, back))
            }
            try addBox(&builder, .accessibleSection, .accessibleTop, x: x, y: (capBottom, height), z: (front, back))
        } else if hasBehindKnee {
            let bodyTop = height - topThickness
            try addBox(&builder, .accessibleSection, .frame, x: x, y: (0, bodyTop), z: (kneeBack, back))
            try addBox(&builder, .accessibleSection, .accessibleTop, x: x, y: (bodyTop, height), z: (kneeBack, back))
        }
    }

    /// Adds one box at its authored coordinates. A box whose coordinates round to no extent emits nothing, because no
    /// solid of that size can exist at them.
    private static func addBox(
        _ builder: inout RoomPharmacyPartBuilder,
        _ component: RoomPharmacySignatureComponent,
        _ slot: RoomPharmacyMaterialSlot,
        x: (Double, Double),
        y: (Double, Double),
        z: (Double, Double)
    ) throws {
        guard x.1 > x.0, y.1 > y.0, z.1 > z.0 else { return }
        try builder.box(component, slot, x: x, y: y, z: z)
    }
}
