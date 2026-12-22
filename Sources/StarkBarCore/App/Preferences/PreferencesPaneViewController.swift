import AppKit

@MainActor
final class PreferencesDocumentView: NSView {
    override var isFlipped: Bool {
        true
    }
}

@MainActor
final class PreferencesPaneHeaderView: NSStackView {
    let titleLabel: NSTextField
    let subtitleLabel: NSTextField

    init(pane: PreferencesPane) {
        titleLabel = NSTextField(labelWithString: pane.title)
        titleLabel.font = PreferencesStyle.Typography.paneTitle
        titleLabel.textColor = PreferencesStyle.Colors.text
        titleLabel.setAccessibilityRole(.staticText)
        subtitleLabel = PreferencesStyle.detailLabel(pane.subtitle)
        subtitleLabel.font = PreferencesStyle.Typography.paneSubtitle
        super.init(frame: .zero)
        orientation = .horizontal
        alignment = .centerY
        spacing = PreferencesStyle.Spacing.m

        let tile = SymbolTileView(symbols: pane.symbolNames, tint: pane.tint, side: PreferencesStyle.Metrics.headerTileSide)
        let text = NSStackView(views: [titleLabel, subtitleLabel])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = PreferencesStyle.Spacing.xxs
        addArrangedSubview(tile)
        addArrangedSubview(text)
        text.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor).isActive = true
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}

@MainActor
class PreferencesPaneViewController: NSViewController {
    let pane: PreferencesPane
    let previewScenarios: PreviewScenarioStore
    weak var host: PreferencesHost?
    var onPreferencesCommitted: ((PreferencesPaneViewController) -> Void)?
    private(set) var previewStrip: HologramPreviewStrip?
    private(set) var headerView: PreferencesPaneHeaderView?
    private(set) var restoreButton: NSButton?

    private let contentStack = NSStackView()
    private var durationControls: [DurationControl] = []

    init(pane: PreferencesPane, host: PreferencesHost, previewScenarios: PreviewScenarioStore) {
        self.pane = pane
        self.host = host
        self.previewScenarios = previewScenarios
        super.init(nibName: nil, bundle: nil)
        title = pane.title
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var showsPreview: Bool {
        false
    }

    func makeSections() -> [NSView] {
        []
    }

    func reload() {
    }

    func refreshFromSystem() {
    }

    func paneDidAppear() {
    }

    func paneActivityDidChange(isActive: Bool) {
    }

    override func loadView() {
        let root = PreferencesDocumentView(frame: NSRect(x: 0, y: 0, width: PreferencesStyle.Metrics.contentMaximumWidth, height: 400))
        view = root

        contentStack.orientation = .vertical
        contentStack.alignment = .leading
        contentStack.spacing = PreferencesStyle.Metrics.sectionSpacing
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        let header = PreferencesPaneHeaderView(pane: pane)
        headerView = header
        add(header)
        contentStack.setCustomSpacing(PreferencesStyle.Spacing.l, after: header)
        if showsPreview {
            let strip = HologramPreviewStrip(scenarios: previewScenarios)
            previewStrip = strip
            add(strip)
        }
        makeSections().forEach(add)
        if pane.canRestore {
            add(makeRestoreRow())
        }
        root.addSubview(contentStack)

        let inset = PreferencesStyle.Metrics.contentInset
        let fillWidth = contentStack.widthAnchor.constraint(equalTo: root.widthAnchor, constant: -inset * 2)
        fillWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            contentStack.topAnchor.constraint(equalTo: root.topAnchor, constant: inset),
            contentStack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -inset),
            contentStack.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            contentStack.widthAnchor.constraint(lessThanOrEqualToConstant: PreferencesStyle.Metrics.contentMaximumWidth),
            contentStack.leadingAnchor.constraint(greaterThanOrEqualTo: root.leadingAnchor, constant: inset),
            fillWidth
        ])
        reloadContent()
    }

    func reloadContent() {
        guard isViewLoaded, let host else {
            return
        }
        let preferences = host.currentPreferences
        previewStrip?.apply(preferences)
        restoreButton?.isEnabled = !pane.isAtDefaults(preferences)
        reload()
    }

    func commit(_ change: (inout StarkBarPreferences) -> Void) {
        guard let host else {
            return
        }
        var preferences = host.currentPreferences
        change(&preferences)
        host.preferencesWindow(didChange: preferences.sanitized())
        if let onPreferencesCommitted {
            onPreferencesCommitted(self)
        } else {
            reloadContent()
        }
    }

    func makeDurationRow(_ field: PreferenceDurationField) -> PreferencesRowView {
        let control = DurationControl(field: field)
        control.onChange = { [weak self] field, value in
            self?.commit { field.apply(value, to: &$0) }
        }
        durationControls.append(control)
        return PreferencesRowView(title: field.title, detail: field.detail, trailing: control)
    }

    func reloadDurationControls(from preferences: StarkBarPreferences) {
        durationControls.forEach { $0.update(from: preferences) }
    }

    @objc func restoreSection() {
        guard host?.confirm(
            title: Strings.Panes.restoreConfirmTitle,
            message: Strings.Panes.restoreConfirmMessage(for: pane),
            action: Strings.Panes.restoreConfirmAction
        ) == true else {
            return
        }
        commit { [pane] in pane.restore(&$0) }
    }

    private func add(_ view: NSView) {
        contentStack.addArrangedSubview(view)
        view.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
    }

    private func makeRestoreRow() -> NSView {
        let button = PreferencesStyle.button(Strings.Panes.restoreButton, target: self, action: #selector(restoreSection))
        button.setAccessibilityLabel(Strings.Panes.restoreAccessibilityLabel(for: pane))
        restoreButton = button
        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false
        button.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(button)
        NSLayoutConstraint.activate([
            button.topAnchor.constraint(equalTo: container.topAnchor),
            button.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            button.trailingAnchor.constraint(equalTo: container.trailingAnchor)
        ])
        return container
    }
}
