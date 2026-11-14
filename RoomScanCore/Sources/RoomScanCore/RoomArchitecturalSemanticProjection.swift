import Foundation

/// Derives the read-only semantic compatibility view for a scene-bearing revision.
///
/// The view is disposable. It is regenerated from the authoritative `RoomArchitecturalScene` on
/// every call and is never written back to `semantic-model.json`, publication inputs,
/// source-binding digests, raw evidence, or legacy archives. It is intentionally lossy. Walls,
/// openings, slabs, ceilings, and columns map to existing structural kinds. Soffits, chases,
/// holes, materials, cove bases, and render-only records are omitted rather than relabeled.
///
/// Geometry uses meters, a right-handed Y-up basis, and element-centered transforms. Each
/// element's local X axis follows its plan direction. Contours are local to the element transform.
///
/// Element identifiers use the legacy store grammar. Each one is `arch-` followed by the
/// lowercase SHA-256 of the exact architectural identifier's UTF-8 bytes, so distinct
/// architectural IDs never alias through punctuation substitution. The exact architectural ID
/// stays in `provenance.sourceIdentifier`, and host-wall or scene parents stay exact too.
public enum RoomArchitecturalSemanticProjection {
    /// Provenance framework for elements derived from an architectural scene. It never names RoomPlan.
    public static let framework = "RoomArchitecturalScene"

    /// Units of every projected dimension, transform, and contour.
    public static let units = "meters"

    /// Prefix for projected element identifiers. It marks a derived ID that is not authored in
    /// the store-grammar namespace.
    public static let identifierPrefix = "arch-"

    /// The store-grammar identifier that the projection assigns to one architectural identifier.
    /// Two architectural IDs that differ only in punctuation or case map to different identifiers.
    public static func semanticIdentifier(forArchitecturalIdentifier architecturalID: String) -> String {
        identifierPrefix + RoomSHA256.hexDigest(of: Data(architecturalID.utf8))
    }

    /// Builds the compatibility snapshot for one revision. The result is sorted by projected
    /// element identifier. Capture provenance is copied only when the revision already binds both
    /// the capture attempt and the coordinate-space epoch.
    public static func structuralSnapshot(
        scene: RoomArchitecturalScene,
        projectID: String,
        revisionID: String,
        captureEvidence: RoomRevisionEvidencePlan?
    ) -> RoomSemanticSnapshot {
        let projector = Projector(scene: scene, captureEvidence: captureEvidence)
        var elements: [RoomSemanticElement] = []
        elements += scene.walls.compactMap(projector.wallElement)
        elements += scene.wallOpenings.compactMap(projector.openingElement)
        elements += scene.slabs.compactMap(projector.floorElement)
        elements += scene.ceilings.compactMap(projector.ceilingElement)
        elements += scene.columns.map(projector.columnElement)
        elements.sort { $0.id < $1.id }

        return RoomSemanticSnapshot(
            projectID: projectID,
            revisionID: revisionID,
            units: units,
            accuracyDisclaimer: scene.planning.disclaimer,
            structuralElements: elements,
            objectElements: []
        )
    }
}

public extension RoomRevisionPackage {
    /// The semantic snapshot a consumer should read for this revision.
    ///
    /// A scene-free revision returns its stored `payload.semanticSnapshot` exactly. A scene-bearing
    /// revision returns a freshly derived compatibility view. Reading it writes nothing and caches
    /// nothing, so the stored payload and every package byte stay unchanged.
    var compatibilitySemanticSnapshot: RoomSemanticSnapshot {
        guard let architecturalScene else {
            return payload.semanticSnapshot
        }
        return RoomArchitecturalSemanticProjection.structuralSnapshot(
            scene: architecturalScene,
            projectID: manifest.projectID,
            revisionID: manifest.revisionID,
            captureEvidence: manifest.captureEvidence
        )
    }
}

/// Converts one validated scene into projected semantic elements. Every element shares the same
/// provenance rules: manual origin, structural mobility, unknown classification confidence, and
/// the scene or host wall as parent.
private struct Projector {
    private let sceneID: String
    private let nodes: [RoomArchitecturalIdentifier: RoomArchitecturalPlanPoint]
    private let walls: [RoomArchitecturalIdentifier: RoomArchitecturalWall]
    private let captureAttemptID: String?
    private let coordinateSpaceEpochID: String?

    init(scene: RoomArchitecturalScene, captureEvidence: RoomRevisionEvidencePlan?) {
        sceneID = scene.sceneID.rawValue
        nodes = Dictionary(
            scene.floorNodes.map { ($0.id, $0.position) },
            uniquingKeysWith: { first, _ in first }
        )
        walls = Dictionary(
            scene.walls.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        // Capture binding is copied as a pair, or not at all, so a projection never fabricates
        // a half-bound coordinate space.
        if let attempt = captureEvidence?.captureAttemptID,
           let epoch = captureEvidence?.coordinateSpaceEpochID {
            captureAttemptID = attempt
            coordinateSpaceEpochID = epoch
        } else {
            captureAttemptID = nil
            coordinateSpaceEpochID = nil
        }
    }

    func wallElement(_ wall: RoomArchitecturalWall) -> RoomSemanticElement? {
        guard let start = nodes[wall.startNodeID],
              let end = nodes[wall.endNodeID],
              let segment = PlanSegment(start: start, end: end)
        else {
            return nil
        }
        return element(
            architecturalID: wall.id.rawValue,
            kind: "wall",
            label: "Wall",
            dimensions: RoomDimensions(
                width: segment.length,
                height: wall.heightMeters,
                depth: wall.thicknessMeters
            ),
            transform: Self.transform(
                center: (
                    x: segment.midpoint.x,
                    y: wall.baseElevationMeters + wall.heightMeters / 2,
                    z: segment.midpoint.z
                ),
                xAxis: segment.axis
            ),
            polygonCorners: nil,
            parentSourceIdentifier: sceneID
        )
    }

    /// Openings are hosted by a wall. Their heights are measured from the host wall base, which is
    /// the same frame the scene validator uses when it checks the head against the wall height.
    func openingElement(_ opening: RoomWallOpening) -> RoomSemanticElement? {
        guard let host = walls[opening.hostWallID],
              let start = nodes[host.startNodeID],
              let end = nodes[host.endNodeID],
              let segment = PlanSegment(start: start, end: end)
        else {
            return nil
        }
        let along = opening.startOffsetMeters + opening.widthMeters / 2
        let center = segment.point(atDistance: along)
        let elevation = host.baseElevationMeters
            + (opening.sillHeightMeters + opening.headHeightMeters) / 2
        let classification = Self.classification(of: opening.kind)
        return element(
            architecturalID: opening.id.rawValue,
            kind: classification.kind,
            label: classification.label,
            dimensions: RoomDimensions(
                width: opening.widthMeters,
                height: opening.headHeightMeters - opening.sillHeightMeters,
                depth: host.thicknessMeters
            ),
            transform: Self.transform(
                center: (x: center.x, y: elevation, z: center.z),
                xAxis: segment.axis
            ),
            polygonCorners: nil,
            parentSourceIdentifier: host.id.rawValue
        )
    }

    /// A slab's top surface sits at `elevationMeters`. The box spans its thickness below that
    /// surface. The contour lies on the top surface, so transforming it gives the footprint at
    /// the top-surface elevation.
    func floorElement(_ slab: RoomArchitecturalSlab) -> RoomSemanticElement? {
        guard let bounds = PlanBounds(slab.footprint.polygonCorners) else {
            return nil
        }
        return element(
            architecturalID: slab.id.rawValue,
            kind: "floor",
            label: "Floor",
            dimensions: RoomDimensions(
                width: bounds.width,
                height: slab.thicknessMeters,
                depth: bounds.depth
            ),
            transform: Self.transform(
                center: (
                    x: bounds.center.x,
                    y: slab.elevationMeters - slab.thicknessMeters / 2,
                    z: bounds.center.z
                ),
                xAxis: (x: 1, z: 0)
            ),
            polygonCorners: Self.contour(
                slab.footprint.polygonCorners,
                around: bounds.center,
                height: slab.thicknessMeters / 2
            ),
            parentSourceIdentifier: sceneID
        )
    }

    /// A ceiling is a zero-height plane at `elevationMeters` with its outer contour.
    func ceilingElement(_ ceiling: RoomArchitecturalCeiling) -> RoomSemanticElement? {
        guard let bounds = PlanBounds(ceiling.footprint.polygonCorners) else {
            return nil
        }
        return element(
            architecturalID: ceiling.id.rawValue,
            kind: "ceiling",
            label: "Ceiling",
            dimensions: RoomDimensions(width: bounds.width, height: 0, depth: bounds.depth),
            transform: Self.transform(
                center: (x: bounds.center.x, y: ceiling.elevationMeters, z: bounds.center.z),
                xAxis: (x: 1, z: 0)
            ),
            polygonCorners: Self.contour(
                ceiling.footprint.polygonCorners,
                around: bounds.center,
                height: 0
            ),
            parentSourceIdentifier: sceneID
        )
    }

    /// A rectangular column keeps its declared Y rotation. A round column uses its diameter for
    /// both plan dimensions.
    func columnElement(_ column: RoomArchitecturalColumn) -> RoomSemanticElement {
        let height = column.heightMeters
        let dimensions: RoomDimensions
        let xAxis: (x: Double, z: Double)
        switch column.section {
        case let .rectangular(section):
            dimensions = RoomDimensions(
                width: section.widthMeters,
                height: height,
                depth: section.depthMeters
            )
            // Right-handed rotation about +Y: local X maps to (cos θ, 0, -sin θ).
            xAxis = (x: cos(section.rotationRadians), z: -sin(section.rotationRadians))
        case let .round(section):
            dimensions = RoomDimensions(
                width: section.diameterMeters,
                height: height,
                depth: section.diameterMeters
            )
            xAxis = (x: 1, z: 0)
        }
        return element(
            architecturalID: column.id.rawValue,
            kind: "column",
            label: "Column",
            dimensions: dimensions,
            transform: Self.transform(
                center: (
                    x: column.center.x,
                    y: column.baseElevationMeters + height / 2,
                    z: column.center.z
                ),
                xAxis: xAxis
            ),
            polygonCorners: nil,
            parentSourceIdentifier: sceneID
        )
    }

    /// Projects one architectural element. The projected `id` is the store-grammar mapping of
    /// `architecturalID`, while `sourceIdentifier` keeps the exact architectural ID.
    private func element(
        architecturalID: String,
        kind: String,
        label: String,
        dimensions: RoomDimensions,
        transform: RoomTransform4x4,
        polygonCorners: [RoomPoint3D]?,
        parentSourceIdentifier: String
    ) -> RoomSemanticElement {
        RoomSemanticElement(
            id: RoomArchitecturalSemanticProjection.semanticIdentifier(
                forArchitecturalIdentifier: architecturalID
            ),
            kind: kind,
            label: label,
            dimensionsMeters: dimensions,
            transform: transform,
            polygonCorners: polygonCorners,
            provenance: RoomElementProvenance(
                framework: RoomArchitecturalSemanticProjection.framework,
                sourceIdentifier: architecturalID,
                parentSourceIdentifier: parentSourceIdentifier,
                classificationConfidence: .unknown,
                flattenedAttributeIdentifiers: [],
                captureAttemptID: captureAttemptID,
                coordinateSpaceEpochID: coordinateSpaceEpochID
            ),
            mobility: .structural,
            origin: .manual
        )
    }

    private static func classification(
        of kind: RoomWallOpeningKind
    ) -> (kind: String, label: String) {
        switch kind {
        case .singleSwingDoor, .doubleSwingDoor:
            return ("door", "Door")
        case .storefront, .driveThruWindow:
            return ("window", "Window")
        case .rxPassThrough, .casedPortal:
            return ("opening", "Opening")
        }
    }

    /// Column-major transform. Local X is `xAxis` in plan, local Y is world up, and local Z is
    /// Y crossed with X. That basis is right-handed for every plan direction.
    private static func transform(
        center: (x: Double, y: Double, z: Double),
        xAxis: (x: Double, z: Double)
    ) -> RoomTransform4x4 {
        RoomTransform4x4(columnMajorValues: [
            xAxis.x, 0, xAxis.z, 0,
            0, 1, 0, 0,
            -xAxis.z, 0, xAxis.x, 0,
            center.x, center.y, center.z, 1,
        ])
    }

    /// Re-expresses a plan contour relative to the element center, at the given local height.
    private static func contour(
        _ corners: [RoomArchitecturalPlanPoint],
        around center: RoomArchitecturalPlanPoint,
        height: Double
    ) -> [RoomPoint3D] {
        corners.map { corner in
            RoomPoint3D(x: corner.x - center.x, y: height, z: corner.z - center.z)
        }
    }
}

/// A plan segment with a unit direction along start to end.
private struct PlanSegment {
    let start: RoomArchitecturalPlanPoint
    let end: RoomArchitecturalPlanPoint
    let length: Double
    let axis: (x: Double, z: Double)

    init?(start: RoomArchitecturalPlanPoint, end: RoomArchitecturalPlanPoint) {
        let dx = end.x - start.x
        let dz = end.z - start.z
        let length = (dx * dx + dz * dz).squareRoot()
        guard length > 0 else {
            return nil
        }
        self.start = start
        self.end = end
        self.length = length
        axis = (x: dx / length, z: dz / length)
    }

    var midpoint: RoomArchitecturalPlanPoint {
        RoomArchitecturalPlanPoint(
            x: (start.x + end.x) / 2,
            z: (start.z + end.z) / 2
        )
    }

    func point(atDistance distance: Double) -> RoomArchitecturalPlanPoint {
        RoomArchitecturalPlanPoint(
            x: start.x + axis.x * distance,
            z: start.z + axis.z * distance
        )
    }
}

/// Axis-aligned plan bounds of a contour. The center and extents define an element's box.
private struct PlanBounds {
    let center: RoomArchitecturalPlanPoint
    let width: Double
    let depth: Double

    init?(_ corners: [RoomArchitecturalPlanPoint]) {
        guard let first = corners.first else {
            return nil
        }
        var minX = first.x
        var maxX = first.x
        var minZ = first.z
        var maxZ = first.z
        for corner in corners.dropFirst() {
            minX = Swift.min(minX, corner.x)
            maxX = Swift.max(maxX, corner.x)
            minZ = Swift.min(minZ, corner.z)
            maxZ = Swift.max(maxZ, corner.z)
        }
        center = RoomArchitecturalPlanPoint(x: (minX + maxX) / 2, z: (minZ + maxZ) / 2)
        width = maxX - minX
        depth = maxZ - minZ
    }
}
