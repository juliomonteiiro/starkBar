import AppKit
@testable import StarkBarCore

@MainActor
final class PreferencesTestDelegate: PreferencesHost {
    var currentPreferences: StarkBarPreferences
    var isServerRunning = true
    var confirmationAnswer = true
    let hookManager: HookConfigurationManager
    private let confirmHooks: Bool
    private let manager: HookConfigurationManager
    lazy var hookActions = HookActionsPresenter(
        manager: { [unowned self] in self.manager },
        modeProvider: { [unowned self] in self.currentPreferences[agent: $0.mascot].integrationMode },
        confirm: { [confirmHooks] _, _, _ in confirmHooks }
    )
    let fakePanels = FakePreferencesPanels()
    private(set) var saved: [StarkBarPreferences] = []
    private(set) var confirmationTitles: [String] = []
    let metricsProvider = FakeSystemMetricsProvider()
    private var metricObservers: [(id: Int, handler: @MainActor (MetricsSnapshot) -> Void)] = []
    private var nextObserverID = 0

    init(preferences: StarkBarPreferences = .standard, home: URL? = nil, confirmHooks: Bool = true) {
        currentPreferences = preferences
        let manager = HookConfigurationManager(homeDirectory: home ?? TempHome.unusedURL(), port: 53_777, bundledForwarder: TestPaths.forwarderURL)
        hookManager = manager
        self.manager = manager
        self.confirmHooks = confirmHooks
    }

    var panels: PreferencesPanels {
        fakePanels
    }

    var metricsSnapshot: MetricsSnapshot {
        metricsProvider.latestSnapshot
    }

    var metricsStatus: MetricsRuntimeStatus {
        metricsProvider.runtimeStatus
    }

    var metricObserverCount: Int {
        metricObservers.count
    }

    func setMetricsVisible(_ visible: Bool, forSurface surface: String) {
        metricsProvider.setVisible(visible, forSurface: surface)
    }

    func observeMetrics(_ handler: @escaping @MainActor (MetricsSnapshot) -> Void) -> MetricsObservation {
        let id = nextObserverID
        nextObserverID += 1
        metricObservers.append((id: id, handler: handler))
        return MetricsObservation { [weak self] in
            self?.metricObservers.removeAll { $0.id == id }
        }
    }

    func emitMetrics(_ snapshot: MetricsSnapshot) {
        metricsProvider.emit(snapshot)
        for observer in metricObservers {
            observer.handler(snapshot)
        }
    }

    func preferencesWindow(didChange preferences: StarkBarPreferences) {
        currentPreferences = preferences
        saved.append(preferences)
    }

    func confirm(title: String, message: String, action: String) -> Bool {
        confirmationTitles.append(title)
        return confirmationAnswer
    }
}
