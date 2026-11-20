import Foundation

/// The 14 approved pharmacy fixture groups from the ArchViz specification, section 4.
public enum RoomPharmacyFixtureGroup: String, CaseIterable, Codable, Sendable, Equatable {
    case doubleSidedGondola = "double-sided-gondola"
    case endcap = "endcap"
    case wallShelving = "wall-shelving"
    case pointOfSale = "point-of-sale"
    case waitingKiosk = "waiting-kiosk"
    case rxCounter = "rx-counter"
    case consultation = "consultation"
    case willCall = "will-call"
    case pharmacistWorkstation = "pharmacist-workstation"
    case drugBay = "drug-bay"
    case compoundingSink = "compounding-sink"
    case coldStorage = "cold-storage"
    case safe = "safe"
    case signage = "signage"
}

/// The 18 stable fixture identifiers. Raw values are persisted identities and never change.
/// Lookup is exact: cased, padded, decorated, or unknown strings have no case.
public enum RoomPharmacyFixtureID: String, CaseIterable, Codable, Sendable, Hashable {
    case gondolaDouble = "pharmacy.gondola.double"
    case gondolaEndcap = "pharmacy.gondola.endcap"
    case shelvingWall = "pharmacy.shelving.wall"
    case counterPOS = "pharmacy.counter.pos"
    case waitingSeating = "pharmacy.waiting.seating"
    case kioskBP = "pharmacy.kiosk.bp"
    case waitingCooler = "pharmacy.waiting.cooler"
    case rxCounter = "pharmacy.rx.counter"
    case rxConsultation = "pharmacy.rx.consultation"
    case rxWillCall = "pharmacy.rx.willcall"
    case rxWorkstation = "pharmacy.rx.workstation"
    case rxDrugBay = "pharmacy.rx.drugbay"
    case rxCompounding = "pharmacy.rx.compounding"
    case rxSink = "pharmacy.rx.sink"
    case rxRefrigerator = "pharmacy.rx.refrigerator"
    case rxFreezer = "pharmacy.rx.freezer"
    case rxSafe = "pharmacy.rx.safe"
    case signageBulkhead = "pharmacy.signage.bulkhead"

    /// The approved group that owns this identifier.
    public var group: RoomPharmacyFixtureGroup {
        switch self {
        case .gondolaDouble: return .doubleSidedGondola
        case .gondolaEndcap: return .endcap
        case .shelvingWall: return .wallShelving
        case .counterPOS: return .pointOfSale
        case .waitingSeating, .kioskBP, .waitingCooler: return .waitingKiosk
        case .rxCounter: return .rxCounter
        case .rxConsultation: return .consultation
        case .rxWillCall: return .willCall
        case .rxWorkstation: return .pharmacistWorkstation
        case .rxDrugBay: return .drugBay
        case .rxCompounding, .rxSink: return .compoundingSink
        case .rxRefrigerator, .rxFreezer: return .coldStorage
        case .rxSafe: return .safe
        case .signageBulkhead: return .signage
        }
    }
}

/// A material slot that every placed fixture of a family assigns exactly once.
public enum RoomPharmacyMaterialSlot: String, CaseIterable, Codable, Sendable, Hashable {
    case frame, deck, backer, shelf, priceRail, productProxy, endPanel, promoPanel, canopy, body
    case counterTop, accessibleTop, interior, glass, panel, hardware, trim, upholstery, seatFrame
    case screen, housing, door, handle, bowl, hood, divider, steel, faceplate, letter, lightPanel
    /// The emissive LED glow of a refrigerator. It is bound apart from the shelves and the temperature display.
    case ledGlow
    /// The emissive task light strip of a compounding hood. It is bound apart from the hood enclosure.
    case taskLight
}

/// A named assembly component that a family generates. Each family lists at least three.
public enum RoomPharmacySignatureComponent: String, CaseIterable, Codable, Sendable, Hashable {
    case baseDeck, uprightPosts, backer, adjustableShelves, priceRails, productProxies
    case endPanel, promoPanel, runConnector, endcapShelves
    case bayUprights, bayShelves, canopyHeader, backerPanel
    case registerStand, bagWell, impulseRack, paymentTerminalMount
    case tandemSeatShells, backrests, chairArms, chairLegs
    case kioskHousing, touchScreen, bpCuffArm
    case coolerBody, glassDoors, doorHandles, interiorShelves
    case transactionTop, accessibleSection, privacyDivider, underCounterStorage
    case partitionPanels, frostedGlassScreen, consultationDesk, seatingPair
    case numberedCubbies, hangingBagRails, pickupLedge
    case verificationBench, monitorArms, countingTray, labelPrinterShelf, sharpsPullout
    case steppedShelves, angledBottleDividers, drugBayUprights
    case powderHood, chemResistantTop, gooseneckFaucet, eyeWashIndicator
    case doubleBowlSink, sinkBenchTop
    case glassDoorCabinet, interiorLEDGlow, digitalTempHeader
    case solidDoorCabinet, drawerSlides
    case steelBody, safeDoors, combinationDial, lockBolts
    case channelLetters, backlitFaceplate, bulkheadBox, mountingBracket
    case taskLightStrip
}

/// One approved catalog entry: its identity, display name, signature assembly, material slots,
/// and default variant. Standard families also carry their parameter contract.
public struct RoomPharmacyFixtureCatalogEntry: Sendable, Equatable {
    public let id: RoomPharmacyFixtureID
    public let group: RoomPharmacyFixtureGroup
    public let displayName: String
    public let signatureComponents: [RoomPharmacySignatureComponent]
    public let materialSlots: [RoomPharmacyMaterialSlot]
    public let defaultVariant: RoomPharmacyFixtureVariant
    /// The dimensional and option contract for standard families. Nil for the Rx counter.
    let standardRules: RoomPharmacyStandardRules?

    init(
        id: RoomPharmacyFixtureID,
        displayName: String,
        signatureComponents: [RoomPharmacySignatureComponent],
        materialSlots: [RoomPharmacyMaterialSlot],
        defaultVariant: RoomPharmacyFixtureVariant,
        standardRules: RoomPharmacyStandardRules?
    ) {
        self.id = id
        self.group = id.group
        self.displayName = displayName
        self.signatureComponents = signatureComponents
        self.materialSlots = materialSlots
        self.defaultVariant = defaultVariant
        self.standardRules = standardRules
    }
}

/// The approved pharmacy catalog. Entries appear in the approved identifier order.
public enum RoomPharmacyFixtureCatalog {
    public static let entries: [RoomPharmacyFixtureCatalogEntry] = RoomPharmacyFixtureID.allCases.map { makeEntry($0) }

    /// The entry for `id`. Every identifier has exactly one entry, which the catalog tests enforce.
    public static func entry(for id: RoomPharmacyFixtureID) -> RoomPharmacyFixtureCatalogEntry {
        guard let entry = entries.first(where: { $0.id == id }) else {
            preconditionFailure("The pharmacy catalog omits \(id.rawValue)")
        }
        return entry
    }

    /// The catalog default variant for `id`. It always validates for that identifier.
    public static func defaultVariant(for id: RoomPharmacyFixtureID) -> RoomPharmacyFixtureVariant {
        entry(for: id).defaultVariant
    }

    private struct Definition {
        let displayName: String
        let signatureComponents: [RoomPharmacySignatureComponent]
        let materialSlots: [RoomPharmacyMaterialSlot]
        let defaultVariant: RoomPharmacyFixtureVariant
        let standardRules: RoomPharmacyStandardRules?
    }

    private static func makeEntry(_ id: RoomPharmacyFixtureID) -> RoomPharmacyFixtureCatalogEntry {
        let definition = definition(for: id)
        return RoomPharmacyFixtureCatalogEntry(
            id: id,
            displayName: definition.displayName,
            signatureComponents: definition.signatureComponents,
            materialSlots: definition.materialSlots,
            defaultVariant: definition.defaultVariant,
            standardRules: definition.standardRules
        )
    }

    /// A standard family whose default variant comes from its own rules.
    private static func standard(
        _ displayName: String,
        components: [RoomPharmacySignatureComponent],
        slots: [RoomPharmacyMaterialSlot],
        width: RoomPharmacyDimension,
        depth: RoomPharmacyDimension,
        height: RoomPharmacyDimension,
        options: [RoomPharmacyOptionSpec]
    ) -> Definition {
        let rules = RoomPharmacyStandardRules(width: width, depth: depth, height: height, options: options)
        let defaults = RoomPharmacyStandardVariant(
            widthMeters: RoomPharmacyConstant.meters(inches: width.defaultInches),
            depthMeters: RoomPharmacyConstant.meters(inches: depth.defaultInches),
            heightMeters: RoomPharmacyConstant.meters(inches: height.defaultInches),
            options: Dictionary(uniqueKeysWithValues: options.map { ($0.key, $0.defaultValue) })
        )
        return Definition(
            displayName: displayName,
            signatureComponents: components,
            materialSlots: slots,
            defaultVariant: .standard(defaults),
            standardRules: rules
        )
    }

    private static func definition(for id: RoomPharmacyFixtureID) -> Definition {
        switch id {
        case .gondolaDouble:
            return standard(
                "Double-Sided OTC Gondola",
                components: [.baseDeck, .uprightPosts, .backer, .adjustableShelves, .priceRails, .productProxies],
                slots: [.frame, .deck, .backer, .shelf, .priceRail, .productProxy],
                width: .exact([36, 48], default: 48),
                depth: .within(36...48, default: 36),
                height: .exact([54, 60, 72], default: 72),
                options: [
                    .choice("backer", ["pegboard", "slatwall"], default: "pegboard"),
                    .count("shelfCount", 1...4, default: 4),
                    .choice("shelfStyle", ["angled", "flat"], default: "angled"),
                    .flag("priceRail", default: true),
                    .flag("productProxies", default: true),
                ]
            )
        case .gondolaEndcap:
            return standard(
                "Gondola Endcap",
                components: [.endPanel, .promoPanel, .runConnector, .endcapShelves, .backer, .productProxies],
                slots: [.frame, .endPanel, .promoPanel, .shelf, .priceRail, .backer, .productProxy],
                width: .exact([36, 48], default: 36),
                depth: .within(36...48, default: 36),
                height: .exact([54, 60, 72], default: 72),
                options: [
                    .choice("backer", ["pegboard", "slatwall"], default: "slatwall"),
                    .count("shelfCount", 1...3, default: 2),
                    .flag("priceRail", default: true),
                    .flag("productProxies", default: true),
                ]
            )
        case .shelvingWall:
            return standard(
                "Perimeter Wall Shelving",
                components: [.bayUprights, .bayShelves, .canopyHeader, .backerPanel],
                slots: [.frame, .shelf, .canopy, .backer],
                width: .exact([36, 48], default: 36),
                depth: .within(12...24, default: 12),
                height: .within(72...84, default: 84),
                options: [
                    .count("shelfCount", 4...8, default: 6),
                    .flag("productProxies", default: true),
                ]
            )
        case .counterPOS:
            return standard(
                "Retail POS Checkout Island",
                components: [.registerStand, .bagWell, .impulseRack, .paymentTerminalMount],
                slots: [.body, .counterTop, .interior, .trim],
                width: .within(36...96, default: 48),
                depth: .within(24...36, default: 30),
                height: .exact([36, 42], default: 36),
                options: [
                    .choice("terminalSide", ["left", "right"], default: "right"),
                    .count("bagWellCount", 1...2, default: 1),
                ]
            )
        case .waitingSeating:
            return standard(
                "Patient Waiting Tandem Seating",
                components: [.tandemSeatShells, .backrests, .chairArms, .chairLegs],
                slots: [.upholstery, .seatFrame, .trim],
                width: .within(48...96, default: 48),
                depth: .within(24...30, default: 24),
                height: .within(30...36, default: 32),
                options: [
                    .count("seatCount", 2...4, default: 2),
                ]
            )
        case .kioskBP:
            return standard(
                "Blood-Pressure Check-In Kiosk",
                components: [.kioskHousing, .touchScreen, .bpCuffArm],
                slots: [.housing, .screen, .trim],
                width: .within(24...36, default: 30),
                depth: .within(18...24, default: 22),
                height: .within(60...72, default: 66),
                options: [
                    .choice("mounting", ["freestanding", "wall-mount"], default: "freestanding"),
                    .count("bpCuffCount", 1...2, default: 1),
                ]
            )
        case .waitingCooler:
            return standard(
                "Waiting Area Beverage and Vaccine Cooler",
                components: [.coolerBody, .glassDoors, .doorHandles, .interiorShelves],
                slots: [.body, .glass, .handle, .interior],
                width: .within(24...36, default: 30),
                depth: .within(18...30, default: 24),
                height: .within(60...72, default: 66),
                options: [
                    .choice("contents", ["beverage", "vaccine"], default: "beverage"),
                    .count("doorCount", 1...2, default: 1),
                    .count("shelfCount", 2...4, default: 3),
                    .choice("handleStyle", ["pull-bar", "recessed"], default: "pull-bar"),
                ]
            )
        case .rxCounter:
            return Definition(
                displayName: "Accessible Rx Drop-Off Counter",
                signatureComponents: [.transactionTop, .accessibleSection, .privacyDivider, .underCounterStorage],
                materialSlots: [.frame, .counterTop, .accessibleTop, .glass, .interior],
                defaultVariant: .rxCounter(RoomPharmacyRxCounterVariant.catalogDefault),
                standardRules: nil
            )
        case .rxConsultation:
            return standard(
                "HIPAA Private Consultation Booth",
                components: [.partitionPanels, .frostedGlassScreen, .consultationDesk, .seatingPair],
                slots: [.frame, .glass, .panel, .counterTop],
                width: .within(60...120, default: 96),
                depth: .within(48...96, default: 72),
                height: .within(36...96, default: 72),
                options: [
                    .choice("enclosure", ["half-enclosed", "full-height"], default: "half-enclosed"),
                    .count("seatCount", 1...2, default: 2),
                ]
            )
        case .rxWillCall:
            return standard(
                "Will-Call Prescription Bin Rack",
                components: [.numberedCubbies, .hangingBagRails, .pickupLedge],
                slots: [.frame, .interior, .trim],
                width: .within(48...144, default: 96),
                depth: .within(12...24, default: 18),
                height: .within(60...84, default: 72),
                options: [
                    .count("cubbyRows", 2...6, default: 4),
                    .count("hangingBagRailCount", 1...3, default: 2),
                ]
            )
        case .rxWorkstation:
            return standard(
                "Pharmacist Verification Island",
                components: [.verificationBench, .monitorArms, .countingTray, .labelPrinterShelf, .sharpsPullout],
                slots: [.counterTop, .frame, .interior, .trim],
                width: .within(60...120, default: 84),
                depth: .within(24...36, default: 30),
                height: .exact([36], default: 36),
                options: [
                    .choice("labelPrinterSide", ["left", "right"], default: "left"),
                    .count("countingTrayCount", 1...2, default: 1),
                ]
            )
        case .rxDrugBay:
            return standard(
                "Stepped Fast-Mover Drug Bay",
                components: [.steppedShelves, .angledBottleDividers, .drugBayUprights],
                slots: [.frame, .shelf, .divider],
                width: .exact([36, 48], default: 36),
                depth: .within(16...18, default: 16),
                height: .exact([84], default: 84),
                options: [
                    .count("stepCount", 2...4, default: 3),
                    .choice("dividerSpacing", ["narrow", "standard"], default: "standard"),
                ]
            )
        case .rxCompounding:
            return standard(
                "Non-Sterile Compounding Station",
                components: [.powderHood, .taskLightStrip, .chemResistantTop, .gooseneckFaucet, .eyeWashIndicator],
                slots: [.counterTop, .hood, .hardware, .taskLight],
                width: .within(36...72, default: 48),
                depth: .within(24...30, default: 27),
                height: .exact([36], default: 36),
                options: [
                    .count("hoodSashCount", 1...2, default: 1),
                ]
            )
        case .rxSink:
            return standard(
                "Stainless Steel Double-Bowl Sink Bench",
                components: [.doubleBowlSink, .sinkBenchTop, .gooseneckFaucet, .eyeWashIndicator],
                slots: [.bowl, .counterTop, .hardware],
                width: .within(48...96, default: 60),
                depth: .within(21...30, default: 24),
                height: .exact([36], default: 36),
                options: [
                    .count("bowlCount", 2...2, default: 2),
                    .choice("drainboardSide", ["left", "right"], default: "right"),
                ]
            )
        case .rxRefrigerator:
            return standard(
                "Glass-Door Vaccine and Insulin Refrigerator",
                components: [.glassDoorCabinet, .interiorLEDGlow, .digitalTempHeader],
                slots: [.body, .glass, .interior, .handle, .ledGlow],
                width: .within(24...36, default: 30),
                depth: .within(24...30, default: 27),
                height: .within(72...84, default: 78),
                options: [
                    .count("doorCount", 1...2, default: 1),
                    .count("shelfCount", 3...5, default: 4),
                ]
            )
        case .rxFreezer:
            return standard(
                "Under-Counter Medical Freezer",
                components: [.solidDoorCabinet, .digitalTempHeader, .drawerSlides],
                slots: [.body, .door, .handle],
                width: .within(24...36, default: 30),
                depth: .within(24...30, default: 24),
                height: .within(30...34, default: 34),
                options: [
                    .count("doorCount", 1...2, default: 1),
                    .count("shelfCount", 2...4, default: 3),
                ]
            )
        case .rxSafe:
            return standard(
                "DEA Schedule II Narcotics Safe",
                components: [.steelBody, .safeDoors, .combinationDial, .lockBolts],
                slots: [.steel, .door, .hardware],
                width: .within(18...36, default: 24),
                depth: .within(18...30, default: 24),
                height: .within(24...66, default: 60),
                options: [
                    .count("doorCount", 1...2, default: 1),
                    .choice("mounting", ["floor", "under-counter"], default: "floor"),
                ]
            )
        case .signageBulkhead:
            return standard(
                "Backlit Bulkhead Pharmacy Signage",
                components: [.channelLetters, .backlitFaceplate, .bulkheadBox, .mountingBracket],
                slots: [.faceplate, .letter, .trim, .lightPanel],
                width: .within(12...144, default: 72),
                depth: .within(3...12, default: 4),
                height: .within(12...36, default: 18),
                options: [
                    .choice(
                        "signText",
                        [
                            "PHARMACY", "PRESCRIPTION DROP-OFF", "PICK-UP", "CONSULTATION",
                            "IMMUNIZATIONS", "RESTROOM", "EXIT",
                        ],
                        default: "PHARMACY"
                    ),
                    .choice("illumination", ["backlit", "halo-lit"], default: "backlit"),
                    .choice("mounting", ["bulkhead", "wall-plaque"], default: "bulkhead"),
                ]
            )
        }
    }
}
