import Foundation

/// Waiting, wellness, consultation, and will-call families (VAL-MESH-009, VAL-MESH-010).
enum RoomPharmacyWaitingAssemblies {
    private static let thin = pharmacyInches(0.75)
    private static let panel = pharmacyInches(1.5)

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
                x = (edge - thin, edge + thin)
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
            try builder.box(
                .kioskHousing,
                .trim,
                x: (-halfW + pharmacyInches(2), halfW - pharmacyInches(2)),
                y: (pharmacyInches(10), height - pharmacyInches(6)),
                z: (halfD - thin, halfD)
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
        try builder.box(
            .touchScreen,
            .screen,
            x: (-halfW + pharmacyInches(3), halfW - pharmacyInches(3)),
            y: (height - pharmacyInches(32), height - pharmacyInches(14)),
            z: (-halfD - pharmacyInches(0.5), -halfD + pharmacyInches(0.25))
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
        let doors = input.count("doorCount")
        let doorWidth = input.width / Double(doors)
        let handleLength = input.choice("handleStyle") == "recessed" ? pharmacyInches(16) : pharmacyInches(30)
        for door in 0..<doors {
            let left = -halfW + Double(door) * doorWidth
            let right = left + doorWidth
            try builder.box(.glassDoors, .glass, x: (left, right), y: (0, height), z: (-halfD, -halfD + wall))
            try builder.box(
                .doorHandles,
                .handle,
                x: (right - pharmacyInches(3), right - pharmacyInches(2.25)),
                y: (pharmacyInches(30), pharmacyInches(30) + handleLength),
                z: (-halfD - pharmacyInches(1.5), -halfD)
            )
        }
    }

    /// A consultation booth: back and side partitions, a front band with glazing above it (or full-height glazing),
    /// a desk on the back wall, and a seat pair for each seat count.
    static func addConsultation(_ input: RoomPharmacyStandardInput, to builder: inout RoomPharmacyPartBuilder) throws {
        let halfW = input.width / 2
        let halfD = input.depth / 2
        let height = input.height
        let fullHeight = input.choice("enclosure") == "full-height"
        let seats = input.count("seatCount")

        try builder.box(.partitionPanels, .panel, x: (-halfW, halfW), y: (0, height), z: (halfD - panel, halfD))
        try builder.box(.partitionPanels, .panel, x: (-halfW, -halfW + panel), y: (0, height), z: (-halfD, halfD))
        try builder.box(.partitionPanels, .panel, x: (halfW - panel, halfW), y: (0, height), z: (-halfD, halfD))
        if !fullHeight {
            try builder.box(.partitionPanels, .panel, x: (-halfW + panel, halfW - panel), y: (0, pharmacyInches(36)), z: (-halfD, -halfD + panel))
        }
        let glazeBottom = fullHeight ? 0 : min(pharmacyInches(36), height - pharmacyInches(12))
        try builder.box(
            .frostedGlassScreen,
            .glass,
            x: (-halfW + panel, halfW - panel),
            y: (glazeBottom, height),
            z: (-halfD, -halfD + pharmacyInches(0.25))
        )

        let deskX = (-halfW + pharmacyInches(12), halfW - pharmacyInches(12))
        let deskZ = (halfD - pharmacyInches(24), halfD - pharmacyInches(2))
        try builder.box(.consultationDesk, .counterTop, x: deskX, y: (pharmacyInches(28.5), pharmacyInches(30)), z: deskZ)
        try builder.box(.consultationDesk, .frame, x: (deskX.0, deskX.0 + panel), y: (0, pharmacyInches(28.5)), z: deskZ)
        try builder.box(.consultationDesk, .frame, x: (deskX.1 - panel, deskX.1), y: (0, pharmacyInches(28.5)), z: deskZ)

        for seat in 0..<seats {
            let center = -halfW + input.width * (Double(seat) + 0.5) / Double(seats)
            let left = center - pharmacyInches(12)
            let right = center + pharmacyInches(12)
            let front = -halfD + pharmacyInches(10)
            let rear = -halfD + pharmacyInches(30)
            try builder.box(.seatingPair, .frame, x: (left, right), y: (pharmacyInches(16), pharmacyInches(18)), z: (front, rear))
            try builder.box(.seatingPair, .frame, x: (left, right), y: (pharmacyInches(18), pharmacyInches(34)), z: (front, front + pharmacyInches(2)))
            for legX in [left + pharmacyInches(1.5), right - pharmacyInches(1.5)] {
                for legZ in [front + thin, rear - thin] {
                    try builder.box(.seatingPair, .frame, x: (legX - thin, legX + thin), y: (0, pharmacyInches(16)), z: (legZ - thin, legZ + thin))
                }
            }
        }
    }

    /// A will-call rack: a carcass, a grid of numbered bins (one per row and 12-inch column), hanging bag rails
    /// that project from the front, and a pickup ledge.
    static func addWillCall(_ input: RoomPharmacyStandardInput, to builder: inout RoomPharmacyPartBuilder) throws {
        let halfW = input.width / 2
        let halfD = input.depth / 2
        let height = input.height
        let rows = input.count("cubbyRows")
        let columns = max(1, pharmacyNearestCount(input.width / pharmacyInches(12)))
        let innerWidth = input.width - 2 * panel
        let columnWidth = innerWidth / Double(columns)
        let areaBottom = pharmacyInches(10)
        let rowHeight = (height - pharmacyInches(20)) / Double(rows)

        try builder.box(.numberedCubbies, .frame, x: (-halfW, -halfW + panel), y: (0, height), z: (-halfD, halfD))
        try builder.box(.numberedCubbies, .frame, x: (halfW - panel, halfW), y: (0, height), z: (-halfD, halfD))
        try builder.box(.numberedCubbies, .frame, x: (-halfW, halfW), y: (height - panel, height), z: (-halfD, halfD))
        try builder.box(.numberedCubbies, .frame, x: (-halfW, halfW), y: (0, panel), z: (-halfD, halfD))
        try builder.box(.numberedCubbies, .frame, x: (-halfW, halfW), y: (0, height), z: (halfD - thin, halfD))
        for row in 1..<rows {
            let y = areaBottom + Double(row) * rowHeight
            try builder.box(.numberedCubbies, .frame, x: (-halfW + panel, halfW - panel), y: (y - thin / 2, y + thin / 2), z: (-halfD, halfD - thin))
        }
        for row in 0..<rows {
            for column in 0..<columns {
                let left = -halfW + panel + Double(column) * columnWidth
                let bottom = areaBottom + Double(row) * rowHeight
                try builder.box(
                    .numberedCubbies,
                    .interior,
                    x: (left + pharmacyInches(1), left + columnWidth - pharmacyInches(1)),
                    y: (bottom + pharmacyInches(1.5), bottom + rowHeight - pharmacyInches(1.5)),
                    z: (-halfD + pharmacyInches(1.5), halfD - pharmacyInches(1.5))
                )
            }
        }
        for rail in 0..<input.count("hangingBagRailCount") {
            let y = height - pharmacyInches(8) - Double(rail) * pharmacyInches(5)
            try builder.box(
                .hangingBagRails,
                .trim,
                x: (-halfW + panel, halfW - panel),
                y: (y, y + thin),
                z: (-halfD - pharmacyInches(3), -halfD - pharmacyInches(2.25))
            )
        }
        try builder.box(
            .pickupLedge,
            .trim,
            x: (-halfW + panel, halfW - panel),
            y: (pharmacyInches(30), pharmacyInches(31.5)),
            z: (-halfD - pharmacyInches(3), -halfD)
        )
    }
}
