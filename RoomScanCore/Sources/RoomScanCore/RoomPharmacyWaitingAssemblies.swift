import Foundation

/// Waiting, wellness, consultation, and will-call families (VAL-MESH-009, VAL-MESH-010).
enum RoomPharmacyWaitingAssemblies {
    private static let thin = pharmacyInches(0.75)
    private static let panel = pharmacyInches(1.5)
    private static let glassThickness = pharmacyInches(0.25)

    /// Rows of each numeral digit, top row first, with `#` for a lit pixel. Each digit is three pixels wide and five tall.
    private static let numeralGlyphs: [[String]] = [
        ["###", "#.#", "#.#", "#.#", "###"],
        [".#.", "##.", ".#.", ".#.", "###"],
        ["###", "..#", "###", "#..", "###"],
        ["###", "..#", "###", "..#", "###"],
        ["#.#", "#.#", "###", "..#", "..#"],
        ["###", "#..", "###", "..#", "###"],
        ["###", "#..", "###", "#.#", "###"],
        ["###", "..#", "..#", "..#", "..#"],
        ["###", "#.#", "###", "#.#", "###"],
        ["###", "#.#", "###", "..#", "###"],
    ]

    /// Tandem seats with a backrest, a pair of legs per corner, and an arm at every seat boundary.
    static func addSeating(_ input: RoomPharmacyStandardInput, to builder: inout RoomPharmacyPartBuilder) throws {
        let halfW = input.width / 2
        let halfD = input.depth / 2
        let seats = input.count("seatCount")
        let cell = input.width / Double(seats)
        for seat in 0..<seats {
            let left = -halfW + Double(seat) * cell + panel
            let right = -halfW + Double(seat + 1) * cell - panel
            try builder.box(
                .tandemSeatShells,
                .upholstery,
                x: (left, right),
                y: (pharmacyInches(16), pharmacyInches(18)),
                z: (-halfD + pharmacyInches(2), halfD - pharmacyInches(6))
            )
            try builder.box(
                .backrests,
                .upholstery,
                x: (left, right),
                y: (pharmacyInches(18), input.height),
                z: (halfD - pharmacyInches(6), halfD - pharmacyInches(4))
            )
            for legX in [left + pharmacyInches(1), right - pharmacyInches(1)] {
                for legZ in [-halfD + pharmacyInches(3), halfD - pharmacyInches(7)] {
                    try builder.box(.chairLegs, .seatFrame, x: (legX - thin, legX + thin), y: (0, pharmacyInches(16)), z: (legZ - thin, legZ + thin))
                }
            }
        }
        for boundary in 0...seats {
            let edge = -halfW + Double(boundary) * cell
            let x: (Double, Double)
            if boundary == 0 {
                x = (-halfW, -halfW + panel)
            } else if boundary == seats {
                x = (halfW - panel, halfW)
            } else {
                // The arm bridges the 3-inch gap between neighboring seats and bears on both backrests.
                x = (edge - panel, edge + panel)
            }
            try builder.box(.chairArms, .trim, x: x, y: (pharmacyInches(20), pharmacyInches(22)), z: (-halfD + pharmacyInches(2), halfD - pharmacyInches(4)))
        }
    }

    /// A check-in kiosk: a freestanding plinth or a wall plate, a housing, a touch screen, and one arm and pad per cuff.
    static func addKiosk(_ input: RoomPharmacyStandardInput, to builder: inout RoomPharmacyPartBuilder) throws {
        let halfW = input.width / 2
        let halfD = input.depth / 2
        let height = input.height
        let wallMounted = input.choice("mounting") == "wall-mount"
        let bodyBottom = wallMounted ? pharmacyInches(10) : pharmacyInches(4)
        if wallMounted {
            // The plate spans the last inch of depth, so its inner face meets the housing back.
            try builder.box(
                .kioskHousing,
                .trim,
                x: (-halfW + pharmacyInches(2), halfW - pharmacyInches(2)),
                y: (pharmacyInches(10), height - pharmacyInches(6)),
                z: (halfD - pharmacyInches(1), halfD)
            )
        } else {
            try builder.box(
                .kioskHousing,
                .trim,
                x: (-halfW + pharmacyInches(3), halfW - pharmacyInches(3)),
                y: (0, pharmacyInches(4)),
                z: (-halfD + pharmacyInches(3), halfD - pharmacyInches(3))
            )
        }
        try builder.box(.kioskHousing, .housing, x: (-halfW, halfW), y: (bodyBottom, height - pharmacyInches(4)), z: (-halfD, halfD - pharmacyInches(1)))
        // The screen stops at the cuff column, so no cuff arm passes through it, and it sits on the housing front.
        try builder.box(
            .touchScreen,
            .screen,
            x: (-halfW + pharmacyInches(3), halfW - pharmacyInches(9)),
            y: (height - pharmacyInches(32), height - pharmacyInches(14)),
            z: (-halfD - pharmacyInches(0.5), -halfD)
        )
        for cuff in 0..<input.count("bpCuffCount") {
            let level = pharmacyInches(24) + Double(cuff) * pharmacyInches(9)
            try builder.box(
                .bpCuffArm,
                .trim,
                x: (halfW - pharmacyInches(9), halfW - pharmacyInches(3)),
                y: (level, level + pharmacyInches(1.5)),
                z: (-halfD - pharmacyInches(4), -halfD)
            )
            try builder.box(
                .bpCuffArm,
                .trim,
                x: (halfW - pharmacyInches(9), halfW - pharmacyInches(6)),
                y: (level - pharmacyInches(3), level + pharmacyInches(4.5)),
                z: (-halfD - pharmacyInches(6), -halfD - pharmacyInches(4))
            )
        }
    }

    /// A beverage or vaccine cooler: a five-walled body, one glass door per door count, handles, and interior shelves.
    static func addCooler(_ input: RoomPharmacyStandardInput, to builder: inout RoomPharmacyPartBuilder) throws {
        let halfW = input.width / 2
        let halfD = input.depth / 2
        let height = input.height
        let wall = panel
        try builder.box(.coolerBody, .body, x: (-halfW, halfW), y: (0, wall), z: (-halfD + wall, halfD))
        try builder.box(.coolerBody, .body, x: (-halfW, halfW), y: (height - wall, height), z: (-halfD + wall, halfD))
        try builder.box(.coolerBody, .body, x: (-halfW, -halfW + wall), y: (wall, height - wall), z: (-halfD + wall, halfD))
        try builder.box(.coolerBody, .body, x: (halfW - wall, halfW), y: (wall, height - wall), z: (-halfD + wall, halfD))
        try builder.box(.coolerBody, .body, x: (-halfW + wall, halfW - wall), y: (wall, height - wall), z: (halfD - wall, halfD))
        for y in pharmacyLevels(count: input.count("shelfCount"), from: pharmacyInches(6), to: height - pharmacyInches(10)) {
            try builder.box(.interiorShelves, .interior, x: (-halfW + wall, halfW - wall), y: (y, y + thin), z: (-halfD + wall, halfD - wall))
        }
        let handleLength = input.choice("handleStyle") == "recessed" ? pharmacyInches(16) : pharmacyInches(30)
        for leaf in input.doorLayout.leaves {
            try builder.box(.glassDoors, .glass, x: (leaf.minX, leaf.maxX), y: (0, height), z: (-halfD, -halfD + wall))
            // Each handle stands between 2.25 and 3 inches inboard of its door's free edge.
            let near = leaf.inboardX(pharmacyInches(3))
            let far = leaf.inboardX(pharmacyInches(2.25))
            try builder.box(
                .doorHandles,
                .handle,
                x: (min(near, far), max(near, far)),
                y: (pharmacyInches(30), pharmacyInches(30) + handleLength),
                z: (-halfD - pharmacyInches(1.5), -halfD)
            )
        }
    }

    /// A consultation booth: back and side partitions, a front with a 36-inch clear entrance (half-enclosed) or a
    /// 36-by-80-inch door with one leaf (full-height), privacy glazing beside the entrance or above the door, a desk on
    /// the back wall, and a seat pair for each seat count. The seats start behind a 12-inch throat that stays clear,
    /// and the desk starts behind the seats with a 6-inch knee gap.
    static func addConsultation(_ input: RoomPharmacyStandardInput, to builder: inout RoomPharmacyPartBuilder) throws {
        let halfW = input.width / 2
        let halfD = input.depth / 2
        let height = input.height
        let fullHeight = input.choice("enclosure") == "full-height"
        let seats = input.count("seatCount")
        let entrance = pharmacyInches(18)
        let door = pharmacyInches(80)
        let leafGap = pharmacyInches(0.25)
        let glazeBottom = fullHeight ? door : min(pharmacyInches(36), height - pharmacyInches(12))
        let frontFace = (-halfD, -halfD + panel)

        try builder.box(.partitionPanels, .panel, x: (-halfW, halfW), y: (0, height), z: (halfD - panel, halfD))
        try builder.box(.partitionPanels, .panel, x: (-halfW, -halfW + panel), y: (0, height), z: (-halfD, halfD))
        try builder.box(.partitionPanels, .panel, x: (halfW - panel, halfW), y: (0, height), z: (-halfD, halfD))
        try builder.box(.partitionPanels, .panel, x: (-halfW + panel, -entrance), y: (0, glazeBottom), z: frontFace)
        try builder.box(.partitionPanels, .panel, x: (entrance, halfW - panel), y: (0, glazeBottom), z: frontFace)
        if fullHeight {
            // The single leaf hangs in the aperture, clear of both jambs, the head, and the floor.
            try builder.box(
                .partitionPanels,
                .panel,
                x: (-entrance + leafGap, entrance - leafGap),
                y: (leafGap, door - leafGap),
                z: frontFace
            )
            try builder.box(
                .frostedGlassScreen,
                .glass,
                x: (-halfW + panel, halfW - panel),
                y: (door, height),
                z: (-halfD, -halfD + glassThickness)
            )
        } else {
            // Glazing sits above each jamb, beside the entrance, and never crosses it.
            try builder.box(
                .frostedGlassScreen,
                .glass,
                x: (-halfW + panel, -entrance),
                y: (glazeBottom, height),
                z: (-halfD, -halfD + glassThickness)
            )
            try builder.box(
                .frostedGlassScreen,
                .glass,
                x: (entrance, halfW - panel),
                y: (glazeBottom, height),
                z: (-halfD, -halfD + glassThickness)
            )
        }

        let seatFront = -halfD + pharmacyInches(12)
        let seatRear = seatFront + pharmacyInches(16)
        let deskX = (-halfW + pharmacyInches(12), halfW - pharmacyInches(12))
        let deskZ = (max(halfD - pharmacyInches(22), seatRear + pharmacyInches(6)), halfD - pharmacyInches(2))
        try builder.box(.consultationDesk, .counterTop, x: deskX, y: (pharmacyInches(28.5), pharmacyInches(30)), z: deskZ)
        try builder.box(.consultationDesk, .frame, x: (deskX.0, deskX.0 + panel), y: (0, pharmacyInches(28.5)), z: deskZ)
        try builder.box(.consultationDesk, .frame, x: (deskX.1 - panel, deskX.1), y: (0, pharmacyInches(28.5)), z: deskZ)

        for seat in 0..<seats {
            let center = -halfW + input.width * (Double(seat) + 0.5) / Double(seats)
            let left = center - pharmacyInches(12)
            let right = center + pharmacyInches(12)
            try builder.box(.seatingPair, .frame, x: (left, right), y: (pharmacyInches(16), pharmacyInches(18)), z: (seatFront, seatRear))
            try builder.box(.seatingPair, .frame, x: (left, right), y: (pharmacyInches(18), pharmacyInches(34)), z: (seatFront, seatFront + pharmacyInches(2)))
            for legX in [left + pharmacyInches(1.5), right - pharmacyInches(1.5)] {
                for legZ in [seatFront + thin, seatRear - thin] {
                    try builder.box(.seatingPair, .frame, x: (legX - thin, legX + thin), y: (0, pharmacyInches(16)), z: (legZ - thin, legZ + thin))
                }
            }
        }
    }

    /// A will-call rack: a carcass, a shelf at every row boundary (a floor under each row and a crown over the top
    /// row), vertical dividers between columns, and open bays. Each bay's numeral stands on its floor and reads 1
    /// through N from the top left. Hanging rails and the pickup ledge project from the front, flush with the carcass
    /// face, and are carried by both side frames.
    static func addWillCall(_ input: RoomPharmacyStandardInput, to builder: inout RoomPharmacyPartBuilder) throws {
        let halfW = input.width / 2
        let halfD = input.depth / 2
        let height = input.height
        let rows = input.count("cubbyRows")
        let columns = max(1, pharmacyNearestCount(input.width / pharmacyInches(12)))
        let innerLeft = -halfW + panel
        let innerRight = halfW - panel
        let columnWidth = (innerRight - innerLeft) / Double(columns)
        let areaBottom = pharmacyInches(10)
        let rowHeight = (height - pharmacyInches(20)) / Double(rows)
        let backFace = halfD - thin

        try builder.box(.numberedCubbies, .frame, x: (-halfW, -halfW + panel), y: (0, height), z: (-halfD, halfD))
        try builder.box(.numberedCubbies, .frame, x: (halfW - panel, halfW), y: (0, height), z: (-halfD, halfD))
        try builder.box(.numberedCubbies, .frame, x: (-halfW, halfW), y: (height - panel, height), z: (-halfD, halfD))
        try builder.box(.numberedCubbies, .frame, x: (-halfW, halfW), y: (0, panel), z: (-halfD, halfD))
        try builder.box(.numberedCubbies, .frame, x: (-halfW, halfW), y: (0, height), z: (halfD - thin, halfD))
        for boundary in 0...rows {
            let y = areaBottom + Double(boundary) * rowHeight
            try builder.box(
                .numberedCubbies,
                .interior,
                x: (innerLeft, innerRight),
                y: (y - thin / 2, y + thin / 2),
                z: (-halfD, backFace)
            )
        }
        for row in 0..<rows {
            let bottom = areaBottom + Double(row) * rowHeight + thin / 2
            let top = areaBottom + Double(row + 1) * rowHeight - thin / 2
            for column in 1..<columns {
                let x = innerLeft + Double(column) * columnWidth
                try builder.box(
                    .numberedCubbies,
                    .frame,
                    x: (x - thin / 2, x + thin / 2),
                    y: (bottom, top),
                    z: (-halfD, backFace)
                )
            }
        }

        // One merged numeral per bay, built in reading order so the first numeral is the top-left bay.
        let pixel = pharmacyInches(0.35)
        let gap = pharmacyInches(0.15)
        let advance = pharmacyInches(1.65)
        let numeralDepth = pharmacyInches(0.25)
        let inset = pharmacyInches(0.5)
        for topRow in 0..<rows {
            let row = rows - 1 - topRow
            let floorTop = areaBottom + Double(row) * rowHeight + thin / 2
            for column in 0..<columns {
                let number = topRow * columns + column + 1
                let left = innerLeft + Double(column) * columnWidth + inset
                var pixels: [(lo: SIMD3<Double>, hi: SIMD3<Double>)] = []
                for (digitIndex, character) in String(number).enumerated() {
                    guard let digit = character.wholeNumberValue else { continue }
                    let origin = left + Double(digitIndex) * advance
                    for (rowIndex, pattern) in numeralGlyphs[digit].enumerated() {
                        for (columnIndex, mark) in pattern.enumerated() where mark == "#" {
                            let x = origin + Double(columnIndex) * (pixel + gap)
                            let y = floorTop + Double(4 - rowIndex) * (pixel + gap)
                            pixels.append((
                                lo: SIMD3(x, y, -halfD + inset),
                                hi: SIMD3(x + pixel, y + pixel, -halfD + inset + numeralDepth)
                            ))
                        }
                    }
                }
                try builder.merged(.numberedCubbies, .trim, boxes: pixels)
            }
        }

        for rail in 0..<input.count("hangingBagRailCount") {
            let y = height - pharmacyInches(8) - Double(rail) * pharmacyInches(5)
            try builder.box(
                .hangingBagRails,
                .trim,
                x: (-halfW, halfW),
                y: (y, y + thin),
                z: (-halfD - thin, -halfD)
            )
        }
        try builder.box(
            .pickupLedge,
            .trim,
            x: (-halfW, halfW),
            y: (pharmacyInches(30), pharmacyInches(31.5)),
            z: (-halfD - pharmacyInches(3), -halfD)
        )
    }
}
