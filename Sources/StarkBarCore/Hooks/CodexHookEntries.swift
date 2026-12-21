import Foundation

extension HookEntryCatalog {
    static let codexEvents = [
        "SessionStart",
        "UserPromptSubmit",
        "PreToolUse",
        "PermissionRequest",
        "PostToolUse",
        "Stop",
        "Interrupt",
        "SubagentStart",
        "SubagentStop",
        "SessionEnd"
    ]

    static let codexHandlerTimeoutSeconds = 2
    static let codexTestedVersion = "0.179.0"
    static let codexForwarderCommandPattern = #"^(STARKBAR_PORT=[0-9]{1,5} )?"\$HOME/\.codex/hooks/starkbar-forward-event\.sh" codex$"#
    static let codexForwarderFileName = "\(forwarderName).sh"

    var codexCommand: String {
        let prefix = port == Int(AppConfiguration.defaultServerPort) ? "" : "\(Self.portVariable)=\(port) "
        return "\(prefix)\"$HOME/.codex/hooks/\(Self.codexForwarderFileName)\" codex"
    }

    var codexElement: [String: Any] {
        [
            "hooks": [
                [
                    "type": "command",
                    "command": codexCommand,
                    "timeout": Self.codexHandlerTimeoutSeconds
                ] as [String: Any]
            ]
        ]
    }

    func codexTarget(url: URL) -> HookTarget {
        HookTarget(
            backupName: "codex-hooks",
            url: url,
            events: Self.codexEvents,
            expectedElement: codexElement,
            containsOurs: { element, _ in
                guard let handlers = element["hooks"] as? [[String: Any]] else {
                    return false
                }
                return handlers.contains(where: Self.isCodexHandler)
            },
            strippingOurs: { element in
                guard let handlers = element["hooks"] as? [[String: Any]] else {
                    return element
                }
                let remaining = handlers.filter { !Self.isCodexHandler($0) }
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

    static func isCodexHandler(_ handler: [String: Any]) -> Bool {
        guard handler["type"] as? String == "command", let command = handler["command"] as? String else {
            return false
        }
        return command.range(of: codexForwarderCommandPattern, options: .regularExpression) != nil
    }
}
