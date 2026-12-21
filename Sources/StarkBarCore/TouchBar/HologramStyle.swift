import CoreGraphics
import Foundation

struct HologramStyle: Equatable, Sendable {
    static let standard = HologramStyle()

    var glowIntensity: Double
    var accent: AccentColor?
    var restsWhenIdle: Bool

    init(
        glowIntensity: Double = AppearancePreferences.Defaults.glowIntensity,
        accent: AccentColor? = nil,
        restsWhenIdle: Bool = false
    ) {
        self.glowIntensity = Self.clampedGlow(glowIntensity)
        self.accent = accent
        self.restsWhenIdle = restsWhenIdle
    }

    init(preferences: StarkBarPreferences, mascot: MascotKind, restsWhenIdle: Bool? = nil) {
        self.init(
            glowIntensity: preferences.appearance.glowIntensity,
            accent: preferences[agent: mascot].accentColor,
            restsWhenIdle: restsWhenIdle ?? preferences.touchBar.showsIdleAgents
        )
    }

    var glow: CGFloat {
        CGFloat(glowIntensity)
    }

    private static func clampedGlow(_ value: Double) -> Double {
        let clamped = PreferencesValidation.clamp(
            value,
            to: AppearancePreferences.Limits.glowIntensity,
            nonFiniteFallback: AppearancePreferences.Defaults.glowIntensity
        )
        return (clamped * HologramTuning.glowStepsPerUnit).rounded() / HologramTuning.glowStepsPerUnit
    }
}
