import Foundation

/// Validation for the lighting rig and saved cameras. Every rule names the exact path and reason
/// that rejected the value.
extension RoomArchitecturalSceneValidation {
    static func validateLightingRig(
        _ rig: RoomLightingRig,
        ceilings: [RoomArchitecturalCeiling],
        registry: RoomArchitecturalElementRegistry
    ) throws {
        try validateDaylight(rig.daylight)
        for troffer in rig.troffers {
            try validateTroffer(troffer, ceilings: ceilings, registry: registry)
        }
        for strip in rig.strips {
            try validateStrip(strip, registry: registry)
        }
        for pendant in rig.pendants {
            try validatePendant(pendant)
        }
    }

    static func validateSavedCamera(_ camera: RoomArchitecturalCamera) throws {
        let base = "savedCameras[\(camera.id.rawValue)]"
        try requireText(
            camera.displayName,
            maximumLength: RoomArchitecturalSceneLimits.maximumDisplayNameLength,
            path: "\(base).displayName"
        )

        let position = camera.pose.position
        try requireBounded(position.x, "\(base).pose.position.x")
        try requireBounded(position.y, "\(base).pose.position.y")
        try requireBounded(position.z, "\(base).pose.position.z")
        try requirePositive(position.y, "\(base).pose.position.y")
        guard position.y <= RoomArchitecturalCamera.maximumHeightMeters else {
            throw fail("\(base).pose.position.y", .outOfRange)
        }

        let target = camera.pose.target
        try requireBounded(target.x, "\(base).pose.target.x")
        try requireBounded(target.y, "\(base).pose.target.y")
        try requireBounded(target.z, "\(base).pose.target.z")
        guard target != position else {
            throw fail("\(base).pose.target", .optionValueInvalid)
        }

        try requireFinite(camera.verticalLensShift, "\(base).verticalLensShift")
        guard abs(camera.verticalLensShift) <= RoomArchitecturalCamera.maximumLensShift else {
            throw fail("\(base).verticalLensShift", .outOfRange)
        }
    }

    // MARK: - Daylight

    private static func validateDaylight(_ daylight: RoomDaylightSettings) throws {
        let base = "lightingRig.daylight"
        try requireFinite(daylight.sunAzimuthDegrees, "\(base).sunAzimuthDegrees")
        guard daylight.sunAzimuthDegrees >= 0, daylight.sunAzimuthDegrees < 360 else {
            throw fail("\(base).sunAzimuthDegrees", .outOfRange)
        }
        try requireFinite(daylight.sunElevationDegrees, "\(base).sunElevationDegrees")
        guard (0...90).contains(daylight.sunElevationDegrees) else {
            throw fail("\(base).sunElevationDegrees", .outOfRange)
        }
    }

    // MARK: - Troffers

    /// A troffer must name an ACT ceiling, match that grid's module size, sit at the exact module
    /// center on the ceiling plane, and lie wholly inside the ceiling.
    private static func validateTroffer(
        _ troffer: RoomLightingTroffer,
        ceilings: [RoomArchitecturalCeiling],
        registry: RoomArchitecturalElementRegistry
    ) throws {
        let base = "lightingRig.troffers[\(troffer.id.rawValue)]"
        try registry.requireReference(troffer.ceilingID, expected: .ceiling, path: "\(base).ceilingID")
        guard let ceiling = ceilings.first(where: { $0.id == troffer.ceilingID }) else {
            throw RoomArchitecturalSceneError.danglingReference(path: "\(base).ceilingID", identifier: troffer.ceilingID.rawValue)
        }
        guard let expectedSize = RoomLightingRules.trofferSize(for: ceiling.variant) else {
            throw fail("\(base).ceilingID", .unsupportedVariant)
        }
        guard troffer.size == expectedSize else {
            throw fail("\(base).size", .unsupportedCombination)
        }

        try requireFinite(troffer.rotationRadians, "\(base).rotationRadians")
        guard troffer.rotationRadians == 0 else {
            throw fail("\(base).rotationRadians", .optionValueInvalid)
        }
        try requireBounded(troffer.center.x, "\(base).center.x")
        try requireBounded(troffer.center.z, "\(base).center.z")
        try requireBounded(troffer.elevationMeters, "\(base).elevationMeters")

        let module = RoomLightingModuleGeometry.rectangle(
            origin: RoomLightingModuleGeometry.origin(of: ceiling.footprint),
            pitch: RoomLightingRules.gridPitch(for: troffer.size),
            row: troffer.gridRow,
            column: troffer.gridColumn
        )
        let moduleCenter = RoomLightingModuleGeometry.center(of: module)
        guard RoomLightingModuleGeometry.isNear(troffer.center.x, moduleCenter.x),
              RoomLightingModuleGeometry.isNear(troffer.center.z, moduleCenter.z)
        else {
            throw fail("\(base).center", .offGridPlacement)
        }
        guard RoomLightingModuleGeometry.isNear(troffer.elevationMeters, ceiling.elevationMeters) else {
            throw fail("\(base).elevationMeters", .ceilingPlaneMismatch)
        }
        guard RoomLightingModuleGeometry.fits(module, in: ceiling.footprint) else {
            throw fail("\(base).center", .lightOutsideCeiling)
        }

        try validateColorTemperature(troffer.colorTemperatureKelvin, path: "\(base).colorTemperatureKelvin")
        try validateTargetLux(troffer.targetLux, base: base)
    }

    // MARK: - Strips and pendants

    /// Under-shelf and under-cabinet strips are 4000 K. An optional host must name a placed fixture.
    private static func validateStrip(_ strip: RoomLightingStrip, registry: RoomArchitecturalElementRegistry) throws {
        let base = "lightingRig.strips[\(strip.id.rawValue)]"
        try requireBounded(strip.start.x, "\(base).start.x")
        try requireBounded(strip.start.z, "\(base).start.z")
        try requireBounded(strip.end.x, "\(base).end.x")
        try requireBounded(strip.end.z, "\(base).end.z")
        try requireNonNegative(strip.elevationMeters, "\(base).elevationMeters")

        let length = ((strip.end.x - strip.start.x) * (strip.end.x - strip.start.x)
            + (strip.end.z - strip.start.z) * (strip.end.z - strip.start.z)).squareRoot()
        guard length > RoomArchitecturalPlanGeometry.lengthTolerance else {
            throw fail("\(base).end", .nonPositiveValue)
        }
        guard strip.colorTemperatureKelvin == RoomLightingRules.stripColorTemperatureKelvin else {
            throw fail("\(base).colorTemperatureKelvin", .optionValueInvalid)
        }
        if let host = strip.hostFixtureID {
            try registry.requireReference(host, expected: .fixture, path: "\(base).hostFixtureID")
        }
    }

    /// A pendant hangs from its cord, so its body bottom must stay at or above the floor.
    private static func validatePendant(_ pendant: RoomLightingPendant) throws {
        let base = "lightingRig.pendants[\(pendant.id.rawValue)]"
        try requireBounded(pendant.center.x, "\(base).center.x")
        try requireBounded(pendant.center.z, "\(base).center.z")
        try requireNonNegative(pendant.suspendedFromElevationMeters, "\(base).suspendedFromElevationMeters")
        try requireNonNegative(pendant.cordLengthMeters, "\(base).cordLengthMeters")
        try requirePositive(pendant.bodyDiameterMeters, "\(base).bodyDiameterMeters")
        try requirePositive(pendant.bodyHeightMeters, "\(base).bodyHeightMeters")
        try validateColorTemperature(pendant.colorTemperatureKelvin, path: "\(base).colorTemperatureKelvin")

        let bodyBottom = pendant.suspendedFromElevationMeters - pendant.cordLengthMeters - pendant.bodyHeightMeters
        guard bodyBottom >= -RoomArchitecturalPlanGeometry.lengthTolerance else {
            throw fail("\(base).suspendedFromElevationMeters", .pendantBelowFloor)
        }
    }

    // MARK: - Photometry

    private static func validateColorTemperature(_ kelvin: Int, path: String) throws {
        guard RoomLightingRules.colorTemperatureKelvinRange.contains(kelvin) else {
            throw fail(path, .outOfRange)
        }
    }

    private static func validateTargetLux(_ lux: RoomLightingTargetLux, base: String) throws {
        let minimumPath = "\(base).targetLux.minimumLux"
        let maximumPath = "\(base).targetLux.maximumLux"
        try requireFinite(lux.minimumLux, minimumPath)
        guard lux.minimumLux > 0 else {
            throw fail(minimumPath, .nonPositiveValue)
        }
        try requireFinite(lux.maximumLux, maximumPath)
        guard lux.maximumLux >= lux.minimumLux, lux.maximumLux <= RoomLightingRules.maximumTargetLux else {
            throw fail(maximumPath, .outOfRange)
        }
    }
}
