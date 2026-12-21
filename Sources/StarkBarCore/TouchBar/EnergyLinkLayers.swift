import AppKit
import QuartzCore

@MainActor
final class EnergyLinkLayers {
    static let lineWidth: CGFloat = 1.1
    static let dashPattern: [NSNumber] = [2, 2.4]
    static let particleDiameter: CGFloat = 2.4
    static let bulge: CGFloat = 6
    static let horizontalReach: CGFloat = 0.3

    let line = CAShapeLayer()
    let particle = CALayer()

    private var appliedKey: Key?

    private struct Key: Equatable {
        var start: CGPoint
        var end: CGPoint
        var opacity: Float
        var period: TimeInterval?
        var tint: PaletteColor
    }

    var allLayers: [CALayer] {
        [line, particle]
    }

    init() {
        line.fillColor = nil
        line.lineWidth = Self.lineWidth
        line.lineCap = .round
        line.shadowOffset = .zero
        line.shadowRadius = 2
        line.shadowOpacity = 0.8
        particle.bounds = CGRect(x: 0, y: 0, width: Self.particleDiameter, height: Self.particleDiameter)
        particle.cornerRadius = Self.particleDiameter / 2
        particle.shadowOffset = .zero
        particle.shadowRadius = 2.2
        particle.shadowOpacity = 1
        line.isHidden = true
        particle.isHidden = true
    }

    func hide() {
        appliedKey = nil
        line.removeAllAnimations()
        particle.removeAllAnimations()
        line.isHidden = true
        particle.isHidden = true
    }

    static func endpoints(from: CGRect, to: CGRect, limits: CGRect) -> (start: CGPoint, end: CGPoint)? {
        let reach = min(from.width, to.width) * horizontalReach
        let inset = lineWidth / 2
        let startX = max(from.midX + reach, limits.minX + inset)
        let endX = min(to.midX - reach, limits.maxX - inset)
        guard endX > startX else {
            return nil
        }
        return (CGPoint(x: startX, y: from.midY), CGPoint(x: endX, y: to.midY))
    }

    func apply(plan: LinkPlan, from: CGRect, to: CGRect, limits: CGRect, tint: PaletteColor, running: Bool) {
        guard let (start, end) = Self.endpoints(from: from, to: to, limits: limits) else {
            hide()
            return
        }
        let period = running ? plan.flowPeriod : nil
        let key = Key(start: start, end: end, opacity: plan.opacity, period: period, tint: tint)
        guard key != appliedKey else {
            return
        }
        appliedKey = key
        line.removeAllAnimations()
        particle.removeAllAnimations()

        let path = CGMutablePath()
        path.move(to: start)
        path.addQuadCurve(to: end, control: CGPoint(x: (start.x + end.x) / 2, y: start.y + Self.bulge * 2))
        line.path = path
        line.strokeColor = tint.cgColor()
        line.shadowColor = tint.cgColor()
        line.lineDashPattern = Self.dashPattern
        line.opacity = plan.opacity
        line.isHidden = false
        particle.backgroundColor = MascotPalette.sparkWhite.cgColor()
        particle.shadowColor = tint.cgColor()
        particle.position = CGPoint(x: (start.x + end.x) / 2, y: start.y + Self.bulge)
        particle.opacity = min(1, plan.opacity * 1.6)

        guard let period else {
            particle.isHidden = true
            return
        }
        particle.isHidden = false
        let dashLength = Self.dashPattern.reduce(0) { $0 + $1.doubleValue }
        let flow = CABasicAnimation(keyPath: "lineDashPhase")
        flow.fromValue = 0
        flow.toValue = -dashLength
        flow.duration = period / 2
        flow.repeatCount = .infinity
        flow.timingFunction = CAMediaTimingFunction(name: .linear)
        line.add(flow, forKey: "link.flow")

        let travel = CAKeyframeAnimation(keyPath: "position")
        travel.path = path
        travel.duration = period
        travel.repeatCount = .infinity
        travel.calculationMode = .paced
        particle.add(travel, forKey: "link.travel")
        let twinkle = CAKeyframeAnimation(.opacity)
        twinkle.values = [0, particle.opacity, particle.opacity, 0]
        twinkle.keyTimes = [0, 0.2, 0.8, 1]
        twinkle.duration = period
        twinkle.repeatCount = .infinity
        particle.add(twinkle, forKey: "link.twinkle")
    }
}
