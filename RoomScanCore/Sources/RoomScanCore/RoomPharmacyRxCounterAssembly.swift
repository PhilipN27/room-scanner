import Foundation

/// The accessible Rx counter family (VAL-MESH-010, VAL-MESH-015).
///
/// X runs along the main run, centered on the run. The customer side is at Z = -depth/2, the base sits
/// at Y = 0, and an L-shaped return leg runs from the customer line toward +Z at the far end. The 42-inch
/// transaction tops and the accessible section are separate solids joined by a vertical step. The knee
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
        let mainEnd = counter.shape == .lShaped ? half - depth : half
        let tolerance = RoomPharmacyConstant.geometryToleranceMeters

        // Transaction runs on each side of the section, then the L return leg. The first run carries the
        // privacy divider and the under-counter storage.
        var runs: [(x: (Double, Double), z: (Double, Double))] = []
        if right < mainEnd - tolerance {
            runs.append((x: (right, mainEnd), z: (front, back)))
        }
        if left > -half + tolerance {
            runs.append((x: (-half, left), z: (front, back)))
        }
        if let returnLength = counter.returnLengthMeters {
            runs.append((x: (half - depth, half), z: (front, front + returnLength)))
        }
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
        try builder.box(.transactionTop, .counterTop, x: x, y: (bodyTop, level), z: z)
        try builder.box(.transactionTop, .frame, x: (x.0, x.0 + panel), y: (0, bodyTop), z: z)
        try builder.box(.transactionTop, .frame, x: (x.1 - panel, x.1), y: (0, bodyTop), z: z)
        try builder.box(.transactionTop, .frame, x: x, y: (0, bodyTop), z: (z.0, z.0 + panel))
        try builder.box(.transactionTop, .frame, x: x, y: (0, bodyTop), z: (z.1 - panel, z.1))
        guard carriesStorage else { return }
        try builder.box(
            .underCounterStorage,
            .interior,
            x: (x.0 + panel, x.1 - panel),
            y: (2 * panel, bodyTop - panel),
            z: (z.1 - counter.storageDepthMeters, z.1 - panel)
        )
        try builder.box(
            .privacyDivider,
            .glass,
            x: x,
            y: (level, counter.privacyDividerHeightMeters),
            z: (z.1 - glassThickness, z.1)
        )
    }

    /// The accessible section: a body that stops behind the knee volume, and a top at or below 34 inches.
    /// The top overhangs the front only where the knee volume lies below it.
    private static func addAccessibleSection(
        _ section: RoomPharmacyAccessibleSection,
        x: (Double, Double),
        front: Double,
        back: Double,
        to builder: inout RoomPharmacyPartBuilder
    ) throws {
        let bodyTop = section.heightMeters - topThickness
        try builder.box(
            .accessibleSection,
            .frame,
            x: x,
            y: (0, bodyTop),
            z: (front + section.kneeClearanceDepthMeters, back)
        )
        let overhangFront = bodyTop >= section.kneeClearanceHeightMeters
            ? front
            : front + section.kneeClearanceDepthMeters
        try builder.box(
            .accessibleSection,
            .accessibleTop,
            x: x,
            y: (bodyTop, section.heightMeters),
            z: (overhangFront, back)
        )
    }
}
