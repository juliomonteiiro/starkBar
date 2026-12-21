import CoreGraphics
import Foundation

struct EffectsContext: Equatable, Sendable {
    static let off = EffectsContext(intensity: 0, reducesMotion: false)
    static let full = EffectsContext(intensity: 1, reducesMotion: false)

    let intensity: Double
    let reducesMotion: Bool

    init(intensity: Double, reducesMotion: Bool) {
        self.intensity = intensity.isFinite ? min(max(intensity, 0), 1) : 0
        self.reducesMotion = reducesMotion
    }

    var isEnabled: Bool {
        intensity > 0
    }

    var motionWeight: Double {
        reducesMotion ? 0.5 : 1
    }
}

enum AlertKind: Equatable, Sendable {
    case waiting
    case error
}

extension AlertKind {
    var tint: PaletteColor {
        self == .error ? MascotPalette.glitchRed : MascotPalette.glitchAmber
    }
}

struct AlertPlan: Equatable, Sendable {
    var kind: AlertKind
    var opacity: Float
    var reach: CGFloat
    var pulsePeriod: TimeInterval?

    var isAnimated: Bool {
        pulsePeriod != nil
    }
}

struct AgentEffectPlan: Equatable, Sendable {
    var mascot: MascotKind
    var isActive: Bool
    var isDimmed: Bool
    var emphasisScale: CGFloat
    var glowAlpha: CGFloat
    var viewAlpha: CGFloat
    var alert: AlertPlan?
    var badge: Int?

    var isNeutral: Bool {
        emphasisScale == 1 && glowAlpha == 0 && alert == nil && badge == nil
    }
}

struct LinkPlan: Equatable, Sendable {
    var from: MascotKind
    var to: MascotKind
    var opacity: Float
    var flowPeriod: TimeInterval?

    var isAnimated: Bool {
        flowPeriod != nil
    }
}

struct MultiAgentEffectsPlan: Equatable, Sendable {
    static let dimmedAlpha: CGFloat = 0.42
    static let activeScaleGain = 0.06
    static let idleScaleLoss = 0.10
    static let activeGlowAlpha = 0.34
    static let waitingPeriods: [WaitUrgency: TimeInterval] = [.calm: 1.5, .attention: 1.1, .urgent: 0.8]
    static let errorPeriod: TimeInterval = 0.9
    static let linkFlowPeriod: TimeInterval = 1.6
    static let badgeCeiling = 9
    static let minimumMultiAgentCount = 2

    var agents: [MascotKind: AgentEffectPlan]
    var links: [LinkPlan]
    var activeAgentCount: Int
    var concurrentUnitCount: Int
    var context: EffectsContext

    var isMultiAgent: Bool {
        activeAgentCount >= Self.minimumMultiAgentCount
    }

    var isNeutral: Bool {
        links.isEmpty && agents.values.allSatisfy(\.isNeutral)
    }

    static func make(lanes: [AgentLane], selection: LaneSelection, context: EffectsContext) -> MultiAgentEffectsPlan {
        let byMascot = Dictionary(lanes.map { ($0.mascot, $0) }, uniquingKeysWith: { _, last in last })
        var agents: [MascotKind: AgentEffectPlan] = [:]
        for entry in selection.shown {
            guard let lane = byMascot[entry.mascot] else {
                continue
            }
            agents[entry.mascot] = agentPlan(lane: lane, isDimmed: entry.isDimmed, context: context)
        }
        let activeLanes = selection.shown.compactMap { byMascot[$0.mascot] }.filter(\.isActive)
        return MultiAgentEffectsPlan(
            agents: agents,
            links: links(selection: selection, lanes: byMascot, context: context),
            activeAgentCount: activeLanes.count,
            concurrentUnitCount: activeLanes.reduce(0) { $0 + $1.concurrentUnitCount },
            context: context
        )
    }

    static func shouldPulseOnTransition(
        from previous: AssistantState?,
        to next: AssistantState,
        context: EffectsContext
    ) -> Bool {
        guard context.isEnabled, !context.reducesMotion, previous != next else {
            return false
        }
        return next.isVisibleOnTouchBar || previous?.isVisibleOnTouchBar == true
    }

    private static func agentPlan(lane: AgentLane, isDimmed: Bool, context: EffectsContext) -> AgentEffectPlan {
        let weight = context.intensity * context.motionWeight
        let isActive = lane.isActive
        let scale = isActive ? 1 + activeScaleGain * weight : (isDimmed ? 1 - idleScaleLoss * weight : 1)
        let glow = isActive ? activeGlowAlpha * weight : 0
        let units = lane.concurrentUnitCount
        return AgentEffectPlan(
            mascot: lane.mascot,
            isActive: isActive,
            isDimmed: isDimmed,
            emphasisScale: CGFloat(scale),
            glowAlpha: CGFloat(glow),
            viewAlpha: isDimmed ? dimmedAlpha : 1,
            alert: context.isEnabled ? alertPlan(lane: lane, context: context) : nil,
            badge: context.isEnabled && units >= minimumMultiAgentCount ? units : nil
        )
    }

    private static func alertPlan(lane: AgentLane, context: EffectsContext) -> AlertPlan? {
        guard lane.needsAttention else {
            return nil
        }
        let kind: AlertKind = lane.state == .error ? .error : .waiting
        let period: TimeInterval = kind == .error ? errorPeriod : (waitingPeriods[lane.urgency] ?? 1.5)
        if context.reducesMotion {
            return AlertPlan(kind: kind, opacity: Float(0.3 + 0.3 * context.intensity), reach: 1, pulsePeriod: nil)
        }
        return AlertPlan(
            kind: kind,
            opacity: Float(0.5 + 0.5 * context.intensity),
            reach: CGFloat(1 + 0.3 * context.intensity),
            pulsePeriod: period
        )
    }

    private static func links(
        selection: LaneSelection,
        lanes: [MascotKind: AgentLane],
        context: EffectsContext
    ) -> [LinkPlan] {
        guard context.isEnabled else {
            return []
        }
        let entries = selection.shown
        var result: [LinkPlan] = []
        for index in entries.indices.dropLast() {
            let left = entries[index].mascot
            let right = entries[index + 1].mascot
            guard lanes[left]?.isActive == true, lanes[right]?.isActive == true else {
                continue
            }
            result.append(LinkPlan(
                from: left,
                to: right,
                opacity: Float((0.28 + 0.4 * context.intensity) * context.motionWeight),
                flowPeriod: context.reducesMotion ? nil : linkFlowPeriod
            ))
        }
        return result
    }
}
