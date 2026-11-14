import Foundation
import XCTest
@testable import RoomScanCore

/// VAL-CORE-006 at the scene boundary: polygon slabs, ceilings, soffits, columns, and chases.
/// Contours keep their ordered vertices, holes stay distinct from contours, ACT pitches are exact,
/// and open, self-intersecting, non-finite, or badly elevated geometry fails closed.
final class RoomArchitecturalBIMTests: XCTestCase {
    private typealias Fixtures = RoomArchitecturalSceneFixtures

    private let finish = Fixtures.finishMaterial

    // MARK: - Polygon preservation

    func testAngledConcaveLShapedAndMultiBaySlabsKeepEveryVertexInOrder() throws {
        let angled = try Fixtures.points([(0, 0), (120, 12), (96, 96), (-12, 84)])
        let lShape = try Fixtures.points([(0, 0), (144, 0), (144, 48), (96, 48), (96, 120), (0, 120)])
        let multiBay = try Fixtures.points([
            (0, 0), (96, 0), (96, 48), (192, 48), (192, 0), (288, 0), (288, 120), (0, 120)
        ])
        let scene = try Fixtures.makeScene(
            slabs: [
                Fixtures.slab("slab.angled", footprint: RoomArchitecturalFootprint(polygonCorners: angled)),
                Fixtures.slab("slab.l-shape", footprint: RoomArchitecturalFootprint(polygonCorners: lShape)),
                Fixtures.slab("slab.multi-bay", footprint: RoomArchitecturalFootprint(polygonCorners: multiBay))
            ]
        )

        let decoded = try RoomArchitecturalSceneCodec.decode(RoomArchitecturalSceneCodec.encode(scene))
        XCTAssertEqual(decoded, scene)
        let byID = Dictionary(uniqueKeysWithValues: decoded.slabs.map { ($0.id.rawValue, $0) })
        XCTAssertEqual(byID["slab.angled"]?.footprint.polygonCorners, angled)
        XCTAssertEqual(byID["slab.l-shape"]?.footprint.polygonCorners, lShape)
        XCTAssertEqual(byID["slab.multi-bay"]?.footprint.polygonCorners, multiBay)
        // The L-shape keeps its six corners; a four-corner bounding box would lose the notch.
        XCTAssertEqual(byID["slab.l-shape"]?.footprint.polygonCorners.count, 6)
    }

    func testCeilingAndSoffitPolygonsKeepConcaveVerticesThroughRoundTrip() throws {
        let lShape = try Fixtures.points([(0, 0), (144, 0), (144, 48), (96, 48), (96, 120), (0, 120)])
        let scene = try Fixtures.makeScene(
            ceilings: [
                RoomArchitecturalCeiling(
                    id: try Fixtures.identifier("ceiling.drywall.l"),
                    variant: .flatDrywall,
                    footprint: RoomArchitecturalFootprint(polygonCorners: lShape),
                    elevationMeters: try Fixtures.inches(108),
                    gridPitch: nil,
                    materialID: try Fixtures.identifier(finish)
                )
            ],
            soffits: [
                RoomArchitecturalSoffit(
                    id: try Fixtures.identifier("soffit.lowered.l"),
                    kind: .loweredSoffit,
                    footprint: RoomArchitecturalFootprint(polygonCorners: lShape),
                    bottomElevationMeters: try Fixtures.inches(96),
                    topElevationMeters: try Fixtures.inches(108),
                    materialID: try Fixtures.identifier(finish)
                )
            ]
        )

        let decoded = try RoomArchitecturalSceneCodec.decode(RoomArchitecturalSceneCodec.encode(scene))
        XCTAssertEqual(decoded, scene)
        XCTAssertEqual(decoded.ceilings.first?.footprint.polygonCorners, lShape)
        XCTAssertEqual(decoded.soffits.first?.footprint.polygonCorners, lShape)
    }

    // MARK: - Contours and holes

    func testContoursAndHolesStayDistinctThroughEncodeAndDecode() throws {
        let contour = try Fixtures.rectangle(widthInches: 144, depthInches: 120)
        let shaft = RoomArchitecturalFootprintHole(
            id: try Fixtures.identifier("hole.shaft"),
            kind: .void,
            polygonCorners: try Fixtures.rectangle(originX: 60, originZ: 60, widthInches: 12, depthInches: 12)
        )
        let pipe = RoomArchitecturalFootprintHole(
            id: try Fixtures.identifier("hole.obstruction.pipe"),
            kind: .obstruction,
            polygonCorners: try Fixtures.rectangle(originX: 12, originZ: 12, widthInches: 6, depthInches: 6)
        )
        let scene = try Fixtures.makeScene(
            slabs: [
                try Fixtures.slab(
                    "slab.floor",
                    footprint: RoomArchitecturalFootprint(polygonCorners: contour, holes: [shaft, pipe])
                )
            ]
        )

        let decoded = try RoomArchitecturalSceneCodec.decode(RoomArchitecturalSceneCodec.encode(scene))
        let footprint = try XCTUnwrap(decoded.slabs.first?.footprint)
        XCTAssertEqual(footprint.polygonCorners, contour)
        XCTAssertEqual(footprint.polygonCorners.count, 4)
        // Holes are stored in identifier order with their kinds and vertices intact.
        XCTAssertEqual(footprint.holes.map(\.id.rawValue), ["hole.obstruction.pipe", "hole.shaft"])
        XCTAssertEqual(footprint.holes.map(\.kind), [.obstruction, .void])
        XCTAssertEqual(footprint.holes[0].polygonCorners, pipe.polygonCorners)
        XCTAssertEqual(footprint.holes[1].polygonCorners, shaft.polygonCorners)
    }

    func testHolesMustLieStrictlyInsideTheirContourAndMayNotOverlap() throws {
        let contour = try Fixtures.rectangle(widthInches: 144, depthInches: 120)
        let lShape = try Fixtures.points([(0, 0), (144, 0), (144, 48), (96, 48), (96, 120), (0, 120)])

        // Outside the rectangle entirely.
        expectInvalid("slabs[slab.floor].footprint.holes[hole.out]", .holeOutsideContour) {
            try slabScene(
                footprint: RoomArchitecturalFootprint(
                    polygonCorners: contour,
                    holes: [hole("hole.out", .void, originX: 200, originZ: 0, widthInches: 12, depthInches: 12)]
                )
            )
        }
        // Sharing an edge with the contour is not strictly inside it.
        expectInvalid("slabs[slab.floor].footprint.holes[hole.edge]", .holeOutsideContour) {
            try slabScene(
                footprint: RoomArchitecturalFootprint(
                    polygonCorners: contour,
                    holes: [hole("hole.edge", .void, originX: 0, originZ: 48, widthInches: 12, depthInches: 12)]
                )
            )
        }
        // The notch of the L-shaped contour is outside the slab.
        expectInvalid("slabs[slab.floor].footprint.holes[hole.notch]", .holeOutsideContour) {
            try slabScene(
                footprint: RoomArchitecturalFootprint(
                    polygonCorners: lShape,
                    holes: [hole("hole.notch", .void, originX: 108, originZ: 72, widthInches: 12, depthInches: 12)]
                )
            )
        }
        // The same size hole inside an arm of the L-shaped contour is accepted.
        XCTAssertNoThrow(
            try slabScene(
                footprint: RoomArchitecturalFootprint(
                    polygonCorners: lShape,
                    holes: [hole("hole.arm", .obstruction, originX: 12, originZ: 12, widthInches: 12, depthInches: 12)]
                )
            )
        )
        // Two holes that overlap, and a hole that contains another, both fail.
        expectInvalid("slabs[slab.floor].footprint.holes[hole.b]", .holesOverlap) {
            try slabScene(
                footprint: RoomArchitecturalFootprint(
                    polygonCorners: contour,
                    holes: [
                        hole("hole.a", .void, originX: 24, originZ: 24, widthInches: 24, depthInches: 24),
                        hole("hole.b", .void, originX: 36, originZ: 36, widthInches: 24, depthInches: 24)
                    ]
                )
            )
        }
        expectInvalid("slabs[slab.floor].footprint.holes[hole.outer]", .holesOverlap) {
            try slabScene(
                footprint: RoomArchitecturalFootprint(
                    polygonCorners: contour,
                    holes: [
                        hole("hole.inner", .void, originX: 48, originZ: 48, widthInches: 12, depthInches: 12),
                        hole("hole.outer", .void, originX: 36, originZ: 36, widthInches: 36, depthInches: 36)
                    ]
                )
            )
        }
        // Disjoint holes are distinct obstructions and are accepted.
        XCTAssertNoThrow(
            try slabScene(
                footprint: RoomArchitecturalFootprint(
                    polygonCorners: contour,
                    holes: [
                        hole("hole.a", .void, originX: 12, originZ: 12, widthInches: 12, depthInches: 12),
                        hole("hole.b", .obstruction, originX: 96, originZ: 60, widthInches: 12, depthInches: 12)
                    ]
                )
            )
        )
    }

    // MARK: - ACT pitch and ceiling variants

    func testACTPitchesAreExactAndEveryCeilingVariantRoundTrips() throws {
        XCTAssertEqual(RoomArchitecturalCeilingGridPitch.twoByFour.widthMeters, 0.6096)
        XCTAssertEqual(RoomArchitecturalCeilingGridPitch.twoByFour.lengthMeters, 1.2192)
        XCTAssertEqual(RoomArchitecturalCeilingGridPitch.twoByTwo.widthMeters, 0.6096)
        XCTAssertEqual(RoomArchitecturalCeilingGridPitch.twoByTwo.lengthMeters, 0.6096)

        let scene = try Fixtures.makeScene(
            ceilings: [
                ceiling("ceiling.act.2x4", .actTwoByFour, pitch: .twoByFour),
                ceiling("ceiling.act.2x2", .actTwoByTwo, pitch: .twoByTwo),
                ceiling("ceiling.drywall", .flatDrywall, pitch: nil),
                ceiling("ceiling.plenum", .exposedPlenum, pitch: nil)
            ]
        )

        let decoded = try RoomArchitecturalSceneCodec.decode(RoomArchitecturalSceneCodec.encode(scene))
        XCTAssertEqual(decoded, scene)
        let byID = Dictionary(uniqueKeysWithValues: decoded.ceilings.map { ($0.id.rawValue, $0) })
        XCTAssertEqual(byID["ceiling.act.2x4"]?.gridPitch?.widthMeters, 0.6096)
        XCTAssertEqual(byID["ceiling.act.2x4"]?.gridPitch?.lengthMeters, 1.2192)
        XCTAssertEqual(byID["ceiling.act.2x2"]?.gridPitch?.widthMeters, 0.6096)
        XCTAssertEqual(byID["ceiling.act.2x2"]?.gridPitch?.lengthMeters, 0.6096)
        XCTAssertNil(byID["ceiling.drywall"]?.gridPitch)
        XCTAssertNil(byID["ceiling.plenum"]?.gridPitch)
        XCTAssertEqual(byID["ceiling.drywall"]?.variant, .flatDrywall)
        XCTAssertEqual(byID["ceiling.plenum"]?.variant, .exposedPlenum)
    }

    func testCeilingPitchMustMatchItsVariantExactly() throws {
        expectInvalid("ceilings[ceiling.act.nopitch].gridPitch", .ceilingPitchMismatch) {
            try Fixtures.makeScene(ceilings: [ceiling("ceiling.act.nopitch", .actTwoByFour, pitch: nil)])
        }
        expectInvalid("ceilings[ceiling.act.swapped].gridPitch", .ceilingPitchMismatch) {
            try Fixtures.makeScene(ceilings: [ceiling("ceiling.act.swapped", .actTwoByTwo, pitch: .twoByFour)])
        }
        expectInvalid("ceilings[ceiling.act.custom].gridPitch", .ceilingPitchMismatch) {
            try Fixtures.makeScene(
                ceilings: [
                    ceiling(
                        "ceiling.act.custom",
                        .actTwoByFour,
                        pitch: RoomArchitecturalCeilingGridPitch(widthMeters: 0.61, lengthMeters: 1.22)
                    )
                ]
            )
        }
        expectInvalid("ceilings[ceiling.drywall.pitched].gridPitch", .ceilingPitchMismatch) {
            try Fixtures.makeScene(ceilings: [ceiling("ceiling.drywall.pitched", .flatDrywall, pitch: .twoByTwo)])
        }
        expectInvalid("ceilings[ceiling.plenum.pitched].gridPitch", .ceilingPitchMismatch) {
            try Fixtures.makeScene(ceilings: [ceiling("ceiling.plenum.pitched", .exposedPlenum, pitch: .twoByFour)])
        }
    }

    // MARK: - Soffits, columns, and chases

    func testSoffitsColumnsAndChasesRoundTripExactParameters() throws {
        let scene = try Fixtures.makeScene(
            soffits: [
                RoomArchitecturalSoffit(
                    id: try Fixtures.identifier("soffit.bulkhead"),
                    kind: .bulkhead,
                    footprint: RoomArchitecturalFootprint(
                        polygonCorners: try Fixtures.rectangle(originX: 90, widthInches: 12, depthInches: 120)
                    ),
                    bottomElevationMeters: try Fixtures.inches(96),
                    topElevationMeters: try Fixtures.inches(108),
                    materialID: try Fixtures.identifier(finish)
                )
            ],
            columns: [
                RoomArchitecturalColumn(
                    id: try Fixtures.identifier("column.rect"),
                    section: .rectangular(
                        RoomArchitecturalRectangularSection(
                            widthMeters: try Fixtures.inches(8),
                            depthMeters: try Fixtures.inches(8),
                            rotationRadians: 0.5
                        )
                    ),
                    center: try Fixtures.point(48, 60),
                    baseElevationMeters: 0,
                    heightMeters: try Fixtures.inches(108),
                    materialID: try Fixtures.identifier(finish)
                ),
                RoomArchitecturalColumn(
                    id: try Fixtures.identifier("column.round"),
                    section: .round(RoomArchitecturalRoundSection(diameterMeters: try Fixtures.inches(10))),
                    center: try Fixtures.point(132, 108),
                    baseElevationMeters: 0,
                    heightMeters: try Fixtures.inches(108),
                    materialID: try Fixtures.identifier(finish)
                )
            ],
            chases: [
                chase("chase.wet-wall", .wetWall),
                chase("chase.plumbing", .plumbing)
            ]
        )

        let decoded = try RoomArchitecturalSceneCodec.decode(RoomArchitecturalSceneCodec.encode(scene))
        XCTAssertEqual(decoded, scene)
        XCTAssertEqual(decoded.soffits.first?.kind, .bulkhead)
        XCTAssertEqual(decoded.soffits.first?.bottomElevationMeters, 2.4384)
        XCTAssertEqual(decoded.soffits.first?.topElevationMeters, 2.7432)
        // Chases are stored in identifier order: chase.plumbing sorts before chase.wet-wall.
        XCTAssertEqual(decoded.chases.map(\.kind), [.plumbing, .wetWall])
    }

    func testInvertedOrNegativeSoffitElevationsFailClosed() throws {
        expectInvalid("soffits[soffit.flat].topElevationMeters", .invertedElevation) {
            try soffitScene(id: "soffit.flat", bottomInches: 108, topInches: 108)
        }
        expectInvalid("soffits[soffit.inverted].topElevationMeters", .invertedElevation) {
            try soffitScene(id: "soffit.inverted", bottomInches: 108, topInches: 96)
        }
        expectInvalid("soffits[soffit.negative].bottomElevationMeters", .negativeValue) {
            try soffitScene(id: "soffit.negative", bottomInches: -12, topInches: 96)
        }
    }

    func testInvalidColumnAndChaseParametersFailClosed() throws {
        expectInvalid("columns[column.zero].section.diameterMeters", .nonPositiveValue) {
            try columnScene(id: "column.zero", section: .round(RoomArchitecturalRoundSection(diameterMeters: 0)))
        }
        expectInvalid("columns[column.thin].section.widthMeters", .nonPositiveValue) {
            try columnScene(
                id: "column.thin",
                section: .rectangular(
                    RoomArchitecturalRectangularSection(widthMeters: -0.2, depthMeters: 0.2, rotationRadians: 0)
                )
            )
        }
        expectInvalid("columns[column.spin].section.rotationRadians", .nonFiniteValue) {
            try columnScene(
                id: "column.spin",
                section: .rectangular(
                    RoomArchitecturalRectangularSection(widthMeters: 0.2, depthMeters: 0.2, rotationRadians: .nan)
                )
            )
        }
        expectInvalid("columns[column.short].heightMeters", .nonPositiveValue) {
            try columnScene(
                id: "column.short",
                section: .round(RoomArchitecturalRoundSection(diameterMeters: 0.2)),
                heightMeters: 0
            )
        }
        expectInvalid("columns[column.buried].baseElevationMeters", .negativeValue) {
            try columnScene(
                id: "column.buried",
                section: .round(RoomArchitecturalRoundSection(diameterMeters: 0.2)),
                baseElevationMeters: -0.0254
            )
        }
        expectInvalid("chases[chase.short].heightMeters", .nonPositiveValue) {
            try Fixtures.makeScene(chases: [chase("chase.short", .wetWall, heightMeters: 0)])
        }
        expectInvalid("chases[chase.buried].baseElevationMeters", .negativeValue) {
            try Fixtures.makeScene(chases: [chase("chase.buried", .plumbing, baseElevationMeters: -0.0254)])
        }
    }

    // MARK: - Polygon rejection

    func testOpenAndRepeatedVertexPolygonsFailClosed() throws {
        expectInvalid("slabs[slab.open].footprint.polygonCorners", .polygonTooFewCorners) {
            try slabScene(id: "slab.open", corners: try Fixtures.points([(0, 0), (144, 0)]))
        }
        // The closing vertex is repeated, so the ring is not a simple closed ring.
        expectInvalid("slabs[slab.closing].footprint.polygonCorners", .polygonDuplicateVertex) {
            try slabScene(
                id: "slab.closing",
                corners: try Fixtures.points([(0, 0), (144, 0), (144, 120), (0, 120), (0, 0)])
            )
        }
        expectInvalid("slabs[slab.doubled].footprint.polygonCorners", .polygonDuplicateVertex) {
            try slabScene(
                id: "slab.doubled",
                corners: try Fixtures.points([(0, 0), (144, 0), (144, 0), (144, 120), (0, 120)])
            )
        }
    }

    func testSelfIntersectingAndDegeneratePolygonsFailClosed() throws {
        // A bow tie: edges (0,0)-(144,120) and (144,0)-(0,60) cross. The shape is asymmetric so the
        // signed area is nonzero and the crossing, not degeneracy, is what fails.
        expectInvalid("slabs[slab.bowtie].footprint.polygonCorners", .polygonSelfIntersecting) {
            try slabScene(
                id: "slab.bowtie",
                corners: try Fixtures.points([(0, 0), (144, 120), (144, 0), (0, 60)])
            )
        }
        // A folded corner: the spike returns along the edge it came from.
        expectInvalid("slabs[slab.fold].footprint.polygonCorners", .polygonSelfIntersecting) {
            try slabScene(
                id: "slab.fold",
                corners: try Fixtures.points([(0, 0), (144, 0), (72, 0), (72, 120), (0, 120)])
            )
        }
        // Collinear corners enclose no area.
        expectInvalid("slabs[slab.flat].footprint.polygonCorners", .polygonDegenerate) {
            try slabScene(id: "slab.flat", corners: try Fixtures.points([(0, 0), (72, 0), (144, 0)]))
        }
        // Ceiling and soffit polygons follow the same rules.
        expectInvalid("ceilings[ceiling.bowtie].footprint.polygonCorners", .polygonSelfIntersecting) {
            try Fixtures.makeScene(
                ceilings: [
                    RoomArchitecturalCeiling(
                        id: try Fixtures.identifier("ceiling.bowtie"),
                        variant: .flatDrywall,
                        footprint: RoomArchitecturalFootprint(
                            polygonCorners: try Fixtures.points([(0, 0), (144, 120), (144, 0), (0, 60)])
                        ),
                        elevationMeters: try Fixtures.inches(108),
                        gridPitch: nil,
                        materialID: try Fixtures.identifier(finish)
                    )
                ]
            )
        }
    }

    func testNonFiniteAndOutOfRangePolygonVerticesFailClosed() throws {
        expectInvalid("slabs[slab.nan].footprint.polygonCorners[2].x", .nonFiniteValue) {
            try slabScene(
                id: "slab.nan",
                corners: [
                    RoomArchitecturalPlanPoint(x: 0, z: 0),
                    RoomArchitecturalPlanPoint(x: 3.6576, z: 0),
                    RoomArchitecturalPlanPoint(x: .nan, z: 3.048),
                    RoomArchitecturalPlanPoint(x: 0, z: 3.048)
                ]
            )
        }
        expectInvalid("slabs[slab.inf].footprint.polygonCorners[1].z", .nonFiniteValue) {
            try slabScene(
                id: "slab.inf",
                corners: [
                    RoomArchitecturalPlanPoint(x: 0, z: 0),
                    RoomArchitecturalPlanPoint(x: 3.6576, z: .infinity),
                    RoomArchitecturalPlanPoint(x: 3.6576, z: 3.048),
                    RoomArchitecturalPlanPoint(x: 0, z: 3.048)
                ]
            )
        }
        expectInvalid("slabs[slab.far].footprint.polygonCorners[0].x", .outOfRange) {
            try slabScene(
                id: "slab.far",
                corners: [
                    RoomArchitecturalPlanPoint(x: 1_000_000, z: 0),
                    RoomArchitecturalPlanPoint(x: 3.6576, z: 0),
                    RoomArchitecturalPlanPoint(x: 3.6576, z: 3.048)
                ]
            )
        }
    }

    // MARK: - Elevations

    func testInvalidSlabAndCeilingElevationsFailClosed() throws {
        expectInvalid("slabs[slab.below].elevationMeters", .negativeValue) {
            try slabScene(id: "slab.below", corners: try rectangle(), elevationMeters: -0.0254)
        }
        expectInvalid("slabs[slab.nan].elevationMeters", .nonFiniteValue) {
            try slabScene(id: "slab.nan", corners: try rectangle(), elevationMeters: .nan)
        }
        expectInvalid("slabs[slab.thin].thicknessMeters", .nonPositiveValue) {
            try slabScene(id: "slab.thin", corners: try rectangle(), thicknessMeters: 0)
        }
        expectInvalid("ceilings[ceiling.zero].elevationMeters", .nonPositiveValue) {
            try Fixtures.makeScene(ceilings: [ceiling("ceiling.zero", .flatDrywall, pitch: nil, elevationMeters: 0)])
        }
        expectInvalid("ceilings[ceiling.below].elevationMeters", .nonPositiveValue) {
            try Fixtures.makeScene(
                ceilings: [ceiling("ceiling.below", .flatDrywall, pitch: nil, elevationMeters: -2.4384)]
            )
        }
        expectInvalid("ceilings[ceiling.nan].elevationMeters", .nonFiniteValue) {
            try Fixtures.makeScene(
                ceilings: [ceiling("ceiling.nan", .flatDrywall, pitch: nil, elevationMeters: .nan)]
            )
        }
    }

    // MARK: - Helpers

    private func rectangle() throws -> [RoomArchitecturalPlanPoint] {
        try Fixtures.rectangle(widthInches: 144, depthInches: 120)
    }

    private func hole(
        _ name: String,
        _ kind: RoomArchitecturalFootprintHoleKind,
        originX: Double,
        originZ: Double,
        widthInches: Double,
        depthInches: Double
    ) throws -> RoomArchitecturalFootprintHole {
        RoomArchitecturalFootprintHole(
            id: try Fixtures.identifier(name),
            kind: kind,
            polygonCorners: try Fixtures.rectangle(
                originX: originX,
                originZ: originZ,
                widthInches: widthInches,
                depthInches: depthInches
            )
        )
    }

    private func slabScene(footprint: RoomArchitecturalFootprint) throws -> RoomArchitecturalScene {
        try Fixtures.makeScene(
            slabs: [try Fixtures.slab("slab.floor", footprint: footprint)]
        )
    }

    private func slabScene(
        id: String,
        corners: [RoomArchitecturalPlanPoint],
        elevationMeters: Double = 0,
        thicknessMeters: Double? = nil
    ) throws -> RoomArchitecturalScene {
        let slab = RoomArchitecturalSlab(
            id: try Fixtures.identifier(id),
            footprint: RoomArchitecturalFootprint(polygonCorners: corners),
            elevationMeters: elevationMeters,
            thicknessMeters: try thicknessMeters ?? Fixtures.inches(6),
            materialID: try Fixtures.identifier(finish)
        )
        return try Fixtures.makeScene(slabs: [slab])
    }

    private func ceiling(
        _ name: String,
        _ variant: RoomArchitecturalCeilingVariant,
        pitch: RoomArchitecturalCeilingGridPitch?,
        elevationMeters: Double? = nil
    ) throws -> RoomArchitecturalCeiling {
        RoomArchitecturalCeiling(
            id: try Fixtures.identifier(name),
            variant: variant,
            footprint: RoomArchitecturalFootprint(polygonCorners: try Fixtures.rectangle(widthInches: 96, depthInches: 120)),
            elevationMeters: try elevationMeters ?? Fixtures.inches(108),
            gridPitch: pitch,
            materialID: try Fixtures.identifier(finish)
        )
    }

    private func soffitScene(id: String, bottomInches: Double, topInches: Double) throws -> RoomArchitecturalScene {
        try Fixtures.makeScene(
            soffits: [
                RoomArchitecturalSoffit(
                    id: try Fixtures.identifier(id),
                    kind: .loweredSoffit,
                    footprint: RoomArchitecturalFootprint(
                        polygonCorners: try Fixtures.rectangle(originX: 90, widthInches: 12, depthInches: 120)
                    ),
                    bottomElevationMeters: try Fixtures.inches(bottomInches),
                    topElevationMeters: try Fixtures.inches(topInches),
                    materialID: try Fixtures.identifier(finish)
                )
            ]
        )
    }

    private func columnScene(
        id: String,
        section: RoomArchitecturalColumnSection,
        heightMeters: Double = 2.7432,
        baseElevationMeters: Double = 0
    ) throws -> RoomArchitecturalScene {
        try Fixtures.makeScene(
            columns: [
                RoomArchitecturalColumn(
                    id: try Fixtures.identifier(id),
                    section: section,
                    center: try Fixtures.point(48, 60),
                    baseElevationMeters: baseElevationMeters,
                    heightMeters: heightMeters,
                    materialID: try Fixtures.identifier(finish)
                )
            ]
        )
    }

    private func chase(
        _ name: String,
        _ kind: RoomArchitecturalChaseKind,
        heightMeters: Double = 2.4384,
        baseElevationMeters: Double = 0
    ) throws -> RoomArchitecturalChase {
        RoomArchitecturalChase(
            id: try Fixtures.identifier(name),
            kind: kind,
            footprint: RoomArchitecturalFootprint(
                polygonCorners: try Fixtures.rectangle(originZ: 108, widthInches: 12, depthInches: 12)
            ),
            baseElevationMeters: baseElevationMeters,
            heightMeters: heightMeters,
            materialID: try Fixtures.identifier(finish)
        )
    }
}
