import Foundation

enum HookParseError: Error, Equatable {
    case invalidJSON
    case missingEventName
    case missingSessionID
    case invalidSessionID
    case unsupportedEvent(String)
    case adapterNotImplemented(AgentSource)
}

enum HookEventParser {
    private static let identifierCharacters = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.:")
    private static let maximumIdentifierLength = 80
    private static let invalidIdentifierPlaceholder = "invalid"

    static func parse(source: AgentSource, data: Data, receivedAt: Date = Date()) throws -> AssistantEvent {
        try requireImplementedAdapter(for: source)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw HookParseError.invalidJSON
        }
        return try parse(source: source, object: object, receivedAt: receivedAt)
    }

    static func parse(source: AgentSource, object: [String: Any], receivedAt: Date = Date()) throws -> AssistantEvent {
        try requireImplementedAdapter(for: source)
        let eventName = stringValue(object["hook_event_name"])
            ?? stringValue(object["event"])
            ?? stringValue(object["hookEventName"])
        guard let eventName else {
            throw HookParseError.missingEventName
        }

        let rawSessionID = stringValue(object["session_id"])
            ?? stringValue(object["conversation_id"])
            ?? stringValue(object["sessionId"])
        guard let rawSessionID else {
            throw HookParseError.missingSessionID
        }
        guard let sessionID = identifier(rawSessionID) else {
            throw HookParseError.invalidSessionID
        }

        guard let baseKind = eventKind(for: eventName, source: source) else {
            throw HookParseError.unsupportedEvent(identifier(eventName) ?? invalidIdentifierPlaceholder)
        }
        let refinedKind = AgentCatalog.adapter(for: source).refinedKind(baseKind, in: object)
        let kind = resolveToolOutcome(resolveTurnOutcome(refinedKind, status: stringValue(object["status"])), object: object)
        let resolvedSessionID = kind.isSubagentEvent ? (parentSessionID(in: object) ?? sessionID) : sessionID

        let toolName = identifier(object["tool_name"] ?? object["toolName"])
        let notificationType = identifier(object["notification_type"] ?? object["notificationType"])
        let isTestEvent = boolValue(object["starkbar_test_event"]) ?? false

        return AssistantEvent(
            source: source,
            sessionID: resolvedSessionID,
            kind: kind,
            toolName: toolName,
            notificationType: notificationType,
            isTestEvent: isTestEvent,
            receivedAt: receivedAt,
            subagentID: kind.isSubagentEvent ? subagentID(in: object) : nil,
            workingDirectory: workingDirectory(in: object)
        )
    }

    private static func resolveTurnOutcome(_ kind: AssistantEventKind, status: String?) -> AssistantEventKind {
        guard kind == .turnCompleted else {
            return kind
        }
        switch status {
        case "error":
            return .turnFailed
        case "aborted":
            return .turnAborted
        default:
            return kind
        }
    }

    private static func resolveToolOutcome(_ kind: AssistantEventKind, object: [String: Any]) -> AssistantEventKind {
        guard kind == .toolFailed else {
            return kind
        }
        if boolValue(object["is_interrupt"]) == true {
            return .turnAborted
        }
        return stringValue(object["failure_type"]) == "permission_denied" ? .toolFinished : kind
    }

    static let maximumWorkingDirectoryLength = 512

    static func validatedWorkingDirectory(_ text: String) -> String? {
        guard text.hasPrefix("/"), text.count <= maximumWorkingDirectoryLength else {
            return nil
        }
        let hasControl = text.unicodeScalars.contains { $0.value < 0x20 || $0.value == 0x7F }
        let climbs = text.split(separator: "/", omittingEmptySubsequences: false).contains("..")
        return hasControl || climbs ? nil : text
    }

    private static func workingDirectory(in object: [String: Any]) -> String? {
        (object["cwd"] as? String).flatMap(validatedWorkingDirectory)
    }

    private static func subagentID(in object: [String: Any]) -> String? {
        identifier(object["subagent_id"] ?? object["agent_id"] ?? object["subagentId"])
    }

    private static func parentSessionID(in object: [String: Any]) -> String? {
        identifier(object["parent_conversation_id"])
    }

    private static func identifier(_ value: Any?) -> String? {
        stringValue(value).flatMap(validatedIdentifier)
    }

    static func validatedIdentifier(_ text: String) -> String? {
        guard !text.isEmpty, text.count <= maximumIdentifierLength else {
            return nil
        }
        let allowed = text.unicodeScalars.allSatisfy { identifierCharacters.contains($0) }
        return allowed ? text : nil
    }

    private static func requireImplementedAdapter(for source: AgentSource) throws {
        guard AgentCatalog.adapter(for: source).isImplemented else {
            throw HookParseError.adapterNotImplemented(source)
        }
    }

    private static func eventKind(for eventName: String, source: AgentSource) -> AssistantEventKind? {
        AgentCatalog.adapter(for: source).eventKind(from: eventName)
    }

    private static func stringValue(_ value: Any?) -> String? {
        if let string = value as? String {
            let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        return nil
    }

    private static func boolValue(_ value: Any?) -> Bool? {
        value as? Bool
    }
}
