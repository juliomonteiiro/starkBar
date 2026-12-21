import Foundation

@MainActor
final class HookActionsPresenter {
    struct Outcome: Equatable {
        var title: String
        var message: String
        var isError: Bool

        var summary: String {
            isError ? "\(title): \(message)" : message
        }
    }

    struct ModeChange: Equatable {
        var outcome: Outcome
        var applied: Bool
    }

    typealias Confirmation = @MainActor (_ title: String, _ message: String, _ action: String) -> Bool
    typealias ModeProvider = @MainActor (AgentSource) -> IntegrationMode

    private let managerProvider: @MainActor () -> HookConfigurationManager
    private let modeProvider: ModeProvider
    private let confirm: Confirmation

    init(
        manager: @escaping @MainActor () -> HookConfigurationManager,
        modeProvider: @escaping ModeProvider = { _ in .cliHooks },
        confirm: @escaping Confirmation = { AlertPresenter.confirm(title: $0, message: $1, action: $2) }
    ) {
        managerProvider = manager
        self.modeProvider = modeProvider
        self.confirm = confirm
    }

    var manager: HookConfigurationManager {
        managerProvider()
    }

    var backupPath: String {
        manager.backupDirectory.path
    }

    func mode(for source: AgentSource) -> IntegrationMode {
        modeProvider(source)
    }

    func summary(for source: AgentSource) -> IntegrationSummary {
        manager.integrationSummary(for: source, mode: mode(for: source))
    }

    func summaries() -> [IntegrationSummary] {
        let manager = manager
        return AgentCatalog.hookSources.map { manager.integrationSummary(for: $0, mode: mode(for: $0)) }
    }

    func previewSummary(targets: Set<AgentSource> = AgentCatalog.installableSourceSet) -> String {
        let manager = manager
        let ordered = AgentCatalog.hookSources.filter(targets.contains)
        let hookTargets = Set(ordered.filter { mode(for: $0) == .cliHooks })
        var blocks: [String] = []
        if !hookTargets.isEmpty {
            blocks.append(manager.previewSummary(for: hookTargets))
        }
        for source in ordered where mode(for: source) != .cliHooks {
            blocks.append(manager.modePreview(for: source, mode: mode(for: source)))
        }
        return blocks.joined(separator: "\n\n")
    }

    func install(targets: Set<AgentSource>? = nil) -> Outcome? {
        let manager = manager
        let requested = targets ?? AgentCatalog.installableSourceSet
        let installable = AgentCatalog.hookSources.filter { source in
            requested.contains(source) && [.cliHooks, .alternativeCommand].contains(mode(for: source))
        }
        guard !installable.isEmpty else {
            let names = Strings.Hooks.names(for: requested)
            return Outcome(
                title: Strings.IntegrationModes.nothingToInstallTitle,
                message: Strings.IntegrationModes.nothingToInstall(names: names),
                isError: false
            )
        }
        let selected = Set(installable)
        let backupPath = manager.backupDirectory.path
        guard confirm(
            Strings.Hooks.installTitle(for: selected),
            Strings.Hooks.installConfirmMessage(preview: previewSummary(targets: selected), backupPath: backupPath),
            Strings.Hooks.installConfirmAction
        ) else {
            return nil
        }
        let outcome = run(
            {
                let hookTargets = Set(installable.filter { self.mode(for: $0) == .cliHooks })
                if !hookTargets.isEmpty {
                    try manager.install(targets: hookTargets)
                }
                for source in installable where self.mode(for: source) == .alternativeCommand {
                    try manager.activate(.alternativeCommand, for: source)
                }
            },
            successTitle: Strings.Hooks.installedTitle(for: selected),
            success: Strings.Hooks.installDone(backupPath: backupPath),
            failureTitle: Strings.Hooks.installFailure
        )
        return appendingNotices(to: outcome, sources: installable)
    }

    func uninstall(targets: Set<AgentSource>? = nil) -> Outcome? {
        let manager = manager
        let selected = targets ?? AgentCatalog.installableSourceSet
        let backupPath = manager.backupDirectory.path
        guard confirm(
            Strings.Hooks.uninstallTitle(for: selected),
            Strings.Hooks.uninstallConfirmMessage(backupPath: backupPath),
            Strings.Hooks.uninstallConfirmAction
        ) else {
            return nil
        }
        return run(
            { try manager.uninstallEverything(for: selected) },
            successTitle: Strings.Hooks.uninstalledTitle(for: selected),
            success: Strings.Hooks.uninstallDone(backupPath: backupPath),
            failureTitle: Strings.Hooks.uninstallFailure
        )
    }

    func changeMode(to mode: IntegrationMode, for source: AgentSource) -> ModeChange? {
        let manager = manager
        let product = AgentCatalog.productName(for: source)
        let adapter = AgentCatalog.adapter(for: source)
        guard adapter.supportedModes.contains(mode) else {
            let message = mode == .ideExtension
                ? Strings.IntegrationModes.comingSoon(product: product, mode: mode)
                : Strings.IntegrationModes.unsupported(product: product, mode: mode)
            return ModeChange(
                outcome: Outcome(title: Strings.IntegrationModes.comingSoonTitle, message: message, isError: false),
                applied: false
            )
        }
        if mode == .manual, manager.installedMode(for: source) == nil {
            return ModeChange(
                outcome: Outcome(
                    title: Strings.IntegrationModes.manualAlreadyTitle,
                    message: Strings.IntegrationModes.alreadyManual(product: product),
                    isError: false
                ),
                applied: true
            )
        }
        let backupPath = manager.backupDirectory.path
        guard confirm(
            Strings.IntegrationModes.confirmTitle(product: product, mode: mode),
            Strings.IntegrationModes.confirmMessage(preview: manager.modePreview(for: source, mode: mode), backupPath: backupPath),
            Strings.IntegrationModes.changeConfirmAction
        ) else {
            return nil
        }
        do {
            try manager.activate(mode, for: source)
        } catch {
            let conflict = Self.isNotifyConflict(error)
            return ModeChange(
                outcome: Outcome(
                    title: conflict ? Strings.IntegrationModes.notifyConflictTitle : Strings.IntegrationModes.changeFailureTitle,
                    message: Strings.IntegrationModes.failure(error.localizedDescription),
                    isError: true
                ),
                applied: false
            )
        }
        let message = mode == .manual
            ? Strings.IntegrationModes.changedManual(product: product)
            : Strings.IntegrationModes.changed(product: product, mode: mode, backupPath: backupPath)
        let outcome = Outcome(title: Strings.IntegrationModes.changedTitle, message: message, isError: false)
        return ModeChange(outcome: appendingNotices(to: outcome, sources: [source], mode: mode), applied: true)
    }

    private static func isNotifyConflict(_ error: Error) -> Bool {
        guard let integration = error as? CodexIntegrationError, case .notifyConflict = integration else {
            return false
        }
        return true
    }

    private func appendingNotices(to outcome: Outcome, sources: [AgentSource], mode: IntegrationMode? = nil) -> Outcome {
        guard !outcome.isError else {
            return outcome
        }
        var result = outcome
        for source in sources {
            let effective = mode ?? self.mode(for: source)
            if source == .codex, effective == .cliHooks {
                result.message += "\n\n" + Strings.Codex.trustHooksNotice
            }
            if source == .codex, effective == .alternativeCommand {
                result.message += "\n\n" + Strings.Codex.notifyLimitation
            }
        }
        return result
    }

    private func run(
        _ operation: () throws -> Void,
        successTitle: String,
        success: String,
        failureTitle: String
    ) -> Outcome {
        do {
            try operation()
            return Outcome(title: successTitle, message: success, isError: false)
        } catch {
            return Outcome(title: failureTitle, message: error.localizedDescription, isError: true)
        }
    }
}
