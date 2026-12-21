import AppKit
import XCTest
@testable import StarkBarCore

@MainActor
final class PreferencesReloadTests: XCTestCase {
    override func setUpWithError() throws {
        try GraphicalSession.require()
    }

    private func makeWindow(_ delegate: PreferencesTestDelegate) -> PreferencesWindowController {
        let controller = PreferencesWindowController(host: delegate, loginItem: FakeLoginItem())
        PreferencesPane.allCases.forEach { _ = controller.controller(for: $0)?.view }
        return controller
    }

    func testCommitInOnePaneReloadsEveryOtherPane() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate)
        let motion = try XCTUnwrap(switchControl(in: window, pane: .behavior, label: Strings.Behavior.reducedMotion))
        XCTAssertEqual(motion.state, .off)

        delegate.currentPreferences.forcesReducedMotion = true
        XCTAssertEqual(motion.state, .off)

        let assistants = try XCTUnwrap(window.controller(for: .assistants))
        assistants.commit { $0.setEnabled(.ultron, false) }

        XCTAssertEqual(motion.state, .on)
    }

    func testRestoreDefaultsReloadsAllPanes() throws {
        var stored = StarkBarPreferences()
        stored.forcesReducedMotion = true
        stored.setEnabled(.ultron, false)
        stored.completedFeedbackSeconds = 9
        let delegate = PreferencesTestDelegate(preferences: stored)
        let window = makeWindow(delegate)
        let motion = try XCTUnwrap(switchControl(in: window, pane: .behavior, label: Strings.Behavior.reducedMotion))
        let ultron = try XCTUnwrap(switchControl(in: window, pane: .assistants, label: Strings.Assistants.enableLabel(agent: MascotKind.ultron.displayName)))
        XCTAssertEqual(motion.state, .on)
        XCTAssertEqual(ultron.state, .off)

        let advanced = try XCTUnwrap(window.controller(for: .advanced))
        let restore = try XCTUnwrap(button(titled: Strings.Advanced.restoreAllButton, in: advanced.view))
        restore.performClick(nil)

        XCTAssertEqual(delegate.currentPreferences.completedFeedbackSeconds, StarkBarPreferences().completedFeedbackSeconds)
        XCTAssertEqual(motion.state, .off)
        XCTAssertEqual(ultron.state, .on)
    }

    func testSwitchingTabsReloadsTheSelectedPane() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate)
        let motion = try XCTUnwrap(switchControl(in: window, pane: .behavior, label: Strings.Behavior.reducedMotion))
        delegate.currentPreferences.forcesReducedMotion = true
        XCTAssertEqual(motion.state, .off)

        window.select(pane: .behavior)
        XCTAssertEqual(motion.state, .on)
    }

    func testPresentingTheWindowReloadsEveryPane() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate)
        let motion = try XCTUnwrap(switchControl(in: window, pane: .behavior, label: Strings.Behavior.reducedMotion))
        delegate.currentPreferences.forcesReducedMotion = true
        window.reload()
        XCTAssertEqual(motion.state, .on)
    }

    private func switchControl(in window: PreferencesWindowController, pane: PreferencesPane, label: String) -> NSSwitch? {
        guard let view = window.controller(for: pane)?.view else {
            return nil
        }
        return descendants(of: view).compactMap { $0 as? NSSwitch }.first { $0.accessibilityLabel() == label }
    }

    private func button(titled title: String, in view: NSView) -> NSButton? {
        descendants(of: view).compactMap { $0 as? NSButton }.first { $0.title == title }
    }

    private func descendants(of view: NSView) -> [NSView] {
        view.subviews + view.subviews.flatMap { descendants(of: $0) }
    }
}

final class HookCommandLineTests: XCTestCase {
    func testPreviewPrintsTheSummaryAndExitsWithZero() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        let result = HookCommandLine(preview: true, install: false, uninstall: false).run(manager: manager)
        XCTAssertEqual(result.status, 0)
        XCTAssertEqual(result.standardOutput, [manager.preview().summary])
        XCTAssertTrue(result.standardError.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.claudeSettingsURL.path))
    }

    func testInstallAndUninstallSucceedWithZero() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        let install = HookCommandLine(preview: false, install: true, uninstall: false).run(manager: manager)
        XCTAssertEqual(install.status, 0)
        XCTAssertEqual(install.standardOutput.last, "Hooks instalados.")
        XCTAssertTrue(install.standardError.isEmpty)
        XCTAssertTrue(manager.claudeHooksInstalled())

        let uninstall = HookCommandLine(preview: false, install: false, uninstall: true).run(manager: manager)
        XCTAssertEqual(uninstall.status, 0)
        XCTAssertEqual(uninstall.standardOutput, ["Hooks removidos."])
        XCTAssertFalse(manager.claudeHooksInstalled())
    }

    func testFailureExitsNonZeroWithASingleStderrMessageAndNoSuccessLine() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        try TempHome.write("{ not json", to: manager.cursorHooksURL)

        let result = HookCommandLine(preview: false, install: true, uninstall: false).run(manager: manager)
        XCTAssertNotEqual(result.status, 0)
        XCTAssertEqual(result.status, HookCommandLine.failureStatus)
        XCTAssertEqual(result.standardError.count, 1)
        XCTAssertTrue(result.standardError[0].hasPrefix("Falha na configuração de hooks:"))
        XCTAssertTrue(result.standardError[0].contains(manager.cursorHooksURL.path))
        XCTAssertFalse(result.standardOutput.contains("Hooks instalados."))
        XCTAssertEqual(try String(contentsOf: manager.cursorHooksURL, encoding: .utf8), "{ not json")
    }

    func testUninstallFailureAlsoExitsNonZero() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        try TempHome.write("[]", to: manager.claudeSettingsURL)
        let result = HookCommandLine(preview: false, install: false, uninstall: true).run(manager: manager)
        XCTAssertEqual(result.status, HookCommandLine.failureStatus)
        XCTAssertEqual(result.standardError.count, 1)
        XCTAssertFalse(result.standardOutput.contains("Hooks removidos."))
    }

    func testConfigurationFlagsMapToTheCommandLine() {
        let configuration = AppConfiguration.parse(arguments: ["StarkBar", "--install-hooks", "--preview-hooks"])
        let command = HookCommandLine(configuration: configuration)
        XCTAssertEqual(command, HookCommandLine(preview: true, install: true, uninstall: false))
    }
}

@MainActor
final class MainMenuTests: XCTestCase {
    func testMainMenuHasAppEditAndWindowMenus() {
        let menu = MainMenuBuilder.makeMainMenu()
        XCTAssertEqual(menu.items.map(\.title), [MainMenuStrings.appName, MainMenuStrings.edit, MainMenuStrings.window])
    }

    func testEditMenuRoutesStandardShortcutsThroughTheResponderChain() throws {
        let edit = try XCTUnwrap(MainMenuBuilder.makeMainMenu().items[1].submenu)
        let expected: [(String, String, Selector)] = [
            (MainMenuStrings.undo, "z", Selector(("undo:"))),
            (MainMenuStrings.redo, "z", Selector(("redo:"))),
            (MainMenuStrings.cut, "x", #selector(NSText.cut(_:))),
            (MainMenuStrings.copy, "c", #selector(NSText.copy(_:))),
            (MainMenuStrings.paste, "v", #selector(NSText.paste(_:))),
            (MainMenuStrings.selectAll, "a", #selector(NSText.selectAll(_:)))
        ]
        for (title, key, action) in expected {
            let item = try XCTUnwrap(edit.items.first { $0.title == title }, title)
            XCTAssertEqual(item.keyEquivalent, key, title)
            XCTAssertEqual(item.action, action, title)
            XCTAssertNil(item.target, title)
        }
        let redo = try XCTUnwrap(edit.items.first { $0.title == MainMenuStrings.redo })
        XCTAssertEqual(redo.keyEquivalentModifierMask, [.command, .shift])
    }

    func testWindowMenuClosesWithCommandW() throws {
        let window = try XCTUnwrap(MainMenuBuilder.makeMainMenu().items[2].submenu)
        let close = try XCTUnwrap(window.items.first { $0.title == MainMenuStrings.close })
        XCTAssertEqual(close.keyEquivalent, "w")
        XCTAssertEqual(close.keyEquivalentModifierMask, .command)
        XCTAssertEqual(close.action, #selector(NSWindow.performClose(_:)))
        let minimize = try XCTUnwrap(window.items.first { $0.title == MainMenuStrings.minimize })
        XCTAssertEqual(minimize.keyEquivalent, "m")
    }

    func testAppMenuHasAboutAndQuit() throws {
        let app = try XCTUnwrap(MainMenuBuilder.makeMainMenu().items[0].submenu)
        XCTAssertEqual(app.items.first?.action, #selector(NSApplication.orderFrontStandardAboutPanel(_:)))
        let quit = try XCTUnwrap(app.items.last)
        XCTAssertEqual(quit.keyEquivalent, "q")
        XCTAssertEqual(quit.action, #selector(NSApplication.terminate(_:)))
    }

    func testEveryMenuTitleIsPortuguese() {
        let titles = MainMenuBuilder.makeMainMenu().items.flatMap { $0.submenu?.items.map(\.title) ?? [] }
        for english in ["About", "Quit", "Undo", "Redo", "Cut", "Copy", "Paste", "Select All", "Minimize", "Close"] {
            XCTAssertFalse(titles.contains { $0.contains(english) }, english)
        }
    }

    func testPreferencesWindowNoLongerPatchesCommandW() {
        let delegate = PreferencesTestDelegate()
        let controller = PreferencesWindowController(host: delegate, loginItem: FakeLoginItem())
        XCTAssertTrue(type(of: controller.window!) == NSWindow.self)
    }
}

@MainActor
final class CommonModeTimerTests: XCTestCase {
    func testScheduledTimerLivesInTheCommonModes() {
        let timer = CommonModeTimer.schedule(interval: 3600) {}
        defer { timer.invalidate() }
        XCTAssertTrue(CommonModeTimer.isScheduledInCommonModes(timer))
    }

    func testPlainScheduledTimerIsNotInTheCommonModes() {
        let timer = Timer(timeInterval: 3600, repeats: true) { _ in }
        XCTAssertFalse(CommonModeTimer.isScheduledInCommonModes(timer))
    }

    func testCoordinatorWatchTimersRunInTheCommonModes() throws {
        let coordinator = try CoordinatorFixture.make(for: self).coordinator
        coordinator.startStaleWatch()
        coordinator.recoveryWatcher.start()
        defer { coordinator.stop() }

        let stale = try? XCTUnwrap(coordinator.staleTimer)
        let recovery = try? XCTUnwrap(coordinator.recoveryWatcher.timer)
        XCTAssertTrue(stale.map(CommonModeTimer.isScheduledInCommonModes) ?? false)
        XCTAssertTrue(recovery.map(CommonModeTimer.isScheduledInCommonModes) ?? false)
        coordinator.stop()
        XCTAssertNil(coordinator.staleTimer)
        XCTAssertNil(coordinator.recoveryWatcher.timer)
    }
}

final class PreferencesStoreCorruptionTests: XCTestCase {
    func testCorruptedDataFallsBackToDefaultsAndKeepsACopy() {
        let defaults = TestDefaults.make(for: self)
        let corrupted = Data("{\"serverPort\": \"nada\"".utf8)
        defaults.set(corrupted, forKey: PreferencesStore.storageKey)

        XCTAssertEqual(PreferencesStore(defaults: defaults).load(), StarkBarPreferences.standard)
        XCTAssertEqual(defaults.data(forKey: PreferencesStore.corruptedStorageKey), corrupted)
    }

    func testValueOfTheWrongTypeIsQuarantinedToo() {
        let defaults = TestDefaults.make(for: self)
        defaults.set("texto", forKey: PreferencesStore.storageKey)

        XCTAssertEqual(PreferencesStore(defaults: defaults).load(), StarkBarPreferences.standard)
        XCTAssertEqual(defaults.string(forKey: PreferencesStore.corruptedStorageKey), "texto")
    }

    func testMissingDataIsNotTreatedAsCorruption() {
        let defaults = TestDefaults.make(for: self)
        XCTAssertEqual(PreferencesStore(defaults: defaults).load(), StarkBarPreferences.standard)
        XCTAssertNil(defaults.object(forKey: PreferencesStore.corruptedStorageKey))
    }

    func testValidDataIsLoadedWithoutQuarantine() {
        let defaults = TestDefaults.make(for: self)
        let store = PreferencesStore(defaults: defaults)
        var preferences = StarkBarPreferences()
        preferences.serverPort = 54_321
        store.save(preferences)

        XCTAssertEqual(store.load().serverPort, 54_321)
        XCTAssertNil(defaults.object(forKey: PreferencesStore.corruptedStorageKey))
    }
}
