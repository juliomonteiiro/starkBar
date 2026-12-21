import CoreGraphics
import Foundation

enum HologramTuning {
    static let haloCenterAlpha: CGFloat = 0.16
    static let haloMiddleAlpha: CGFloat = 0.05
    static let haloCenterCap: CGFloat = 0.5
    static let haloMiddleCap: CGFloat = 0.2
    static let haloLocations: [Double] = [0, 0.3, 0.7]

    static let coreGlowAlpha: CGFloat = 0.7
    static let coreGlowBoostWeight: CGFloat = 0.25
    static let coreGlowMiddleAlpha: CGFloat = 0.28
    static let coreGlowLocations: [Double] = [0, 0.4, 0.7]

    static let nucleusStart = CGPoint(x: 0.38, y: 0.34)
    static let gradientEnd = CGPoint(x: 1, y: 1)
    static let gradientCenter = CGPoint(x: 0.5, y: 0.5)

    static let strokeGlowOpacity: Float = 0.8
    static let strokeGlowRadius: CGFloat = 0.9

    static let glowStepsPerUnit = 20.0

    static func scaledAlpha(_ alpha: CGFloat, glow: CGFloat, cap: CGFloat = 1) -> CGFloat {
        min(alpha * glow, min(cap * glow, 1))
    }

    static func scaledOpacity(_ opacity: Float, glow: CGFloat) -> Float {
        min(opacity * Float(glow), 1)
    }

    static let hiddenContentScale: CGFloat = 0.7
    static let presenceEntranceScale: CGFloat = 0.55

    static let corePulseLow: CGFloat = 0.92
    static let corePulseHigh: CGFloat = 1.08
    static let flickerGlowFloor: Float = 0.28
    static let flickerValues: [Float] = [1, 0.32, 0.94, 0.4, 1]
    static let flickerKeyTimes: [Double] = [0, 0.16, 0.4, 0.68, 1]

    static let jitterValues: [CGFloat] = [0, 0.16, -0.14, 0.1, -0.06, 0, 0]
    static let jitterKeyTimes: [Double] = [0, 0.08, 0.16, 0.24, 0.32, 0.4, 1]

    static let pingPeak: Float = 0.85
    static let pingReach: CGFloat = 2.5
    static let escalationPeak: Float = 1
    static let escalationReach: CGFloat = 3.2
    static let completionBurstPeak: Float = 1
    static let completionBurstReach: CGFloat = 2.9

    static let pingFlashScales: [CGFloat] = [1, 1.35, 1]
    static let escalationFlashScales: [CGFloat] = [1, 1.6, 1]
    static let completionFlashScales: [CGFloat] = [0.7, 1.55, 1]
    static let quickFlashKeyTimes: [Double] = [0, 0.3, 1]
    static let completionFlashKeyTimes: [Double] = [0, 0.45, 1]

    static let defaultPulseDepth: Float = 0.55
    static let defaultRipplePeak: Float = 0.9
    static let defaultRippleReach: CGFloat = 2.7

    static let flareScaleLow: CGFloat = 0.78
    static let flareScaleHigh: CGFloat = 1.18
    static let twinkleValues: [Float] = [0.35, 1, 0.5, 0.9, 0.35]
    static let twinkleKeyTimes: [Double] = [0, 0.25, 0.5, 0.78, 1]

    static let satelliteShadowOpacity: Float = 0.95
    static let satelliteShadowRadius: CGFloat = 1.6
    static let satelliteEmphasizedShadowRadius: CGFloat = 2.8
    static let satelliteEmphasisScale: CGFloat = 1.55
    static let satelliteEmphasisBlend: CGFloat = 0.65
    static let satelliteHiddenScale: CGFloat = 0.25
    static let satelliteFadeDuration: CFTimeInterval = 0.4
    static let satellitePeriods: [CFTimeInterval] = [9, 11.5, 13, 10]
}
