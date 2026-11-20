import Foundation

/// Retail families: double-sided gondola, endcap, perimeter wall shelving, and the checkout POS island
/// (VAL-MESH-008). Every family returns its named components, never one generic box.
enum RoomPharmacyRetailAssemblies {
    private static let thin = pharmacyInches(0.75)
    private static let panel = pharmacyInches(1.5)
    private static let plinth = pharmacyInches(4)

    /// Module centers for slatwall grooves: one every 4 inches, each 2 inches inside the span at both ends.
    private static func grooveCenters(from bottom: Double, to top: Double) -> [Double] {
        let inset = pharmacyInches(2)
        let count = max(0, pharmacyFloorCount((top - bottom - 2 * inset) / pharmacyInches(4))) + 1
        return (0..<count).map { bottom + inset + Double($0) * pharmacyInches(4) }
    }

    /// The (z, y) profile of a slatwall board between `back` and `front`, with a 0.5-by-0.25-inch groove cut into
    /// each face at every height in `grooves`. The core between the grooves stays solid.
    private static func grooveProfile(
        grooves: [Double],
        bottom: Double,
        top: Double,
        back: Double,
        front: Double
    ) -> [SIMD2<Double>] {
        let halfGroove = pharmacyInches(0.25)
        let grooveDepth = pharmacyInches(0.25)
        var outline: [SIMD2<Double>] = [SIMD2(back, bottom)]
        for center in grooves {
            outline += [
                SIMD2(back, center - halfGroove),
                SIMD2(back + grooveDepth, center - halfGroove),
                SIMD2(back + grooveDepth, center + halfGroove),
                SIMD2(back, center + halfGroove),
            ]
        }
        outline.append(SIMD2(back, top))
        outline.append(SIMD2(front, top))
        for center in grooves.reversed() {
            outline += [
                SIMD2(front, center + halfGroove),
                SIMD2(front - grooveDepth, center + halfGroove),
                SIMD2(front - grooveDepth, center - halfGroove),
                SIMD2(front, center - halfGroove),
            ]
        }
        outline.append(SIMD2(front, bottom))
        return outline
    }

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
        if input.choice("backer") == "slatwall" {
            // Slatwall stock carries a groove on each face at every module, so the board is a profile swept across
            // the run. Pegboard stays a flat board.
            try builder.slab(
                .backer,
                .backer,
                plane: .yz(x: -halfW + panel),
                profile: grooveProfile(
                    grooves: grooveCenters(from: plinth, to: input.height),
                    bottom: plinth,
                    top: input.height,
                    back: -backerThickness / 2,
                    front: backerThickness / 2
                ),
                depth: input.width - 2 * panel
            )
        } else {
            try builder.box(
                .backer,
                .backer,
                x: (-halfW + panel, halfW - panel),
                y: (plinth, input.height),
                z: (-backerThickness / 2, backerThickness / 2)
            )
        }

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
        // The backer fills the back face, and the shelves and proxies stop at it.
        let backerThickness = input.choice("backer") == "slatwall" ? pharmacyInches(0.75) : pharmacyInches(0.25)
        let backFace = halfD - backerThickness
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
        if input.choice("backer") == "slatwall" {
            try builder.slab(
                .backer,
                .backer,
                plane: .yz(x: shelfX.0),
                profile: grooveProfile(
                    grooves: grooveCenters(from: 0, to: input.height),
                    bottom: 0,
                    top: input.height,
                    back: backFace,
                    front: halfD
                ),
                depth: shelfX.1 - shelfX.0
            )
        } else {
            try builder.box(.backer, .backer, x: shelfX, y: (0, input.height), z: (backFace, halfD))
        }
        let levels = pharmacyLevels(count: input.count("shelfCount"), from: pharmacyInches(12), to: input.height - pharmacyInches(20))
        for y in levels {
            try builder.box(.endcapShelves, .shelf, x: shelfX, y: (y, y + pharmacyInches(1)), z: (-halfD, backFace))
            if input.flag("priceRail") {
                try builder.box(.endcapShelves, .priceRail, x: shelfX, y: (y, y + pharmacyInches(1.5)), z: (-halfD, -halfD + pharmacyInches(0.5)))
            }
        }

        // Proxies come last, so the option adds solids without renumbering the rest of the endcap.
        guard input.flag("productProxies") else { return }
        let columns = max(2, pharmacyFloorCount(input.width / pharmacyInches(9)))
        for y in levels {
            for column in 0..<columns {
                let xc = -halfW + (Double(column) + 0.5) * input.width / Double(columns)
                try builder.box(
                    .productProxies,
                    .productProxy,
                    x: (xc - pharmacyInches(2.5), xc + pharmacyInches(2.5)),
                    y: (y + pharmacyInches(1), y + pharmacyInches(6)),
                    z: (backFace - pharmacyInches(5), backFace)
                )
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

        // Each bag well is an open bin on the side opposite the terminal: a floor on the counter top and four rims
        // six inches tall. The 8-by-10-inch footprint stays open above the floor.
        let wellWidth = pharmacyInches(8)
        let wellDepth = (-halfD + pharmacyInches(3), -halfD + pharmacyInches(13))
        let rim = pharmacyInches(6)
        for index in 0..<input.count("bagWellCount") {
            let offset = pharmacyInches(3) + Double(index) * pharmacyInches(12)
            let start = terminalRight ? -halfW + offset : halfW - offset - wellWidth
            let wellX = (start, start + wellWidth)
            let inner = (wellX.0 + thin, wellX.1 - thin)
            try builder.box(.bagWell, .interior, x: wellX, y: (height, height + thin), z: wellDepth)
            try builder.box(.bagWell, .interior, x: (wellX.0, wellX.0 + thin), y: (height + thin, height + rim), z: wellDepth)
            try builder.box(.bagWell, .interior, x: (wellX.1 - thin, wellX.1), y: (height + thin, height + rim), z: wellDepth)
            try builder.box(.bagWell, .interior, x: inner, y: (height + thin, height + rim), z: (wellDepth.0, wellDepth.0 + thin))
            try builder.box(.bagWell, .interior, x: inner, y: (height + thin, height + rim), z: (wellDepth.1 - thin, wellDepth.1))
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
