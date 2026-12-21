import AppKit
import QuartzCore

@MainActor
final class SatelliteField {
    static let maximumVisible = 4

    let layer = CALayer()
    private let slots: [Slot]
    private let normalFill: CGColor
    private let emphasizedFill: CGColor
    private(set) var count = 0
    private var orbitRequested = false

    private struct Slot {
        let holder = CALayer()
        let dot = CAShapeLayer()
    }

    init(mascot: MascotKind) {
        let base = MascotPalette.satelliteColor(for: mascot)
        normalFill = base.cgColor(alpha: 1)
        emphasizedFill = Self.emphasized(base).cgColor(alpha: 1)
        slots = (0..<Self.maximumVisible).map { _ in Slot() }

        let grid = HologramMetrics.gridBounds
        let center = HologramMetrics.center
        let dotSide = HologramMetrics.satelliteDotRadius * 2
        let dotBounds = CGRect(x: 0, y: 0, width: dotSide, height: dotSide)
        let dotPath = CGPath(ellipseIn: dotBounds, transform: nil)
        layer.bounds = grid
        layer.position = center

        for (index, slot) in slots.enumerated() {
            slot.holder.bounds = grid
            slot.holder.position = center
            slot.holder.setValue(Self.startAngle(slot: index), forKeyPath: AnimationKeyPath.rotationZ.rawValue)

            slot.dot.bounds = dotBounds
            slot.dot.position = CGPoint(x: center.x + HologramMetrics.satelliteOrbitRadius, y: center.y)
            slot.dot.path = dotPath
            slot.dot.opacity = 0
            slot.dot.fillColor = normalFill
            slot.dot.shadowColor = normalFill
            slot.dot.shadowOpacity = HologramTuning.satelliteShadowOpacity
            slot.dot.shadowRadius = HologramTuning.satelliteShadowRadius
            slot.dot.shadowOffset = .zero
            slot.dot.shadowPath = dotPath

            slot.holder.addSublayer(slot.dot)
            layer.addSublayer(slot.holder)
        }
    }

    var orbitingCount: Int {
        slots.filter { $0.holder.hasAnimation(for: .orbit) }.count
    }

    var isOrbiting: Bool {
        orbitingCount > 0
    }

    var dotScales: [CGFloat] {
        slots.map { $0.dot.transform.m11 }
    }

    static func startAngle(slot: Int) -> CGFloat {
        CGFloat(slot) * .pi / 2 + .pi / 5
    }

    var visibleCount: Int {
        min(count, Self.maximumVisible)
    }

    var emphasizesLast: Bool {
        count > Self.maximumVisible
    }

    func apply(count newCount: Int, animated: Bool, reducesMotion: Bool = false) {
        let clamped = max(0, newCount)
        guard clamped != count else {
            return
        }
        count = clamped
        if reducesMotion {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            applyAppearance(hiddenScale: 1)
            CATransaction.commit()
        }
        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        CATransaction.setAnimationDuration(HologramTuning.satelliteFadeDuration)
        if !reducesMotion {
            applyAppearance(hiddenScale: HologramTuning.satelliteHiddenScale)
        }
        for (index, slot) in slots.enumerated() {
            slot.dot.opacity = index < visibleCount ? 1 : 0
        }
        CATransaction.commit()
        syncOrbit()
    }

    func restyle(reducesMotion: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        applyAppearance(hiddenScale: reducesMotion ? 1 : HologramTuning.satelliteHiddenScale)
        CATransaction.commit()
        syncOrbit()
    }

    func updateOrbit(active: Bool) {
        orbitRequested = active
        syncOrbit()
    }

    private func applyAppearance(hiddenScale: CGFloat) {
        for (index, slot) in slots.enumerated() {
            let shown = index < visibleCount
            let emphasized = shown && index == Self.maximumVisible - 1 && emphasizesLast
            let scale = shown ? (emphasized ? HologramTuning.satelliteEmphasisScale : 1) : hiddenScale
            slot.dot.transform = CATransform3DMakeScale(scale, scale, 1)
            slot.dot.fillColor = emphasized ? emphasizedFill : normalFill
            slot.dot.shadowRadius = emphasized
                ? HologramTuning.satelliteEmphasizedShadowRadius
                : HologramTuning.satelliteShadowRadius
        }
    }

    private func syncOrbit() {
        for (index, slot) in slots.enumerated() {
            let shouldOrbit = orbitRequested && index < visibleCount
            let orbiting = slot.holder.hasAnimation(for: .orbit)
            guard shouldOrbit != orbiting else {
                continue
            }
            if shouldOrbit {
                slot.holder.add(
                    orbit(from: Self.startAngle(slot: index), period: HologramTuning.satellitePeriods[index]),
                    for: .orbit
                )
            } else {
                slot.holder.removeAnimation(for: .orbit)
            }
        }
    }

    private func orbit(from angle: CGFloat, period: CFTimeInterval) -> CABasicAnimation {
        let animation = CABasicAnimation(.rotationZ)
        animation.fromValue = angle
        animation.toValue = angle + .pi * 2
        animation.duration = period
        animation.repeatCount = .infinity
        animation.timingFunction = CAMediaTimingFunction(name: .linear)
        return animation
    }

    private static func emphasized(_ base: PaletteColor) -> PaletteColor {
        let blended = base.nsColor.blended(withFraction: HologramTuning.satelliteEmphasisBlend, of: MascotPalette.satelliteWhite.nsColor)
            ?? base.nsColor
        let rgb = blended.usingColorSpace(.sRGB) ?? blended
        return PaletteColor(rgb.redComponent, rgb.greenComponent, rgb.blueComponent)
    }
}
