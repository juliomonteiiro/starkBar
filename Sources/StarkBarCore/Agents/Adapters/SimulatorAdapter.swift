import Foundation

struct SimulatorAdapter: AgentAdapter {
    let source = AgentSource.simulator
    let isImplemented = true
    let installedEvents: [String] = []

    func eventKind(from eventName: String) -> AssistantEventKind? {
        HookEventNames.kind(for: eventName)
    }

    func installation(in context: AgentInstallContext) -> AgentInstallation? {
        nil
    }
}
