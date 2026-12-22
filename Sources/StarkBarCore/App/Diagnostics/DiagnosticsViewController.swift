import AppKit

struct DiagnosticsContent: Equatable {
    var report: String
    var viewModel: DiagnosticsViewModel
    var lanes: [AgentLane]
    var names: AgentNames = .standard
    var preferences: StarkBarPreferences = .standard
    var events: [RecentEvent] = []
    var timeZone: TimeZone = .current

    var activity: String {
        DiagnosticsFormat.activitySummary(lanes: lanes, names: names)
    }
}

@MainActor
protocol DiagnosticWindowDelegate: AnyObject {
    func diagnosticWindowDidRequestCopyReport()
    func diagnosticWindowDidRequestSaveReport()
    func diagnosticWindowDidRequestShowOnTouchBar()
    func diagnosticWindowDidRequestHookPreview()
    func diagnosticWindowDidRequestHookReinstall()
    func diagnosticWindowDidRequestRefresh()
    func diagnosticWindowDidRequestSimulation(_ state: AssistantState, mascot: MascotKind?)
}

@MainActor
final class DiagnosticsViewController: NSViewController {
    weak var actionDelegate: DiagnosticWindowDelegate?

    let headerView = DiagnosticsHeaderView()
    let gridView = DiagnosticsGridView()
    let eventsView = DiagnosticsEventsView()
    let simulatorView = DiagnosticsSimulatorView()
    let scrollView = NSScrollView()
    private(set) var actionBar: DiagnosticsActionBar!
    private(set) var cardViews: [DiagnosticsViewModel.Card.ID: DiagnosticsCardView] = [:]
    private(set) var simulatorCard: DiagnosticsCardView!
    private(set) var eventsCard: DiagnosticsCardView!
    private(set) var reportText = ""
    private var shownContent: DiagnosticsContent?

    override func loadView() {
        let root = DiagnosticsBackgroundView(frame: NSRect(origin: .zero, size: DiagnosticsStyle.Metrics.windowSize))
        view = root

        actionBar = DiagnosticsActionBar(target: self)
        let inset = DiagnosticsStyle.Metrics.contentInset

        buildCards()
        let document = makeDocument()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.setAccessibilityLabel(Strings.Diagnostics.contentLabel)
        scrollView.documentView = document
        let clip = scrollView.contentView
        NSLayoutConstraint.activate([
            document.topAnchor.constraint(equalTo: clip.topAnchor),
            document.leadingAnchor.constraint(equalTo: clip.leadingAnchor),
            document.trailingAnchor.constraint(equalTo: clip.trailingAnchor)
        ])

        [headerView, scrollView, actionBar].forEach(root.addSubview)
        NSLayoutConstraint.activate([
            headerView.topAnchor.constraint(equalTo: root.topAnchor, constant: PreferencesStyle.Spacing.m),
            headerView.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: inset),
            headerView.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -inset),

            scrollView.topAnchor.constraint(equalTo: headerView.bottomAnchor, constant: PreferencesStyle.Spacing.s),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: actionBar.topAnchor),

            actionBar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            actionBar.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            actionBar.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        ])
        simulatorView.onSimulate = { [weak self] state, mascot in
            self?.actionDelegate?.diagnosticWindowDidRequestSimulation(state, mascot: mascot)
        }
    }

    func apply(_ content: DiagnosticsContent) {
        _ = view
        guard content != shownContent else {
            return
        }
        shownContent = content
        reportText = content.report
        actionBar.setReportActionsEnabled(!content.report.isEmpty)
        headerView.apply(content)
        for card in content.viewModel.cards {
            cardViews[card.id]?.apply(card)
        }
        simulatorView.apply(names: content.names)
        eventsView.apply(events: content.events, names: content.names, timeZone: content.timeZone)
    }

    func applyEvents(_ events: [RecentEvent], names: AgentNames) {
        _ = view
        shownContent?.events = events
        eventsView.apply(events: events, names: names)
    }

    func showFeedback(_ text: String) {
        _ = view
        actionBar.showFeedback(text)
    }

    private func buildCards() {
        let definitions: [(DiagnosticsViewModel.Card.ID, String, [String], NSColor)] = [
            (.touchBar, Strings.Diagnostics.touchBarSection, ["touchbar", "rectangle.3.group"], .systemTeal),
            (.server, Strings.Diagnostics.serverSection, ["server.rack", "network"], .systemBlue),
            (.hooks, Strings.Diagnostics.hooksSection, ["link"], .systemGreen),
            (.environment, Strings.Diagnostics.environmentSection, ["desktopcomputer", "macbook"], .systemGray),
            (.stats, Strings.Stats.Diagnostics.card, ["chart.bar.xaxis", "gauge.with.dots.needle.67percent"], .systemIndigo),
            (.sessions, Strings.Diagnostics.sessionsCard, ["person.2", "person.crop.circle"], .systemPurple)
        ]
        for (id, title, symbols, tint) in definitions {
            cardViews[id] = DiagnosticsCardView(title: title, symbols: symbols, tint: tint)
        }
        simulatorCard = DiagnosticsCardView(
            title: Strings.Diagnostics.simulatorCard, symbols: ["play.circle", "play.fill"], tint: .systemOrange, body: simulatorView
        )
        eventsCard = DiagnosticsCardView(
            title: Strings.Diagnostics.eventsCard, symbols: ["list.bullet.rectangle", "list.bullet"], tint: .systemIndigo,
            accessory: eventsView.filterPopUp, body: eventsView
        )
        let ordered: [NSView] = DiagnosticsViewModel.Card.ID.allCases.compactMap { cardViews[$0] } + [simulatorCard]
        gridView.setItems(ordered)
    }

    private func makeDocument() -> NSView {
        let document = PreferencesDocumentView()
        let stack = NSStackView(views: [gridView, eventsCard])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = PreferencesStyle.Spacing.m
        stack.translatesAutoresizingMaskIntoConstraints = false
        document.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(stack)
        let inset = DiagnosticsStyle.Metrics.contentInset
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: document.topAnchor, constant: PreferencesStyle.Spacing.s),
            stack.bottomAnchor.constraint(equalTo: document.bottomAnchor, constant: -inset),
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: inset),
            stack.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -inset),
            gridView.widthAnchor.constraint(equalTo: stack.widthAnchor),
            eventsCard.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
        return document
    }

    @objc func copyReport() {
        actionDelegate?.diagnosticWindowDidRequestCopyReport()
    }

    @objc func saveReport() {
        actionDelegate?.diagnosticWindowDidRequestSaveReport()
    }

    @objc func showOnTouchBar() {
        actionDelegate?.diagnosticWindowDidRequestShowOnTouchBar()
    }

    @objc func previewHooks() {
        actionDelegate?.diagnosticWindowDidRequestHookPreview()
    }

    @objc func reinstallHooks() {
        actionDelegate?.diagnosticWindowDidRequestHookReinstall()
    }

    @objc func refresh() {
        actionDelegate?.diagnosticWindowDidRequestRefresh()
    }
}
