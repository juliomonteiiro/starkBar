import AppKit
import XCTest
@testable import StarkBarCore

@MainActor
final class IntegrationUITests: XCTestCase {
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

    func testAssistantsPaneAppliesTheModeAndShowsTheState() throws {
        let home = try TempHome.make(for: self)
        let delegate = PreferencesTestDelegate(home: home)
        let window = makeWindow(delegate)
        let assistants = try pane(AssistantsPreferencesViewController.self, .assistants, in: window)
        XCTAssertEqual(assistants.integrationBadgeForTesting(.friday)?.text, Strings.Integration.notInstalledBadge)
        XCTAssertTrue(assistants.integrationDetailForTesting(.friday)?.contains(Strings.Codex.trustHooksNotice) == true)

        assistants.applyModeChange(.alternativeCommand, for: .friday)

        XCTAssertEqual(delegate.currentPreferences[agent: .friday].integrationMode, .alternativeCommand)
        XCTAssertEqual(delegate.hookManager.integrationState(for: .codex, mode: .alternativeCommand), .installed)
        XCTAssertEqual(assistants.integrationBadgeForTesting(.friday)?.text, Strings.Integration.installedBadge)
        XCTAssertEqual(assistants.integrationBadgeForTesting(.friday)?.level, .ok)
        XCTAssertTrue(assistants.resultTextForTesting?.contains(Strings.Codex.notifyLimitation) == true)
        XCTAssertTrue(delegate.fakePanels.informed.isEmpty)

        assistants.applyModeChange(.cliHooks, for: .friday)
        XCTAssertEqual(delegate.currentPreferences[agent: .friday].integrationMode, .cliHooks)
        XCTAssertTrue(assistants.resultTextForTesting?.contains(Strings.Codex.trustHooksNotice) == true)
        XCTAssertEqual(delegate.hookManager.integrationState(for: .codex, mode: .alternativeCommand), .notInstalled)
    }

    func testAssistantsPaneKeepsTheStoredModeOnConflictAndOnComingSoon() throws {
        let home = try TempHome.make(for: self)
        let delegate = PreferencesTestDelegate(home: home)
        try TempHome.write("notify = [\"alerta\"]\n", to: CodexAdapter.configTomlURL(in: home))
        let window = makeWindow(delegate)
        let assistants = try pane(AssistantsPreferencesViewController.self, .assistants, in: window)

        assistants.applyModeChange(.alternativeCommand, for: .friday)
        XCTAssertEqual(delegate.currentPreferences[agent: .friday].integrationMode, .cliHooks)
        XCTAssertEqual(delegate.fakePanels.informed.last?.title, Strings.IntegrationModes.notifyConflictTitle)
        XCTAssertTrue(assistants.resultTextForTesting?.contains("alerta") == true)
        XCTAssertEqual(assistants.modePopUpForTesting(.friday)?.indexOfSelectedItem, 0)

        assistants.applyModeChange(.ideExtension, for: .jarvis)
        XCTAssertEqual(delegate.currentPreferences[agent: .jarvis].integrationMode, .cliHooks)
        XCTAssertEqual(delegate.fakePanels.informed.last?.title, Strings.IntegrationModes.comingSoonTitle)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: home.path).sorted(), [".codex"])
    }

    func testModePopUpsListOnlySupportedModesAndExplainTheFutureOne() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate)
        let assistants = try pane(AssistantsPreferencesViewController.self, .assistants, in: window)
        let expected: [MascotKind: [String]] = [
            .friday: [IntegrationMode.cliHooks, .alternativeCommand, .manual].map(Strings.IntegrationModes.name(_:)),
            .edith: [IntegrationMode.cliHooks, .manual].map(Strings.IntegrationModes.name(_:)),
            .vision: [IntegrationMode.cliHooks, .manual].map(Strings.IntegrationModes.name(_:))
        ]
        for (mascot, names) in expected {
            let titles = try XCTUnwrap(assistants.modePopUpForTesting(mascot)).itemTitles
            XCTAssertTrue(titles.contains(Strings.IntegrationModes.menuTitle(.ideExtension, isSupported: false)), mascot.rawValue)
            XCTAssertEqual(titles.filter { !$0.contains("em breve") }, names, mascot.rawValue)
        }
        XCTAssertTrue(Strings.IntegrationModes.menuTitle(.ideExtension, isSupported: false).contains("em breve"))
    }

    func testHooksPaneShowsNameRouteVersionModeStateAndTrustForFiveAgents() throws {
        let home = try TempHome.make(for: self)
        let delegate = PreferencesTestDelegate(home: home)
        let window = makeWindow(delegate)
        let hooks = try pane(HooksPreferencesViewController.self, .hooks, in: window)

        for source in AgentCatalog.hookSources {
            let definition = try XCTUnwrap(AgentCatalog.definition(for: source))
            let detail = try XCTUnwrap(hooks.modeDetail(for: source))
            XCTAssertTrue(detail.contains(definition.route), detail)
            XCTAssertTrue(detail.contains(try XCTUnwrap(definition.testedVersion)), detail)
            XCTAssertTrue(detail.contains(Strings.IntegrationModes.name(.cliHooks)), detail)
            XCTAssertEqual(hooks.badge(for: source)?.text, Strings.Hooks.notInstalled, source.rawValue)
            let buttons = try XCTUnwrap(hooks.buttons(for: source))
            XCTAssertTrue(buttons.install.isEnabled)
            XCTAssertFalse(buttons.uninstall.isEnabled)
            XCTAssertEqual(hooks.isTrustNoticeVisible(for: source), source == .codex, source.rawValue)
        }

        for source in AgentCatalog.hookSources {
            hooks.install(source)
            XCTAssertEqual(hooks.badge(for: source)?.text, Strings.Hooks.installed, source.rawValue)
            XCTAssertEqual(hooks.badge(for: source)?.level, .ok)
            XCTAssertEqual(hooks.buttons(for: source)?.install.title, Strings.Hooks.reinstall)
            XCTAssertEqual(hooks.buttons(for: source)?.uninstall.isEnabled, true)
        }
        hooks.uninstall(.codex)
        XCTAssertEqual(hooks.badge(for: .codex)?.text, Strings.Hooks.notInstalled)
        XCTAssertEqual(hooks.badge(for: .gemini)?.text, Strings.Hooks.installed)
    }

    func testHooksPaneFollowsTheChosenModeForInstallRemoveAndTrustNotice() throws {
        let home = try TempHome.make(for: self)
        var preferences = StarkBarPreferences.standard
        preferences[agent: .friday].integrationMode = .alternativeCommand
        preferences[agent: .edith].integrationMode = .manual
        let delegate = PreferencesTestDelegate(preferences: preferences, home: home)
        let window = makeWindow(delegate)
        let hooks = try pane(HooksPreferencesViewController.self, .hooks, in: window)

        XCTAssertFalse(hooks.isTrustNoticeVisible(for: .codex))
        XCTAssertTrue(hooks.modeDetail(for: .codex)?.contains(Strings.IntegrationModes.name(.alternativeCommand)) == true)
        hooks.install(.codex)
        XCTAssertEqual(delegate.hookManager.integrationState(for: .codex, mode: .alternativeCommand), .installed)
        XCTAssertEqual(delegate.hookManager.integrationState(for: .codex, mode: .cliHooks), .notInstalled)
        XCTAssertEqual(hooks.badge(for: .codex)?.text, Strings.Hooks.installed)
        XCTAssertEqual(hooks.buttons(for: .codex)?.uninstall.isEnabled, true)

        XCTAssertEqual(hooks.badge(for: .gemini)?.text, Strings.Integration.manualBadge)
        XCTAssertEqual(hooks.buttons(for: .gemini)?.install.isEnabled, false)

        hooks.uninstall(.codex)
        XCTAssertNil(delegate.hookManager.installedMode(for: .codex))
    }

    func testOnboardingListsFiveAgentsWithModeAndSurfaceChoices() async throws {
        let environment = try FakeOnboardingEnvironment.make(for: self)
        environment.hardwarePresent = false
        let controller = OnboardingViewController(viewModel: OnboardingViewModel(environment: environment, loginItem: FakeLoginItem()))
        _ = controller.view
        await controller.viewModel.refresh()

        XCTAssertEqual(controller.touchBarStatusBadge.text, Strings.Onboarding.touchBarMissingBadge)
        XCTAssertEqual(controller.surfaceDetailText, Strings.Onboarding.surfaceAutomaticWithoutTouchBar)
        XCTAssertEqual(controller.surfaceSelector?.numberOfItems, PresentationSurface.allCases.count)
        for source in AgentCatalog.hookSources {
            XCTAssertNotNil(controller.agentSwitch(for: source), source.rawValue)
            XCTAssertNotNil(controller.agentModePopUp(for: source), source.rawValue)
            XCTAssertNotNil(controller.hookInstallButton(for: source), source.rawValue)
        }

        let selector = try XCTUnwrap(controller.surfaceSelector)
        selector.selectItem(at: try XCTUnwrap(PresentationSurface.allCases.firstIndex(of: .barraDeMenus)))
        selector.sendAction(selector.action, to: selector.target)
        XCTAssertEqual(environment.preferences.presentation.surface, .barraDeMenus)
        XCTAssertEqual(controller.surfaceDetailText, Strings.Onboarding.surfaceMenuBar)

        let toggle = try XCTUnwrap(controller.agentSwitch(for: .gemini))
        toggle.state = .off
        toggle.sendAction(toggle.action, to: toggle.target)
        XCTAssertFalse(environment.preferences.isEnabled(.edith))
    }

    func testStatusMenuListsTheFiveIntegrations() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        try manager.activate(.alternativeCommand, for: .codex)
        let controller = StatusItemController(actions: StatusItemController.Actions(
            showPreferences: {}, showOnTouchBar: {}, showDiagnostics: {}, runDemo: {}, quit: {}
        ))
        let menu = controller.makeMenu()
        withExtendedLifetime(menu) {
            var modes: [AgentSource: IntegrationMode] = [:]
            modes[.codex] = .alternativeCommand
            controller.update(integrations: AgentCatalog.hookSources.map {
                manager.integrationSummary(for: $0, mode: modes[$0] ?? .cliHooks)
            })
            let titles = controller.integrationTitles
            XCTAssertEqual(titles.count, 5)
            XCTAssertTrue(titles.contains(Strings.Integration.menuLine(name: "Codex CLI", mode: .alternativeCommand, badge: Strings.Integration.installedBadge)))
            XCTAssertTrue(titles.contains(Strings.Integration.menuLine(name: "Copilot CLI", mode: .cliHooks, badge: Strings.Integration.notInstalledBadge)))
        }
    }

    func testDiagnosticsShowsModeRouteVersionAndTrustForEveryAgent() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        var input = DiagnosticsFactory.input()
        input.integrations = AgentCatalog.hookSources.map { manager.integrationSummary(for: $0, mode: .cliHooks) }

        let model = DiagnosticsViewModel(input: input)
        let rows = try XCTUnwrap(model.card(.hooks)).rows
        for source in AgentCatalog.hookSources {
            let definition = try XCTUnwrap(AgentCatalog.definition(for: source))
            let row = try XCTUnwrap(rows.first { $0.id == DiagnosticsViewModel.RowID.integration(for: source) }, source.rawValue)
            XCTAssertTrue(row.value.contains(definition.route))
            XCTAssertTrue(row.value.contains(try XCTUnwrap(definition.testedVersion)))
            XCTAssertTrue(row.value.contains(Strings.IntegrationModes.name(.cliHooks)))
            XCTAssertNotNil(rows.first { $0.id == DiagnosticsViewModel.RowID.hooks(for: source) })
        }
        XCTAssertNotNil(rows.first { $0.id == DiagnosticsViewModel.RowID.trust(for: .codex) })
        XCTAssertNil(rows.first { $0.id == DiagnosticsViewModel.RowID.trust(for: .gemini) })

        let report = DiagnosticsReportBuilder.build(input)
        for name in ["Claude Code", "Cursor", "Codex CLI", "Gemini CLI", "Copilot CLI"] {
            XCTAssertTrue(report.contains(Strings.Diagnostics.Label.integration(of: name)), name)
        }
        XCTAssertTrue(report.contains(Strings.Codex.trustHooksNotice))
        XCTAssertTrue(report.contains(GeminiAdapter.testedVersion))
    }

    func testDiagnosticsTreatsManualAgentsAsDisabledInsteadOfMissingHooks() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        var input = DiagnosticsFactory.input {
            $0.claudeInstalled = false
            $0.cursorInstalled = false
        }
        input.integrations = AgentCatalog.hookSources.map { manager.integrationSummary(for: $0, mode: .manual) }
        let rows = try XCTUnwrap(DiagnosticsViewModel(input: input).card(.hooks)).rows
        let claude = try XCTUnwrap(rows.first { $0.id == DiagnosticsViewModel.RowID.hooks(for: .claudeCode) })
        XCTAssertEqual(claude.value, Strings.Integration.manualBadge)
        XCTAssertNotEqual(claude.status, .attention)
    }

    func testDiagnosticsShowsCodexNotifyAsInstalledWithoutCountingHookEvents() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        try manager.activate(.alternativeCommand, for: .codex)
        var input = DiagnosticsFactory.input()
        input.integrations = AgentCatalog.hookSources.map {
            manager.integrationSummary(for: $0, mode: $0 == .codex ? .alternativeCommand : .cliHooks)
        }
        let rows = try XCTUnwrap(DiagnosticsViewModel(input: input).card(.hooks)).rows
        let codex = try XCTUnwrap(rows.first { $0.id == DiagnosticsViewModel.RowID.hooks(for: .codex) })
        XCTAssertEqual(codex.value, Strings.Integration.installedBadge)
        XCTAssertEqual(codex.status, .ok)
        let integration = try XCTUnwrap(rows.first { $0.id == DiagnosticsViewModel.RowID.integration(for: .codex) })
        XCTAssertTrue(integration.value.contains(Strings.IntegrationModes.name(.alternativeCommand)))
    }
}
