import Foundation

struct AgentLane: Equatable, Sendable {
    var mascot: MascotKind
    var state: AssistantState
    var subagentCount: Int = 0
    var sessionCount: Int = 0
    var urgency: WaitUrgency = .calm
    var presentsWhenIdle = false
    var isEnabled = true
    var lastActivityAt: Date?

    var isVisible: Bool {
        isEnabled && (state.isVisibleOnTouchBar || presentsWhenIdle)
    }

    var isActive: Bool {
        isEnabled && state.isVisibleOnTouchBar
    }

    var needsAttention: Bool {
        isEnabled && (state == .waiting || state == .error)
    }

    var concurrentUnitCount: Int {
        guard isActive else {
            return 0
        }
        return max(sessionCount, 1) + max(subagentCount, 0)
    }

    static var allInactive: [AgentLane] {
        MascotKind.allCases.map { AgentLane(mascot: $0, state: .inactive) }
    }

    var inactiveCopy: AgentLane {
        AgentLane(mascot: mascot, state: .inactive, isEnabled: false)
    }
}
