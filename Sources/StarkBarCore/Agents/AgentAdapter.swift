import Foundation

struct AgentInstallContext: Sendable {
    var homeDirectory: URL
    var port: Int
    var alternativeCommand: String? = nil
}

struct ForwarderPlacement {
    var scriptURL: URL
    var legacyScriptURL: URL?
}

struct AgentInstallation {
    var configurationURL: URL
    var backupName: String
    var target: HookTarget
    var forwarder: ForwarderPlacement?
    var prepareRoot: ([String: Any]) -> [String: Any] = { $0 }
    var previewBlock: (_ isInstalled: Bool) -> String
}

protocol AgentAdapter: Sendable {
    var source: AgentSource { get }
    var isImplemented: Bool { get }
    var installedEvents: [String] { get }
    func eventKind(from eventName: String) -> AssistantEventKind?
    func installation(in context: AgentInstallContext) -> AgentInstallation?
    var supportedModes: [IntegrationMode] { get }
    func installation(for mode: IntegrationMode, in context: AgentInstallContext) -> AgentInstallation?
    func refinedKind(_ kind: AssistantEventKind, in object: [String: Any]) -> AssistantEventKind
}

extension AgentAdapter {
    var supportedModes: [IntegrationMode] {
        isImplemented ? [.cliHooks, .manual] : [.manual]
    }

    func installation(for mode: IntegrationMode, in context: AgentInstallContext) -> AgentInstallation? {
        mode == .cliHooks ? installation(in: context) : nil
    }

    func refinedKind(_ kind: AssistantEventKind, in object: [String: Any]) -> AssistantEventKind {
        kind
    }
}
