import Foundation

enum DemoAction: Equatable {
    case state(AssistantState)
    case waiting(after: TimeInterval)
    case toolFailure
    case subagents(Int)
}

struct DemoStep: Equatable {
    var delay: TimeInterval
    var mascot: MascotKind
    var action: DemoAction
}

enum DemoScript {
    static let sessionID = "simulator"
    static let toolName = "SIM"
    static let maximumSubagents = 6

    static let legacySteps: [DemoStep] = [
        DemoStep(delay: 0, mascot: .jarvis, action: .state(.thinking)),
        DemoStep(delay: 0.7, mascot: .ultron, action: .state(.thinking)),
        DemoStep(delay: 2.2, mascot: .jarvis, action: .state(.working)),
        DemoStep(delay: 2.9, mascot: .ultron, action: .state(.working)),
        DemoStep(delay: 3.6, mascot: .jarvis, action: .state(.working)),
        DemoStep(delay: 4.6, mascot: .ultron, action: .toolFailure),
        DemoStep(delay: 6.0, mascot: .jarvis, action: .toolFailure),
        DemoStep(delay: 7.4, mascot: .jarvis, action: .subagents(1)),
        DemoStep(delay: 8.2, mascot: .jarvis, action: .subagents(2)),
        DemoStep(delay: 8.4, mascot: .ultron, action: .subagents(2)),
        DemoStep(delay: 9.0, mascot: .jarvis, action: .subagents(3)),
        DemoStep(delay: 9.8, mascot: .jarvis, action: .subagents(4)),
        DemoStep(delay: 10.6, mascot: .jarvis, action: .subagents(5)),
        DemoStep(delay: 12.6, mascot: .jarvis, action: .subagents(0)),
        DemoStep(delay: 12.8, mascot: .ultron, action: .subagents(0)),
        DemoStep(delay: 14.0, mascot: .jarvis, action: .waiting(after: 0)),
        DemoStep(delay: 14.4, mascot: .ultron, action: .waiting(after: 0)),
        DemoStep(delay: 17.0, mascot: .jarvis, action: .waiting(after: 20)),
        DemoStep(delay: 17.4, mascot: .ultron, action: .waiting(after: 20)),
        DemoStep(delay: 20.0, mascot: .jarvis, action: .waiting(after: 50)),
        DemoStep(delay: 20.4, mascot: .ultron, action: .waiting(after: 50)),
        DemoStep(delay: 23.4, mascot: .jarvis, action: .state(.thinking)),
        DemoStep(delay: 23.8, mascot: .ultron, action: .state(.thinking)),
        DemoStep(delay: 25.0, mascot: .ultron, action: .state(.completed)),
        DemoStep(delay: 26.6, mascot: .jarvis, action: .state(.completed))
    ]

    static let steps: [DemoStep] = steps(for: [.jarvis, .ultron])

    static let extraAgentStagger: TimeInterval = 0.3

    static func steps(for mascots: [MascotKind]) -> [DemoStep] {
        let template = legacySteps.filter { $0.mascot == .ultron }
        var result: [DemoStep] = []
        var extraIndex = 0
        for mascot in mascots {
            if mascot == .jarvis || mascot == .ultron {
                result += legacySteps.filter { $0.mascot == mascot }
            } else {
                extraIndex += 1
                let shift = extraAgentStagger * Double(extraIndex)
                result += template.map { DemoStep(delay: $0.delay + shift, mascot: mascot, action: $0.action) }
            }
        }
        return result.enumerated()
            .sorted { ($0.element.delay, $0.offset) < ($1.element.delay, $1.offset) }
            .map(\.element)
    }

    static func events(for step: DemoStep, now: Date = Date()) -> [AssistantEvent] {
        switch step.action {
        case .state(let state):
            return [event(for: state, mascot: step.mascot, now: now)]
        case .waiting(let age):
            return [event(kind: .permissionRequested, mascot: step.mascot, now: now.addingTimeInterval(-age))]
        case .toolFailure:
            return [event(kind: .toolFailed, mascot: step.mascot, now: now, toolName: toolName)]
        case .subagents(let count):
            return (1...maximumSubagents).map { index in
                event(
                    kind: index <= count ? .subagentStarted : .subagentStopped,
                    mascot: step.mascot,
                    now: now,
                    subagentID: "demo-\(index)"
                )
            }
        }
    }

    static func event(for state: AssistantState, mascot: MascotKind, now: Date) -> AssistantEvent {
        event(kind: kind(for: state), mascot: mascot, now: now, toolName: state == .working ? toolName : nil)
    }

    static func event(
        kind: AssistantEventKind,
        mascot: MascotKind,
        now: Date,
        toolName: String? = nil,
        subagentID: String? = nil
    ) -> AssistantEvent {
        AssistantEvent(
            source: mascot.source,
            sessionID: sessionID,
            kind: kind,
            toolName: toolName,
            notificationType: nil,
            isTestEvent: true,
            receivedAt: now,
            subagentID: subagentID
        )
    }

    static func kind(for state: AssistantState) -> AssistantEventKind {
        switch state {
        case .idle:
            return .turnAborted
        case .inactive:
            return .sessionEnded
        case .thinking:
            return .promptSubmitted
        case .working:
            return .toolStarted
        case .waiting:
            return .permissionRequested
        case .completed:
            return .turnCompleted
        case .error:
            return .turnFailed
        }
    }
}
