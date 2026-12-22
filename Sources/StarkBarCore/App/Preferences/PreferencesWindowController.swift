import AppKit

@MainActor
final class PreferencesWindowController: NSWindowController {
    private let sidebar = PreferencesSidebarViewController()
    private let detail = PreferencesDetailViewController()
    private let previewScenarios = PreviewScenarioStore()
    private let panes: [(pane: PreferencesPane, controller: PreferencesPaneViewController)]
    private(set) var selectedPane: PreferencesPane
    private var keyWindowObserver: ObserverToken?
    private var visibilityObservers: [ObserverToken] = []
    private var activePane: PreferencesPane?
    private(set) var isWindowShown = false

    init(
        host: PreferencesHost,
        loginItem: LoginItemControlling,
        initialPane: PreferencesPane = .assistants,
        uninstall: @escaping @MainActor () -> Void = {}
    ) {
        let scenarios = previewScenarios
        panes = PreferencesPane.allCases.map { pane in
            (pane: pane, controller: pane.makeViewController(host: host, loginItem: loginItem, previewScenarios: scenarios, uninstall: uninstall))
        }
        selectedPane = initialPane

        let split = NSSplitViewController()
        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebar)
        sidebarItem.minimumThickness = PreferencesStyle.Metrics.sidebarMinimumWidth
        sidebarItem.maximumThickness = PreferencesStyle.Metrics.sidebarMaximumWidth
        sidebarItem.canCollapse = false
        let detailItem = NSSplitViewItem(viewController: detail)
        detailItem.minimumThickness = PreferencesStyle.Metrics.windowMinimumSize.width - PreferencesStyle.Metrics.sidebarMaximumWidth
        split.addSplitViewItem(sidebarItem)
        split.addSplitViewItem(detailItem)
        split.splitView.dividerStyle = .thin

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: PreferencesStyle.Metrics.windowSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = split
        window.setContentSize(PreferencesStyle.Metrics.windowSize)
        window.contentMinSize = PreferencesStyle.Metrics.windowMinimumSize
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.title = initialPane.title
        super.init(window: window)

        sidebar.onSelect = { [weak self] pane in
            self?.show(pane)
        }
        panes.forEach { entry in
            entry.controller.onPreferencesCommitted = { [weak self] _ in
                self?.reloadPanes()
            }
        }
        keyWindowObserver = ObserverToken(
            name: NSWindow.didBecomeKeyNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.reload()
            }
        }
        let visibilityChanges: [(Notification.Name, Bool)] = [
            (NSWindow.willCloseNotification, false),
            (NSWindow.didMiniaturizeNotification, false),
            (NSWindow.didDeminiaturizeNotification, true)
        ]
        visibilityObservers = visibilityChanges.map { name, shown in
            ObserverToken(name: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.updateActivity(windowShown: shown)
                }
            }
        }
        _ = sidebar.view
        sidebar.select(initialPane)
        show(initialPane)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func present(pane: PreferencesPane? = nil) {
        if let pane {
            select(pane: pane)
        }
        reload()
        window?.center()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(sidebar.tableView)
        AppActivation.bringToFront()
        updateActivity(windowShown: true)
    }

    func updateActivity(windowShown: Bool) {
        isWindowShown = windowShown
        syncActivePane()
    }

    var currentlyActivePane: PreferencesPane? {
        activePane
    }

    func select(pane: PreferencesPane) {
        sidebar.select(pane)
        show(pane)
    }

    func controller(for pane: PreferencesPane) -> PreferencesPaneViewController? {
        panes.first { $0.pane == pane }?.controller
    }

    var sidebarController: PreferencesSidebarViewController {
        sidebar
    }

    var detailController: PreferencesDetailViewController {
        detail
    }

    func reload() {
        panes.forEach { $0.controller.refreshFromSystem() }
        reloadPanes()
    }

    func reloadPanes() {
        panes.forEach { $0.controller.reloadContent() }
    }

    private func show(_ pane: PreferencesPane) {
        guard let controller = controller(for: pane) else {
            return
        }
        selectedPane = pane
        window?.title = pane.title
        detail.show(controller)
        controller.refreshFromSystem()
        controller.reloadContent()
        controller.paneDidAppear()
        syncActivePane()
    }

    private func syncActivePane() {
        let target = isWindowShown ? selectedPane : nil
        guard target != activePane else {
            return
        }
        if let previous = activePane {
            controller(for: previous)?.paneActivityDidChange(isActive: false)
        }
        activePane = target
        if let target {
            controller(for: target)?.paneActivityDidChange(isActive: true)
        }
    }
}
