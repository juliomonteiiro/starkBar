import AppKit

@MainActor
final class AdvancedPreferencesViewController: PreferencesPaneViewController {
    private static let portStatusDelay: TimeInterval = 0.8

    private let loginItem: LoginItemControlling
    private let uninstall: @MainActor () -> Void
    private let portStatusTask = DelayedTask()
    private var portRow: PreferencesRowView?
    private var loginRow: PreferencesRowView?
    private var transferRow: PreferencesRowView?
    private lazy var portField = PreferencesStyle.numberField(
        width: PreferencesStyle.Metrics.numberFieldWidth,
        accessibilityLabel: Strings.Advanced.port,
        target: self,
        action: #selector(applyPort)
    )
    private lazy var loginSwitch = PreferencesStyle.switchControl(
        accessibilityLabel: Strings.Advanced.openAtLogin,
        target: self,
        action: #selector(loginToggled(_:))
    )
    private lazy var loginSettingsButton = PreferencesStyle.button(
        Strings.Advanced.openLoginSettings,
        target: self,
        action: #selector(openLoginSettings)
    )
    private lazy var logLevelPopUp = PreferencesStyle.popUp(
        titles: LogLevel.allCases.map(Strings.Advanced.logLevelTitle(_:)),
        accessibilityLabel: Strings.Advanced.logLevel,
        target: self,
        action: #selector(logLevelChanged(_:))
    )

    init(
        host: PreferencesHost,
        loginItem: LoginItemControlling,
        previewScenarios: PreviewScenarioStore,
        uninstall: @escaping @MainActor () -> Void = {}
    ) {
        self.loginItem = loginItem
        self.uninstall = uninstall
        super.init(pane: .advanced, host: host, previewScenarios: previewScenarios)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func makeSections() -> [NSView] {
        let portRow = makePortRow()
        let loginRow = makeLoginRow()
        let transferRow = makeTransferRow()
        self.portRow = portRow
        self.loginRow = loginRow
        self.transferRow = transferRow
        return [
            PreferencesSectionView(
                header: Strings.Advanced.serverSection,
                rows: [portRow],
                footer: Strings.Advanced.serverFooter
            ),
            PreferencesSectionView(
                header: Strings.Advanced.sessionSection,
                rows: [.staleWorkTimeout, .inactivityTimeout].map(makeDurationRow)
            ),
            PreferencesSectionView(header: Strings.Advanced.loginSection, rows: [loginRow]),
            PreferencesSectionView(
                header: Strings.Advanced.loggingSection,
                rows: [PreferencesRowView(
                    title: Strings.Advanced.logLevel,
                    detail: Strings.Advanced.logLevelDetail,
                    trailing: logLevelPopUp
                )]
            ),
            PreferencesSectionView(
                header: Strings.Advanced.transferSection,
                rows: [transferRow],
                footer: Strings.Advanced.transferFooter
            ),
            PreferencesSectionView(header: Strings.Advanced.defaultsSection, rows: [makeRestoreAllRow()]),
            PreferencesSectionView(header: Strings.Uninstall.section, rows: [makeUninstallRow()])
        ]
    }

    override func reload() {
        guard let preferences = host?.currentPreferences else {
            return
        }
        reloadDurationControls(from: preferences)
        if portField.currentEditor() == nil {
            portField.stringValue = String(preferences.serverPort)
        }
        portRow?.setDetail(Strings.Advanced.portCurrent(
            preferences.serverPort,
            running: host?.isServerRunning ?? false
        ))
        if let index = LogLevel.allCases.firstIndex(of: preferences.logLevel) {
            logLevelPopUp.selectItem(at: index)
        }
        refreshLoginState()
    }

    override func refreshFromSystem() {
        refreshLoginState()
    }

    func exportSettings() {
        guard let url = host?.panels.chooseExportDestination(suggestedName: PreferencesTransfer.suggestedFileName) else {
            return
        }
        exportSettings(to: url)
    }

    func exportSettings(to url: URL) {
        guard let host else {
            return
        }
        do {
            try PreferencesTransfer.export(host.currentPreferences, to: url)
            transferRow?.setDetail(Strings.Advanced.exportDone(fileName: url.lastPathComponent))
        } catch {
            host.panels.inform(title: Strings.Advanced.exportFailure, message: error.localizedDescription)
        }
    }

    func importSettings() {
        guard let url = host?.panels.chooseImportSource() else {
            return
        }
        importSettings(from: url)
    }

    func importSettings(from url: URL) {
        guard let host else {
            return
        }
        let imported: StarkBarPreferences
        do {
            imported = try PreferencesTransfer.load(from: url)
        } catch {
            host.panels.inform(title: Strings.Advanced.importFailure, message: error.localizedDescription)
            return
        }
        let change = PreferencesTransfer.portChange(current: host.currentPreferences, imported: imported)
        guard host.confirm(
            title: Strings.Advanced.importConfirmTitle,
            message: Strings.Advanced.importConfirmMessage(portChange: change),
            action: Strings.Advanced.importConfirmAction
        ) else {
            return
        }
        commit { $0 = imported.keepingOnboarding(of: $0) }
        transferRow?.setDetail(Strings.Advanced.importDone(fileName: url.lastPathComponent))
    }

    private func makePortRow() -> PreferencesRowView {
        let controls = PreferencesStyle.controlStack([
            portField,
            PreferencesStyle.button(Strings.Advanced.applyPort, target: self, action: #selector(applyPort))
        ])
        return PreferencesRowView(title: Strings.Advanced.port, reservesDetail: true, trailing: controls)
    }

    private func makeLoginRow() -> PreferencesRowView {
        let controls = PreferencesStyle.controlStack([loginSettingsButton, loginSwitch], spacing: PreferencesStyle.Spacing.m)
        return PreferencesRowView(title: Strings.Advanced.openAtLogin, reservesDetail: true, trailing: controls)
    }

    private func makeTransferRow() -> PreferencesRowView {
        let controls = PreferencesStyle.controlStack([
            PreferencesStyle.button(Strings.Advanced.importButton, target: self, action: #selector(importTapped)),
            PreferencesStyle.button(Strings.Advanced.exportButton, target: self, action: #selector(exportTapped))
        ])
        return PreferencesRowView(
            title: Strings.Advanced.transferTitle,
            detail: Strings.Advanced.transferDetail,
            trailing: controls
        )
    }

    private func makeRestoreAllRow() -> PreferencesRowView {
        PreferencesRowView(
            title: Strings.Advanced.restoreDefaults,
            detail: Strings.Advanced.restoreDefaultsDetail,
            trailing: PreferencesStyle.button(Strings.Advanced.restoreAllButton, target: self, action: #selector(restoreAll))
        )
    }

    private func makeUninstallRow() -> PreferencesRowView {
        PreferencesRowView(
            title: Strings.Uninstall.rowTitle,
            detail: Strings.Uninstall.rowDetail,
            trailing: PreferencesStyle.button(Strings.Uninstall.button, target: self, action: #selector(uninstallTapped))
        )
    }

    private func showPortMessage(_ text: String, isError: Bool) {
        portRow?.setDetail(text, color: isError ? PreferencesStyle.Colors.dangerText : PreferencesStyle.Colors.secondaryText)
    }

    @objc private func applyPort() {
        guard let host else {
            return
        }
        let current = host.currentPreferences.serverPort
        guard let requested = StarkBarPreferences.validatedPort(from: portField.stringValue) else {
            showPortMessage(Strings.Advanced.portInvalid, isError: true)
            return
        }
        guard requested != current else {
            showPortMessage(Strings.Advanced.portUnchanged, isError: false)
            return
        }
        guard host.confirm(
            title: Strings.Advanced.portConfirmTitle,
            message: Strings.Advanced.portConfirmMessage(from: current, to: requested),
            action: Strings.Advanced.portConfirmAction
        ) else {
            portField.stringValue = String(current)
            return
        }

        commit { $0.serverPort = requested }
        portStatusTask.schedule(after: Self.portStatusDelay) { [weak self] in
            guard let self, let host = self.host else {
                return
            }
            self.showPortMessage(
                Strings.Advanced.portApplied(requested, running: host.isServerRunning),
                isError: !host.isServerRunning
            )
        }
    }

    @objc private func loginToggled(_ sender: NSSwitch) {
        var failure: String?
        do {
            try loginItem.setEnabled(sender.state == .on)
        } catch {
            failure = error.localizedDescription
        }
        refreshLoginState()
        if let failure {
            loginRow?.setDetail(Strings.Advanced.loginFailure(failure), color: PreferencesStyle.Colors.dangerText)
        }
    }

    @objc private func openLoginSettings() {
        loginItem.openSystemSettings()
    }

    @objc private func logLevelChanged(_ sender: NSPopUpButton) {
        guard LogLevel.allCases.indices.contains(sender.indexOfSelectedItem) else {
            return
        }
        let level = LogLevel.allCases[sender.indexOfSelectedItem]
        commit { $0.logLevel = level }
    }

    @objc private func uninstallTapped() {
        uninstall()
    }

    @objc private func exportTapped() {
        exportSettings()
    }

    @objc private func importTapped() {
        importSettings()
    }

    @objc private func restoreAll() {
        guard host?.confirm(
            title: Strings.Advanced.restoreConfirmTitle,
            message: Strings.Advanced.restoreConfirmMessage,
            action: Strings.Advanced.restoreConfirmAction
        ) == true else {
            return
        }
        commit { current in
            current.resetAll()
        }
    }

    private func refreshLoginState() {
        let status = loginItem.status
        loginSwitch.state = status == .enabled || status == .requiresApproval ? .on : .off
        loginSwitch.isEnabled = status != .unavailable
        loginSettingsButton.isHidden = status != .requiresApproval
        switch status {
        case .enabled:
            loginRow?.setDetail(Strings.Advanced.loginEnabled)
        case .requiresApproval:
            loginRow?.setDetail(Strings.Advanced.loginRequiresApproval)
        case .disabled:
            loginRow?.setDetail(Strings.Advanced.loginDisabled)
        case .unavailable:
            loginRow?.setDetail(Strings.Advanced.loginUnavailable, color: PreferencesStyle.Colors.warningText)
        }
    }
}
