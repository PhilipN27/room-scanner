import Foundation
import XCTest
@testable import RoomScanCore

/// Footprint holes in slabs, ceilings, soffits, and chases share the scene-wide identifier
/// registry. Duplicate or cross-family hole identifiers fail as `duplicateIdentifier`, and
/// equal-identifier input fails the same way in every order.
final class RoomArchitecturalHoleIdentityTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures

    private enum HoleFamily: CaseIterable {
        case slab
        case ceiling
        case soffit
        case chase

        /// The scene document key that holds this family's elements.
        var collectionKey: String {
            switch self {
            case .slab: return "slabs"
            case .ceiling: return "ceilings"
            case .soffit: return "soffits"
            case .chase: return "chases"
            }
        }
    }

    /// One element of a family, with its footprint holes in the supplied order.
    private struct HoleElement {
        let family: HoleFamily
        let name: String
        let holes: [RoomArchitecturalFootprintHole]
    }

    // MARK: - Within-family duplicates

    func testDuplicateSlabHoleIdentifiersWithinFamilyFailClosed() throws {
        try expectWithinFamilyDuplicates(.slab)
    }

    func testDuplicateCeilingHoleIdentifiersWithinFamilyFailClosed() throws {
        try expectWithinFamilyDuplicates(.ceiling)
    }

    func testDuplicateSoffitHoleIdentifiersWithinFamilyFailClosed() throws {
        try expectWithinFamilyDuplicates(.soffit)
    }

    func testDuplicateChaseHoleIdentifiersWithinFamilyFailClosed() throws {
        try expectWithinFamilyDuplicates(.chase)
    }

    // MARK: - Cross-family and other-kind collisions

    func testEveryOrderedHoleFamilyPairSharingAnIdentifierFailsClosed() throws {
        for first in HoleFamily.allCases {
            for second in HoleFamily.allCases where second != first {
                let elements = try [
                    HoleElement(family: first, name: "\(first).element", holes: holes(["hole.shared"])),
                    HoleElement(family: second, name: "\(second).element", holes: holes(["hole.shared"]))
                ]
                expectSceneError(.duplicateIdentifier(identifier: "hole.shared")) {
                    try holeScene(elements)
                }
            }
        }
    }

    func testFootprintHoleIdentifiersCollideWithMaterialsNodesWallsAndColumns() throws {
        let nodes = try [Fixtures.node("node.a", 0, 0), Fixtures.node("node.b", 144, 0)]
        let wall = try Fixtures.wall("wall.shared", from: "node.a", to: "node.b")
        let column = RoomArchitecturalColumn(
            id: try Fixtures.identifier("column.shared"),
            section: .round(RoomArchitecturalRoundSection(diameterMeters: try Fixtures.inches(10))),
            center: try Fixtures.point(132, 108),
            baseElevationMeters: 0,
            heightMeters: try Fixtures.inches(108),
            materialID: try Fixtures.identifier(Fixtures.metalMaterial)
        )

        for family in HoleFamily.allCases {
            let name = "\(family).element"
            expectSceneError(.duplicateIdentifier(identifier: Fixtures.finishMaterial)) {
                try holeScene([HoleElement(family: family, name: name, holes: holes([Fixtures.finishMaterial]))])
            }
            expectSceneError(.duplicateIdentifier(identifier: "node.a")) {
                try holeScene(
                    [HoleElement(family: family, name: name, holes: holes(["node.a"]))],
                    floorNodes: nodes
                )
            }
            expectSceneError(.duplicateIdentifier(identifier: "wall.shared")) {
                try holeScene(
                    [HoleElement(family: family, name: name, holes: holes(["wall.shared"]))],
                    floorNodes: nodes,
                    walls: [wall]
                )
            }
            expectSceneError(.duplicateIdentifier(identifier: "column.shared")) {
                try holeScene(
                    [HoleElement(family: family, name: name, holes: holes(["column.shared"]))],
                    columns: [column]
                )
            }
        }
    }

    // MARK: - Equal-identifier input in either order

    func testEqualIdentifierHolesFailTheSameInEitherInputOrder() throws {
        let pair = try holes(["hole.same", "hole.same"])
        for family in HoleFamily.allCases {
            for ordered in [pair, Array(pair.reversed())] {
                expectSceneError(.duplicateIdentifier(identifier: "hole.same")) {
                    try holeScene([HoleElement(family: family, name: "\(family).element", holes: ordered)])
                }
            }
        }
    }

    func testMixedEqualAndDistinctHoleIdentifiersFailAsDuplicatesInEveryDecodedOrder() throws {
        let candidates = try holes(["hole.a", "hole.a", "hole.b"])
        let dictionaries = try candidates.map { try holeDictionary($0) }
        let base = try RoomArchitecturalSceneCodec.encode(
            holeScene([HoleElement(family: .ceiling, name: "ceiling.element", holes: [candidates[2]])])
        )
        let permutations = [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]

        for order in permutations {
            // In memory the footprint sorts its holes, so every order reaches the registry.
            let inMemory = order.map { candidates[$0] }
            expectSceneError(.duplicateIdentifier(identifier: "hole.a")) {
                try holeScene([HoleElement(family: .ceiling, name: "ceiling.element", holes: inMemory)])
            }

            // A decoded document with the same holes in this order must fail the same way.
            let mutated = try mutateDocument(base) { object in
                try editFirstFootprintHoles(&object, family: .ceiling) { list in
                    list = order.map { dictionaries[$0] }
                }
            }
            expectSceneError(.duplicateIdentifier(identifier: "hole.a")) {
                try RoomArchitecturalSceneCodec.decode(mutated)
            }
        }
    }

    func testDistinctReversedHoleDocumentStillFailsClosedAsUnsorted() throws {
        let distinct = try holes(["hole.a", "hole.b"])
        let base = try RoomArchitecturalSceneCodec.encode(
            holeScene([HoleElement(family: .soffit, name: "soffit.element", holes: distinct)])
        )
        let reversed = try mutateDocument(base) { object in
            try editFirstFootprintHoles(&object, family: .soffit) { list in
                list.reverse()
            }
        }
        expectSceneError(.unsortedCollection(path: "footprint.holes")) {
            try RoomArchitecturalSceneCodec.decode(reversed)
        }
    }

    func testDecodedDocumentsRejectEveryCrossFamilyHoleIdentifierCollision() throws {
        let elements = try HoleFamily.allCases.map { family in
            HoleElement(family: family, name: "\(family).element", holes: try holes(["hole.\(family)"]))
        }
        let base = try RoomArchitecturalSceneCodec.encode(holeScene(elements))

        for target in HoleFamily.allCases {
            for source in HoleFamily.allCases where source != target {
                let mutated = try mutateDocument(base) { object in
                    try editFirstFootprintHoles(&object, family: target) { list in
                        list[0]["id"] = "hole.\(source)"
                    }
                }
                expectSceneError(.duplicateIdentifier(identifier: "hole.\(source)")) {
                    try RoomArchitecturalSceneCodec.decode(mutated)
                }
            }
        }
    }

    // MARK: - Distinct identifiers are order-independent

    func testDistinctHoleIdentifiersAcrossAllFamiliesEncodeIdenticallyInEitherOrder() throws {
        let entries = try [
            HoleElement(family: .slab, name: "slab.a", holes: holes(["hole.slab.a1", "hole.slab.a2"])),
            HoleElement(family: .slab, name: "slab.b", holes: holes(["hole.slab.b1"])),
            HoleElement(family: .ceiling, name: "ceiling.a", holes: holes(["hole.ceiling.a1", "hole.ceiling.a2"])),
            HoleElement(family: .ceiling, name: "ceiling.b", holes: holes(["hole.ceiling.b1"])),
            HoleElement(family: .soffit, name: "soffit.a", holes: holes(["hole.soffit.a1", "hole.soffit.a2"])),
            HoleElement(family: .soffit, name: "soffit.b", holes: holes(["hole.soffit.b1"])),
            HoleElement(family: .chase, name: "chase.a", holes: holes(["hole.chase.a1", "hole.chase.a2"])),
            HoleElement(family: .chase, name: "chase.b", holes: holes(["hole.chase.b1"]))
        ]
        let reversedEntries = entries.reversed().map { element in
            HoleElement(family: element.family, name: element.name, holes: Array(element.holes.reversed()))
        }

        let forward = try holeScene(entries)
        let reversed = try holeScene(reversedEntries)
        let forwardBytes = try RoomArchitecturalSceneCodec.encode(forward)

        XCTAssertEqual(try RoomArchitecturalSceneCodec.encode(reversed), forwardBytes)
        XCTAssertEqual(
            try RoomArchitecturalSceneCodec.sha256(of: reversed),
            try RoomArchitecturalSceneCodec.sha256(of: forward)
        )

        let decoded = try RoomArchitecturalSceneCodec.decode(forwardBytes)
        XCTAssertEqual(decoded.slabs.map(\.id.rawValue), ["slab.a", "slab.b"])
        XCTAssertEqual(decoded.ceilings.map(\.id.rawValue), ["ceiling.a", "ceiling.b"])
        XCTAssertEqual(decoded.soffits.map(\.id.rawValue), ["soffit.a", "soffit.b"])
        XCTAssertEqual(decoded.chases.map(\.id.rawValue), ["chase.a", "chase.b"])
        XCTAssertEqual(decoded.ceilings[0].footprint.holes.map(\.id.rawValue), ["hole.ceiling.a1", "hole.ceiling.a2"])
        XCTAssertEqual(decoded.soffits[0].footprint.holes.map(\.id.rawValue), ["hole.soffit.a1", "hole.soffit.a2"])
        XCTAssertEqual(decoded.chases[0].footprint.holes.map(\.id.rawValue), ["hole.chase.a1", "hole.chase.a2"])
    }

    // MARK: - Helpers

    /// The same hole identifier in two elements of one family, and twice inside one element.
    private func expectWithinFamilyDuplicates(_ family: HoleFamily) throws {
        let across = try [
            HoleElement(family: family, name: "\(family).one", holes: holes(["hole.same"])),
            HoleElement(family: family, name: "\(family).two", holes: holes(["hole.same"]))
        ]
        expectSceneError(.duplicateIdentifier(identifier: "hole.same")) {
            try holeScene(across)
        }

        let within = try HoleElement(family: family, name: "\(family).one", holes: holes(["hole.same", "hole.same"]))
        expectSceneError(.duplicateIdentifier(identifier: "hole.same")) {
            try holeScene([within])
        }
    }

    /// Square one-foot holes in one row, one per identifier. Each identifier keeps its own position,
    /// so reversing the returned array reorders the input without moving any hole.
    private func holes(_ identifiers: [String]) throws -> [RoomArchitecturalFootprintHole] {
        try identifiers.enumerated().map { index, identifier in
            RoomArchitecturalFootprintHole(
                id: try Fixtures.identifier(identifier),
                kind: index.isMultiple(of: 2) ? .void : .obstruction,
                polygonCorners: try Fixtures.rectangle(
                    originX: 12 + 24 * Double(index),
                    originZ: 12,
                    widthInches: 12,
                    depthInches: 12
                )
            )
        }
    }

    /// A scene with one 12 by 10 foot outline per element and the supplied families. Standard
    /// materials are included, and every element uses the shared finish material.
    private func holeScene(
        _ elements: [HoleElement],
        floorNodes: [RoomArchitecturalFloorNode] = [],
        walls: [RoomArchitecturalWall] = [],
        columns: [RoomArchitecturalColumn] = []
    ) throws -> RoomArchitecturalScene {
        var slabs: [RoomArchitecturalSlab] = []
        var ceilings: [RoomArchitecturalCeiling] = []
        var soffits: [RoomArchitecturalSoffit] = []
        var chases: [RoomArchitecturalChase] = []

        for element in elements {
            let footprint = try RoomArchitecturalFootprint(
                polygonCorners: Fixtures.rectangle(widthInches: 144, depthInches: 120),
                holes: element.holes
            )
            let identifier = try Fixtures.identifier(element.name)
            let finish = try Fixtures.identifier(Fixtures.finishMaterial)
            switch element.family {
            case .slab:
                slabs.append(try Fixtures.slab(element.name, footprint: footprint))
            case .ceiling:
                ceilings.append(
                    RoomArchitecturalCeiling(
                        id: identifier,
                        variant: .flatDrywall,
                        footprint: footprint,
                        elevationMeters: try Fixtures.inches(108),
                        gridPitch: nil,
                        materialID: finish
                    )
                )
            case .soffit:
                soffits.append(
                    RoomArchitecturalSoffit(
                        id: identifier,
                        kind: .bulkhead,
                        footprint: footprint,
                        bottomElevationMeters: try Fixtures.inches(96),
                        topElevationMeters: try Fixtures.inches(108),
                        materialID: finish
                    )
                )
            case .chase:
                chases.append(
                    RoomArchitecturalChase(
                        id: identifier,
                        kind: .wetWall,
                        footprint: footprint,
                        baseElevationMeters: 0,
                        heightMeters: try Fixtures.inches(96),
                        materialID: finish
                    )
                )
            }
        }

        return try Fixtures.makeScene(
            floorNodes: floorNodes,
            walls: walls,
            slabs: slabs,
            ceilings: ceilings,
            soffits: soffits,
            columns: columns,
            chases: chases
        )
    }

    private func holeDictionary(_ hole: RoomArchitecturalFootprintHole) throws -> [String: Any] {
        let data = try JSONEncoder().encode(hole)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    /// Edits the footprint hole list of the first element in one family of a canonical document.
    private func editFirstFootprintHoles(
        _ object: inout [String: Any],
        family: HoleFamily,
        _ edit: (inout [[String: Any]]) throws -> Void
    ) throws {
        var elements = try XCTUnwrap(object[family.collectionKey] as? [[String: Any]])
        var footprint = try XCTUnwrap(elements[0]["footprint"] as? [String: Any])
        var list = try XCTUnwrap(footprint["holes"] as? [[String: Any]])
        try edit(&list)
        footprint["holes"] = list
        elements[0]["footprint"] = footprint
        object[family.collectionKey] = elements
    }
}
