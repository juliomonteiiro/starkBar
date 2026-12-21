import Foundation

struct CopilotAdapter: AgentAdapter {
    static let testedVersion = "1.0.129"
    static let recoverableErrorFlag = "recoverable"

    let source = AgentSource.copilot
    let isImplemented = true
    let installedEvents = HookEntryCatalog.copilotEvents
    let supportedModes: [IntegrationMode] = [.cliHooks, .manual]

    func eventKind(from eventName: String) -> AssistantEventKind? {
        switch eventName {
        case "SessionStart", "sessionStart":
            return .sessionStart
        case "UserPromptSubmit", "userPromptSubmitted":
            return .promptSubmitted
        case "PreToolUse", "preToolUse":
            return .toolStarted
        case "PostToolUse", "postToolUse":
            return .toolFinished
        case "PostToolUseFailure", "postToolUseFailure":
            return .toolFailed
        case "PermissionRequest", "permissionRequest":
            return .permissionRequested
        case "Stop", "agentStop":
            return .turnCompleted
        case "SubagentStart", "subagentStart":
            return .subagentStarted
        case "SubagentStop", "subagentStop":
            return .subagentStopped
        case "ErrorOccurred", "errorOccurred":
            return .turnFailed
        case "Notification", "notification":
            return .notification
        case "SessionEnd", "sessionEnd":
            return .sessionEnded
        default:
            return nil
        }
    }

    func refinedKind(_ kind: AssistantEventKind, in object: [String: Any]) -> AssistantEventKind {
        guard kind == .turnFailed, object[Self.recoverableErrorFlag] as? Bool == true else {
            return kind
        }
        return .toolFailed
    }

    static func hooksDirectory(in home: URL) -> URL {
        home
            .appendingPathComponent(".copilot", isDirectory: true)
            .appendingPathComponent(HookEntryCatalog.copilotHooksDirectoryName, isDirectory: true)
    }

    static func configurationURL(in home: URL) -> URL {
        hooksDirectory(in: home).appendingPathComponent(HookEntryCatalog.copilotHooksFileName)
    }

    static func forwarderScriptURL(in home: URL) -> URL {
        hooksDirectory(in: home).appendingPathComponent("\(HookEntryCatalog.forwarderName).sh")
    }

    func installation(in context: AgentInstallContext) -> AgentInstallation? {
        installation(for: .cliHooks, in: context)
    }

    func installation(for mode: IntegrationMode, in context: AgentInstallContext) -> AgentInstallation? {
        let home = context.homeDirectory
        let url = Self.configurationURL(in: home)
        let script = Self.forwarderScriptURL(in: home)
        let catalog = HookEntryCatalog(port: context.port)
        let events = installedEvents
        let command: String
        let forwarder: ForwarderPlacement?
        switch mode {
        case .cliHooks:
            command = catalog.copilotForwarderCommand(scriptPath: script.path)
            forwarder = ForwarderPlacement(scriptURL: script, legacyScriptURL: nil)
        case .alternativeCommand:
            guard let alternative = context.alternativeCommand?.trimmingCharacters(in: .whitespacesAndNewlines), !alternative.isEmpty else {
                return nil
            }
            command = alternative
            forwarder = nil
        case .ideExtension, .manual:
            return nil
        }
        let target = catalog.copilotTarget(url: url, command: command)
        return AgentInstallation(
            configurationURL: url,
            backupName: target.backupName,
            target: target,
            forwarder: forwarder,
            prepareRoot: { root in
                var root = root
                if root["version"] == nil {
                    root["version"] = HookEntryCatalog.copilotConfigurationVersion
                }
                return root
            },
            previewBlock: { isInstalled in
                Strings.Copilot.previewBlock(
                    configurationPath: url.path,
                    scriptPath: script.path,
                    events: events,
                    mode: mode,
                    isInstalled: isInstalled
                )
            }
        )
    }
}
