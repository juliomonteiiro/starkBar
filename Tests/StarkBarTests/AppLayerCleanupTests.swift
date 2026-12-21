import AppKit
import XCTest
@testable import StarkBarCore

private let inactiveLanes = MascotKind.allCases.map { AgentLane(mascot: $0, state: .inactive) }

@MainActor
final class DemoScriptTests: XCTestCase {
    func testDemoEventsAreMarkedAsTestEventsWithASingleSimulatorTool() {
        let events = DemoScript.steps.flatMap { DemoScript.events(for: $0) }
        XCTAssertTrue(events.allSatisfy(\.isTestEvent))
        XCTAssertEqual(Set(events.compactMap(\.toolName)), [DemoScript.toolName])
        XCTAssertEqual(MascotKind.jarvis.source, .claudeCode)
        XCTAssertEqual(MascotKind.ultron.source, .cursor)
    }
}

final class LoggerLevelTests: XCTestCase {
    func testLevelsReallyFilter() {
        XCTAssertTrue(Logger.isEnabled(.error, minimum: .warning))
        XCTAssertTrue(Logger.isEnabled(.warning, minimum: .warning))
        XCTAssertFalse(Logger.isEnabled(.info, minimum: .warning))
        XCTAssertFalse(Logger.isEnabled(.warning, minimum: .error))
        XCTAssertTrue(Logger.isEnabled(.info, minimum: .info))
    }

    func testLevelComesFromTheEnvironmentWithInfoAsDefault() {
        XCTAssertEqual(Logger.level(fromEnvironment: [:]), .info)
        XCTAssertEqual(Logger.level(fromEnvironment: [Logger.levelEnvironmentVariable: "ERROR"]), .error)
        XCTAssertEqual(Logger.level(fromEnvironment: [Logger.levelEnvironmentVariable: "warning"]), .warning)
        XCTAssertEqual(Logger.level(fromEnvironment: [Logger.levelEnvironmentVariable: "lixo"]), .info)
    }
}

final class StringsTests: XCTestCase {
    func testForcePresentMessagesAreDistinctPerOutcome() throws {
        let none = try XCTUnwrap(Strings.Alerts.forcePresent(.noVisibleAgents))
        let unavailable = try XCTUnwrap(Strings.Alerts.forcePresent(.unavailable))
        XCTAssertNotEqual(none.message, unavailable.message)
        XCTAssertNil(Strings.Alerts.forcePresent(.presented))
        XCTAssertNil(Strings.Alerts.forcePresent(.failed))
    }

    func testMenuTitlesArePortuguese() {
        XCTAssertEqual(Strings.Menu.quit, "Encerrar Stark Bar")
        XCTAssertFalse(Strings.Menu.showOnTouchBar.isEmpty)
    }

    func testSecondsFormatFollowsTheLocale() {
        XCTAssertEqual(Strings.seconds(5, locale: Locale(identifier: "pt_BR")), "5 s")
        XCTAssertEqual(Strings.seconds(1.5, locale: Locale(identifier: "pt_BR")), "1,5 s")
    }
}

final class DiagnosticsReportBuilderTests: XCTestCase {
    private func input(
        sip: Bool? = true,
        lanes: [AgentLane] = inactiveLanes,
        sessions: [AgentSession] = [],
        state: LocalHTTPServerState = .running,
        needsReinstall: Bool = false
    ) -> DiagnosticsInput {
        DiagnosticsInput(
            environment: EnvironmentSnapshot(
                architecture: "x86_64",
                modelIdentifier: "MacBookPro15,2",
                processorName: "Intel Core i7",
                memoryBytes: 16 * 1_073_741_824,
                macOSVersion: "14.8",
                macOSBuild: "23J1",
                sipEnabled: sip,
                processIdentifiers: [:]
            ),
            availability: TouchBarAvailabilityReport(
                hardwarePresent: true,
                touchBarServerRunning: true,
                controlStripRunning: false,
                publicAPIAvailable: true,
                appIsActive: false,
                touchBarVisible: false,
                presentationMode: .other("global")
            ),
            privateAPI: PrivateAPIProbeResult(
                frameworkPath: "/x",
                frameworkLoadable: true,
                loadError: nil,
                appKitSelectors: PrivateTouchBarSelectors.probed.map { PrivateSelectorProbe(name: $0, present: true) }
            ),
            foregroundAppName: nil,
            globalIntegrationActive: true,
            serverPort: 53_333,
            serverState: state,
            lastEvent: "nenhum",
            snapshot: SessionSnapshot(sessions: sessions, lanes: lanes),
            hooks: HookInstallPreview(
                claudeSettingsPath: "/c",
                cursorHooksPath: "/h",
                cursorScriptPath: "/s",
                claudeAlreadyInstalled: true,
                cursorAlreadyInstalled: false,
                claudeOutdated: needsReinstall,
                cursorOutdated: false,
                summary: ""
            )
        )
    }

    func testReportContainsEverySectionAndTheDerivedValues() {
        let report = DiagnosticsReportBuilder.build(input(), memoryFormatter: { "\($0) bytes" })
        for section in [
            Strings.Diagnostics.environmentSection, Strings.Diagnostics.touchBarSection,
            Strings.Diagnostics.serverSection, Strings.Diagnostics.hooksSection
        ] {
            XCTAssertTrue(report.contains(section), section)
        }
        XCTAssertTrue(report.contains("127.0.0.1:53333"))
        XCTAssertTrue(report.contains("\(16 * 1_073_741_824) bytes"))
        XCTAssertTrue(report.contains("\(Strings.Diagnostics.claudeCode): \(Strings.Diagnostics.installed)"))
        XCTAssertTrue(report.contains("\(Strings.Diagnostics.cursor): \(Strings.Diagnostics.notInstalled)"))
        XCTAssertTrue(report.contains(Strings.Diagnostics.notVerified))
        XCTAssertFalse(report.contains(Strings.Diagnostics.outdatedInstall))
    }

    func testOutdatedInstallIsFlagged() {
        XCTAssertTrue(DiagnosticsReportBuilder.build(input(needsReinstall: true)).contains(Strings.Diagnostics.outdatedInstall))
    }

    func testSipDescriptionIsPortugueseForEveryState() {
        XCTAssertEqual(DiagnosticsFormat.sipDescription(true), "ativado")
        XCTAssertEqual(DiagnosticsFormat.sipDescription(false), "desativado")
        XCTAssertEqual(DiagnosticsFormat.sipDescription(nil), "não verificado")
    }

    func testServerStateDescriptions() {
        XCTAssertEqual(DiagnosticsFormat.serverStateDescription(.running), "ativo")
        XCTAssertEqual(DiagnosticsFormat.serverStateDescription(.stopped), "inativo")
        XCTAssertEqual(DiagnosticsFormat.serverStateDescription(.starting), "iniciando")
        XCTAssertTrue(DiagnosticsFormat.serverStateDescription(.failed("porta ocupada")).contains("porta ocupada"))
    }

    func testMemoryIsFormattedByTheSystemFormatter() {
        XCTAssertEqual(
            DiagnosticsFormat.formatMemory(16 * 1_073_741_824),
            ByteCountFormatter.string(fromByteCount: 16 * 1_073_741_824, countStyle: .memory)
        )
    }

    func testStatusTextListsOnlyActiveLanes() {
        XCTAssertEqual(DiagnosticsFormat.activitySummary(lanes: inactiveLanes), Strings.Diagnostics.noActiveSession)
        let text = DiagnosticsFormat.activitySummary(lanes: [
            AgentLane(mascot: .jarvis, state: .working),
            AgentLane(mascot: .ultron, state: .inactive)
        ])
        XCTAssertTrue(text.contains(MascotKind.jarvis.displayName))
        XCTAssertFalse(text.contains(MascotKind.ultron.displayName))
    }
}

@MainActor
final class HookActionsPresenterTests: XCTestCase {
    private func makePresenter(confirm: Bool, home: URL) -> (HookActionsPresenter, () -> [String]) {
        var titles: [String] = []
        let manager = TempHome.makeManager(home: home)
        let presenter = HookActionsPresenter(manager: { manager }, confirm: { title, _, _ in
            titles.append(title)
            return confirm
        })
        return (presenter, { titles })
    }

    func testCancelledConfirmationDoesNothing() throws {
        let home = try TempHome.make(for: self)
        let (presenter, titles) = makePresenter(confirm: false, home: home)
        XCTAssertNil(presenter.install())
        XCTAssertNil(presenter.uninstall())
        XCTAssertEqual(titles(), [Strings.Hooks.installConfirmTitle, Strings.Hooks.uninstallConfirmTitle])
        XCTAssertFalse(presenter.manager.preview().claudeAlreadyInstalled)
    }

    func testConfirmedInstallThenUninstall() throws {
        let home = try TempHome.make(for: self)
        let (presenter, _) = makePresenter(confirm: true, home: home)

        let installed = try XCTUnwrap(presenter.install())
        XCTAssertFalse(installed.isError)
        XCTAssertEqual(installed.title, Strings.Hooks.installedTitle)
        XCTAssertTrue(presenter.manager.preview().claudeAlreadyInstalled)

        let removed = try XCTUnwrap(presenter.uninstall())
        XCTAssertFalse(removed.isError)
        XCTAssertEqual(removed.title, Strings.Hooks.uninstalledTitle)
        XCTAssertFalse(presenter.manager.preview().claudeAlreadyInstalled)
    }

    func testFailureBecomesAnErrorOutcomeWithATitledSummary() throws {
        let home = try TempHome.make(for: self)
        try TempHome.write("{ não é json", to: home.appendingPathComponent(".claude/settings.json"))
        let (presenter, _) = makePresenter(confirm: true, home: home)

        let outcome = try XCTUnwrap(presenter.install())
        XCTAssertTrue(outcome.isError)
        XCTAssertEqual(outcome.title, Strings.Hooks.installFailure)
        XCTAssertTrue(outcome.summary.hasPrefix(Strings.Hooks.installFailure))
    }
}

@MainActor
final class StatusItemControllerTests: XCTestCase {
    func testHealthyMenuShowsOnlyTheSixActionsInOrderAndTriggersTheirClosures() throws {
        var calls: [String] = []
        let controller = StatusItemController(actions: .init(
            showPreferences: { calls.append("prefs") },
            showOnTouchBar: { calls.append("show") },
            showDiagnostics: { calls.append("diag") },
            runDemo: { calls.append("demo") },
            quit: { calls.append("quit") },
            showOnboarding: { calls.append("guide") },
            uninstall: { calls.append("uninstall") }
        ))
        let menu = controller.makeMenu()
        let visible = menu.items.filter { !$0.isHidden }
        XCTAssertEqual(visible.map(\.title), [
            Strings.Menu.preferences, Strings.Menu.gettingStarted, Strings.Menu.showOnTouchBar, Strings.Menu.openDiagnostics,
            Strings.Menu.demo, "", Strings.Uninstall.menuItem, Strings.Menu.quit
        ])
        XCTAssertTrue(visible[5].isSeparatorItem)
        for item in visible where !item.isSeparatorItem {
            let action = try XCTUnwrap(item.action)
            _ = (item.target as AnyObject).perform(action)
        }
        XCTAssertEqual(calls, ["prefs", "guide", "show", "diag", "demo", "uninstall", "quit"])
    }
}

@MainActor
final class LaunchOptionsApplierTests: XCTestCase {
    func testAppearanceAndPaneNames() {
        XCTAssertEqual(LaunchOptionsApplier.appearance(named: "dark")?.name, .darkAqua)
        XCTAssertEqual(LaunchOptionsApplier.appearance(named: "light")?.name, .aqua)
        XCTAssertNil(LaunchOptionsApplier.appearance(named: "auto"))
        XCTAssertNil(LaunchOptionsApplier.appearance(named: nil))
        XCTAssertEqual(LaunchOptionsApplier.pane(named: "hooks"), PreferencesPane.hooks)
        XCTAssertNil(LaunchOptionsApplier.pane(named: "inexistente"))
        XCTAssertNil(LaunchOptionsApplier.pane(named: nil))
    }
}

@MainActor
final class LoginItemServiceTests: XCTestCase {
    func testOutsideAnAppBundleTheLoginItemIsUnavailableAndSettingThrows() {
        let service = LoginItemService(bundleURL: TempHome.unusedURL(named: "StarkBar"))
        XCTAssertEqual(service.status, .unavailable)
        XCTAssertThrowsError(try service.setEnabled(true)) {
            XCTAssertEqual($0 as? LoginItemError, .unavailable)
        }
        XCTAssertThrowsError(try service.setEnabled(false))
    }
}

final class PrivateTouchBarSelectorsTests: XCTestCase {
    func testProbeRequiresPresentationAndDismissal() {
        XCTAssertTrue(PrivateTouchBarSelectors.canPresent(among: [PrivateTouchBarSelectors.present]))
        XCTAssertTrue(PrivateTouchBarSelectors.canPresent(among: [PrivateTouchBarSelectors.presentWithPlacement]))
        XCTAssertFalse(PrivateTouchBarSelectors.canPresent(among: [PrivateTouchBarSelectors.dismiss]))
        XCTAssertTrue(PrivateTouchBarSelectors.canDismiss(among: [PrivateTouchBarSelectors.dismiss]))
        XCTAssertFalse(PrivateTouchBarSelectors.canDismiss(among: [PrivateTouchBarSelectors.present]))
    }
}

final class EnvironmentProcessTimeoutTests: XCTestCase {
    func testRunReturnsOutputOnSuccess() {
        XCTAssertEqual(EnvironmentDiagnostic.run("/bin/echo", arguments: ["oi"], timeout: 5)?.trimmingCharacters(in: .whitespacesAndNewlines), "oi")
    }

    func testRunReturnsNilAndKillsAProcessThatExceedsTheTimeout() {
        let started = Date()
        XCTAssertNil(EnvironmentDiagnostic.run("/bin/sleep", arguments: ["10"], timeout: 0.3))
        XCTAssertLessThan(Date().timeIntervalSince(started), 5)
    }

    func testRunReturnsNilWhenTheExecutableDoesNotExist() {
        XCTAssertNil(EnvironmentDiagnostic.run("/nao/existe", arguments: []))
    }
}
