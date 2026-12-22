import AppKit
import QuartzCore

@MainActor
final class StatsTextCellLayer: StatsGaugeLayer {
    let metric: SystemMetric
    let root = CALayer()

    private let top = StatsTextLayer()
    private let bottom = StatsTextLayer()
    private var appliedContent: StatsGaugeContent?
    private var appliedGeometry: StatsGaugeGeometry?
    private var appliedEffects: StatsEffects?

    init(metric: SystemMetric) {
        self.metric = metric
        root.masksToBounds = false
        root.isHidden = true
        root.addSublayer(top.layer)
        root.addSublayer(bottom.layer)
        root.actions = ["position": NSNull(), "bounds": NSNull(), "opacity": NSNull(), "hidden": NSNull()]
    }

    var topString: String? {
        (top.layer.string as? NSAttributedString)?.string
    }

    var bottomString: String? {
        (bottom.layer.string as? NSAttributedString)?.string
    }

    var isTopVisible: Bool {
        !top.layer.isHidden
    }

    func update(content: StatsGaugeContent, geometry: StatsGaugeGeometry, effects: StatsEffects) {
        if appliedContent == content, appliedGeometry == geometry, appliedEffects == effects, !root.isHidden {
            return
        }
        withoutImplicitAnimations {
            root.isHidden = false
            render(content: content, geometry: geometry, effects: effects)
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
        appliedContent = nil
        appliedEffects = nil
    }

    private func render(content: StatsGaugeContent, geometry: StatsGaugeGeometry, effects: StatsEffects) {
        let colors = StatsPalette.colors(for: content.level)
        let width = geometry.width
        let scale = effects.contentsScale
        if content.lines.count >= 2 {
            let font = StatsFonts.line(size: 8)
            top.layer.isHidden = false
            top.apply(text: content.lines[0], font: font, color: colors.highlight, alpha: 1, alignment: .left, scale: scale)
            top.place(x: 0, centerY: 20, width: width, font: font)
            bottom.apply(text: content.lines[1], font: font, color: colors.highlight, alpha: 0.78, alignment: .left, scale: scale)
            bottom.place(x: 0, centerY: 10, width: width, font: font)
            return
        }
        let valueFont = StatsFonts.value(size: 9)
        bottom.apply(text: content.valueText, font: valueFont, color: colors.highlight, alpha: 1, alignment: .left, scale: scale)
        guard geometry.showsLabel else {
            top.layer.isHidden = true
            bottom.place(x: 0, centerY: StatsStripLayout.height / 2, width: width, font: valueFont)
            return
        }
        let labelFont = StatsFonts.label()
        let tint = content.level == .calm ? StatsPalette.labelTint : colors.highlight
        top.layer.isHidden = false
        top.apply(text: content.label, font: labelFont, color: tint, alpha: 0.82, kern: 0.5, alignment: .left, scale: scale)
        top.place(x: 0, centerY: 20, width: width, font: labelFont)
        bottom.place(x: 0, centerY: 10, width: width, font: valueFont)
    }
}
