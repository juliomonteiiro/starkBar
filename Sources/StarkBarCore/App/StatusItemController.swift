import AppKit

struct StatusItemHealth: Equatable {
    var hooks: HooksHealth
    var server: LocalHTTPServerState
    var port: UInt16

    static let healthy = StatusItemHealth(hooks: .ready, server: .running, port: AppConfiguration.defaultServerPort)

    var serverFailure: String? {
        guard case let .failed(reason) = server else {
            return nil
        }
        return reason
    }

    var needsAttention: Bool {
        hooks.needsAttention || serverFailure != nil
    }

    var badge: StatusItemBadge {
        if serverFailure != nil {
            return .error
        }
        return hooks.needsAttention ? .warning : .none
    }
}

enum StatusItemBadge: Equatable {
    case none
    case warning
    case error
}

@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    struct Actions {
        var showPreferences: @MainActor () -> Void
        var showOnTouchBar: @MainActor () -> Void
        var showDiagnostics: @MainActor () -> Void
        var runDemo: @MainActor () -> Void
        var quit: @MainActor () -> Void
        var showOnboarding: @MainActor () -> Void = {}
        var installHooks: @MainActor () -> Void = {}
        var changePort: @MainActor () -> Void = {}
        var refreshHealth: @MainActor () -> Void = {}
        var toggleHUD: @MainActor () -> Void = {}
        var uninstall: @MainActor () -> Void = {}
    }

    private let actions: Actions
    private var statusItem: NSStatusItem?
    private weak var demoItem: NSMenuItem?
    private weak var serverInfoItem: NSMenuItem?
    private weak var changePortItem: NSMenuItem?
    private weak var hooksInfoItem: NSMenuItem?
    private weak var installHooksItem: NSMenuItem?
    private weak var healthSeparator: NSMenuItem?
    private weak var hudToggleItem: NSMenuItem?
    private weak var integrationsItem: NSMenuItem?
    private var integrations: [IntegrationSummary] = []
    private var hudHiddenByUser: Bool?
    private var health = StatusItemHealth.healthy
    private var names = AgentNames.standard
    private var order = MascotKind.allCases
    private var statusText: String?

    init(actions: Actions) {
        self.actions = actions
        super.init()
    }

    var menu: NSMenu? {
        statusItem?.menu
    }

    func install() {
        guard statusItem == nil else {
            return
        }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = Self.makeStatusImage(badge: health.badge)
        item.menu = makeMenu()
        statusItem = item
        refreshButton()
    }

    func update(appearance: TouchBarAppearance, lanes: [AgentLane]) {
        let active = appearance.order.compactMap { mascot in
            lanes.first { $0.mascot == mascot && $0.state != .inactive }
        }
        let text = active.isEmpty
            ? nil
            : Strings.Menu.statusLine(active.map { (name: appearance.names.name(for: $0.mascot), state: $0.state) })
        guard appearance.names != names || appearance.order != order || text != statusText else {
            return
        }
        names = appearance.names
        order = appearance.order
        statusText = text
        demoItem?.title = demoTitle
        refreshButton()
    }

    func update(health newHealth: StatusItemHealth) {
        guard newHealth != health else {
            return
        }
        health = newHealth
        applyHealthToMenu()
        refreshButton()
    }

    var toolTip: String {
        let parts = [statusText, healthToolTip].compactMap { $0 }
        return parts.isEmpty ? Strings.Menu.statusItemToolTip : Strings.Menu.toolTip(status: parts.joined(separator: Strings.Menu.statusSeparator))
    }

    private var healthToolTip: String? {
        if health.serverFailure != nil {
            return Strings.Menu.serverFailedToolTip(port: health.port)
        }
        switch health.hooks {
        case .ready:
            return nil
        case .notInstalled:
            return Strings.Menu.hooksMissingToolTip
        case .outdated:
            return Strings.Menu.hooksOutdatedToolTip
        }
    }

    var badge: StatusItemBadge {
        health.badge
    }

    var demoTitle: String {
        Strings.Menu.demo
    }

    func remove() {
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
        }
        statusItem = nil
    }

    func makeMenu() -> NSMenu {
        let serverInfo = infoItem()
        let changePort = item(Strings.Menu.changePort, #selector(changePort), key: "")
        let hooksInfo = infoItem()
        let installHooks = item(Strings.Menu.installHooks, #selector(installHooks), key: "")
        let healthSeparator = NSMenuItem.separator()
        serverInfoItem = serverInfo
        changePortItem = changePort
        hooksInfoItem = hooksInfo
        installHooksItem = installHooks
        self.healthSeparator = healthSeparator

        let preferencesItem = item(Strings.Menu.preferences, #selector(showPreferences), key: ",")
        let gettingStartedItem = item(Strings.Menu.gettingStarted, #selector(showOnboarding), key: "")
        let showItem = item(Strings.Menu.showOnTouchBar, #selector(showOnTouchBar), key: "t")
        let openItem = item(Strings.Menu.openDiagnostics, #selector(showDiagnostics), key: "i")
        let demoItem = item(demoTitle, #selector(runDemo), key: "d")
        self.demoItem = demoItem
        let uninstallItem = item(Strings.Uninstall.menuItem, #selector(uninstall), key: "")
        let quitItem = item(Strings.Menu.quit, #selector(quit), key: "q")

        let menu = NSMenu()
        menu.delegate = self
        [serverInfo, changePort, hooksInfo, installHooks, healthSeparator].forEach(menu.addItem)
        menu.addItem(preferencesItem)
        menu.addItem(gettingStartedItem)
        menu.addItem(showItem)
        let hudItem = item(Strings.Presentation.HUD.hide, #selector(toggleHUD), key: "h")
        hudItem.keyEquivalentModifierMask = [.command, .option]
        hudToggleItem = hudItem
        menu.addItem(hudItem)
        applyHUDState()
        let integrationsItem = NSMenuItem(title: Strings.Integration.menuTitle, action: nil, keyEquivalent: "")
        integrationsItem.submenu = NSMenu(title: Strings.Integration.menuTitle)
        self.integrationsItem = integrationsItem
        menu.addItem(integrationsItem)
        applyIntegrations()
        menu.addItem(openItem)
        menu.addItem(demoItem)
        menu.addItem(.separator())
        menu.addItem(uninstallItem)
        menu.addItem(quitItem)
        applyHealthToMenu()
        return menu
    }

    func menuWillOpen(_ menu: NSMenu) {
        actions.refreshHealth()
    }

    private func applyHealthToMenu() {
        let serverFailure = health.serverFailure
        serverInfoItem?.title = serverFailure.map { Strings.Menu.serverFailed(port: health.port, reason: $0) } ?? ""
        serverInfoItem?.isHidden = serverFailure == nil
        changePortItem?.isHidden = serverFailure == nil

        let hooksTitle: String?
        switch health.hooks {
        case .ready:
            hooksTitle = nil
        case .notInstalled:
            hooksTitle = Strings.Menu.hooksMissing
        case .outdated:
            hooksTitle = Strings.Menu.hooksOutdated
        }
        hooksInfoItem?.title = hooksTitle ?? ""
        hooksInfoItem?.isHidden = hooksTitle == nil
        installHooksItem?.title = health.hooks == .outdated ? Strings.Menu.reinstallHooks : Strings.Menu.installHooks
        installHooksItem?.isHidden = hooksTitle == nil
        healthSeparator?.isHidden = !health.needsAttention
    }

    private func refreshButton() {
        statusItem?.button?.image = Self.makeStatusImage(badge: health.badge)
        statusItem?.button?.toolTip = toolTip
        statusItem?.button?.setAccessibilityLabel(toolTip)
    }

    private func infoItem() -> NSMenuItem {
        let item = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func item(_ title: String, _ action: Selector, key: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func showPreferences() {
        actions.showPreferences()
    }

    @objc private func uninstall() {
        actions.uninstall()
    }

    @objc private func showOnboarding() {
        actions.showOnboarding()
    }

    @objc private func installHooks() {
        actions.installHooks()
    }

    @objc private func changePort() {
        actions.changePort()
    }

    @objc private func showOnTouchBar() {
        actions.showOnTouchBar()
    }

    func update(integrations newIntegrations: [IntegrationSummary]) {
        guard newIntegrations != integrations else {
            return
        }
        integrations = newIntegrations
        applyIntegrations()
    }

    var integrationTitles: [String] {
        integrationsItem?.submenu?.items.map(\.title) ?? []
    }

    private func applyIntegrations() {
        guard let submenu = integrationsItem?.submenu else {
            return
        }
        submenu.removeAllItems()
        for summary in integrations {
            let item = NSMenuItem(
                title: Strings.Integration.menuLine(name: summary.name, mode: summary.mode, badge: summary.badge),
                action: nil,
                keyEquivalent: ""
            )
            item.isEnabled = false
            submenu.addItem(item)
        }
        integrationsItem?.isHidden = integrations.isEmpty
    }

    func update(hudHiddenByUser hidden: Bool?) {
        guard hidden != hudHiddenByUser else {
            return
        }
        hudHiddenByUser = hidden
        applyHUDState()
    }

    private func applyHUDState() {
        hudToggleItem?.isHidden = hudHiddenByUser == nil
        hudToggleItem?.title = hudHiddenByUser == true ? Strings.Presentation.HUD.show : Strings.Presentation.HUD.hide
    }

    @objc private func toggleHUD() {
        actions.toggleHUD()
    }

    @objc private func showDiagnostics() {
        actions.showDiagnostics()
    }

    @objc private func runDemo() {
        actions.runDemo()
    }

    @objc private func quit() {
        actions.quit()
    }

    private static func makeStatusImage(badge: StatusItemBadge) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let ring = NSBezierPath(ovalIn: NSRect(x: 2.2, y: 2.2, width: 13.6, height: 13.6))
            NSColor(calibratedRed: 1.0, green: 0.72, blue: 0.22, alpha: 1).setStroke()
            ring.lineWidth = 1.4
            ring.stroke()

            NSColor(calibratedRed: 0.40, green: 0.74, blue: 1.0, alpha: 1).setFill()
            NSBezierPath(ovalIn: NSRect(x: 6.4, y: 6.4, width: 5.2, height: 5.2)).fill()
            drawBadge(badge)
            return true
        }
        image.isTemplate = false
        return image
    }

    private nonisolated static func drawBadge(_ badge: StatusItemBadge) {
        let color: NSColor
        switch badge {
        case .none:
            return
        case .warning:
            color = .systemOrange
        case .error:
            color = .systemRed
        }
        let rect = NSRect(x: 11.6, y: 11.6, width: 6, height: 6)
        NSColor.black.withAlphaComponent(0.35).setFill()
        NSBezierPath(ovalIn: rect.insetBy(dx: -0.8, dy: -0.8)).fill()
        color.setFill()
        NSBezierPath(ovalIn: rect).fill()
    }
}
