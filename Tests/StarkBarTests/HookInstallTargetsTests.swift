import XCTest
@testable import StarkBarCore

final class HookInstallTargetsTests: XCTestCase {
    private func makeManager() throws -> HookConfigurationManager {
        TempHome.makeManager(home: try TempHome.make(for: self))
    }

    func testInstallingOnlyClaudeLeavesCursorUntouched() throws {
        let manager = try makeManager()
        try manager.install(targets: [.claudeCode])

        XCTAssertTrue(manager.claudeHooksInstalled())
        XCTAssertFalse(manager.cursorHooksInstalled())
        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.cursorHooksURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.cursorScriptURL.path))
    }

    func testInstallingOnlyCursorWritesTheForwarderAndLeavesClaudeUntouched() throws {
        let manager = try makeManager()
        try manager.install(targets: [.cursor])

        XCTAssertTrue(manager.cursorHooksInstalled())
        XCTAssertFalse(manager.claudeHooksInstalled())
        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.claudeSettingsURL.path))
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: manager.cursorScriptURL.path))
    }

    func testDefaultTargetsInstallEverythingLikeBefore() throws {
        let manager = try makeManager()
        try manager.install()
        XCTAssertTrue(manager.claudeHooksInstalled())
        XCTAssertTrue(manager.cursorHooksInstalled())
        try manager.uninstall()
        XCTAssertFalse(manager.claudeHooksInstalled())
        XCTAssertFalse(manager.cursorHooksInstalled())
    }

    func testUninstallingOneTargetKeepsTheOtherAndForeignEntries() throws {
        let manager = try makeManager()
        try TempHome.write(#"{"theme":"dark","hooks":{"Stop":[{"hooks":[{"type":"command","command":"echo meu"}]}]}}"#, to: manager.claudeSettingsURL)
        try manager.install()
        try manager.uninstall(targets: [.cursor])

        XCTAssertTrue(manager.claudeHooksInstalled())
        XCTAssertFalse(manager.cursorHooksInstalled())
        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.cursorScriptURL.path))

        try manager.uninstall(targets: [.claudeCode])
        let settings = try TempHome.readObject(manager.claudeSettingsURL)
        XCTAssertEqual(settings["theme"] as? String, "dark")
        XCTAssertTrue(String(data: try JSONSerialization.data(withJSONObject: settings), encoding: .utf8)?.contains("echo meu") == true)
    }

    func testPerTargetInstallBacksUpExistingFilesFirst() throws {
        let manager = try makeManager()
        try TempHome.write("{\"theme\":\"dark\"}", to: manager.claudeSettingsURL)
        try manager.install(targets: [.claudeCode])
        XCTAssertFalse(TempHome.backups(in: manager, prefix: "claude-settings-").isEmpty)
    }

    func testFailureInOneTargetRollsBackTheOtherAndWritesNothing() throws {
        let manager = try makeManager()
        try TempHome.write("{ not json", to: manager.cursorHooksURL)
        XCTAssertThrowsError(try manager.install(targets: AgentCatalog.installableSourceSet))
        XCTAssertFalse(manager.claudeHooksInstalled())
        XCTAssertEqual(try String(contentsOf: manager.cursorHooksURL, encoding: .utf8), "{ not json")
        XCTAssertNoThrow(try manager.install(targets: [.claudeCode]))
        XCTAssertTrue(manager.claudeHooksInstalled())
    }

    func testEmptyTargetsDoNothing() throws {
        let manager = try makeManager()
        try manager.install(targets: [])
        try manager.uninstall(targets: [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.claudeSettingsURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.backupDirectory.path))
    }

    func testStatusReportsInstalledAndForwarderVersionsForCursorOnly() throws {
        let manager = try makeManager()
        XCTAssertFalse(manager.status(for: .claudeCode).isInstalled)
        XCTAssertFalse(manager.status(for: .cursor).isInstalled)
        XCTAssertNil(manager.status(for: .cursor).installedForwarderVersion)
        XCTAssertNotNil(manager.status(for: .cursor).bundledForwarderVersion)

        try manager.install()
        let claude = manager.status(for: .claudeCode)
        let cursor = manager.status(for: .cursor)
        XCTAssertTrue(claude.isInstalled)
        XCTAssertFalse(claude.isOutdated)
        XCTAssertNil(claude.forwarderPath)
        XCTAssertEqual(claude.configurationPath, manager.claudeSettingsURL.path)
        XCTAssertTrue(cursor.isInstalled)
        XCTAssertFalse(cursor.isOutdated)
        XCTAssertEqual(cursor.forwarderPath, manager.cursorScriptURL.path)
        XCTAssertNotNil(cursor.installedForwarderVersion)
        XCTAssertEqual(cursor.installedForwarderVersion, cursor.bundledForwarderVersion)
    }

    func testAnOldForwarderMakesCursorOutdated() throws {
        let manager = try makeManager()
        try manager.install()
        let script = try String(contentsOf: manager.cursorScriptURL, encoding: .utf8)
        let old = script.replacingOccurrences(of: "\(HookEntryCatalog.forwarderVersionMarker): 2", with: "\(HookEntryCatalog.forwarderVersionMarker): 0")
        try Data(old.utf8).write(to: manager.cursorScriptURL)

        let status = manager.status(for: .cursor)
        XCTAssertTrue(status.isOutdated)
        XCTAssertEqual(status.installedForwarderVersion, "0")
        XCTAssertFalse(manager.status(for: .claudeCode).isOutdated)
        XCTAssertTrue(manager.needsReinstall)

        try manager.install(targets: [.cursor])
        XCTAssertFalse(manager.status(for: .cursor).isOutdated)
    }

    func testAPortChangeMakesClaudeOutdated() throws {
        let home = try TempHome.make(for: self)
        try TempHome.makeManager(home: home, port: 53_777).install(targets: [.claudeCode])
        let other = TempHome.makeManager(home: home, port: 54_000)
        XCTAssertTrue(other.status(for: .claudeCode).isOutdated)
    }

    func testPreviewSummaryMentionsOnlyTheChosenTargets() throws {
        let manager = try makeManager()
        let claude = manager.previewSummary(for: [.claudeCode])
        let cursor = manager.previewSummary(for: [.cursor])
        XCTAssertTrue(claude.contains(manager.claudeSettingsURL.path))
        XCTAssertFalse(claude.contains(manager.cursorHooksURL.path))
        XCTAssertTrue(cursor.contains(manager.cursorHooksURL.path))
        XCTAssertFalse(cursor.contains(manager.claudeSettingsURL.path))
    }

    func testForwarderVersionParsing() {
        XCTAssertEqual(HookEntryCatalog.forwarderVersion(in: Data("#!/bin/sh\n# starkbar-forwarder-version: 7\n".utf8)), "7")
        XCTAssertNil(HookEntryCatalog.forwarderVersion(in: Data("#!/bin/sh\n".utf8)))
    }
}
