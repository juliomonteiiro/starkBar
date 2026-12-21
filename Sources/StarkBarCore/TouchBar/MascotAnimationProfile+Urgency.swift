import Foundation

struct UrgencyTuning: Equatable, Sendable {
    var pulseFactor: CFTimeInterval
    var rippleFactor: CFTimeInterval
    var haloBoost: CGFloat
    var pulseDepth: Float
    var ripplePeak: Float
    var rippleReach: CGFloat

    static let calm = UrgencyTuning(
        pulseFactor: 1,
        rippleFactor: 1,
        haloBoost: 1,
        pulseDepth: HologramTuning.defaultPulseDepth,
        ripplePeak: HologramTuning.defaultRipplePeak,
        rippleReach: HologramTuning.defaultRippleReach
    )

    static let table: [WaitUrgency: UrgencyTuning] = [
        .calm: calm,
        .attention: UrgencyTuning(
            pulseFactor: 0.66,
            rippleFactor: 0.68,
            haloBoost: 1.7,
            pulseDepth: 0.38,
            ripplePeak: 1,
            rippleReach: 3.0
        ),
        .urgent: UrgencyTuning(
            pulseFactor: 0.38,
            rippleFactor: 0.42,
            haloBoost: 2.7,
            pulseDepth: 0.1,
            ripplePeak: 1,
            rippleReach: 3.3
        )
    ]

    static func tuning(for urgency: WaitUrgency) -> UrgencyTuning {
        table[urgency] ?? calm
    }
}

extension MascotAnimationProfile {
    func adjusted(for urgency: WaitUrgency) -> MascotAnimationProfile {
        let tuning = UrgencyTuning.tuning(for: urgency)
        var result = self
        result.pulseDuration = pulseDuration.map { $0 * tuning.pulseFactor }
        result.rippleDuration = rippleDuration.map { $0 * tuning.rippleFactor }
        result.haloBoost = tuning.haloBoost
        result.pulseDepth = tuning.pulseDepth
        result.ripplePeak = tuning.ripplePeak
        result.rippleReach = tuning.rippleReach
        return result
    }
}
