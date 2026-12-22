import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSTouchBarProvider {
    private static let reassertDelay: TimeInterval = 0.22

    private let configuration: AppConfiguration
    private let coordinator: AssistantCoordinator
    private let loginItem: LoginItemControlling = LoginItemService()
    private let preferencesHost: CoordinatorPreferencesHost
    private let diagnostics: DiagnosticsPresenter
    private let hookActions: HookActionsPresenter
    private let uninstaller: UninstallPresenter
    private let launchOptions: LaunchOptionsApplier
    private let reassertTask = DelayedTask()
    private var statusItemController: StatusItemController?
    private var preferencesWindowController: PreferencesWindowController?
    private var onboardingWindowController: OnboardingWindowController?
    private var hooksHealth = HooksHealth.ready
    private var integrations: [IntegrationSummary] = []
    private var hooksHealthKey: String?
    private var workspaceObserver: ObserverToken?

    var touchBar: NSTouchBar? {
        coordinator.publicTouchBar
    }

    init(configuration: AppConfiguration, preferencesStore: PreferencesStore = PreferencesStore()) {
        let preferences = preferencesStore.load()
        if ProcessInfo.processInfo.environment[Logger.levelEnvironmentVariable] == nil {
            Logger.minimumLevel = preferences.logLevel
        }
        let bridge = NativeTouchBarBridge()
        let coordinator = AssistantCoordinator(
            preferences: preferences,
            globalBridge: bridge,
            surfaceFactories: PresentationSurfaceFactories(
                makeHUD: { FloatingHUDController() },
                makeMenuBar: { MenuBarPresenter() }
            ),
            touchBarProbe: TouchBarCapability.liveProbe(bridge: bridge),
            metrics: SystemMetricsSampler()
        )
        let hookActions = HookActionsPresenter(
            manager: { coordinator.hookManager },
            modeProvider: { coordinator.preferences[agent: $0.mascot].integrationMode }
        )
        self.configuration = configuration
        self.coordinator = coordinator
        self.hookActions = hookActions
        uninstaller = UninstallPresenter(service: UninstallService(
            homeDirectory: FileManager.default.homeDirectoryForCurrentUser,
            hookManager: { coordinator.hookManager },
            loginItem: loginItem,
            preferencesStore: preferencesStore
        ))
        preferencesHost = CoordinatorPreferencesHost(coordinator: coordinator, store: preferencesStore, hookActions: hookActions)
        diagnostics = DiagnosticsPresenter(coordinator: coordinator, hookActions: hookActions)
        launchOptions = LaunchOptionsApplier(configuration: configuration)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Logger.info("Stark Bar iniciado.")

        if configuration.hookCommandRequested {
            finishAfterHookCommands()
            return
        }

        NSApp.touchBar = coordinator.publicTouchBar

        if configuration.printDiagnosticsAndExit {
            Task {
                print(await diagnostics.collect().report)
                NSApp.terminate(nil)
            }
            return
        }

        coordinator.onChange = { [weak self] in
            self?.diagnostics.refresh()
            self?.refreshStatusItem()
        }
        diagnostics.onShowOnTouchBar = { [weak self] in
            self?.showOnTouchBar()
        }
        configureTapActions()
        configurePresentation()
        coordinator.start()
        installStatusItem()
        observeWorkspaceActivation()
        launchOptions.apply(bridge: coordinator.globalBridge) { [weak self] pane in
            self?.presentPreferences(pane: pane)
        }
        if configuration.showOnboarding || !coordinator.preferences.hasCompletedOnboarding {
            presentOnboarding()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        diagnostics.show()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        diagnostics.stop()
        reassertTask.cancel()
        workspaceObserver = nil
        coordinator.stop()
        uninstaller.finalize()
        Logger.info("Aplicativo encerrado. A Touch Bar nativa deve ser restaurada.")
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        refreshHooksHealth()
        diagnostics.refresh()
        scheduleTouchBarReassert()
    }

    func applicationDidResignActive(_ notification: Notification) {
        diagnostics.refresh()
        scheduleTouchBarReassert()
    }

    private func finishAfterHookCommands() {
        let manager = HookCommandLine.manager(
            for: configuration,
            port: Int(coordinator.preferences.serverPort),
            fallback: coordinator.hookManager
        )
        let result = HookCommandLine(configuration: configuration).run(manager: manager)
        result.standardOutput.forEach { print($0) }
        result.standardError.forEach { fputs($0 + "\n", stderr) }
        guard result.status == 0 else {
            fflush(stdout)
            exit(result.status)
        }
        NSApp.terminate(nil)
    }

    private func installStatusItem() {
        let controller = StatusItemController(actions: StatusItemController.Actions(
            showPreferences: { [weak self] in self?.presentPreferences(pane: nil) },
            showOnTouchBar: { [weak self] in self?.showOnTouchBar() },
            showDiagnostics: { [weak self] in self?.diagnostics.show() },
            runDemo: { [weak self] in self?.coordinator.runDemo() },
            quit: { NSApp.terminate(nil) },
            showOnboarding: { [weak self] in self?.presentOnboarding() },
            installHooks: { [weak self] in self?.installHooksFromMenu() },
            changePort: { [weak self] in self?.presentPreferences(pane: .advanced) },
            refreshHealth: { [weak self] in self?.refreshHooksHealth() },
            toggleHUD: { [weak self] in self?.toggleHUD() },
            uninstall: { [weak self] in self?.uninstaller.start() }
        ))
        controller.install()
        statusItemController = controller
        refreshStatusItem()
    }

    private func configurePresentation() {
        let presentation = coordinator.presentation
        presentation.onSurfaceCreated = { [weak self] surface in
            self?.connect(surface)
        }
        presentation.onUserVisibilityChange = { [weak self] hidden in
            self?.statusItemController?.update(hudHiddenByUser: hidden)
        }
        presentation.onHUDStateChange = { [weak self] state in
            self?.persistHUDState(state)
        }
        presentation.onResolutionChange = { [weak self] _ in
            self?.statusItemController?.update(hudHiddenByUser: self?.coordinator.presentation.isActiveHUDHiddenByUser)
            self?.diagnostics.refresh()
        }
    }

    private func persistHUDState(_ state: FloatingHUDController.PersistedState) {
        var updated = coordinator.preferences
        updated.presentation.hudHidden = state.hidden
        updated.presentation.hudOrigin = state.origin.map(HUDOrigin.init)
        updated = updated.sanitized()
        guard updated != coordinator.preferences else {
            return
        }
        preferencesHost.preferencesWindow(didChange: updated)
    }

    private func connect(_ surface: PresentationSurfaceController) {
        guard let menuBar = surface as? MenuBarPresenter else {
            return
        }
        menuBar.onAgentAction = { [weak self] mascot, action in
            self?.coordinator.handleSurfaceAction(on: mascot, action: action)
        }
        menuBar.onOpenDiagnostics = { [weak self] in
            self?.diagnostics.show()
        }
    }

    private func toggleHUD() {
        coordinator.presentation.toggleUserVisibility()
        statusItemController?.update(hudHiddenByUser: coordinator.presentation.isActiveHUDHiddenByUser)
    }

    private func refreshStatusItem() {
        statusItemController?.update(
            appearance: TouchBarAppearance(preferences: coordinator.preferences),
            lanes: coordinator.presentedLanes
        )
        statusItemController?.update(hudHiddenByUser: coordinator.presentation.isActiveHUDHiddenByUser)
        if hooksHealthKey != Self.healthKey(for: coordinator.preferences) {
            readHooksHealth()
        }
        pushHealth()
        onboardingWindowController?.viewModel.refreshLive()
    }

    private func refreshHooksHealth() {
        readHooksHealth()
        pushHealth()
    }

    private func readHooksHealth() {
        let preferences = coordinator.preferences
        let manager = coordinator.hookManager
        hooksHealth = manager.health(preferences: preferences)
        integrations = AgentCatalog.hookSources.map {
            manager.integrationSummary(for: $0, mode: preferences[agent: $0.mascot].integrationMode)
        }
        hooksHealthKey = Self.healthKey(for: preferences)
    }

    private static func healthKey(for preferences: StarkBarPreferences) -> String {
        let modes = AgentCatalog.hookSources.map {
            "\($0.rawValue):\(preferences.isEnabled($0.mascot)):\(preferences[agent: $0.mascot].integrationMode.rawValue)"
        }
        return "\(preferences.serverPort)|" + modes.joined(separator: ",")
    }

    private func pushHealth() {
        statusItemController?.update(health: StatusItemHealth(
            hooks: hooksHealth,
            server: coordinator.serverState,
            port: coordinator.preferences.serverPort
        ))
        statusItemController?.update(integrations: integrations)
    }

    private func installHooksFromMenu() {
        AppActivation.bringToFront()
        if let outcome = hookActions.install() {
            AlertPresenter.inform(title: outcome.title, message: outcome.message)
        }
        refreshHooksHealth()
    }

    private func presentOnboarding() {
        if onboardingWindowController == nil {
            let environment = CoordinatorOnboardingEnvironment(coordinator: coordinator, host: preferencesHost, hookActions: hookActions)
            let viewModel = OnboardingViewModel(environment: environment, loginItem: loginItem)
            onboardingWindowController = OnboardingWindowController(viewModel: viewModel)
        }
        onboardingWindowController?.present()
    }

    private func observeWorkspaceActivation() {
        workspaceObserver = ObserverToken(
            center: NSWorkspace.shared.notificationCenter,
            name: NSWorkspace.didActivateApplicationNotification,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.scheduleTouchBarReassert()
            }
        }
    }

    private func scheduleTouchBarReassert() {
        reassertTask.schedule(after: Self.reassertDelay) { [weak self] in
            self?.coordinator.reassertPresentation()
        }
    }

    private func configureTapActions() {
        let handlers = coordinator.tapActionRunner
        handlers.handlers.openPreferences = { [weak self] _ in self?.presentPreferences(pane: .assistants) }
        handlers.handlers.openDiagnostics = { [weak self] in self?.diagnostics.show() }
        handlers.handlers.updatePreferences = { [weak self] mutate in
            guard let self else {
                return
            }
            var updated = self.coordinator.preferences
            mutate(&updated)
            self.preferencesHost.preferencesWindow(didChange: updated.sanitized())
        }
    }

    private func presentPreferences(pane: PreferencesPane?) {
        if preferencesWindowController == nil {
            preferencesWindowController = PreferencesWindowController(
                host: preferencesHost,
                loginItem: loginItem,
                uninstall: { [weak self] in self?.uninstaller.start() }
            )
        }
        preferencesWindowController?.present(pane: pane)
    }

    private func showOnTouchBar() {
        let result = coordinator.forcePresent()
        switch result {
        case .presented:
            break
        case .failed:
            NSSound.beep()
        case .noVisibleAgents, .unavailable:
            if let alert = Strings.Alerts.forcePresent(result, names: AgentNames(preferences: coordinator.preferences)) {
                AlertPresenter.inform(title: alert.title, message: alert.message)
            }
        }
    }
}
