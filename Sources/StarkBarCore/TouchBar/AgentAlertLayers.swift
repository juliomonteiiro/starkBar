import AppKit
import QuartzCore

@MainActor
final class AgentAlertLayers {
    static let ringLineWidth: CGFloat = 1.5
    static let glowReach: CGFloat = 1.3
    static let badgeHeight: CGFloat = 9
    static let badgeBaseWidth: CGFloat = 9
    static let badgeWideWidth: CGFloat = 13
    static let badgeFontSize: CGFloat = 6.5
    static let badgeOverhang: CGFloat = 1
    static let transitionReach: CGFloat = 1.55
    static let transitionStartScale: CGFloat = 0.82
    static let transitionDuration: CFTimeInterval = 0.5
    static let errorBeatTimes: [NSNumber] = [0, 0.12, 0.24, 0.36, 1]
    static let waitingBeatTimes: [NSNumber] = [0, 0.5, 1]

    let mascot: MascotKind
    let glow = CAGradientLayer()
    let fill = CAGradientLayer()
    let ring = CAShapeLayer()
    let transitionRing = CAShapeLayer()
    let badge = CALayer()
    let badgeText = CATextLayer()

    private var laidOutSide: CGFloat = 0
    private var laidOutFrame: CGRect = .zero
    private var appliedAlert: AlertPlan?
    private var appliedBadge: BadgeKey?
    private var appliedGlow: GlowKey?
    private var badgeWidth: CGFloat = AgentAlertLayers.badgeBaseWidth

    private struct GlowKey: Equatable {
        var alpha: CGFloat
        var tint: PaletteColor
    }

    private struct BadgeKey: Equatable {
        var value: Int
        var opacity: Float
        var color: PaletteColor
    }

    var overlayLayers: [CALayer] {
        [fill, ring, transitionRing, badge]
    }

    var allLayers: [CALayer] {
        [glow] + overlayLayers
    }

    init(mascot: MascotKind) {
        self.mascot = mascot
        glow.type = .radial
        glow.startPoint = HologramTuning.gradientCenter
        glow.endPoint = HologramTuning.gradientEnd
        glow.locations = [0, 0.5, 1]
        fill.type = .radial
        fill.startPoint = HologramTuning.gradientCenter
        fill.endPoint = HologramTuning.gradientEnd
        fill.locations = [0, 0.55, 1]
        ring.fillColor = nil
        ring.lineWidth = Self.ringLineWidth
        ring.shadowOffset = .zero
        ring.shadowRadius = 3
        ring.shadowOpacity = 0.9
        transitionRing.fillColor = nil
        transitionRing.lineWidth = Self.ringLineWidth
        transitionRing.opacity = 0
        badge.cornerRadius = Self.badgeHeight / 2
        badge.borderWidth = 0.75
        badge.backgroundColor = CGColor(gray: 0.04, alpha: 0.82)
        badge.addSublayer(badgeText)
        badgeText.alignmentMode = .center
        badgeText.font = NSFont.systemFont(ofSize: Self.badgeFontSize, weight: .bold)
        badgeText.fontSize = Self.badgeFontSize
        badgeText.foregroundColor = CGColor(gray: 1, alpha: 1)
        for layer in allLayers {
            layer.isHidden = true
        }
    }

    func layout(frame: CGRect, contentsScale: CGFloat) {
        let side = min(frame.width, frame.height)
        guard side > 0 else {
            return
        }
        if side != laidOutSide {
            laidOutSide = side
            let path = CGPath(ellipseIn: CGRect(x: 0, y: 0, width: side, height: side).insetBy(dx: Self.ringLineWidth / 2, dy: Self.ringLineWidth / 2), transform: nil)
            ring.path = path
            transitionRing.path = path
            for layer in [ring, transitionRing] {
                layer.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            }
            fill.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            let glowSide = side * Self.glowReach
            glow.bounds = CGRect(x: 0, y: 0, width: glowSide, height: glowSide)
        }
        let center = CGPoint(x: frame.midX, y: frame.midY)
        for layer in [glow, fill, ring, transitionRing] as [CALayer] {
            layer.position = center
        }
        laidOutFrame = frame
        badgeText.contentsScale = contentsScale
        positionBadge()
    }

    func apply(glow alpha: CGFloat, tint: PaletteColor) {
        let key = GlowKey(alpha: alpha, tint: tint)
        guard key != appliedGlow else {
            return
        }
        appliedGlow = key
        guard alpha > 0 else {
            glow.isHidden = true
            return
        }
        glow.colors = [tint.cgColor(alpha: alpha), tint.cgColor(alpha: alpha * 0.4), tint.cgColor(alpha: 0)]
        glow.isHidden = false
    }

    func apply(alert: AlertPlan?, running: Bool) {
        let effective = running || alert?.isAnimated != true ? alert : alert.map(Self.frozen)
        guard effective != appliedAlert else {
            return
        }
        appliedAlert = effective
        fill.removeAllAnimations()
        ring.removeAllAnimations()
        guard let alert = effective else {
            fill.isHidden = true
            ring.isHidden = true
            return
        }
        let tint = alert.kind.tint
        fill.colors = [tint.cgColor(alpha: 0.42), tint.cgColor(alpha: 0.16), tint.cgColor(alpha: 0)]
        ring.strokeColor = tint.cgColor()
        ring.shadowColor = tint.cgColor()
        fill.isHidden = false
        ring.isHidden = false
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fill.opacity = alert.opacity
        ring.opacity = alert.opacity
        CATransaction.commit()
        guard let period = alert.pulsePeriod else {
            return
        }
        let beat = Self.beat(for: alert, period: period)
        fill.add(beat.opacity, forKey: Self.pulseKey)
        ring.add(beat.opacity, forKey: Self.pulseKey)
        ring.add(beat.scale, forKey: Self.scaleKey)
    }

    func apply(badge value: Int?, intensity: Double, tint: PaletteColor) {
        guard let value else {
            appliedBadge = nil
            badge.isHidden = true
            return
        }
        let opacity = Float(0.55 + 0.45 * intensity)
        let key = BadgeKey(value: value, opacity: opacity, color: tint)
        guard key != appliedBadge else {
            return
        }
        appliedBadge = key
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        badgeText.string = value > MultiAgentEffectsPlan.badgeCeiling ? "\(MultiAgentEffectsPlan.badgeCeiling)+" : "\(value)"
        badgeWidth = value > MultiAgentEffectsPlan.badgeCeiling ? Self.badgeWideWidth : Self.badgeBaseWidth
        badge.bounds = CGRect(x: 0, y: 0, width: badgeWidth, height: Self.badgeHeight)
        badgeText.frame = CGRect(x: 0, y: -0.5, width: badgeWidth, height: Self.badgeHeight)
        badge.borderColor = tint.cgColor()
        badge.opacity = opacity
        badge.isHidden = false
        positionBadge()
        CATransaction.commit()
    }

    func playTransition(tint: PaletteColor, intensity: Double) {
        guard laidOutSide > 0 else {
            return
        }
        transitionRing.isHidden = false
        transitionRing.strokeColor = tint.cgColor()
        let scale = CABasicAnimation(.scale)
        scale.fromValue = Self.transitionStartScale
        scale.toValue = Self.transitionReach
        let fade = CABasicAnimation(.opacity)
        fade.fromValue = Float(0.45 + 0.5 * intensity)
        fade.toValue = 0
        let group = CAAnimationGroup()
        group.animations = [scale, fade]
        group.duration = Self.transitionDuration
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        transitionRing.add(group, forKey: Self.transitionKey)
    }

    func removeAnimations() {
        overlayLayers.forEach { $0.removeAllAnimations() }
        appliedAlert = nil
    }

    func resetAppliedState() {
        appliedAlert = nil
        appliedBadge = nil
        appliedGlow = nil
    }

    private func positionBadge() {
        badge.position = CGPoint(
            x: laidOutFrame.maxX - badgeWidth / 2 + Self.badgeOverhang,
            y: laidOutFrame.minY + Self.badgeHeight / 2
        )
    }

    private static let pulseKey = "alert.pulse"
    private static let scaleKey = "alert.scale"
    private static let transitionKey = "transition.pulse"

    private static func frozen(_ alert: AlertPlan) -> AlertPlan {
        AlertPlan(kind: alert.kind, opacity: alert.opacity * 0.7, reach: 1, pulsePeriod: nil)
    }

    private static func beat(for alert: AlertPlan, period: TimeInterval) -> (opacity: CAKeyframeAnimation, scale: CAKeyframeAnimation) {
        let peak = alert.opacity
        let low = peak * 0.18
        let opacity = CAKeyframeAnimation(.opacity)
        let scale = CAKeyframeAnimation(.scale)
        if alert.kind == .error {
            opacity.values = [low, peak, peak * 0.4, peak, low]
            scale.values = [1, alert.reach, 1.02, alert.reach, 1]
            opacity.keyTimes = errorBeatTimes
            scale.keyTimes = errorBeatTimes
        } else {
            opacity.values = [low, peak, low]
            scale.values = [1, alert.reach, 1]
            opacity.keyTimes = waitingBeatTimes
            scale.keyTimes = waitingBeatTimes
        }
        for animation in [opacity, scale] {
            animation.duration = period
            animation.repeatCount = .infinity
            animation.calculationMode = alert.kind == .error ? .linear : .cubic
        }
        return (opacity, scale)
    }
}
