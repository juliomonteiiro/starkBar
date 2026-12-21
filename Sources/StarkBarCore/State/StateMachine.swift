import Foundation

enum StateMachine {
    private static let sessionOpeningKinds: Set<AssistantEventKind> = [
        .sessionStart, .promptSubmitted, .toolStarted, .permissionRequested, .turnCompleted, .turnFailed
    ]
    private static let inTurnOnlyKinds: Set<AssistantEventKind> = [
        .toolFinished, .toolFailed, .notification, .subagentStarted
    ]

    static func accepts(_ kind: AssistantEventKind, in state: AssistantState?) -> Bool {
        switch state ?? .inactive {
        case .inactive:
            return sessionOpeningKinds.contains(kind)
        case .idle:
            return !inTurnOnlyKinds.contains(kind)
        case .completed, .error:
            return !inTurnOnlyKinds.contains(kind) && kind != .thinkingTick
        case .thinking, .working, .waiting:
            return true
        }
    }

    static func nextState(from current: AssistantState, event: AssistantEvent) -> AssistantState {
        switch event.kind {
        case .sessionStart:
            return current == .inactive || current == .completed ? .idle : current
        case .promptSubmitted:
            return .thinking
        case .toolFinished:
            return isInTurn(current) ? .thinking : current
        case .toolStarted:
            return .working
        case .toolFailed:
            return current == .waiting ? .thinking : current
        case .thinkingTick:
            return current == .idle || current == .thinking || current == .working ? .thinking : current
        case .subagentStarted, .subagentStopped:
            return current
        case .permissionRequested:
            return .waiting
        case .notification:
            return notificationState(from: current, type: event.notificationType)
        case .turnCompleted:
            return .completed
        case .turnFailed:
            return .error
        case .turnAborted:
            return .idle
        case .sessionEnded:
            return .inactive
        }
    }

    private static func isInTurn(_ state: AssistantState) -> Bool {
        state == .thinking || state == .working || state == .waiting
    }

    private static func notificationState(from current: AssistantState, type: String?) -> AssistantState {
        switch type {
        case "permission_prompt", "elicitation_dialog", "elicitation_url_dialog", "agent_needs_input":
            return isInTurn(current) ? .waiting : current
        case "idle_prompt", "agent_completed":
            return current == .inactive ? .inactive : .idle
        default:
            return current
        }
    }
}
