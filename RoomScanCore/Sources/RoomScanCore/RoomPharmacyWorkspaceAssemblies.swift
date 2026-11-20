import Foundation

/// Workstation, drug-bay, compounding, and sink families (VAL-MESH-011, VAL-MESH-012).
enum RoomPharmacyWorkspaceAssemblies {
    private static let thin = pharmacyInches(0.75)
    private static let panel = pharmacyInches(1.5)
    private static let benchTop = pharmacyInches(1.5)

    /// A verification bench whose top sits at the declared height, with counting trays on the top, dual
    /// monitor arms on the back edge, a label shelf on one end, and a sharps pullout under the front.
    static func addWorkstation(_ input: RoomPharmacyStandardInput, to builder: inout RoomPharmacyPartBuilder) throws {
        let hw = input.width / 2
        let hd = input.depth / 2
        let bench = input.height
        let benchBody = bench - benchTop
        try builder.box(.verificationBench, .counterTop, x: (-hw, hw), y: (benchBody, bench), z: (-hd, hd))
        try builder.box(.verificationBench, .frame, x: (-hw, -hw + panel), y: (0, benchBody), z: (-hd, hd))
        try builder.box(.verificationBench, .frame, x: (hw - panel, hw), y: (0, benchBody), z: (-hd, hd))
        try builder.box(.verificationBench, .frame, x: (-hw + panel, hw - panel), y: (0, benchBody), z: (hd - thin, hd))
        try builder.box(
            .verificationBench,
            .frame,
            x: (-hw + panel, hw - panel),
            y: (0, pharmacyInches(4)),
            z: (-hd + pharmacyInches(2), -hd + pharmacyInches(2) + thin)
        )

        for tray in 0..<input.count("countingTrayCount") {
            let start = -hw + pharmacyInches(20) + Double(tray) * pharmacyInches(20)
            try builder.box(
                .countingTray,
                .interior,
                x: (start, start + pharmacyInches(16)),
                y: (bench, bench + thin),
                z: (-hd + pharmacyInches(4), -hd + pharmacyInches(14))
            )
        }

        // Two monitors sit a quarter width either side of center, each on a post, a boom, and a screen.
        let postZ = hd - pharmacyInches(8)
        let postHalf = pharmacyInches(0.75)
        for side in [-1.0, 1.0] {
            let centerX = side * input.width / 4
            try builder.box(
                .monitorArms,
                .trim,
                x: (centerX - postHalf, centerX + postHalf),
                y: (bench, bench + pharmacyInches(24)),
                z: (postZ - postHalf, postZ + postHalf)
            )
            try builder.box(
                .monitorArms,
                .trim,
                x: (centerX - postHalf, centerX + postHalf),
                y: (bench + pharmacyInches(20), bench + pharmacyInches(21.5)),
                z: (postZ - pharmacyInches(4), postZ)
            )
            try builder.box(
                .monitorArms,
                .interior,
                x: (centerX - pharmacyInches(9), centerX + pharmacyInches(9)),
                y: (bench + pharmacyInches(12), bench + pharmacyInches(24)),
                z: (postZ - pharmacyInches(6), postZ - pharmacyInches(4))
            )
        }

        // The label and laser printer shelf projects from one end, on two brackets.
        let shelfX = input.choice("labelPrinterSide") == "right"
            ? (hw - pharmacyInches(14), hw)
            : (-hw, -hw + pharmacyInches(14))
        let shelfY = bench + pharmacyInches(10)
        try builder.box(
            .labelPrinterShelf,
            .trim,
            x: shelfX,
            y: (shelfY, shelfY + thin),
            z: (-hd + pharmacyInches(2), hd - pharmacyInches(2))
        )
        for bracketX in [shelfX.0 + pharmacyInches(0.75), shelfX.1 - pharmacyInches(0.75)] {
            try builder.box(
                .labelPrinterShelf,
                .frame,
                x: (bracketX - thin / 2, bracketX + thin / 2),
                y: (bench, shelfY),
                z: (hd - pharmacyInches(3), hd - pharmacyInches(2))
            )
        }
        try builder.box(
            .labelPrinterShelf,
            .interior,
            x: (shelfX.0 + pharmacyInches(2), shelfX.0 + pharmacyInches(10)),
            y: (shelfY + thin, shelfY + pharmacyInches(4)),
            z: (-hd + pharmacyInches(5), -hd + pharmacyInches(11))
        )

        // The sharps pullout hangs under the bench on the right, with a front panel and a container.
        let pullout = (hw - pharmacyInches(14), hw - pharmacyInches(2))
        try builder.box(
            .sharpsPullout,
            .frame,
            x: pullout,
            y: (pharmacyInches(6), pharmacyInches(22)),
            z: (-hd, -hd + thin)
        )
        try builder.box(
            .sharpsPullout,
            .interior,
            x: (pullout.0 + pharmacyInches(1), pullout.1 - pharmacyInches(1)),
            y: (pharmacyInches(8), pharmacyInches(20)),
            z: (-hd + thin, hd - pharmacyInches(3))
        )
    }

    /// A stepped fast-mover bay. Each shelf has a front lip and steps forward as it descends, and the
    /// bottle dividers lean forward on each shelf.
    static func addDrugBay(_ input: RoomPharmacyStandardInput, to builder: inout RoomPharmacyPartBuilder) throws {
        let hw = input.width / 2
        let hd = input.depth / 2
        let height = input.height
        let inner = (-hw + panel, hw - panel)
        try builder.box(.drugBayUprights, .frame, x: (-hw, -hw + panel), y: (0, height), z: (-hd, hd))
        try builder.box(.drugBayUprights, .frame, x: (hw - panel, hw), y: (0, height), z: (-hd, hd))
        try builder.box(.drugBayUprights, .frame, x: inner, y: (height - panel, height), z: (-hd, hd))
        try builder.box(.drugBayUprights, .frame, x: inner, y: (0, pharmacyInches(4)), z: (-hd + pharmacyInches(2), hd))
        try builder.box(.drugBayUprights, .frame, x: inner, y: (0, height), z: (hd - thin, hd))

        let levels = pharmacyLevels(
            count: input.count("stepCount"),
            from: pharmacyInches(14),
            to: height - pharmacyInches(24)
        )
        let lip = pharmacyInches(2)
        for (index, level) in levels.enumerated() {
            let front = -hd + Double(index) * pharmacyInches(1.5)
            try builder.slab(
                .steppedShelves,
                .shelf,
                plane: .yz(x: inner.0),
                profile: [
                    SIMD2(front, level),
                    SIMD2(hd, level),
                    SIMD2(hd, level + thin),
                    SIMD2(front + thin, level + thin),
                    SIMD2(front + thin, level + lip),
                    SIMD2(front, level + lip),
                ],
                depth: inner.1 - inner.0
            )
        }

        let innerWidth = inner.1 - inner.0
        let spacing = input.choice("dividerSpacing") == "narrow" ? pharmacyInches(6) : pharmacyInches(9)
        let compartments = max(2, pharmacyNearestCount(innerWidth / spacing))
        for (index, level) in levels.enumerated() {
            let front = -hd + Double(index) * pharmacyInches(1.5) + thin + pharmacyInches(1)
            let rear = hd - pharmacyInches(1)
            for compartment in 1..<compartments {
                let x = inner.0 + innerWidth * Double(compartment) / Double(compartments)
                try builder.slab(
                    .angledBottleDividers,
                    .divider,
                    plane: .yz(x: x - pharmacyInches(0.25)),
                    profile: [
                        SIMD2(front, level + thin),
                        SIMD2(rear, level + thin),
                        SIMD2(rear, level + thin + pharmacyInches(6)),
                        SIMD2(front, level + thin + pharmacyInches(2)),
                    ],
                    depth: pharmacyInches(0.5)
                )
            }
        }
    }

    /// A non-sterile compounding station: a chemical-resistant worktop on a base, a powder-containment hood
    /// with sashes and a task light, a gooseneck faucet, and an eye-wash indicator.
    static func addCompounding(_ input: RoomPharmacyStandardInput, to builder: inout RoomPharmacyPartBuilder) throws {
        let hw = input.width / 2
        let hd = input.depth / 2
        let top = input.height
        let worktopBottom = top - benchTop
        try builder.box(.chemResistantTop, .counterTop, x: (-hw, hw), y: (worktopBottom, top), z: (-hd, hd))
        try builder.box(.chemResistantTop, .counterTop, x: (-hw, -hw + panel), y: (pharmacyInches(4), worktopBottom), z: (-hd, hd))
        try builder.box(.chemResistantTop, .counterTop, x: (hw - panel, hw), y: (pharmacyInches(4), worktopBottom), z: (-hd, hd))
        try builder.box(
            .chemResistantTop,
            .counterTop,
            x: (-hw + panel, hw - panel),
            y: (pharmacyInches(4), worktopBottom),
            z: (hd - thin, hd)
        )
        try builder.box(
            .chemResistantTop,
            .counterTop,
            x: (-hw + panel, hw - panel),
            y: (0, pharmacyInches(4)),
            z: (-hd + pharmacyInches(2), hd)
        )

        let hoodTop = top + pharmacyInches(22)
        let hoodBody = hoodTop - benchTop
        try builder.box(.powderHood, .hood, x: (-hw, hw), y: (hoodBody, hoodTop), z: (-hd, hd))
        try builder.box(.powderHood, .hood, x: (-hw, -hw + panel), y: (top, hoodBody), z: (-hd, hd))
        try builder.box(.powderHood, .hood, x: (hw - panel, hw), y: (top, hoodBody), z: (-hd, hd))
        try builder.box(.powderHood, .hood, x: (-hw + panel, hw - panel), y: (top, hoodBody), z: (hd - thin, hd))
        try builder.box(
            .powderHood,
            .hood,
            x: (-hw + panel, hw - panel),
            y: (top, top + pharmacyInches(2)),
            z: (-hd, -hd + pharmacyInches(3))
        )
        let sashes = input.count("hoodSashCount")
        let sashWidth = (input.width - 2 * panel) / Double(sashes)
        for sash in 0..<sashes {
            let start = -hw + panel + Double(sash) * sashWidth
            try builder.box(
                .powderHood,
                .hood,
                x: (start, start + sashWidth),
                y: (top + pharmacyInches(8), hoodBody - pharmacyInches(2)),
                z: (-hd, -hd + thin)
            )
        }
        try builder.box(
            .taskLightStrip,
            .taskLight,
            x: (-hw + pharmacyInches(6), hw - pharmacyInches(6)),
            y: (hoodBody - thin / 2, hoodBody),
            z: (-hd + pharmacyInches(3), hd - pharmacyInches(2))
        )

        try addGooseneck(x: hw - pharmacyInches(6), z: hd - pharmacyInches(4), base: top, to: &builder)
        try addEyeWash(x: -hw + pharmacyInches(6), z: -hd + pharmacyInches(4), base: top, to: &builder)
    }

    /// A stainless double-bowl sink bench. Each bowl is a recessed basin: a rim ring under a deck with a
    /// matching opening, plus a floor. A ramped drainboard sits on the chosen side.
    static func addSink(_ input: RoomPharmacyStandardInput, to builder: inout RoomPharmacyPartBuilder) throws {
        let hw = input.width / 2
        let hd = input.depth / 2
        let top = input.height
        let deckBottom = top - benchTop
        let basinFloor = top - pharmacyInches(6)
        let drainWidth = pharmacyInches(12)
        let drainRight = input.choice("drainboardSide") != "left"
        let main = drainRight ? (-hw, hw - drainWidth) : (-hw + drainWidth, hw)
        let mainWidth = main.1 - main.0
        let inner = drainRight ? main.1 : main.0
        let outer = drainRight ? hw : -hw

        try builder.slab(
            .sinkBenchTop,
            .counterTop,
            plane: .xy(z: -hd),
            profile: [
                SIMD2(inner, deckBottom),
                SIMD2(outer, deckBottom),
                SIMD2(outer, top),
                SIMD2(inner, top - pharmacyInches(1)),
            ],
            depth: input.depth
        )

        let bowls = input.count("bowlCount")
        let bowlWidth = min(pharmacyInches(14), mainWidth / Double(bowls) - pharmacyInches(6))
        let bowlDepth = min(pharmacyInches(14), input.depth - pharmacyInches(6))
        let centers = (0..<bowls).map { main.0 + mainWidth * (Double($0) + 0.5) / Double(bowls) }
        var openings: [RoomArchitecturalFootprintHole] = []
        for (index, center) in centers.enumerated() {
            openings.append(try pharmacyVoid(
                "bowl.\(index)",
                x: (center - bowlWidth / 2, center + bowlWidth / 2),
                z: (-bowlDepth / 2, bowlDepth / 2)
            ))
        }
        let deck = RoomArchitecturalFootprint(polygonCorners: pharmacyRectangle(x: main, z: (-hd, hd)), holes: openings)
        try builder.extrusion(.sinkBenchTop, .counterTop, footprint: deck, bottom: deckBottom, height: benchTop)

        let wall = thin
        for (index, center) in centers.enumerated() {
            let x = (center - bowlWidth / 2, center + bowlWidth / 2)
            let z = (-bowlDepth / 2, bowlDepth / 2)
            let rim = RoomArchitecturalFootprint(
                polygonCorners: pharmacyRectangle(x: (x.0 - wall, x.1 + wall), z: (z.0 - wall, z.1 + wall)),
                holes: [try pharmacyVoid("basin.\(index)", x: x, z: z)]
            )
            try builder.extrusion(.doubleBowlSink, .bowl, footprint: rim, bottom: basinFloor, height: deckBottom - basinFloor)
            try builder.box(.doubleBowlSink, .bowl, x: x, y: (basinFloor, basinFloor + wall), z: z)
        }

        try builder.box(.sinkBenchTop, .counterTop, x: (-hw, -hw + panel), y: (pharmacyInches(4), deckBottom), z: (-hd, hd))
        try builder.box(.sinkBenchTop, .counterTop, x: (hw - panel, hw), y: (pharmacyInches(4), deckBottom), z: (-hd, hd))
        try builder.box(.sinkBenchTop, .counterTop, x: (-hw + panel, hw - panel), y: (pharmacyInches(4), deckBottom), z: (hd - thin, hd))
        try builder.box(.sinkBenchTop, .counterTop, x: (-hw + panel, hw - panel), y: (0, pharmacyInches(4)), z: (-hd + pharmacyInches(2), hd))

        try addGooseneck(x: centers[0], z: hd - pharmacyInches(3), base: top, to: &builder)
        try addEyeWash(x: main.0 + pharmacyInches(6), z: hd - pharmacyInches(3), base: top, to: &builder)
    }

    /// A gooseneck faucet: a post on the deck, a half-turn arc over it, and a spout that points down.
    /// The centerline is swept in the plane of the faucet's X-center.
    private static func addGooseneck(x: Double, z: Double, base: Double, to builder: inout RoomPharmacyPartBuilder) throws {
        let thickness = pharmacyInches(1.25)
        let post = pharmacyInches(9)
        let radius = pharmacyInches(3.5)
        let centerY = base + post
        var centerline: [SIMD2<Double>] = [SIMD2(z, base), SIMD2(z, centerY)]
        for step in 1...6 {
            let angle = Double(step) * Double.pi / 6
            centerline.append(SIMD2(z - radius + radius * cos(angle), centerY + radius * sin(angle)))
        }
        centerline.append(SIMD2(z - 2 * radius, centerY - pharmacyInches(6)))
        try builder.tube(
            .gooseneckFaucet,
            .hardware,
            plane: .yz(x: x - thickness / 2),
            centerline: centerline,
            thickness: thickness,
            depth: thickness
        )
    }

    /// An eye-wash indicator: a post on the deck with a bright head on top.
    private static func addEyeWash(x: Double, z: Double, base: Double, to builder: inout RoomPharmacyPartBuilder) throws {
        let post = thin
        try builder.box(
            .eyeWashIndicator,
            .hardware,
            x: (x - post / 2, x + post / 2),
            y: (base, base + pharmacyInches(9)),
            z: (z - post / 2, z + post / 2)
        )
        try builder.box(
            .eyeWashIndicator,
            .hardware,
            x: (x - pharmacyInches(2.25), x + pharmacyInches(2.25)),
            y: (base + pharmacyInches(9), base + pharmacyInches(10.5)),
            z: (z - pharmacyInches(1.25), z + pharmacyInches(1.25))
        )
    }
}
