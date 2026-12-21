import Foundation

struct GeminiAdapter: AgentAdapter {
    static let testedVersion = "0.74.1"
    static let permissionNotificationType = "ToolPermission"
    static let toolFailureFlag = "tool_failed"

    let source = AgentSource.gemini
    let isImplemented = true
    let installedEvents = HookEntryCatalog.geminiEvents
    let supportedModes: [IntegrationMode] = [.cliHooks, .manual]

    func eventKind(from eventName: String) -> AssistantEventKind? {
        switch eventName {
        case "SessionStart":
            return .sessionStart
        case "BeforeAgent":
            return .promptSubmitted
        case "BeforeTool":
            return .toolStarted
        case "AfterTool":
            return .toolFinished
        case "AfterAgent":
            return .turnCompleted
        case "Notification":
            return .notification
        case "SessionEnd":
            return .sessionEnded
        default:
            return nil
        }
    }

    func refinedKind(_ kind: AssistantEventKind, in object: [String: Any]) -> AssistantEventKind {
        switch kind {
        case .toolFinished:
            return Self.reportsToolFailure(object) ? .toolFailed : kind
        case .notification:
            let type = object["notification_type"] as? String
            return type == Self.permissionNotificationType ? .permissionRequested : kind
        default:
            return kind
        }
    }

    static func reportsToolFailure(_ object: [String: Any]) -> Bool {
        if object[toolFailureFlag] as? Bool == true {
            return true
        }
        guard let response = object["tool_response"] as? [String: Any], let error = response["error"] else {
            return false
        }
        return !(error is NSNull)
    }

    static func configurationURL(in home: URL) -> URL {
        home.appendingPathComponent(".gemini/settings.json")
    }

    static func forwarderScriptURL(in home: URL) -> URL {
        home.appendingPathComponent(".gemini/hooks/\(HookEntryCatalog.forwarderName).sh")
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
        switch mode {
        case .cliHooks:
            let command = catalog.geminiForwarderCommand(scriptPath: script.path)
            let target = catalog.geminiTarget(url: url, command: command, backupName: "gemini-settings")
            return AgentInstallation(
                configurationURL: url,
                backupName: target.backupName,
                target: target,
                forwarder: ForwarderPlacement(scriptURL: script, legacyScriptURL: nil),
                previewBlock: { isInstalled in
                    Strings.Gemini.previewBlock(
                        configurationPath: url.path,
                        scriptPath: script.path,
                        events: events,
                        mode: mode,
                        isInstalled: isInstalled
                    )
                }
            )
        case .alternativeCommand:
            guard let command = context.alternativeCommand?.trimmingCharacters(in: .whitespacesAndNewlines), !command.isEmpty else {
                return nil
            }
            let target = catalog.geminiTarget(url: url, command: command, backupName: "gemini-settings")
            return AgentInstallation(
                configurationURL: url,
                backupName: target.backupName,
                target: target,
                forwarder: nil,
                previewBlock: { isInstalled in
                    Strings.Gemini.previewBlock(
                        configurationPath: url.path,
                        scriptPath: script.path,
                        events: events,
                        mode: mode,
                        isInstalled: isInstalled
                    )
                }
            )
        case .ideExtension, .manual:
            return nil
        }
    }
}
