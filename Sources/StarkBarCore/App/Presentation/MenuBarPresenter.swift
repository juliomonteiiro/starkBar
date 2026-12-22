import AppKit

@MainActor
final class MenuBarAgentCommand: NSObject {
    enum Kind: Equatable {
        case configuredTap
        case run(TapAction)
        case openDiagnostics
    }

    let mascot: MascotKind?
    let kind: Kind

    init(mascot: MascotKind?, kind: Kind) {
        self.mascot = mascot
        self.kind = kind
    }
}

@MainActor
final class MenuBarPresenter: NSObject, PresentationSurfaceController, StatsPresentingSurface, NSMenuDelegate {
    private nonisolated static let dotDiameter: CGFloat = 6
    private nonisolated static let dotSpacing: CGFloat = 3
    private nonisolated static let imageHeight: CGFloat = 18

    private let makeStatusItem: @MainActor () -> NSStatusItem
    private let removeStatusItem: @MainActor (NSStatusItem) -> Void
    private var statusItem: NSStatusItem?
    private var lanes = AgentLane.allInactive
    private var preferences = StarkBarPreferences.standard
    private var metrics = MetricsSnapshot.empty(at: Date(timeIntervalSince1970: 0))
    private var statsParentItem: NSMenuItem?
    private let statsSubmenu = NSMenu()
    private var statsRows: [SystemMetric: NSMenuItem] = [:]
    private var statsRowOrder: [SystemMetric] = []
    private(set) var isMenuOpen = false
    private(set) var model: MenuBarModel

    var onTap: (@MainActor (MascotKind) -> Void)?
    var onAgentAction: (@MainActor (MascotKind, TapAction) -> Void)?
    var onOpenDiagnostics: (@MainActor () -> Void)?
    var onStatsVisibilityChange: (@MainActor (Bool) -> Void)?

    init(
        makeStatusItem: @escaping @MainActor () -> NSStatusItem = { NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength) },
        removeStatusItem: @escaping @MainActor (NSStatusItem) -> Void = { NSStatusBar.system.removeStatusItem($0) }
    ) {
        self.makeStatusItem = makeStatusItem
        self.removeStatusItem = removeStatusItem
        model = MenuBarModel(lanes: AgentLane.allInactive, preferences: .standard)
        super.init()
        statsSubmenu.autoenablesItems = false
    }

    var statsSurfaceID: String {
        StatsSurfaceID.menuBar
    }

    var statsMenuItem: NSMenuItem? {
        statsParentItem
    }

    var statsMenuTitles: [String] {
        statsSubmenu.items.filter { !$0.isHidden }.map(\.title)
    }

    var surface: PresentationSurface {
        .barraDeMenus
    }

    var isPresented: Bool {
        statusItem != nil
    }

    var staysPresentWhenIdle: Bool {
        true
    }

    var menu: NSMenu? {
        statusItem?.menu
    }

    func show() {
        guard statusItem == nil else {
            return
        }
        let item = makeStatusItem()
        item.button?.imagePosition = .imageLeft
        statusItem = item
        refresh()
    }

    func hide() {
        guard let statusItem else {
            return
        }
        removeStatusItem(statusItem)
        self.statusItem = nil
    }

    func recover() {
        guard statusItem != nil else {
            show()
            return
        }
        refresh()
    }

    func update(lanes newLanes: [AgentLane]) {
        lanes = newLanes
        rebuildModel()
    }

    func apply(preferences newPreferences: StarkBarPreferences) {
        let statsChanged = preferences.stats != newPreferences.stats
        preferences = newPreferences
        if statsChanged {
            syncStatsMenu()
        }
        rebuildModel()
    }

    func update(metrics snapshot: MetricsSnapshot) {
        metrics = snapshot
        syncStatsMenu()
    }

    func menuWillOpen(_ menu: NSMenu) {
        isMenuOpen = true
        syncStatsMenu()
        onStatsVisibilityChange?(true)
    }

    func menuDidClose(_ menu: NSMenu) {
        isMenuOpen = false
        onStatsVisibilityChange?(false)
    }

    func refreshMotion() {}

    func pulseActivity(for mascot: MascotKind) {}

    func glitchFailure(for mascot: MascotKind) {}

    func makeMenu(for model: MenuBarModel) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        let summary = NSMenuItem(title: model.summary, action: nil, keyEquivalent: "")
        summary.isEnabled = false
        menu.addItem(summary)
        menu.addItem(.separator())
        for agent in model.agents {
            menu.addItem(agentItem(for: agent))
        }
        menu.addItem(.separator())
        menu.addItem(makeStatsItem())
        menu.addItem(commandItem(
            title: Strings.Presentation.MenuBar.openDiagnostics,
            command: MenuBarAgentCommand(mascot: nil, kind: .openDiagnostics)
        ))
        return menu
    }

    private func makeStatsItem() -> NSMenuItem {
        statsParentItem?.submenu = nil
        let item = NSMenuItem(title: Strings.Stats.Strip.menuTitle, action: nil, keyEquivalent: "")
        item.submenu = statsSubmenu
        statsParentItem = item
        syncStatsMenu()
        return item
    }

    private func syncStatsMenu() {
        let readings = StatsReadout.displayed(stats: preferences.stats, snapshot: metrics)
        let order = readings.map(\.metric)
        let unit = preferences.stats.temperatureUnit
        if order != statsRowOrder {
            statsRowOrder = order
            statsSubmenu.removeAllItems()
            for reading in readings {
                let row = statsRows[reading.metric] ?? NSMenuItem(title: "", action: nil, keyEquivalent: "")
                row.isEnabled = false
                statsRows[reading.metric] = row
                statsSubmenu.addItem(row)
            }
        }
        statsParentItem?.isHidden = readings.isEmpty
        for reading in readings {
            let title = StatsReadout.menuTitle(for: reading, temperatureUnit: unit)
            if let row = statsRows[reading.metric], row.title != title {
                row.title = title
            }
        }
    }

    private func rebuildModel() {
        let next = MenuBarModel(lanes: lanes, preferences: preferences)
        guard next != model else {
            return
        }
        model = next
        refresh()
    }

    private func refresh() {
        guard let statusItem else {
            return
        }
        statusItem.menu = makeMenu(for: model)
        guard let button = statusItem.button else {
            return
        }
        button.image = Self.makeImage(for: model)
        button.title = model.badgeText.map { " \($0)" } ?? ""
        button.toolTip = model.toolTip
        button.setAccessibilityLabel(model.accessibilityLabel)
    }

    private func agentItem(for agent: MenuBarModel.Agent) -> NSMenuItem {
        let item = NSMenuItem(title: agent.title, action: nil, keyEquivalent: "")
        item.image = Self.dotImage(for: agent.mascot, state: agent.isEnabled ? agent.state : .inactive)
        item.isEnabled = agent.isEnabled
        guard agent.isEnabled else {
            return item
        }
        let submenu = NSMenu()
        submenu.autoenablesItems = false
        if let primary = agent.primaryActionTitle {
            submenu.addItem(commandItem(title: primary, command: MenuBarAgentCommand(mascot: agent.mascot, kind: .configuredTap)))
            submenu.addItem(.separator())
        }
        let extras: [(TapAction, String)] = [
            (.toggleMute, agent.muteActionTitle),
            (.togglePause, agent.pauseActionTitle),
            (.openPreferences, Strings.Presentation.MenuBar.openPreferences)
        ]
        for (action, title) in extras where action != agent.tapAction {
            submenu.addItem(commandItem(title: title, command: MenuBarAgentCommand(mascot: agent.mascot, kind: .run(action))))
        }
        item.submenu = submenu
        return item
    }

    private func commandItem(title: String, command: MenuBarAgentCommand) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(performCommand(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = command
        return item
    }

    @objc func performCommand(_ sender: NSMenuItem) {
        guard let command = sender.representedObject as? MenuBarAgentCommand else {
            return
        }
        switch command.kind {
        case .configuredTap:
            if let mascot = command.mascot {
                onTap?(mascot)
            }
        case .run(let action):
            if let mascot = command.mascot {
                onAgentAction?(mascot, action)
            }
        case .openDiagnostics:
            onOpenDiagnostics?()
        }
    }

    static func makeImage(for model: MenuBarModel) -> NSImage {
        let count = CGFloat(model.agents.count)
        let width = max(count * dotDiameter + max(count - 1, 0) * dotSpacing, dotDiameter)
        let agents = model.agents
        let image = NSImage(size: NSSize(width: width, height: imageHeight), flipped: false) { _ in
            for (index, agent) in agents.enumerated() {
                let x = CGFloat(index) * (dotDiameter + dotSpacing)
                let rect = NSRect(x: x, y: (imageHeight - dotDiameter) / 2, width: dotDiameter, height: dotDiameter)
                drawDot(in: rect, mascot: agent.mascot, state: agent.isEnabled ? agent.state : .inactive)
            }
            return true
        }
        image.isTemplate = false
        return image
    }

    static func dotImage(for mascot: MascotKind, state: AssistantState) -> NSImage {
        let side: CGFloat = 10
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { _ in
            drawDot(in: NSRect(x: 1, y: 1, width: side - 2, height: side - 2), mascot: mascot, state: state)
            return true
        }
        image.isTemplate = false
        return image
    }

    nonisolated static func dotColor(for mascot: MascotKind, state: AssistantState) -> NSColor {
        MascotPalette.palette(for: state, mascot: mascot).core.nsColor
    }

    private nonisolated static func drawDot(in rect: NSRect, mascot: MascotKind, state: AssistantState) {
        let color = dotColor(for: mascot, state: state)
        guard state.isVisibleOnTouchBar else {
            color.withAlphaComponent(0.55).setStroke()
            let ring = NSBezierPath(ovalIn: rect.insetBy(dx: 0.6, dy: 0.6))
            ring.lineWidth = 1
            ring.stroke()
            return
        }
        color.setFill()
        NSBezierPath(ovalIn: rect).fill()
    }
}
