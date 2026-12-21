import XCTest
@testable import StarkBarCore

final class CodexHooksInstallTests: XCTestCase {
    private func makeManager(port: Int = 53_777) throws -> (HookConfigurationManager, URL) {
        let home = try TempHome.make(for: self)
        return (TempHome.makeManager(home: home, port: port), home)
    }

    private func hooksURL(_ home: URL) -> URL {
        CodexAdapter.configurationURL(in: home)
    }

    private func handlers(_ root: [String: Any], event: String) -> [[String: Any]] {
        let groups = (root["hooks"] as? [String: Any])?[event] as? [[String: Any]] ?? []
        return groups.flatMap { $0["hooks"] as? [[String: Any]] ?? [] }
    }

    func testInstallWritesEveryEventAsACommandHandlerAndTheForwarder() throws {
        let (manager, home) = try makeManager()
        try manager.install(targets: [.codex])

        let root = try TempHome.readObject(hooksURL(home))
        for event in HookEntryCatalog.codexEvents {
            let found = handlers(root, event: event)
            XCTAssertEqual(found.count, 1, event)
            XCTAssertEqual(found.first?["type"] as? String, "command")
            XCTAssertEqual(found.first?["command"] as? String, #""$HOME/.codex/hooks/starkbar-forward-event.sh" codex"#)
            XCTAssertEqual(found.first?["timeout"] as? Int, 2)
        }
        let script = CodexAdapter.forwarderScriptURL(in: home)
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: script.path))
        XCTAssertEqual(manager.status(for: .codex).isInstalled, true)
        XCTAssertFalse(manager.status(for: .codex).isOutdated)
        XCTAssertFalse(manager.needsReinstall)
        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.claudeSettingsURL.path))
    }

    func testNonDefaultPortIsPrefixedAndRecognisedAsOurs() throws {
        let (manager, home) = try makeManager(port: 54_001)
        try manager.install(targets: [.codex])
        let root = try TempHome.readObject(hooksURL(home))
        XCTAssertEqual(
            handlers(root, event: "Stop").first?["command"] as? String,
            #"STARKBAR_PORT=54001 "$HOME/.codex/hooks/starkbar-forward-event.sh" codex"#
        )
        XCTAssertTrue(manager.status(for: .codex).isInstalled)
    }

    func testThirdPartyHooksAndTopLevelFieldsArePreservedAndRemovalIsClean() throws {
        let (manager, home) = try makeManager()
        try TempHome.write(#"""
        {"description":"meus hooks","hooks":{
          "PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"python3 ~/.codex/hooks/policy.py","timeout":30}]}],
          "Stop":[{"hooks":[{"type":"command","command":"echo done"},{"type":"mcp_tool","server":"s","tool":"t"}]}],
          "PreCompact":[{"hooks":[{"type":"command","command":"echo compact"}]}]
        }}
        """#, to: hooksURL(home))

        try manager.install(targets: [.codex])
        var root = try TempHome.readObject(hooksURL(home))
        XCTAssertEqual(root["description"] as? String, "meus hooks")
        XCTAssertEqual(handlers(root, event: "PreToolUse").count, 2)
        XCTAssertEqual(handlers(root, event: "Stop").count, 3)
        XCTAssertEqual(handlers(root, event: "PreCompact").count, 1)

        try manager.uninstall(targets: [.codex])
        root = try TempHome.readObject(hooksURL(home))
        XCTAssertEqual(root["description"] as? String, "meus hooks")
        XCTAssertEqual(handlers(root, event: "PreToolUse").map { $0["command"] as? String }, ["python3 ~/.codex/hooks/policy.py"])
        XCTAssertEqual(handlers(root, event: "Stop").count, 2)
        XCTAssertEqual(handlers(root, event: "PreCompact").count, 1)
        XCTAssertEqual(handlers(root, event: "SessionStart").count, 0)
        XCTAssertFalse(manager.status(for: .codex).isInstalled)
        XCTAssertFalse(FileManager.default.fileExists(atPath: CodexAdapter.forwarderScriptURL(in: home).path))
    }

    func testUninstallOnAFreshHomeLeavesNoHooksKey() throws {
        let (manager, home) = try makeManager()
        try manager.install(targets: [.codex])
        try manager.uninstall(targets: [.codex])
        let root = try TempHome.readObject(hooksURL(home))
        XCTAssertNil(root["hooks"])
    }

    func testInstallIsIdempotent() throws {
        let (manager, home) = try makeManager()
        try manager.install(targets: [.codex])
        let first = try Data(contentsOf: hooksURL(home))
        let backupsAfterFirst = TempHome.backups(in: manager, prefix: "codex-hooks")
        try manager.install(targets: [.codex])
        XCTAssertEqual(try Data(contentsOf: hooksURL(home)), first)
        XCTAssertEqual(TempHome.backups(in: manager, prefix: "codex-hooks"), backupsAfterFirst)
    }

    func testBackupIsCreatedWithOwnerOnlyPermissions() throws {
        let (manager, home) = try makeManager()
        try TempHome.write(#"{"hooks":{}}"#, to: hooksURL(home))
        try manager.install(targets: [.codex])
        let backups = TempHome.backups(in: manager, prefix: "codex-hooks")
        XCTAssertEqual(backups.count, 1)
        let path = manager.backupDirectory.appendingPathComponent(try XCTUnwrap(backups.first)).path
        let attributes = try FileManager.default.attributesOfItem(atPath: path)
        XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600)
    }

    func testChangingThePortMakesTheInstallationOutdatedUntilReinstalled() throws {
        let (_, home) = try makeManager()
        try TempHome.makeManager(home: home, port: 53_777).install(targets: [.codex])
        let moved = TempHome.makeManager(home: home, port: 54_321)
        XCTAssertTrue(moved.status(for: .codex).isOutdated)
        XCTAssertTrue(moved.needsReinstall)
        try moved.install(targets: [.codex])
        XCTAssertFalse(moved.status(for: .codex).isOutdated)
        let root = try TempHome.readObject(hooksURL(home))
        XCTAssertEqual(handlers(root, event: "Stop").count, 1)
    }

    func testStaleForwarderMakesTheInstallationOutdated() throws {
        let (manager, home) = try makeManager()
        try manager.install(targets: [.codex])
        try Data("#!/bin/zsh\n".utf8).write(to: CodexAdapter.forwarderScriptURL(in: home))
        XCTAssertTrue(manager.status(for: .codex).isOutdated)
        try manager.install(targets: [.codex])
        XCTAssertFalse(manager.status(for: .codex).isOutdated)
    }

    func testSymlinkedHooksFileIsWrittenThroughAndTheLinkIsKept() throws {
        let (manager, home) = try makeManager()
        let target = home.appendingPathComponent("dotfiles/codex-hooks.json")
        try TempHome.write(#"{"description":"versionado"}"#, to: target)
        try FileManager.default.createDirectory(at: hooksURL(home).deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: hooksURL(home), withDestinationURL: target)

        try manager.install(targets: [.codex])

        XCTAssertNotNil(try? FileManager.default.destinationOfSymbolicLink(atPath: hooksURL(home).path))
        let root = try TempHome.readObject(target)
        XCTAssertEqual(root["description"] as? String, "versionado")
        XCTAssertEqual(handlers(root, event: "SessionStart").count, 1)
    }

    func testExistingFilePermissionsAreKept() throws {
        let (manager, home) = try makeManager()
        try TempHome.write("{}", to: hooksURL(home))
        try FileManager.default.setAttributes([.posixPermissions: 0o640], ofItemAtPath: hooksURL(home).path)
        try manager.install(targets: [.codex])
        let attributes = try FileManager.default.attributesOfItem(atPath: hooksURL(home).path)
        XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o640)
    }

    func testInvalidHooksFileFailsBeforeAnyWriteAndOtherAgentsAreUntouched() throws {
        let (manager, home) = try makeManager()
        try TempHome.write("{ not json", to: hooksURL(home))
        XCTAssertThrowsError(try manager.install(targets: [.claudeCode, .codex])) {
            XCTAssertEqual($0 as? HookConfigurationError, .invalidJSON(hooksURL(home).path))
        }
        XCTAssertEqual(try String(contentsOf: hooksURL(home), encoding: .utf8), "{ not json")
        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.claudeSettingsURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: CodexAdapter.forwarderScriptURL(in: home).path))
    }

    func testUnexpectedHooksShapeIsRejectedWithoutChanges() throws {
        let (manager, home) = try makeManager()
        try TempHome.write(#"{"hooks":{"Stop":"nope"}}"#, to: hooksURL(home))
        XCTAssertThrowsError(try manager.install(targets: [.codex]))
        XCTAssertEqual(try String(contentsOf: hooksURL(home), encoding: .utf8), #"{"hooks":{"Stop":"nope"}}"#)
    }

    func testMissingBundledForwarderFailsBeforeWritingTheConfiguration() throws {
        let home = try TempHome.make(for: self)
        let manager = HookConfigurationManager(homeDirectory: home, port: 53_777, bundledForwarder: nil)
        XCTAssertThrowsError(try manager.install(targets: [.codex])) {
            XCTAssertEqual($0 as? HookConfigurationError, .forwarderMissing)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: hooksURL(home).path))
    }

    func testPreviewAndStatusExposeCodexWithTheTrustNotice() throws {
        let (manager, _) = try makeManager()
        let preview = manager.preview()
        XCTAssertTrue(preview.status(for: .codex)?.isAvailable == true)
        XCTAssertTrue(preview.summary.contains("Codex CLI"))
        XCTAssertTrue(preview.summary.contains("/hooks"))
    }

    func testHooksFromAnotherAgentWithTheSameShapeAreNotMistakenForOurs() {
        let foreign: [String: Any] = ["type": "command", "command": #""$HOME/.codex/hooks/starkbar-forward-event.sh" gemini"#]
        XCTAssertFalse(HookEntryCatalog.isCodexHandler(foreign))
        XCTAssertFalse(HookEntryCatalog.isCodexHandler(["type": "http", "command": #""$HOME/.codex/hooks/starkbar-forward-event.sh" codex"#]))
        XCTAssertTrue(HookEntryCatalog.isCodexHandler(["type": "command", "command": #"STARKBAR_PORT=1234 "$HOME/.codex/hooks/starkbar-forward-event.sh" codex"#]))
    }
}
