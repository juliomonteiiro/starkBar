import XCTest
@testable import StarkBarCore

final class CodexModeSwitchTests: XCTestCase {
    private func makeManager() throws -> (HookConfigurationManager, URL) {
        let home = try TempHome.make(for: self)
        return (TempHome.makeManager(home: home), home)
    }

    func testSwitchingBetweenHooksNotifyAndManualKeepsOnlyTheActiveMode() throws {
        let (manager, home) = try makeManager()
        let script = CodexAdapter.forwarderScriptURL(in: home)

        try manager.activate(.cliHooks, for: .codex)
        XCTAssertEqual(manager.integrationState(for: .codex, mode: .cliHooks), .installed)
        XCTAssertEqual(manager.integrationState(for: .codex, mode: .alternativeCommand), .notInstalled)

        try manager.activate(.alternativeCommand, for: .codex)
        XCTAssertEqual(manager.integrationState(for: .codex, mode: .cliHooks), .notInstalled)
        XCTAssertEqual(manager.integrationState(for: .codex, mode: .alternativeCommand), .installed)
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: script.path))

        try manager.activate(.cliHooks, for: .codex)
        XCTAssertEqual(manager.integrationState(for: .codex, mode: .alternativeCommand), .notInstalled)
        XCTAssertEqual(manager.integrationState(for: .codex, mode: .cliHooks), .installed)
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: script.path))

        try manager.activate(.manual, for: .codex)
        XCTAssertEqual(manager.integrationState(for: .codex, mode: .cliHooks), .notInstalled)
        XCTAssertEqual(manager.integrationState(for: .codex, mode: .alternativeCommand), .notInstalled)
        XCTAssertFalse(FileManager.default.fileExists(atPath: script.path))
    }

    func testNotifyConflictLeavesTheCurrentHooksModeIntact() throws {
        let (manager, home) = try makeManager()
        try manager.activate(.cliHooks, for: .codex)
        try TempHome.write("notify = [\"alerta\"]\n", to: CodexAdapter.configTomlURL(in: home))

        XCTAssertThrowsError(try manager.activate(.alternativeCommand, for: .codex)) {
            XCTAssertEqual($0 as? CodexIntegrationError, .notifyConflict(program: "alerta"))
        }
        XCTAssertEqual(manager.integrationState(for: .codex, mode: .cliHooks), .installed)
        XCTAssertEqual(manager.integrationState(for: .codex, mode: .alternativeCommand), .conflict(existingProgram: "alerta"))
    }

    func testActivatingHooksWithAThirdPartyNotifyDoesNotTouchIt() throws {
        let (manager, home) = try makeManager()
        let original = "notify = [\"alerta\"]\n"
        try TempHome.write(original, to: CodexAdapter.configTomlURL(in: home))
        try manager.activate(.cliHooks, for: .codex)
        XCTAssertEqual(try String(contentsOf: CodexAdapter.configTomlURL(in: home), encoding: .utf8), original)
        XCTAssertEqual(manager.integrationState(for: .codex, mode: .cliHooks), .installed)
    }

    func testUnsupportedModesAreRejectedWithoutChanges() throws {
        let (manager, home) = try makeManager()
        XCTAssertThrowsError(try manager.activate(.ideExtension, for: .codex)) {
            XCTAssertEqual($0 as? CodexIntegrationError, .unsupportedMode(.ideExtension))
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: CodexAdapter.codexDirectory(in: home).path))
    }

    func testNotifyUninstallRemovesTheScriptWhenNothingElseUsesIt() throws {
        let (manager, home) = try makeManager()
        try manager.activate(.alternativeCommand, for: .codex)
        let notify = try XCTUnwrap(manager.modeInstaller(for: .codex, mode: .alternativeCommand))
        try notify.uninstall()
        XCTAssertFalse(FileManager.default.fileExists(atPath: CodexAdapter.forwarderScriptURL(in: home).path))
    }

    func testNotifyUninstallKeepsTheScriptWhenHooksStillReferenceIt() throws {
        let (manager, home) = try makeManager()
        try manager.activate(.cliHooks, for: .codex)
        let notify = try XCTUnwrap(manager.modeInstaller(for: .codex, mode: .alternativeCommand))
        try notify.uninstall()
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: CodexAdapter.forwarderScriptURL(in: home).path))
    }
}
