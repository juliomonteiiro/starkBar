import AppKit
import QuartzCore

@MainActor
final class SegmentBarLayer: StatsGaugeLayer {
    static let barHeight: CGFloat = 4
    static let barOriginY: CGFloat = 6
    static let textCenterY: CGFloat = 19.5
    static let segmentGap: CGFloat = 1.2
    static let sweepWidth: CGFloat = 7
    static let segmentOffOpacity: Float = 0.16

    let metric: SystemMetric
    let root = CALayer()

    private let box = CALayer()
    private let glow = CALayer()
    private let clip = CALayer()
    private let sweep = CALayer()
    private let segments: [CALayer]
    private let valueText = StatsTextLayer()
    private let labelText = StatsTextLayer()

    private var appliedContent: StatsGaugeContent?
    private var appliedGeometry: StatsGaugeGeometry?
    private var appliedEffects: StatsEffects?
    private var appliedLit: [Float] = []
    private var appliedLevel: ThresholdLevel?
    private var appliedProgress: Double?

    init(metric: SystemMetric) {
        self.metric = metric
        segments = (0..<StatsStripLayout.segmentCount).map { _ in CALayer() }
        root.masksToBounds = false
        root.isHidden = true
        root.addSublayer(box)
        box.addSublayer(glow)
        segments.forEach { box.addSublayer($0) }
        box.addSublayer(clip)
        clip.addSublayer(sweep)
        root.addSublayer(valueText.layer)
        root.addSublayer(labelText.layer)
        clip.masksToBounds = true
        glow.anchorPoint = .zero
        let disabled: [String: CAAction] = [
            "position": NSNull(), "bounds": NSNull(), "opacity": NSNull(), "hidden": NSNull(),
            "backgroundColor": NSNull(), "contents": NSNull()
        ]
        ([root, box, glow, clip, sweep] + segments).forEach { $0.actions = disabled }
    }

    var segmentLayers: [CALayer] {
        segments
    }

    var glowLayer: CALayer {
        glow
    }

    var sweepLayer: CALayer {
        sweep
    }

    var litAmounts: [Float] {
        appliedLit
    }

    var valueString: String? {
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
            layoutParts(geometry: geometry)
            applyValue(content: content, geometry: geometry, effects: effects)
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
        ([box, sweep, glow] + segments).forEach { $0.removeAllAnimations() }
        appliedContent = nil
        appliedEffects = nil
        appliedLit = []
        appliedLevel = nil
        appliedProgress = nil
    }

    static func litAmounts(progress: Double?, count: Int = StatsStripLayout.segmentCount) -> [Float] {
        let clamped = min(max(progress ?? 0, 0), 1)
        return (0..<count).map { index in
            Float(min(max(clamped * Double(count) - Double(index), 0), 1))
        }
    }

    private func layoutParts(geometry: StatsGaugeGeometry) {
        guard appliedGeometry != geometry else {
            return
        }
        let width = geometry.width
        box.frame = CGRect(x: 0, y: Self.barOriginY, width: width, height: Self.barHeight)
        let count = CGFloat(segments.count)
        let segmentWidth = (width - Self.segmentGap * (count - 1)) / count
        for (index, segment) in segments.enumerated() {
            segment.frame = CGRect(
                x: CGFloat(index) * (segmentWidth + Self.segmentGap), y: 0, width: segmentWidth, height: Self.barHeight
            )
            segment.cornerRadius = min(0.9, segmentWidth / 2)
        }
        clip.frame = box.bounds
        sweep.bounds = CGRect(x: 0, y: 0, width: Self.sweepWidth, height: Self.barHeight)
        sweep.cornerRadius = 1
        sweep.position = CGPoint(x: -Self.sweepWidth, y: Self.barHeight / 2)
        sweep.removeAnimation(forKey: StatsAnimationKey.sweep)
        glow.cornerRadius = (Self.barHeight + 3) / 2
        glow.position = CGPoint(x: -1, y: -1.5)
        appliedLit = []
        appliedProgress = nil
    }

    private func applyValue(content: StatsGaugeContent, geometry: StatsGaugeGeometry, effects: StatsEffects) {
        let colors = StatsPalette.colors(for: content.level)
        let lit = Self.litAmounts(progress: content.progress)
        let colorChanged = appliedLevel != content.level
        let animates = effects.animatesValues && !appliedLit.isEmpty
        for (index, segment) in segments.enumerated() {
            let target = Self.segmentOffOpacity + (1 - Self.segmentOffOpacity) * lit[index]
            if colorChanged {
                segment.backgroundColor = colors.core.cgColor()
            }
            let previousLit = appliedLit.isEmpty ? nil : appliedLit[index]
            guard previousLit != lit[index] else {
                continue
            }
            let previous = segment.presentation()?.opacity ?? segment.opacity
            segment.opacity = target
            if animates, abs(previous - target) > 0.001 {
                segment.add(StatsAnimations.opacity(from: previous, to: target), forKey: StatsAnimationKey.value)
            } else {
                segment.removeAnimation(forKey: StatsAnimationKey.value)
            }
        }
        appliedLit = lit
        appliedLevel = content.level
        applyGlow(content: content, geometry: geometry, effects: effects, colors: colors)
        appliedProgress = content.progress
    }

    private func applyGlow(content: StatsGaugeContent, geometry: StatsGaugeGeometry, effects: StatsEffects, colors: StatsColors) {
        glow.isHidden = !effects.showsGlow
        glow.backgroundColor = colors.glow.cgColor(alpha: StatsTiming.glowAlpha * CGFloat(effects.clampedIntensity))
        let litWidth = max((geometry.width + 2) * CGFloat(min(max(content.progress ?? 0, 0), 1)), 0)
        let target = CGRect(x: 0, y: 0, width: litWidth, height: Self.barHeight + 3)
        let previous = glow.presentation()?.bounds.width ?? glow.bounds.width
        glow.bounds = target
        guard effects.animatesValues, appliedProgress != nil, abs(previous - litWidth) > 0.05 else {
            glow.removeAnimation(forKey: StatsAnimationKey.value)
            return
        }
        glow.add(
            StatsAnimations.value(keyPath: "bounds.size.width", from: previous, to: litWidth),
            forKey: StatsAnimationKey.value
        )
    }

    private func applyTexts(content: StatsGaugeContent, geometry: StatsGaugeGeometry, effects: StatsEffects) {
        let colors = StatsPalette.colors(for: content.level)
        let valueFont = StatsFonts.value(size: 9)
        let width = geometry.width
        valueText.apply(
            text: content.valueText, font: valueFont, color: colors.highlight, alpha: 1,
            alignment: geometry.showsLabel ? .right : .center, scale: effects.contentsScale
        )
        valueText.place(x: 0, centerY: Self.textCenterY, width: width, font: valueFont)
        labelText.layer.isHidden = !geometry.showsLabel
        guard geometry.showsLabel else {
            return
        }
        let font = StatsFonts.label()
        let tint = content.level == .calm ? StatsPalette.labelTint : colors.highlight
        labelText.apply(
            text: content.label, font: font, color: tint, alpha: 0.82, kern: 0.5,
            alignment: .left, scale: effects.contentsScale
        )
        labelText.place(x: 0, centerY: Self.textCenterY, width: width, font: font)
    }

    private func applyEffects(content: StatsGaugeContent, geometry: StatsGaugeGeometry, effects: StatsEffects) {
        if !effects.animatesValues {
            ([glow] + segments).forEach { $0.removeAnimation(forKey: StatsAnimationKey.value) }
        }
        let loops = effects.animatesLoops
        let intensity = CGFloat(effects.clampedIntensity)
        sweep.isHidden = !loops
        sweep.backgroundColor = StatsPalette.colors(for: content.level).highlight.cgColor(alpha: 0.45 * intensity)
        if loops {
            if sweep.animation(forKey: StatsAnimationKey.sweep) == nil {
                sweep.add(
                    StatsAnimations.barSweep(
                        from: -Self.sweepWidth, to: geometry.width + Self.sweepWidth, phase: geometry.phase
                    ),
                    forKey: StatsAnimationKey.sweep
                )
            }
        } else {
            sweep.removeAnimation(forKey: StatsAnimationKey.sweep)
        }
        if loops && content.level == .critical {
            if box.animation(forKey: StatsAnimationKey.pulse) == nil {
                box.add(StatsAnimations.pulse(), forKey: StatsAnimationKey.pulse)
            }
        } else {
            box.removeAnimation(forKey: StatsAnimationKey.pulse)
        }
    }
}
