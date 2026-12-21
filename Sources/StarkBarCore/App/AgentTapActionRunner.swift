import AppKit
import Foundation

@MainActor
protocol TapActionSystem: AnyObject {
    func open(url: URL) -> Bool
    func isDirectory(_ url: URL) -> Bool
    func open(folder: URL, withApplicationBundleIdentifier bundleIdentifier: String) -> Bool
    func copyToPasteboard(_ text: String)
    func launch(executable: URL, arguments: [String]) -> Bool
}

@MainActor
final class SystemTapActionSystem: TapActionSystem {
    func open(url: URL) -> Bool {
        NSWorkspace.shared.open(url)
    }

    func isDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    func open(folder: URL, withApplicationBundleIdentifier bundleIdentifier: String) -> Bool {
        guard let applicationURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            return false
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.open([folder], withApplicationAt: applicationURL, configuration: configuration) { _, error in
            if let error {
                Logger.warning("Toque: não foi possível abrir a pasta: \(error.localizedDescription)")
            }
        }
        return true
    }

    func copyToPasteboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    func launch(executable: URL, arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { finished in
            if finished.terminationStatus != 0 {
                Logger.warning("Toque: o atalho terminou com código \(finished.terminationStatus).")
            }
        }
        do {
            try process.run()
            return true
        } catch {
            Logger.warning("Toque: não foi possível executar o atalho: \(error.localizedDescription)")
            return false
        }
    }
}

@MainActor
struct TapActionHandlers {
    var openPreferences: (MascotKind) -> Void = { _ in }
    var openDiagnostics: () -> Void = {}
    var statusSummary: (MascotKind) -> String = { $0.displayName }
    var latestWorkingDirectory: (MascotKind) -> String? = { _ in nil }
    var updatePreferences: ((inout StarkBarPreferences) -> Void) -> Void = { _ in }
}

@MainActor
final class AgentTapActionRunner {
    enum Outcome: Equatable, Sendable {
        case none
        case focus(AppFocusService.Outcome)
        case projectOpened
        case projectUnknown(AppFocusService.Outcome)
        case projectFailed
        case preferencesOpened
        case diagnosticsOpened
        case statusCopied
        case muteToggled(isMuted: Bool)
        case pauseToggled(isPaused: Bool)
        case urlOpened
        case invalidURL
        case urlFailed
        case shortcutStarted
        case invalidShortcut
        case shortcutFailed
    }

    static let shortcutsExecutable = URL(fileURLWithPath: "/usr/bin/shortcuts")

    var handlers: TapActionHandlers
    private let focus: AppFocusService
    private let system: TapActionSystem

    init(
        focus: AppFocusService = AppFocusService(),
        system: TapActionSystem = SystemTapActionSystem(),
        handlers: TapActionHandlers = TapActionHandlers()
    ) {
        self.focus = focus
        self.system = system
        self.handlers = handlers
    }

    @discardableResult
    func run(mascot: MascotKind, preferences: StarkBarPreferences) -> Outcome {
        let agent = preferences[agent: mascot]
        switch agent.tapAction {
        case .none:
            return .none
        case .focusApp:
            return .focus(focusApp(for: mascot, preferences: preferences))
        case .openProject:
            return openProject(for: mascot, preferences: preferences)
        case .openPreferences:
            handlers.openPreferences(mascot)
            return .preferencesOpened
        case .openDiagnostics:
            handlers.openDiagnostics()
            return .diagnosticsOpened
        case .copyStatus:
            system.copyToPasteboard(handlers.statusSummary(mascot))
            return .statusCopied
        case .toggleMute:
            let muted = !agent.isMuted
            handlers.updatePreferences { $0[agent: mascot].isMuted = muted }
            return .muteToggled(isMuted: muted)
        case .togglePause:
            let paused = !agent.isPaused
            handlers.updatePreferences { $0[agent: mascot].isPaused = paused }
            return .pauseToggled(isPaused: paused)
        case .openURL:
            return openURL(agent.tapURL)
        case .runShortcut:
            return runShortcut(named: agent.shortcutName)
        }
    }

    private func focusApp(for mascot: MascotKind, preferences: StarkBarPreferences) -> AppFocusService.Outcome {
        focus.focus(
            bundleIdentifier: preferences.focusBundleIdentifier(for: mascot),
            launchIfClosed: preferences.tap.launchIfClosed
        )
    }

    private func openProject(for mascot: MascotKind, preferences: StarkBarPreferences) -> Outcome {
        guard let folder = workingDirectoryURL(handlers.latestWorkingDirectory(mascot)),
              let bundleIdentifier = preferences.focusBundleIdentifier(for: mascot),
              PreferencesValidation.isValidBundleIdentifier(bundleIdentifier) else {
            return .projectUnknown(focusApp(for: mascot, preferences: preferences))
        }
        return system.open(folder: folder, withApplicationBundleIdentifier: bundleIdentifier) ? .projectOpened : .projectFailed
    }

    private func workingDirectoryURL(_ path: String?) -> URL? {
        guard let path, path.hasPrefix("/"), !path.contains("\0") else {
            return nil
        }
        let url = URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL
        return system.isDirectory(url) ? url : nil
    }

    private func openURL(_ text: String?) -> Outcome {
        guard let text, let url = PreferencesValidation.tapURL(from: text) else {
            return .invalidURL
        }
        return system.open(url: url) ? .urlOpened : .urlFailed
    }

    private func runShortcut(named name: String?) -> Outcome {
        guard let name = PreferencesValidation.sanitizedShortcutName(name) else {
            return .invalidShortcut
        }
        return system.launch(executable: Self.shortcutsExecutable, arguments: ["run", name]) ? .shortcutStarted : .shortcutFailed
    }
}
