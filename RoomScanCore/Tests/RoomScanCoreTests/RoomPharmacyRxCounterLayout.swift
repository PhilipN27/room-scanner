import Foundation
@testable import RoomScanCore

/// A catalog-style Rx counter whose lengths are canonical meters, so a test can name a representable neighbour of an
/// approved boundary. Only `catalog` converts inches, through the test support's exact conversion.
struct RoomPharmacyRxCounterLayout {
    var shape: RoomPharmacyRxCounterShape = .straight
    var run: Double = 0
    var returnLength: Double?
    var depth: Double = 0
    var transaction: Double = 0
    var start: Double = 0
    var width: Double = 0
    var height: Double = 0
    var approach: Double = 0
    var knee: Double = 0
    var kneeDepth: Double = 0
    var storage: Double = 0
    var divider: Double = 0

    var variant: RoomPharmacyRxCounterVariant {
        RoomPharmacyRxCounterVariant(
            shape: shape,
            runLengthMeters: run,
            returnLengthMeters: returnLength,
            depthMeters: depth,
            transactionLevelMeters: transaction,
            accessibleSection: RoomPharmacyAccessibleSection(
                startMeters: start,
                widthMeters: width,
                heightMeters: height,
                approachDepthMeters: approach,
                kneeClearanceDepthMeters: kneeDepth,
                kneeClearanceHeightMeters: knee
            ),
            privacyDividerHeightMeters: divider,
            storageDepthMeters: storage
        )
    }

    /// The catalog-style counter: a 96-inch run, a 36-inch section at the left end, a 34-inch top with a 27-inch knee
    /// 11 inches deep, a 24-inch depth, 13 inches of storage, and a 60-inch divider. The return leg of an L is 48 inches
    /// unless `returnInches` says otherwise.
    static func catalog(shape: RoomPharmacyRxCounterShape = .straight, returnInches: Double? = nil) throws -> RoomPharmacyRxCounterLayout {
        var layout = RoomPharmacyRxCounterLayout()
        layout.shape = shape
        layout.run = try RoomPharmacyAssemblyTestSupport.inch(96)
        layout.returnLength = try returnInches.map { try RoomPharmacyAssemblyTestSupport.inch($0) }
        layout.depth = try RoomPharmacyAssemblyTestSupport.inch(24)
        layout.transaction = try RoomPharmacyAssemblyTestSupport.inch(42)
        layout.width = try RoomPharmacyAssemblyTestSupport.inch(36)
        layout.height = try RoomPharmacyAssemblyTestSupport.inch(34)
        layout.approach = try RoomPharmacyAssemblyTestSupport.inch(48)
        layout.knee = try RoomPharmacyAssemblyTestSupport.inch(27)
        layout.kneeDepth = try RoomPharmacyAssemblyTestSupport.inch(11)
        layout.storage = try RoomPharmacyAssemblyTestSupport.inch(13)
        layout.divider = try RoomPharmacyAssemblyTestSupport.inch(60)
        return layout
    }
}
