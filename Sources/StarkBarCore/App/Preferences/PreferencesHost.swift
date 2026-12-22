import Foundation

@MainActor
protocol PreferencesHost: AnyObject {
    var currentPreferences: StarkBarPreferences { get }
    var isServerRunning: Bool { get }
    var hookActions: HookActionsPresenter { get }
    var panels: PreferencesPanels { get }
    var metricsSnapshot: MetricsSnapshot { get }
    var metricsStatus: MetricsRuntimeStatus { get }
    func setMetricsVisible(_ visible: Bool, forSurface surface: String)
    func observeMetrics(_ handler: @escaping @MainActor (MetricsSnapshot) -> Void) -> MetricsObservation
    func preferencesWindow(didChange preferences: StarkBarPreferences)
    func confirm(title: String, message: String, action: String) -> Bool
}

@MainActor
final class CoordinatorPreferencesHost: PreferencesHost {
    private let coordinator: AssistantCoordinator
    private let store: PreferencesStore
    let hookActions: HookActionsPresenter
    let panels: PreferencesPanels

    init(
        coordinator: AssistantCoordinator,
        store: PreferencesStore,
        hookActions: HookActionsPresenter,
        panels: PreferencesPanels = SystemPreferencesPanels()
    ) {
        self.coordinator = coordinator
        self.store = store
        self.hookActions = hookActions
        self.panels = panels
    }

    var currentPreferences: StarkBarPreferences {
        coordinator.preferences
    }

    var isServerRunning: Bool {
        coordinator.serverRunning
    }

    var metricsSnapshot: MetricsSnapshot {
        coordinator.metricsSnapshot
    }

    var metricsStatus: MetricsRuntimeStatus {
        coordinator.metricsStatus
    }

    func setMetricsVisible(_ visible: Bool, forSurface surface: String) {
        coordinator.setMetricsVisible(visible, forSurface: surface)
    }

    func observeMetrics(_ handler: @escaping @MainActor (MetricsSnapshot) -> Void) -> MetricsObservation {
        coordinator.observeMetrics(handler)
    }

    func preferencesWindow(didChange preferences: StarkBarPreferences) {
        store.save(preferences)
        coordinator.apply(preferences: preferences)
    }

    func confirm(title: String, message: String, action: String) -> Bool {
        AlertPresenter.confirm(title: title, message: message, action: action)
    }
}
