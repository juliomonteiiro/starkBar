import Foundation

struct ClaudeCodeAdapter: AgentAdapter {
    let source = AgentSource.claudeCode
    let isImplemented = true
    let installedEvents = HookEntryCatalog.claudeEvents

    func eventKind(from eventName: String) -> AssistantEventKind? {
        HookEventNames.kind(for: eventName)
    }

    static func configurationURL(in home: URL) -> URL {
        home.appendingPathComponent(".claude/settings.json")
    }

    func installation(in context: AgentInstallContext) -> AgentInstallation? {
        let url = Self.configurationURL(in: context.homeDirectory)
        let target = HookEntryCatalog(port: context.port).claudeTarget(url: url)
        let events = installedEvents
        return AgentInstallation(
            configurationURL: url,
            backupName: target.backupName,
            target: target,
            forwarder: nil,
            previewBlock: { isInstalled in
                """
                Claude Code: \(url.path)
                - adicionar HTTP hooks locais em 127.0.0.1:\(context.port)
                - eventos (\(events.count)): \(events.joined(separator: ", "))
                - Interrupt (Esc) exige Claude Code \(HookEntryCatalog.claudeInterruptMinimumVersion) ou superior
                - preservar hooks já existentes
                - instalado: \(isInstalled ? "sim" : "não")
                """
            }
        )
    }
}
