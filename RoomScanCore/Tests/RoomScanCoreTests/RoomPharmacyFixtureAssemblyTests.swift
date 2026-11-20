import Foundation
import XCTest
@testable import RoomScanCore

/// Retail and waiting assemblies (VAL-MESH-008, VAL-MESH-009), plus the catalog-wide inventory,
/// determinism, and generic-box controls that every family must pass.
final class RoomPharmacyFixtureAssemblyTests: XCTestCase {
    typealias Support = RoomPharmacyAssemblyTestSupport
    typealias Component = RoomPharmacySignatureComponent

    // MARK: Catalog-wide inventory

    func testEveryCatalogIDGeneratesItsDeclaredComponentsAndSlotsAsClosedSolids() throws {
        for id in RoomPharmacyFixtureID.allCases {
            let parts = try Support.parts(id)
            XCTAssertEqual(Support.inventoryFailures(id, parts), [], id.rawValue)
            let names = parts.map(\.mesh.name)
            XCTAssertEqual(Set(names).count, names.count, "\(id.rawValue) mesh names are unique")
        }
    }

    func testGenericBoxControlFailsEveryCatalogInventory() throws {
        for id in RoomPharmacyFixtureID.allCases {
            let entry = RoomPharmacyFixtureCatalog.entry(for: id)
            let control = try Support.genericBox(entry.signatureComponents[0], entry.materialSlots[0])
            XCTAssertFalse(Support.inventoryFailures(id, [control]).isEmpty, id.rawValue)
        }
    }

    func testDefaultAssembliesHaveDistinctSignatureDigests() throws {
        var owners: [String: RoomPharmacyFixtureID] = [:]
        for id in RoomPharmacyFixtureID.allCases {
            let digest = Support.digest(try Support.parts(id))
            XCTAssertNil(owners[digest], "\(id.rawValue) aliases \(owners[digest]?.rawValue ?? "")")
            owners[digest] = id
        }
        XCTAssertEqual(owners.count, RoomPharmacyFixtureID.allCases.count)
    }

    func testAssembliesAreDeterministicAcrossFreshGeneration() throws {
        for id in RoomPharmacyFixtureID.allCases {
            let first = Support.digest(try Support.parts(id))
            let second = Support.digest(try Support.parts(id))
            XCTAssertEqual(first, second, id.rawValue)
        }
    }

    // MARK: VAL-MESH-008 gondola, endcap, shelving, POS

    func testGondolaDoubleMeasuresItsEnvelopeExactlyAcrossSupportedVariants() throws {
        for width in [36.0, 48.0] {
            for depth in [36.0, 48.0] {
                for height in [54.0, 60.0, 72.0] {
                    let variant = try Support.standard(.gondolaDouble, width: width, depth: depth, height: height)
                    let parts = try Support.parts(.gondolaDouble, variant: variant)
                    let size = try XCTUnwrap(Support.envelope(parts.map(\.mesh))).size
                    let label = "\(width)x\(depth)x\(height)"
                    XCTAssertEqual(size.x, try Support.inch(width), accuracy: Support.tolerance, label)
                    XCTAssertEqual(size.z, try Support.inch(depth), accuracy: Support.tolerance, label)
                    XCTAssertEqual(size.y, try Support.inch(height), accuracy: Support.tolerance, label)
                }
            }
        }
    }

    func testGondolaDoubleHasFourAngledShelvesOnEachFaceWithPriceRails() throws {
        let parts = try Support.parts(.gondolaDouble)
        let shelves = Support.meshes(parts, .adjustableShelves)
        XCTAssertEqual(shelves.count, 8, "four shelves on each of two faces")
        XCTAssertEqual(Set(shelves.map(Support.minY)).count, 4, "four distinct shelf levels")
        for shelf in shelves {
            XCTAssertGreaterThanOrEqual(Support.levelCount(shelf), 3, "angled shelves slope; a box has two levels")
        }
        XCTAssertEqual(Support.meshes(parts, .priceRails).count, 8, "one price rail per shelf edge")
        XCTAssertEqual(Support.meshes(parts, .uprightPosts).count, 4)
        XCTAssertEqual(Support.meshes(parts, .baseDeck).count, 1)
    }

    func testGondolaShelfStyleAndShelfCountFollowOptions() throws {
        let variant = try Support.standard(
            .gondolaDouble,
            options: ["shelfStyle": .choice("flat"), "shelfCount": .count(2)]
        )
        let shelves = Support.meshes(try Support.parts(.gondolaDouble, variant: variant), .adjustableShelves)
        XCTAssertEqual(shelves.count, 4, "two shelves on each of two faces")
        XCTAssertEqual(Set(shelves.map(Support.minY)).count, 2)
        for shelf in shelves {
            XCTAssertEqual(Support.levelCount(shelf), 2, "flat shelves are boxes")
        }
    }

    func testGondolaProductAndPriceRailFlagsControlTheirComponents() throws {
        let off = try Support.standard(
            .gondolaDouble,
            options: ["productProxies": .flag(false), "priceRail": .flag(false)]
        )
        let disabled = try Support.parts(.gondolaDouble, variant: off)
        XCTAssertTrue(Support.meshes(disabled, .productProxies).isEmpty)
        XCTAssertTrue(Support.meshes(disabled, .priceRails).isEmpty)
        let enabled = try Support.parts(.gondolaDouble)
        XCTAssertGreaterThanOrEqual(Support.meshes(enabled, .productProxies).count, 8)
    }

    func testEndcapConnectorMatchesTheGondolaRunFaceExactly() throws {
        let run = try XCTUnwrap(Support.envelope(try Support.parts(.gondolaDouble).map(\.mesh)))
        let endcap = try Support.parts(.gondolaEndcap)
        let connector = try XCTUnwrap(Support.envelope(endcap, .runConnector))
        XCTAssertEqual(connector.size.z, run.size.z, accuracy: Support.tolerance, "run depth")
        XCTAssertEqual(connector.size.y, run.size.y, accuracy: Support.tolerance, "run height")
        XCTAssertEqual(connector.lo.y, 0, accuracy: Support.tolerance, "connector sits on the floor")
    }

    func testShelvingWallHasTallBaysAndCanopyHeaderAtFullHeight() throws {
        for shelfCount in [4, 8] {
            let variant = try Support.standard(
                .shelvingWall,
                options: ["shelfCount": .count(shelfCount), "productProxies": .flag(false)]
            )
            let parts = try Support.parts(.shelvingWall, variant: variant)
            XCTAssertEqual(Support.meshes(parts, .bayShelves).count, shelfCount)
        }
        let parts = try Support.parts(.shelvingWall)
        let height = try Support.inch(84)
        let size = try XCTUnwrap(Support.envelope(parts.map(\.mesh))).size
        XCTAssertEqual(size.y, height, accuracy: Support.tolerance)
        let canopy = try XCTUnwrap(Support.envelope(parts, .canopyHeader))
        XCTAssertEqual(canopy.hi.y, height, accuracy: Support.tolerance)
        XCTAssertEqual(Support.meshes(parts, .bayUprights).count, 4)
        XCTAssertEqual(Support.meshes(parts, .backerPanel).count, 1)
        XCTAssertGreaterThan(Support.meshes(parts, .bayShelves).count, 6, "default proxies sit on the shelves")
    }

    func testPointOfSaleHasRegisterBagWellImpulseRackAndTerminalMount() throws {
        let parts = try Support.parts(.counterPOS)
        let stand = try XCTUnwrap(Support.envelope(parts, .registerStand))
        XCTAssertEqual(stand.hi.y, try Support.inch(36), accuracy: Support.tolerance, "counter height")
        XCTAssertEqual(Support.meshes(parts, .bagWell).count, 5, "one open bin: a floor and four rims")
        XCTAssertFalse(Support.meshes(parts, .impulseRack).isEmpty)
        let mount = try XCTUnwrap(Support.envelope(parts, .paymentTerminalMount))
        XCTAssertGreaterThan(mount.lo.x, 0, "right terminal side sits on +x")

        let left = try Support.parts(
            .counterPOS,
            variant: try Support.standard(.counterPOS, options: ["terminalSide": .choice("left"), "bagWellCount": .count(2)])
        )
        XCTAssertLessThan(try XCTUnwrap(Support.envelope(left, .paymentTerminalMount)).hi.x, 0)
        XCTAssertEqual(Support.meshes(left, .bagWell).count, 10, "two open bins of five parts each")
    }

    // MARK: VAL-MESH-009 waiting, kiosk, cooler

    func testWaitingSeatingHasTandemShellsBackrestsArmsAndLegsForEverySeat() throws {
        for seats in [2, 3, 4] {
            let width = max(48.0, 24.0 * Double(seats))
            let variant = try Support.standard(.waitingSeating, width: width, options: ["seatCount": .count(seats)])
            let parts = try Support.parts(.waitingSeating, variant: variant)
            XCTAssertEqual(Support.meshes(parts, .tandemSeatShells).count, seats, "seats \(seats)")
            XCTAssertEqual(Support.meshes(parts, .backrests).count, seats)
            XCTAssertEqual(Support.meshes(parts, .chairArms).count, seats + 1)
            XCTAssertGreaterThanOrEqual(Support.meshes(parts, .chairLegs).count, 4 * seats)
            let size = try XCTUnwrap(Support.envelope(parts.map(\.mesh))).size
            XCTAssertEqual(size.x, try Support.inch(width), accuracy: Support.tolerance)
        }
    }

    func testKioskHasHousingScreenCuffArmsAndMountingSpecificBase() throws {
        for count in [1, 2] {
            let parts = try Support.parts(
                .kioskBP,
                variant: try Support.standard(.kioskBP, options: ["bpCuffCount": .count(count)])
            )
            XCTAssertEqual(Support.meshes(parts, .touchScreen).count, 1)
            XCTAssertEqual(Support.meshes(parts, .bpCuffArm).count, 2 * count, "arm and pad per cuff")
        }
        let freestanding = try Support.parts(.kioskBP)
        XCTAssertTrue(freestanding.contains {
            $0.component == .kioskHousing && $0.materialSlot == .trim && Support.minY($0.mesh) == 0
        }, "freestanding kiosks have a floor plinth")
        let wall = try Support.parts(
            .kioskBP,
            variant: try Support.standard(.kioskBP, options: ["mounting": .choice("wall-mount")])
        )
        XCTAssertFalse(wall.contains {
            $0.component == .kioskHousing && $0.materialSlot == .trim && Support.minY($0.mesh) == 0
        }, "wall-mount kiosks have a back plate instead of a plinth")
    }

    func testWaitingCoolerHasDistinctBodyDoorHandleAndInteriorShelves() throws {
        let parts = try Support.parts(.waitingCooler)
        XCTAssertEqual(Support.meshes(parts, .coolerBody).count, 5, "five walls around an open front")
        XCTAssertEqual(Support.select(parts, component: .glassDoors, slot: .glass).count, 1)
        XCTAssertEqual(Support.meshes(parts, .doorHandles).count, 1)
        XCTAssertEqual(Support.meshes(parts, .interiorShelves).count, 3)
        XCTAssertNotEqual(
            Support.envelope(parts, .glassDoors),
            Support.envelope(parts, .coolerBody),
            "the door is separate from the body"
        )
    }

    func testWaitingCoolerDoorAndShelfCountsFollowOptions() throws {
        let parts = try Support.parts(
            .waitingCooler,
            variant: try Support.standard(.waitingCooler, options: ["doorCount": .count(2), "shelfCount": .count(4)])
        )
        XCTAssertEqual(Support.meshes(parts, .glassDoors).count, 2)
        XCTAssertEqual(Support.meshes(parts, .doorHandles).count, 2)
        XCTAssertEqual(Support.meshes(parts, .interiorShelves).count, 4)
    }
}
