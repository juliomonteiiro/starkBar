import XCTest
@testable import StarkBarCore

final class CopilotInstallTests: XCTestCase {
    private var home: URL!

    private func makeManager(port: Int = 53_903) throws -> HookConfigurationManager {
        home = try TempHome.make(for: self)
        return TempHome.makeManager(home: home, port: port)
    }

    private func configuration() throws -> [String: Any] {
        try TempHome.readObject(CopilotAdapter.configurationURL(in: home))
    }

    private func hooks(_ root: [String: Any]) -> [String: [[String: Any]]] {
        (root["hooks"] as? [String: [[String: Any]]]) ?? [:]
    }

    func testConfigurationLivesInTheUserHooksDirectory() throws {
        _ = try makeManager()
        XCTAssertEqual(CopilotAdapter.configurationURL(in: home).path, home.appendingPathComponent(".copilot/hooks/starkbar.json").path)
        XCTAssertEqual(CopilotAdapter.forwarderScriptURL(in: home).path, home.appendingPathComponent(".copilot/hooks/starkbar-forward-event.sh").path)
    }

    func testInstallWritesVersionedFileWithAllElevenEventsAndTheForwarder() throws {
        let manager = try makeManager()
        try manager.install(targets: [.copilot])

        let status = manager.status(for: .copilot)
        XCTAssertTrue(status.isInstalled)
        XCTAssertFalse(status.isOutdated)
        XCTAssertTrue(status.isAvailable)
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: try XCTUnwrap(status.forwarderPath)))

        let root = try configuration()
        XCTAssertEqual(root["version"] as? Int, 1)
        let installed = hooks(root)
        XCTAssertEqual(Set(installed.keys), Set(HookEntryCatalog.copilotEvents))
        for (_, entries) in installed {
            XCTAssertEqual(entries.count, 1)
            let entry = entries[0]
            XCTAssertEqual(entry["type"] as? String, "command")
            XCTAssertEqual(entry["timeoutSec"] as? Int, 5)
            XCTAssertNil(entry["url"])
            XCTAssertNil(entry["powershell"])
            XCTAssertEqual((entry["env"] as? [String: String])?["STARKBAR_HOOK"], "copilot")
            let command = try XCTUnwrap(entry["bash"] as? String)
            XCTAssertTrue(command.hasPrefix("[ -x '"))
            XCTAssertTrue(command.contains("STARKBAR_PORT=53903 "))
            XCTAssertTrue(command.hasSuffix(" copilot || echo '{}'"))
        }
    }

    func testDefaultPortOmitsThePortVariable() throws {
        let manager = try makeManager(port: Int(AppConfiguration.defaultServerPort))
        try manager.install(targets: [.copilot])
        let command = try XCTUnwrap(hooks(try configuration())["Stop"]?.first?["bash"] as? String)
        XCTAssertFalse(command.contains("STARKBAR_PORT"))
    }

    func testNoHTTPHandlerIsEverWritten() throws {
        let manager = try makeManager()
        try manager.install(targets: [.copilot])
        let text = try String(contentsOf: CopilotAdapter.configurationURL(in: home), encoding: .utf8)
        XCTAssertFalse(text.contains("\"http\""))
        XCTAssertFalse(text.contains("http://"))
    }

    func testInstallIsIdempotent() throws {
        let manager = try makeManager()
        try manager.install(targets: [.copilot])
        let first = try Data(contentsOf: CopilotAdapter.configurationURL(in: home))
        try manager.install(targets: [.copilot])
        XCTAssertEqual(first, try Data(contentsOf: CopilotAdapter.configurationURL(in: home)))
        XCTAssertTrue(TempHome.backups(in: manager, prefix: "copilot-hooks-").count <= 1)
    }

    func testInstallPreservesThirdPartyEntriesAndKeysInTheSameFile() throws {
        let manager = try makeManager()
        try TempHome.write(#"""
        {"version":1,"disableAllHooks":false,
         "hooks":{"PreToolUse":[{"type":"command","bash":"./audit.sh","timeoutSec":10}],
                  "preCompact":[{"type":"command","bash":"echo salvo"}],
                  "Stop":[{"matcher":"x","hooks":[{"type":"command","command":"echo aninhado"}]}]}}
        """#, to: CopilotAdapter.configurationURL(in: home))

        try manager.install(targets: [.copilot])

        let root = try configuration()
        XCTAssertEqual(root["disableAllHooks"] as? Bool, false)
        let installed = hooks(root)
        XCTAssertEqual(installed["PreToolUse"]?.count, 2)
        XCTAssertEqual(installed["PreToolUse"]?.first?["bash"] as? String, "./audit.sh")
        XCTAssertEqual(installed["preCompact"]?.count, 1)
        XCTAssertEqual(installed["Stop"]?.count, 2)
        XCTAssertNotNil(installed["Stop"]?.first?["hooks"])
        XCTAssertTrue(manager.status(for: .copilot).isInstalled)
    }

    func testOtherFilesInTheHooksDirectoryAreUntouched() throws {
        let manager = try makeManager()
        let neighbour = home.appendingPathComponent(".copilot/hooks/meu.json")
        let content = #"{"version":1,"hooks":{"sessionStart":[{"type":"command","bash":"echo oi"}]}}"#
        try TempHome.write(content, to: neighbour)

        try manager.install(targets: [.copilot])
        XCTAssertEqual(try String(contentsOf: neighbour, encoding: .utf8), content)
        try manager.uninstall(targets: [.copilot])
        XCTAssertEqual(try String(contentsOf: neighbour, encoding: .utf8), content)
    }

    func testBackupIsCreatedWithOwnerOnlyPermissions() throws {
        let manager = try makeManager()
        let original = #"{"version":1,"hooks":{}}"#
        try TempHome.write(original, to: CopilotAdapter.configurationURL(in: home))
        try manager.install(targets: [.copilot])

        let backups = TempHome.backups(in: manager, prefix: "copilot-hooks-")
        XCTAssertEqual(backups.count, 1)
        let path = manager.backupDirectory.appendingPathComponent(backups[0]).path
        let permissions = try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int
        XCTAssertEqual(permissions, 0o600)
        XCTAssertEqual(try String(contentsOfFile: path, encoding: .utf8), original)
    }

    func testInvalidJSONIsNeverOverwritten() throws {
        let manager = try makeManager()
        let url = CopilotAdapter.configurationURL(in: home)
        try TempHome.write("{ nao e json", to: url)

        XCTAssertThrowsError(try manager.install(targets: [.copilot])) {
            XCTAssertEqual($0 as? HookConfigurationError, .invalidJSON(url.path))
        }
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "{ nao e json")
        XCTAssertFalse(FileManager.default.fileExists(atPath: CopilotAdapter.forwarderScriptURL(in: home).path))
    }

    func testUnexpectedStructureFailsWithoutWriting() throws {
        let manager = try makeManager()
        let url = CopilotAdapter.configurationURL(in: home)
        try TempHome.write(#"{"version":1,"hooks":{"Stop":"quebrado"}}"#, to: url)
        XCTAssertThrowsError(try manager.install(targets: [.copilot]))
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), #"{"version":1,"hooks":{"Stop":"quebrado"}}"#)
    }

    func testSymlinkedFileKeepsTheLinkAndWritesToTheTarget() throws {
        let manager = try makeManager()
        let real = home.appendingPathComponent("dotfiles/copilot-hooks.json")
        try TempHome.write(#"{"version":1,"hooks":{"sessionStart":[{"type":"command","bash":"echo oi"}]}}"#, to: real)
        let link = CopilotAdapter.configurationURL(in: home)
        try FileManager.default.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)

        try manager.install(targets: [.copilot])

        XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: link.path), real.path)
        let root = try TempHome.readObject(real)
        XCTAssertEqual(Set(hooks(root).keys), Set(HookEntryCatalog.copilotEvents).union(["sessionStart"]))
        XCTAssertTrue(manager.status(for: .copilot).isInstalled)
    }

    func testRollbackRestoresTheFileWhenALaterTargetFails() throws {
        let manager = try makeManager()
        let copilotURL = CopilotAdapter.configurationURL(in: home)
        let original = #"{"version":1,"hooks":{}}"#
        try TempHome.write(original, to: copilotURL)
        try TempHome.write(#"{"hooks":"quebrado"}"#, to: CursorAdapter.configurationURL(in: home))

        XCTAssertThrowsError(try manager.install(targets: [.copilot, .cursor]))
        XCTAssertEqual(try String(contentsOf: copilotURL, encoding: .utf8), original)
        XCTAssertFalse(FileManager.default.fileExists(atPath: CopilotAdapter.forwarderScriptURL(in: home).path))
    }

    func testMissingForwarderAbortsBeforeWritingAnything() throws {
        let home = try TempHome.make(for: self)
        let manager = HookConfigurationManager(
            homeDirectory: home,
            port: 53_903,
            bundledForwarder: home.appendingPathComponent("nao-existe.sh")
        )
        XCTAssertThrowsError(try manager.install(targets: [.copilot])) {
            XCTAssertEqual($0 as? HookConfigurationError, .forwarderMissing)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: CopilotAdapter.configurationURL(in: home).path))
    }

    func testPortChangeAndStaleForwarderRequireReinstall() throws {
        let home = try TempHome.make(for: self)
        try TempHome.makeManager(home: home, port: 53_903).install(targets: [.copilot])

        let other = TempHome.makeManager(home: home, port: 53_904)
        XCTAssertTrue(other.status(for: .copilot).isOutdated)
        XCTAssertTrue(other.needsReinstall)
        XCTAssertTrue(other.preview().needsReinstall)
        try other.install(targets: [.copilot])
        XCTAssertFalse(other.status(for: .copilot).isOutdated)
        XCTAssertFalse(other.needsReinstall)

        try Data("#!/bin/zsh\n# starkbar-forwarder-version: 0\n".utf8).write(to: CopilotAdapter.forwarderScriptURL(in: home))
        XCTAssertTrue(other.status(for: .copilot).isOutdated)
    }

    func testDuplicatedOwnEntriesAreCollapsedOnReinstall() throws {
        let manager = try makeManager()
        try manager.install(targets: [.copilot])
        var root = try configuration()
        var installed = hooks(root)
        let duplicate = try XCTUnwrap(installed["Stop"]?.first)
        installed["Stop"]?.append(duplicate)
        root["hooks"] = installed
        try JSONSerialization.data(withJSONObject: root).write(to: CopilotAdapter.configurationURL(in: home))
        XCTAssertTrue(manager.status(for: .copilot).isOutdated)

        try manager.install(targets: [.copilot])
        XCTAssertEqual(hooks(try configuration())["Stop"]?.count, 1)
        XCTAssertFalse(manager.status(for: .copilot).isOutdated)
    }

    func testUninstallRemovesOnlyOurEntriesAndTheScript() throws {
        let manager = try makeManager()
        let url = CopilotAdapter.configurationURL(in: home)
        try TempHome.write(#"""
        {"version":1,"hooks":{"PreToolUse":[{"type":"command","bash":"./audit.sh"}]}}
        """#, to: url)
        try manager.install(targets: [.copilot])
        try manager.uninstall(targets: [.copilot])

        let remaining = hooks(try configuration())
        XCTAssertEqual(Set(remaining.keys), ["PreToolUse"])
        XCTAssertEqual(remaining["PreToolUse"]?.count, 1)
        XCTAssertEqual(remaining["PreToolUse"]?.first?["bash"] as? String, "./audit.sh")
        XCTAssertFalse(manager.status(for: .copilot).isInstalled)
        XCTAssertFalse(FileManager.default.fileExists(atPath: CopilotAdapter.forwarderScriptURL(in: home).path))
    }

    func testUninstallOfACleanInstallLeavesNoHooksKey() throws {
        let manager = try makeManager()
        try manager.install(targets: [.copilot])
        try manager.uninstall(targets: [.copilot])
        let root = try configuration()
        XCTAssertNil(root["hooks"])
        XCTAssertEqual(root["version"] as? Int, 1)
        XCTAssertFalse(manager.status(for: .copilot).isInstalled)
        XCTAssertFalse(manager.status(for: .copilot).isOutdated)
    }

    func testInstallingCopilotLeavesOtherAgentsUntouched() throws {
        let manager = try makeManager()
        try manager.install(targets: [.copilot])
        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.claudeSettingsURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: manager.cursorHooksURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: home.appendingPathComponent(".gemini").path))
    }

    func testPreviewDescribesTheCopilotInstallation() throws {
        let manager = try makeManager()
        let summary = manager.previewSummary(for: [.copilot])
        XCTAssertTrue(summary.contains("Copilot CLI: "))
        XCTAssertTrue(summary.contains("eventos (11)"))
        XCTAssertTrue(summary.contains("instalado: não"))
        try manager.install(targets: [.copilot])
        XCTAssertTrue(manager.previewSummary(for: [.copilot]).contains("instalado: sim"))
    }

    func testIntegrationModesExposeInstallersPerMode() throws {
        let home = try TempHome.make(for: self)
        let adapter = CopilotAdapter()
        let context = AgentInstallContext(homeDirectory: home, port: 53_903)

        XCTAssertNotNil(adapter.installation(for: .cliHooks, in: context))
        XCTAssertNotNil(adapter.installation(in: context))
        XCTAssertNil(adapter.installation(for: .manual, in: context))
        XCTAssertNil(adapter.installation(for: .ideExtension, in: context))
        XCTAssertNil(adapter.installation(for: .alternativeCommand, in: context))
        let blank = AgentInstallContext(homeDirectory: home, port: 53_903, alternativeCommand: "  ")
        XCTAssertNil(adapter.installation(for: .alternativeCommand, in: blank))
    }

    func testAlternativeCommandInstallsTheUserCommandWithoutTheForwarder() throws {
        let manager = try makeManager()
        let installation = try XCTUnwrap(manager.installation(for: .copilot, mode: .alternativeCommand, alternativeCommand: "/opt/meu/enviar copilot"))
        XCTAssertNil(installation.forwarder)

        let root = installation.prepareRoot(try installation.target.adding(to: [:]))
        let entry = try XCTUnwrap(hooks(root)["Stop"]?.first)
        XCTAssertEqual(entry["bash"] as? String, "/opt/meu/enviar copilot")
        XCTAssertTrue(HookEntryCatalog.isCopilotEntry(entry))
        XCTAssertTrue(installation.target.isInstalled(in: root))
        XCTAssertEqual(root["version"] as? Int, 1)
        XCTAssertFalse(installation.target.removing(from: root).keys.contains("hooks"))
    }

    func testSwitchingModeIsDetectedAsOutdatedAndReplacesTheEntries() throws {
        let manager = try makeManager()
        try manager.install(targets: [.copilot])
        let alternative = try XCTUnwrap(manager.installation(for: .copilot, mode: .alternativeCommand, alternativeCommand: "/opt/meu/enviar copilot"))

        let loaded = try configuration()
        XCTAssertFalse(alternative.target.isUpToDate(in: loaded))
        let replaced = try alternative.target.adding(to: loaded)
        XCTAssertTrue(alternative.target.isUpToDate(in: replaced))
        XCTAssertEqual(hooks(replaced)["Stop"]?.count, 1)
        XCTAssertEqual(hooks(replaced)["Stop"]?.first?["bash"] as? String, "/opt/meu/enviar copilot")
    }

    func testForwarderCommandIsQuotedAndRecognizedOnlyWithOurMarkers() throws {
        let command = HookEntryCatalog(port: 53_903).copilotForwarderCommand(scriptPath: "/tmp/it's here/starkbar-forward-event.sh")
        XCTAssertTrue(HookEntryCatalog.isCopilotEntry(["bash": command]))
        XCTAssertTrue(command.contains("'/tmp/it'\\''s here/starkbar-forward-event.sh'"))
        XCTAssertFalse(HookEntryCatalog.isCopilotEntry(["bash": "echo oi"]))
        XCTAssertFalse(HookEntryCatalog.isCopilotEntry(["bash": "./audit.sh", "env": ["OUTRA": "copilot"]]))
    }
}
