import Foundation

/// Retail families: double-sided gondola, endcap, perimeter wall shelving, and the checkout POS island
/// (VAL-MESH-008). Every family returns its named components, never one generic box.
enum RoomPharmacyRetailAssemblies {
    private static let thin = pharmacyInches(0.75)
    private static let panel = pharmacyInches(1.5)
    private static let plinth = pharmacyInches(4)

    /// Two faces share one spine. Each face carries the same shelf levels, price rails, and product proxies.
    static func addDoubleGondola(_ input: RoomPharmacyStandardInput, to builder: inout RoomPharmacyPartBuilder) throws {
        let halfW = input.width / 2
        let halfD = input.depth / 2
        let reach = halfD - thin
        let backerThickness = input.choice("backer") == "slatwall" ? pharmacyInches(0.75) : pharmacyInches(0.25)
        let angled = input.choice("shelfStyle") == "angled"
        let proxyColumns = max(2, pharmacyFloorCount(input.width / pharmacyInches(9)))

        try builder.box(.baseDeck, .deck, x: (-halfW, halfW), y: (0, plinth), z: (-halfD, halfD))
        for xSign in [-1.0, 1.0] {
            for zSign in [-1.0, 1.0] {
                let xc = xSign * (halfW - thin)
                let zc = zSign * reach
                try builder.box(.uprightPosts, .frame, x: (xc - thin, xc + thin), y: (0, input.height), z: (zc - thin, zc + thin))
            }
        }
        try builder.box(
            .backer,
            .backer,
            x: (-halfW + panel, halfW - panel),
            y: (plinth, input.height),
            z: (-backerThickness / 2, backerThickness / 2)
        )

        let levels = pharmacyLevels(count: input.count("shelfCount"), from: pharmacyInches(10), to: input.height - pharmacyInches(10))
        for y in levels {
            for zSign in [-1.0, 1.0] {
                let edge = zSign * reach
                if angled {
                    // A wedge: 1.5 inches thick at the spine and 0.75 inches at the edge.
                    try builder.prism(.adjustableShelves, .shelf, profile: [
                        SIMD3(-halfW, y, edge),
                        SIMD3(-halfW, y, 0),
                        SIMD3(-halfW, y + pharmacyInches(1.5), 0),
                        SIMD3(-halfW, y + pharmacyInches(0.75), edge),
                    ], sweep: SIMD3(input.width, 0, 0))
                } else {
                    try builder.box(.adjustableShelves, .shelf, x: (-halfW, halfW), y: (y, y + pharmacyInches(1)), z: (min(0, edge), max(0, edge)))
                }
                if input.flag("priceRail") {
                    let lipLow = zSign < 0 ? edge : edge - pharmacyInches(0.5)
                    try builder.box(.priceRails, .priceRail, x: (-halfW, halfW), y: (y, y + pharmacyInches(1.5)), z: (lipLow, lipLow + pharmacyInches(0.5)))
                }
                if input.flag("productProxies") {
                    let center = zSign * reach / 2
                    for column in 0..<proxyColumns {
                        let xc = -halfW + (Double(column) + 0.5) * input.width / Double(proxyColumns)
                        try builder.box(
                            .productProxies,
                            .productProxy,
                            x: (xc - pharmacyInches(2.5), xc + pharmacyInches(2.5)),
                            y: (y + pharmacyInches(1.5), y + pharmacyInches(7.5)),
                            z: (center - pharmacyInches(2.5), center + pharmacyInches(2.5))
                        )
                    }
                }
            }
        }
    }

    /// A promotional endcap whose connector matches the run's depth and height.
    static func addEndcap(_ input: RoomPharmacyStandardInput, to builder: inout RoomPharmacyPartBuilder) throws {
        let halfW = input.width / 2
        let halfD = input.depth / 2
        try builder.box(.runConnector, .frame, x: (-halfW, -halfW + panel), y: (0, input.height), z: (-halfD, halfD))
        try builder.box(.endPanel, .endPanel, x: (halfW - thin, halfW), y: (0, input.height), z: (-halfD, halfD))
        try builder.box(
            .promoPanel,
            .promoPanel,
            x: (-halfW + pharmacyInches(2), halfW - pharmacyInches(2)),
            y: (input.height - pharmacyInches(14), input.height - pharmacyInches(2)),
            z: (-halfD, -halfD + thin)
        )
        let shelfX = (-halfW + panel, halfW - thin)
        for y in pharmacyLevels(count: input.count("shelfCount"), from: pharmacyInches(12), to: input.height - pharmacyInches(20)) {
            try builder.box(.endcapShelves, .shelf, x: shelfX, y: (y, y + pharmacyInches(1)), z: (-halfD, halfD))
            if input.flag("priceRail") {
                try builder.box(.endcapShelves, .priceRail, x: shelfX, y: (y, y + pharmacyInches(1.5)), z: (-halfD, -halfD + pharmacyInches(0.5)))
            }
        }
    }

    /// Perimeter wall shelving: four uprights, a canopy header at full height, a backer, and adjustable shelves.
    static func addShelvingWall(_ input: RoomPharmacyStandardInput, to builder: inout RoomPharmacyPartBuilder) throws {
        let halfW = input.width / 2
        let halfD = input.depth / 2
        let postTop = input.height - pharmacyInches(6)
        for xSign in [-1.0, 1.0] {
            for zSign in [-1.0, 1.0] {
                let xc = xSign * (halfW - thin)
                let zc = zSign * (halfD - thin)
                try builder.box(.bayUprights, .frame, x: (xc - thin, xc + thin), y: (0, postTop), z: (zc - thin, zc + thin))
            }
        }
        try builder.box(.backerPanel, .backer, x: (-halfW, halfW), y: (0, postTop), z: (halfD - pharmacyInches(0.5), halfD))
        try builder.box(.canopyHeader, .canopy, x: (-halfW, halfW), y: (postTop, input.height), z: (-halfD, halfD))

        let proxies = input.flag("productProxies")
        let columns = max(2, pharmacyFloorCount(input.width / pharmacyInches(9)))
        let proxyCenter = -pharmacyInches(0.25)
        for y in pharmacyLevels(count: input.count("shelfCount"), from: pharmacyInches(8), to: input.height - pharmacyInches(12)) {
            try builder.box(.bayShelves, .shelf, x: (-halfW, halfW), y: (y, y + thin), z: (-halfD, halfD - pharmacyInches(0.5)))
            guard proxies else { continue }
            for column in 0..<columns {
                let xc = -halfW + (Double(column) + 0.5) * input.width / Double(columns)
                try builder.box(
                    .bayShelves,
                    .shelf,
                    x: (xc - pharmacyInches(2.5), xc + pharmacyInches(2.5)),
                    y: (y + thin, y + pharmacyInches(6.75)),
                    z: (proxyCenter - pharmacyInches(2.5), proxyCenter + pharmacyInches(2.5))
                )
            }
        }
    }

    /// The checkout island: a register cabinet with its counter top, bag wells, a front impulse rack,
    /// and a payment-terminal mount on the chosen side.
    static func addPointOfSale(_ input: RoomPharmacyStandardInput, to builder: inout RoomPharmacyPartBuilder) throws {
        let halfW = input.width / 2
        let halfD = input.depth / 2
        let height = input.height
        let terminalRight = input.choice("terminalSide") == "right"

        try builder.box(.registerStand, .body, x: (-halfW, halfW), y: (0, height - panel), z: (-halfD, halfD))
        try builder.box(.registerStand, .counterTop, x: (-halfW, halfW), y: (height - panel, height), z: (-halfD, halfD))

        // Bag wells stand on the side opposite the terminal.
        let well = pharmacyInches(10)
        for index in 0..<input.count("bagWellCount") {
            let offset = pharmacyInches(3) + Double(index) * pharmacyInches(12)
            let start = terminalRight ? -halfW + offset : halfW - offset - well
            try builder.box(
                .bagWell,
                .interior,
                x: (start, start + well),
                y: (height, height + pharmacyInches(6)),
                z: (-halfD + pharmacyInches(3), -halfD + pharmacyInches(13))
            )
        }

        // A front-facing impulse rack: one backing panel and three product trays.
        let rackX = (-pharmacyInches(10), pharmacyInches(10))
        let rackBottom = pharmacyInches(14)
        try builder.box(.impulseRack, .trim, x: rackX, y: (rackBottom, rackBottom + pharmacyInches(16)), z: (-halfD - pharmacyInches(0.5), -halfD))
        for tray in 0..<3 {
            let y = rackBottom + pharmacyInches(3) + Double(tray) * pharmacyInches(5)
            try builder.box(.impulseRack, .trim, x: rackX, y: (y, y + pharmacyInches(1)), z: (-halfD - pharmacyInches(3), -halfD - pharmacyInches(0.5)))
        }

        // The terminal stands on a base plate, a post, and a screen head.
        let mountX = terminalRight
            ? (halfW - pharmacyInches(12), halfW - pharmacyInches(4))
            : (-halfW + pharmacyInches(4), -halfW + pharmacyInches(12))
        let mountCenter = (mountX.0 + mountX.1) / 2
        try builder.box(.paymentTerminalMount, .trim, x: mountX, y: (height, height + thin), z: (-halfD + pharmacyInches(4), -halfD + pharmacyInches(8)))
        try builder.box(
            .paymentTerminalMount,
            .trim,
            x: (mountCenter - thin, mountCenter + thin),
            y: (height + thin, height + pharmacyInches(7)),
            z: (-halfD + pharmacyInches(5.25), -halfD + pharmacyInches(6.75))
        )
        try builder.box(
            .paymentTerminalMount,
            .trim,
            x: (mountCenter - pharmacyInches(3.5), mountCenter + pharmacyInches(3.5)),
            y: (height + pharmacyInches(7), height + pharmacyInches(11)),
            z: (-halfD + pharmacyInches(5.5), -halfD + pharmacyInches(6.5))
        )
    }
}
