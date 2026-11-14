import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-017: the catalog exposes exactly the 14 approved groups and 18 stable identifiers.
/// The golden inventory below is written out by hand from the approved contract, not derived from
/// the catalog, so a renamed, missing, duplicate, or placeholder entry fails the comparison.
final class RoomPharmacyFixtureCatalogTests: XCTestCase {
    private typealias Support = RoomPharmacyFixtureTestSupport
    private typealias Catalog = RoomPharmacyFixtureCatalog

    private let goldenGroups: [RoomPharmacyFixtureGroup] = [
        .doubleSidedGondola, .endcap, .wallShelving, .pointOfSale, .waitingKiosk, .rxCounter,
        .consultation, .willCall, .pharmacistWorkstation, .drugBay, .compoundingSink, .coldStorage,
        .safe, .signage,
    ]

    private let goldenIDs = [
        "pharmacy.gondola.double",
        "pharmacy.gondola.endcap",
        "pharmacy.shelving.wall",
        "pharmacy.counter.pos",
        "pharmacy.waiting.seating",
        "pharmacy.kiosk.bp",
        "pharmacy.waiting.cooler",
        "pharmacy.rx.counter",
        "pharmacy.rx.consultation",
        "pharmacy.rx.willcall",
        "pharmacy.rx.workstation",
        "pharmacy.rx.drugbay",
        "pharmacy.rx.compounding",
        "pharmacy.rx.sink",
        "pharmacy.rx.refrigerator",
        "pharmacy.rx.freezer",
        "pharmacy.rx.safe",
        "pharmacy.signage.bulkhead",
    ]

    func testCatalogExposesExactlyTheFourteenApprovedGroups() {
        print("VAL_CORE_017_GROUPS \(RoomPharmacyFixtureGroup.allCases.map(\.rawValue))")
        XCTAssertEqual(RoomPharmacyFixtureGroup.allCases, goldenGroups)
        XCTAssertEqual(Set(Catalog.entries.map(\.group)), Set(goldenGroups))
        XCTAssertEqual(goldenGroups.count, 14)
    }

    func testCatalogExposesExactlyTheEighteenGoldenIdentifiersInOrder() {
        let identifiers = Catalog.entries.map { $0.id.rawValue }
        print("VAL_CORE_017_IDS \(identifiers)")
        XCTAssertEqual(identifiers, goldenIDs)
        XCTAssertEqual(RoomPharmacyFixtureID.allCases.map(\.rawValue), goldenIDs)
        XCTAssertEqual(Set(identifiers).count, 18, "No duplicate identifiers.")
    }

    func testEveryIdentifierBelongsToExactlyOneApprovedGroup() {
        let expectedCounts: [RoomPharmacyFixtureGroup: Int] = [
            .doubleSidedGondola: 1, .endcap: 1, .wallShelving: 1, .pointOfSale: 1, .waitingKiosk: 3,
            .rxCounter: 1, .consultation: 1, .willCall: 1, .pharmacistWorkstation: 1, .drugBay: 1,
            .compoundingSink: 2, .coldStorage: 2, .safe: 1, .signage: 1,
        ]
        var counts: [RoomPharmacyFixtureGroup: Int] = [:]
        for entry in Catalog.entries {
            counts[entry.group, default: 0] += 1
        }
        XCTAssertEqual(counts, expectedCounts)
        XCTAssertEqual(counts.values.reduce(0, +), 18)
    }

    func testWaitingCoolerHasItsOwnStableIdentityInsideTheWaitingKioskGroup() throws {
        let cooler = try XCTUnwrap(Catalog.entries.first { $0.id.rawValue == "pharmacy.waiting.cooler" })
        XCTAssertEqual(cooler.group, .waitingKiosk)
        XCTAssertEqual(RoomPharmacyFixtureID(rawValue: "pharmacy.waiting.cooler"), .waitingCooler)
        XCTAssertEqual(
            Catalog.entries.filter { $0.group == .waitingKiosk }.map(\.id),
            [.waitingSeating, .kioskBP, .waitingCooler]
        )
    }

    func testWaitingCoolerGeneratesItsOwnSignatureAndAliasesNoOtherEntry() throws {
        let cooler = Catalog.entry(for: .waitingCooler)
        XCTAssertTrue(cooler.signatureComponents.contains(.coolerBody))
        XCTAssertTrue(cooler.signatureComponents.contains(.glassDoors))
        XCTAssertTrue(cooler.signatureComponents.contains(.doorHandles))
        XCTAssertTrue(cooler.signatureComponents.contains(.interiorShelves))
        for other in Catalog.entries where other.id != .waitingCooler {
            XCTAssertNotEqual(other.signatureComponents, cooler.signatureComponents, other.id.rawValue)
            XCTAssertNotEqual(other.displayName, cooler.displayName, other.id.rawValue)
        }
    }

    func testNoEntryIsAPlaceholderAndEveryEntryDeclaresItsSignatureAndSlots() {
        for entry in Catalog.entries {
            let identifier = entry.id.rawValue
            let name = entry.displayName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            XCTAssertFalse(name.isEmpty, identifier)
            XCTAssertFalse(name.contains("placeholder"), identifier)
            XCTAssertFalse(name.contains("manual"), "Generic manual boxes are replaced by signature assemblies: \(identifier)")
            XCTAssertGreaterThanOrEqual(entry.signatureComponents.count, 3, identifier)
            XCTAssertEqual(Set(entry.signatureComponents).count, entry.signatureComponents.count, identifier)
            XCTAssertFalse(entry.materialSlots.isEmpty, identifier)
            XCTAssertEqual(Set(entry.materialSlots).count, entry.materialSlots.count, identifier)
        }
    }

    func testUnknownAndDecoratedIdentifiersFailClosed() throws {
        XCTAssertNil(RoomPharmacyFixtureID(rawValue: "pharmacy.counter.unknown"))
        XCTAssertNil(RoomPharmacyFixtureID(rawValue: "pharmacy.waiting.cooler "))
        XCTAssertNil(RoomPharmacyFixtureID(rawValue: "Pharmacy.Waiting.Cooler"))
        XCTAssertNil(RoomPharmacyFixtureID(rawValue: "pharmacy.waiting.cooler.v2"))
        XCTAssertThrowsError(try JSONDecoder().decode(RoomPharmacyFixtureID.self, from: Data("\"pharmacy.rx.generic\"".utf8)))
    }

    func testEveryDefaultVariantIsValidAndRoundTripsExactlyThroughAPlacedFixture() throws {
        for id in RoomPharmacyFixtureID.allCases {
            let placed = try Support.defaultPlaced(id)
            XCTAssertEqual(placed.fixtureID, id)
            let first = try Support.encodeJSON(placed)
            let decoded = try JSONDecoder().decode(RoomPlacedFixture.self, from: first)
            XCTAssertEqual(decoded, placed, id.rawValue)
            XCTAssertEqual(try Support.encodeJSON(decoded), first, "Repeated encoding is byte-identical: \(id.rawValue)")
        }
    }

    func testEveryEntryAssignsEveryCatalogMaterialSlotInTheDefaultPlacement() throws {
        for entry in Catalog.entries {
            let placed = try Support.defaultPlaced(entry.id)
            XCTAssertEqual(
                placed.materialAssignments.map(\.slot),
                entry.materialSlots.sorted { $0.rawValue < $1.rawValue },
                entry.id.rawValue
            )
        }
    }
}
