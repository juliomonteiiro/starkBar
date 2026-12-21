import XCTest
@testable import StarkBarCore

final class HookConfigurationTests: XCTestCase {
    func testInstallPreservesExistingClaudeSettingsAndHooks() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        try TempHome.write("""
        {"theme":"auto","hooks":{"Stop":[{"hooks":[{"type":"command","command":"echo keep"}]}]}}
        """, to: manager.claudeSettingsURL)

        try manager.install()

        let object = try TempHome.readObject(manager.claudeSettingsURL)
        XCTAssertEqual(object["theme"] as? String, "auto")
        let stopGroups = (object["hooks"] as! [String: Any])["Stop"] as! [[String: Any]]
        XCTAssertEqual(stopGroups.count, 2)
        XCTAssertTrue(manager.claudeHooksInstalled())
        XCTAssertTrue(manager.cursorHooksInstalled())
    }

    func testUninstallRemovesOnlyOwnHooks() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        try TempHome.write("""
        {"theme":"auto","hooks":{"Stop":[{"hooks":[{"type":"command","command":"echo keep"}]}]}}
        """, to: manager.claudeSettingsURL)

        try manager.install()
        try manager.uninstall()

        let object = try TempHome.readObject(manager.claudeSettingsURL)
        let stopGroups = (object["hooks"] as! [String: Any])["Stop"] as! [[String: Any]]
        XCTAssertEqual(stopGroups.count, 1)
        XCTAssertFalse(manager.claudeHooksInstalled())
        XCTAssertFalse(manager.cursorHooksInstalled())
        XCTAssertEqual(object["theme"] as? String, "auto")
    }

    func testUninstallKeepsThirdPartyHandlerInsideSameGroup() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        try TempHome.write("""
        {"hooks":{"Stop":[{"matcher":"*","hooks":[
          {"type":"command","command":"echo third-party"},
          {"type":"http","url":"http://127.0.0.1:53777/v1/hooks/claude","headers":{"X-StarkBar-Hook":"starkbar"}},
          {"type":"http","url":"http://127.0.0.1:53777/v1/hooks/claude/extra"}
        ]}]}}
        """, to: manager.claudeSettingsURL)

        try manager.uninstall()

        let groups = ((try TempHome.readObject(manager.claudeSettingsURL))["hooks"] as! [String: Any])["Stop"] as! [[String: Any]]
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0]["matcher"] as? String, "*")
        let handlers = groups[0]["hooks"] as! [[String: Any]]
        XCTAssertEqual(handlers.count, 2)
        XCTAssertEqual(handlers[0]["command"] as? String, "echo third-party")
        XCTAssertEqual(handlers[1]["url"] as? String, "http://127.0.0.1:53777/v1/hooks/claude/extra")
    }

    func testUninstallRemovesEmptyGroupsAndKeepsCursorThirdParty() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        try TempHome.write("""
        {"version":1,"hooks":{"stop":[
          {"command":"echo starkbar-forward-event"},
          {"command":"./hooks/starkbar-forward-event.sh cursor"},
          {"command":"STARKBAR_PORT=54000 ./hooks/starkbar-forward-event.sh cursor"}
        ],"sessionEnd":[{"command":"./hooks/starkbar-forward-event.sh cursor"}]}}
        """, to: manager.cursorHooksURL)

        try manager.uninstall()

        let hooks = (try TempHome.readObject(manager.cursorHooksURL))["hooks"] as! [String: Any]
        XCTAssertNil(hooks["sessionEnd"])
        let stop = hooks["stop"] as! [[String: Any]]
        XCTAssertEqual(stop.compactMap { $0["command"] as? String }, ["echo starkbar-forward-event"])
    }

    func testInstallMigratesLegacyHooksAndScript() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        let legacyScript = home.appendingPathComponent(".cursor/hooks/jarvis-forward-event.sh")
        try TempHome.write("#!/bin/zsh", to: legacyScript)
        try TempHome.write("""
        {"version":1,"hooks":{"stop":[{"command":"echo keep"},{"command":"./hooks/jarvis-forward-event.sh cursor"}]}}
        """, to: manager.cursorHooksURL)

        XCTAssertFalse(manager.cursorHooksInstalled())
        XCTAssertTrue(manager.needsReinstall)
        try manager.install()

        let stop = ((try TempHome.readObject(manager.cursorHooksURL))["hooks"] as! [String: Any])["stop"] as! [[String: Any]]
        let commands = stop.compactMap { $0["command"] as? String }
        XCTAssertEqual(commands.count, 2)
        XCTAssertFalse(commands.contains { $0.contains("jarvis-forward-event") })
        XCTAssertTrue(commands.contains { $0.contains("starkbar-forward-event") })
        XCTAssertFalse(FileManager.default.fileExists(atPath: legacyScript.path))
        XCTAssertFalse(manager.needsReinstall)
    }

    func testInstallSubscribesToFailureAndSubagentEventsInBothAgents() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        try manager.install()

        let claudeHooks = Set(((try TempHome.readObject(manager.claudeSettingsURL))["hooks"] as! [String: Any]).keys)
        XCTAssertTrue(claudeHooks.isSuperset(of: ["PostToolUseFailure", "SubagentStart", "SubagentStop"]))
        let cursorHooks = Set(((try TempHome.readObject(manager.cursorHooksURL))["hooks"] as! [String: Any]).keys)
        XCTAssertTrue(cursorHooks.isSuperset(of: ["postToolUseFailure", "subagentStart", "subagentStop"]))
    }

    func testInstallRegistersInterruptAsAnHTTPHookInTheClaudeGroupFormat() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        try manager.install()

        let hooks = (try TempHome.readObject(manager.claudeSettingsURL))["hooks"] as! [String: Any]
        let interrupt = hooks["Interrupt"] as! [[String: Any]]
        XCTAssertEqual(interrupt.count, 1)
        let handlers = interrupt[0]["hooks"] as! [[String: Any]]
        XCTAssertEqual(handlers.count, 1)
        XCTAssertEqual(handlers[0]["type"] as? String, "http")
        XCTAssertEqual(handlers[0]["url"] as? String, "http://127.0.0.1:53777/v1/hooks/claude")
        XCTAssertEqual((handlers[0]["headers"] as? [String: String])?["X-StarkBar-Hook"], "starkbar")
        XCTAssertEqual(hooks.count, HookEntryCatalog.claudeEvents.count)
        XCTAssertTrue(HookEntryCatalog.claudeEvents.contains("Interrupt"))
        XCTAssertFalse(HookEntryCatalog.cursorEvents.contains("Interrupt"))
    }

    func testInstallationWithoutInterruptCountsAsOutdatedUntilReinstalled() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        try manager.install()
        XCTAssertTrue(manager.claudeHooksInstalled())

        var root = try TempHome.readObject(manager.claudeSettingsURL)
        var hooks = root["hooks"] as! [String: Any]
        hooks.removeValue(forKey: "Interrupt")
        root["hooks"] = hooks
        try JSONSerialization.data(withJSONObject: root).write(to: manager.claudeSettingsURL)

        XCTAssertFalse(manager.claudeHooksInstalled())
        try manager.install()
        XCTAssertTrue(manager.claudeHooksInstalled())
        XCTAssertNotNil(((try TempHome.readObject(manager.claudeSettingsURL))["hooks"] as! [String: Any])["Interrupt"])
    }

    func testUninstallRemovesInterruptButKeepsThirdPartyInterruptHandlers() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        try TempHome.write("""
        {"hooks":{"Interrupt":[{"matcher":"user","hooks":[{"type":"command","command":"echo keep"}]}]}}
        """, to: manager.claudeSettingsURL)
        try manager.install()
        try manager.uninstall()

        let hooks = (try TempHome.readObject(manager.claudeSettingsURL))["hooks"] as! [String: Any]
        let interrupt = hooks["Interrupt"] as! [[String: Any]]
        XCTAssertEqual(interrupt.count, 1)
        XCTAssertEqual(interrupt[0]["matcher"] as? String, "user")
        XCTAssertEqual(hooks.count, 1)
    }

    func testPreviewListsInterruptAndItsMinimumClaudeVersion() throws {
        let home = try TempHome.make(for: self)
        let summary = TempHome.makeManager(home: home).preview().summary
        XCTAssertTrue(summary.contains("Interrupt"))
        XCTAssertTrue(summary.contains(HookEntryCatalog.claudeInterruptMinimumVersion))
        XCTAssertEqual(HookEntryCatalog.claudeInterruptMinimumVersion, "2.1.335")
    }

    func testInvalidJSONIsNeverOverwrittenAndAbortsBeforeAnyWrite() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        try TempHome.write("{ not json", to: manager.cursorHooksURL)
        let claudeOriginal = #"{"theme":"keep"}"#
        try TempHome.write(claudeOriginal, to: manager.claudeSettingsURL)

        XCTAssertThrowsError(try manager.install()) { error in
            XCTAssertEqual(error as? HookConfigurationError, .invalidJSON(manager.cursorHooksURL.path))
        }

        XCTAssertEqual(try String(contentsOf: manager.cursorHooksURL, encoding: .utf8), "{ not json")
        XCTAssertEqual(try String(contentsOf: manager.claudeSettingsURL, encoding: .utf8), claudeOriginal)
        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.cursorScriptURL.path))
        XCTAssertTrue(TempHome.backups(in: manager, prefix: "").isEmpty)
        XCTAssertThrowsError(try manager.uninstall())
        XCTAssertEqual(try String(contentsOf: manager.cursorHooksURL, encoding: .utf8), "{ not json")
    }

    func testJSONThatIsNotAnObjectIsRejected() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        try TempHome.write("[1,2,3]", to: manager.claudeSettingsURL)

        XCTAssertThrowsError(try manager.install())
        XCTAssertEqual(try String(contentsOf: manager.claudeSettingsURL, encoding: .utf8), "[1,2,3]")
    }

    func testUnexpectedHooksTypesAbortInstall() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)

        try TempHome.write(#"{"hooks":"nope"}"#, to: manager.claudeSettingsURL)
        XCTAssertThrowsError(try manager.install()) { error in
            XCTAssertEqual(error as? HookConfigurationError, .unexpectedStructure(manager.claudeSettingsURL.path))
        }

        try TempHome.write(#"{"hooks":{"Stop":{"hooks":[]}}}"#, to: manager.claudeSettingsURL)
        XCTAssertThrowsError(try manager.install())
        XCTAssertEqual(try String(contentsOf: manager.claudeSettingsURL, encoding: .utf8), #"{"hooks":{"Stop":{"hooks":[]}}}"#)
        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.cursorHooksURL.path))
    }

    func testInstallFailsWhenBundledForwarderIsMissing() throws {
        let home = try TempHome.make(for: self)
        let withoutForwarder = HookConfigurationManager(homeDirectory: home, bundledForwarder: nil)
        XCTAssertThrowsError(try withoutForwarder.install()) { error in
            XCTAssertEqual(error as? HookConfigurationError, .forwarderMissing)
        }

        let missingFile = HookConfigurationManager(
            homeDirectory: home,
            bundledForwarder: home.appendingPathComponent("does-not-exist.sh")
        )
        XCTAssertThrowsError(try missingFile.install())
        XCTAssertFalse(FileManager.default.fileExists(atPath: withoutForwarder.claudeSettingsURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: withoutForwarder.cursorHooksURL.path))
    }

    func testInstallIsIdempotentAndDoesNotBackUpWhenNothingChanged() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        try TempHome.write(#"{"theme":"auto"}"#, to: manager.claudeSettingsURL)

        try manager.install()
        let firstClaude = try Data(contentsOf: manager.claudeSettingsURL)
        let firstCursor = try Data(contentsOf: manager.cursorHooksURL)
        let backupsAfterFirst = TempHome.backups(in: manager, prefix: "")
        XCTAssertEqual(backupsAfterFirst.count, 1)

        try manager.install()

        XCTAssertEqual(try Data(contentsOf: manager.claudeSettingsURL), firstClaude)
        XCTAssertEqual(try Data(contentsOf: manager.cursorHooksURL), firstCursor)
        XCTAssertEqual(TempHome.backups(in: manager, prefix: ""), backupsAfterFirst)
        XCTAssertFalse(manager.needsReinstall)
    }

    func testUninstallWithoutOwnHooksDoesNotWriteOrBackUp() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        let original = #"{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"echo keep"}]}]}}"#
        try TempHome.write(original, to: manager.claudeSettingsURL)

        try manager.uninstall()

        XCTAssertEqual(try String(contentsOf: manager.claudeSettingsURL, encoding: .utf8), original)
        XCTAssertTrue(TempHome.backups(in: manager, prefix: "").isEmpty)
    }

    func testBackupsAreUniquePrivateAndPruned() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home, backupLimit: 2)

        for index in 0..<4 {
            try TempHome.write(#"{"round":\#(index)}"#, to: manager.claudeSettingsURL)
            try manager.install()
        }

        let claudeBackups = TempHome.backups(in: manager, prefix: "claude-settings-2")
        XCTAssertEqual(claudeBackups.count, 2)
        XCTAssertEqual(Set(claudeBackups).count, 2)
        for name in claudeBackups {
            let attributes = try FileManager.default.attributesOfItem(atPath: manager.backupDirectory.appendingPathComponent(name).path)
            XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600)
        }
        let newest = try Data(contentsOf: manager.backupDirectory.appendingPathComponent(claudeBackups.last!))
        XCTAssertEqual(String(data: newest, encoding: .utf8), #"{"round":3}"#)
    }

    func testInstallWritesThroughSymlinkWithoutReplacingIt() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        let realDirectory = home.appendingPathComponent("dotfiles")
        let realFile = realDirectory.appendingPathComponent("claude-settings.json")
        try TempHome.write(#"{"theme":"linked"}"#, to: realFile)
        try FileManager.default.createDirectory(at: manager.claudeSettingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: manager.claudeSettingsURL, withDestinationURL: realFile)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: realFile.path)

        try manager.install()

        XCTAssertEqual(
            try FileManager.default.destinationOfSymbolicLink(atPath: manager.claudeSettingsURL.path),
            realFile.path
        )
        let object = try TempHome.readObject(realFile)
        XCTAssertEqual(object["theme"] as? String, "linked")
        XCTAssertNotNil(object["hooks"])
        let attributes = try FileManager.default.attributesOfItem(atPath: realFile.path)
        XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600)
        XCTAssertTrue(manager.claudeHooksInstalled())
    }

    func testOutputDoesNotEscapeSlashes() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        try manager.install()

        let text = try String(contentsOf: manager.claudeSettingsURL, encoding: .utf8)
        XCTAssertTrue(text.contains("http://127.0.0.1:53777/v1/hooks/claude"))
        XCTAssertFalse(text.contains("\\/"))
    }

    func testFailureOnSecondTargetRollsBackFirst() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        let claudeOriginal = #"{"theme":"original"}"#
        try TempHome.write(claudeOriginal, to: manager.claudeSettingsURL)
        try TempHome.write(#"{"version":1,"hooks":{}}"#, to: manager.cursorHooksURL)
        try FileManager.default.createDirectory(at: manager.cursorScriptURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let cursorDirectory = manager.cursorHooksURL.deletingLastPathComponent()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: cursorDirectory.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: cursorDirectory.path) }

        XCTAssertThrowsError(try manager.install())

        XCTAssertEqual(try String(contentsOf: manager.claudeSettingsURL, encoding: .utf8), claudeOriginal)
        XCTAssertEqual(try String(contentsOf: manager.cursorHooksURL, encoding: .utf8), #"{"version":1,"hooks":{}}"#)
        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.cursorScriptURL.path))
    }

    func testInstalledRequiresScriptAndAllEvents() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        try manager.install()
        XCTAssertTrue(manager.cursorHooksInstalled())

        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: manager.cursorScriptURL.path)
        XCTAssertFalse(manager.cursorHooksInstalled())
        try FileManager.default.removeItem(at: manager.cursorScriptURL)
        XCTAssertFalse(manager.cursorHooksInstalled())

        try manager.install()
        XCTAssertTrue(manager.cursorHooksInstalled())

        var object = try TempHome.readObject(manager.cursorHooksURL)
        var hooks = object["hooks"] as! [String: Any]
        hooks["afterAgentThought"] = nil
        object["hooks"] = hooks
        try JSONSerialization.data(withJSONObject: object).write(to: manager.cursorHooksURL)
        XCTAssertFalse(manager.cursorHooksInstalled())

        var claude = try TempHome.readObject(manager.claudeSettingsURL)
        var claudeHooks = claude["hooks"] as! [String: Any]
        claudeHooks["Stop"] = nil
        claude["hooks"] = claudeHooks
        try JSONSerialization.data(withJSONObject: claude).write(to: manager.claudeSettingsURL)
        XCTAssertFalse(manager.claudeHooksInstalled())
    }

    func testCustomPortIsWrittenToBothAgentsAndFlagsOutdatedInstall() throws {
        let home = try TempHome.make(for: self)
        let original = TempHome.makeManager(home: home, port: 53_777)
        try original.install()
        XCTAssertFalse(original.needsReinstall)

        let changed = TempHome.makeManager(home: home, port: 54_321)
        XCTAssertTrue(changed.needsReinstall)
        XCTAssertTrue(changed.preview().needsReinstall)
        XCTAssertTrue(changed.preview().summary.contains("desatualizada"))

        try changed.install()

        XCTAssertFalse(changed.needsReinstall)
        let cursor = ((try TempHome.readObject(changed.cursorHooksURL))["hooks"] as! [String: Any])["stop"] as! [[String: Any]]
        XCTAssertEqual(cursor.count, 1)
        XCTAssertEqual(cursor[0]["command"] as? String, "STARKBAR_PORT=54321 ./hooks/starkbar-forward-event.sh cursor")
        let claude = ((try TempHome.readObject(changed.claudeSettingsURL))["hooks"] as! [String: Any])["Stop"] as! [[String: Any]]
        XCTAssertEqual(claude.count, 1)
        let handler = (claude[0]["hooks"] as! [[String: Any]])[0]
        XCTAssertEqual(handler["url"] as? String, "http://127.0.0.1:54321/v1/hooks/claude")
        XCTAssertEqual((handler["headers"] as? [String: String])?["X-StarkBar-Hook"], "starkbar")
    }

    func testOutdatedForwarderCopyIsDetected() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        try manager.install()
        try Data("#!/bin/zsh\necho old\n".utf8).write(to: manager.cursorScriptURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: manager.cursorScriptURL.path)

        XCTAssertTrue(manager.needsReinstall)
        try manager.install()
        XCTAssertFalse(manager.needsReinstall)
    }
}
