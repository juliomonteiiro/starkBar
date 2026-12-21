import Foundation

struct MascotAnimationProfile: Equatable, Sendable {
    struct Rotation: Equatable, Sendable {
        var outer: CFTimeInterval
        var inner: CFTimeInterval
        var particle: CFTimeInterval
    }

    var rotation: Rotation?
    var pulseDuration: CFTimeInterval?
    var rippleDuration: CFTimeInterval?
    var glowOpacity: Float
    var nucleusOpacity: Float
    var showsScanArc: Bool = false
    var usesFlicker: Bool = false
    var animatesGeometry: Bool = false
    var morphsGeometry: Bool = false
    var playsCompletionBurst: Bool = false
    var jitters: Bool = false
    var haloBoost: CGFloat = 1
    var pulseDepth: Float = HologramTuning.defaultPulseDepth
    var ripplePeak: Float = HologramTuning.defaultRipplePeak
    var rippleReach: CGFloat = HologramTuning.defaultRippleReach

    var rotates: Bool {
        rotation != nil
    }

    static let idle = MascotAnimationProfile(
        rotation: Rotation(outer: 14, inner: 9, particle: 11),
        pulseDuration: 2.6,
        glowOpacity: 0.42,
        nucleusOpacity: 0.88,
        animatesGeometry: true
    )

    static let thinking = MascotAnimationProfile(
        rotation: Rotation(outer: 6, inner: 3.8, particle: 8),
        pulseDuration: 1.9,
        glowOpacity: 0.72,
        nucleusOpacity: 1,
        showsScanArc: true,
        animatesGeometry: true,
        morphsGeometry: true
    )

    static let working = MascotAnimationProfile(
        rotation: Rotation(outer: 1.5, inner: 0.9, particle: 2.4),
        pulseDuration: 0.55,
        glowOpacity: 0.9,
        nucleusOpacity: 1,
        showsScanArc: true,
        animatesGeometry: true,
        morphsGeometry: true
    )

    static let waiting = MascotAnimationProfile(
        pulseDuration: 0.9,
        rippleDuration: 1.5,
        glowOpacity: 0.9,
        nucleusOpacity: 1
    )

    static let completed = MascotAnimationProfile(
        rotation: Rotation(outer: 12, inner: 8, particle: 10),
        pulseDuration: 1.6,
        glowOpacity: 0.8,
        nucleusOpacity: 1,
        animatesGeometry: true,
        playsCompletionBurst: true
    )

    static let error = MascotAnimationProfile(
        pulseDuration: 0.42,
        glowOpacity: 0.95,
        nucleusOpacity: 1,
        usesFlicker: true,
        jitters: true
    )

    static let inactive = MascotAnimationProfile(
        rotation: Rotation(outer: 18, inner: 13, particle: 16),
        pulseDuration: 3.4,
        glowOpacity: 0.22,
        nucleusOpacity: 0.55,
        animatesGeometry: true
    )

    var staticVariant: MascotAnimationProfile {
        var result = self
        result.rotation = nil
        result.pulseDuration = nil
        result.rippleDuration = nil
        result.showsScanArc = false
        result.usesFlicker = false
        result.animatesGeometry = false
        result.morphsGeometry = false
        result.playsCompletionBurst = false
        result.jitters = false
        return result
    }

    static func preset(for state: AssistantState) -> MascotAnimationProfile {
        switch state {
        case .idle:
            return idle
        case .thinking:
            return thinking
        case .working:
            return working
        case .waiting:
            return waiting
        case .completed:
            return completed
        case .error:
            return error
        case .inactive:
            return inactive
        }
    }

    static func profile(
        for state: AssistantState,
        urgency: WaitUrgency = .calm,
        reduceMotion: Bool
    ) -> MascotAnimationProfile {
        let base = preset(for: state)
        let adjusted = state == .waiting ? base.adjusted(for: urgency) : base
        return reduceMotion ? adjusted.staticVariant : adjusted
    }
}
