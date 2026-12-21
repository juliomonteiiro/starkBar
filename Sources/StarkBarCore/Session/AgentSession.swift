import Foundation

struct AgentSession: Equatable, Sendable {
    var source: AgentSource
    var sessionID: String
    var state: AssistantState
    var lastActivityAt: Date
    var waitingSince: Date? = nil
    var inactiveSince: Date? = nil
    var toolInFlight = false
    var subagents = SubagentTracker()
    var workingDirectory: String? = nil

    var key: String {
        Self.key(source: source, sessionID: sessionID)
    }

    var isActive: Bool {
        state != .inactive
    }

    static func key(source: AgentSource, sessionID: String) -> String {
        "\(source.rawValue):\(sessionID)"
    }

    mutating func track(_ event: AssistantEvent, from previous: AssistantState) {
        trackWaiting(since: event.receivedAt, previous: previous)
        trackSubagents(event)
        trackTool(event)
        trackInactivity(at: event.receivedAt)
    }

    mutating func clearTransientSignals() {
        waitingSince = nil
        toolInFlight = false
        subagents.reset()
    }

    mutating func trackInactivity(at date: Date) {
        if state == .inactive {
            inactiveSince = inactiveSince ?? date
        } else {
            inactiveSince = nil
        }
    }

    private mutating func trackWaiting(since date: Date, previous: AssistantState) {
        guard state == .waiting else {
            waitingSince = nil
            return
        }
        if previous == .waiting, let existing = waitingSince {
            waitingSince = min(existing, date)
        } else {
            waitingSince = date
        }
    }

    private mutating func trackTool(_ event: AssistantEvent) {
        switch event.kind {
        case .toolStarted:
            toolInFlight = true
        case .toolFinished, .toolFailed, .promptSubmitted, .turnCompleted, .turnFailed, .turnAborted, .sessionEnded:
            toolInFlight = false
        default:
            break
        }
    }

    private mutating func trackSubagents(_ event: AssistantEvent) {
        switch event.kind {
        case .subagentStarted:
            subagents.start(id: event.subagentID)
        case .subagentStopped:
            subagents.stop(id: event.subagentID)
        case .promptSubmitted, .turnCompleted, .turnFailed, .turnAborted, .sessionEnded:
            subagents.reset()
        default:
            break
        }
    }
}
