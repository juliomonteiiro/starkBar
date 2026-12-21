import AppKit

@MainActor
final class HooksPreferencesViewController: PreferencesPaneViewController {
    private final class TargetControls {
        let badge: StatusBadgeView
        let modeRow: PreferencesRowView
        let trustRow: PreferencesRowView
        let statusRow: PreferencesRowView
        let configurationRow: PreferencesRowView
        let forwarderRow: PreferencesRowView
        let previewButton: NSButton
        let uninstallButton: NSButton
        let installButton: NSButton

        init(
            badge: StatusBadgeView,
            modeRow: PreferencesRowView,
            trustRow: PreferencesRowView,
            statusRow: PreferencesRowView,
            configurationRow: PreferencesRowView,
            forwarderRow: PreferencesRowView,
            previewButton: NSButton,
            uninstallButton: NSButton,
            installButton: NSButton
        ) {
            self.badge = badge
            self.modeRow = modeRow
            self.trustRow = trustRow
            self.statusRow = statusRow
            self.configurationRow = configurationRow
            self.forwarderRow = forwarderRow
            self.previewButton = previewButton
            self.uninstallButton = uninstallButton
            self.installButton = installButton
        }
    }

    private var controls: [AgentSource: TargetControls] = [:]
    private let footerLabel = PreferencesStyle.footerLabel()
    private let resultLabel = PreferencesStyle.footerLabel()
    private var cachedStatuses: [AgentSource: HookTargetStatus]?
    private var cachedSummaries: [AgentSource: IntegrationSummary]?
    private var cachedKey: String?

    convenience init(host: PreferencesHost, previewScenarios: PreviewScenarioStore) {
        self.init(pane: .hooks, host: host, previewScenarios: previewScenarios)
    }

    override func makeSections() -> [NSView] {
        resultLabel.isHidden = true
        let sections = AgentCatalog.hookSources.map(makeSection)
        return sections + [resultLabel, footerLabel]
    }

    override func reload() {
        guard let host else {
            return
        }
        let (statuses, summaries) = currentStatuses(for: host)
        footerLabel.stringValue = Strings.Hooks.footer(backupPath: Self.abbreviated(host.hookActions.backupPath))
        for target in AgentCatalog.hookSources {
            guard let entry = controls[target], let status = statuses[target], let summary = summaries[target] else {
                continue
            }
            apply(status, summary: summary, to: entry)
        }
    }

    override func refreshFromSystem() {
        cachedStatuses = nil
        cachedSummaries = nil
        reloadContent()
    }

    override func paneDidAppear() {
        resultLabel.isHidden = true
    }

    func badge(for target: AgentSource) -> StatusBadgeView? {
        controls[target]?.badge
    }

    func summary(for target: AgentSource) -> IntegrationSummary? {
        cachedSummaries?[target]
    }

    func modeDetail(for target: AgentSource) -> String? {
        controls[target]?.modeRow.detailText
    }

    func isTrustNoticeVisible(for target: AgentSource) -> Bool {
        controls[target].map { !$0.trustRow.isHidden } ?? false
    }

    func buttons(for target: AgentSource) -> (preview: NSButton, uninstall: NSButton, install: NSButton)? {
        controls[target].map { ($0.previewButton, $0.uninstallButton, $0.installButton) }
    }

    func install(_ target: AgentSource) {
        guard let outcome = host?.hookActions.install(targets: [target]) else {
            return
        }
        show(outcome)
    }

    func uninstall(_ target: AgentSource) {
        guard let outcome = host?.hookActions.uninstall(targets: [target]) else {
            return
        }
        show(outcome)
    }

    func previewChanges(for target: AgentSource) {
        guard let host else {
            return
        }
        host.panels.inform(
            title: Strings.Hooks.previewTitle(for: target),
            message: host.hookActions.previewSummary(targets: [target])
        )
    }

    private func makeSection(for target: AgentSource) -> NSView {
        let name = Strings.Hooks.name(for: target)
        let badge = StatusBadgeView()
        let modeRow = PreferencesRowView(title: Strings.Integration.modeRowTitle, reservesDetail: true)
        let trustRow = PreferencesRowView(title: Strings.Integration.trustRowTitle, detail: Strings.Integration.trustDetail)
        trustRow.isHidden = true
        let statusRow = PreferencesRowView(
            title: Strings.Hooks.statusTitle,
            reservesDetail: true,
            leading: AgentBadgeView(tint: MascotPalette.satellite(for: target.mascot)),
            trailing: badge
        )
        let configurationRow = PreferencesRowView(title: Strings.Hooks.pathTitle, reservesDetail: true)
        let forwarderRow = PreferencesRowView(title: Strings.Hooks.forwarderTitle, reservesDetail: true)

        let preview = PreferencesStyle.button(Strings.Hooks.previewButton, target: self, action: #selector(previewTapped(_:)))
        let uninstall = PreferencesStyle.button(Strings.Hooks.uninstall, target: self, action: #selector(uninstallTapped(_:)))
        let install = PreferencesStyle.button(Strings.Hooks.install, target: self, action: #selector(installTapped(_:)))
        for (button, label) in [
            (preview, Strings.Hooks.previewLabel(agent: name)),
            (uninstall, Strings.Hooks.uninstallLabel(agent: name)),
            (install, Strings.Hooks.installLabel(agent: name))
        ] {
            button.identifier = NSUserInterfaceItemIdentifier(target.rawValue)
            button.setAccessibilityLabel(label)
        }
        let actionsRow = PreferencesRowView(
            title: Strings.Hooks.actionsTitle,
            detail: Strings.Hooks.actionsDetail(agent: name),
            trailing: PreferencesStyle.controlStack([preview, uninstall, install])
        )

        let entry = TargetControls(
            badge: badge,
            modeRow: modeRow,
            trustRow: trustRow,
            statusRow: statusRow,
            configurationRow: configurationRow,
            forwarderRow: forwarderRow,
            previewButton: preview,
            uninstallButton: uninstall,
            installButton: install
        )
        controls[target] = entry
        return PreferencesSectionView(header: name, rows: [modeRow, statusRow, trustRow, configurationRow, forwarderRow, actionsRow])
    }

    private func apply(_ status: HookTargetStatus, summary: IntegrationSummary, to entry: TargetControls) {
        guard status.isAvailable else {
            entry.badge.apply(level: .neutral, text: Strings.Agents.unavailable)
            entry.modeRow.setDetail(Strings.Agents.notApplicable)
            entry.trustRow.isHidden = true
            entry.statusRow.setDetail(Strings.Agents.unavailableDetail)
            entry.configurationRow.setDetail(Strings.Agents.notApplicable)
            entry.forwarderRow.setDetail(Strings.Agents.notApplicable)
            entry.uninstallButton.isEnabled = false
            entry.installButton.isEnabled = false
            entry.installButton.title = Strings.Hooks.install
            return
        }
        entry.modeRow.setDetail(Strings.Hooks.modeDetail(summary))
        entry.trustRow.isHidden = !summary.showsTrustNotice
        entry.installButton.isEnabled = summary.canInstall
        entry.badge.apply(level: summary.level, text: summary.badge)
        let warns = summary.level == .attention || summary.level == .error
        entry.statusRow.setDetail(
            summary.detail,
            color: warns ? PreferencesStyle.Colors.warningText : PreferencesStyle.Colors.secondaryText
        )
        entry.configurationRow.setDetail(summary.configurationPath.isEmpty ? Strings.Agents.notApplicable : Self.abbreviated(summary.configurationPath))
        entry.forwarderRow.setDetail(Strings.Hooks.forwarderDetail(for: status))
        entry.uninstallButton.isEnabled = summary.canRemove
        entry.installButton.title = summary.installActionNeedsReinstall ? Strings.Hooks.reinstall : Strings.Hooks.install
    }

    private func currentStatuses(
        for host: PreferencesHost
    ) -> ([AgentSource: HookTargetStatus], [AgentSource: IntegrationSummary]) {
        let preferences = host.currentPreferences
        let modes = AgentCatalog.hookSources.map { "\($0.rawValue)=\(preferences[agent: $0.mascot].integrationMode.rawValue)" }
        let key = "\(preferences.serverPort)|" + modes.joined(separator: ",")
        if let cachedStatuses, let cachedSummaries, cachedKey == key {
            return (cachedStatuses, cachedSummaries)
        }
        let manager = host.hookActions.manager
        let statuses = Dictionary(uniqueKeysWithValues: AgentCatalog.hookSources.map { ($0, manager.status(for: $0)) })
        let summaries = Dictionary(uniqueKeysWithValues: AgentCatalog.hookSources.map {
            ($0, manager.integrationSummary(for: $0, mode: preferences[agent: $0.mascot].integrationMode))
        })
        cachedStatuses = statuses
        cachedSummaries = summaries
        cachedKey = key
        return (statuses, summaries)
    }

    private func show(_ outcome: HookActionsPresenter.Outcome) {
        resultLabel.stringValue = outcome.summary
        resultLabel.textColor = outcome.isError ? PreferencesStyle.Colors.dangerText : PreferencesStyle.Colors.secondaryText
        resultLabel.isHidden = false
        refreshFromSystem()
    }

    private func target(from sender: NSButton) -> AgentSource? {
        sender.identifier.flatMap { AgentSource(rawValue: $0.rawValue) }
    }

    @objc private func previewTapped(_ sender: NSButton) {
        target(from: sender).map(previewChanges(for:))
    }

    @objc private func installTapped(_ sender: NSButton) {
        target(from: sender).map(install(_:))
    }

    @objc private func uninstallTapped(_ sender: NSButton) {
        target(from: sender).map(uninstall(_:))
    }

    private static func abbreviated(_ path: String) -> String {
        (path as NSString).abbreviatingWithTildeInPath
    }
}
