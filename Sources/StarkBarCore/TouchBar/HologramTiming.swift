import CoreGraphics
import Foundation

enum HologramTiming {
    static let transitionDuration: CFTimeInterval = 0.5
    static let crossfadeDuration: CFTimeInterval = 0.35

    static let markRevealDuration: CFTimeInterval = 0.35
    static let reducedMarkRevealDuration: CFTimeInterval = 0.25
    static let completedMarkDelay: CFTimeInterval = 0.5
    static let errorMarkDelay: CFTimeInterval = 0.1

    static let completionRingDuration: CFTimeInterval = 0.6
    static let completionBurstDelay: CFTimeInterval = 0.45
    static let completionBurstDuration: CFTimeInterval = 0.95
    static let completionFlashDelay: CFTimeInterval = 0.4
    static let completionFlashDuration: CFTimeInterval = 0.8

    static let pingRippleDuration: CFTimeInterval = 0.55
    static let pingFlashDuration: CFTimeInterval = 0.4
    static let escalationRippleDuration: CFTimeInterval = 0.7
    static let escalationFlashDuration: CFTimeInterval = 0.5

    static let minimumRotationDuration: CFTimeInterval = 0.2
    static let minimumScanDuration: CFTimeInterval = 0.65
    static let scanSpeedRatio: CFTimeInterval = 0.7
    static let jitterPeriod: CFTimeInterval = 1.1
    static let coreGlowPulseRatio: CFTimeInterval = 0.9

    static let decorationBaseRatio: CFTimeInterval = 2.4
    static let decorationBaseMinimum: CFTimeInterval = 0.6
    static let twinkleRatio: CFTimeInterval = 1.6
    static let flareMinimum: CFTimeInterval = 0.4
}
