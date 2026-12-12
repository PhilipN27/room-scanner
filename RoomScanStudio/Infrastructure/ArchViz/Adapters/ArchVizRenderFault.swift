import Foundation

/// App-owned typed fault domain for rendering, Satin adaptation, UV parameterization,
/// offscreen image/media encoding, and snapshot projection.
/// Vendor, Metal, and C++ errors are always translated into these values before crossing boundaries.
enum ArchVizRenderFault: Error, Equatable, Sendable, LocalizedError {
    case metalDeviceUnavailable
    case satinContextCreationFailed(reason: String)
    case satinGeometryConversionFailed(meshName: String, reason: String)
    case satinMaterialCreationFailed(finishID: String, reason: String)
    case satinRenderBackendFailed(stage: String, reason: String)
    case invalidMeshInput(meshName: String, reason: String)
    case uvParameterizationFailed(meshName: String, reason: String)
    case uvAllocationFailed(meshName: String)
    case uvParameterizationCancelled(meshName: String)
    case uvOutputValidationFailed(meshName: String, reason: String)
    case unsupportedCapability(feature: String, reason: String)
    case cancelled(operation: String)
    case shaderCompilationFailed(function: String, reason: String)
    case textureCreationFailed(resourceID: String, reason: String)
    case pipelineCreationFailed(pipeline: String, reason: String)
    case accelerationStructureFailed(reason: String)
    case allocationFailed(resource: String, byteCount: Int)
    case commandBufferFailed(stage: String, reason: String)
    case imageWriterFailed(format: String, reason: String)
    case snapshotProjectionFailed(reason: String)
    case staleHeadRevision(expected: String, actual: String)
    case invalidRenderParameters(reason: String)
    case emptyOrInvalidOutput(reason: String)

    var errorDescription: String? {
        switch self {
        case .metalDeviceUnavailable:
            return "Metal rendering device is unavailable."
        case .satinContextCreationFailed(let reason):
            return "Failed to initialize render context: \(reason)"
        case .satinGeometryConversionFailed(let meshName, let reason):
            return "Failed to prepare render geometry '\(meshName)': \(reason)"
        case .satinMaterialCreationFailed(let finishID, let reason):
            return "Failed to prepare render material '\(finishID)': \(reason)"
        case .satinRenderBackendFailed(let stage, let reason):
            return "Render backend failed during \(stage): \(reason)"
        case .invalidMeshInput(let meshName, let reason):
            return "Invalid mesh input '\(meshName)': \(reason)"
        case .uvParameterizationFailed(let meshName, let reason):
            return "UV parameterization failed for '\(meshName)': \(reason)"
        case .uvAllocationFailed(let meshName):
            return "UV parameterization memory allocation failed for '\(meshName)'."
        case .uvParameterizationCancelled(let meshName):
            return "UV parameterization was cancelled for '\(meshName)'."
        case .uvOutputValidationFailed(let meshName, let reason):
            return "UV parameterization output validation failed for '\(meshName)': \(reason)"
        case .unsupportedCapability(let feature, let reason):
            return "Unsupported rendering capability '\(feature)': \(reason)"
        case .cancelled(let operation):
            return "Rendering operation '\(operation)' was cancelled."
        case .shaderCompilationFailed(let function, let reason):
            return "Metal shader '\(function)' failed: \(reason)"
        case .textureCreationFailed(let resourceID, let reason):
            return "Texture preparation failed for '\(resourceID)': \(reason)"
        case .pipelineCreationFailed(let pipeline, let reason):
            return "Render/compute pipeline '\(pipeline)' creation failed: \(reason)"
        case .accelerationStructureFailed(let reason):
            return "Metal acceleration structure operation failed: \(reason)"
        case .allocationFailed(let resource, let byteCount):
            return "GPU/CPU memory allocation failed for '\(resource)' (\(byteCount) bytes)."
        case .commandBufferFailed(let stage, let reason):
            return "Metal command buffer failed during \(stage): \(reason)"
        case .imageWriterFailed(let format, let reason):
            return "Image writer failed for \(format): \(reason)"
        case .snapshotProjectionFailed(let reason):
            return "Render snapshot projection failed: \(reason)"
        case .staleHeadRevision(let expected, let actual):
            return "Expected head revision '\(expected)' does not match current head '\(actual)'."
        case .invalidRenderParameters(let reason):
            return "Invalid render parameters: \(reason)"
        case .emptyOrInvalidOutput(let reason):
            return "Rendered output failed validation: \(reason)"
        }
    }
}
