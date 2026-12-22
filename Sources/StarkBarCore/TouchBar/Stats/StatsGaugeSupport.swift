import AppKit
import QuartzCore

struct StatsGaugeContent: Equatable {
    var progress: Double?
    var centerText: String
    var valueText: String
    var label: String
    var lines: [String]
    var level: ThresholdLevel
}

struct StatsGaugeGeometry: Equatable {
    var width: CGFloat
    var gauge: CGFloat
    var showsLabel: Bool
    var phase: Double
}

struct StatsEffects: Equatable {
    static let none = StatsEffects(intensity: 0, reducesMotion: false, isRunning: false, contentsScale: 2)

    var intensity: Double
    var reducesMotion: Bool
    var isRunning: Bool
    var contentsScale: CGFloat

    var clampedIntensity: Float {
        Float(min(max(intensity.isFinite ? intensity : 0, 0), 1))
    }

    var showsGlow: Bool {
        clampedIntensity > 0
    }

    var animatesLoops: Bool {
        clampedIntensity > 0 && !reducesMotion && isRunning
    }

    var animatesValues: Bool {
        clampedIntensity > 0 && !reducesMotion && isRunning
    }
}

enum StatsAnimationKey {
    static let value = "stats.value"
    static let color = "stats.color"
    static let pulse = "stats.pulse"
    static let sweep = "stats.sweep"
}

enum StatsTiming {
    static let valueDuration: CFTimeInterval = 0.4
    static let colorDuration: CFTimeInterval = 0.3
    static let segmentDuration: CFTimeInterval = 0.25
    static let pulseDuration: CFTimeInterval = 0.95
    static let pulseLow: Float = 0.5
    static let ringSweepDuration: CFTimeInterval = 7
    static let barSweepDuration: CFTimeInterval = 4.5
    static let glowAlpha: CGFloat = 0.24
    static let sweepAlpha: CGFloat = 0.5
    static let ghostAlpha: CGFloat = 0.17
    static let minimumProgress: Double = 0.012
}

@MainActor
protocol StatsGaugeLayer: AnyObject {
    var metric: SystemMetric { get }
    var root: CALayer { get }
    func update(content: StatsGaugeContent, geometry: StatsGaugeGeometry, effects: StatsEffects)
    func deactivate()
}

extension StatsGaugeLayer {
    var layerCount: Int {
        Self.count(root)
    }

    var animationCount: Int {
        Self.animations(in: root)
    }

    var isActive: Bool {
        !root.isHidden
    }

    private static func count(_ layer: CALayer) -> Int {
        1 + (layer.sublayers ?? []).reduce(0) { $0 + count($1) }
    }

    private static func animations(in layer: CALayer) -> Int {
        (layer.animationKeys()?.count ?? 0) + (layer.sublayers ?? []).reduce(0) { $0 + animations(in: $1) }
    }
}

enum StatsAnimations {
    static func value(keyPath: String, from: Any, to: Any) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: keyPath)
        animation.fromValue = from
        animation.toValue = to
        animation.duration = StatsTiming.valueDuration
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        return animation
    }

    static func color(from: CGColor, to: CGColor) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: "strokeColor")
        animation.fromValue = from
        animation.toValue = to
        animation.duration = StatsTiming.colorDuration
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        return animation
    }

    static func opacity(from: Float, to: Float) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = from
        animation.toValue = to
        animation.duration = StatsTiming.segmentDuration
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        return animation
    }

    static func pulse() -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = 1.0
        animation.toValue = StatsTiming.pulseLow
        animation.duration = StatsTiming.pulseDuration
        animation.autoreverses = true
        animation.repeatCount = .infinity
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        return animation
    }

    static func ringSweep(phase: Double) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: "transform.rotation.z")
        animation.fromValue = 0
        animation.toValue = -2 * Double.pi
        animation.duration = StatsTiming.ringSweepDuration
        animation.repeatCount = .infinity
        animation.timeOffset = phase * StatsTiming.ringSweepDuration
        return animation
    }

    static func barSweep(from: CGFloat, to: CGFloat, phase: Double) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: "position.x")
        animation.fromValue = from
        animation.toValue = to
        animation.duration = StatsTiming.barSweepDuration
        animation.repeatCount = .infinity
        animation.timeOffset = phase * StatsTiming.barSweepDuration
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        return animation
    }
}

enum StatsFonts {
    static func value(size: CGFloat) -> NSFont {
        NSFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold)
    }

    static func label() -> NSFont {
        rounded(size: 7.5, weight: .bold)
    }

    static func line(size: CGFloat) -> NSFont {
        NSFont.monospacedDigitSystemFont(ofSize: size, weight: .medium)
    }

    private static func rounded(size: CGFloat, weight: NSFont.Weight) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(.rounded) else {
            return base
        }
        return NSFont(descriptor: descriptor, size: size) ?? base
    }
}

@MainActor
final class StatsTextLayer {
    let layer = CATextLayer()
    private var appliedText: String?
    private var appliedColor: PaletteColor?
    private var appliedAlpha: CGFloat = -1
    private var appliedFont: NSFont?
    private var appliedKern: CGFloat = 0
    private var appliedAlignment: CATextLayerAlignmentMode?

    init() {
        layer.isWrapped = false
        layer.truncationMode = .none
        layer.allowsFontSubpixelQuantization = true
        layer.actions = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull(), "string": NSNull(), "foregroundColor": NSNull()]
    }

    func apply(
        text: String,
        font: NSFont,
        color: PaletteColor,
        alpha: CGFloat,
        kern: CGFloat = 0,
        alignment: CATextLayerAlignmentMode,
        scale: CGFloat
    ) {
        if layer.contentsScale != scale {
            layer.contentsScale = scale
        }
        if appliedAlignment != alignment {
            layer.alignmentMode = alignment
            appliedAlignment = alignment
        }
        guard text != appliedText || color != appliedColor || alpha != appliedAlpha || font != appliedFont || kern != appliedKern else {
            return
        }
        appliedText = text
        appliedColor = color
        appliedAlpha = alpha
        appliedFont = font
        appliedKern = kern
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: alpha)
        ]
        if kern != 0 {
            attributes[.kern] = kern
        }
        layer.string = NSAttributedString(string: text, attributes: attributes)
    }

    func place(x: CGFloat, centerY: CGFloat, width: CGFloat, font: NSFont) {
        let height = ceil(font.ascender - font.descender + font.leading) + 1
        let baselineFromBottom = height - font.ascender
        let originY = centerY - font.capHeight / 2 - baselineFromBottom
        let frame = CGRect(x: x, y: originY, width: width, height: height)
        if layer.frame != frame {
            layer.frame = frame
        }
    }
}

enum StatsGeometry {
    static func circlePath(center: CGPoint, radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.addArc(center: center, radius: radius, startAngle: .pi / 2, endAngle: .pi / 2 - 2 * .pi, clockwise: true)
        return path
    }

    static func arcPath(center: CGPoint, radius: CGFloat, start: CGFloat, sweep: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.addArc(center: center, radius: radius, startAngle: start, endAngle: start - sweep, clockwise: true)
        return path
    }

    static func ticksPath(center: CGPoint, outerRadius: CGFloat, majorLength: CGFloat, minorLength: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for index in 0..<12 {
            let angle = CGFloat(index) * .pi / 6
            let length = index % 3 == 0 ? majorLength : minorLength
            let start = CGPoint(x: center.x + cos(angle) * outerRadius, y: center.y + sin(angle) * outerRadius)
            let end = CGPoint(x: center.x + cos(angle) * (outerRadius - length), y: center.y + sin(angle) * (outerRadius - length))
            path.move(to: start)
            path.addLine(to: end)
        }
        return path
    }
}

func withoutImplicitAnimations(_ work: () -> Void) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    work()
    CATransaction.commit()
}
