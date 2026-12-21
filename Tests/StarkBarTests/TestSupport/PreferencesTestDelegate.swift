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

    func preferencesWindow(didChange preferences: StarkBarPreferences) {
        currentPreferences = preferences
        saved.append(preferences)
    }

    func confirm(title: String, message: String, action: String) -> Bool {
        confirmationTitles.append(title)
        return confirmationAnswer
    }
}
