import AppKit
import XCTest
@testable import StarkBarCore

@MainActor
final class PreferencesPanesTests: XCTestCase {
    override func setUpWithError() throws {
        try GraphicalSession.require()
    }

    private func makeWindow(_ delegate: PreferencesTestDelegate) -> PreferencesWindowController {
        let controller = PreferencesWindowController(host: delegate, loginItem: FakeLoginItem())
        PreferencesPane.allCases.forEach { _ = controller.controller(for: $0)?.view }
        return controller
    }

    private func pane<T: PreferencesPaneViewController>(_ type: T.Type, _ pane: PreferencesPane, in window: PreferencesWindowController) throws -> T {
        try XCTUnwrap(window.controller(for: pane) as? T)
    }

    private func send(_ control: NSControl) {
        control.sendAction(control.action, to: control.target)
    }

    private func customized() -> StarkBarPreferences {
        var preferences = StarkBarPreferences()
        preferences.setEnabled(.ultron, false)
        preferences[agent: .jarvis].displayName = "Friday"
        preferences.appearance.hologramScale = 0.7
        preferences.appearance.agentOrder = [.ultron, .jarvis]
        preferences.completedFeedbackSeconds = 9
        preferences.forcesReducedMotion = true
        preferences.touchBar.recoverySeconds = 12
        preferences.touchBar.showsIdleAgents = true
        preferences[agent: .jarvis].tapAction = .focusApp
        preferences[agent: .jarvis].focusBundleIdentifier = "com.apple.Notes"
        preferences.tap.launchIfClosed = false
        preferences.bar.limit = 2
        preferences.presentation.hudSize = .large
        preferences.inactivityTimeoutSeconds = 3_000
        preferences.logLevel = .warning
        preferences.serverPort = 54_321
        return preferences
    }

    func testRestoringEachPaneResetsOnlyItsOwnSettings() throws {
        let base = customized().sanitized()
        let defaults = StarkBarPreferences.standard

        let expectations: [(PreferencesPane, (StarkBarPreferences) -> Bool, (StarkBarPreferences) -> Bool)] = [
            (.assistants, { $0.isEnabled(.ultron) && $0[agent: .jarvis].displayName == nil }, { $0.appearance == base.appearance && $0[agent: .jarvis].tapAction == .focusApp }),
            (.appearance, { $0.appearance == defaults.appearance }, { $0.isEnabled(.ultron) == false }),
            (
                .behavior,
                { $0.completedFeedbackSeconds == defaults.completedFeedbackSeconds && !$0.forcesReducedMotion && $0.touchBar == defaults.touchBar && $0.bar == defaults.bar && $0.presentation == defaults.presentation },
                { $0.tap == base.tap && $0.serverPort == base.serverPort }
            ),
            (
                .touch,
                { $0.tap == defaults.tap && $0[agent: .jarvis].tapAction == .none },
                { $0.touchBar == base.touchBar && $0.completedFeedbackSeconds == base.completedFeedbackSeconds }
            ),
            (
                .advanced,
                { $0.serverPort == defaults.serverPort && $0.logLevel == defaults.logLevel && $0.inactivityTimeoutSeconds == defaults.inactivityTimeoutSeconds },
                { $0.tap == base.tap && $0.appearance == base.appearance }
            )
        ]

        for (pane, resetsOwn, keepsOthers) in expectations {
            let delegate = PreferencesTestDelegate(preferences: base)
            let window = makeWindow(delegate)
            let controller = try XCTUnwrap(window.controller(for: pane))
            let restore = try XCTUnwrap(controller.restoreButton, "\(pane)")
            XCTAssertTrue(restore.isEnabled, "\(pane)")
            restore.performClick(nil)

            XCTAssertTrue(resetsOwn(delegate.currentPreferences), "\(pane) restaura o que é seu")
            XCTAssertTrue(keepsOthers(delegate.currentPreferences), "\(pane) preserva o resto")
            XCTAssertEqual(delegate.confirmationTitles, [Strings.Panes.restoreConfirmTitle], "\(pane)")
            XCTAssertFalse(restore.isEnabled, "\(pane) já está nos padrões")
        }
    }

    func testCancellingTheRestoreConfirmationChangesNothing() throws {
        let delegate = PreferencesTestDelegate(preferences: customized())
        delegate.confirmationAnswer = false
        let window = makeWindow(delegate)
        try XCTUnwrap(window.controller(for: .appearance)?.restoreButton).performClick(nil)
        XCTAssertEqual(delegate.currentPreferences, customized())
        XCTAssertTrue(delegate.saved.isEmpty)
    }

    func testRestoreButtonIsDisabledWhenThePaneIsAlreadyAtTheDefaults() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate)
        for pane in PreferencesPane.allCases where pane.canRestore {
            XCTAssertEqual(window.controller(for: pane)?.restoreButton?.isEnabled, false, "\(pane)")
        }
    }

    func testPaneRestoreMatchesTheModelSectionsWithoutLosingTheNeighbour() {
        var preferences = customized()
        PreferencesPane.touch.restore(&preferences)
        XCTAssertEqual(preferences.touchBar, customized().touchBar)
        XCTAssertEqual(preferences.tap, .init())
        XCTAssertEqual(preferences[agent: .jarvis].tapAction, .none)
        PreferencesPane.behavior.restore(&preferences)
        XCTAssertEqual(preferences.touchBar, .init())
        PreferencesPane.hooks.restore(&preferences)
        XCTAssertEqual(preferences.serverPort, customized().serverPort)
    }

    func testAgentOrderButtonsReorderThePreferencesAndThePreview() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate)
        let appearance = try pane(AppearancePreferencesViewController.self, .appearance, in: window)
        let assistants = try pane(AssistantsPreferencesViewController.self, .assistants, in: window)
        let extra = MascotKind.introducedInSchemaVersion4
        let last = MascotKind.allCases.count - 1
        XCTAssertEqual(delegate.currentPreferences.orderedMascots, [.jarvis, .ultron] + extra)
        XCTAssertEqual(appearance.orderButtons(at: 0)?.up.isEnabled, false)
        XCTAssertEqual(appearance.orderButtons(at: last)?.down.isEnabled, false)

        let down = try XCTUnwrap(appearance.orderButtons(at: 0)?.down)
        send(down)

        XCTAssertEqual(delegate.currentPreferences.orderedMascots, [.ultron, .jarvis] + extra)
        XCTAssertEqual(appearance.previewStrip?.displayedOrder, [.ultron, .jarvis] + extra)
        XCTAssertEqual(assistants.previewStrip?.displayedOrder, [.ultron, .jarvis] + extra)
        XCTAssertEqual(appearance.orderButtons(at: 0)?.down.isEnabled, true)
        XCTAssertEqual(appearance.orderButtons(at: 0)?.up.isEnabled, false)

        send(try XCTUnwrap(appearance.orderButtons(at: 1)?.up))
        XCTAssertEqual(delegate.currentPreferences.orderedMascots, [.jarvis, .ultron] + extra)
    }

    func testMovingBeyondTheEdgesIsIgnored() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate)
        let appearance = try pane(AppearancePreferencesViewController.self, .appearance, in: window)
        appearance.moveAgent(at: 0, by: -1)
        appearance.moveAgent(at: MascotKind.allCases.count - 1, by: 1)
        XCTAssertEqual(delegate.currentPreferences.orderedMascots, MascotKind.allCases)
    }

    func testAssistantControlsWriteTheModelAndTheLivePreviewFollows() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate)
        let assistants = try pane(AssistantsPreferencesViewController.self, .assistants, in: window)
        let controls = try XCTUnwrap(assistants.controlsForTesting(.jarvis))
        let strip = try XCTUnwrap(assistants.previewStrip)

        controls.name.stringValue = "  Friday "
        send(controls.name)
        XCTAssertEqual(delegate.currentPreferences[agent: .jarvis].displayName, "Friday")
        XCTAssertEqual(strip.cells[.jarvis]?.displayedName, "Friday")

        controls.name.stringValue = ""
        send(controls.name)
        XCTAssertNil(delegate.currentPreferences[agent: .jarvis].displayName)
        XCTAssertEqual(strip.cells[.jarvis]?.displayedName, MascotKind.jarvis.displayName)

        controls.enabled.state = .off
        send(controls.enabled)
        XCTAssertFalse(delegate.currentPreferences.isEnabled(.jarvis))
        XCTAssertEqual(strip.cells[.jarvis]?.captionText, Strings.Preview.disabled)

        let color = AccentColor(red: 10, green: 200, blue: 30)
        controls.accent.onChange?(color)
        XCTAssertEqual(delegate.currentPreferences[agent: .jarvis].accentColor, color)
        controls.accent.onChange?(nil)
        XCTAssertNil(delegate.currentPreferences[agent: .jarvis].accentColor)
    }

    func testPreviewScenarioIsSharedBetweenPanes() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate)
        let assistants = try pane(AssistantsPreferencesViewController.self, .assistants, in: window)
        let appearance = try pane(AppearancePreferencesViewController.self, .appearance, in: window)
        let first = try XCTUnwrap(assistants.previewStrip)
        let second = try XCTUnwrap(appearance.previewStrip)

        first.select(.error)
        XCTAssertEqual(second.selectedScenario, .error)
        XCTAssertEqual(second.cells[.ultron]?.captionText, PreviewScenario.error.title)
        XCTAssertEqual(first.cells[.jarvis]?.captionText, PreviewScenario.error.title)
    }

    func testPreviewScaleFollowsTheAppearanceSettingImmediately() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate)
        let appearance = try pane(AppearancePreferencesViewController.self, .appearance, in: window)
        let cell = try XCTUnwrap(appearance.previewStrip?.cells[.jarvis])
        let before = cell.hologramSide
        appearance.commit { $0.appearance.hologramScale = 0.6 }
        XCTAssertLessThan(cell.hologramSide, before)
    }

    func testTouchPaneChoosesAnAppBundleForTheTappedAgentOnly() throws {
        var preferences = StarkBarPreferences()
        preferences[agent: .ultron].tapAction = .focusApp
        let delegate = PreferencesTestDelegate(preferences: preferences)
        let window = makeWindow(delegate)
        let touch = try pane(TouchPreferencesViewController.self, .touch, in: window)
        let bundle = try makeAppBundle(identifier: "com.example.Notas", name: "Notas Legais")

        delegate.fakePanels.applicationURL = bundle
        let choose = try XCTUnwrap(touch.controlsForTesting(.ultron)?.chooseButton)
        XCTAssertTrue(choose.isEnabled)
        choose.performClick(nil)

        XCTAssertEqual(delegate.fakePanels.applicationPanelOpened, 1)
        XCTAssertEqual(delegate.currentPreferences[agent: .ultron].focusBundleIdentifier, "com.example.Notas")
        XCTAssertNil(delegate.currentPreferences[agent: .jarvis].focusBundleIdentifier)
        XCTAssertTrue(delegate.fakePanels.informed.isEmpty)
    }

    func testTouchPaneActionPopUpWritesThePerAgentAction() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate)
        let touch = try pane(TouchPreferencesViewController.self, .touch, in: window)
        let popUp = try XCTUnwrap(touch.controlsForTesting(.edith)?.actionPopUp)
        let index = try XCTUnwrap(TapAction.allCases.firstIndex(of: .copyStatus))
        popUp.selectItem(at: index)
        send(popUp)
        XCTAssertEqual(delegate.currentPreferences[agent: .edith].tapAction, .copyStatus)
        XCTAssertEqual(delegate.currentPreferences[agent: .jarvis].tapAction, .none)
    }

    func testTouchPaneRejectsInvalidURLAndShortcutNames() throws {
        var preferences = StarkBarPreferences()
        preferences[agent: .jarvis].tapAction = .openURL
        let delegate = PreferencesTestDelegate(preferences: preferences)
        let window = makeWindow(delegate)
        let touch = try pane(TouchPreferencesViewController.self, .touch, in: window)
        let controls = try XCTUnwrap(touch.controlsForTesting(.jarvis))

        controls.urlField.stringValue = "javascript:alert(1)"
        send(controls.urlField)
        controls.shortcutField.stringValue = "-rf"
        send(controls.shortcutField)
        XCTAssertNil(delegate.currentPreferences[agent: .jarvis].tapURL)
        XCTAssertNil(delegate.currentPreferences[agent: .jarvis].shortcutName)
        XCTAssertEqual(delegate.fakePanels.informed.count, 2)

        controls.urlField.stringValue = "https://exemplo.com/x"
        send(controls.urlField)
        controls.shortcutField.stringValue = "Meu atalho"
        send(controls.shortcutField)
        XCTAssertEqual(delegate.currentPreferences[agent: .jarvis].tapURL, "https://exemplo.com/x")
        XCTAssertEqual(delegate.currentPreferences[agent: .jarvis].shortcutName, "Meu atalho")
    }

    func testTouchPaneRejectsAnythingThatIsNotAnAppBundle() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate)
        let touch = try pane(TouchPreferencesViewController.self, .touch, in: window)
        let folder = try makeDirectory(named: "Pasta.app")

        touch.selectApplication(at: folder, for: .jarvis)
        touch.selectApplication(at: folder.deletingLastPathComponent().appendingPathComponent("nada.txt"), for: .jarvis)

        XCTAssertNil(delegate.currentPreferences[agent: .jarvis].focusBundleIdentifier)
        XCTAssertEqual(delegate.fakePanels.informed.count, 2)
    }

    func testCancellingTheAppPanelChangesNothing() throws {
        var preferences = StarkBarPreferences()
        preferences[agent: .jarvis].tapAction = .focusApp
        let delegate = PreferencesTestDelegate(preferences: preferences)
        let window = makeWindow(delegate)
        let touch = try pane(TouchPreferencesViewController.self, .touch, in: window)
        delegate.fakePanels.applicationURL = nil
        try XCTUnwrap(touch.controlsForTesting(.jarvis)?.chooseButton).performClick(nil)
        XCTAssertTrue(delegate.saved.isEmpty)
    }

    func testUseDefaultAppRestoresTheAgentDefault() throws {
        var preferences = StarkBarPreferences()
        preferences[agent: .ultron].tapAction = .focusApp
        preferences[agent: .ultron].focusBundleIdentifier = "com.apple.Notes"
        let delegate = PreferencesTestDelegate(preferences: preferences)
        let window = makeWindow(delegate)
        let touch = try pane(TouchPreferencesViewController.self, .touch, in: window)
        try XCTUnwrap(touch.controlsForTesting(.ultron)?.defaultAppButton).performClick(nil)
        XCTAssertNil(delegate.currentPreferences[agent: .ultron].focusBundleIdentifier)
        XCTAssertEqual(delegate.currentPreferences.focusBundleIdentifier(for: .ultron), AgentPreferences.DefaultApps.cursor)
    }

    func testAssistantsPaneChoosesTheFocusAppPerAgent() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate)
        let assistants = try pane(AssistantsPreferencesViewController.self, .assistants, in: window)
        let bundle = try makeAppBundle(identifier: "com.example.Editor", name: "Editor")
        assistants.selectApplication(at: bundle, for: .friday)
        XCTAssertEqual(delegate.currentPreferences[agent: .friday].focusBundleIdentifier, "com.example.Editor")
        XCTAssertNil(delegate.currentPreferences[agent: .jarvis].focusBundleIdentifier)
    }

    func testBehaviorPaneWritesBarPriorityEffectsAndSurface() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate)
        let behavior = try pane(BehaviorPreferencesViewController.self, .behavior, in: window)

        let mode = try XCTUnwrap(behavior.popUpForTesting("mode"))
        mode.selectItem(at: BarMode.allCases.firstIndex(of: .limitar) ?? 0)
        send(mode)
        let limit = try XCTUnwrap(behavior.popUpForTesting("limit"))
        limit.selectItem(at: 2)
        send(limit)
        let criterion = try XCTUnwrap(behavior.popUpForTesting("criterion"))
        criterion.selectItem(at: BarCriterion.allCases.firstIndex(of: .ordemFixa) ?? 0)
        send(criterion)
        let surface = try XCTUnwrap(behavior.popUpForTesting("surface"))
        surface.selectItem(at: PresentationSurface.allCases.firstIndex(of: .barraDeMenus) ?? 0)
        send(surface)
        send(try XCTUnwrap(behavior.pinnedSwitchForTesting(.edith)).togglingOn())
        behavior.effectsControlForTesting.onChange?(0.35)

        let saved = delegate.currentPreferences
        XCTAssertEqual(saved.bar.mode, .limitar)
        XCTAssertEqual(saved.bar.limit, 3)
        XCTAssertEqual(saved.bar.criterion, .ordemFixa)
        XCTAssertEqual(saved.bar.pinned, [.edith])
        XCTAssertEqual(saved.bar.effectsIntensityPercent, 35)
        XCTAssertEqual(saved.presentation.surface, .barraDeMenus)
    }

    func testApplicationReferenceReadsOnlyValidBundles() throws {
        let bundle = try makeAppBundle(identifier: "com.example.Leitor", name: "Leitor")
        let reference = try XCTUnwrap(ApplicationReference.read(from: bundle))
        XCTAssertEqual(reference.bundleIdentifier, "com.example.Leitor")
        XCTAssertEqual(reference.name, "Leitor")
        XCTAssertNil(ApplicationReference.read(from: try makeDirectory(named: "Vazio.app")))
        XCTAssertNil(ApplicationReference.read(from: try makeDirectory(named: "Outro")))
        let invalid = try makeAppBundle(identifier: "com bad id", name: "Ruim")
        XCTAssertNil(ApplicationReference.read(from: invalid))
    }

    func testHooksPaneShowsStatusAndInstallsOneAgentAtATime() throws {
        let home = try TempHome.make(for: self)
        let delegate = PreferencesTestDelegate(home: home)
        let window = makeWindow(delegate)
        let hooks = try pane(HooksPreferencesViewController.self, .hooks, in: window)
        let manager = delegate.hookManager
        XCTAssertEqual(hooks.badge(for: .claudeCode)?.text, Strings.Hooks.notInstalled)
        XCTAssertEqual(hooks.buttons(for: .claudeCode)?.uninstall.isEnabled, false)

        hooks.install(.claudeCode)
        XCTAssertTrue(manager.claudeHooksInstalled())
        XCTAssertFalse(manager.cursorHooksInstalled())
        XCTAssertEqual(hooks.badge(for: .claudeCode)?.text, Strings.Hooks.installed)
        XCTAssertEqual(hooks.badge(for: .claudeCode)?.level, .ok)
        XCTAssertEqual(hooks.badge(for: .cursor)?.text, Strings.Hooks.notInstalled)
        XCTAssertEqual(hooks.buttons(for: .claudeCode)?.uninstall.isEnabled, true)
        XCTAssertEqual(hooks.buttons(for: .claudeCode)?.install.title, Strings.Hooks.reinstall)

        hooks.install(.cursor)
        XCTAssertTrue(manager.cursorHooksInstalled())
        hooks.uninstall(.claudeCode)
        XCTAssertFalse(manager.claudeHooksInstalled())
        XCTAssertTrue(manager.cursorHooksInstalled())
        XCTAssertEqual(hooks.badge(for: .claudeCode)?.text, Strings.Hooks.notInstalled)
    }

    func testHooksPaneFlagsAnOutdatedForwarderAndPreviewDoesNotWrite() throws {
        let home = try TempHome.make(for: self)
        let delegate = PreferencesTestDelegate(home: home)
        let window = makeWindow(delegate)
        let hooks = try pane(HooksPreferencesViewController.self, .hooks, in: window)
        let manager = delegate.hookManager
        try manager.install()
        let script = try String(contentsOf: manager.cursorScriptURL, encoding: .utf8)
        try Data(script.replacingOccurrences(of: "\(HookEntryCatalog.forwarderVersionMarker): 2", with: "\(HookEntryCatalog.forwarderVersionMarker): 0").utf8)
            .write(to: manager.cursorScriptURL)
        hooks.refreshFromSystem()
        hooks.reloadContent()

        XCTAssertEqual(hooks.badge(for: .cursor)?.text, Strings.Hooks.outdated)
        XCTAssertEqual(hooks.badge(for: .cursor)?.level, .attention)
        XCTAssertEqual(hooks.badge(for: .claudeCode)?.text, Strings.Hooks.installed)

        let before = try Data(contentsOf: manager.cursorScriptURL)
        hooks.previewChanges(for: .cursor)
        XCTAssertEqual(delegate.fakePanels.informed.count, 1)
        XCTAssertEqual(try Data(contentsOf: manager.cursorScriptURL), before)
    }

    func testDecliningTheHookConfirmationWritesNothing() throws {
        let home = try TempHome.make(for: self)
        let delegate = PreferencesTestDelegate(home: home, confirmHooks: false)
        let window = makeWindow(delegate)
        let hooks = try pane(HooksPreferencesViewController.self, .hooks, in: window)
        hooks.install(.claudeCode)
        XCTAssertFalse(delegate.hookManager.claudeHooksInstalled())
    }

    func testAdvancedExportThenImportRoundTripsThroughTheTransferLayer() throws {
        let source = PreferencesTestDelegate(preferences: customized())
        let sourceWindow = makeWindow(source)
        let file = try makeDirectory(named: "export").appendingPathComponent("config.json")
        let sourceAdvanced = try pane(AdvancedPreferencesViewController.self, .advanced, in: sourceWindow)
        source.fakePanels.exportURL = file
        sourceAdvanced.exportSettings()
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        XCTAssertTrue(source.fakePanels.informed.isEmpty)

        let target = PreferencesTestDelegate()
        let targetWindow = makeWindow(target)
        let targetAdvanced = try pane(AdvancedPreferencesViewController.self, .advanced, in: targetWindow)
        target.fakePanels.importURL = file
        targetAdvanced.importSettings()

        XCTAssertEqual(target.currentPreferences, customized().sanitized())
        XCTAssertEqual(target.confirmationTitles, [Strings.Advanced.importConfirmTitle])
    }

    func testImportMentionsAPortChangeAndHonoursCancellation() throws {
        let file = try makeDirectory(named: "import").appendingPathComponent("config.json")
        try PreferencesTransfer.export(customized(), to: file)

        let delegate = PreferencesTestDelegate()
        delegate.confirmationAnswer = false
        let window = makeWindow(delegate)
        let advanced = try pane(AdvancedPreferencesViewController.self, .advanced, in: window)
        advanced.importSettings(from: file)

        XCTAssertEqual(delegate.currentPreferences, .standard)
        XCTAssertTrue(delegate.saved.isEmpty)
        XCTAssertEqual(
            PreferencesTransfer.portChange(current: .standard, imported: customized()),
            PreferencesTransfer.PortChange(from: StarkBarPreferences.Defaults.serverPort, to: 54_321)
        )
        XCTAssertNil(PreferencesTransfer.portChange(current: .standard, imported: .standard))
        XCTAssertNotEqual(
            Strings.Advanced.importConfirmMessage(portChange: PreferencesTransfer.PortChange(from: 53_777, to: 54_321)),
            Strings.Advanced.importConfirmMessage(portChange: nil)
        )
    }

    func testImportRejectsInvalidAndOversizedFilesWithAMessageAndNoChange() throws {
        let folder = try makeDirectory(named: "invalid")
        let garbage = folder.appendingPathComponent("lixo.json")
        try Data("isto não é json".utf8).write(to: garbage)
        let oversized = folder.appendingPathComponent("grande.json")
        try Data(repeating: 0x20, count: PreferencesArchive.maximumByteCount + 1).write(to: oversized)

        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate)
        let advanced = try pane(AdvancedPreferencesViewController.self, .advanced, in: window)
        advanced.importSettings(from: garbage)
        advanced.importSettings(from: oversized)
        advanced.importSettings(from: folder.appendingPathComponent("inexistente.json"))

        XCTAssertEqual(delegate.fakePanels.informed.count, 3)
        XCTAssertTrue(delegate.fakePanels.informed.allSatisfy { $0.title == Strings.Advanced.importFailure })
        XCTAssertTrue(delegate.saved.isEmpty)
        XCTAssertTrue(delegate.confirmationTitles.isEmpty)
    }

    func testExportingToAnUnwritablePlaceReportsTheFailure() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate)
        let advanced = try pane(AdvancedPreferencesViewController.self, .advanced, in: window)
        advanced.exportSettings(to: URL(fileURLWithPath: "/nonexistent-starkbar-dir/config.json"))
        XCTAssertEqual(delegate.fakePanels.informed.map(\.title), [Strings.Advanced.exportFailure])
    }

    func testRestoreAllKeepsThePortAndLogLevelIsPersistedThroughCommit() throws {
        let delegate = PreferencesTestDelegate(preferences: customized())
        let window = makeWindow(delegate)
        let advanced = try pane(AdvancedPreferencesViewController.self, .advanced, in: window)
        try XCTUnwrap(advanced.view.button(titled: Strings.Advanced.restoreAllButton)).performClick(nil)
        XCTAssertEqual(delegate.currentPreferences.serverPort, 54_321)
        XCTAssertEqual(delegate.currentPreferences.logLevel, .info)
        XCTAssertEqual(delegate.currentPreferences.appearance, .init())

        let popUp = try XCTUnwrap(advanced.view.descendants(of: NSPopUpButton.self).first { $0.accessibilityLabel() == Strings.Advanced.logLevel })
        popUp.selectItem(at: LogLevel.allCases.firstIndex(of: .error) ?? 0)
        send(popUp)
        XCTAssertEqual(delegate.currentPreferences.logLevel, .error)
    }

    func testBehaviorPaneExposesTheTouchBarSettingsAndWritesThem() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate)
        let behavior = try XCTUnwrap(window.controller(for: .behavior))
        let idle = try XCTUnwrap(behavior.view.switchControl(labeled: Strings.Behavior.showsIdle))
        idle.state = .on
        send(idle)
        XCTAssertTrue(delegate.currentPreferences.touchBar.showsIdleAgents)

        let recovery = try XCTUnwrap(behavior.view.switchControl(labeled: Strings.Behavior.recoveryEnabled))
        recovery.state = .off
        send(recovery)
        XCTAssertFalse(delegate.currentPreferences.touchBar.recoveryEnabled)
    }

    func testEveryPaneControlThatIsCustomHasAnAccessibilityLabel() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate)
        for pane in PreferencesPane.allCases {
            let view = try XCTUnwrap(window.controller(for: pane)?.view)
            for control in view.descendants(of: NSSwitch.self) {
                XCTAssertFalse(control.accessibilityLabel()?.isEmpty ?? true, "\(pane) interruptor sem rótulo")
            }
            for control in view.descendants(of: NSSlider.self) + view.descendants(of: NSStepper.self) {
                XCTAssertFalse(control.accessibilityLabel()?.isEmpty ?? true, "\(pane) controle sem rótulo")
            }
            for control in view.descendants(of: NSPopUpButton.self) {
                XCTAssertFalse(control.accessibilityLabel()?.isEmpty ?? true, "\(pane) menu sem rótulo")
            }
        }
    }

    private func makeDirectory(named name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("starkbar-test-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let root = url.deletingLastPathComponent()
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return url
    }

    private func makeAppBundle(identifier: String, name: String) throws -> URL {
        let app = try makeDirectory(named: "\(name).app")
        let contents = app.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let info: [String: Any] = [
            "CFBundleIdentifier": identifier,
            "CFBundleName": name,
            "CFBundlePackageType": "APPL"
        ]
        try (info as NSDictionary).write(to: contents.appendingPathComponent("Info.plist"))
        return app
    }
}

private extension NSSwitch {
    func togglingOn() -> NSSwitch {
        state = .on
        return self
    }
}
