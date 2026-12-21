import XCTest
@testable import StarkBarCore

final class HookConfigurationEdgeCaseTests: XCTestCase {
    private let legacyClaudeHandler = #"{"type":"http","url":"http://localhost:1/jarvis","headers":{"X-Jarvis-Hook":"jarvis-claude-touchbar"}}"#

    func testInstallReplacesTheLegacyJarvisHeaderHandlerAndKeepsThirdParties() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        try TempHome.write("""
        {"hooks":{"Stop":[{"hooks":[\(legacyClaudeHandler),{"type":"command","command":"echo keep"}]}]}}
        """, to: manager.claudeSettingsURL)

        XCTAssertFalse(manager.claudeHooksInstalled())
        try manager.install()

        let text = try String(contentsOf: manager.claudeSettingsURL, encoding: .utf8)
        XCTAssertFalse(text.contains("X-Jarvis-Hook"))
        XCTAssertFalse(text.contains("jarvis-claude-touchbar"))
        XCTAssertTrue(text.contains("echo keep"))
        XCTAssertTrue(text.contains("X-StarkBar-Hook"))
        XCTAssertTrue(manager.claudeHooksInstalled())
    }

    func testUninstallAlsoRemovesTheLegacyJarvisHeaderHandler() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        try TempHome.write("""
        {"hooks":{"Stop":[{"hooks":[\(legacyClaudeHandler)]}],"Notification":[{"hooks":[{"type":"command","command":"echo keep"}]}]}}
        """, to: manager.claudeSettingsURL)

        try manager.uninstall()

        let hooks = try XCTUnwrap(try TempHome.readObject(manager.claudeSettingsURL)["hooks"] as? [String: Any])
        XCTAssertNil(hooks["Stop"], "grupo que ficou vazio some")
        XCTAssertNotNil(hooks["Notification"])
    }

    func testCursorVersionIsPreservedAndDefaultsToOneWhenAbsent() throws {
        let preserved = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: preserved)
        try TempHome.write(#"{"version":2,"hooks":{"stop":[{"command":"echo keep"}]}}"#, to: manager.cursorHooksURL)
        try manager.install()
        XCTAssertEqual(try TempHome.readObject(manager.cursorHooksURL)["version"] as? Int, 2)

        let fresh = try TempHome.make(for: self)
        let freshManager = TempHome.makeManager(home: fresh)
        try freshManager.install()
        XCTAssertEqual(try TempHome.readObject(freshManager.cursorHooksURL)["version"] as? Int, 1)

        try TempHome.write(#"{"hooks":{}}"#, to: freshManager.cursorHooksURL)
        try freshManager.install()
        XCTAssertEqual(try TempHome.readObject(freshManager.cursorHooksURL)["version"] as? Int, 1)
    }

    func testPreviewDescribesTargetsEventsAndInstallState() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home, port: 54_321)

        let before = manager.preview()
        XCTAssertEqual(before.claudeSettingsPath, home.appendingPathComponent(".claude/settings.json").path)
        XCTAssertEqual(before.cursorHooksPath, home.appendingPathComponent(".cursor/hooks.json").path)
        XCTAssertEqual(before.cursorScriptPath, home.appendingPathComponent(".cursor/hooks/starkbar-forward-event.sh").path)
        XCTAssertFalse(before.claudeAlreadyInstalled)
        XCTAssertFalse(before.cursorAlreadyInstalled)
        XCTAssertFalse(before.needsReinstall)
        XCTAssertTrue(before.summary.contains("127.0.0.1:54321"))
        XCTAssertTrue(before.summary.contains("eventos (\(HookEntryCatalog.claudeEvents.count))"))
        for event in HookEntryCatalog.claudeEvents {
            XCTAssertTrue(before.summary.contains(event), event)
        }
        XCTAssertTrue(before.summary.contains(HookEntryCatalog.claudeInterruptMinimumVersion))
        XCTAssertEqual(before.summary.components(separatedBy: "instalado: não").count - 1, AgentCatalog.installableSources.count)
        XCTAssertFalse(before.summary.contains("desatualizada"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.claudeSettingsURL.path), "preview nunca grava")

        try manager.install()
        let after = manager.preview()
        XCTAssertTrue(after.claudeAlreadyInstalled)
        XCTAssertTrue(after.cursorAlreadyInstalled)
        XCTAssertEqual(after.summary.components(separatedBy: "instalado: sim").count - 1, AgentCatalog.installableSources.count)

        let otherPort = TempHome.makeManager(home: home, port: 54_322).preview()
        XCTAssertTrue(otherPort.needsReinstall)
        XCTAssertTrue(otherPort.summary.contains("desatualizada"))
    }

    func testUninstallWithAllFilesMissingSucceedsWithoutCreatingAnything() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)

        XCTAssertNoThrow(try manager.uninstall())

        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.claudeSettingsURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.cursorHooksURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.cursorScriptURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.backupDirectory.path))
    }

    func testUninstallWithOnlyOneConfigPresentLeavesTheOtherAbsent() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        try TempHome.write(#"{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"echo keep"}]}]}}"#, to: manager.claudeSettingsURL)
        let before = try Data(contentsOf: manager.claudeSettingsURL)

        try manager.uninstall()

        XCTAssertEqual(try Data(contentsOf: manager.claudeSettingsURL), before, "nada nosso: arquivo intacto")
        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.cursorHooksURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.backupDirectory.path))
    }

    func testUninstallRemovesTheForwarderScriptWhenOnlyTheScriptRemains() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        try manager.install()
        try FileManager.default.removeItem(at: manager.cursorHooksURL)

        XCTAssertNoThrow(try manager.uninstall())
        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.cursorScriptURL.path))
    }
}
