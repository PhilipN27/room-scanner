import Foundation

/// Typed failures for polygon extrusion. Extrusion checks the footprint and every parameter before
/// it builds output, so a failed call never returns a partial mesh.
public enum RoomNeutralPolygonError: Error, Equatable, Sendable {
    case tooFewCorners(path: String)
    case duplicateVertex(path: String)
    case degenerateArea(path: String)
    case selfIntersection(path: String)
    case holeOutsideContour(path: String)
    case holesOverlap(path: String)
    case nonFiniteValue(path: String)
    case coordinateOutOfRange(path: String)
    case limitExceeded(path: String)
    case nonPositiveThickness(path: String)
    case invalidPolygon(path: String)
    /// The triangulation did not cover the footprint exactly. Validated input does not report this.
    case triangulationFailed(path: String)
    /// The built solid failed the closed, outward-wound, volume check. Validated input does not report this.
    case solidVerificationFailed(path: String)
}

extension RoomNeutralPolygonError {
    /// Maps a footprint failure from the shared scene validator onto extrusion errors.
    init(sceneError: RoomArchitecturalSceneError) {
        switch sceneError {
        case let .invalid(path, reason):
            switch reason {
            case .polygonTooFewCorners: self = .tooFewCorners(path: path)
            case .polygonDuplicateVertex: self = .duplicateVertex(path: path)
            case .polygonDegenerate: self = .degenerateArea(path: path)
            case .polygonSelfIntersecting: self = .selfIntersection(path: path)
            case .holeOutsideContour: self = .holeOutsideContour(path: path)
            case .holesOverlap: self = .holesOverlap(path: path)
            case .nonFiniteValue: self = .nonFiniteValue(path: path)
            case .outOfRange: self = .coordinateOutOfRange(path: path)
            default: self = .invalidPolygon(path: path)
            }
        case let .limitExceeded(path):
            self = .limitExceeded(path: path)
        default:
            self = .invalidPolygon(path: "footprint")
        }
    }
}
