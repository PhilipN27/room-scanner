import Foundation
import XCTest
@testable import RoomScanCore

final class RoomArchitecturalSceneTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures

    // MARK: - Round trips and deterministic bytes

    func testPharmacyBayRoundTripsEveryElementFamilyAndReencodesIdentically() throws {
        let scene = try Fixtures.pharmacyBay()
        let data = try RoomArchitecturalSceneCodec.encode(scene)
        let decoded = try RoomArchitecturalSceneCodec.decode(data)

        XCTAssertEqual(decoded, scene)
        XCTAssertEqual(try RoomArchitecturalSceneCodec.encode(decoded), data)
        XCTAssertEqual(decoded.schemaVersion, "roomscan-arch-scene-v1")
        XCTAssertEqual(decoded.coordinateSystem, .yUpRightHandedMeters)
        XCTAssertEqual(decoded.planning.disclaimer, RoomArchitecturalSceneSchema.planningDisclaimer)
        XCTAssertEqual(decoded.materials.count, 17, "seven bay finishes, nine canonical opening materials, and the grid")
        XCTAssertEqual(decoded.floorNodes.count, 6)
        XCTAssertEqual(decoded.walls.count, 7)
        XCTAssertEqual(decoded.wallOpenings.count, 5)
        XCTAssertEqual(decoded.slabs.count, 1)
        XCTAssertEqual(decoded.ceilings.count, 2)
        XCTAssertEqual(decoded.soffits.count, 1)
        XCTAssertEqual(decoded.columns.count, 2)
        XCTAssertEqual(decoded.chases.count, 1)
    }

    func testEmptySceneRoundTripsAsValidLegacyFreeAuthority() throws {
        let scene = try Fixtures.makeScene()
        let data = try RoomArchitecturalSceneCodec.encode(scene)
        XCTAssertEqual(try RoomArchitecturalSceneCodec.decode(data), scene)
    }

    func testRepeatedEncodesAreByteIdenticalAndDigestsAreStable() throws {
        let scene = try Fixtures.pharmacyBay()
        let first = try RoomArchitecturalSceneCodec.encode(scene)
        let second = try RoomArchitecturalSceneCodec.encode(scene)
        XCTAssertEqual(first, second)

        let digest = try RoomArchitecturalSceneCodec.sha256(of: scene)
        XCTAssertEqual(digest, RoomSHA256.hexDigest(of: first))
        XCTAssertEqual(digest.count, 64)

        let reencoded = try RoomArchitecturalSceneCodec.encode(RoomArchitecturalSceneCodec.decode(first))
        XCTAssertEqual(RoomSHA256.hexDigest(of: reencoded), digest)
    }

    func testMinimalSceneEncodesToGoldenCanonicalBytes() throws {
        let scene = try Fixtures.makeScene(
            materials: [Fixtures.material("mat.paint", resource: "cc0.paint")]
        )
        let json = String(decoding: try RoomArchitecturalSceneCodec.encode(scene), as: UTF8.self)
        let golden = #"{"ceilings":[],"chases":[],"columns":[],"coordinateSystem":{"handedness":"right","lengthUnit":"meter","upAxis":"y"},"floorNodes":[],"materials":[{"albedoResourceID":"cc0.paint","baseColorTint":{"blue":1,"green":1,"red":1},"displayName":"mat.paint","emission":{"color":{"blue":0,"green":0,"red":0},"intensityNits":0},"id":"mat.paint","metallic":{"factor":0},"normal":{"strength":1},"opacity":1,"roughness":{"factor":0.5},"transmission":{"amount":0,"indexOfRefraction":1.5,"roughness":0},"uvScale":{"heightMeters":0.6096,"widthMeters":0.6096}}],"planning":{"authoringSource":"dimensions","disclaimer":"Planning assistance only. Dimensioned plans, fixture schedules, and ADA/pharmacy overlays assist space planning and contractor coordination. They do not constitute final construction documents, structural engineering, MEP, life-safety, or State Board of Pharmacy approval, which require licensed sign-off where mandated."},"sceneID":"scene.test","schemaVersion":"roomscan-arch-scene-v1","slabs":[],"soffits":[],"wallOpenings":[],"walls":[]}"#
        XCTAssertEqual(json, golden)
    }

    func testInchDefinedDimensionsStoreAsExactCanonicalMeters() throws {
        let scene = try Fixtures.pharmacyBay()
        let data = try RoomArchitecturalSceneCodec.encode(scene)
        let decoded = try RoomArchitecturalSceneCodec.decode(data)
        let json = String(decoding: data, as: UTF8.self)

        let southWest = try XCTUnwrap(decoded.walls.first { $0.id.rawValue == "wall.south.west" })
        XCTAssertEqual(southWest.heightMeters, try Fixtures.inches(96))
        XCTAssertEqual(southWest.heightMeters, 2.4384)

        let partition = try XCTUnwrap(decoded.walls.first { $0.id.rawValue == "wall.partition" })
        XCTAssertEqual(partition.thicknessMeters, 0.12065)
        XCTAssertEqual(partition.thicknessMeters, try Fixtures.inches(4.75))

        let coved = try XCTUnwrap(decoded.walls.first { $0.id.rawValue == "wall.north.west" })
        XCTAssertEqual(coved.coveBase?.heightMeters, 0.1016)

        for literal in ["0.1016", "0.12065", "0.6096", "2.4384", "2.7432"] {
            XCTAssertTrue(json.contains(literal), "missing exact literal \(literal)")
        }
        XCTAssertFalse(json.contains("NaN"))
        XCTAssertFalse(json.contains("Infinity"))
    }

    // MARK: - Stable ordering and identifiers

    func testCollectionsAreStoredInIdentifierOrderWhateverTheConstructionOrder() throws {
        let materials = try [
            Fixtures.material("mat.zeta", resource: "cc0.zeta"),
            Fixtures.material("mat.alpha", resource: "cc0.alpha"),
            Fixtures.material("mat.middle", resource: "cc0.middle")
        ]
        let forward = try Fixtures.makeScene(materials: materials)
        let reversed = try Fixtures.makeScene(materials: Array(materials.reversed()))

        XCTAssertEqual(forward.materials.map(\.id.rawValue), ["mat.alpha", "mat.middle", "mat.zeta"])
        XCTAssertEqual(
            try RoomArchitecturalSceneCodec.encode(forward),
            try RoomArchitecturalSceneCodec.encode(reversed)
        )
    }

    func testDocumentWithOutOfOrderCollectionFailsClosed() throws {
        let data = try RoomArchitecturalSceneCodec.encode(Fixtures.pharmacyBay())
        let reversedMaterials = try mutateDocument(data) { object in
            var materials = try XCTUnwrap(object["materials"] as? [[String: Any]])
            materials.reverse()
            object["materials"] = materials
        }
        expectSceneError(.unsortedCollection(path: "materials")) {
            try RoomArchitecturalSceneCodec.decode(reversedMaterials)
        }
    }

    func testIdentifiersAcceptOnlyTheStableASCIIGrammar() throws {
        for valid in ["node.a", "pharmacy.waiting.cooler", "wall_1-east", "A0"] {
            XCTAssertNoThrow(try RoomArchitecturalIdentifier(validating: valid), valid)
        }
        let invalid = [
            "", " node", "node ", ".node", "-node", "node/child", "../escape",
            "wall\nx", "caf\u{00E9}", String(repeating: "a", count: 129)
        ]
        for value in invalid {
            XCTAssertThrowsError(try RoomArchitecturalIdentifier(validating: value)) { error in
                XCTAssertEqual(error as? RoomArchitecturalSceneError, .invalidIdentifier)
            }
        }
    }

    // MARK: - Version and closed-document failures

    func testUnsupportedOrMissingSchemaVersionsFailClosed() throws {
        let data = try RoomArchitecturalSceneCodec.encode(Fixtures.pharmacyBay())
        for version in ["roomscan-arch-scene-v2", "roomscan-arch-scene", "roomscan-arch-scene-v1 ", ""] {
            let mutated = try mutateDocument(data) { $0["schemaVersion"] = version }
            expectSceneError(.unsupportedSchemaVersion(found: version)) {
                try RoomArchitecturalSceneCodec.decode(mutated)
            }
        }
        let missing = try mutateDocument(data) { _ = $0.removeValue(forKey: "schemaVersion") }
        expectSceneError(.unsupportedSchemaVersion(found: nil)) {
            try RoomArchitecturalSceneCodec.decode(missing)
        }
    }

    func testDuplicateIdentifiersAcrossElementFamiliesFailClosed() throws {
        let nodes = try [Fixtures.node("node.a", 0, 0), Fixtures.node("node.b", 144, 0)]
        let wall = try Fixtures.wall("wall.shared-id", from: "node.a", to: "node.b")
        let slab = try Fixtures.slab(
            "wall.shared-id",
            footprint: RoomArchitecturalFootprint(polygonCorners: Fixtures.rectangle(widthInches: 144, depthInches: 120))
        )
        expectSceneError(.duplicateIdentifier(identifier: "wall.shared-id")) {
            try Fixtures.makeScene(floorNodes: nodes, walls: [wall], slabs: [slab])
        }
    }

    func testDuplicateFootprintHoleIdentifiersFailClosed() throws {
        let outline = try Fixtures.rectangle(widthInches: 144, depthInches: 120)
        let firstHole = RoomArchitecturalFootprintHole(
            id: try Fixtures.identifier("hole.same"),
            kind: .void,
            polygonCorners: try Fixtures.rectangle(originX: 12, originZ: 12, widthInches: 12, depthInches: 12)
        )
        let secondHole = RoomArchitecturalFootprintHole(
            id: try Fixtures.identifier("hole.same"),
            kind: .obstruction,
            polygonCorners: try Fixtures.rectangle(originX: 96, originZ: 60, widthInches: 12, depthInches: 12)
        )
        let slabs = try [
            Fixtures.slab("slab.one", footprint: RoomArchitecturalFootprint(polygonCorners: outline, holes: [firstHole])),
            Fixtures.slab("slab.two", footprint: RoomArchitecturalFootprint(polygonCorners: outline, holes: [secondHole]))
        ]
        expectSceneError(.duplicateIdentifier(identifier: "hole.same")) {
            try Fixtures.makeScene(slabs: slabs)
        }
    }

    func testDanglingAndWrongKindReferencesFailClosed() throws {
        let nodes = try [Fixtures.node("node.a", 0, 0), Fixtures.node("node.b", 144, 0), Fixtures.node("node.c", 144, 120)]

        let missingStart = try Fixtures.wall("wall.x", from: "node.missing", to: "node.b")
        expectSceneError(.danglingReference(path: "walls[wall.x].startNodeID", identifier: "node.missing")) {
            try Fixtures.makeScene(floorNodes: nodes, walls: [missingStart])
        }

        let missingMaterial = try Fixtures.wall("wall.x", from: "node.a", to: "node.b", left: "mat.missing")
        expectSceneError(.danglingReference(path: "walls[wall.x].leftFaceMaterialID", identifier: "mat.missing")) {
            try Fixtures.makeScene(floorNodes: nodes, walls: [missingMaterial])
        }

        let otherWall = try Fixtures.wall("wall.y", from: "node.b", to: "node.c")
        let wallAsNode = try Fixtures.wall("wall.x", from: "node.a", to: "wall.y")
        expectSceneError(.wrongReferenceKind(path: "walls[wall.x].endNodeID", identifier: "wall.y")) {
            try Fixtures.makeScene(floorNodes: nodes, walls: [wallAsNode, otherWall])
        }
    }

    func testNonFiniteValuesFailClosedInMemoryAndInEncodedDocuments() throws {
        let nanNode = RoomArchitecturalFloorNode(
            id: try Fixtures.identifier("node.nan"),
            position: RoomArchitecturalPlanPoint(x: .nan, z: 0)
        )
        expectInvalid("floorNodes[node.nan].position.x", .nonFiniteValue) {
            try Fixtures.makeScene(floorNodes: [nanNode])
        }

        let infiniteNode = RoomArchitecturalFloorNode(
            id: try Fixtures.identifier("node.inf"),
            position: RoomArchitecturalPlanPoint(x: 0, z: .infinity)
        )
        expectInvalid("floorNodes[node.inf].position.z", .nonFiniteValue) {
            try Fixtures.makeScene(floorNodes: [infiniteNode])
        }

        let data = try RoomArchitecturalSceneCodec.encode(Fixtures.pharmacyBay())
        let original = String(decoding: data, as: UTF8.self)
        for token in ["NaN", "Infinity", "-Infinity"] {
            let text = original.replacingOccurrences(
                of: "\"heightMeters\":2.4384",
                with: "\"heightMeters\":\(token)"
            )
            XCTAssertNotEqual(text, original, "fixture must contain the replaced literal")
            XCTAssertThrowsError(try RoomArchitecturalSceneCodec.decode(Data(text.utf8)), token) { error in
                guard case RoomArchitecturalSceneError.malformedDocument = error else {
                    return XCTFail("expected malformedDocument for \(token), got \(error)")
                }
            }
        }
    }

    func testByteLevelMalformationsFailClosedBeforeTypedDecoding() throws {
        let base = String(
            decoding: try RoomArchitecturalSceneCodec.encode(try Fixtures.makeScene()),
            as: UTF8.self
        )
        XCTAssertNoThrow(try RoomArchitecturalSceneCodec.decode(Data(base.utf8)))

        let cases: [(name: String, document: String)] = [
            (
                "duplicate object member",
                base.replacingOccurrences(
                    of: #""sceneID":"scene.test""#,
                    with: #""sceneID":"scene.test","sceneID":"scene.other""#
                )
            ),
            ("trailing content", base + " x"),
            ("unterminated object", String(base.dropLast())),
            ("raw control character", base.replacingOccurrences(of: "scene.test", with: "scene\u{01}.test")),
            ("invalid string escape", base.replacingOccurrences(of: "scene.test", with: "scene\\q.test")),
            (
                "nesting beyond the limit",
                #"{"schemaVersion":"roomscan-arch-scene-v1","deep":"#
                    + String(repeating: "[", count: 65) + String(repeating: "]", count: 65) + "}"
            )
        ]

        for item in cases {
            XCTAssertThrowsError(try RoomArchitecturalSceneCodec.decode(Data(item.document.utf8)), item.name) { error in
                guard case RoomArchitecturalSceneError.malformedDocument = error else {
                    return XCTFail("\(item.name): expected malformedDocument, got \(error)")
                }
            }
        }
    }

    func testUnknownKeysAndVendorUITypesFailClosed() throws {
        let data = try RoomArchitecturalSceneCodec.encode(Fixtures.pharmacyBay())

        let rootColor = try mutateDocument(data) { $0["uiColor"] = ["red": 1, "green": 0, "blue": 0] }
        expectSceneError(.noncanonicalEncoding) {
            try RoomArchitecturalSceneCodec.decode(rootColor)
        }

        let wallKey = try mutateDocument(data) { object in
            var walls = try XCTUnwrap(object["walls"] as? [[String: Any]])
            walls[0]["UIColor"] = "systemRed"
            object["walls"] = walls
        }
        expectSceneError(.noncanonicalEncoding) {
            try RoomArchitecturalSceneCodec.decode(wallKey)
        }

        let vendorOpening = try mutateDocument(data) { object in
            var openings = try XCTUnwrap(object["wallOpenings"] as? [[String: Any]])
            openings[0]["kind"] = ["type": "UIViewController", "parameters": [String: Any]()]
            object["wallOpenings"] = openings
        }
        expectSceneError(.unsupportedDiscriminator(path: "kind.type")) {
            try RoomArchitecturalSceneCodec.decode(vendorOpening)
        }

        let vendorSection = try mutateDocument(data) { object in
            var columns = try XCTUnwrap(object["columns"] as? [[String: Any]])
            columns[0]["section"] = ["type": "UIBezierPath", "parameters": [String: Any]()]
            object["columns"] = columns
        }
        expectSceneError(.unsupportedDiscriminator(path: "section.type")) {
            try RoomArchitecturalSceneCodec.decode(vendorSection)
        }
    }

    func testEncodedDocumentUsesOnlyTheApprovedClosedKeySet() throws {
        let data = try RoomArchitecturalSceneCodec.encode(Fixtures.pharmacyBay())
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var keys = Set<String>()
        collectKeys(from: object, into: &keys)

        let allowed: Set<String> = [
            "schemaVersion", "sceneID", "coordinateSystem", "planning", "materials", "floorNodes",
            "walls", "wallOpenings", "slabs", "ceilings", "soffits", "columns", "chases",
            "handedness", "upAxis", "lengthUnit", "authoringSource", "disclaimer", "note",
            "id", "displayName", "albedoResourceID", "baseColorTint", "red", "green", "blue", "normal",
            "strength", "mapResourceID", "roughness", "metallic", "factor", "opacity", "transmission",
            "indexOfRefraction", "amount", "emission", "color", "intensityNits", "uvScale",
            "widthMeters", "heightMeters",
            "position", "x", "y", "z", "startNodeID", "endNodeID", "baseElevationMeters",
            "thicknessMeters", "startJoin", "endJoin", "leftFaceMaterialID", "rightFaceMaterialID",
            "coveBase", "kind", "materialID", "hostWallID", "startOffsetMeters", "sillHeightMeters",
            "headHeightMeters", "ledgeDepthMeters", "type", "parameters", "frame", "swing", "side",
            "direction", "arcDegrees", "glazing", "mullionSpacingMeters", "transomHeightMeters",
            "role", "casingWidthMeters", "footprint", "polygonCorners", "holes",
            "elevationMeters", "thicknessMeters", "variant", "gridPitch", "lengthMeters",
            "bottomElevationMeters", "topElevationMeters", "section", "rotationRadians",
            "depthMeters", "diameterMeters", "center",
            // Lighting and camera members appear only when a scene holds them. They are listed so a
            // fully populated document is also checked against the closed schema.
            "lightingRig", "daylight", "hdri", "sunAzimuthDegrees", "sunElevationDegrees", "troffers",
            "ceilingID", "gridRow", "gridColumn", "size", "rotationRadians", "colorTemperatureKelvin",
            "targetLux", "minimumLux", "maximumLux", "strips", "kind", "start", "end", "hostFixtureID",
            "pendants", "suspendedFromElevationMeters", "cordLengthMeters", "bodyDiameterMeters",
            "bodyHeightMeters", "savedCameras", "focalLength", "composition", "verticalCorrection",
            "verticalLensShift", "pose", "target", "fixtures", "fixtureID", "placement", "materialAssignments",
            "slot", "materialID", "variant", "underlays"
        ]
        XCTAssertTrue(keys.isSubset(of: allowed), "unexpected keys: \(keys.subtracting(allowed).sorted())")
    }

    // MARK: - Identifier-free planning and material validation

    func testPlanningDisclaimerAndNotesAreValidated() throws {
        let data = try RoomArchitecturalSceneCodec.encode(Fixtures.pharmacyBay())
        let altered = try mutateDocument(data) { object in
            var planning = try XCTUnwrap(object["planning"] as? [String: Any])
            planning["disclaimer"] = "Approved for construction."
            object["planning"] = planning
        }
        expectInvalid("planning.disclaimer", .disclaimerMismatch) {
            try RoomArchitecturalSceneCodec.decode(altered)
        }

        let longNote = String(repeating: "n", count: RoomArchitecturalSceneLimits.maximumNoteLength + 1)
        expectInvalid("planning.note", .textInvalid) {
            try Fixtures.makeScene(planning: Fixtures.planning(note: longNote))
        }
        expectInvalid("planning.note", .textInvalid) {
            try Fixtures.makeScene(planning: Fixtures.planning(note: "   "))
        }
    }

    func testMaterialDisplayNamesAndUVScalesAreValidated() throws {
        let blankName = RoomPBRMaterial.opaque(
            id: try Fixtures.identifier("mat.blank"),
            displayName: "   ",
            albedoResourceID: try Fixtures.identifier("cc0.blank"),
            uvScale: RoomArchitecturalUVScale(widthMeters: 1, heightMeters: 1)
        )
        expectInvalid("materials[mat.blank].displayName", .textInvalid) {
            try Fixtures.makeScene(materials: [blankName])
        }

        let zeroScale = RoomPBRMaterial.opaque(
            id: try Fixtures.identifier("mat.zero"),
            displayName: "Zero",
            albedoResourceID: try Fixtures.identifier("cc0.zero"),
            uvScale: RoomArchitecturalUVScale(widthMeters: 0, heightMeters: 1)
        )
        expectInvalid("materials[mat.zero].uvScale.widthMeters", .nonPositiveValue) {
            try Fixtures.makeScene(materials: [zeroScale])
        }
    }

    // MARK: - Helpers

    private func collectKeys(from value: Any, into keys: inout Set<String>) {
        if let object = value as? [String: Any] {
            for (key, nested) in object {
                keys.insert(key)
                collectKeys(from: nested, into: &keys)
            }
        } else if let array = value as? [Any] {
            for element in array {
                collectKeys(from: element, into: &keys)
            }
        }
    }
}
