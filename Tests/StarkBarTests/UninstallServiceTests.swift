import XCTest
@testable import StarkBarCore

@MainActor
private final class FailingLoginItem: LoginItemControlling {
    var status: LoginItemStatus = .enabled
    private(set) var attempts = 0

    func setEnabled(_ enabled: Bool) throws {
        attempts += 1
        throw LoginItemError.unavailable
    }

    func openSystemSettings() {}
}

@MainActor
final class UninstallServiceTests: XCTestCase {
    private struct Rig {
        var home: URL
        var manager: HookConfigurationManager
        var store: PreferencesStore
        var login: FakeLoginItem
        var service: UninstallService
    }

    private func makeRig(login: FakeLoginItem = FakeLoginItem()) throws -> Rig {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        let store = PreferencesStore(defaults: TestDefaults.make(for: self))
        let service = UninstallService(
            homeDirectory: home,
            hookManager: { manager },
            loginItem: login,
            preferencesStore: store
        )
        return Rig(home: home, manager: manager, store: store, login: login, service: service)
    }

    private func installEverything(in rig: Rig) throws {
        try rig.manager.install()
        let notify = CodexNotifyInstaller(homeDirectory: rig.home, port: rig.manager.port)
        try notify.install(forwarderData: Data(contentsOf: TestPaths.forwarderURL))
    }

    private func customPreferences() -> StarkBarPreferences {
        var preferences = StarkBarPreferences.standard
        preferences.serverPort = 54_321
        return preferences
    }

    func testRemovesHooksOfAllFiveAgentsIncludingTheCodexNotify() throws {
        let rig = try makeRig()
        try installEverything(in: rig)
        for source in AgentCatalog.hookSources {
            XCTAssertTrue(rig.manager.status(for: source).isInstalled, "\(source)")
        }

        let outcome = rig.service.run(keepPreferences: false)

        XCTAssertTrue(outcome.completed)
        XCTAssertEqual(outcome.removedAgents, AgentCatalog.hookSources)
        for source in AgentCatalog.hookSources {
            XCTAssertFalse(rig.manager.status(for: source).isInstalled, "\(source)")
        }
        let config = CodexAdapter.configTomlURL(in: rig.home)
        let text = (try? String(contentsOf: config, encoding: .utf8)) ?? ""
        XCTAssertFalse(text.contains("notify"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: CodexAdapter.forwarderScriptURL(in: rig.home).path))
        XCTAssertFalse(TempHome.backups(in: rig.manager, prefix: "").isEmpty)
    }

    func testThirdPartyHooksAndForeignNotifyAreKept() throws {
        let rig = try makeRig()
        try TempHome.write(
            #"{"theme":"x","hooks":{"Stop":[{"hooks":[{"type":"command","command":"echo keep"}]}]}}"#,
            to: rig.manager.claudeSettingsURL
        )
        try rig.manager.install(targets: [.claudeCode])
        let foreignNotify = "notify = [\"/usr/local/bin/outro\", \"x\"]\n"
        try TempHome.write(foreignNotify, to: CodexAdapter.configTomlURL(in: rig.home))

        let outcome = rig.service.run(keepPreferences: true)

        XCTAssertTrue(outcome.completed)
        let settings = try TempHome.readObject(rig.manager.claudeSettingsURL)
        XCTAssertEqual(settings["theme"] as? String, "x")
        let text = try String(contentsOf: rig.manager.claudeSettingsURL, encoding: .utf8)
        XCTAssertTrue(text.contains("echo keep"))
        XCTAssertFalse(rig.manager.claudeHooksInstalled())
        XCTAssertEqual(try String(contentsOf: CodexAdapter.configTomlURL(in: rig.home), encoding: .utf8), foreignNotify)
    }

    func testErasesPreferencesByDefaultAndKeepsThemWhenAsked() throws {
        let erased = try makeRig()
        erased.store.save(customPreferences())
        XCTAssertEqual(erased.store.load().serverPort, 54_321)
        let first = erased.service.run(keepPreferences: false)
        XCTAssertTrue(first.preferencesErased)
        XCTAssertFalse(first.preferencesKept)
        XCTAssertEqual(erased.store.load(), StarkBarPreferences.standard)

        let kept = try makeRig()
        kept.store.save(customPreferences())
        let second = kept.service.run(keepPreferences: true)
        XCTAssertTrue(second.preferencesKept)
        XCTAssertFalse(second.preferencesErased)
        XCTAssertEqual(kept.store.load().serverPort, 54_321)
    }

    func testFinalizeErasureRemovesPreferencesSavedAgainDuringShutdown() throws {
        let rig = try makeRig()
        _ = rig.service.run(keepPreferences: false)
        rig.store.save(customPreferences())
        rig.service.finalizeErasure()
        XCTAssertEqual(rig.store.load(), StarkBarPreferences.standard)

        let kept = try makeRig()
        _ = kept.service.run(keepPreferences: true)
        kept.store.save(customPreferences())
        kept.service.finalizeErasure()
        XCTAssertEqual(kept.store.load().serverPort, 54_321)
    }

    func testDisablesTheLoginItemOnlyWhenItIsActive() throws {
        let active = FakeLoginItem()
        active.status = .enabled
        let rig = try makeRig(login: active)
        let outcome = rig.service.run(keepPreferences: true)
        XCTAssertTrue(outcome.loginItemRemoved)
        XCTAssertEqual(active.status, .disabled)

        let idle = FakeLoginItem()
        let other = try makeRig(login: idle)
        XCTAssertFalse(other.service.run(keepPreferences: true).loginItemRemoved)
    }

    func testLoginItemFailureIsAWarningAndDoesNotStopTheRest() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        let store = PreferencesStore(defaults: TestDefaults.make(for: self))
        store.save(customPreferences())
        let login = FailingLoginItem()
        let service = UninstallService(homeDirectory: home, hookManager: { manager }, loginItem: login, preferencesStore: store)

        let outcome = service.run(keepPreferences: false)

        XCTAssertTrue(outcome.completed)
        XCTAssertEqual(login.attempts, 1)
        XCTAssertEqual(outcome.warnings.count, 1)
        XCTAssertFalse(outcome.loginItemRemoved)
        XCTAssertTrue(outcome.preferencesErased)
    }

    func testHookFailureStopsBeforeTouchingLoginItemPreferencesAndLogs() throws {
        let login = FakeLoginItem()
        login.status = .enabled
        let rig = try makeRig(login: login)
        rig.store.save(customPreferences())
        try TempHome.write("{ not json", to: rig.manager.cursorHooksURL)
        try TempHome.write("log", to: rig.service.logsDirectory.appendingPathComponent("a.log"))

        let outcome = rig.service.run(keepPreferences: false)

        XCTAssertFalse(outcome.completed)
        XCTAssertEqual(outcome.hookFailures.count, 1)
        XCTAssertTrue(outcome.hookFailures[0].contains(AgentCatalog.productName(for: .cursor)))
        XCTAssertEqual(login.status, .enabled)
        XCTAssertEqual(rig.store.load().serverPort, 54_321)
        XCTAssertTrue(FileManager.default.fileExists(atPath: rig.service.logsDirectory.path))
        XCTAssertEqual(try String(contentsOf: rig.manager.cursorHooksURL, encoding: .utf8), "{ not json")
    }

    func testRemovesLogsAndLeavesTheHomeCleanWhenNothingWasInstalled() throws {
        let rig = try makeRig()
        try TempHome.write("log", to: rig.service.logsDirectory.appendingPathComponent("a.log"))

        let outcome = rig.service.run(keepPreferences: true)

        XCTAssertTrue(outcome.logsRemoved)
        XCTAssertFalse(FileManager.default.fileExists(atPath: rig.service.logsDirectory.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: rig.manager.claudeSettingsURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: rig.manager.cursorHooksURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: rig.manager.backupDirectory.path))
    }

    func testPresenterDoesNothingWhenTheUserCancels() throws {
        let rig = try makeRig()
        try installEverything(in: rig)
        var terminated = false
        let presenter = UninstallPresenter(
            service: rig.service,
            bundleURL: URL(fileURLWithPath: "/tmp/StarkBar.app"),
            confirm: { _ in nil },
            farewell: { _ in XCTFail("não deveria se despedir"); return false },
            fail: { _, _ in XCTFail("não deveria falhar") },
            reveal: { _ in XCTFail("não deveria revelar") },
            terminate: { terminated = true }
        )
        presenter.start()
        XCTAssertFalse(terminated)
        XCTAssertTrue(rig.manager.status(for: .claudeCode).isInstalled)
    }

    func testPresenterRunsThenSaysGoodbyeRevealsTheAppAndTerminates() throws {
        let rig = try makeRig()
        try installEverything(in: rig)
        rig.store.save(customPreferences())
        let bundle = URL(fileURLWithPath: "/tmp/StarkBar.app")
        var message = ""
        var farewell: UninstallPresenter.Farewell?
        var revealed: URL?
        var terminated = false
        let presenter = UninstallPresenter(
            service: rig.service,
            bundleURL: bundle,
            confirm: { text in
                message = text
                return UninstallPresenter.Decision(keepPreferences: false)
            },
            farewell: { value in
                farewell = value
                return true
            },
            fail: { _, _ in XCTFail("não deveria falhar") },
            reveal: { revealed = $0 },
            terminate: { terminated = true }
        )

        presenter.start()

        for source in AgentCatalog.hookSources {
            XCTAssertTrue(message.contains(AgentCatalog.productName(for: source)))
            XCTAssertFalse(rig.manager.status(for: source).isInstalled)
        }
        XCTAssertTrue(message.contains("notify"))
        XCTAssertTrue(message.contains(rig.manager.backupDirectory.path))
        XCTAssertEqual(farewell?.title, Strings.Uninstall.doneTitle)
        XCTAssertEqual(farewell?.offersFinder, true)
        XCTAssertEqual(revealed, bundle)
        XCTAssertTrue(terminated)
        XCTAssertEqual(rig.store.load(), StarkBarPreferences.standard)
    }

    func testPresenterReportsHookFailureAndStaysOpen() throws {
        let rig = try makeRig()
        try TempHome.write("[]", to: rig.manager.claudeSettingsURL)
        var failure: (String, String)?
        var terminated = false
        let presenter = UninstallPresenter(
            service: rig.service,
            bundleURL: URL(fileURLWithPath: "/tmp/StarkBar.app"),
            confirm: { _ in UninstallPresenter.Decision(keepPreferences: true) },
            farewell: { _ in XCTFail("não deveria se despedir"); return false },
            fail: { failure = ($0, $1) },
            reveal: { _ in },
            terminate: { terminated = true }
        )
        presenter.start()
        XCTAssertEqual(failure?.0, Strings.Uninstall.failureTitle)
        XCTAssertTrue(failure?.1.contains(AgentCatalog.productName(for: .claudeCode)) == true)
        XCTAssertFalse(terminated)
    }
}

final class HomeOverrideTests: XCTestCase {
    func testStarkBarHomeIsHonoredOnlyForAnExistingAbsoluteDirectory() throws {
        let home = try TempHome.make(for: self)
        let environment = [AppConfiguration.homeEnvironmentVariable: home.path]
        let configuration = AppConfiguration.parse(arguments: ["StarkBar", "--uninstall-hooks"], environment: environment)
        XCTAssertEqual(configuration.homeDirectoryOverride?.standardizedFileURL.path, home.standardizedFileURL.path)

        XCTAssertNil(AppConfiguration.parse(arguments: ["StarkBar"], environment: [:]).homeDirectoryOverride)
        let relative = [AppConfiguration.homeEnvironmentVariable: "relativo"]
        XCTAssertNil(AppConfiguration.parse(arguments: ["StarkBar"], environment: relative).homeDirectoryOverride)
        let missing = [AppConfiguration.homeEnvironmentVariable: TempHome.unusedURL().path]
        XCTAssertNil(AppConfiguration.parse(arguments: ["StarkBar"], environment: missing).homeDirectoryOverride)
    }

    func testHookCommandsUseTheInjectedHomeAndRemoveTheCodexNotify() throws {
        let home = try TempHome.make(for: self)
        let environment = [AppConfiguration.homeEnvironmentVariable: home.path]
        let configuration = AppConfiguration.parse(arguments: ["StarkBar", "--install-hooks"], environment: environment)
        let fallback = TempHome.makeManager(home: try TempHome.make(for: self))
        let manager = HookCommandLine.manager(for: configuration, port: 53_777, fallback: fallback)
        XCTAssertTrue(manager.claudeSettingsURL.standardizedFileURL.path.hasPrefix(home.standardizedFileURL.path))

        let seeded = TempHome.makeManager(home: home)
        try seeded.install()
        try CodexNotifyInstaller(homeDirectory: home, port: 53_777).install(forwarderData: Data(contentsOf: TestPaths.forwarderURL))

        let uninstall = AppConfiguration.parse(arguments: ["StarkBar", "--uninstall-hooks"], environment: environment)
        let result = HookCommandLine(configuration: uninstall).run(manager: HookCommandLine.manager(for: uninstall, port: 53_777, fallback: fallback))

        XCTAssertEqual(result.status, 0)
        XCTAssertFalse(seeded.claudeHooksInstalled())
        let text = (try? String(contentsOf: CodexAdapter.configTomlURL(in: home), encoding: .utf8)) ?? ""
        XCTAssertFalse(text.contains("notify"))
    }

    func testWithoutAHookFlagTheOverrideIsIgnored() throws {
        let home = try TempHome.make(for: self)
        let configuration = AppConfiguration.parse(
            arguments: ["StarkBar"],
            environment: [AppConfiguration.homeEnvironmentVariable: home.path]
        )
        let fallback = TempHome.makeManager(home: try TempHome.make(for: self))
        let manager = HookCommandLine.manager(for: configuration, port: 53_777, fallback: fallback)
        XCTAssertTrue(manager === fallback)
    }
}
