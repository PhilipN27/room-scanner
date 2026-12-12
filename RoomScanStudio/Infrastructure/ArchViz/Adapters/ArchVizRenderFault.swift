import Foundation

/// App-owned typed fault domain for rendering, Satin adaptation, and UV parameterization.
/// Vendor and C++ errors are always translated into these values before crossing the adapter boundary.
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
        }
    }
}
