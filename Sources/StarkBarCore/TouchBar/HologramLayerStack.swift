import AppKit
import QuartzCore

struct GeometryPart {
    let layer: CAShapeLayer
    let spec: LayerSpec

    var spin: Spin? {
        spec.spin
    }
}

extension AssistantState {
    var showsMark: Bool {
        self == .completed || self == .error
    }
}

@MainActor
final class HologramLayerStack {
    let rig: any MascotRig
    let contentLayer = CALayer()
    let unitLayer = CALayer()
    let haloLayer = CAGradientLayer()
    let scanLayer = CAShapeLayer()
    let doneRing = CAShapeLayer()
    let markLayer = CAShapeLayer()
    let rippleLayer = CAShapeLayer()
    let pingLayer = CAShapeLayer()
    let coreGlowLayer = CAGradientLayer()
    let nucleusLayer = CAGradientLayer()
    let sparkLayer = CALayer()
    let satellites: SatelliteField
    let glitch = GlitchEffect()
    let parts: [GeometryPart]
    let geometryLayers: [CAShapeLayer]
    let spinners: [GeometryPart]

    private var glowingLayers: [CAShapeLayer] {
        geometryLayers + [scanLayer, doneRing, markLayer]
    }

    private let checkmarkPath = MascotGeometry.checkmark(center: HologramMetrics.center)
    private let crossPath = MascotGeometry.cross(center: HologramMetrics.center)
    private var laidOutBounds: CGRect?

    init(rig: any MascotRig) {
        self.rig = rig
        satellites = SatelliteField(mascot: rig.mascot)
        parts = rig.layers.map { spec in
            let layer = CAShapeLayer()
            layer.path = spec.path
            layer.lineWidth = spec.lineWidth
            layer.shadowPath = spec.glowPath
            layer.shadowOpacity = HologramTuning.strokeGlowOpacity * Float(spec.alpha)
            layer.shadowRadius = HologramTuning.strokeGlowRadius
            layer.shadowOffset = .zero
            return GeometryPart(layer: layer, spec: spec)
        }
        geometryLayers = parts.map(\.layer)
        spinners = parts.filter { $0.spin != nil }
        configureLayers()
    }

    var glitchTargets: GlitchTargets {
        GlitchTargets(content: contentLayer, shaking: spinners.map(\.layer), core: coreGlowLayer)
    }

    var animatedLayers: [CALayer] {
        let overlays: [CALayer] = [
            scanLayer, doneRing, markLayer, rippleLayer, pingLayer, haloLayer, coreGlowLayer, nucleusLayer, sparkLayer
        ]
        return geometryLayers + overlays
    }

    @discardableResult
    func layout(in bounds: CGRect) -> Bool {
        guard bounds != laidOutBounds else {
            return false
        }
        let side = min(bounds.width, bounds.height)
        guard side > 0 else {
            return false
        }
        laidOutBounds = bounds
        let scale = side / HologramMetrics.grid
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentLayer.bounds = bounds
        contentLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        unitLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        unitLayer.transform = CATransform3DMakeScale(scale, scale, 1)
        CATransaction.commit()
        return true
    }

    func updateMark(for state: AssistantState) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        markLayer.path = state == .error ? crossPath : checkmarkPath
        CATransaction.commit()
    }

    func applyColors(palette: MascotPalette, profile: MascotAnimationProfile, state: AssistantState, glow: CGFloat = 1) {
        let boost = profile.haloBoost
        haloLayer.colors = [
            palette.glow.cgColor(alpha: HologramTuning.scaledAlpha(
                HologramTuning.haloCenterAlpha * boost, glow: glow, cap: HologramTuning.haloCenterCap
            )),
            palette.glow.cgColor(alpha: HologramTuning.scaledAlpha(
                HologramTuning.haloMiddleAlpha * boost, glow: glow, cap: HologramTuning.haloMiddleCap
            )),
            palette.glow.cgColor(alpha: 0)
        ]
        haloLayer.opacity = profile.glowOpacity

        for part in parts {
            part.layer.shadowOpacity = HologramTuning.scaledOpacity(
                HologramTuning.strokeGlowOpacity * Float(part.spec.alpha), glow: glow
            )
            let paint = color(for: part.spec.tint, in: palette).cgColor(alpha: part.spec.alpha)
            switch part.spec.style {
            case .stroke:
                part.layer.strokeColor = paint
            case .fill:
                part.layer.fillColor = paint
            }
        }

        scanLayer.strokeColor = palette.highlight.cgColor()
        scanLayer.isHidden = !profile.showsScanArc
        doneRing.strokeColor = palette.highlight.cgColor()
        doneRing.isHidden = state != .completed
        markLayer.strokeColor = MascotPalette.markWhite.cgColor()
        markLayer.isHidden = !state.showsMark
        rippleLayer.strokeColor = palette.highlight.cgColor()
        pingLayer.strokeColor = palette.highlight.cgColor()
        rippleLayer.opacity = 0
        pingLayer.opacity = 0

        for shape in [scanLayer, doneRing, markLayer] {
            shape.shadowOpacity = HologramTuning.scaledOpacity(HologramTuning.strokeGlowOpacity, glow: glow)
        }

        let coreBoost = 1 + (boost - 1) * HologramTuning.coreGlowBoostWeight
        coreGlowLayer.colors = [
            palette.highlight.cgColor(alpha: HologramTuning.scaledAlpha(HologramTuning.coreGlowAlpha * coreBoost, glow: glow)),
            palette.core.cgColor(alpha: HologramTuning.scaledAlpha(HologramTuning.coreGlowMiddleAlpha, glow: glow)),
            palette.core.cgColor(alpha: 0)
        ]
        nucleusLayer.colors = [
            MascotPalette.nucleusWhite.cgColor(),
            palette.highlight.cgColor(),
            palette.core.cgColor()
        ]
        let coreOpacity: Float = state.showsMark ? 0 : profile.nucleusOpacity
        nucleusLayer.opacity = coreOpacity
        sparkLayer.opacity = coreOpacity

        let shadow = palette.glow.cgColor()
        for shape in glowingLayers {
            shape.shadowColor = shadow
        }
    }

    private func color(for tint: LayerTint, in palette: MascotPalette) -> PaletteColor {
        switch tint {
        case .core:
            return palette.core
        case .ring:
            return palette.ring
        case .highlight:
            return palette.highlight
        case .nucleusWhite:
            return MascotPalette.nucleusWhite
        case .mindStone:
            return MascotPalette.mindStone
        }
    }

    private func configureLayers() {
        contentLayer.opacity = 0
        unitLayer.bounds = HologramMetrics.gridBounds
        unitLayer.position = HologramMetrics.center
        contentLayer.addSublayer(unitLayer)

        configureGradient(haloLayer, side: HologramMetrics.grid + HologramMetrics.haloOutset * 2)
        haloLayer.locations = HologramTuning.haloLocations.map { NSNumber(value: $0) }
        configureGradient(coreGlowLayer, side: HologramMetrics.coreGlowDiameter)
        coreGlowLayer.locations = HologramTuning.coreGlowLocations.map { NSNumber(value: $0) }

        configureGradient(nucleusLayer, side: HologramMetrics.nucleusDiameter)
        nucleusLayer.startPoint = HologramTuning.nucleusStart
        nucleusLayer.cornerRadius = HologramMetrics.nucleusDiameter / 2
        nucleusLayer.masksToBounds = true

        place(sparkLayer, side: HologramMetrics.sparkDiameter)
        sparkLayer.backgroundColor = MascotPalette.sparkWhite.cgColor()
        sparkLayer.cornerRadius = HologramMetrics.sparkDiameter / 2

        let center = HologramMetrics.center
        scanLayer.path = MascotGeometry.arc(
            center: center,
            radius: rig.scanRadius,
            start: HologramMetrics.scanArcStart,
            end: HologramMetrics.scanArcStart + HologramMetrics.scanArcSweep
        )
        doneRing.path = MascotGeometry.arc(
            center: center,
            radius: rig.ringRadius,
            start: HologramMetrics.doneRingStart,
            end: HologramMetrics.doneRingStart - .pi * 2
        )
        let rippleCircle = MascotGeometry.circle(center: center, radius: HologramMetrics.rippleRadius)
        rippleLayer.path = rippleCircle
        pingLayer.path = rippleCircle
        scanLayer.lineWidth = HologramMetrics.scanLineWidth
        doneRing.lineWidth = HologramMetrics.doneRingLineWidth
        markLayer.lineWidth = HologramMetrics.markLineWidth
        rippleLayer.lineWidth = HologramMetrics.rippleLineWidth
        pingLayer.lineWidth = HologramMetrics.pingLineWidth
        rippleLayer.opacity = 0
        pingLayer.opacity = 0

        let strokes = geometryLayers + [scanLayer, doneRing, markLayer, rippleLayer, pingLayer]
        for shape in strokes {
            shape.fillColor = nil
            shape.lineCap = .round
            shape.lineJoin = .round
            place(shape, side: HologramMetrics.grid)
        }
        for shape in [doneRing, markLayer] {
            shape.shadowOpacity = HologramTuning.strokeGlowOpacity
            shape.shadowRadius = HologramTuning.strokeGlowRadius
            shape.shadowOffset = .zero
        }
        scanLayer.shadowPath = scanLayer.path?.copy(
            strokingWithWidth: HologramMetrics.scanLineWidth,
            lineCap: .round,
            lineJoin: .round,
            miterLimit: LayerSpec.miterLimit
        )
        scanLayer.shadowOpacity = HologramTuning.strokeGlowOpacity
        scanLayer.shadowRadius = HologramTuning.strokeGlowRadius
        scanLayer.shadowOffset = .zero

        let ordered: [CALayer] = [haloLayer] + geometryLayers + [
            scanLayer, doneRing, rippleLayer, pingLayer, coreGlowLayer, nucleusLayer, sparkLayer,
            glitch.layer, satellites.layer, markLayer
        ]
        ordered.forEach { unitLayer.addSublayer($0) }
    }

    private func configureGradient(_ gradient: CAGradientLayer, side: CGFloat) {
        gradient.type = .radial
        gradient.startPoint = HologramTuning.gradientCenter
        gradient.endPoint = HologramTuning.gradientEnd
        place(gradient, side: side)
    }

    private func place(_ layer: CALayer, side: CGFloat) {
        layer.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        layer.position = HologramMetrics.center
    }
}
