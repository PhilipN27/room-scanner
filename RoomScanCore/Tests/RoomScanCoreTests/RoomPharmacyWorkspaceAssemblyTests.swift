import Foundation
import XCTest
@testable import RoomScanCore

/// Workstation, drug-bay, compounding, and sink assemblies (VAL-MESH-011, VAL-MESH-012). Every check
/// measures generated mesh positions, so a flat tabletop, a plain shelf, or a painted rectangle fails.
final class RoomPharmacyWorkspaceAssemblyTests: XCTestCase {
    typealias Support = RoomPharmacyAssemblyTestSupport

    private func inch(_ value: Double) throws -> Double {
        try Support.inch(value)
    }

    private func benchTop(_ parts: [RoomPharmacyAssemblyPart]) throws -> Support.Envelope {
        try XCTUnwrap(Support.envelope(Support.select(parts, component: .verificationBench, slot: .counterTop).map(\.mesh)))
    }

    // MARK: VAL-MESH-011 workstation

    func testWorkstationBenchIsExactlyThirtySixInchesHighAtItsDeclaredWidthAndDepth() throws {
        let bench = try benchTop(try Support.parts(.rxWorkstation))
        XCTAssertEqual(bench.hi.y, try inch(36), accuracy: Support.tolerance, "bench top height")
        XCTAssertEqual(bench.size.x, try inch(84), accuracy: Support.tolerance, "bench width")
        XCTAssertEqual(bench.size.z, try inch(30), accuracy: Support.tolerance, "bench depth")
    }

    func testWorkstationBenchFollowsItsVariantWidthAndDepth() throws {
        let parts = try Support.parts(.rxWorkstation, variant: try Support.standard(.rxWorkstation, width: 120, depth: 36))
        let bench = try benchTop(parts)
        XCTAssertEqual(bench.size.x, try inch(120), accuracy: Support.tolerance)
        XCTAssertEqual(bench.size.z, try inch(36), accuracy: Support.tolerance)
        XCTAssertEqual(bench.hi.y, try inch(36), accuracy: Support.tolerance)
    }

    func testWorkstationHasDualMonitorArmsWithScreensStandingAboveTheBench() throws {
        let parts = try Support.parts(.rxWorkstation)
        let bench = try benchTop(parts)
        let screens = Support.select(parts, component: .monitorArms, slot: .interior).map(\.mesh)
        XCTAssertEqual(screens.count, 2, "one screen per monitor arm")
        XCTAssertEqual(Support.select(parts, component: .monitorArms, slot: .trim).count, 4, "a post and a boom per arm")
        let centers = try screens.map { try XCTUnwrap(Support.envelope([$0])) }.map { ($0.lo.x + $0.hi.x) / 2 }.sorted()
        XCTAssertEqual(centers[1] - centers[0], try inch(42), accuracy: Support.tolerance, "monitors sit a quarter width either side of center")
        for screen in screens {
            let envelope = try XCTUnwrap(Support.envelope([screen]))
            XCTAssertGreaterThanOrEqual(envelope.lo.y, bench.hi.y - Support.tolerance, "a screen rises above the bench")
        }
    }

    func testWorkstationHasCountingTraysLabelShelfAndSharpsPulloutOnTheDeclaredSides() throws {
        let parts = try Support.parts(.rxWorkstation)
        XCTAssertEqual(Support.select(parts, component: .countingTray, slot: .interior).count, 1)
        let twoTrays = try Support.parts(
            .rxWorkstation,
            variant: try Support.standard(.rxWorkstation, options: ["countingTrayCount": .count(2)])
        )
        XCTAssertEqual(Support.select(twoTrays, component: .countingTray, slot: .interior).count, 2)

        let left = try XCTUnwrap(Support.envelope(Support.select(parts, component: .labelPrinterShelf, slot: .trim).map(\.mesh)))
        XCTAssertEqual(left.lo.x, try inch(-42), accuracy: Support.tolerance, "label shelf sits on the left end by default")
        XCTAssertEqual(left.hi.x, try inch(-28), accuracy: Support.tolerance)
        let rightParts = try Support.parts(
            .rxWorkstation,
            variant: try Support.standard(.rxWorkstation, options: ["labelPrinterSide": .choice("right")])
        )
        let right = try XCTUnwrap(Support.envelope(Support.select(rightParts, component: .labelPrinterShelf, slot: .trim).map(\.mesh)))
        XCTAssertEqual(right.lo.x, try inch(28), accuracy: Support.tolerance, "label shelf follows the right side option")
        XCTAssertEqual(right.hi.x, try inch(42), accuracy: Support.tolerance)
        XCTAssertGreaterThan(left.lo.y, try inch(36), "the printer shelf sits above the bench")

        let bench = try benchTop(parts)
        let benchThickness = try inch(1.5)
        let sharps = try XCTUnwrap(Support.envelope(Support.select(parts, component: .sharpsPullout, slot: .frame).map(\.mesh)))
        XCTAssertLessThanOrEqual(sharps.hi.y, bench.hi.y - benchThickness + Support.tolerance, "the pullout hangs under the bench top")
        XCTAssertGreaterThan(sharps.lo.y, 0, "the pullout stands clear of the floor")
    }

    // MARK: VAL-MESH-011 drug bay

    func testDrugBayIsExactlyEightyFourInchesHighAndSixteenToEighteenInchesDeep() throws {
        let standard = try XCTUnwrap(Support.envelope(try Support.parts(.rxDrugBay).map(\.mesh)))
        XCTAssertEqual(standard.hi.y, try inch(84), accuracy: Support.tolerance, "drug bay height")
        XCTAssertEqual(standard.size.z, try inch(16), accuracy: Support.tolerance, "drug bay depth at the minimum")
        XCTAssertEqual(standard.size.x, try inch(36), accuracy: Support.tolerance)

        let deep = try XCTUnwrap(Support.envelope(
            try Support.parts(.rxDrugBay, variant: try Support.standard(.rxDrugBay, width: 48, depth: 18)).map(\.mesh)
        ))
        XCTAssertEqual(deep.hi.y, try inch(84), accuracy: Support.tolerance, "height stays exact at the maximum depth")
        XCTAssertEqual(deep.size.z, try inch(18), accuracy: Support.tolerance, "drug bay depth at the maximum")
        XCTAssertEqual(deep.size.x, try inch(48), accuracy: Support.tolerance)
    }

    func testDrugBayShelvesStepForwardAsTheyDescendAndHaveAStepLip() throws {
        let parts = try Support.parts(.rxDrugBay)
        let shelves = Support.select(parts, component: .steppedShelves, slot: .shelf).map(\.mesh)
        XCTAssertEqual(shelves.count, 3, "stepCount default is three")
        let envelopes = try shelves.map { try XCTUnwrap(Support.envelope([$0])) }.sorted { $0.lo.y < $1.lo.y }
        let expectedLevels = try [14.0, 37.0, 60.0].map { try inch($0) }
        for (envelope, level) in zip(envelopes, expectedLevels) {
            XCTAssertEqual(envelope.lo.y, level, accuracy: Support.tolerance, "shelf bottom")
        }
        for (lower, upper) in zip(envelopes, envelopes.dropFirst()) {
            XCTAssertLessThan(lower.lo.z, upper.lo.z - Support.tolerance, "each higher shelf steps back from the lower one")
        }
        for shelf in shelves {
            XCTAssertGreaterThanOrEqual(Support.levelCount(shelf), 3, "a stepped lip, not a plain box")
        }
    }

    func testDrugBayStepCountFollowsTheOption() throws {
        let four = try Support.parts(.rxDrugBay, variant: try Support.standard(.rxDrugBay, options: ["stepCount": .count(4)]))
        XCTAssertEqual(Support.select(four, component: .steppedShelves, slot: .shelf).count, 4)
    }

    func testDrugBayDividersLeanForwardOnEveryShelfAndFollowTheSpacing() throws {
        let parts = try Support.parts(.rxDrugBay)
        let dividers = Support.select(parts, component: .angledBottleDividers, slot: .divider).map(\.mesh)
        // A 33-inch interior at 9-inch spacing holds four compartments, so three dividers on each of three shelves.
        XCTAssertEqual(dividers.count, 3 * 3)
        for divider in dividers {
            let envelope = try XCTUnwrap(Support.envelope([divider]))
            let frontTop = try XCTUnwrap(topHeight(divider, atZ: envelope.lo.z))
            let rearTop = try XCTUnwrap(topHeight(divider, atZ: envelope.hi.z))
            XCTAssertEqual(rearTop - frontTop, try inch(4), accuracy: Support.tolerance, "the divider rises 4 inches toward the back")
        }

        let narrow = try Support.parts(
            .rxDrugBay,
            variant: try Support.standard(.rxDrugBay, options: ["dividerSpacing": .choice("narrow")])
        )
        // A 33-inch interior at 6-inch spacing rounds to six compartments, so five dividers on each shelf.
        XCTAssertEqual(Support.select(narrow, component: .angledBottleDividers, slot: .divider).count, 5 * 3)
    }

    // MARK: VAL-MESH-012 compounding

    func testCompoundingHoodEnclosureSitsOnADistinctChemicalWorktop() throws {
        let parts = try Support.parts(.rxCompounding)
        let worktop = try XCTUnwrap(Support.envelope(Support.select(parts, component: .chemResistantTop, slot: .counterTop).map(\.mesh)))
        XCTAssertEqual(worktop.hi.y, try inch(36), accuracy: Support.tolerance, "worktop height")
        let hood = try XCTUnwrap(Support.envelope(Support.meshes(parts, .powderHood)))
        XCTAssertEqual(hood.lo.y, worktop.hi.y, accuracy: Support.tolerance, "the hood stands on the worktop")
        XCTAssertEqual(hood.hi.y, try inch(58), accuracy: Support.tolerance, "the hood top is 22 inches above the worktop")
        XCTAssertEqual(Set(parts.filter { $0.component == .powderHood }.map(\.materialSlot)), [.hood])
        XCTAssertEqual(Set(parts.filter { $0.component == .chemResistantTop }.map(\.materialSlot)), [.counterTop])
        XCTAssertFalse(Support.overlaps(hood, worktop), "hood and worktop share a face, not a volume")
    }

    func testHoodSashesFollowTheSashCount() throws {
        let sashHeight = try inch(44)
        let one = try Support.parts(.rxCompounding)
        let sashes = Support.meshes(one, .powderHood).filter { abs(Support.minY($0) - sashHeight) < Support.tolerance }
        XCTAssertEqual(sashes.count, 1)
        let two = try Support.parts(.rxCompounding, variant: try Support.standard(.rxCompounding, options: ["hoodSashCount": .count(2)]))
        let twoSashes = Support.meshes(two, .powderHood).filter { abs(Support.minY($0) - sashHeight) < Support.tolerance }
        XCTAssertEqual(twoSashes.count, 2)
    }

    func testCompoundingFaucetAndEyeWashStandOnTheWorktop() throws {
        let parts = try Support.parts(.rxCompounding)
        let faucet = Support.select(parts, component: .gooseneckFaucet, slot: .hardware).map(\.mesh)
        XCTAssertEqual(faucet.count, 8, "post, arc, and spout segments")
        let faucetEnvelope = try XCTUnwrap(Support.envelope(faucet))
        XCTAssertGreaterThan(faucetEnvelope.lo.y, try inch(36) - Support.tolerance, "the faucet rises from the worktop")
        let eyeWash = try XCTUnwrap(Support.envelope(Support.select(parts, component: .eyeWashIndicator, slot: .hardware).map(\.mesh)))
        XCTAssertEqual(eyeWash.lo.y, try inch(36), accuracy: Support.tolerance, "eye-wash post stands on the worktop")
        XCTAssertEqual(eyeWash.hi.y, try inch(46.5), accuracy: Support.tolerance, "eye-wash head top")
    }

    // MARK: VAL-MESH-012 sink

    func testSinkBowlsAreRecessedOpeningsInTheDeckOnEitherDrainboardSide() throws {
        let cases: [(side: String, bowls: [Double], solid: Double)] = [
            ("right", [-18, 6], -27),
            ("left", [-6, 18], 27),
        ]
        for testCase in cases {
            let parts = try Support.parts(
                .rxSink,
                variant: try Support.standard(.rxSink, options: ["drainboardSide": .choice(testCase.side)])
            )
            let top = try inch(36)
            let deckBottom = try inch(34.5)
            let deck = Support.select(parts, component: .sinkBenchTop, slot: .counterTop).map(\.mesh)
            for center in testCase.bowls {
                XCTAssertFalse(
                    Support.capCovers(deck, x: try inch(center), z: 0, height: top),
                    "\(testCase.side): bowl opening at \(center) inches has no deck top"
                )
                XCTAssertFalse(
                    Support.capCovers(deck, x: try inch(center), z: 0, height: deckBottom),
                    "\(testCase.side): bowl opening at \(center) inches cuts the deck underside"
                )
            }
            XCTAssertTrue(
                Support.capCovers(deck, x: try inch(testCase.solid), z: 0, height: top),
                "\(testCase.side): solid deck beside the bowls"
            )

            let bowls = Support.select(parts, component: .doubleBowlSink, slot: .bowl).map(\.mesh)
            XCTAssertEqual(bowls.count, 4, "a rim and a floor for each of two bowls")
            let basin = try XCTUnwrap(Support.envelope(bowls))
            XCTAssertEqual(basin.lo.y, try inch(30), accuracy: Support.tolerance, "basin floor sits 6 inches below the deck top")
            XCTAssertEqual(basin.hi.y, deckBottom, accuracy: Support.tolerance, "basin rims meet the deck underside")
        }
    }

    func testSinkSpoutArcsOverTheFirstBowlAndEyeWashRisesFromTheDeck() throws {
        let parts = try Support.parts(.rxSink)
        let faucet = Support.select(parts, component: .gooseneckFaucet, slot: .hardware).map(\.mesh)
        XCTAssertEqual(faucet.count, 8, "post, arc, and spout segments")
        // The spout is the last segment: it drops from the arc to 6 inches below the arc's end.
        let spout = try XCTUnwrap(faucet.last).positions.min { $0.y < $1.y }
        let lowest = try XCTUnwrap(spout)
        XCTAssertEqual(lowest.x, try inch(-18), accuracy: try inch(1), "spout sits over the first bowl")
        XCTAssertLessThan(abs(lowest.z), try inch(7), "spout sits within the bowl depth")
        XCTAssertGreaterThan(lowest.y, try inch(36), "spout clears the deck")

        let eyeWash = try XCTUnwrap(Support.envelope(Support.select(parts, component: .eyeWashIndicator, slot: .hardware).map(\.mesh)))
        XCTAssertEqual(eyeWash.lo.y, try inch(36), accuracy: Support.tolerance, "eye-wash post stands on the deck")
        XCTAssertEqual(eyeWash.hi.y, try inch(46.5), accuracy: Support.tolerance, "eye-wash head top")
    }

    // MARK: Simplified-geometry controls

    func testSimplifiedGeometryControlsCannotSatisfyTheWorkspaceInventories() throws {
        let tabletop = try Support.genericBox(.verificationBench, .counterTop)
        XCTAssertFalse(Support.inventoryFailures(.rxWorkstation, [tabletop]).isEmpty, "a flat tabletop")

        let shelf = try Support.genericBox(.steppedShelves, .shelf)
        XCTAssertFalse(Support.inventoryFailures(.rxDrugBay, [shelf]).isEmpty, "an ordinary rectangular shelf")
        XCTAssertEqual(Support.levelCount(shelf.mesh), 2, "a box has two height levels, a stepped shelf has more")

        let basin = try Support.genericBox(.doubleBowlSink, .bowl)
        XCTAssertFalse(Support.inventoryFailures(.rxSink, [basin]).isEmpty, "a painted rectangle in place of the bowls")

        let hood = try Support.genericBox(.powderHood, .hood)
        XCTAssertFalse(Support.inventoryFailures(.rxCompounding, [hood]).isEmpty, "a box in place of the hood enclosure")
    }

    func testWholeCountHelpersAbsorbBinaryErrorAtExactMultiplesAndHalves() {
        XCTAssertEqual(pharmacyNearestCount(3.67), 4)
        XCTAssertEqual(pharmacyNearestCount(5.5), 6, "a halfway ratio rounds up")
        XCTAssertEqual(pharmacyNearestCount(33 * pharmacyInches(1) / (6 * pharmacyInches(1))), 6, "exact 5.5 inches after meter conversion")
        XCTAssertEqual(pharmacyFloorCount(3.67), 3)
        XCTAssertEqual(pharmacyFloorCount(36 * pharmacyInches(1) / (9 * pharmacyInches(1))), 4, "an exact multiple keeps its whole count")
    }

    /// The greatest height of the vertices on the plane `z`, which reads a profile's slope at one end.
    private func topHeight(_ mesh: RoomNeutralMesh, atZ z: Double) -> Double? {
        mesh.positions.filter { abs($0.z - z) < Support.tolerance }.map(\.y).max()
    }
}
