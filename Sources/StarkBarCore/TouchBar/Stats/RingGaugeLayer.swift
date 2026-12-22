import AppKit
import QuartzCore

@MainActor
final class RingGaugeLayer: StatsGaugeLayer {
    private static let ringAngleStart: CGFloat = .pi / 2
    private static let sweepSpan: CGFloat = .pi * 0.3

    let metric: SystemMetric
    let root = CALayer()

    private let box = CALayer()
    private let ticks = CAShapeLayer()
    private let track = CAShapeLayer()
    private let pulseGroup = CALayer()
    private let halo = CAShapeLayer()
    private let arc = CAShapeLayer()
    private let sweep = CAShapeLayer()
    private let valueText = StatsTextLayer()
    private let labelText = StatsTextLayer()

    private var appliedContent: StatsGaugeContent?
    private var appliedGeometry: StatsGaugeGeometry?
    private var appliedEffects: StatsEffects?
    private var appliedProgress: Double?
    private var appliedLevel: ThresholdLevel?

    init(metric: SystemMetric) {
        self.metric = metric
        root.masksToBounds = false
        root.isHidden = true
        root.addSublayer(box)
        box.masksToBounds = false
        [ticks, track].forEach { box.addSublayer($0) }
        box.addSublayer(pulseGroup)
        pulseGroup.addSublayer(halo)
        pulseGroup.addSublayer(arc)
        box.addSublayer(sweep)
        box.addSublayer(valueText.layer)
        root.addSublayer(labelText.layer)
        for shape in [ticks, track, halo, arc, sweep] {
            shape.fillColor = nil
            shape.lineCap = .round
            shape.actions = ["strokeEnd": NSNull(), "strokeColor": NSNull(), "opacity": NSNull(), "hidden": NSNull(), "path": NSNull()]
        }
        ticks.lineCap = .butt
        [root, box, pulseGroup].forEach {
            $0.actions = ["position": NSNull(), "bounds": NSNull(), "opacity": NSNull(), "hidden": NSNull()]
        }
    }

    var arcLayer: CAShapeLayer {
        arc
    }

    var haloLayer: CAShapeLayer {
        halo
    }

    var sweepLayer: CAShapeLayer {
        sweep
    }

    var strokeEnd: CGFloat {
        arc.strokeEnd
    }

    var arcColor: CGColor? {
        arc.strokeColor
    }

    var textContentsScale: CGFloat {
        valueText.layer.contentsScale
    }

    var centerString: String? {
        (valueText.layer.string as? NSAttributedString)?.string
    }

    var labelString: String? {
        (labelText.layer.string as? NSAttributedString)?.string
    }

    var isLabelVisible: Bool {
        !labelText.layer.isHidden
    }

    func update(content: StatsGaugeContent, geometry: StatsGaugeGeometry, effects: StatsEffects) {
        if appliedContent == content, appliedGeometry == geometry, appliedEffects == effects, !root.isHidden {
            return
        }
        withoutImplicitAnimations {
            root.isHidden = false
            layoutParts(geometry: geometry, effects: effects)
            applyProgress(content: content, effects: effects)
            applyColors(content: content, effects: effects)
            applyTexts(content: content, geometry: geometry, effects: effects)
            applyEffects(content: content, geometry: geometry, effects: effects)
        }
        appliedContent = content
        appliedGeometry = geometry
        appliedEffects = effects
    }

    func deactivate() {
        guard !root.isHidden || appliedContent != nil else {
            return
        }
        withoutImplicitAnimations {
            root.isHidden = true
        }
        [arc, halo, sweep, pulseGroup].forEach { $0.removeAllAnimations() }
        appliedContent = nil
        appliedEffects = nil
        appliedProgress = nil
        appliedLevel = nil
    }

    private func layoutParts(geometry: StatsGaugeGeometry, effects: StatsEffects) {
        guard appliedGeometry != geometry else {
            return
        }
        let side = geometry.gauge
        let height = StatsStripLayout.height
        box.frame = CGRect(x: 0, y: (height - side) / 2, width: side, height: side)
        for layer in [ticks, track, pulseGroup, halo, arc, sweep] {
            layer.frame = box.bounds
        }
        let center = CGPoint(x: side / 2, y: side / 2)
        let lineWidth = Self.lineWidth(for: side)
        let tickOuter = side / 2 - 0.3
        let radius = Self.radius(for: side)
        ticks.path = StatsGeometry.ticksPath(center: center, outerRadius: tickOuter, majorLength: 2.0, minorLength: 1.0)
        ticks.lineWidth = 0.6
        let circle = StatsGeometry.circlePath(center: center, radius: radius)
        track.path = circle
        track.lineWidth = lineWidth
        halo.path = circle
        halo.lineWidth = lineWidth + 2.6
        arc.path = circle
        arc.lineWidth = lineWidth
        sweep.path = StatsGeometry.arcPath(center: center, radius: radius, start: Self.ringAngleStart, sweep: Self.sweepSpan)
        sweep.lineWidth = lineWidth * 0.62
        sweep.removeAnimation(forKey: StatsAnimationKey.sweep)
    }

    static func lineWidth(for side: CGFloat) -> CGFloat {
        max(1.7, side * 0.085)
    }

    static func radius(for side: CGFloat) -> CGFloat {
        side / 2 - 2.3 - lineWidth(for: side) / 2
    }

    private func applyProgress(content: StatsGaugeContent, effects: StatsEffects) {
        let target = max(content.progress ?? 0, StatsTiming.minimumProgress)
        defer {
            appliedProgress = target
        }
        guard appliedProgress != target else {
            return
        }
        let previous = arc.presentation()?.strokeEnd ?? arc.strokeEnd
        arc.strokeEnd = CGFloat(target)
        halo.strokeEnd = CGFloat(target)
        guard effects.animatesValues, appliedProgress != nil, abs(previous - CGFloat(target)) > 0.0005 else {
            arc.removeAnimation(forKey: StatsAnimationKey.value)
            halo.removeAnimation(forKey: StatsAnimationKey.value)
            return
        }
        for layer in [arc, halo] {
            layer.add(
                StatsAnimations.value(keyPath: "strokeEnd", from: previous, to: target),
                forKey: StatsAnimationKey.value
            )
        }
    }

    private func applyColors(content: StatsGaugeContent, effects: StatsEffects) {
        let colors = StatsPalette.colors(for: content.level)
        let previousArc = arc.presentation()?.strokeColor ?? arc.strokeColor
        let ghost = StatsPalette.ghost
        let intensity = CGFloat(effects.clampedIntensity)
        arc.strokeColor = colors.core.cgColor()
        halo.strokeColor = colors.glow.cgColor(alpha: StatsTiming.glowAlpha * intensity)
        halo.isHidden = !effects.showsGlow
        track.strokeColor = ghost.cgColor(alpha: StatsTiming.ghostAlpha)
        ticks.strokeColor = ghost.cgColor(alpha: 0.32)
        sweep.strokeColor = colors.highlight.cgColor(alpha: StatsTiming.sweepAlpha * intensity)
        if appliedLevel != nil, appliedLevel != content.level, effects.animatesValues, let previousArc {
            arc.add(StatsAnimations.color(from: previousArc, to: colors.core.cgColor()), forKey: StatsAnimationKey.color)
        }
        appliedLevel = content.level
    }

    private func applyTexts(content: StatsGaugeContent, geometry: StatsGaugeGeometry, effects: StatsEffects) {
        let colors = StatsPalette.colors(for: content.level)
        let side = geometry.gauge
        let valueFont = StatsFonts.value(size: Self.valueFontSize(for: side))
        valueText.apply(
            text: content.centerText, font: valueFont, color: colors.highlight, alpha: 1,
            alignment: .center, scale: effects.contentsScale
        )
        valueText.place(x: 0, centerY: side / 2, width: side, font: valueFont)
        let font = StatsFonts.label()
        labelText.layer.isHidden = !geometry.showsLabel
        guard geometry.showsLabel else {
            return
        }
        let tint = content.level == .calm ? StatsPalette.labelTint : colors.highlight
        labelText.apply(
            text: content.label, font: font, color: tint, alpha: 0.82, kern: 0.5,
            alignment: .left, scale: effects.contentsScale
        )
        labelText.place(
            x: side + StatsStripLayout.labelGap,
            centerY: StatsStripLayout.height / 2,
            width: max(geometry.width - side - StatsStripLayout.labelGap, 0) + 4,
            font: font
        )
    }

    static func valueFontSize(for side: CGFloat) -> CGFloat {
        switch side {
        case 26...:
            return 8.5
        case 22...:
            return 7.5
        default:
            return 6.5
        }
    }

    private func applyEffects(content: StatsGaugeContent, geometry: StatsGaugeGeometry, effects: StatsEffects) {
        if !effects.animatesValues {
            [arc, halo].forEach { $0.removeAnimation(forKey: StatsAnimationKey.value) }
            arc.removeAnimation(forKey: StatsAnimationKey.color)
        }
        let loops = effects.animatesLoops
        sweep.isHidden = !loops
        if loops {
            if sweep.animation(forKey: StatsAnimationKey.sweep) == nil {
                sweep.add(StatsAnimations.ringSweep(phase: geometry.phase), forKey: StatsAnimationKey.sweep)
            }
        } else {
            sweep.removeAnimation(forKey: StatsAnimationKey.sweep)
        }
        if loops && content.level == .critical {
            if pulseGroup.animation(forKey: StatsAnimationKey.pulse) == nil {
                pulseGroup.add(StatsAnimations.pulse(), forKey: StatsAnimationKey.pulse)
            }
        } else {
            pulseGroup.removeAnimation(forKey: StatsAnimationKey.pulse)
        }
    }
}
