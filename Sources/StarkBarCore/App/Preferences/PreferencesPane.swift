import AppKit

enum PreferencesPane: String, CaseIterable {
    case assistants
    case appearance
    case behavior
    case touch
    case stats
    case hooks
    case advanced

    var title: String {
        switch self {
        case .assistants:
            return Strings.Panes.assistants
        case .appearance:
            return Strings.Panes.appearance
        case .behavior:
            return Strings.Panes.behavior
        case .touch:
            return Strings.Panes.touch
        case .stats:
            return Strings.Panes.stats
        case .hooks:
            return Strings.Panes.hooks
        case .advanced:
            return Strings.Panes.advanced
        }
    }

    var subtitle: String {
        switch self {
        case .assistants:
            return Strings.Panes.assistantsSubtitle
        case .appearance:
            return Strings.Panes.appearanceSubtitle
        case .behavior:
            return Strings.Panes.behaviorSubtitle
        case .touch:
            return Strings.Panes.touchSubtitle
        case .stats:
            return Strings.Panes.statsSubtitle
        case .hooks:
            return Strings.Panes.hooksSubtitle
        case .advanced:
            return Strings.Panes.advancedSubtitle
        }
    }

    var symbolNames: [String] {
        switch self {
        case .assistants:
            return ["sparkles"]
        case .appearance:
            return ["paintbrush.fill", "paintbrush"]
        case .behavior:
            return ["slider.horizontal.3"]
        case .touch:
            return ["hand.tap.fill", "hand.point.up.left.fill", "cursorarrow.click"]
        case .stats:
            return ["chart.bar.xaxis", "gauge.with.dots.needle.67percent", "chart.bar.fill"]
        case .hooks:
            return ["link"]
        case .advanced:
            return ["gearshape.fill", "gearshape"]
        }
    }

    @MainActor
    var tint: NSColor {
        switch self {
        case .assistants:
            return .systemPurple
        case .appearance:
            return .systemPink
        case .behavior:
            return .systemOrange
        case .touch:
            return .systemTeal
        case .stats:
            return .systemIndigo
        case .hooks:
            return .systemGreen
        case .advanced:
            return .systemGray
        }
    }

    var canRestore: Bool {
        self != .hooks
    }

    func restore(_ preferences: inout StarkBarPreferences) {
        switch self {
        case .assistants:
            preferences.reset(.assistants)
        case .appearance:
            preferences.reset(.appearance)
        case .behavior:
            preferences.reset(.behavior)
            preferences.touchBar = StarkBarPreferences.standard.touchBar
        case .touch:
            let touchBar = preferences.touchBar
            preferences.reset(.touch)
            preferences.touchBar = touchBar
        case .stats:
            preferences.reset(.stats)
        case .hooks:
            break
        case .advanced:
            preferences.reset(.advanced, includingServerPort: true)
        }
    }

    func isAtDefaults(_ preferences: StarkBarPreferences) -> Bool {
        var restored = preferences
        restore(&restored)
        return restored == preferences
    }

    @MainActor
    func makeViewController(
        host: PreferencesHost,
        loginItem: LoginItemControlling,
        previewScenarios: PreviewScenarioStore = PreviewScenarioStore(),
        uninstall: @escaping @MainActor () -> Void = {}
    ) -> PreferencesPaneViewController {
        switch self {
        case .assistants:
            return AssistantsPreferencesViewController(host: host, previewScenarios: previewScenarios)
        case .appearance:
            return AppearancePreferencesViewController(host: host, previewScenarios: previewScenarios)
        case .behavior:
            return BehaviorPreferencesViewController(host: host, previewScenarios: previewScenarios)
        case .touch:
            return TouchPreferencesViewController(host: host, previewScenarios: previewScenarios)
        case .stats:
            return StatsPreferencesViewController(host: host, previewScenarios: previewScenarios)
        case .hooks:
            return HooksPreferencesViewController(host: host, previewScenarios: previewScenarios)
        case .advanced:
            return AdvancedPreferencesViewController(host: host, loginItem: loginItem, previewScenarios: previewScenarios, uninstall: uninstall)
        }
    }
}
