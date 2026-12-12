import Foundation
import simd
import RoomScanCore

/// Distinguishes interactive viewport rendering from offline final renders.
/// Offline final renders always exclude transient capture ghost underlays while preserving
/// the exact same composed geometry, materials, lights, and head/scene identity.
enum ArchVizRenderPurpose: String, Codable, Sendable, Equatable {
    case viewport
    case offlineFinalRender
}

/// Filmic/linear tone-mapping operator applied when resolving linear HDR radiance to display sRGB.
enum ArchVizToneMappingMode: String, CaseIterable, Codable, Sendable, Equatable {
    case agx
    case aces
    case linear

    var shaderIndex: Float {
        switch self {
        case .agx: return 0.0
        case .aces: return 1.0
        case .linear: return 2.0
        }
    }
}

/// Authoritative identity of the composed scene head projected into a render snapshot.
/// Transient viewing controls (camera navigation, ghost opacity, tone-map preview, or viewport vs offline purpose)
/// never alter this identity.
struct ArchVizRenderSnapshotIdentity: Equatable, Sendable {
    let projectID: String?
    let roomID: String?
    let headRevisionID: String
    let sceneID: String
    let sceneDigest: String
    let neutralSceneDigest: String
}

/// Transient capture ghost underlay controls for interactive verification.
/// Never serialized into `RoomArchitecturalScene` and always excluded from `.offlineFinalRender`.
struct ArchVizGhostUnderlaySettings: Equatable, Sendable {
    static let opacityRange: ClosedRange<Float> = 0.15...1.00

    let isVisible: Bool
    let opacity: Float
    let mesh: RoomMeshPLYMesh?

    init(isVisible: Bool, opacity: Float, mesh: RoomMeshPLYMesh?) throws {
        guard opacity.isFinite else {
            throw ArchVizRenderFault.invalidRenderParameters(reason: "ghost underlay opacity must be finite")
        }
        if isVisible {
            guard Self.opacityRange.contains(opacity) else {
                throw ArchVizRenderFault.invalidRenderParameters(
                    reason: "visible ghost underlay opacity \(opacity) must lie within \(Self.opacityRange.lowerBound)...\(Self.opacityRange.upperBound)"
                )
            }
            if let mesh {
                guard !mesh.vertices.isEmpty, !mesh.faces.isEmpty, mesh.faces.count % 3 == 0 else {
                    throw ArchVizRenderFault.invalidMeshInput(
                        meshName: "capture-ghost",
                        reason: "ghost underlay mesh must contain triangle faces"
                    )
                }
                guard mesh.colors.isEmpty || mesh.colors.count == mesh.vertices.count else {
                    throw ArchVizRenderFault.invalidMeshInput(
                        meshName: "capture-ghost",
                        reason: "ghost underlay color count must match vertex count"
                    )
                }
                guard mesh.normals.isEmpty || mesh.normals.count == mesh.vertices.count else {
                    throw ArchVizRenderFault.invalidMeshInput(
                        meshName: "capture-ghost",
                        reason: "ghost underlay normal count must match vertex count"
                    )
                }
            }
        }
        self.isVisible = isVisible
        self.opacity = opacity
        self.mesh = mesh
    }
}

/// Immutable camera parameters supporting both uncorrected perspective and architectural two-point
/// vertical perspective correction (tilt-shift lens leveling that preserves camera position and target).
struct ArchVizRenderCamera: Equatable, Sendable {
    static let fullFrameSensorHeightMillimeters: Double = 24.0

    let position: SIMD3<Double>
    let target: SIMD3<Double>
    let focalLengthMillimeters: Double
    let verticalCorrection: RoomCameraVerticalCorrection
    let verticalLensShift: Double
    let nearPlane: Double
    let farPlane: Double

    init(
        position: SIMD3<Double>,
        target: SIMD3<Double>,
        focalLengthMillimeters: Double = Double(RoomCameraFocalLength.millimeters28.rawValue),
        verticalCorrection: RoomCameraVerticalCorrection = .twoPoint,
        verticalLensShift: Double = 0.0,
        nearPlane: Double = 0.05,
        farPlane: Double = 100.0
    ) throws {
        let scalars = [
            position.x, position.y, position.z,
            target.x, target.y, target.z,
            focalLengthMillimeters, verticalLensShift, nearPlane, farPlane
        ]
        guard scalars.allSatisfy(\.isFinite) else {
            throw ArchVizRenderFault.invalidRenderParameters(reason: "camera contains non-finite parameters")
        }
        guard focalLengthMillimeters > 0 else {
            throw ArchVizRenderFault.invalidRenderParameters(reason: "camera focal length must be positive")
        }
        guard (-RoomArchitecturalCamera.maximumLensShift...RoomArchitecturalCamera.maximumLensShift).contains(verticalLensShift) else {
            throw ArchVizRenderFault.invalidRenderParameters(reason: "vertical lens shift must lie in -1...1")
        }
        guard nearPlane > 0, farPlane > nearPlane else {
            throw ArchVizRenderFault.invalidRenderParameters(reason: "camera near/far planes are invalid")
        }
        let delta = target - position
        let dist = simd_length(delta)
        guard dist > 1e-4 else {
            throw ArchVizRenderFault.invalidRenderParameters(reason: "camera position and target coincide")
        }
        if verticalCorrection == .twoPoint {
            let horizDist = hypot(delta.x, delta.z)
            guard horizDist > 1e-4 else {
                throw ArchVizRenderFault.invalidRenderParameters(
                    reason: "two-point vertical correction requires nonzero horizontal viewing distance"
                )
            }
        }
        self.position = position
        self.target = target
        self.focalLengthMillimeters = focalLengthMillimeters
        self.verticalCorrection = verticalCorrection
        self.verticalLensShift = verticalLensShift
        self.nearPlane = nearPlane
        self.farPlane = farPlane
    }

    init(savedCamera: RoomArchitecturalCamera, nearPlane: Double = 0.05, farPlane: Double = 100.0) throws {
        try self.init(
            position: SIMD3<Double>(savedCamera.pose.position.x, savedCamera.pose.position.y, savedCamera.pose.position.z),
            target: SIMD3<Double>(savedCamera.pose.target.x, savedCamera.pose.target.y, savedCamera.pose.target.z),
            focalLengthMillimeters: Double(savedCamera.focalLength.rawValue),
            verticalCorrection: savedCamera.verticalCorrection,
            verticalLensShift: savedCamera.verticalLensShift,
            nearPlane: nearPlane,
            farPlane: farPlane
        )
    }

    func withVerticalCorrection(_ correction: RoomCameraVerticalCorrection) throws -> ArchVizRenderCamera {
        try ArchVizRenderCamera(
            position: position,
            target: target,
            focalLengthMillimeters: focalLengthMillimeters,
            verticalCorrection: correction,
            verticalLensShift: verticalLensShift,
            nearPlane: nearPlane,
            farPlane: farPlane
        )
    }

    /// Vertical field of view in radians derived from 35mm full-frame 24mm sensor height.
    var verticalFOVRadians: Double {
        2.0 * atan((Self.fullFrameSensorHeightMillimeters * 0.5) / focalLengthMillimeters)
    }

    /// Right-handed Y-up view matrix looking along -Z.
    /// In `.twoPoint` mode, the camera basis is leveled (`forward.y == 0`, `up == (0,1,0)`) while keeping
    /// the exact camera position; the vertical target offset is compensated in `projectionMatrix(aspectRatio:)`.
    func viewMatrix() -> simd_float4x4 {
        let eye = SIMD3<Double>(position.x, position.y, position.z)
        let worldUp = SIMD3<Double>(0, 1, 0)
        let rawDir = target - eye

        let forward: SIMD3<Double>
        let right: SIMD3<Double>
        let up: SIMD3<Double>

        switch verticalCorrection {
        case .twoPoint:
            let horiz = SIMD3<Double>(rawDir.x, 0, rawDir.z)
            forward = simd_normalize(horiz)
            right = simd_normalize(simd_cross(forward, worldUp))
            up = worldUp
        case .none:
            forward = simd_normalize(rawDir)
            let crossRight = simd_cross(forward, worldUp)
            if simd_length(crossRight) < 1e-6 {
                right = SIMD3<Double>(1, 0, 0)
            } else {
                right = simd_normalize(crossRight)
            }
            up = simd_cross(right, forward)
        }

        let r = SIMD3<Float>(Float(right.x), Float(right.y), Float(right.z))
        let u = SIMD3<Float>(Float(up.x), Float(up.y), Float(up.z))
        let f = SIMD3<Float>(Float(forward.x), Float(forward.y), Float(forward.z))
        let e = SIMD3<Float>(Float(eye.x), Float(eye.y), Float(eye.z))

        let tx = -simd_dot(r, e)
        let ty = -simd_dot(u, e)
        let tz = simd_dot(f, e)

        return simd_float4x4(columns: (
            SIMD4<Float>(r.x, u.x, -f.x, 0),
            SIMD4<Float>(r.y, u.y, -f.y, 0),
            SIMD4<Float>(r.z, u.z, -f.z, 0),
            SIMD4<Float>(tx, ty, tz, 1)
        ))
    }

    /// Right-handed Metal perspective matrix mapping view Z in [-near, -far] to NDC Z in [0, 1].
    /// In `.twoPoint` mode, applies exact vertical frustum shift so world `target` remains framed
    /// while every world-space vertical edge projects to constant NDC X.
    func projectionMatrix(aspectRatio: Float) -> simd_float4x4 {
        let fy = Float(1.0 / tan(verticalFOVRadians * 0.5))
        let fx = fy / max(aspectRatio, 1e-4)
        let near = Float(nearPlane)
        let far = Float(farPlane)

        let col2Y: Float
        switch verticalCorrection {
        case .twoPoint:
            let dy = target.y - position.y
            let dHoriz = max(hypot(target.x - position.x, target.z - position.z), 1e-6)
            col2Y = fy * Float(dy / dHoriz) - Float(2.0 * verticalLensShift)
        case .none:
            col2Y = -Float(2.0 * verticalLensShift)
        }

        let zz = far / (near - far)
        let zw = (far * near) / (near - far)

        return simd_float4x4(columns: (
            SIMD4<Float>(fx, 0, 0, 0),
            SIMD4<Float>(0, fy, 0, 0),
            SIMD4<Float>(0, col2Y, zz, -1),
            SIMD4<Float>(0, 0, zw, 0)
        ))
    }

    func viewProjectionMatrix(aspectRatio: Float) -> simd_float4x4 {
        projectionMatrix(aspectRatio: aspectRatio) * viewMatrix()
    }

    /// Projects a world-space point into image pixel coordinates (origin top-left, +X right, +Y down) and depth.
    func projectWorldPoint(_ point: SIMD3<Double>, width: Int, height: Int) -> SIMD3<Float> {
        let aspect = Float(width) / Float(max(height, 1))
        let vp = viewProjectionMatrix(aspectRatio: aspect)
        let clip = vp * SIMD4<Float>(Float(point.x), Float(point.y), Float(point.z), 1.0)
        let invW = abs(clip.w) > 1e-7 ? (1.0 / clip.w) : 0.0
        let ndcX = clip.x * invW
        let ndcY = clip.y * invW
        let ndcZ = clip.z * invW
        let px = (ndcX * 0.5 + 0.5) * Float(width)
        let py = (0.5 - ndcY * 0.5) * Float(height)
        return SIMD3<Float>(px, py, ndcZ)
    }
}

/// Shared immutable render snapshot projected from one composed `RoomArchitecturalScene` head.
/// Both the interactive viewport and offline media jobs consume this exact structure.
struct ArchVizRenderSnapshot: Equatable, Sendable {
    let identity: ArchVizRenderSnapshotIdentity
    let purpose: ArchVizRenderPurpose
    let neutralScene: RoomNeutralSceneOutput
    let materialsByID: [RoomArchitecturalIdentifier: RoomPBRMaterial]
    let lightingRig: RoomLightingRig
    let camera: ArchVizRenderCamera
    let toneMapping: ArchVizToneMappingMode
    let exposureEV: Float
    let sunEnabled: Bool
    let environmentIntensity: Float
    let environmentRotationRadians: Float
    let environmentOverride: RoomHDRI?
    let ghostUnderlay: ArchVizGhostUnderlaySettings?

    var effectiveHDRI: RoomHDRI {
        environmentOverride ?? lightingRig.daylight.hdri
    }

    /// Final renders always exclude transient capture ghost underlays even if supplied in settings.
    var effectiveGhostUnderlay: ArchVizGhostUnderlaySettings? {
        guard purpose == .viewport,
              let ghostUnderlay,
              ghostUnderlay.isVisible,
              let mesh = ghostUnderlay.mesh,
              !mesh.vertices.isEmpty,
              !mesh.faces.isEmpty else {
            return nil
        }
        return ghostUnderlay
    }

    /// Projects an equivalent offline final-render snapshot with identical head/scene identity,
    /// composed geometry, materials, and lighting, while excluding transient ghost underlay.
    func forOfflineFinalRender() -> ArchVizRenderSnapshot {
        ArchVizRenderSnapshot(
            identity: identity,
            purpose: .offlineFinalRender,
            neutralScene: neutralScene,
            materialsByID: materialsByID,
            lightingRig: lightingRig,
            camera: camera,
            toneMapping: toneMapping,
            exposureEV: exposureEV,
            sunEnabled: sunEnabled,
            environmentIntensity: environmentIntensity,
            environmentRotationRadians: environmentRotationRadians,
            environmentOverride: environmentOverride,
            ghostUnderlay: ghostUnderlay
        )
    }

    /// Produces a snapshot with transient viewport overrides while keeping authoritative identity intact.
    func withTransientControls(
        purpose: ArchVizRenderPurpose? = nil,
        camera: ArchVizRenderCamera? = nil,
        toneMapping: ArchVizToneMappingMode? = nil,
        exposureEV: Float? = nil,
        sunEnabled: Bool? = nil,
        environmentIntensity: Float? = nil,
        environmentRotationRadians: Float? = nil,
        environmentOverride: RoomHDRI?? = nil,
        ghostUnderlay: ArchVizGhostUnderlaySettings?? = nil
    ) -> ArchVizRenderSnapshot {
        ArchVizRenderSnapshot(
            identity: identity,
            purpose: purpose ?? self.purpose,
            neutralScene: neutralScene,
            materialsByID: materialsByID,
            lightingRig: lightingRig,
            camera: camera ?? self.camera,
            toneMapping: toneMapping ?? self.toneMapping,
            exposureEV: exposureEV ?? self.exposureEV,
            sunEnabled: sunEnabled ?? self.sunEnabled,
            environmentIntensity: environmentIntensity ?? self.environmentIntensity,
            environmentRotationRadians: environmentRotationRadians ?? self.environmentRotationRadians,
            environmentOverride: environmentOverride ?? self.environmentOverride,
            ghostUnderlay: ghostUnderlay ?? self.ghostUnderlay
        )
    }
}

/// Projects an immutable `ArchVizRenderSnapshot` from either an in-memory `RoomArchitecturalScene`
/// or a persisted `RoomProjectPackage` verified against an expected head revision ID.
enum ArchVizRenderSnapshotBuilder {
    static func makeSnapshot(
        from scene: RoomArchitecturalScene,
        headRevisionID: String,
        projectID: String? = nil,
        roomID: String? = nil,
        purpose: ArchVizRenderPurpose = .viewport,
        camera: ArchVizRenderCamera,
        toneMapping: ArchVizToneMappingMode = .agx,
        exposureEV: Float = 0.0,
        sunEnabled: Bool = true,
        environmentIntensity: Float = 1.0,
        environmentRotationRadians: Float = 0.0,
        environmentOverride: RoomHDRI? = nil,
        ghostUnderlay: ArchVizGhostUnderlaySettings? = nil
    ) throws -> ArchVizRenderSnapshot {
        guard !headRevisionID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ArchVizRenderFault.snapshotProjectionFailed(reason: "headRevisionID must not be empty")
        }
        guard exposureEV.isFinite, environmentIntensity.isFinite, environmentIntensity >= 0,
              environmentRotationRadians.isFinite else {
            throw ArchVizRenderFault.invalidRenderParameters(reason: "lighting/exposure parameters must be finite")
        }

        let sceneDigest: String
        let neutralScene: RoomNeutralSceneOutput
        let effectiveMaterials: [RoomPBRMaterial]
        do {
            sceneDigest = try RoomArchitecturalSceneCodec.sha256(of: scene)
            neutralScene = try RoomNeutralSceneGenerator.generate(scene)
            effectiveMaterials = try RoomArchitecturalMaterialCompatibility.effectiveMaterials(for: scene)
        } catch {
            throw ArchVizRenderFault.snapshotProjectionFailed(reason: error.localizedDescription)
        }

        let materialsByID = Dictionary(uniqueKeysWithValues: effectiveMaterials.map { ($0.id, $0) })
        let lightingRig = scene.lightingRig ?? RoomLightingRig(
            daylight: RoomLightingRules.defaultDaylight,
            troffers: [],
            strips: [],
            pendants: []
        )
        let identity = ArchVizRenderSnapshotIdentity(
            projectID: projectID,
            roomID: roomID,
            headRevisionID: headRevisionID,
            sceneID: scene.sceneID.rawValue,
            sceneDigest: sceneDigest,
            neutralSceneDigest: neutralScene.digest
        )

        return ArchVizRenderSnapshot(
            identity: identity,
            purpose: purpose,
            neutralScene: neutralScene,
            materialsByID: materialsByID,
            lightingRig: lightingRig,
            camera: camera,
            toneMapping: toneMapping,
            exposureEV: exposureEV,
            sunEnabled: sunEnabled,
            environmentIntensity: environmentIntensity,
            environmentRotationRadians: environmentRotationRadians,
            environmentOverride: environmentOverride,
            ghostUnderlay: ghostUnderlay
        )
    }

    static func makeSnapshot(
        from package: RoomProjectPackage,
        expectedHeadRevisionID: String,
        purpose: ArchVizRenderPurpose = .viewport,
        camera: ArchVizRenderCamera,
        toneMapping: ArchVizToneMappingMode = .agx,
        exposureEV: Float = 0.0,
        sunEnabled: Bool = true,
        environmentIntensity: Float = 1.0,
        environmentRotationRadians: Float = 0.0,
        environmentOverride: RoomHDRI? = nil,
        ghostUnderlay: ArchVizGhostUnderlaySettings? = nil
    ) throws -> ArchVizRenderSnapshot {
        let actualHead = package.manifest.headRevisionID
        guard actualHead == expectedHeadRevisionID else {
            throw ArchVizRenderFault.staleHeadRevision(expected: expectedHeadRevisionID, actual: actualHead)
        }
        guard let headRevision = package.revisions.first(where: { $0.manifest.revisionID == actualHead }),
              let scene = headRevision.architecturalScene else {
            throw ArchVizRenderFault.snapshotProjectionFailed(
                reason: "head revision '\(actualHead)' does not contain an architectural scene"
            )
        }
        return try makeSnapshot(
            from: scene,
            headRevisionID: actualHead,
            projectID: package.manifest.projectID,
            roomID: package.manifest.projectID,
            purpose: purpose,
            camera: camera,
            toneMapping: toneMapping,
            exposureEV: exposureEV,
            sunEnabled: sunEnabled,
            environmentIntensity: environmentIntensity,
            environmentRotationRadians: environmentRotationRadians,
            environmentOverride: environmentOverride,
            ghostUnderlay: ghostUnderlay
        )
    }
}
