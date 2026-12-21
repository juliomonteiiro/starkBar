import Foundation

enum IntegrationInstallState: Equatable, Sendable {
    case notInstalled
    case installed
    case outdated
    case conflict(existingProgram: String)
}

protocol AgentModeInstaller {
    var mode: IntegrationMode { get }
    var configurationURL: URL { get }
    func state(bundledForwarder: Data?) -> IntegrationInstallState
    func preflight() throws
    func install(forwarderData: Data) throws
    func uninstall() throws
    func previewBlock() -> String
}

protocol ModeInstallerProviding: AgentAdapter {
    func modeInstaller(for mode: IntegrationMode, in context: AgentInstallContext) -> (any AgentModeInstaller)?
}

extension AgentAdapter {
    func customModeInstaller(for mode: IntegrationMode, in context: AgentInstallContext) -> (any AgentModeInstaller)? {
        (self as? any ModeInstallerProviding)?.modeInstaller(for: mode, in: context)
    }
}
