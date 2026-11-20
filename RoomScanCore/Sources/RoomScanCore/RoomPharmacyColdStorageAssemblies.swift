import Foundation

/// Refrigerator, freezer, and safe families (VAL-MESH-013). Each door is a closed solid separate from its
/// body. A door's front face sits on the customer side at Z = -depth/2, which is the face the swing planner uses.
/// Each door's pivot, width, pull, and hardware positions come from `RoomPharmacyDoorLayout`, the same layout the
/// swing planner sweeps.
enum RoomPharmacyColdStorageAssemblies {
    /// The wall thickness of a refrigerator and freezer. A refrigerator's glass leaves stand between these walls.
    static let wall = pharmacyInches(1.5)
    private static let thin = pharmacyInches(0.75)
    private static let header = pharmacyInches(3)

    /// An upright glass-door refrigerator: five walls around an open front, glass doors, pull bars,
    /// shelves, an emissive LED strip, and a digital temperature header above the doors.
    static func addRefrigerator(_ input: RoomPharmacyStandardInput, to builder: inout RoomPharmacyPartBuilder) throws {
        let hw = input.width / 2
        let hd = input.depth / 2
        let height = input.height
        let doorTop = height - wall - header
        let glassThickness = pharmacyInches(0.5)
        try addWalls(
            halfWidth: hw,
            halfDepth: hd,
            height: height,
            wall: wall,
            component: .glassDoorCabinet,
            slot: .body,
            to: &builder
        )

        for leaf in input.doorLayout.leaves {
            try builder.box(.glassDoorCabinet, .glass, x: (leaf.minX, leaf.maxX), y: (wall, doorTop), z: (-hd, -hd + glassThickness))
            try addPull(
                .glassDoorCabinet,
                x: leaf.inboardX(pharmacyInches(3)),
                y: (doorTop / 2 - pharmacyInches(9), doorTop / 2 + pharmacyInches(9)),
                frontZ: -hd,
                to: &builder
            )
        }

        for level in pharmacyLevels(
            count: input.count("shelfCount"),
            from: wall + pharmacyInches(10),
            to: doorTop - pharmacyInches(6)
        ) {
            try builder.box(
                .glassDoorCabinet,
                .interior,
                x: (-hw + wall, hw - wall),
                y: (level, level + thin),
                z: (-hd + glassThickness, hd - wall)
            )
        }

        try builder.box(
            .interiorLEDGlow,
            .ledGlow,
            x: (-hw + wall, hw - wall),
            y: (height - wall - thin / 2, height - wall),
            z: (-hd + pharmacyInches(1), -hd + pharmacyInches(3))
        )
        try addTemperatureHeader(
            halfWidth: hw,
            halfDepth: hd,
            top: height - wall,
            inset: wall,
            display: .interior,
            to: &builder
        )
    }

    /// An under-counter medical freezer: five walls, one solid door per door count, pull bars, drawer
    /// runners for each drawer level, and a temperature header above the doors.
    static func addFreezer(_ input: RoomPharmacyStandardInput, to builder: inout RoomPharmacyPartBuilder) throws {
        let hw = input.width / 2
        let hd = input.depth / 2
        let height = input.height
        let doorTop = height - header
        let doorThickness = pharmacyInches(1.5)
        try addWalls(
            halfWidth: hw,
            halfDepth: hd,
            height: height,
            wall: wall,
            component: .solidDoorCabinet,
            slot: .body,
            to: &builder
        )

        for leaf in input.doorLayout.leaves {
            try builder.box(.solidDoorCabinet, .door, x: (leaf.minX, leaf.maxX), y: (0, doorTop), z: (-hd, -hd + doorThickness))
            try addPull(
                .solidDoorCabinet,
                x: leaf.inboardX(pharmacyInches(3)),
                y: (doorTop / 2 - pharmacyInches(6), doorTop / 2 + pharmacyInches(6)),
                frontZ: -hd,
                to: &builder
            )
        }

        for level in pharmacyLevels(count: input.count("shelfCount"), from: pharmacyInches(6), to: doorTop - pharmacyInches(6)) {
            for runnerX in [(-hw + wall, -hw + wall + pharmacyInches(0.5)), (hw - wall - pharmacyInches(0.5), hw - wall)] {
                try builder.box(
                    .drawerSlides,
                    .body,
                    x: runnerX,
                    y: (level, level + thin),
                    z: (-hd + pharmacyInches(3), hd - wall)
                )
            }
        }

        try addTemperatureHeader(halfWidth: hw, halfDepth: hd, top: height, inset: 0, display: .body, to: &builder)
    }

    /// A heavy-steel safe: five steel walls and one door leaf per door count. Each leaf has hinge knuckles on its
    /// pivot edge, a lever and a latch bolt inboard of its free edge, and three lock bolts. The first leaf also has
    /// a combination dial.
    static func addSafe(_ input: RoomPharmacyStandardInput, to builder: inout RoomPharmacyPartBuilder) throws {
        let hw = input.width / 2
        let hd = input.depth / 2
        let height = input.height
        let steel = pharmacyInches(2)
        let doorThickness = pharmacyInches(2)
        let front = -hd
        try addWalls(halfWidth: hw, halfDepth: hd, height: height, wall: steel, component: .steelBody, slot: .steel, to: &builder)

        for (index, leaf) in input.doorLayout.leaves.enumerated() {
            let center = (leaf.minX + leaf.maxX) / 2
            try builder.box(.safeDoors, .door, x: (leaf.minX, leaf.maxX), y: (0, height), z: (front, front + doorThickness))

            // Each knuckle stands on the pivot edge and reaches one inch into the leaf.
            let reach = leaf.closedSign * pharmacyInches(1)
            for hingeY in [0.2 * height, 0.8 * height] {
                try builder.box(
                    .safeDoors,
                    .hardware,
                    x: (min(leaf.pivotX, leaf.pivotX + reach), max(leaf.pivotX, leaf.pivotX + reach)),
                    y: (hingeY - pharmacyInches(1.5), hingeY + pharmacyInches(1.5)),
                    z: (front - pharmacyInches(0.5), front + doorThickness)
                )
            }

            let leverX = leaf.inboardX(pharmacyInches(3))
            try builder.box(
                .safeDoors,
                .hardware,
                x: (leverX - pharmacyInches(0.5), leverX + pharmacyInches(0.5)),
                y: (height / 2 - pharmacyInches(6), height / 2 + pharmacyInches(6)),
                z: (front - pharmacyInches(1.5), front + pharmacyInches(0.5))
            )

            for bolt in [(center, height - pharmacyInches(3)), (center, pharmacyInches(3)), (leverX, height / 2)] {
                try builder.box(
                    .lockBolts,
                    .hardware,
                    x: (bolt.0 - pharmacyInches(0.75), bolt.0 + pharmacyInches(0.75)),
                    y: (bolt.1 - pharmacyInches(0.5), bolt.1 + pharmacyInches(0.5)),
                    z: (front + doorThickness, front + doorThickness + thin)
                )
            }

            if index == 0 {
                // The dial stands nine inches inboard of the first leaf's free edge.
                let dialX = leaf.inboardX(pharmacyInches(9))
                try builder.box(
                    .combinationDial,
                    .hardware,
                    x: (dialX - pharmacyInches(1.25), dialX + pharmacyInches(1.25)),
                    y: (0.7 * height - pharmacyInches(1.25), 0.7 * height + pharmacyInches(1.25)),
                    z: (front - pharmacyInches(1), front + pharmacyInches(0.5))
                )
            }
        }
    }

    /// Five walls: top, bottom, two sides, and a back. The front stays open for the doors.
    private static func addWalls(
        halfWidth hw: Double,
        halfDepth hd: Double,
        height: Double,
        wall: Double,
        component: RoomPharmacySignatureComponent,
        slot: RoomPharmacyMaterialSlot,
        to builder: inout RoomPharmacyPartBuilder
    ) throws {
        try builder.box(component, slot, x: (-hw, hw), y: (height - wall, height), z: (-hd, hd))
        try builder.box(component, slot, x: (-hw, hw), y: (0, wall), z: (-hd, hd))
        try builder.box(component, slot, x: (-hw, -hw + wall), y: (wall, height - wall), z: (-hd, hd))
        try builder.box(component, slot, x: (hw - wall, hw), y: (wall, height - wall), z: (-hd, hd))
        try builder.box(component, slot, x: (-hw + wall, hw - wall), y: (wall, height - wall), z: (hd - wall, hd))
    }

    /// A pull bar that stands off the front face, centered at `x`.
    private static func addPull(
        _ component: RoomPharmacySignatureComponent,
        x: Double,
        y: (Double, Double),
        frontZ: Double,
        to builder: inout RoomPharmacyPartBuilder
    ) throws {
        try builder.box(
            component,
            .handle,
            x: (x - pharmacyInches(0.5), x + pharmacyInches(0.5)),
            y: y,
            z: (frontZ - pharmacyInches(1.25), frontZ + pharmacyInches(0.5))
        )
    }

    /// A temperature header housing across the top front, with a display that stands off its face.
    private static func addTemperatureHeader(
        halfWidth hw: Double,
        halfDepth hd: Double,
        top: Double,
        inset: Double,
        display: RoomPharmacyMaterialSlot,
        to builder: inout RoomPharmacyPartBuilder
    ) throws {
        let bottom = top - header
        try builder.box(
            .digitalTempHeader,
            .body,
            x: (-hw + inset, hw - inset),
            y: (bottom, top),
            z: (-hd, -hd + pharmacyInches(1))
        )
        try builder.box(
            .digitalTempHeader,
            display,
            x: (-hw + inset + pharmacyInches(6), hw - inset - pharmacyInches(6)),
            y: (bottom + pharmacyInches(0.75), top - pharmacyInches(0.75)),
            z: (-hd - pharmacyInches(0.25), -hd)
        )
    }
}
