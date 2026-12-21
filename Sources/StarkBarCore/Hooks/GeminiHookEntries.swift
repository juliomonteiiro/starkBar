import Foundation

extension HookEntryCatalog {
    static let geminiEvents = [
        "SessionStart",
        "BeforeAgent",
        "BeforeTool",
        "AfterTool",
        "AfterAgent",
        "Notification",
        "SessionEnd"
    ]

    static let geminiHookName = "starkbar"
    static let geminiHookTimeoutMilliseconds = 2000
    static let geminiEmptyOutput = "{}"
    static let geminiSource = "gemini"

    func geminiForwarderCommand(scriptPath: String) -> String {
        let script = Self.shellQuoted(scriptPath)
        let portPrefix = port == Int(AppConfiguration.defaultServerPort) ? "" : "\(Self.portVariable)=\(port) "
        return "[ -x \(script) ] && \(portPrefix)\(script) \(Self.geminiSource) || echo '\(Self.geminiEmptyOutput)'"
    }

    func geminiElement(command: String) -> [String: Any] {
        [
            "hooks": [
                [
                    "type": "command",
                    "name": Self.geminiHookName,
                    "command": command,
                    "timeout": Self.geminiHookTimeoutMilliseconds
                ]
            ]
        ]
    }

    func geminiTarget(url: URL, command: String, backupName: String) -> HookTarget {
        HookTarget(
            backupName: backupName,
            url: url,
            events: Self.geminiEvents,
            expectedElement: geminiElement(command: command),
            containsOurs: { element, _ in
                guard let handlers = element["hooks"] as? [[String: Any]] else {
                    return false
                }
                return handlers.contains(where: Self.isGeminiHandler)
            },
            strippingOurs: { element in
                guard let handlers = element["hooks"] as? [[String: Any]] else {
                    return element
                }
                let remaining = handlers.filter { !Self.isGeminiHandler($0) }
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

    static func isGeminiHandler(_ handler: [String: Any]) -> Bool {
        if handler["name"] as? String == geminiHookName {
            return true
        }
        guard let command = handler["command"] as? String else {
            return false
        }
        let pattern = #"^\[ -x '.*starkbar-forward-event\.sh' \] && (STARKBAR_PORT=[0-9]{1,5} )?'.*starkbar-forward-event\.sh' gemini \|\| echo '\{\}'$"#
        return command.range(of: pattern, options: .regularExpression) != nil
    }

    static func shellQuoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
