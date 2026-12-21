import AppKit
import QuartzCore

@MainActor
final class MultiAgentEffectsLayer {
    static let overlayDepth: CGFloat = 100

    static let underlayDepth: CGFloat = -10

    let root = CALayer()
    let underlay = CALayer()
    private let alerts: [MascotKind: AgentAlertLayers]
    private let links: [EnergyLinkLayers]
    private(set) var isRunning = true

    init() {
        alerts = Dictionary(uniqueKeysWithValues: MascotKind.allCases.map { ($0, AgentAlertLayers(mascot: $0)) })
        links = (0..<max(MascotKind.allCases.count - 1, 1)).map { _ in EnergyLinkLayers() }
        root.zPosition = Self.overlayDepth
        root.masksToBounds = false
        underlay.zPosition = Self.underlayDepth
        underlay.masksToBounds = false
        for mascot in MascotKind.allCases {
            alerts[mascot].map { underlay.addSublayer($0.glow) }
            alerts[mascot]?.overlayLayers.forEach { root.addSublayer($0) }
        }
        for link in links {
            link.allLayers.forEach { root.addSublayer($0) }
        }
    }

    var layerCount: Int {
        Self.count(root) + Self.count(underlay) + 2
    }

    var visibleGlowMascots: [MascotKind] {
        MascotKind.allCases.filter { alerts[$0]?.glow.isHidden == false }
    }

    var visibleAlertMascots: [MascotKind] {
        MascotKind.allCases.filter { alerts[$0]?.ring.isHidden == false }
    }

    var visibleBadgeMascots: [MascotKind] {
        MascotKind.allCases.filter { alerts[$0]?.badge.isHidden == false }
    }

    var linkLayers: [EnergyLinkLayers] {
        links
    }

    var visibleLinkCount: Int {
        links.filter { !$0.line.isHidden }.count
    }

    var animatingLayerCount: Int {
        Self.animatingCount(root) + Self.animatingCount(underlay)
    }

    func alertLayers(for mascot: MascotKind) -> AgentAlertLayers? {
        alerts[mascot]
    }

    func setRunning(_ running: Bool) {
        guard running != isRunning else {
            return
        }
        isRunning = running
        if !running {
            alerts.values.forEach { $0.removeAnimations() }
            links.forEach { $0.hide() }
        }
    }

    func apply(
        plan: MultiAgentEffectsPlan,
        frames: [MascotKind: CGRect],
        tints: [MascotKind: PaletteColor],
        contentsScale: CGFloat,
        slide: (duration: TimeInterval, timing: CAMediaTimingFunction)?
    ) {
        CATransaction.begin()
        if let slide {
            CATransaction.setAnimationDuration(slide.duration)
            CATransaction.setAnimationTimingFunction(slide.timing)
        } else {
            CATransaction.setDisableActions(true)
        }
        for mascot in MascotKind.allCases {
            guard let layers = alerts[mascot] else {
                continue
            }
            guard let frame = frames[mascot], let agent = plan.agents[mascot] else {
                layers.apply(glow: 0, tint: tints[mascot] ?? MascotPalette.satelliteWhite)
                layers.apply(alert: nil, running: isRunning)
                layers.apply(badge: nil, intensity: plan.context.intensity, tint: tints[mascot] ?? MascotPalette.satelliteWhite)
                continue
            }
            layers.layout(frame: frame, contentsScale: contentsScale)
            layers.apply(glow: agent.glowAlpha, tint: tints[mascot] ?? MascotPalette.satelliteWhite)
            layers.apply(alert: agent.alert, running: isRunning)
            layers.apply(badge: agent.badge, intensity: plan.context.intensity, tint: tints[mascot] ?? MascotPalette.satelliteWhite)
        }
        applyLinks(plan: plan, frames: frames, tints: tints)
        CATransaction.commit()
    }

    func playTransition(for mascot: MascotKind, tint: PaletteColor, intensity: Double) {
        guard isRunning else {
            return
        }
        alerts[mascot]?.playTransition(tint: tint, intensity: intensity)
    }

    func resetCaches() {
        alerts.values.forEach { $0.resetAppliedState() }
        links.forEach { $0.hide() }
    }

    private func applyLinks(plan: MultiAgentEffectsPlan, frames: [MascotKind: CGRect], tints: [MascotKind: PaletteColor]) {
        let limits = frames.values.reduce(CGRect.null) { $0.union($1) }
        for (index, link) in links.enumerated() {
            guard index < plan.links.count,
                  let from = frames[plan.links[index].from],
                  let to = frames[plan.links[index].to] else {
                link.hide()
                continue
            }
            let left = tints[plan.links[index].from] ?? MascotPalette.satelliteWhite
            let right = tints[plan.links[index].to] ?? MascotPalette.satelliteWhite
            let blend = PaletteColor(
                (left.red + right.red) / 2,
                (left.green + right.green) / 2,
                (left.blue + right.blue) / 2
            )
            link.apply(plan: plan.links[index], from: from, to: to, limits: limits, tint: blend, running: isRunning)
        }
    }

    private static func count(_ layer: CALayer) -> Int {
        (layer.sublayers ?? []).reduce(0) { $0 + 1 + count($1) }
    }

    private static func animatingCount(_ layer: CALayer) -> Int {
        let own = layer.animationKeys()?.count ?? 0
        return (layer.sublayers ?? []).reduce(own) { $0 + animatingCount($1) }
    }
}
