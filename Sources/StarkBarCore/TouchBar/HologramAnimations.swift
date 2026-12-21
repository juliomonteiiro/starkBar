import AppKit
import QuartzCore

enum HologramAnimations {
    static func presenceAnimation(presenting: Bool, reducesMotion: Bool = false) -> CAAnimationGroup {
        let fade = CABasicAnimation(.opacity)
        fade.fromValue = presenting ? 0 : 1
        fade.toValue = presenting ? 1 : 0

        let group = CAAnimationGroup()
        group.duration = HologramTiming.transitionDuration
        group.timingFunction = CAMediaTimingFunction(name: presenting ? .easeOut : .easeIn)
        guard !reducesMotion else {
            group.animations = [fade]
            return group
        }

        let scale = CABasicAnimation(.scale)
        scale.fromValue = presenting ? HologramTuning.presenceEntranceScale : 1
        scale.toValue = presenting ? 1 : HologramTuning.hiddenContentScale
        group.animations = [fade, scale]
        return group
    }

    static func markReveal(delay: CFTimeInterval, reducesMotion: Bool) -> CABasicAnimation {
        let animation = CABasicAnimation(reducesMotion ? .opacity : .strokeEnd)
        animation.fromValue = 0
        animation.toValue = 1
        animation.duration = reducesMotion ? HologramTiming.reducedMarkRevealDuration : HologramTiming.markRevealDuration
        animation.beginTime = reducesMotion ? 0 : CACurrentMediaTime() + delay
        animation.fillMode = .backwards
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        return animation
    }

    static func ringDraw() -> CABasicAnimation {
        let animation = CABasicAnimation(.strokeEnd)
        animation.fromValue = 0
        animation.toValue = 1
        animation.duration = HologramTiming.completionRingDuration
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        return animation
    }

    static func rotation(from angle: CGFloat, duration: CFTimeInterval, clockwise: Bool) -> CABasicAnimation {
        precondition(
            duration >= HologramTiming.minimumRotationDuration,
            "Rotação mais rápida que \(HologramTiming.minimumRotationDuration) s: \(duration)"
        )
        let animation = CABasicAnimation(.rotationZ)
        animation.fromValue = angle
        animation.toValue = angle + (clockwise ? CGFloat.pi * 2 : -CGFloat.pi * 2)
        animation.duration = duration
        animation.repeatCount = .infinity
        animation.timingFunction = CAMediaTimingFunction(name: .linear)
        return animation
    }

    static func jitter() -> CAKeyframeAnimation {
        let animation = CAKeyframeAnimation(.rotationZ)
        animation.values = HologramTuning.jitterValues
        animation.keyTimes = HologramTuning.jitterKeyTimes.map { NSNumber(value: $0) }
        animation.duration = HologramTiming.jitterPeriod
        animation.repeatCount = .infinity
        animation.isAdditive = true
        return animation
    }

    static func rippleAnimation(duration: CFTimeInterval, peakOpacity: Float, endScale: CGFloat) -> CAAnimationGroup {
        let scale = CABasicAnimation(.scale)
        scale.fromValue = 1
        scale.toValue = endScale

        let fade = CAKeyframeAnimation(.opacity)
        fade.values = [0, peakOpacity, 0]
        fade.keyTimes = [0, 0.15, 1]

        let group = CAAnimationGroup()
        group.animations = [scale, fade]
        group.duration = duration
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        return group
    }

    static func scalePulse(
        values: [CGFloat],
        keyTimes: [Double],
        duration: CFTimeInterval,
        delay: CFTimeInterval = 0
    ) -> CAKeyframeAnimation {
        let animation = CAKeyframeAnimation(.scale)
        animation.values = values
        animation.keyTimes = keyTimes.map { NSNumber(value: $0) }
        animation.duration = duration
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        if delay > 0 {
            animation.beginTime = CACurrentMediaTime() + delay
            animation.fillMode = .backwards
        }
        return animation
    }

    static func corePulse(duration: CFTimeInterval, flicker: Bool) -> CAAnimation {
        if flicker {
            let animation = CAKeyframeAnimation(.opacity)
            animation.values = HologramTuning.flickerValues
            animation.keyTimes = HologramTuning.flickerKeyTimes.map { NSNumber(value: $0) }
            animation.duration = duration
            animation.repeatCount = .infinity
            return animation
        }

        let animation = CABasicAnimation(.scale)
        animation.fromValue = HologramTuning.corePulseLow
        animation.toValue = HologramTuning.corePulseHigh
        animation.duration = duration
        animation.autoreverses = true
        animation.repeatCount = .infinity
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        return animation
    }

    static func glowPulse(duration: CFTimeInterval, flicker: Bool, depth: Float) -> CAAnimation {
        let animation = CABasicAnimation(.opacity)
        animation.fromValue = flicker ? HologramTuning.flickerGlowFloor : depth
        animation.toValue = 1
        animation.duration = duration
        animation.autoreverses = true
        animation.repeatCount = .infinity
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        return animation
    }

    static func morph(
        _ keyPath: AnimationKeyPath = .path,
        from: CGPath,
        to: CGPath,
        duration: CFTimeInterval
    ) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath)
        animation.fromValue = from
        animation.toValue = to
        animation.duration = duration
        animation.autoreverses = true
        animation.repeatCount = .infinity
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        return animation
    }

    static func twinkle(duration: CFTimeInterval) -> CAKeyframeAnimation {
        let animation = CAKeyframeAnimation(.opacity)
        animation.values = HologramTuning.twinkleValues
        animation.keyTimes = HologramTuning.twinkleKeyTimes.map { NSNumber(value: $0) }
        animation.duration = duration
        animation.repeatCount = .infinity
        return animation
    }

    static func breathe(duration: CFTimeInterval) -> CABasicAnimation {
        let animation = CABasicAnimation(.scale)
        animation.fromValue = HologramTuning.flareScaleLow
        animation.toValue = HologramTuning.flareScaleHigh
        animation.duration = duration
        animation.autoreverses = true
        animation.repeatCount = .infinity
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        return animation
    }
}
