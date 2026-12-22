import AppKit
import Foundation

@MainActor
final class AssistantCoordinator {
    private static let dismissDelay: TimeInterval = HologramTiming.transitionDuration + 0.1

    let sessionManager: SessionManager
    let touchBarController = TouchBarController()
    let globalBridge: GlobalTouchBarPresenting
    let metrics: any SystemMetricsProviding

    private(set) var preferences: StarkBarPreferences
    private(set) var hookManager: HookConfigurationManager
    private var server: LocalHTTPServer
    private let hookManagerFactory: (Int) -> HookConfigurationManager
    private let serverFactory: (UInt16) -> LocalHTTPServer
    private let time: TimeSource
    let tapActionRunner: AgentTapActionRunner
    private var hasStarted = false
    private(set) var staleTimer: Timer?
    private let urgencyClock: UrgencyClock
    private let dismissTask: DelayedTask
    private let feedbackScheduler: FeedbackScheduler
    private let demoRunner: DemoRunner
    private(set) lazy var recoveryWatcher = RecoveryWatcher(
        bridge: globalBridge,
        interval: preferences.touchBar.effectiveRecoverySeconds,
        time: time
    ) { [weak self] in
        self?.hasVisibleLanes() ?? false
    }
    private let surfaceFactories: PresentationSurfaceFactories
    private let touchBarProbe: @MainActor () -> Bool
    private(set) lazy var touchBarSurface = TouchBarSurface(
        controller: touchBarController,
        bridge: globalBridge,
        recoveryWatcher: recoveryWatcher
    )
    private(set) lazy var presentation = PresentationRouter(
        touchBar: touchBarSurface,
        factories: surfaceFactories,
        preferences: preferences,
        probeTouchBar: touchBarProbe
    )
    private(set) var presentedLanes = AgentLane.allInactive
    private(set) var lastEventDescription = Strings.Diagnostics.none
    private(set) var recentEvents = RecentEventLog()
    var onChange: (() -> Void)?
    var onMetricsSnapshot: (@MainActor (MetricsSnapshot) -> Void)?
    private var metricsObservers: [(id: Int, handler: @MainActor (MetricsSnapshot) -> Void)] = []
    private var nextMetricsObserverID = 0
    var onRecentEventsChange: (([RecentEvent]) -> Void)?

    init(
        preferences: StarkBarPreferences = .standard,
        globalBridge: GlobalTouchBarPresenting = NativeTouchBarBridge(),
        hookManager: HookConfigurationManager? = nil,
        hookManagerFactory: @escaping (Int) -> HookConfigurationManager = { HookConfigurationManager(port: $0) },
        server: LocalHTTPServer? = nil,
        serverFactory: @escaping (UInt16) -> LocalHTTPServer = { LocalHTTPServer(port: $0) },
        time: TimeSource = .system,
        appFocus: AppFocusService = AppFocusService(),
        tapSystem: TapActionSystem = SystemTapActionSystem(),
        surfaceFactories: PresentationSurfaceFactories = .touchBarOnly,
        touchBarProbe: @escaping @MainActor () -> Bool = { true },
        metrics: (any SystemMetricsProviding)? = nil
    ) {
        self.preferences = preferences
        self.metrics = metrics ?? IdleMetricsProvider()
        self.surfaceFactories = surfaceFactories
        self.touchBarProbe = touchBarProbe
        self.globalBridge = globalBridge
        self.hookManagerFactory = hookManagerFactory
        self.serverFactory = serverFactory
        self.time = time
        tapActionRunner = AgentTapActionRunner(focus: appFocus, system: tapSystem)
        urgencyClock = UrgencyClock(time: time)
        dismissTask = DelayedTask(time: time)
        feedbackScheduler = FeedbackScheduler(time: time)
        demoRunner = DemoRunner(time: time)
        sessionManager = SessionManager(preferences: preferences)
        self.server = server ?? serverFactory(preferences.serverPort)
        self.hookManager = hookManager ?? hookManagerFactory(Int(preferences.serverPort))
        MotionPolicy.forcesReducedMotion = preferences.forcesReducedMotion
        presentation.onTap = { [weak self] mascot in
            self?.handleTouchBarTap(on: mascot)
        }
        bindMetrics()
        bindServer()
        configureTapActionHandlers()
    }

    var metricsSnapshot: MetricsSnapshot {
        metrics.latestSnapshot
    }

    var metricsStatus: MetricsRuntimeStatus {
        metrics.runtimeStatus
    }

    var metricsObserverCount: Int {
        metricsObservers.count
    }

    func setMetricsVisible(_ visible: Bool, forSurface surface: String) {
        metrics.setVisible(visible, forSurface: surface)
    }

    func observeMetrics(_ handler: @escaping @MainActor (MetricsSnapshot) -> Void) -> MetricsObservation {
        let id = nextMetricsObserverID
        nextMetricsObserverID += 1
        metricsObservers.append((id: id, handler: handler))
        return MetricsObservation { [weak self] in
            self?.metricsObservers.removeAll { $0.id == id }
        }
    }

    private func bindMetrics() {
        metrics.onSnapshot = { [weak self] snapshot in
            self?.receive(metrics: snapshot)
        }
        presentation.onStatsVisibilityChange = { [weak self] surface, visible in
            self?.metrics.setVisible(visible, forSurface: surface)
        }
        metrics.apply(stats: preferences.stats)
        presentation.update(metrics: metrics.latestSnapshot)
    }

    private func receive(metrics snapshot: MetricsSnapshot) {
        presentation.update(metrics: snapshot)
        onMetricsSnapshot?(snapshot)
        for observer in metricsObservers {
            observer.handler(snapshot)
        }
    }

    var publicTouchBar: NSTouchBar {
        touchBarController.touchBar
    }

    var serverPort: UInt16 {
        server.port
    }

    var serverRunning: Bool {
        server.isRunning
    }

    var serverState: LocalHTTPServerState {
        server.state
    }

    func apply(preferences newPreferences: StarkBarPreferences) {
        let previous = preferences
        preferences = newPreferences
        sessionManager.update(preferences: newPreferences)

        if previous.serverPort != newPreferences.serverPort {
            hookManager = hookManagerFactory(Int(newPreferences.serverPort))
            if hookManager.needsReinstall {
                Logger.warning("A porta mudou: reinstale os hooks pela aba Hooks para usar a porta \(newPreferences.serverPort).")
            }
            restartServer(port: newPreferences.serverPort)
        }
        if previous.logLevel != newPreferences.logLevel {
            Logger.minimumLevel = newPreferences.logLevel
        }
        if previous.forcesReducedMotion != newPreferences.forcesReducedMotion {
            MotionPolicy.forcesReducedMotion = newPreferences.forcesReducedMotion
            presentation.refreshMotion()
        }
        if previous.touchBar.effectiveRecoverySeconds != newPreferences.touchBar.effectiveRecoverySeconds {
            recoveryWatcher.configure(interval: newPreferences.touchBar.effectiveRecoverySeconds)
        }
        if previous.stats != newPreferences.stats {
            metrics.apply(stats: newPreferences.stats)
        }
        presentation.apply(preferences: newPreferences)
        refreshAll()
    }

    var presentationResolution: PresentationResolution {
        presentation.resolution
    }

    @discardableResult
    func handleSurfaceAction(on mascot: MascotKind, action: TapAction) -> AgentTapActionRunner.Outcome {
        var overridden = preferences
        overridden[agent: mascot].tapAction = action
        let outcome = tapActionRunner.run(mascot: mascot, preferences: overridden)
        Logger.info("Ação de superfície em \(mascot.rawValue): \(outcome)")
        return outcome
    }

    @discardableResult
    func handleTouchBarTap(on mascot: MascotKind) -> AgentTapActionRunner.Outcome {
        let outcome = tapActionRunner.run(mascot: mascot, preferences: preferences)
        Logger.info("Toque em \(mascot.rawValue): \(outcome)")
        return outcome
    }

    private func configureTapActionHandlers() {
        tapActionRunner.handlers.statusSummary = { [weak self] mascot in
            self?.statusSummary(for: mascot) ?? mascot.displayName
        }
        tapActionRunner.handlers.latestWorkingDirectory = { [weak self] mascot in
            self?.latestWorkingDirectory(for: mascot)
        }
        tapActionRunner.handlers.updatePreferences = { [weak self] mutate in
            guard let self else {
                return
            }
            var updated = self.preferences
            mutate(&updated)
            self.apply(preferences: updated.sanitized())
        }
    }

    func latestWorkingDirectory(for mascot: MascotKind) -> String? {
        snapshot().sessions
            .filter { $0.source == mascot.source && $0.workingDirectory != nil }
            .max { $0.lastActivityAt < $1.lastActivityAt }?
            .workingDirectory
    }

    private func statusSummary(for mascot: MascotKind) -> String {
        let lane = snapshot().lanes.first { $0.mascot == mascot } ?? AgentLane(mascot: mascot, state: .inactive)
        return Strings.TapActions.statusSummary(
            name: preferences.displayName(for: mascot),
            product: AgentCatalog.productName(for: mascot.source),
            state: lane.state,
            subagents: lane.subagentCount,
            paused: preferences.isPaused(mascot),
            muted: preferences.isMuted(mascot)
        )
    }

    func start() {
        hasStarted = true
        bindMetrics()
        presentation.start()
        startServer()
        refreshAll()
        startStaleWatch()
    }

    func stop() {
        hasStarted = false
        staleTimer?.invalidate()
        staleTimer = nil
        recoveryWatcher.stop()
        urgencyClock.cancel()
        dismissTask.cancel()
        demoRunner.cancel()
        feedbackScheduler.cancelAll()
        presentation.hideSecondarySurfaces()
        globalBridge.dismiss()
        StatsSurfaceID.all.forEach { metrics.setVisible(false, forSurface: $0) }
        metrics.onSnapshot = nil
        server.stop()
    }

    func simulate(_ state: AssistantState, mascot: MascotKind?) {
        let targets = mascot.map { [$0] } ?? MascotKind.allCases
        for target in targets {
            apply(DemoScript.event(for: state, mascot: target, now: time.now()))
        }
    }

    func runDemo() {
        let enabled = preferences.orderedMascots.filter(preferences.isEnabled)
        demoRunner.run(steps: DemoScript.steps(for: enabled)) { [weak self] event in
            self?.apply(event)
        }
    }

    func snapshot() -> SessionSnapshot {
        sessionManager.snapshot(now: time.now())
    }

    @discardableResult
    func forcePresent() -> ForcePresentResult {
        guard presentation.activeSurface == .touchBar else {
            return forcePresentOnSecondarySurface()
        }
        guard globalBridge.isAvailable else {
            Logger.warning("Mostrar na Touch Bar: integração global indisponível.")
            return .unavailable
        }
        let lanes = preferences.presentedLanes(from: snapshot().lanes)
        guard lanes.contains(where: \.isVisible) else {
            Logger.info("Mostrar na Touch Bar: nenhum agente visível; a Touch Bar nativa foi preservada.")
            return .noVisibleAgents
        }
        touchBarController.update(lanes: lanes)
        guard globalBridge.forcePresent(touchBarController.globalTouchBar) else {
            Logger.warning("Mostrar na Touch Bar: falha ao reapresentar a barra global.")
            return .failed
        }
        recoveryWatcher.start()
        return .presented
    }

    private func forcePresentOnSecondarySurface() -> ForcePresentResult {
        let lanes = preferences.presentedLanes(from: snapshot().lanes)
        guard lanes.contains(where: \.isVisible) else {
            Logger.info("Mostrar apresentação: nenhum agente visível.")
            return .noVisibleAgents
        }
        presentation.update(lanes: lanes)
        presentation.revealForUser()
        presentation.present()
        return .presented
    }

    @discardableResult
    func recoverPresentationIfNeeded(now: Date? = nil) -> Bool {
        guard presentation.activeSurface == .touchBar else {
            return false
        }
        return recoveryWatcher.recoverIfNeeded(now: now)
    }

    func reassertPresentation() {
        guard hasVisibleLanes() else {
            return
        }
        guard presentation.activeSurface == .touchBar else {
            presentation.recoverActive()
            return
        }
        if globalBridge.isPresenting {
            globalBridge.reassert()
        } else {
            touchBarSurface.show()
        }
    }

    func startStaleWatch() {
        staleTimer?.invalidate()
        staleTimer = CommonModeTimer.schedule(interval: SessionTimeouts.expirationCheckInterval) { [weak self] in
            self?.reconcileExpirations()
        }
    }

    func reconcileExpirations(now: Date? = nil) {
        guard let snapshot = sessionManager.reconcileExpirations(now: now ?? time.now()) else {
            return
        }
        refreshAll(snapshot: snapshot)
    }

    private func startServer() {
        do {
            try server.start()
        } catch {
            Logger.error("Não foi possível iniciar o servidor local: \(error.localizedDescription)")
        }
    }

    private func restartServer(port: UInt16) {
        server.stop()
        server = serverFactory(port)
        bindServer()
        if hasStarted {
            startServer()
        }
    }

    private func bindServer() {
        server.onEvent = { [weak self] source, data in
            DispatchQueue.main.async {
                self?.handle(source: source, data: data)
            }
        }
        server.onStateChange = { [weak self] state in
            if case .failed(let reason) = state {
                Logger.error("Servidor local indisponível: \(reason)")
            }
            DispatchQueue.main.async {
                self?.onChange?()
            }
        }
    }

    private func handle(source: AgentSource, data: Data) {
        guard hasStarted else {
            return
        }
        do {
            let event = try HookEventParser.parse(source: source, data: data, receivedAt: time.now())
            if event.source.isAgent, preferences.isPaused(event.source.mascot) {
                Logger.info("Evento ignorado: \(event.source.mascot.rawValue) está pausado.")
                return
            }
            apply(event)
        } catch HookParseError.unsupportedEvent(let name) {
            Logger.info("Evento ignorado: \(name)")
        } catch HookParseError.adapterNotImplemented(let source) {
            Logger.info(Strings.Agents.adapterNotImplemented(product: AgentCatalog.productName(for: source)))
        } catch {
            Logger.warning("Evento malformado descartado.")
        }
    }

    func apply(_ event: AssistantEvent) {
        recentEvents.record(event)
        let shortSession = recentEvents.entries.last?.sessionShort ?? ""
        lastEventDescription = "\(event.source.displayName) \(event.kind.rawValue) \(shortSession)"
        Logger.info(event.isTestEvent ? "Evento de teste recebido: \(lastEventDescription)" : "Evento recebido: \(lastEventDescription)")

        onRecentEventsChange?(recentEvents.newestFirst)
        refreshAll(snapshot: sessionManager.apply(event, now: time.now()))

        let sessionKey = AgentSession.key(source: event.source, sessionID: event.sessionID)
        switch event.kind {
        case .toolStarted:
            presentation.pulseActivity(for: event.source.mascot)
        case .toolFailed:
            if preferences[agent: event.source.mascot].glitchOnFailure {
                presentation.glitchFailure(for: event.source.mascot)
            }
        case .turnCompleted:
            scheduleReturnToIdle(sessionKey: sessionKey, after: preferences.completedFeedbackSeconds)
        case .turnFailed:
            scheduleReturnToIdle(sessionKey: sessionKey, after: preferences.errorFeedbackSeconds)
        case .sessionStart, .promptSubmitted, .toolFinished, .thinkingTick, .permissionRequested, .notification,
             .turnAborted, .subagentStarted, .subagentStopped, .sessionEnded:
            break
        }
    }

    private func refreshAll(snapshot: SessionSnapshot? = nil) {
        refreshPresentation(snapshot: snapshot ?? self.snapshot())
        onChange?()
    }

    private func refreshPresentation(snapshot: SessionSnapshot) {
        let lanes = preferences.presentedLanes(from: snapshot.lanes)
        presentedLanes = lanes
        presentation.update(lanes: lanes)
        scheduleUrgencyReevaluation()

        guard !lanes.contains(where: \.isVisible) else {
            dismissTask.cancel()
            presentation.present()
            return
        }
        scheduleDismiss()
    }

    private func scheduleDismiss() {
        guard !dismissTask.isPending else {
            return
        }
        dismissTask.schedule(after: Self.dismissDelay) { [weak self] in
            guard let self, !self.hasVisibleLanes() else {
                return
            }
            self.presentation.dismiss()
        }
    }

    private func hasVisibleLanes() -> Bool {
        preferences.presentedLanes(from: snapshot().lanes).contains(where: \.isVisible)
    }

    private func scheduleUrgencyReevaluation() {
        guard preferences.agents.values.contains(where: \.urgencyEscalation) else {
            urgencyClock.cancel()
            return
        }
        urgencyClock.schedule(after: sessionManager.secondsUntilNextUrgencyChange(now: time.now())) { [weak self] in
            self?.refreshAll()
        }
    }

    private func scheduleReturnToIdle(sessionKey: String, after delay: TimeInterval) {
        feedbackScheduler.schedule(sessionKey: sessionKey, after: delay) { [weak self] in
            guard let self else {
                return
            }
            self.refreshAll(snapshot: self.sessionManager.markFeedbackAsIdle(sessionKey: sessionKey, now: self.time.now()))
        }
    }
}
