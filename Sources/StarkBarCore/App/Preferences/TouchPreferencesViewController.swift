import AppKit

@MainActor
final class TouchPreferencesViewController: PreferencesPaneViewController {
    @MainActor
    final class AgentTapControls {
        let mascot: MascotKind
        let actionPopUp: NSPopUpButton
        let chooseButton: NSButton
        let defaultAppButton: NSButton
        let urlField: NSTextField
        let shortcutField: NSTextField
        let appIcon = NSImageView()
        var actionRow: PreferencesRowView?
        var appRow: PreferencesRowView?
        var urlRow: PreferencesRowView?
        var shortcutRow: PreferencesRowView?

        init(
            mascot: MascotKind,
            actionPopUp: NSPopUpButton,
            chooseButton: NSButton,
            defaultAppButton: NSButton,
            urlField: NSTextField,
            shortcutField: NSTextField
        ) {
            self.mascot = mascot
            self.actionPopUp = actionPopUp
            self.chooseButton = chooseButton
            self.defaultAppButton = defaultAppButton
            self.urlField = urlField
            self.shortcutField = shortcutField
        }
    }

    private lazy var launchSwitch = PreferencesStyle.switchControl(
        accessibilityLabel: Strings.Touch.launchTitle,
        target: self,
        action: #selector(launchToggled(_:))
    )
    private var controls: [MascotKind: AgentTapControls] = [:]
    private var cachedLookups: [MascotKind: (identifier: String, reference: ApplicationReference?)] = [:]

    convenience init(host: PreferencesHost, previewScenarios: PreviewScenarioStore) {
        self.init(pane: .touch, host: host, previewScenarios: previewScenarios)
    }

    override func makeSections() -> [NSView] {
        let launchRow = PreferencesRowView(title: Strings.Touch.launchTitle, detail: Strings.Touch.launchDetail, trailing: launchSwitch)
        let general = PreferencesSectionView(header: Strings.Touch.section, rows: [launchRow], footer: Strings.Touch.footer)
        return [general] + MascotKind.allCases.map(makeSection)
    }

    override func reload() {
        guard let preferences = host?.currentPreferences else {
            return
        }
        launchSwitch.state = preferences.tap.launchIfClosed ? .on : .off
        for (mascot, entry) in controls {
            reload(entry, agent: preferences[agent: mascot], preferences: preferences)
        }
    }

    override func refreshFromSystem() {
        cachedLookups = [:]
    }

    func controlsForTesting(_ mascot: MascotKind) -> AgentTapControls? {
        controls[mascot]
    }

    func selectApplication(at url: URL, for mascot: MascotKind = .jarvis) {
        guard let reference = ApplicationReference.read(from: url) else {
            host?.panels.inform(title: Strings.Touch.invalidAppTitle, message: Strings.Touch.invalidAppMessage)
            return
        }
        cachedLookups[mascot] = (reference.bundleIdentifier, reference)
        commit { $0[agent: mascot].focusBundleIdentifier = reference.bundleIdentifier }
    }

    private func makeSection(for mascot: MascotKind) -> NSView {
        let agentName = mascot.displayName
        let actionPopUp = PreferencesStyle.popUp(
            titles: TapAction.allCases.map(Strings.TapActions.name(_:)),
            accessibilityLabel: Strings.TapActions.rowTitle(agent: agentName),
            target: self,
            action: #selector(actionChanged(_:))
        )
        let chooseButton = PreferencesStyle.button(Strings.Touch.chooseButton, target: self, action: #selector(chooseApp(_:)))
        let defaultAppButton = PreferencesStyle.button(Strings.Touch.useDefaultButton, target: self, action: #selector(useDefaultApp(_:)))
        let urlField = PreferencesStyle.textField(
            placeholder: Strings.TapActions.urlPlaceholder,
            accessibilityLabel: "\(Strings.TapActions.urlTitle) de \(agentName)",
            target: self,
            action: #selector(urlEdited(_:))
        )
        let shortcutField = PreferencesStyle.textField(
            placeholder: Strings.TapActions.shortcutPlaceholder,
            accessibilityLabel: "\(Strings.TapActions.shortcutTitle) de \(agentName)",
            target: self,
            action: #selector(shortcutEdited(_:))
        )
        for control in [actionPopUp, chooseButton, defaultAppButton, urlField, shortcutField] as [NSControl] {
            control.identifier = NSUserInterfaceItemIdentifier(mascot.rawValue)
        }
        let entry = AgentTapControls(
            mascot: mascot,
            actionPopUp: actionPopUp,
            chooseButton: chooseButton,
            defaultAppButton: defaultAppButton,
            urlField: urlField,
            shortcutField: shortcutField
        )
        entry.appIcon.imageScaling = .scaleProportionallyUpOrDown
        entry.appIcon.translatesAutoresizingMaskIntoConstraints = false
        entry.appIcon.widthAnchor.constraint(equalToConstant: PreferencesStyle.Metrics.rowTileSide).isActive = true
        entry.appIcon.heightAnchor.constraint(equalToConstant: PreferencesStyle.Metrics.rowTileSide).isActive = true
        entry.appIcon.setAccessibilityElement(false)

        let actionRow = PreferencesRowView(title: Strings.Touch.actionTitle, detail: "", trailing: actionPopUp)
        let appRow = PreferencesRowView(
            title: Strings.Touch.appTitle,
            reservesDetail: true,
            leading: entry.appIcon,
            trailing: PreferencesStyle.controlStack([defaultAppButton, chooseButton])
        )
        let urlRow = PreferencesRowView(title: Strings.TapActions.urlTitle, trailing: urlField)
        let shortcutRow = PreferencesRowView(title: Strings.TapActions.shortcutTitle, trailing: shortcutField)
        entry.actionRow = actionRow
        entry.appRow = appRow
        entry.urlRow = urlRow
        entry.shortcutRow = shortcutRow
        controls[mascot] = entry
        return PreferencesSectionView(
            header: Strings.Assistants.sectionTitle(agent: agentName, source: AgentCatalog.productName(for: mascot.source)),
            rows: [actionRow, appRow, urlRow, shortcutRow]
        )
    }

    private func reload(_ entry: AgentTapControls, agent: AgentPreferences, preferences: StarkBarPreferences) {
        let mascot = entry.mascot
        if let index = TapAction.allCases.firstIndex(of: agent.tapAction) {
            entry.actionPopUp.selectItem(at: index)
        }
        entry.actionRow?.setDetail(actionDetail(for: agent))

        let bundleIdentifier = preferences.focusBundleIdentifier(for: mascot)
        let isDefault = agent.focusBundleIdentifier == nil
        let application = bundleIdentifier.flatMap { resolvedApplication(for: $0, mascot: mascot) }
        if let bundleIdentifier {
            let name = application?.name ?? Strings.Touch.appNotFound
            entry.appRow?.setDetail(Strings.TapActions.appDetail(name: name, bundleIdentifier: bundleIdentifier, isDefault: isDefault))
        } else {
            entry.appRow?.setDetail(Strings.TapActions.chooseAppNeeded)
        }
        entry.appIcon.image = application?.url.map { NSWorkspace.shared.icon(forFile: $0.path) }
            ?? Symbols.image(named: ["app.dashed", "app"], accessibilityDescription: nil)

        if entry.urlField.currentEditor() == nil {
            entry.urlField.stringValue = agent.tapURL ?? ""
        }
        if entry.shortcutField.currentEditor() == nil {
            entry.shortcutField.stringValue = agent.shortcutName ?? ""
        }

        let usesApp = agent.tapAction.needsFocusApp
        entry.defaultAppButton.isEnabled = usesApp && !isDefault
        entry.chooseButton.isEnabled = usesApp
        entry.appRow?.setEnabled(usesApp)
        entry.urlRow?.setEnabled(agent.tapAction == .openURL)
        entry.shortcutRow?.setEnabled(agent.tapAction == .runShortcut)
        if !usesApp {
            entry.defaultAppButton.isEnabled = false
        }
    }

    private func actionDetail(for agent: AgentPreferences) -> String {
        var parts = [Strings.TapActions.detail(agent.tapAction)]
        if agent.isPaused {
            parts.append(Strings.TapActions.pausedBadge)
        }
        if agent.isMuted {
            parts.append(Strings.TapActions.mutedBadge)
        }
        return parts.joined(separator: " · ")
    }

    private func resolvedApplication(for bundleIdentifier: String, mascot: MascotKind) -> ApplicationReference? {
        if let lookup = cachedLookups[mascot], lookup.identifier == bundleIdentifier {
            return lookup.reference
        }
        let found = host?.panels.application(forBundleIdentifier: bundleIdentifier)
        cachedLookups[mascot] = (bundleIdentifier, found)
        return found
    }

    private func mascot(from sender: NSControl) -> MascotKind? {
        sender.identifier.flatMap { MascotKind(rawValue: $0.rawValue) }
    }

    @objc private func chooseApp(_ sender: NSButton) {
        guard let mascot = mascot(from: sender), let url = host?.panels.chooseApplication() else {
            return
        }
        selectApplication(at: url, for: mascot)
    }

    @objc private func useDefaultApp(_ sender: NSButton) {
        guard let mascot = mascot(from: sender) else {
            return
        }
        cachedLookups[mascot] = nil
        commit { $0[agent: mascot].focusBundleIdentifier = nil }
    }

    @objc private func actionChanged(_ sender: NSPopUpButton) {
        guard let mascot = mascot(from: sender), TapAction.allCases.indices.contains(sender.indexOfSelectedItem) else {
            return
        }
        let action = TapAction.allCases[sender.indexOfSelectedItem]
        commit { $0[agent: mascot].tapAction = action }
    }

    @objc private func urlEdited(_ sender: NSTextField) {
        guard let mascot = mascot(from: sender) else {
            return
        }
        let text = sender.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty, PreferencesValidation.tapURL(from: text) == nil {
            host?.panels.inform(title: Strings.TapActions.invalidURLTitle, message: Strings.TapActions.invalidURLMessage)
            reloadContent()
            return
        }
        commit { $0[agent: mascot].tapURL = text.isEmpty ? nil : text }
    }

    @objc private func shortcutEdited(_ sender: NSTextField) {
        guard let mascot = mascot(from: sender) else {
            return
        }
        let text = sender.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty, !PreferencesValidation.isValidShortcutName(text) {
            host?.panels.inform(title: Strings.TapActions.invalidShortcutTitle, message: Strings.TapActions.invalidShortcutMessage)
            reloadContent()
            return
        }
        commit { $0[agent: mascot].shortcutName = text.isEmpty ? nil : text }
    }

    @objc private func launchToggled(_ sender: NSSwitch) {
        commit { $0.tap.launchIfClosed = sender.state == .on }
    }
}
