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
/// coordinates round to no extent emits nothing here. At placement, `RoomPharmacyRxRearRealization` keeps the body and
/// top behind the knee distinct, and the fixture placement drops any other part whose solid collapses at its center.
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
        // When a straight counter has authored startMeters > 0 whose stored left run width is exact zero, while the
        // calculated right remainder is strictly positive and stored mainEnd > right, that right interval is the sole
        // surviving representable run and is emitted on its existing (right, mainEnd) bounds without changing residue
        // thresholds or ordinary controls.
        let storedLeftRunWidth = left - (-half)
        let soleSurvivingRightRun = counter.shape == .straight
            && !RoomPharmacyRxResidue.isPositive(rightRemainder)
            && section.startMeters > 0
            && storedLeftRunWidth == 0
            && rightRemainder > 0
            && mainEnd > right
        var runs: [(x: (Double, Double), z: (Double, Double), allowZeroInsetIfCollapsed: Bool)] = []
        if RoomPharmacyRxResidue.isPositive(rightRemainder) || soleSurvivingRightRun {
            runs.append((x: (right, mainEnd), z: (front, back), allowZeroInsetIfCollapsed: soleSurvivingRightRun))
        }
        if section.startMeters > 0 {
            runs.append((x: (-half, left), z: (front, back), allowZeroInsetIfCollapsed: false))
        }
        if let returnLength = counter.returnLengthMeters {
            runs.append((x: (half - depth, half), z: (back, back + returnLength), allowZeroInsetIfCollapsed: false))
        }
        // The storage run carries the under-counter storage and the privacy divider. An L's first run can back onto the
        // return leg, which would enclose the bin, so the return leg carries the storage: its far end faces the pharmacy side.
        let storageRun = counter.returnLengthMeters == nil ? 0 : runs.count - 1
        for (index, run) in runs.enumerated() {
            try addTransactionRun(
                x: run.x,
                z: run.z,
                counter: counter,
                carriesStorage: index == storageRun,
                allowZeroInsetIfCollapsed: run.allowZeroInsetIfCollapsed,
                to: &builder
            )
        }
        try addAccessibleSection(counter, x: (left, right), front: front, back: back, to: &builder)
    }

    /// A transaction run at the 42-inch level. The end panels take the full depth, and the front and rear panels fill
    /// only the interior between them, so no two panels overlap. The storage run carries the storage bin and its privacy
    /// divider. Its rear panel is a header only, so the bin's rear face is an open retrieval opening to the pharmacy side.
    private static func addTransactionRun(
        x: (Double, Double),
        z: (Double, Double),
        counter: RoomPharmacyRxCounterVariant,
        carriesStorage: Bool,
        allowZeroInsetIfCollapsed: Bool,
        to builder: inout RoomPharmacyPartBuilder
    ) throws {
        let level = counter.transactionLevelMeters
        let bodyTop = level - topThickness
        let width = x.1 - x.0
        // End panels take at most a quarter of the run, so a one-inch remainder keeps a clear interior for storage.
        // If a sole surviving right storage run's normal width/4 inset collapses its rounded interior endpoints, use
        // zero end-panel inset only for that run so the full existing interval supports top, storage, and divider.
        let normalEndPanel = min(panel, width / 4)
        let normalInterior = (x.0 + normalEndPanel, x.1 - normalEndPanel)
        let useZeroInset = allowZeroInsetIfCollapsed && carriesStorage && !(normalInterior.1 > normalInterior.0)
        let endPanel = useZeroInset ? 0.0 : normalEndPanel
        let interior = useZeroInset ? x : normalInterior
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
        _ counter: RoomPharmacyRxCounterVariant,
        x: (Double, Double),
        front: Double,
        back: Double,
        to builder: inout RoomPharmacyPartBuilder
    ) throws {
        let section = counter.accessibleSection
        let height = section.heightMeters
        let knee = section.kneeClearanceHeightMeters
        let rear = rearInterval(counter)
        if height > knee {
            let capBottom = height - min(topThickness, height - knee)
            if let rear {
                try addBox(&builder, .accessibleSection, .frame, x: x, y: (0, capBottom), z: (rear.kneeBack, rear.back))
            }
            try addBox(&builder, .accessibleSection, .accessibleTop, x: x, y: (capBottom, height), z: (front, back))
        } else if let rear {
            let bodyTop = height - topThickness
            try addBox(&builder, .accessibleSection, .frame, x: x, y: (0, bodyTop), z: (rear.kneeBack, rear.back))
            try addBox(&builder, .accessibleSection, .accessibleTop, x: x, y: (bodyTop, height), z: (rear.kneeBack, rear.back))
        }
    }

    /// The local depth of the section's body and top behind the knee, or nil when the knee runs the full depth. The
    /// comparison reads authored operands, so it takes no residue bound. Placement reads the same two values.
    static func rearInterval(_ counter: RoomPharmacyRxCounterVariant) -> (kneeBack: Double, back: Double)? {
        let depth = counter.depthMeters
        let kneeDepth = counter.accessibleSection.kneeClearanceDepthMeters
        guard kneeDepth < depth else { return nil }
        return (kneeBack: -depth / 2 + kneeDepth, back: depth / 2)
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
