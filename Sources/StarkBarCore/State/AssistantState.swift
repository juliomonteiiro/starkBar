import Foundation

enum AssistantState: String, Codable, Equatable, Sendable {
    case idle
    case thinking
    case working
    case waiting
    case completed
    case error
    case inactive

    var displayName: String {
        switch self {
        case .idle:
            return "IDLE"
        case .thinking:
            return "THINKING"
        case .working:
            return "WORKING"
        case .waiting:
            return "WAITING"
        case .completed:
            return "DONE"
        case .error:
            return "ERROR"
        case .inactive:
            return "INACTIVE"
        }
    }

    var priority: Int {
        switch self {
        case .waiting:
            return 4
        case .completed, .error:
            return 3
        case .thinking, .working:
            return 2
        case .idle:
            return 1
        case .inactive:
            return 0
        }
    }

    var isVisibleOnTouchBar: Bool {
        self != .idle && self != .inactive
    }
}

enum AssistantEventKind: String, Codable, Equatable, Sendable {
    case sessionStart
    case promptSubmitted
    case toolStarted
    case toolFinished
    case toolFailed
    case thinkingTick
    case permissionRequested
    case notification
    case turnCompleted
    case turnFailed
    case turnAborted
    case subagentStarted
    case subagentStopped
    case sessionEnded

    var isSubagentEvent: Bool {
        self == .subagentStarted || self == .subagentStopped
    }
}

struct AssistantEvent: Equatable, Sendable {
    var source: AgentSource
    var sessionID: String
    var kind: AssistantEventKind
    var toolName: String?
    var notificationType: String?
    var isTestEvent: Bool
    var receivedAt: Date
    var subagentID: String? = nil
    var workingDirectory: String? = nil
}
