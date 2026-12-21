import Foundation

extension HookEntryCatalog {
    static let copilotEvents = [
        "SessionStart",
        "UserPromptSubmit",
        "PreToolUse",
        "PostToolUse",
        "PostToolUseFailure",
        "Stop",
        "SubagentStart",
        "SubagentStop",
        "ErrorOccurred",
        "Notification",
        "SessionEnd"
    ]

    static let copilotSource = "copilot"
    static let copilotHookMarkerVariable = "STARKBAR_HOOK"
    static let copilotHookMarkerValue = "copilot"
    static let copilotHookTimeoutSeconds = 5
    static let copilotEmptyOutput = "{}"
    static let copilotHooksDirectoryName = "hooks"
    static let copilotHooksFileName = "starkbar.json"
    static let copilotConfigurationVersion = 1
    static let copilotBackupName = "copilot-hooks"

    func copilotForwarderCommand(scriptPath: String) -> String {
        let script = Self.copilotShellQuoted(scriptPath)
        let portPrefix = port == Int(AppConfiguration.defaultServerPort) ? "" : "\(Self.portVariable)=\(port) "
        return "[ -x \(script) ] && \(portPrefix)\(script) \(Self.copilotSource) || echo '\(Self.copilotEmptyOutput)'"
    }

    func copilotElement(command: String) -> [String: Any] {
        [
            "type": "command",
            "bash": command,
            "env": [Self.copilotHookMarkerVariable: Self.copilotHookMarkerValue],
            "timeoutSec": Self.copilotHookTimeoutSeconds
        ]
    }

    func copilotTarget(url: URL, command: String) -> HookTarget {
        HookTarget(
            backupName: Self.copilotBackupName,
            url: url,
            events: Self.copilotEvents,
            expectedElement: copilotElement(command: command),
            containsOurs: { element, _ in
                Self.isCopilotEntry(element)
            },
            strippingOurs: { element in
                Self.isCopilotEntry(element) ? nil : element
            }
        )
    }

    static func isCopilotEntry(_ entry: [String: Any]) -> Bool {
        if let environment = entry["env"] as? [String: Any], environment[copilotHookMarkerVariable] as? String == copilotHookMarkerValue {
            return true
        }
        guard let command = entry["bash"] as? String else {
            return false
        }
        let pattern = #"^\[ -x '.*starkbar-forward-event\.sh' \] && (STARKBAR_PORT=[0-9]{1,5} )?'.*starkbar-forward-event\.sh' copilot \|\| echo '\{\}'$"#
        return command.range(of: pattern, options: .regularExpression) != nil
    }

    private static func copilotShellQuoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
