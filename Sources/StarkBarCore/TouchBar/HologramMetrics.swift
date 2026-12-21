import CoreGraphics

enum HologramMetrics {
    static let grid: CGFloat = 30
    static let center = CGPoint(x: 15, y: 15)
    static let gridBounds = CGRect(x: 0, y: 0, width: 30, height: 30)

    static func clampedScale(_ scale: Double) -> CGFloat {
        CGFloat(PreferencesValidation.clamp(
            scale,
            to: AppearancePreferences.Limits.hologramScale,
            nonFiniteFallback: AppearancePreferences.Defaults.hologramScale
        ))
    }

    static func side(forScale scale: CGFloat) -> CGFloat {
        grid * scale
    }

    static let haloOutset: CGFloat = 1.2
    static let coreGlowDiameter: CGFloat = 10.2
    static let nucleusDiameter: CGFloat = 4.1
    static let sparkDiameter: CGFloat = 1.45
    static let glitchDiameterRatio: CGFloat = 0.95

    static let scanLineWidth: CGFloat = 1.2
    static let doneRingLineWidth: CGFloat = 1.7
    static let markLineWidth: CGFloat = 1.9
    static let rippleLineWidth: CGFloat = 1.0
    static let pingLineWidth: CGFloat = 0.9
    static let rippleRadius: CGFloat = 4.6

    static let scanArcStart: CGFloat = -.pi / 2.2
    static let scanArcSweep: CGFloat = .pi * 0.42
    static let doneRingStart: CGFloat = .pi / 2

    static let satelliteOrbitRadius: CGFloat = 13.9
    static let satelliteDotRadius: CGFloat = 1.05
}
