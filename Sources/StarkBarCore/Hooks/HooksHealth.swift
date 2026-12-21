import Foundation

enum HooksHealth: Equatable, Sendable {
    case ready
    case notInstalled
    case outdated

    init(statuses: [HookTargetStatus]) {
        if statuses.contains(where: \.isOutdated) {
            self = .outdated
        } else if statuses.contains(where: \.isInstalled) {
            self = .ready
        } else {
            self = .notInstalled
        }
    }

    init(summaries: [IntegrationSummary]) {
        let expected = summaries.filter { $0.isAvailable && $0.canInstall }
        if summaries.contains(where: \.isOutdated) {
            self = .outdated
        } else if expected.isEmpty || expected.contains(where: \.isInstalled) {
            self = .ready
        } else {
            self = .notInstalled
        }
    }

    var needsAttention: Bool {
        self != .ready
    }
}

extension HookConfigurationManager {
    func health(preferences: StarkBarPreferences) -> HooksHealth {
        HooksHealth(summaries: enabledSummaries(preferences: preferences))
    }

    func enabledSummaries(preferences: StarkBarPreferences) -> [IntegrationSummary] {
        AgentCatalog.hookSources
            .filter { preferences.isEnabled($0.mascot) }
            .map { integrationSummary(for: $0, mode: preferences[agent: $0.mascot].integrationMode) }
    }

    func health() -> HooksHealth {
        HooksHealth(statuses: AgentCatalog.hookSources.map(status(for:)))
    }
}
