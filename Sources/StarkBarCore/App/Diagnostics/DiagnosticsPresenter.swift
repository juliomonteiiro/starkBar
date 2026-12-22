import AppKit
import UniformTypeIdentifiers

@MainActor
final class DiagnosticsPresenter: DiagnosticWindowDelegate {
    private static let refreshInterval: TimeInterval = 2
    private static let probeMaxAge: TimeInterval = 1.5

    struct SystemProbe: Sendable {
        var environment: EnvironmentSnapshot
        var touchBar: TouchBarSystemProbe
        var privateAPI: PrivateAPIProbeResult
        var collectedAt: Date
    }

    typealias SaveDestinationProvider = @MainActor (_ suggestedName: String) -> URL?

    typealias SystemProber = @Sendable (_ previous: SystemProbe?) -> SystemProbe

    private let coordinator: AssistantCoordinator
    private let hookActions: HookActionsPresenter
    private let pasteboard: NSPasteboard
    private let chooseSaveDestination: SaveDestinationProvider
    private let inform: @MainActor (_ title: String, _ message: String) -> Void
    private let now: () -> Date
    private let probeSystem: SystemProber
    private(set) var diagnosticWindowController: DiagnosticWindowController?
    private var refreshTimer: Timer?
    private var windowObservers: [ObserverToken] = []
    private var cachedProbe: SystemProbe?
    private var isRefreshing = false
    private var needsAnotherRefresh = false
    private(set) var lastContent: DiagnosticsContent?
    var onShowOnTouchBar: (() -> Void)?

    init(
        coordinator: AssistantCoordinator,
        hookActions: HookActionsPresenter,
        pasteboard: NSPasteboard = .general,
        chooseSaveDestination: @escaping SaveDestinationProvider = DiagnosticsPresenter.presentSavePanel,
        inform: @escaping @MainActor (String, String) -> Void = { AlertPresenter.inform(title: $0, message: $1) },
        now: @escaping () -> Date = Date.init,
        probeSystem: @escaping SystemProber = DiagnosticsPresenter.liveProbe
    ) {
        self.coordinator = coordinator
        self.hookActions = hookActions
        self.pasteboard = pasteboard
        self.chooseSaveDestination = chooseSaveDestination
        self.inform = inform
        self.now = now
        self.probeSystem = probeSystem
        coordinator.onRecentEventsChange = { [weak self] events in
            self?.recentEventsDidChange(events)
        }
    }

    var isRefreshTimerRunning: Bool {
        refreshTimer != nil
    }

    func show() {
        let controller = diagnosticWindowController ?? makeWindowController()
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
        AppActivation.bringToFront()
        updateRefreshTimer()
        refresh()
    }

    func refresh() {
        guard diagnosticWindowController?.isShowingOnScreen == true else {
            return
        }
        guard !isRefreshing else {
            needsAnotherRefresh = true
            return
        }
        isRefreshing = true
        Task {
            let content = await collect()
            lastContent = content
            diagnosticWindowController?.update(content)
            isRefreshing = false
            if needsAnotherRefresh {
                needsAnotherRefresh = false
                refresh()
            }
        }
    }

    func collect() async -> DiagnosticsContent {
        let snapshot = coordinator.snapshot()
        let names = AgentNames(preferences: coordinator.preferences)
        let hooks = coordinator.hookManager.preview()
        let probe = await systemProbe()
        let input = DiagnosticsInput(
            environment: probe.environment,
            availability: TouchBarAvailability.report(from: probe.touchBar, touchBar: coordinator.publicTouchBar),
            privateAPI: probe.privateAPI,
            foregroundAppName: NSWorkspace.shared.frontmostApplication?.localizedName,
            globalIntegrationActive: coordinator.globalBridge.isPresenting,
            serverPort: coordinator.serverPort,
            serverState: coordinator.serverState,
            lastEvent: coordinator.lastEventDescription,
            snapshot: snapshot,
            hooks: hooks,
            integrations: AgentCatalog.hookSources.map {
                coordinator.hookManager.integrationSummary(for: $0, mode: coordinator.preferences[agent: $0.mascot].integrationMode)
            },
            names: names,
            recentEvents: coordinator.recentEvents.newestFirst,
            presentation: coordinator.presentationResolution,
            barSelection: LaneSelector.select(
                lanes: coordinator.presentedLanes,
                policy: BarSelectionPolicy(preferences: coordinator.preferences)
            ),
            stats: StatsDiagnostics(
                preferences: coordinator.preferences.stats,
                snapshot: coordinator.metricsSnapshot,
                status: coordinator.metricsStatus
            )
        )
        return DiagnosticsContent(
            report: DiagnosticsReportBuilder.build(input),
            viewModel: DiagnosticsViewModel(input: input),
            lanes: snapshot.lanes,
            names: names,
            preferences: coordinator.preferences,
            events: input.recentEvents,
            timeZone: input.timeZone
        )
    }

    func recentEventsDidChange(_ events: [RecentEvent]) {
        guard diagnosticWindowController?.isShowingOnScreen == true else {
            return
        }
        diagnosticWindowController?.updateEvents(events, names: AgentNames(preferences: coordinator.preferences))
    }

    func diagnosticWindowDidRequestCopyReport() {
        guard let report = reportText else {
            return
        }
        pasteboard.clearContents()
        pasteboard.setString(report, forType: .string)
        diagnosticWindowController?.showFeedback(Strings.Diagnostics.reportCopied)
    }

    func diagnosticWindowDidRequestSaveReport() {
        guard let report = reportText else {
            return
        }
        let name = Strings.Diagnostics.reportFileName(timestamp: DiagnosticsFormat.fileTimestamp(now()))
        guard let url = chooseSaveDestination(name) else {
            return
        }
        do {
            try Data(report.utf8).write(to: url, options: .atomic)
            diagnosticWindowController?.showFeedback(Strings.Diagnostics.reportSaved(fileName: url.lastPathComponent))
        } catch {
            inform(Strings.Diagnostics.reportSaveFailure, error.localizedDescription)
        }
    }

    func diagnosticWindowDidRequestShowOnTouchBar() {
        onShowOnTouchBar?()
        refresh()
    }

    func diagnosticWindowDidRequestHookPreview() {
        inform(Strings.Hooks.previewTitle, hookActions.previewSummary())
    }

    func diagnosticWindowDidRequestHookReinstall() {
        finish(hookActions.install())
    }

    func diagnosticWindowDidRequestRefresh() {
        refresh()
    }

    func diagnosticWindowDidRequestSimulation(_ state: AssistantState, mascot: MascotKind?) {
        coordinator.simulate(state, mascot: mascot)
    }

    func stop() {
        refreshTimer?.invalidate()
        refreshTimer = nil
    }

    nonisolated static func liveProbe(previous: SystemProbe?) -> SystemProbe {
        SystemProbe(
            environment: previous?.environment ?? EnvironmentDiagnostic.capture(),
            touchBar: TouchBarAvailability.probeSystem(),
            privateAPI: previous?.privateAPI ?? PrivateAPIAvailability.probe(),
            collectedAt: Date()
        )
    }

    static func presentSavePanel(suggestedName: String) -> URL? {
        let panel = NSSavePanel()
        panel.title = Strings.Diagnostics.reportSavePanelTitle
        panel.prompt = Strings.Diagnostics.reportSavePanelPrompt
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = suggestedName
        panel.canCreateDirectories = true
        return panel.runModal() == .OK ? panel.url : nil
    }

    private var reportText: String? {
        let text = diagnosticWindowController?.reportText ?? lastContent?.report
        return text?.isEmpty == false ? text : nil
    }

    private func finish(_ outcome: HookActionsPresenter.Outcome?) {
        if let outcome {
            inform(outcome.title, outcome.message)
        }
        refresh()
    }

    private func systemProbe() async -> SystemProbe {
        if let cachedProbe, Date().timeIntervalSince(cachedProbe.collectedAt) < Self.probeMaxAge {
            return cachedProbe
        }
        let previous = cachedProbe
        let prober = probeSystem
        let probe = await Task.detached(priority: .utility) { prober(previous) }.value
        cachedProbe = probe
        return probe
    }

    func makeWindowController() -> DiagnosticWindowController {
        let controller = DiagnosticWindowController()
        controller.actionDelegate = self
        diagnosticWindowController = controller
        observe(controller.window)
        return controller
    }

    private func observe(_ window: NSWindow?) {
        guard let window else {
            return
        }
        let visibilityChanges: [(Notification.Name, AnyObject)] = [
            (NSWindow.didMiniaturizeNotification, window),
            (NSWindow.didDeminiaturizeNotification, window),
            (NSApplication.didHideNotification, NSApp),
            (NSApplication.didUnhideNotification, NSApp)
        ]
        windowObservers = visibilityChanges.map { name, object in
            ObserverToken(name: name, object: object, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.updateRefreshTimer()
                    self?.refresh()
                }
            }
        }
        windowObservers.append(ObserverToken(name: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.stop()
            }
        })
    }

    func updateRefreshTimer() {
        guard diagnosticWindowController?.isShowingOnScreen == true else {
            stop()
            return
        }
        guard refreshTimer == nil else {
            return
        }
        refreshTimer = CommonModeTimer.schedule(interval: Self.refreshInterval) { [weak self] in
            self?.refresh()
        }
    }
}
