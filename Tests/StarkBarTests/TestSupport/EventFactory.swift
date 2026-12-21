import Foundation
@testable import StarkBarCore

enum EventFactory {
    static let epoch = Date(timeIntervalSince1970: 1_800_000_000)

    static func make(
        _ kind: AssistantEventKind,
        at date: Date = EventFactory.epoch,
        session: String = "s1",
        source: AgentSource = .claudeCode,
        tool: String? = nil,
        notification: String? = nil,
        subagentID: String? = nil
    ) -> AssistantEvent {
        AssistantEvent(
            source: source,
            sessionID: session,
            kind: kind,
            toolName: tool,
            notificationType: notification,
            isTestEvent: true,
            receivedAt: date,
            subagentID: subagentID
        )
    }
}
