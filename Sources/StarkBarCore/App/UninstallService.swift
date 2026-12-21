import Foundation

struct UninstallOutcome: Equatable {
    var removedAgents: [AgentSource] = []
    var hookFailures: [String] = []
    var warnings: [String] = []
    var loginItemRemoved = false
    var preferencesErased = false
    var preferencesKept = false
    var logsRemoved = false

    var completed: Bool {
        hookFailures.isEmpty
    }
}

@MainActor
final class UninstallService {
    private let homeDirectory: URL
    private let hookManager: @MainActor () -> HookConfigurationManager
    private let loginItem: LoginItemControlling
    private let preferencesStore: PreferencesStore
    private let fileManager: FileManager
    private var erasedPreferences = false

    init(
        homeDirectory: URL,
        hookManager: @escaping @MainActor () -> HookConfigurationManager,
        loginItem: LoginItemControlling,
        preferencesStore: PreferencesStore,
        fileManager: FileManager = .default
    ) {
        self.homeDirectory = homeDirectory
        self.hookManager = hookManager
        self.loginItem = loginItem
        self.preferencesStore = preferencesStore
        self.fileManager = fileManager
    }

    var backupDirectory: URL {
        hookManager().backupDirectory
    }

    var logsDirectory: URL {
        homeDirectory.appendingPathComponent("Library/Logs/StarkBar", isDirectory: true)
    }

    var loginItemIsActive: Bool {
        loginItem.status == .enabled || loginItem.status == .requiresApproval
    }

    func run(keepPreferences: Bool) -> UninstallOutcome {
        var outcome = UninstallOutcome()
        removeHooks(into: &outcome)
        guard outcome.completed else {
            return outcome
        }
        removeLoginItem(into: &outcome)
        removeLogs(into: &outcome)
        if keepPreferences {
            outcome.preferencesKept = true
        } else {
            preferencesStore.erase()
            erasedPreferences = true
            outcome.preferencesErased = true
        }
        return outcome
    }

    func finalizeErasure() {
        guard erasedPreferences else {
            return
        }
        preferencesStore.erase()
    }

    private func removeHooks(into outcome: inout UninstallOutcome) {
        let manager = hookManager()
        for source in AgentCatalog.hookSources {
            do {
                try manager.uninstallEverything(for: [source])
                outcome.removedAgents.append(source)
            } catch {
                let product = AgentCatalog.productName(for: source)
                outcome.hookFailures.append(Strings.Uninstall.hookFailure(product: product, reason: error.localizedDescription))
            }
        }
    }

    private func removeLoginItem(into outcome: inout UninstallOutcome) {
        guard loginItemIsActive else {
            return
        }
        do {
            try loginItem.setEnabled(false)
            outcome.loginItemRemoved = true
        } catch {
            outcome.warnings.append(Strings.Uninstall.loginItemWarning(reason: error.localizedDescription))
        }
    }

    private func removeLogs(into outcome: inout UninstallOutcome) {
        guard fileManager.fileExists(atPath: logsDirectory.path) else {
            return
        }
        do {
            try fileManager.removeItem(at: logsDirectory)
            outcome.logsRemoved = true
        } catch {
            outcome.warnings.append(Strings.Uninstall.logsWarning(reason: error.localizedDescription))
        }
    }
}
