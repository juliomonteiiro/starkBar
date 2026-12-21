import AppKit
import QuartzCore

struct GlitchTargets {
    var content: CALayer
    var shaking: [CALayer]
    var core: CALayer
}

@MainActor
final class GlitchEffect {
    static let duration: CFTimeInterval = 0.6
    static let peakOpacity: Float = 0.95
    static let reducedDuration: CFTimeInterval = 0.3
    static let reducedPeakOpacity: Float = 0.6
    private static let coreFlashScales: [CGFloat] = [1, 1.7, 0.9, 1.5, 1]
    private static let coreFlashKeyTimes: [Double] = [0, 0.2, 0.45, 0.7, 1]

    let layer = CAGradientLayer()

    init() {
        layer.type = .radial
        layer.startPoint = HologramTuning.gradientCenter
        layer.endPoint = HologramTuning.gradientEnd
        layer.colors = [
            MascotPalette.glitchRed.cgColor(alpha: 1),
            MascotPalette.glitchRed.cgColor(alpha: 0.8),
            MascotPalette.glitchAmber.cgColor(alpha: 0.5),
            MascotPalette.glitchAmber.cgColor(alpha: 0)
        ]
        layer.locations = [0, 0.32, 0.65, 1]
        layer.opacity = 0
        let side = HologramMetrics.grid * HologramMetrics.glitchDiameterRatio
        layer.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        layer.position = HologramMetrics.center
    }

    var isPlaying: Bool {
        layer.hasAnimation(for: .glitchFlash)
    }

    func play(on targets: GlitchTargets, reducesMotion: Bool) {
        layer.removeAnimation(for: .glitchFlash)
        layer.add(Self.flash(reducesMotion: reducesMotion), for: .glitchFlash)
        guard !reducesMotion else {
            return
        }
        targets.content.removeAnimation(for: .glitchTremor)
        targets.content.add(Self.tremor(), for: .glitchTremor)
        for target in targets.shaking {
            target.removeAnimation(for: .glitchShake)
            target.add(Self.shake(), for: .glitchShake)
        }
        targets.core.removeAnimation(for: .glitchCore)
        targets.core.add(Self.coreFlash(), for: .glitchCore)
    }

    func cancel(on targets: GlitchTargets) {
        layer.removeAnimation(for: .glitchFlash)
        targets.content.removeAnimation(for: .glitchTremor)
        targets.shaking.forEach { $0.removeAnimation(for: .glitchShake) }
        targets.core.removeAnimation(for: .glitchCore)
    }

    static func flash(reducesMotion: Bool) -> CAKeyframeAnimation {
        let animation = CAKeyframeAnimation(.opacity)
        if reducesMotion {
            animation.values = [0, reducedPeakOpacity, 0]
            animation.keyTimes = [0, 0.35, 1]
            animation.duration = reducedDuration
            return animation
        }
        animation.values = [0, peakOpacity, 0.25, 0.85, 0.1, 0.55, 0]
        animation.keyTimes = [0, 0.1, 0.25, 0.4, 0.6, 0.78, 1]
        animation.duration = duration
        return animation
    }

    private static func tremor() -> CAKeyframeAnimation {
        let animation = CAKeyframeAnimation(.translationX)
        animation.values = [0, -1.3, 1.4, -1.1, 1.2, -0.8, 0.6, -0.3, 0]
        animation.keyTimes = [0, 0.12, 0.25, 0.38, 0.5, 0.62, 0.75, 0.88, 1]
        animation.duration = duration
        animation.isAdditive = true
        return animation
    }

    private static func shake() -> CAKeyframeAnimation {
        let animation = CAKeyframeAnimation(.rotationZ)
        animation.values = [0, 0.22, -0.2, 0.16, -0.12, 0.07, 0]
        animation.keyTimes = [0, 0.15, 0.32, 0.5, 0.68, 0.84, 1]
        animation.duration = duration
        animation.isAdditive = true
        return animation
    }

    private static func coreFlash() -> CAKeyframeAnimation {
        HologramAnimations.scalePulse(values: coreFlashScales, keyTimes: coreFlashKeyTimes, duration: duration)
    }
}
