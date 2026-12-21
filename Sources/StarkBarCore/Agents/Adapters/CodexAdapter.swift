import Foundation

struct CodexAdapter: ModeInstallerProviding {
    let source = AgentSource.codex
    let isImplemented = true
    let installedEvents = HookEntryCatalog.codexEvents
    let supportedModes: [IntegrationMode] = [.cliHooks, .alternativeCommand, .manual]

    private static let eventNames = Set(HookEntryCatalog.codexEvents)

    func eventKind(from eventName: String) -> AssistantEventKind? {
        Self.eventNames.contains(eventName) ? HookEventNames.kind(for: eventName) : nil
    }

    static func codexDirectory(in home: URL) -> URL {
        home.appendingPathComponent(".codex")
    }

    static func configurationURL(in home: URL) -> URL {
        codexDirectory(in: home).appendingPathComponent("hooks.json")
    }

    static func configTomlURL(in home: URL) -> URL {
        codexDirectory(in: home).appendingPathComponent("config.toml")
    }

    static func forwarderScriptURL(in home: URL) -> URL {
        codexDirectory(in: home).appendingPathComponent("hooks/\(HookEntryCatalog.codexForwarderFileName)")
    }

    func installation(in context: AgentInstallContext) -> AgentInstallation? {
        hooksInstallation(in: context)
    }

    func installation(for mode: IntegrationMode, in context: AgentInstallContext) -> AgentInstallation? {
        mode == .cliHooks ? hooksInstallation(in: context) : nil
    }

    func modeInstaller(for mode: IntegrationMode, in context: AgentInstallContext) -> (any AgentModeInstaller)? {
        mode == .alternativeCommand ? CodexNotifyInstaller(homeDirectory: context.homeDirectory, port: context.port) : nil
    }

    private func hooksInstallation(in context: AgentInstallContext) -> AgentInstallation {
        let home = context.homeDirectory
        let url = Self.configurationURL(in: home)
        let script = Self.forwarderScriptURL(in: home)
        let target = HookEntryCatalog(port: context.port).codexTarget(url: url)
        let events = installedEvents
        return AgentInstallation(
            configurationURL: url,
            backupName: target.backupName,
            target: target,
            forwarder: ForwarderPlacement(scriptURL: script, legacyScriptURL: nil),
            previewBlock: { isInstalled in
                """
                Codex CLI: \(url.path)
                - adicionar command hooks que só encaminham metadados
                - eventos (\(events.count)): \(events.joined(separator: ", "))
                - script: \(script.path)
                - preservar hooks já existentes
                - \(Strings.Codex.trustHooksNotice)
                - instalado: \(isInstalled ? "sim" : "não")
                """
            }
        )
    }
}
