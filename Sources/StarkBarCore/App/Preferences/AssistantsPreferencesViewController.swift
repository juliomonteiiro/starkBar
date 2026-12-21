import AppKit

@MainActor
final class AssistantsPreferencesViewController: PreferencesPaneViewController {
    private struct Warning {
        let keyPath: WritableKeyPath<AgentPreferences, Bool>
        let title: String
        let detail: String
    }

    private static let warnings: [Warning] = [
        Warning(keyPath: \.glitchOnFailure, title: Strings.Assistants.glitchTitle, detail: Strings.Assistants.glitchDetail),
        Warning(keyPath: \.urgencyEscalation, title: Strings.Assistants.urgencyTitle, detail: Strings.Assistants.urgencyDetail),
        Warning(keyPath: \.subagentSatellites, title: Strings.Assistants.satellitesTitle, detail: Strings.Assistants.satellitesDetail)
    ]

    private final class AgentControls {
        let enabledSwitch: NSSwitch
        let nameField: NSTextField
        let accent: AccentColorControl
        let badge: AgentBadgeView
        var warningSwitches: [(keyPath: WritableKeyPath<AgentPreferences, Bool>, control: NSSwitch)] = []
        var modePopUp: NSPopUpButton?
        var modeRow: PreferencesRowView?
        let stateBadge: StatusBadgeView
        var stateRow: PreferencesRowView?
        var actionPopUp: NSPopUpButton?
        var chooseAppButton: NSButton?
        var defaultAppButton: NSButton?
        var appRow: PreferencesRowView?

        init(enabledSwitch: NSSwitch, nameField: NSTextField, accent: AccentColorControl, badge: AgentBadgeView, stateBadge: StatusBadgeView) {
            self.enabledSwitch = enabledSwitch
            self.nameField = nameField
            self.accent = accent
            self.badge = badge
            self.stateBadge = stateBadge
        }
    }

    private var controls: [MascotKind: AgentControls] = [:]
    private var visibleModes: [MascotKind: [IntegrationMode]] = [:]
    private var applicationNames: [String: String?] = [:]
    private let allHiddenLabel = PreferencesStyle.footerLabel(Strings.Assistants.allHidden)
    private let resultLabel = PreferencesStyle.footerLabel()

    convenience init(host: PreferencesHost, previewScenarios: PreviewScenarioStore) {
        self.init(pane: .assistants, host: host, previewScenarios: previewScenarios)
    }

    override var showsPreview: Bool {
        true
    }

    override func makeSections() -> [NSView] {
        allHiddenLabel.textColor = PreferencesStyle.Colors.warningText
        allHiddenLabel.isHidden = true
        resultLabel.isHidden = true
        return [allHiddenLabel, resultLabel] + MascotKind.allCases.map(makeSection)
    }

    override func reload() {
        guard let preferences = host?.currentPreferences else {
            return
        }
        for (mascot, entry) in controls {
            let agent = preferences[agent: mascot]
            let defaultColor = MascotPalette.satellite(for: mascot)
            let tint = agent.accentColor.map(PreviewAgentCell.color(for:)) ?? defaultColor
            entry.enabledSwitch.state = preferences.isEnabled(mascot) ? .on : .off
            if entry.nameField.currentEditor() == nil {
                entry.nameField.stringValue = agent.displayName ?? ""
            }
            entry.accent.update(accent: agent.accentColor, defaultColor: defaultColor)
            entry.badge.apply(tint: tint)
            for warning in entry.warningSwitches {
                warning.control.state = agent[keyPath: warning.keyPath] ? .on : .off
            }
            reloadIntegration(entry, mascot: mascot, agent: agent, preferences: preferences)
        }
        allHiddenLabel.isHidden = !preferences.enabledMascots.isEmpty
    }

    private func reloadIntegration(_ entry: AgentControls, mascot: MascotKind, agent: AgentPreferences, preferences: StarkBarPreferences) {
        if let modePopUp = entry.modePopUp, let modes = visibleModes[mascot] {
            let current = modes.firstIndex(of: agent.integrationMode) ?? 0
            modePopUp.selectItem(at: current)
        }
        if let manager = host?.hookActions.manager {
            let summary = manager.integrationSummary(for: mascot.source, mode: agent.integrationMode)
            entry.stateBadge.apply(level: summary.level, text: summary.badge)
            entry.modeRow?.setDetail(Strings.IntegrationModes.detail(for: agent.integrationMode))
            let detail = [summary.detail, summary.trustNotice, summary.limitationNotice].compactMap { $0 }.joined(separator: "\n")
            let warns = summary.level == .attention || summary.level == .error
            entry.stateRow?.setDetail(detail, color: warns ? PreferencesStyle.Colors.warningText : PreferencesStyle.Colors.secondaryText)
        }
        if let actionPopUp = entry.actionPopUp, let index = TapAction.allCases.firstIndex(of: agent.tapAction) {
            actionPopUp.selectItem(at: index)
        }
        let bundleIdentifier = preferences.focusBundleIdentifier(for: mascot)
        let isDefault = agent.focusBundleIdentifier == nil
        if let bundleIdentifier {
            let name = resolvedApplicationName(for: bundleIdentifier) ?? Strings.Touch.appNotFound
            entry.appRow?.setDetail(Strings.TapActions.appDetail(name: name, bundleIdentifier: bundleIdentifier, isDefault: isDefault))
        } else {
            entry.appRow?.setDetail(Strings.TapActions.chooseAppNeeded)
        }
        entry.defaultAppButton?.isEnabled = !isDefault
    }

    private func resolvedApplicationName(for bundleIdentifier: String) -> String? {
        if let cached = applicationNames[bundleIdentifier] {
            return cached
        }
        let name = host?.panels.application(forBundleIdentifier: bundleIdentifier)?.name
        applicationNames[bundleIdentifier] = name
        return name
    }

    override func refreshFromSystem() {
        applicationNames = [:]
    }

    override func paneDidAppear() {
        resultLabel.isHidden = true
    }

    func modePopUpForTesting(_ mascot: MascotKind) -> NSPopUpButton? {
        controls[mascot]?.modePopUp
    }

    func integrationBadgeForTesting(_ mascot: MascotKind) -> StatusBadgeView? {
        controls[mascot]?.stateBadge
    }

    func integrationDetailForTesting(_ mascot: MascotKind) -> String? {
        controls[mascot]?.stateRow?.detailText
    }

    var resultTextForTesting: String? {
        resultLabel.isHidden ? nil : resultLabel.stringValue
    }

    func controlsForTesting(_ mascot: MascotKind) -> (enabled: NSSwitch, name: NSTextField, accent: AccentColorControl)? {
        controls[mascot].map { ($0.enabledSwitch, $0.nameField, $0.accent) }
    }

    private func makeSection(for mascot: MascotKind) -> NSView {
        let agentName = mascot.displayName
        let badge = AgentBadgeView(tint: MascotPalette.satellite(for: mascot))

        let enabledSwitch = PreferencesStyle.switchControl(
            accessibilityLabel: Strings.Assistants.enableLabel(agent: agentName),
            target: self,
            action: #selector(enabledToggled(_:))
        )
        enabledSwitch.identifier = NSUserInterfaceItemIdentifier(mascot.rawValue)

        let nameField = PreferencesStyle.textField(
            placeholder: agentName,
            accessibilityLabel: Strings.Assistants.nameLabel(agent: agentName),
            target: self,
            action: #selector(nameEdited(_:))
        )
        nameField.identifier = NSUserInterfaceItemIdentifier(mascot.rawValue)

        let accent = AccentColorControl(agentName: agentName)
        accent.onChange = { [weak self] color in
            self?.commit { $0[agent: mascot].accentColor = color }
        }

        let entry = AgentControls(enabledSwitch: enabledSwitch, nameField: nameField, accent: accent, badge: badge, stateBadge: StatusBadgeView())
        controls[mascot] = entry

        var rows: [NSView] = [
            PreferencesRowView(
                title: Strings.Assistants.enableTitle,
                detail: AgentCatalog.productName(for: mascot.source),
                leading: badge,
                trailing: enabledSwitch
            ),
            PreferencesRowView(title: Strings.Assistants.nameTitle, detail: Strings.Assistants.nameDetail, trailing: nameField),
            PreferencesRowView(title: Strings.Assistants.accentTitle, detail: Strings.Assistants.accentDetail, trailing: accent)
        ]
        rows.append(contentsOf: makeIntegrationRows(for: mascot, entry: entry))
        for warning in Self.warnings {
            let toggle = PreferencesStyle.switchControl(
                accessibilityLabel: Strings.Assistants.warningLabel(warning.title, agent: agentName),
                target: self,
                action: #selector(warningToggled(_:))
            )
            toggle.identifier = NSUserInterfaceItemIdentifier(mascot.rawValue)
            toggle.tag = Self.warnings.firstIndex { $0.title == warning.title } ?? 0
            entry.warningSwitches.append((warning.keyPath, toggle))
            rows.append(PreferencesRowView(title: warning.title, detail: warning.detail, trailing: toggle))
        }
        return PreferencesSectionView(header: Strings.Assistants.sectionTitle(agent: agentName, source: AgentCatalog.productName(for: mascot.source)), rows: rows)
    }

    private func makeIntegrationRows(for mascot: MascotKind, entry: AgentControls) -> [NSView] {
        let agentName = mascot.displayName
        let preferred = AgentCatalog.adapter(for: mascot.source).supportedModes
        let stored = host?.currentPreferences[agent: mascot].integrationMode
        let modes = IntegrationMode.allCases.filter { preferred.contains($0) || $0 == stored || $0 == .ideExtension }
        visibleModes[mascot] = modes
        let modePopUp = PreferencesStyle.popUp(
            titles: modes.map { Strings.IntegrationModes.menuTitle($0, isSupported: preferred.contains($0)) },
            accessibilityLabel: "\(Strings.IntegrationModes.title) de \(agentName)",
            target: self,
            action: #selector(modeChanged(_:))
        )
        let actionPopUp = PreferencesStyle.popUp(
            titles: TapAction.allCases.map(Strings.TapActions.name(_:)),
            accessibilityLabel: Strings.TapActions.rowTitle(agent: agentName),
            target: self,
            action: #selector(tapActionChanged(_:))
        )
        let chooseButton = PreferencesStyle.button(Strings.Touch.chooseButton, target: self, action: #selector(chooseApp(_:)))
        let defaultButton = PreferencesStyle.button(Strings.Touch.useDefaultButton, target: self, action: #selector(useDefaultApp(_:)))
        for control in [modePopUp, actionPopUp, chooseButton, defaultButton] as [NSControl] {
            control.identifier = NSUserInterfaceItemIdentifier(mascot.rawValue)
        }
        let appRow = PreferencesRowView(
            title: Strings.Touch.appTitle,
            reservesDetail: true,
            trailing: PreferencesStyle.controlStack([defaultButton, chooseButton])
        )
        entry.modePopUp = modePopUp
        entry.actionPopUp = actionPopUp
        entry.chooseAppButton = chooseButton
        entry.defaultAppButton = defaultButton
        entry.appRow = appRow
        let modeRow = PreferencesRowView(
            title: Strings.IntegrationModes.title,
            detail: Strings.IntegrationModes.detail(for: stored ?? .standard),
            reservesDetail: true,
            trailing: modePopUp
        )
        let stateRow = PreferencesRowView(
            title: Strings.IntegrationModes.stateTitle,
            detail: "",
            reservesDetail: true,
            trailing: entry.stateBadge
        )
        entry.modeRow = modeRow
        entry.stateRow = stateRow
        return [
            modeRow,
            stateRow,
            PreferencesRowView(title: Strings.Touch.actionTitle, detail: Strings.Touch.actionDetail, trailing: actionPopUp),
            appRow
        ]
    }

    private func mascot(from sender: NSControl) -> MascotKind? {
        sender.identifier.flatMap { MascotKind(rawValue: $0.rawValue) }
    }

    @objc private func enabledToggled(_ sender: NSSwitch) {
        guard let mascot = mascot(from: sender) else {
            return
        }
        commit { $0.setEnabled(mascot, sender.state == .on) }
    }

    @objc private func nameEdited(_ sender: NSTextField) {
        guard let mascot = mascot(from: sender) else {
            return
        }
        let text = sender.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        commit { $0[agent: mascot].displayName = text.isEmpty ? nil : text }
    }

    @objc private func warningToggled(_ sender: NSSwitch) {
        guard let mascot = mascot(from: sender), Self.warnings.indices.contains(sender.tag) else {
            return
        }
        let keyPath = Self.warnings[sender.tag].keyPath
        commit { $0[agent: mascot][keyPath: keyPath] = sender.state == .on }
    }

    @objc private func modeChanged(_ sender: NSPopUpButton) {
        guard let mascot = mascot(from: sender), let modes = visibleModes[mascot], modes.indices.contains(sender.indexOfSelectedItem) else {
            return
        }
        applyModeChange(modes[sender.indexOfSelectedItem], for: mascot)
    }

    func applyModeChange(_ mode: IntegrationMode, for mascot: MascotKind) {
        guard let host else {
            return
        }
        guard mode != host.currentPreferences[agent: mascot].integrationMode else {
            reloadContent()
            return
        }
        guard let change = host.hookActions.changeMode(to: mode, for: mascot.source) else {
            reloadContent()
            return
        }
        resultLabel.stringValue = change.outcome.summary
        resultLabel.textColor = change.outcome.isError ? PreferencesStyle.Colors.dangerText : PreferencesStyle.Colors.secondaryText
        resultLabel.isHidden = false
        if change.outcome.isError || !change.applied {
            host.panels.inform(title: change.outcome.title, message: change.outcome.message)
        }
        guard change.applied else {
            reloadContent()
            return
        }
        commit { $0[agent: mascot].integrationMode = mode }
    }

    @objc private func tapActionChanged(_ sender: NSPopUpButton) {
        guard let mascot = mascot(from: sender), TapAction.allCases.indices.contains(sender.indexOfSelectedItem) else {
            return
        }
        let action = TapAction.allCases[sender.indexOfSelectedItem]
        commit { $0[agent: mascot].tapAction = action }
    }

    @objc private func chooseApp(_ sender: NSButton) {
        guard let mascot = mascot(from: sender), let url = host?.panels.chooseApplication() else {
            return
        }
        selectApplication(at: url, for: mascot)
    }

    func selectApplication(at url: URL, for mascot: MascotKind) {
        guard let reference = ApplicationReference.read(from: url) else {
            host?.panels.inform(title: Strings.Touch.invalidAppTitle, message: Strings.Touch.invalidAppMessage)
            return
        }
        applicationNames[reference.bundleIdentifier] = reference.name
        commit { $0[agent: mascot].focusBundleIdentifier = reference.bundleIdentifier }
    }

    @objc private func useDefaultApp(_ sender: NSButton) {
        guard let mascot = mascot(from: sender) else {
            return
        }
        commit { $0[agent: mascot].focusBundleIdentifier = nil }
    }
}
