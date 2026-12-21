import AppKit

@MainActor
final class TouchBarController: NSObject, NSTouchBarDelegate {
    static let statusItemIdentifier = NSTouchBarItem.Identifier("com.starkbar.app.status")
    static let customizationIdentifier = NSTouchBar.CustomizationIdentifier("com.starkbar.app.main")
    static let customizationLabel = AgentNames.standard.joined(separator: " · ")

    let touchBar: NSTouchBar
    let globalTouchBar: NSTouchBar

    private let statusViewTable = NSHashTable<TouchBarStatusView>.weakObjects()
    private let environment: HologramEnvironment
    private var lanes = AgentLane.allInactive
    private var motionObserver: ObserverToken?
    private(set) var appearance = TouchBarAppearance.standard

    var onTap: (@MainActor (MascotKind) -> Void)? {
        didSet {
            statusViews.forEach { $0.onTap = onTap }
        }
    }

    var statusViews: [TouchBarStatusView] {
        statusViewTable.allObjects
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

    func apply(preferences: StarkBarPreferences) {
        let next = TouchBarAppearance(preferences: preferences)
        guard next != appearance else {
            return
        }
        appearance = next
        statusViews.forEach { $0.apply(appearance: next) }
        let label = next.names.joined(separator: " · ", order: next.order)
        [touchBar, globalTouchBar].forEach {
            ($0.item(forIdentifier: Self.statusItemIdentifier) as? NSCustomTouchBarItem)?.customizationLabel = label
        }
    }

    func refreshMotion() {
        let reducesMotion = environment.motion.reducesMotion
        statusViews.forEach { $0.refreshMotion(reducesMotion: reducesMotion) }
    }

    func pulseActivity(for mascot: MascotKind) {
        statusViews.forEach { $0.ping(mascot: mascot) }
    }

    func glitchFailure(for mascot: MascotKind) {
        statusViews.forEach { $0.glitch(mascot: mascot) }
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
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

    private static func makeBar() -> NSTouchBar {
        let bar = NSTouchBar()
        bar.customizationIdentifier = customizationIdentifier
        bar.defaultItemIdentifiers = [statusItemIdentifier]
        return bar
    }
}
