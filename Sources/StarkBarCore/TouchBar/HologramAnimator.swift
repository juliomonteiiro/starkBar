import AppKit
import QuartzCore

@MainActor
final class HologramAnimator {
    private let stack: HologramLayerStack
    private(set) var isAnimating = false

    init(stack: HologramLayerStack) {
        self.stack = stack
    }

    func restart(profile: MascotAnimationProfile, state: AssistantState, reducesMotion: Bool) {
        let angles = stack.spinners.map { currentRotation(of: $0.layer) }
        stop()
        isAnimating = true

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (part, angle) in zip(stack.spinners, angles) {
            part.layer.setValue(angle, forKeyPath: AnimationKeyPath.rotationZ.rawValue)
        }
        CATransaction.commit()

        if let rotation = profile.rotation {
            for (part, angle) in zip(stack.spinners, angles) {
                guard let spin = part.spin, let base = Self.baseDuration(for: spin.clock, in: rotation) else {
                    continue
                }
                part.layer.add(
                    HologramAnimations.rotation(from: angle, duration: base * spin.speedMultiplier, clockwise: spin.clockwise),
                    for: .spin
                )
            }
            if profile.showsScanArc {
                let duration = max(HologramTiming.minimumScanDuration, rotation.inner * HologramTiming.scanSpeedRatio)
                stack.scanLayer.add(HologramAnimations.rotation(from: 0, duration: duration, clockwise: true), for: .scan)
            }
        }
        if profile.animatesGeometry {
            decorate(profile: profile)
        }

        if profile.jitters {
            stack.spinners.forEach { $0.layer.add(HologramAnimations.jitter(), for: .jitter) }
        }

        if let pulse = profile.pulseDuration {
            stack.haloLayer.add(
                HologramAnimations.glowPulse(duration: pulse, flicker: profile.usesFlicker, depth: profile.pulseDepth),
                for: .halo
            )
            stack.coreGlowLayer.add(
                HologramAnimations.glowPulse(
                    duration: pulse * HologramTiming.coreGlowPulseRatio,
                    flicker: profile.usesFlicker,
                    depth: profile.pulseDepth
                ),
                for: .core
            )
            if !state.showsMark {
                stack.nucleusLayer.add(HologramAnimations.corePulse(duration: pulse, flicker: profile.usesFlicker), for: .nucleus)
                stack.sparkLayer.add(HologramAnimations.corePulse(duration: pulse, flicker: profile.usesFlicker), for: .spark)
            }
        }

        if let rippleDuration = profile.rippleDuration {
            let ripple = HologramAnimations.rippleAnimation(
                duration: rippleDuration,
                peakOpacity: profile.ripplePeak,
                endScale: profile.rippleReach
            )
            ripple.repeatCount = .infinity
            stack.rippleLayer.add(ripple, for: .ripple)
        }

        if state.showsMark {
            let delay = state == .completed ? HologramTiming.completedMarkDelay : HologramTiming.errorMarkDelay
            stack.markLayer.add(HologramAnimations.markReveal(delay: delay, reducesMotion: reducesMotion), for: .markDraw)
        }
        if profile.playsCompletionBurst {
            playCompletionBurst()
        }
    }

    func stop(keepingRotation: Bool = false) {
        if keepingRotation {
            let angles = stack.spinners.map { currentRotation(of: $0.layer) }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for (part, angle) in zip(stack.spinners, angles) {
                part.layer.setValue(angle, forKeyPath: AnimationKeyPath.rotationZ.rawValue)
            }
            CATransaction.commit()
        }
        isAnimating = false
        stack.animatedLayers.forEach { $0.removeAllAnimations() }
    }

    func playPing() {
        stack.pingLayer.removeAnimation(for: .ping)
        stack.pingLayer.add(
            HologramAnimations.rippleAnimation(
                duration: HologramTiming.pingRippleDuration,
                peakOpacity: HologramTuning.pingPeak,
                endScale: HologramTuning.pingReach
            ),
            for: .ping
        )
        stack.coreGlowLayer.removeAnimation(for: .pingFlash)
        stack.coreGlowLayer.add(
            HologramAnimations.scalePulse(
                values: HologramTuning.pingFlashScales,
                keyTimes: HologramTuning.quickFlashKeyTimes,
                duration: HologramTiming.pingFlashDuration
            ),
            for: .pingFlash
        )
    }

    func playEscalationBurst() {
        stack.rippleLayer.add(
            HologramAnimations.rippleAnimation(
                duration: HologramTiming.escalationRippleDuration,
                peakOpacity: HologramTuning.escalationPeak,
                endScale: HologramTuning.escalationReach
            ),
            for: .escalation
        )
        stack.coreGlowLayer.add(
            HologramAnimations.scalePulse(
                values: HologramTuning.escalationFlashScales,
                keyTimes: HologramTuning.quickFlashKeyTimes,
                duration: HologramTiming.escalationFlashDuration
            ),
            for: .escalationFlash
        )
    }

    func playGlitch(reducesMotion: Bool) {
        stack.glitch.play(on: stack.glitchTargets, reducesMotion: reducesMotion)
    }

    func cancelGlitch() {
        stack.glitch.cancel(on: stack.glitchTargets)
    }

    private func playCompletionBurst() {
        stack.doneRing.add(HologramAnimations.ringDraw(), for: .ringDraw)

        let burst = HologramAnimations.rippleAnimation(
            duration: HologramTiming.completionBurstDuration,
            peakOpacity: HologramTuning.completionBurstPeak,
            endScale: HologramTuning.completionBurstReach
        )
        burst.beginTime = CACurrentMediaTime() + HologramTiming.completionBurstDelay
        burst.fillMode = .backwards
        stack.rippleLayer.add(burst, for: .burst)

        stack.coreGlowLayer.add(
            HologramAnimations.scalePulse(
                values: HologramTuning.completionFlashScales,
                keyTimes: HologramTuning.completionFlashKeyTimes,
                duration: HologramTiming.completionFlashDuration,
                delay: HologramTiming.completionFlashDelay
            ),
            for: .completionFlash
        )
    }

    private func decorate(profile: MascotAnimationProfile) {
        let pulse = profile.pulseDuration ?? 0
        let base = max(pulse * HologramTiming.decorationBaseRatio, HologramTiming.decorationBaseMinimum)
        for part in stack.parts {
            switch part.spec.decoration {
            case .morph(let target, let periodFactor):
                guard profile.morphsGeometry else {
                    continue
                }
                let duration = base * periodFactor
                part.layer.add(HologramAnimations.morph(from: part.spec.path, to: target, duration: duration), for: .morph)
                if let glowTarget = part.spec.glowMorphTarget {
                    part.layer.add(
                        HologramAnimations.morph(.shadowPath, from: part.spec.glowPath, to: glowTarget, duration: duration),
                        for: .morphGlow
                    )
                }
            case .twinkle:
                part.layer.add(HologramAnimations.twinkle(duration: base * HologramTiming.twinkleRatio), for: .twinkle)
            case .breathe:
                part.layer.add(HologramAnimations.breathe(duration: max(pulse, HologramTiming.flareMinimum)), for: .flare)
            case nil:
                continue
            }
        }
    }

    private static func baseDuration(for clock: RotationClock, in rotation: MascotAnimationProfile.Rotation) -> CFTimeInterval? {
        switch clock {
        case .outer:
            return rotation.outer
        case .inner:
            return rotation.inner
        case .particle:
            return rotation.particle
        case .still:
            return nil
        }
    }

    private func currentRotation(of layer: CALayer) -> CGFloat {
        let source = layer.presentation() ?? layer
        return (source.value(forKeyPath: AnimationKeyPath.rotationZ.rawValue) as? CGFloat) ?? 0
    }
}
