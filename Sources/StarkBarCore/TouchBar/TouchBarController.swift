import AppKit

@MainActor
final class TouchBarController: NSObject, NSTouchBarDelegate {
    static let statusItemIdentifier = NSTouchBarItem.Identifier("com.starkbar.app.status")
    static let statsItemIdentifier = NSTouchBarItem.Identifier("com.starkbar.app.stats")
    static let customizationIdentifier = NSTouchBar.CustomizationIdentifier("com.starkbar.app.main")
    static let customizationLabel = AgentNames.standard.joined(separator: " · ")

    let touchBar: NSTouchBar
    let globalTouchBar: NSTouchBar

    private let statusViewTable = NSHashTable<TouchBarStatusView>.weakObjects()
    private let statsViewTable = NSHashTable<SystemStatsStripView>.weakObjects()
    private let environment: HologramEnvironment
    private var lanes = AgentLane.allInactive
    private var motionObserver: ObserverToken?
    private var stats = StatsPreferences()
    private var metrics = MetricsSnapshot.empty(at: Date(timeIntervalSince1970: 0))
    private(set) var appearance = TouchBarAppearance.standard

    var onTap: (@MainActor (MascotKind) -> Void)? {
        didSet {
            statusViews.forEach { $0.onTap = onTap }
        }
    }

    var statusViews: [TouchBarStatusView] {
        statusViewTable.allObjects
    }

    var statsViews: [SystemStatsStripView] {
        statsViewTable.allObjects
    }

    var hasStatsItem: Bool {
        !StatsReadout.displayed(stats: stats, snapshot: metrics).isEmpty
    }

    var currentStats: StatsPreferences {
        stats
    }

    var currentMetrics: MetricsSnapshot {
        metrics
    }

    init(
        accessibilityNotificationCenter: NotificationCenter = NSWorkspace.shared.notificationCenter,
        environment: HologramEnvironment = .system
    ) {
        self.environment = environment
        touchBar = Self.makeBar()
        globalTouchBar = Self.makeBar()
        super.init()
        touchBar.delegate = self
        globalTouchBar.delegate = self
        motionObserver = ObserverToken(
            center: accessibilityNotificationCenter,
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification
        ) { [weak self] _ in
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    self?.refreshMotion()
                }
            } else {
                Task { @MainActor in
                    self?.refreshMotion()
                }
            }
        }
    }

    var visibleLaneCount: Int {
        LaneSelector.select(lanes: lanes, policy: appearance.selection).shown.count
    }

    func update(lanes: [AgentLane]) {
        self.lanes = lanes
        let reducesMotion = environment.motion.reducesMotion
        statusViews.forEach { $0.apply(lanes: lanes, reducesMotion: reducesMotion) }
    }

    func update(metrics snapshot: MetricsSnapshot) {
        metrics = snapshot
        statsViews.forEach { $0.apply(snapshot: snapshot) }
        refreshStatsItem()
    }

    func apply(preferences: StarkBarPreferences) {
        applyStats(preferences.stats)
        let next = TouchBarAppearance(preferences: preferences)
        guard next != appearance else {
            return
        }
        appearance = next
        statsViews.forEach { $0.apply(effectsIntensity: next.effectsIntensity) }
        statusViews.forEach { $0.apply(appearance: next) }
        let label = next.names.joined(separator: " · ", order: next.order)
        [touchBar, globalTouchBar].forEach {
            ($0.item(forIdentifier: Self.statusItemIdentifier) as? NSCustomTouchBarItem)?.customizationLabel = label
        }
    }

    func refreshMotion() {
        let reducesMotion = environment.motion.reducesMotion
        statusViews.forEach { $0.refreshMotion(reducesMotion: reducesMotion) }
        statsViews.forEach { $0.refreshMotion() }
    }

    func pulseActivity(for mascot: MascotKind) {
        statusViews.forEach { $0.ping(mascot: mascot) }
    }

    func glitchFailure(for mascot: MascotKind) {
        statusViews.forEach { $0.glitch(mascot: mascot) }
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        if identifier == Self.statsItemIdentifier {
            return makeStatsItem(identifier: identifier)
        }
        guard identifier == Self.statusItemIdentifier else {
            return nil
        }
        let view = TouchBarStatusView(environment: environment)
        view.onTap = onTap
        view.apply(appearance: appearance)
        view.apply(lanes: lanes)
        statusViewTable.add(view)

        let item = NSCustomTouchBarItem(identifier: identifier)
        item.view = view
        item.customizationLabel = appearance.names.joined(separator: " · ", order: appearance.order)
        return item
    }

    private func makeStatsItem(identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem {
        let view = SystemStatsStripView(environment: environment)
        view.maximumWidth = StatsStripLayout.Budget.touchBarMaximumWidth
        view.apply(effectsIntensity: appearance.effectsIntensity)
        view.apply(stats: stats)
        view.apply(snapshot: metrics)
        statsViewTable.add(view)
        let item = NSCustomTouchBarItem(identifier: identifier)
        item.view = view
        item.customizationLabel = Strings.Stats.Strip.customizationLabel
        return item
    }

    private func applyStats(_ next: StatsPreferences) {
        guard next != stats else {
            return
        }
        stats = next
        statsViews.forEach { $0.apply(stats: next) }
        refreshStatsItem()
    }

    private func refreshStatsItem() {
        let identifiers = Self.itemIdentifiers(includingStats: hasStatsItem)
        [touchBar, globalTouchBar].forEach {
            guard $0.defaultItemIdentifiers != identifiers else {
                return
            }
            $0.defaultItemIdentifiers = identifiers
        }
    }

    static func itemIdentifiers(includingStats: Bool) -> [NSTouchBarItem.Identifier] {
        includingStats ? [statusItemIdentifier, statsItemIdentifier] : [statusItemIdentifier]
    }

    private static func makeBar() -> NSTouchBar {
        let bar = NSTouchBar()
        bar.customizationIdentifier = customizationIdentifier
        bar.defaultItemIdentifiers = itemIdentifiers(includingStats: false)
        return bar
    }
}
