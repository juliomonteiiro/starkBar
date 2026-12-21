import XCTest
@testable import StarkBarCore

final class GeminiInstallTests: XCTestCase {
    private var home: URL!

    private func makeManager(port: Int = 53_901) throws -> HookConfigurationManager {
        home = try TempHome.make(for: self)
        return TempHome.makeManager(home: home, port: port)
    }

    private func settings(_ manager: HookConfigurationManager) throws -> [String: Any] {
        try TempHome.readObject(GeminiAdapter.configurationURL(in: home))
    }

    private func hooks(_ root: [String: Any]) -> [String: [[String: Any]]] {
        (root["hooks"] as? [String: [[String: Any]]]) ?? [:]
    }

    func testInstallWritesAllSevenEventsAndTheForwarder() throws {
        let manager = try makeManager()
        try manager.install(targets: [.gemini])

        let status = manager.status(for: .gemini)
        XCTAssertTrue(status.isInstalled)
        XCTAssertFalse(status.isOutdated)
        XCTAssertTrue(status.isAvailable)
        XCTAssertTrue(status.configurationPath.hasSuffix("/.gemini/settings.json"))
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: try XCTUnwrap(status.forwarderPath)))

        let installed = hooks(try settings(manager))
        XCTAssertEqual(Set(installed.keys), Set(HookEntryCatalog.geminiEvents))
        for (_, definitions) in installed {
            XCTAssertEqual(definitions.count, 1)
            let handler = try XCTUnwrap((definitions[0]["hooks"] as? [[String: Any]])?.first)
            XCTAssertEqual(handler["type"] as? String, "command")
            XCTAssertEqual(handler["name"] as? String, "starkbar")
            XCTAssertEqual(handler["timeout"] as? Int, 2000)
            let command = try XCTUnwrap(handler["command"] as? String)
            XCTAssertTrue(command.contains("STARKBAR_PORT=53901 "))
            XCTAssertTrue(command.hasSuffix(" gemini || echo '{}'"))
        }
    }

    func testInstallIsIdempotent() throws {
        let manager = try makeManager()
        try manager.install(targets: [.gemini])
        let first = try Data(contentsOf: GeminiAdapter.configurationURL(in: home))
        try manager.install(targets: [.gemini])
        let second = try Data(contentsOf: GeminiAdapter.configurationURL(in: home))
        XCTAssertEqual(first, second)
    }

    func testInstallPreservesThirdPartyHooksAndKeys() throws {
        let manager = try makeManager()
        let url = GeminiAdapter.configurationURL(in: home)
        try TempHome.write(#"""
        {"theme":"Dracula","mcpServers":{"x":{"command":"npx"}},
         "hooksConfig":{"enabled":true,"disabled":["meu-hook"]},
         "hooks":{"BeforeTool":[{"matcher":"write_file","hooks":[{"type":"command","name":"meu-hook","command":"./check.sh"}]}],
                  "PreCompress":[{"hooks":[{"type":"command","command":"echo salvo"}]}]}}
        """#, to: url)

        try manager.install(targets: [.gemini])

        let root = try settings(manager)
        XCTAssertEqual(root["theme"] as? String, "Dracula")
        XCTAssertNotNil((root["mcpServers"] as? [String: Any])?["x"])
        XCTAssertEqual((root["hooksConfig"] as? [String: Any])?["disabled"] as? [String], ["meu-hook"])
        let installed = hooks(root)
        XCTAssertEqual(installed["BeforeTool"]?.count, 2)
        XCTAssertEqual(installed["BeforeTool"]?.first?["matcher"] as? String, "write_file")
        XCTAssertEqual(installed["PreCompress"]?.count, 1)
    }

    func testBackupIsCreatedWithOwnerOnlyPermissions() throws {
        let manager = try makeManager()
        let url = GeminiAdapter.configurationURL(in: home)
        try TempHome.write(#"{"theme":"Dracula"}"#, to: url)
        try manager.install(targets: [.gemini])

        let backups = TempHome.backups(in: manager, prefix: "gemini-settings-")
        XCTAssertEqual(backups.count, 1)
        let path = manager.backupDirectory.appendingPathComponent(backups[0]).path
        let permissions = try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int
        XCTAssertEqual(permissions, 0o600)
        XCTAssertEqual(try String(contentsOfFile: path, encoding: .utf8), #"{"theme":"Dracula"}"#)
    }

    func testInvalidJSONIsNeverOverwritten() throws {
        let manager = try makeManager()
        let url = GeminiAdapter.configurationURL(in: home)
        try TempHome.write("{ isto não é json", to: url)

        XCTAssertThrowsError(try manager.install(targets: [.gemini])) {
            XCTAssertEqual($0 as? HookConfigurationError, .invalidJSON(url.path))
        }
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "{ isto não é json")
        XCTAssertFalse(FileManager.default.fileExists(atPath: GeminiAdapter.forwarderScriptURL(in: home).path))
    }

    func testUnexpectedHooksStructureFailsWithoutWriting() throws {
        let manager = try makeManager()
        let url = GeminiAdapter.configurationURL(in: home)
        try TempHome.write(#"{"hooks":{"BeforeTool":"quebrado"}}"#, to: url)
        XCTAssertThrowsError(try manager.install(targets: [.gemini]))
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), #"{"hooks":{"BeforeTool":"quebrado"}}"#)
    }

    func testSymlinkedSettingsFileKeepsTheLinkAndWritesToTheTarget() throws {
        let manager = try makeManager()
        let real = home.appendingPathComponent("dotfiles/gemini-settings.json")
        try TempHome.write(#"{"theme":"Dracula"}"#, to: real)
        let link = GeminiAdapter.configurationURL(in: home)
        try FileManager.default.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)

        try manager.install(targets: [.gemini])

        XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: link.path), real.path)
        let root = try TempHome.readObject(real)
        XCTAssertEqual(root["theme"] as? String, "Dracula")
        XCTAssertEqual(Set(hooks(root).keys), Set(HookEntryCatalog.geminiEvents))
        XCTAssertTrue(manager.status(for: .gemini).isInstalled)
    }

    func testRollbackRestoresTheFileWhenALaterWriteFails() throws {
        let manager = try makeManager()
        let geminiURL = GeminiAdapter.configurationURL(in: home)
        try TempHome.write(#"{"theme":"Dracula"}"#, to: geminiURL)
        let cursorURL = CursorAdapter.configurationURL(in: home)
        try TempHome.write(#"{"hooks":"quebrado"}"#, to: cursorURL)

        XCTAssertThrowsError(try manager.install(targets: [.gemini, .cursor]))
        XCTAssertEqual(try String(contentsOf: geminiURL, encoding: .utf8), #"{"theme":"Dracula"}"#)
        XCTAssertFalse(FileManager.default.fileExists(atPath: GeminiAdapter.forwarderScriptURL(in: home).path))
    }

    func testMissingForwarderAbortsBeforeWritingAnything() throws {
        let home = try TempHome.make(for: self)
        let manager = HookConfigurationManager(
            homeDirectory: home,
            port: 53_901,
            bundledForwarder: home.appendingPathComponent("nao-existe.sh")
        )
        XCTAssertThrowsError(try manager.install(targets: [.gemini])) {
            XCTAssertEqual($0 as? HookConfigurationError, .forwarderMissing)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: GeminiAdapter.configurationURL(in: home).path))
    }

    func testPortChangeAndStaleForwarderMarkTheInstallationOutdated() throws {
        let home = try TempHome.make(for: self)
        try TempHome.makeManager(home: home, port: 53_901).install(targets: [.gemini])

        let other = TempHome.makeManager(home: home, port: 53_902)
        XCTAssertTrue(other.status(for: .gemini).isOutdated)
        XCTAssertTrue(other.needsReinstall)
        try other.install(targets: [.gemini])
        XCTAssertFalse(other.status(for: .gemini).isOutdated)
        XCTAssertFalse(other.needsReinstall)

        try Data("#!/bin/zsh\n# starkbar-forwarder-version: 0\n".utf8).write(to: GeminiAdapter.forwarderScriptURL(in: home))
        XCTAssertTrue(other.status(for: .gemini).isOutdated)
    }

    func testUninstallRemovesOnlyOurEntriesAndTheScript() throws {
        let manager = try makeManager()
        let url = GeminiAdapter.configurationURL(in: home)
        try TempHome.write(#"""
        {"theme":"Dracula","hooks":{"BeforeTool":[{"hooks":[{"type":"command","name":"meu","command":"./x.sh"}]}]}}
        """#, to: url)
        try manager.install(targets: [.gemini])
        try manager.uninstall(targets: [.gemini])

        let root = try settings(manager)
        XCTAssertEqual(root["theme"] as? String, "Dracula")
        let remaining = hooks(root)
        XCTAssertEqual(Set(remaining.keys), ["BeforeTool"])
        XCTAssertEqual(remaining["BeforeTool"]?.count, 1)
        XCTAssertFalse(manager.status(for: .gemini).isInstalled)
        XCTAssertFalse(FileManager.default.fileExists(atPath: GeminiAdapter.forwarderScriptURL(in: home).path))
    }

    func testUninstallOnACleanInstallLeavesNoHooksKey() throws {
        let manager = try makeManager()
        try manager.install(targets: [.gemini])
        try manager.uninstall(targets: [.gemini])
        XCTAssertNil(try settings(manager)["hooks"])
    }

    func testIntegrationModesExposeInstallersPerMode() throws {
        let home = try TempHome.make(for: self)
        let adapter = GeminiAdapter()
        let context = AgentInstallContext(homeDirectory: home, port: 53_901)

        XCTAssertNotNil(adapter.installation(for: .cliHooks, in: context))
        XCTAssertNotNil(adapter.installation(in: context))
        XCTAssertNil(adapter.installation(for: .manual, in: context))
        XCTAssertNil(adapter.installation(for: .ideExtension, in: context))
        XCTAssertNil(adapter.installation(for: .alternativeCommand, in: context))
    }

    func testAlternativeCommandModeInstallsTheGivenCommandAndUninstallsCleanly() throws {
        let manager = try makeManager()
        let alternative = "/opt/meu/wrapper.sh gemini"
        let installation = try XCTUnwrap(manager.installation(for: .gemini, mode: .alternativeCommand, alternativeCommand: alternative))
        XCTAssertNil(installation.forwarder)

        let url = installation.configurationURL
        let root = try installation.target.adding(to: [:])
        try TempHome.write(String(decoding: try JSONSerialization.data(withJSONObject: root), as: UTF8.self), to: url)

        let handler = try XCTUnwrap(((hooks(try settings(manager))["BeforeTool"]?.first)?["hooks"] as? [[String: Any]])?.first)
        XCTAssertEqual(handler["command"] as? String, alternative)
        XCTAssertTrue(installation.target.isInstalled(in: root))

        try manager.uninstall(targets: [.gemini])
        XCTAssertNil(try settings(manager)["hooks"])
    }

    func testPreviewMentionsEventsScriptAndJSONOnlyOutput() throws {
        let manager = try makeManager()
        let summary = manager.previewSummary(for: [.gemini])
        XCTAssertTrue(summary.contains("Gemini CLI"))
        XCTAssertTrue(summary.contains("eventos (7)"))
        XCTAssertTrue(summary.contains("somente JSON"))
        XCTAssertTrue(summary.contains("instalado: não"))
        try manager.install(targets: [.gemini])
        XCTAssertTrue(manager.previewSummary(for: [.gemini]).contains("instalado: sim"))
    }

    func testDefaultInstallAndUninstallIncludeGemini() throws {
        let manager = try makeManager()
        try manager.install()
        XCTAssertTrue(manager.status(for: .gemini).isInstalled)
        try manager.uninstall()
        XCTAssertFalse(manager.status(for: .gemini).isInstalled)
    }
}
