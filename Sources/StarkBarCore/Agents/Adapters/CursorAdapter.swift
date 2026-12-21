import Foundation

struct CursorAdapter: AgentAdapter {
    let source = AgentSource.cursor
    let isImplemented = true
    let installedEvents = HookEntryCatalog.cursorEvents

    func eventKind(from eventName: String) -> AssistantEventKind? {
        eventName == "afterAgentThought" ? .thinkingTick : HookEventNames.kind(for: eventName)
    }

    static func configurationURL(in home: URL) -> URL {
        home.appendingPathComponent(".cursor/hooks.json")
    }

    static func forwarderScriptURL(in home: URL) -> URL {
        home.appendingPathComponent(".cursor/hooks/\(HookEntryCatalog.forwarderName).sh")
    }

    static func legacyForwarderScriptURL(in home: URL) -> URL {
        home.appendingPathComponent(".cursor/hooks/\(HookEntryCatalog.legacyForwarderName).sh")
    }

    func installation(in context: AgentInstallContext) -> AgentInstallation? {
        let home = context.homeDirectory
        let url = Self.configurationURL(in: home)
        let script = Self.forwarderScriptURL(in: home)
        let legacy = Self.legacyForwarderScriptURL(in: home)
        let target = HookEntryCatalog(port: context.port).cursorTarget(url: url)
        return AgentInstallation(
            configurationURL: url,
            backupName: target.backupName,
            target: target,
            forwarder: ForwarderPlacement(scriptURL: script, legacyScriptURL: legacy),
            prepareRoot: { root in
                var root = root
                if root["version"] == nil {
                    root["version"] = 1
                }
                return root
            },
            previewBlock: { isInstalled in
                """
                Cursor: \(url.path)
                - adicionar command hooks que só encaminham metadados
                - script: \(script.path)
                - preservar hooks já existentes
                - instalado: \(isInstalled ? "sim" : "não")
                """
            }
        )
    }
}
