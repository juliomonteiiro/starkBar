import Foundation

struct HookEntryCatalog {
    static let marker = "starkbar"
    static let hookHeader = "X-StarkBar-Hook"
    static let forwarderName = "starkbar-forward-event"
    static let portVariable = "STARKBAR_PORT"
    static let forwarderVersionMarker = "starkbar-forwarder-version"

    static func forwarderVersion(in script: Data) -> String? {
        guard let text = String(data: script.prefix(512), encoding: .utf8) else {
            return nil
        }
        for line in text.split(separator: "\n", omittingEmptySubsequences: true).prefix(8) {
            let prefix = "# \(forwarderVersionMarker):"
            guard line.hasPrefix(prefix) else {
                continue
            }
            let value = line.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
            return value.isEmpty ? nil : value
        }
        return nil
    }

    static let legacyMarker = "jarvis-claude-touchbar"
    static let legacyHeader = "X-Jarvis-Hook"
    static let legacyForwarderName = "jarvis-forward-event"

    static let claudeEvents = [
        "SessionStart",
        "UserPromptSubmit",
        "PreToolUse",
        "PostToolUse",
        "PostToolUseFailure",
        "SubagentStart",
        "SubagentStop",
        "PermissionRequest",
        "Notification",
        "Stop",
        "StopFailure",
        "Interrupt",
        "SessionEnd"
    ]

    static let claudeInterruptMinimumVersion = "2.1.335"

    static let cursorEvents = [
        "sessionStart",
        "sessionEnd",
        "beforeSubmitPrompt",
        "preToolUse",
        "postToolUse",
        "postToolUseFailure",
        "subagentStart",
        "subagentStop",
        "stop",
        "afterAgentThought"
    ]

    let port: Int

    var claudeURL: String {
        "http://127.0.0.1:\(port)/v1/hooks/claude"
    }

    var cursorCommand: String {
        let prefix = port == Int(AppConfiguration.defaultServerPort) ? "" : "\(Self.portVariable)=\(port) "
        return "\(prefix)./hooks/\(Self.forwarderName).sh cursor"
    }

    var claudeElement: [String: Any] {
        [
            "hooks": [
                [
                    "type": "http",
                    "url": claudeURL,
                    "timeout": 2,
                    "headers": [Self.hookHeader: Self.marker]
                ]
            ]
        ]
    }

    var cursorElement: [String: Any] {
        ["command": cursorCommand]
    }

    func claudeTarget(url: URL) -> HookTarget {
        HookTarget(
            backupName: "claude-settings",
            url: url,
            events: Self.claudeEvents,
            expectedElement: claudeElement,
            containsOurs: { element, includeLegacy in
                guard let handlers = element["hooks"] as? [[String: Any]] else {
                    return false
                }
                return handlers.contains { Self.isClaudeHandler($0, includeLegacy: includeLegacy) }
            },
            strippingOurs: { element in
                guard let handlers = element["hooks"] as? [[String: Any]] else {
                    return element
                }
                let remaining = handlers.filter { !Self.isClaudeHandler($0, includeLegacy: true) }
                guard remaining.count != handlers.count else {
                    return element
                }
                guard !remaining.isEmpty else {
                    return nil
                }
                var kept = element
                kept["hooks"] = remaining
                return kept
            }
        )
    }

    func cursorTarget(url: URL) -> HookTarget {
        HookTarget(
            backupName: "cursor-hooks",
            url: url,
            events: Self.cursorEvents,
            expectedElement: cursorElement,
            containsOurs: { element, includeLegacy in
                Self.isCursorEntry(element, includeLegacy: includeLegacy)
            },
            strippingOurs: { element in
                Self.isCursorEntry(element, includeLegacy: true) ? nil : element
            }
        )
    }

    static func isClaudeHandler(_ handler: [String: Any], includeLegacy: Bool) -> Bool {
        let headers = handler["headers"] as? [String: String]
        if headers?[hookHeader] == marker {
            return true
        }
        if let url = handler["url"] as? String, matches(url, pattern: #"^http://127\.0\.0\.1:[0-9]{1,5}/v1/hooks/claude$"#) {
            return true
        }
        return includeLegacy && headers?[legacyHeader] == legacyMarker
    }

    static func isCursorEntry(_ entry: [String: Any], includeLegacy: Bool) -> Bool {
        guard let command = entry["command"] as? String else {
            return false
        }
        let current = #"^(STARKBAR_PORT=[0-9]{1,5} )?\./hooks/starkbar-forward-event\.sh cursor$"#
        let legacy = #"^\./hooks/jarvis-forward-event\.sh cursor$"#
        return matches(command, pattern: current) || (includeLegacy && matches(command, pattern: legacy))
    }

    private static func matches(_ value: String, pattern: String) -> Bool {
        value.range(of: pattern, options: .regularExpression) != nil
    }
}
