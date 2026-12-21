import Foundation

struct IntegrationSummary: Equatable {
    var source: AgentSource
    var name: String
    var route: String
    var testedVersion: String
    var mode: IntegrationMode
    var level: StatusLevel
    var badge: String
    var detail: String
    var configurationPath: String
    var showsTrustNotice: Bool
    var isAvailable: Bool
    var canInstall: Bool
    var canRemove: Bool
    var isInstalled: Bool
    var isOutdated: Bool

    var modeName: String {
        Strings.IntegrationModes.name(mode)
    }

    var installActionNeedsReinstall: Bool {
        isInstalled && !isOutdated
    }

    var trustNotice: String? {
        showsTrustNotice ? Strings.Codex.trustHooksNotice : nil
    }

    var limitationNotice: String? {
        source == .codex && mode == .alternativeCommand ? Strings.Codex.notifyLimitation : nil
    }
}

extension HookConfigurationManager {
    func integrationSummary(for source: AgentSource, mode: IntegrationMode) -> IntegrationSummary {
        let definition = AgentCatalog.definition(for: source)
        let adapter = AgentCatalog.adapter(for: source)
        var summary = IntegrationSummary(
            source: source,
            name: AgentCatalog.productName(for: source),
            route: definition?.route ?? "",
            testedVersion: definition?.testedVersion ?? "",
            mode: mode,
            level: .neutral,
            badge: Strings.Integration.notInstalledBadge,
            detail: Strings.Integration.notInstalledDetail,
            configurationPath: "",
            showsTrustNotice: false,
            isAvailable: adapter.isImplemented,
            canInstall: false,
            canRemove: false,
            isInstalled: false,
            isOutdated: false
        )
        guard adapter.isImplemented else {
            summary.badge = Strings.Agents.unavailable
            summary.detail = Strings.Agents.unavailableDetail
            return summary
        }
        let installed = installedMode(for: source)
        summary.canRemove = installed != nil
        switch mode {
        case .cliHooks:
            summary.configurationPath = hooksOnlyStatus(for: source).configurationPath
            summary.canInstall = true
            summary.showsTrustNotice = source == .codex
            apply(integrationState(for: source, mode: .cliHooks), to: &summary, installed: installed)
        case .alternativeCommand:
            summary.configurationPath = modeInstaller(for: source, mode: .alternativeCommand)?.configurationURL.path ?? ""
            summary.canInstall = modeInstaller(for: source, mode: .alternativeCommand) != nil
            apply(integrationState(for: source, mode: .alternativeCommand), to: &summary, installed: installed)
        case .manual:
            summary.badge = Strings.Integration.manualBadge
            summary.detail = Strings.Integration.manualDetail
            if installed != nil {
                summary.level = .attention
                summary.detail = Strings.Integration.manualLeftoverDetail
            }
        case .ideExtension:
            summary.badge = Strings.Integration.comingSoonBadge
            summary.detail = Strings.Integration.comingSoonDetail
        }
        return summary
    }

    private func apply(_ state: IntegrationInstallState, to summary: inout IntegrationSummary, installed: IntegrationMode?) {
        switch state {
        case .installed:
            summary.level = .ok
            summary.badge = Strings.Integration.installedBadge
            summary.detail = Strings.Integration.installedDetail
            summary.isInstalled = true
        case .outdated:
            summary.level = .attention
            summary.badge = Strings.Integration.outdatedBadge
            summary.detail = Strings.Integration.outdatedDetail
            summary.isInstalled = true
            summary.isOutdated = true
        case .conflict(let program):
            summary.level = .error
            summary.badge = Strings.Integration.conflictBadge
            summary.detail = Strings.Integration.conflictDetail(program: program)
        case .notInstalled:
            summary.level = .neutral
            summary.badge = Strings.Integration.notInstalledBadge
            summary.detail = Strings.Integration.notInstalledDetail
            if let installed, installed != summary.mode {
                summary.level = .attention
                summary.detail = Strings.IntegrationModes.otherModeInstalled(installed)
            }
        }
    }
}
