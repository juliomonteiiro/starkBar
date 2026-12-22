import AppKit

@MainActor
final class FloatingHUDController: NSObject, UserVisibilityControlling, StatsPresentingSurface {
    private static let fadeDuration: TimeInterval = 0.2
    private static let statsGap: CGFloat = 4

    let panel: FloatingHUDPanel
    let statusView: TouchBarStatusView
    let statsView: SystemStatsStripView
    private let zoomHost = HUDZoomHostView(frame: .zero)
    private let background = HUDBackgroundView(frame: .zero)
    private let environment: HologramEnvironment
    private let displays: DisplayProviding
    private var observers: [ObserverToken] = []
    private var settings = PresentationPreferences()
    private var userOrigin: CGPoint?
    private var isPlacing = false
    private var wantsPresence = false
    private var fadeGeneration = 0
    private var hasAppliedPreferences = false
    private let persistTask = DelayedTask()
    private var reportedState: PersistedState?
    private var reportedStatsVisibility = false

    struct PersistedState: Equatable {
        var hidden: Bool
        var origin: CGPoint?
    }

    static let persistDelay: TimeInterval = 0.4

    var onPersistedStateChange: (@MainActor (PersistedState) -> Void)?
    var onTap: (@MainActor (MascotKind) -> Void)?
    var onUserVisibilityChange: (@MainActor (Bool) -> Void)?
    var onStatsVisibilityChange: (@MainActor (Bool) -> Void)?

    var isDraggable = true {
        didSet {
            panel.isMovableByWindowBackground = isDraggable
        }
    }

    var isHiddenByUser = false {
        didSet {
            guard isHiddenByUser != oldValue else {
                return
            }
            syncVisibility(animated: true)
            onUserVisibilityChange?(isHiddenByUser)
            reportPersistedState()
        }
    }

    init(
        environment: HologramEnvironment = .system,
        displays: DisplayProviding = SystemDisplayProvider(),
        notificationCenter: NotificationCenter = .default
    ) {
        self.environment = environment
        self.displays = displays
        statusView = TouchBarStatusView(environment: environment)
        statsView = SystemStatsStripView(environment: environment)
        panel = FloatingHUDPanel(contentRect: NSRect(origin: .zero, size: NSSize(width: 100, height: 60)))
        super.init()
        assemble()
        observers = [
            ObserverToken(center: notificationCenter, name: NSApplication.didChangeScreenParametersNotification) { [weak self] _ in
                Self.deliver(self) { $0.place() }
            },
            ObserverToken(center: notificationCenter, name: NSWindow.didMoveNotification, object: panel) { [weak self] _ in
                Self.deliver(self) { $0.panelDidMove() }
            }
        ]
        statusView.onTap = { [weak self] mascot in
            self?.onTap?(mascot)
        }
        statusView.acceptsMouseTaps = true
        statsView.maximumWidth = StatsStripLayout.Budget.hudMaximumWidth
        statsView.onLayoutChange = { [weak self] _ in
            self?.relayout()
        }
        relayout()
    }

    var surface: PresentationSurface {
        .hudFlutuante
    }

    var statsSurfaceID: String {
        StatsSurfaceID.hud
    }

    var isPresented: Bool {
        panel.isVisible && wantsPresence && !isHiddenByUser
    }

    var staysPresentWhenIdle: Bool {
        false
    }

    var zoom: CGFloat {
        HUDLayout.zoom(for: settings.hudSize)
    }

    var panelFrame: NSRect {
        panel.frame
    }

    func show() {
        wantsPresence = true
        syncVisibility(animated: true)
    }

    func hide() {
        wantsPresence = false
        syncVisibility(animated: true)
    }

    func recover() {
        guard wantsPresence, !isHiddenByUser else {
            return
        }
        place()
        panel.orderFrontRegardless()
    }

    func update(lanes: [AgentLane]) {
        statusView.apply(lanes: lanes, reducesMotion: environment.motion.reducesMotion)
        relayout()
    }

    func update(metrics: MetricsSnapshot) {
        statsView.apply(snapshot: metrics)
    }

    func apply(preferences: StarkBarPreferences) {
        let previous = settings
        settings = preferences.presentation
        adoptPersistedState(previous: previous, isFirst: !hasAppliedPreferences)
        hasAppliedPreferences = true
        let appearance = TouchBarAppearance(preferences: preferences)
        statusView.apply(appearance: appearance, reducesMotion: environment.motion.reducesMotion)
        statsView.apply(effectsIntensity: appearance.effectsIntensity)
        statsView.apply(stats: preferences.stats)
        relayout()
    }

    func refreshMotion() {
        statusView.refreshMotion(reducesMotion: environment.motion.reducesMotion)
        statsView.refreshMotion()
    }

    func pulseActivity(for mascot: MascotKind) {
        statusView.ping(mascot: mascot)
    }

    func glitchFailure(for mascot: MascotKind) {
        statusView.glitch(mascot: mascot)
    }

    func resetDraggedPosition() {
        userOrigin = nil
        place()
        reportPersistedState()
    }

    func flushPersistedState() {
        persistTask.cancel()
        reportPersistedState()
    }

    private func adoptPersistedState(previous: PresentationPreferences, isFirst: Bool) {
        let storedOrigin = settings.hudOrigin?.point
        if isFirst {
            userOrigin = storedOrigin
            if settings.hudHidden != isHiddenByUser {
                setHiddenWithoutReporting(settings.hudHidden)
            }
            reportedState = PersistedState(hidden: isHiddenByUser, origin: userOrigin)
            return
        }
        if settings.hudOrigin != previous.hudOrigin {
            userOrigin = storedOrigin
        } else if previous.hudPosition != settings.hudPosition || previous.hudSize != settings.hudSize {
            userOrigin = nil
            reportPersistedState()
        }
        if settings.hudHidden != previous.hudHidden && settings.hudHidden != isHiddenByUser {
            setHiddenWithoutReporting(settings.hudHidden)
        }
        reportedState = PersistedState(hidden: isHiddenByUser, origin: userOrigin)
    }

    private func setHiddenWithoutReporting(_ hidden: Bool) {
        let handler = onUserVisibilityChange
        let persisted = onPersistedStateChange
        onUserVisibilityChange = nil
        onPersistedStateChange = nil
        isHiddenByUser = hidden
        onUserVisibilityChange = handler
        onPersistedStateChange = persisted
        handler?(hidden)
    }

    private func reportPersistedState() {
        let state = PersistedState(hidden: isHiddenByUser, origin: userOrigin)
        guard state != reportedState else {
            return
        }
        reportedState = state
        onPersistedStateChange?(state)
    }

    private func schedulePersist() {
        persistTask.schedule(after: Self.persistDelay) { [weak self] in
            self?.reportPersistedState()
        }
    }

    func toggleVisibilityByUser() {
        isHiddenByUser.toggle()
    }

    private func assemble() {
        panel.isMovableByWindowBackground = isDraggable
        panel.contentView = background
        background.addSubview(zoomHost)
        zoomHost.addSubview(statusView)
        zoomHost.addSubview(statsView)
        background.menu = makeContextMenu()
    }

    private func makeContextMenu() -> NSMenu {
        let menu = NSMenu()
        let item = NSMenuItem(title: Strings.Presentation.HUD.hide, action: #selector(hideFromContextMenu), keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        return menu
    }

    @objc private func hideFromContextMenu() {
        isHiddenByUser = true
    }

    private func relayout() {
        statsView.contentsZoom = zoom
        let agents = statusView.intrinsicContentSize
        let stats = statsView.isEmpty ? NSSize.zero : statsView.intrinsicContentSize
        let gap = stats.height > 0 ? Self.statsGap : 0
        let content = NSSize(width: max(agents.width, stats.width), height: agents.height + gap + stats.height)
        let size = HUDLayout.panelSize(content: content, zoom: zoom)
        zoomHost.apply(contentSize: content, zoom: zoom)
        statsView.isHidden = statsView.isEmpty
        statsView.frame = NSRect(x: ((content.width - stats.width) / 2).rounded(), y: 0, width: stats.width, height: stats.height)
        statusView.frame = NSRect(
            x: ((content.width - agents.width) / 2).rounded(), y: stats.height + gap, width: agents.width, height: agents.height
        )
        background.frame = NSRect(origin: .zero, size: size)
        zoomHost.setFrameOrigin(NSPoint(x: HUDLayout.contentPadding, y: HUDLayout.contentPadding))
        place()
    }

    private func place() {
        let size = HUDLayout.panelSize(content: zoomHost.contentSize, zoom: zoomHost.zoom)
        let current = panel.isVisible ? panel.frame : nil
        guard let display = HUDLayout.display(containing: current, in: displays.displays) else {
            setPanelFrame(NSRect(origin: panel.frame.origin, size: size))
            return
        }
        let origin: CGPoint
        if let userOrigin {
            origin = HUDLayout.clamped(origin: userOrigin, panelSize: size, in: display.visibleFrame)
        } else {
            origin = HUDLayout.origin(for: settings.hudPosition, panelSize: size, in: display.visibleFrame)
        }
        setPanelFrame(NSRect(origin: origin, size: size))
    }

    private func setPanelFrame(_ frame: NSRect) {
        guard panel.frame != frame else {
            return
        }
        isPlacing = true
        panel.setFrame(frame, display: panel.isVisible)
        isPlacing = false
    }

    private func panelDidMove() {
        guard !isPlacing, isDraggable else {
            return
        }
        userOrigin = panel.frame.origin
        schedulePersist()
    }

    private func reportStatsVisibility() {
        let visible = wantsPresence && !isHiddenByUser
        guard visible != reportedStatsVisibility else {
            return
        }
        reportedStatsVisibility = visible
        onStatsVisibilityChange?(visible)
    }

    private func syncVisibility(animated: Bool) {
        reportStatsVisibility()
        fadeGeneration += 1
        let generation = fadeGeneration
        let animates = animated && !environment.motion.reducesMotion
        if wantsPresence && !isHiddenByUser {
            place()
            guard !panel.isVisible || panel.alphaValue < 1 else {
                return
            }
            if !panel.isVisible {
                panel.alphaValue = animates ? 0 : 1
                panel.orderFrontRegardless()
            }
            fade(to: 1, animates: animates, generation: generation)
        } else if panel.isVisible {
            fade(to: 0, animates: animates, generation: generation) { [weak self] in
                self?.panel.orderOut(nil)
            }
        }
    }

    private func fade(to alpha: CGFloat, animates: Bool, generation: Int, completion: (@MainActor () -> Void)? = nil) {
        guard animates else {
            panel.alphaValue = alpha
            completion?()
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeDuration
            panel.animator().alphaValue = alpha
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.fadeGeneration == generation else {
                    return
                }
                completion?()
            }
        }
    }

    private nonisolated static func deliver(_ controller: FloatingHUDController?, _ work: @escaping @MainActor (FloatingHUDController) -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                if let controller {
                    work(controller)
                }
            }
        } else {
            Task { @MainActor in
                if let controller {
                    work(controller)
                }
            }
        }
    }
}
