import AppKit

@MainActor
final class OnboardingViewController: NSViewController {
    enum Layout {
        static let width: CGFloat = 700
    }

    private final class HookControls {
        let row: PreferencesRowView
        let badge: StatusBadgeView
        let button: NSButton
        let enabledSwitch: NSSwitch
        let modePopUp: NSPopUpButton
        var modes: [IntegrationMode] = []

        init(row: PreferencesRowView, badge: StatusBadgeView, button: NSButton, enabledSwitch: NSSwitch, modePopUp: NSPopUpButton) {
            self.row = row
            self.badge = badge
            self.button = button
            self.enabledSwitch = enabledSwitch
            self.modePopUp = modePopUp
        }
    }

    let viewModel: OnboardingViewModel
    var onContentHeightChange: ((CGFloat) -> Void)?
    private var lastContentHeight: CGFloat = 0
    private let scrollView = NSScrollView()
    private let document = PreferencesDocumentView()

    private let touchBarBadge = StatusBadgeView()
    private var touchBarRow: PreferencesRowView?
    private var surfaceRow: PreferencesRowView?
    private var surfacePopUp: NSPopUpButton?
    private var hookControls: [AgentSource: HookControls] = [:]
    private let hooksFooter = PreferencesStyle.footerLabel(Strings.Onboarding.hooksFooter)
    private let hooksResult = PreferencesStyle.footerLabel()
    private let demoBadge = StatusBadgeView()
    private var demoRow: PreferencesRowView?
    private let demoButton: NSButton
    private let loginSwitch: NSSwitch
    private let loginSettingsButton: NSButton
    private var loginRow: PreferencesRowView?
    private let progressLabel = PreferencesStyle.detailLabel()
    private let finishButton: NSButton

    init(viewModel: OnboardingViewModel) {
        self.viewModel = viewModel
        demoButton = NSButton()
        loginSwitch = NSSwitch()
        loginSettingsButton = NSButton()
        finishButton = NSButton()
        super.init(nibName: nil, bundle: nil)
        title = Strings.Onboarding.windowTitle
        viewModel.onChange = { [weak self] in
            self?.reload()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var touchBarStatusBadge: StatusBadgeView {
        touchBarBadge
    }

    func hookBadge(for target: AgentSource) -> StatusBadgeView? {
        hookControls[target]?.badge
    }

    func hookInstallButton(for target: AgentSource) -> NSButton? {
        hookControls[target]?.button
    }

    var surfaceSelector: NSPopUpButton? {
        surfacePopUp
    }

    var surfaceDetailText: String {
        surfaceRow?.detailText ?? ""
    }

    func agentSwitch(for source: AgentSource) -> NSSwitch? {
        hookControls[source]?.enabledSwitch
    }

    func agentModePopUp(for source: AgentSource) -> NSPopUpButton? {
        hookControls[source]?.modePopUp
    }

    var demoStatusBadge: StatusBadgeView {
        demoBadge
    }

    var demoActionButton: NSButton {
        demoButton
    }

    var loginToggle: NSSwitch {
        loginSwitch
    }

    var concludeButton: NSButton {
        finishButton
    }

    var progressText: String {
        progressLabel.stringValue
    }

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: Layout.width, height: 600))
        view = root

        let header = makeHeader()
        let stack = NSStackView(views: [header, makeTouchBarSection(), makeHooksSection(), makeTestSection(), makeFooter()])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = PreferencesStyle.Metrics.sectionSpacing
        stack.setCustomSpacing(PreferencesStyle.Spacing.l, after: header)
        stack.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(stack)

        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.scrollerStyle = .overlay
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        document.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = document
        root.addSubview(scrollView)

        let inset = PreferencesStyle.Metrics.contentInset
        let clip = scrollView.contentView
        NSLayoutConstraint.activate([
            root.widthAnchor.constraint(equalToConstant: Layout.width),
            scrollView.topAnchor.constraint(equalTo: root.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            document.topAnchor.constraint(equalTo: clip.topAnchor),
            document.leadingAnchor.constraint(equalTo: clip.leadingAnchor),
            document.trailingAnchor.constraint(equalTo: clip.trailingAnchor),
            stack.topAnchor.constraint(equalTo: document.topAnchor, constant: inset),
            stack.bottomAnchor.constraint(equalTo: document.bottomAnchor, constant: -inset),
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: inset),
            stack.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -inset)
        ])
        for arranged in stack.arrangedSubviews {
            arranged.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        reload()
    }

    var preferredContentHeight: CGFloat {
        document.layoutSubtreeIfNeeded()
        return document.fittingSize.height
    }

    var isScrollable: Bool {
        view.layoutSubtreeIfNeeded()
        return document.frame.height > scrollView.contentView.bounds.height + 0.5
    }

    func reload() {
        guard isViewLoaded else {
            return
        }
        let touchBar = viewModel.touchBarStep
        touchBarBadge.apply(level: touchBar.level, text: touchBar.badge)
        touchBarRow?.setDetail(touchBar.detail)
        applySurface()

        let agents = Dictionary(uniqueKeysWithValues: viewModel.agentRows.map { ($0.source, $0) })
        for row in viewModel.hookRows {
            guard let controls = hookControls[row.target] else {
                continue
            }
            let agent = agents[row.target]
            controls.badge.apply(level: row.level, text: row.badge)
            controls.button.title = row.installTitle
            controls.button.isEnabled = row.isAvailable && agent?.isEnabled != false
            controls.row.toolTip = row.detail
            if let agent {
                controls.enabledSwitch.state = agent.isEnabled ? .on : .off
                controls.modePopUp.isEnabled = agent.isAvailable && agent.isEnabled
                controls.modePopUp.selectItem(at: controls.modes.firstIndex(of: agent.mode) ?? 0)
            }
        }
        applyHooksFeedback()

        let demo = viewModel.demoStep
        demoBadge.apply(level: demo.level, text: demo.badge)
        demoRow?.setDetail(demo.detail)
        demoButton.title = viewModel.demoButtonTitle

        loginSwitch.state = viewModel.loginIsOn ? .on : .off
        loginSwitch.isEnabled = viewModel.loginStatus != .unavailable
        loginSettingsButton.isHidden = viewModel.loginStatus != .requiresApproval
        let loginHasProblem = viewModel.loginStatus == .unavailable || viewModel.loginDetail != Strings.Onboarding.loginOptional
        loginRow?.setDetail(
            viewModel.loginDetail,
            color: loginHasProblem ? PreferencesStyle.Colors.warningText : PreferencesStyle.Colors.secondaryText
        )

        progressLabel.stringValue = viewModel.progressText
        notifyHeightIfNeeded()
    }

    private func applySurface() {
        guard let popUp = surfacePopUp else {
            return
        }
        popUp.selectItem(at: viewModel.surfaceOptions.firstIndex(of: viewModel.selectedSurface) ?? 0)
        surfaceRow?.setDetail(viewModel.surfaceDetail)
    }

    private func notifyHeightIfNeeded() {
        let height = preferredContentHeight
        guard abs(height - lastContentHeight) > 0.5 else {
            return
        }
        lastContentHeight = height
        onContentHeightChange?(height)
    }

    private func applyHooksFeedback() {
        let lines = [viewModel.serverIssue, viewModel.agentsNote, viewModel.agentFeedback?.text, viewModel.hookFeedback?.text].compactMap { $0 }
        hooksResult.stringValue = lines.joined(separator: "\n")
        hooksResult.isHidden = lines.isEmpty
        let failed = viewModel.serverIssue != nil || viewModel.hookFeedback?.isError == true || viewModel.agentFeedback?.isError == true
        hooksResult.textColor = failed ? PreferencesStyle.Colors.dangerText : PreferencesStyle.Colors.secondaryText
    }

    private func makeHeader() -> NSView {
        let tile = SymbolTileView(
            symbols: ["sparkles"],
            tint: .systemPurple,
            side: PreferencesStyle.Metrics.headerTileSide
        )
        let title = NSTextField(labelWithString: Strings.Onboarding.title)
        title.font = PreferencesStyle.Typography.paneTitle
        title.textColor = PreferencesStyle.Colors.text
        title.setAccessibilityRole(.staticText)
        let subtitle = PreferencesStyle.detailLabel(Strings.Onboarding.subtitle)
        subtitle.font = PreferencesStyle.Typography.paneSubtitle
        let text = NSStackView(views: [title, subtitle])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = PreferencesStyle.Spacing.xxs
        let header = NSStackView(views: [tile, text])
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = PreferencesStyle.Spacing.m
        return header
    }

    private func makeTouchBarSection() -> NSView {
        let row = PreferencesRowView(
            title: Strings.Onboarding.touchBarRowTitle,
            detail: "",
            reservesDetail: true,
            leading: SymbolTileView(symbols: ["rectangle.dock", "rectangle"], tint: .systemTeal, side: PreferencesStyle.Metrics.rowTileSide),
            trailing: touchBarBadge
        )
        touchBarRow = row
        let popUp = PreferencesStyle.popUp(
            titles: viewModel.surfaceOptions.map(Strings.Presentation.surfaceName(_:)),
            accessibilityLabel: Strings.Onboarding.surfaceAccessibility,
            target: self,
            action: #selector(surfaceChanged(_:))
        )
        surfacePopUp = popUp
        let selection = PreferencesRowView(
            title: Strings.Onboarding.surfaceRowTitle,
            detail: "",
            reservesDetail: true,
            leading: SymbolTileView(symbols: ["display", "rectangle"], tint: .systemIndigo, side: PreferencesStyle.Metrics.rowTileSide),
            trailing: popUp
        )
        surfaceRow = selection
        return PreferencesSectionView(header: Strings.Onboarding.touchBarHeader, rows: [row, selection])
    }

    private func makeHooksSection() -> NSView {
        var rows: [NSView] = []
        for target in AgentCatalog.installableSources {
            let name = Strings.Hooks.name(for: target)
            let badge = StatusBadgeView()
            let button = PreferencesStyle.button(Strings.Onboarding.install, target: self, action: #selector(installTapped(_:)))
            button.identifier = NSUserInterfaceItemIdentifier(target.rawValue)
            button.setAccessibilityLabel(Strings.Onboarding.installAccessibility(agent: name))
            let enabledSwitch = PreferencesStyle.switchControl(
                accessibilityLabel: Strings.Onboarding.agentEnableLabel + ": " + name,
                target: self,
                action: #selector(agentToggled(_:))
            )
            enabledSwitch.identifier = NSUserInterfaceItemIdentifier(target.rawValue)
            let supported = AgentCatalog.adapter(for: target).supportedModes
            let modes = viewModel.agentRows.first { $0.source == target }?.modes ?? IntegrationMode.allCases
            let popUp = PreferencesStyle.popUp(
                titles: modes.map { Strings.IntegrationModes.menuTitle($0, isSupported: supported.contains($0)) },
                accessibilityLabel: Strings.Onboarding.agentModeAccessibility(agent: name),
                target: self,
                action: #selector(agentModeChanged(_:))
            )
            popUp.identifier = NSUserInterfaceItemIdentifier(target.rawValue)
            popUp.widthAnchor.constraint(equalToConstant: 170).isActive = true
            let row = PreferencesRowView(
                title: name,
                leading: AgentBadgeView(tint: MascotPalette.satellite(for: target.mascot)),
                trailing: PreferencesStyle.controlStack([enabledSwitch, popUp, badge, button])
            )
            let controls = HookControls(row: row, badge: badge, button: button, enabledSwitch: enabledSwitch, modePopUp: popUp)
            controls.modes = modes
            hookControls[target] = controls
            rows.append(row)
        }
        hooksResult.isHidden = true
        var views: [NSView] = [PreferencesSectionView(header: Strings.Onboarding.hooksHeader, rows: rows), hooksResult, hooksFooter]
        let pending = AgentCatalog.hookSources.filter { !AgentCatalog.installableSourceSet.contains($0) }
        if !pending.isEmpty {
            views.append(PreferencesStyle.footerLabel(Strings.Agents.comingSoon(names: Strings.Hooks.names(for: Set(pending)))))
        }
        let section = NSStackView(views: views)
        section.orientation = .vertical
        section.alignment = .leading
        section.spacing = PreferencesStyle.Spacing.xs
        for arranged in section.arrangedSubviews {
            arranged.widthAnchor.constraint(equalTo: section.widthAnchor).isActive = true
        }
        return section
    }

    private func makeTestSection() -> NSView {
        demoButton.title = Strings.Onboarding.demoButton
        demoButton.bezelStyle = .rounded
        demoButton.target = self
        demoButton.action = #selector(demoTapped)
        demoButton.setAccessibilityLabel(Strings.Onboarding.demoAccessibility)
        let demo = PreferencesRowView(
            title: Strings.Onboarding.demoTitle,
            detail: "",
            reservesDetail: true,
            leading: SymbolTileView(symbols: ["play.fill", "play"], tint: .systemOrange, side: PreferencesStyle.Metrics.rowTileSide),
            trailing: PreferencesStyle.controlStack([demoBadge, demoButton])
        )
        demoRow = demo

        loginSwitch.target = self
        loginSwitch.action = #selector(loginToggled(_:))
        loginSwitch.setAccessibilityLabel(Strings.Onboarding.loginTitle)
        loginSettingsButton.title = Strings.Advanced.openLoginSettings
        loginSettingsButton.bezelStyle = .rounded
        loginSettingsButton.target = self
        loginSettingsButton.action = #selector(openLoginSettings)
        let login = PreferencesRowView(
            title: Strings.Onboarding.loginTitle,
            detail: Strings.Onboarding.loginOptional,
            reservesDetail: true,
            leading: SymbolTileView(symbols: ["power"], tint: .systemGray, side: PreferencesStyle.Metrics.rowTileSide),
            trailing: PreferencesStyle.controlStack([loginSettingsButton, loginSwitch])
        )
        loginRow = login
        return PreferencesSectionView(header: Strings.Onboarding.testHeader, rows: [demo, login])
    }

    private func makeFooter() -> NSView {
        finishButton.title = Strings.Onboarding.finish
        finishButton.bezelStyle = .rounded
        finishButton.keyEquivalent = "\r"
        finishButton.target = self
        finishButton.action = #selector(finishTapped)
        finishButton.setAccessibilityLabel(Strings.Onboarding.finishAccessibility)

        let hint = PreferencesStyle.footerLabel(Strings.Onboarding.reopenHint)
        let left = NSStackView(views: [progressLabel, hint])
        left.orientation = .vertical
        left.alignment = .leading
        left.spacing = PreferencesStyle.Spacing.xxs
        let footer = NSStackView(views: [left, finishButton])
        footer.orientation = .horizontal
        footer.alignment = .centerY
        footer.distribution = .fill
        footer.spacing = PreferencesStyle.Spacing.l
        finishButton.setContentHuggingPriority(.required, for: .horizontal)
        return footer
    }

    @objc private func installTapped(_ sender: NSButton) {
        guard let target = sender.identifier.flatMap({ AgentSource(rawValue: $0.rawValue) }) else {
            return
        }
        viewModel.installHooks(for: target)
    }

    @objc private func surfaceChanged(_ sender: NSPopUpButton) {
        let options = viewModel.surfaceOptions
        guard options.indices.contains(sender.indexOfSelectedItem) else {
            return
        }
        viewModel.setSurface(options[sender.indexOfSelectedItem])
    }

    @objc private func agentToggled(_ sender: NSSwitch) {
        guard let source = sender.identifier.flatMap({ AgentSource(rawValue: $0.rawValue) }) else {
            return
        }
        viewModel.setAgent(source, enabled: sender.state == .on)
    }

    @objc private func agentModeChanged(_ sender: NSPopUpButton) {
        guard let source = sender.identifier.flatMap({ AgentSource(rawValue: $0.rawValue) }),
              let modes = hookControls[source]?.modes, modes.indices.contains(sender.indexOfSelectedItem) else {
            return
        }
        viewModel.setMode(modes[sender.indexOfSelectedItem], for: source)
    }

    @objc private func demoTapped() {
        viewModel.runDemo()
    }

    @objc private func loginToggled(_ sender: NSSwitch) {
        viewModel.setLoginEnabled(sender.state == .on)
    }

    @objc private func openLoginSettings() {
        viewModel.openLoginSettings()
    }

    @objc private func finishTapped() {
        view.window?.performClose(nil)
    }
}
