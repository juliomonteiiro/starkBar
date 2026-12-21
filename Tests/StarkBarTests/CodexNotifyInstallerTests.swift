import XCTest
@testable import StarkBarCore

final class CodexNotifyInstallerTests: XCTestCase {
    private func makeInstaller(port: Int = 53_777) throws -> (CodexNotifyInstaller, URL) {
        let home = try TempHome.make(for: self)
        return (CodexNotifyInstaller(homeDirectory: home, port: port), home)
    }

    private var forwarderData: Data {
        (try? Data(contentsOf: TestPaths.forwarderURL)) ?? Data()
    }

    private func read(_ installer: CodexNotifyInstaller) throws -> String {
        try String(contentsOf: installer.configurationURL, encoding: .utf8)
    }

    func testFreshInstallCreatesTheOwnedNotifyKeyAndTheScript() throws {
        let (installer, home) = try makeInstaller()
        try installer.install(forwarderData: forwarderData)
        let script = CodexAdapter.forwarderScriptURL(in: home).path
        XCTAssertEqual(try read(installer), "# starkbar:notify\nnotify = [\"\(script)\", \"codex\", \"--notify\"]\n")
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: script))
        XCTAssertEqual(installer.state(bundledForwarder: forwarderData), .installed)
    }

    func testNonDefaultPortGoesThroughEnv() throws {
        let (installer, home) = try makeInstaller(port: 54_100)
        try installer.install(forwarderData: forwarderData)
        let script = CodexAdapter.forwarderScriptURL(in: home).path
        XCTAssertTrue(try read(installer).contains("[\"/usr/bin/env\", \"STARKBAR_PORT=54100\", \"\(script)\", \"codex\", \"--notify\"]"))
    }

    func testExistingContentIsPreservedAndNotifyIsInsertedBeforeTheFirstTable() throws {
        let (installer, _) = try makeInstaller()
        let original = """
        model = "gpt-5"
        approval_policy = "on-request"

        [tui]
        notifications = true

        [mcp_servers.docs]
        command = "docs"

        """
        try TempHome.write(original, to: installer.configurationURL)
        try installer.install(forwarderData: forwarderData)
        let text = try read(installer)
        let notifyRange = try XCTUnwrap(text.range(of: "notify = ["))
        let tuiRange = try XCTUnwrap(text.range(of: "[tui]"))
        XCTAssertLessThan(notifyRange.lowerBound, tuiRange.lowerBound)
        XCTAssertTrue(text.hasPrefix("model = \"gpt-5\"\napproval_policy = \"on-request\"\n"))
        XCTAssertTrue(text.hasSuffix("[mcp_servers.docs]\ncommand = \"docs\"\n"))

        try installer.uninstall()
        XCTAssertEqual(try read(installer), original)
    }

    func testInstallIsIdempotentAndCreatesNoExtraBackup() throws {
        let (installer, _) = try makeInstaller()
        try TempHome.write("model = \"x\"\n", to: installer.configurationURL)
        try installer.install(forwarderData: forwarderData)
        let first = try read(installer)
        let backups = try FileManager.default.contentsOfDirectory(atPath: installer.backupDirectory.path)
        try installer.install(forwarderData: forwarderData)
        XCTAssertEqual(try read(installer), first)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: installer.backupDirectory.path), backups)
    }

    func testBackupOfTheOriginalIsOwnerOnlyAndExact() throws {
        let (installer, _) = try makeInstaller()
        try TempHome.write("model = \"x\"\n", to: installer.configurationURL)
        try installer.install(forwarderData: forwarderData)
        let files = try FileManager.default.contentsOfDirectory(atPath: installer.backupDirectory.path).filter { $0.hasPrefix("codex-config-") }
        XCTAssertEqual(files.count, 1)
        let path = installer.backupDirectory.appendingPathComponent(files[0]).path
        XCTAssertEqual(try String(contentsOfFile: path, encoding: .utf8), "model = \"x\"\n")
        let attributes = try FileManager.default.attributesOfItem(atPath: path)
        XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600)
    }

    func testThirdPartyNotifyIsNeverOverwritten() throws {
        let (installer, home) = try makeInstaller()
        let original = "notify = [\"python3\", \"/Users/x/notify.py\"]\nmodel = \"x\"\n"
        try TempHome.write(original, to: installer.configurationURL)

        XCTAssertEqual(installer.state(bundledForwarder: nil), .conflict(existingProgram: "python3"))
        XCTAssertThrowsError(try installer.preflight()) {
            XCTAssertEqual($0 as? CodexIntegrationError, .notifyConflict(program: "python3"))
        }
        XCTAssertThrowsError(try installer.install(forwarderData: forwarderData)) {
            XCTAssertEqual($0 as? CodexIntegrationError, .notifyConflict(program: "python3"))
        }
        XCTAssertEqual(try read(installer), original)
        XCTAssertFalse(FileManager.default.fileExists(atPath: CodexAdapter.forwarderScriptURL(in: home).path))

        try installer.uninstall()
        XCTAssertEqual(try read(installer), original)
    }

    func testMultilineThirdPartyNotifyIsDetectedAsConflict() throws {
        let (installer, _) = try makeInstaller()
        let original = "notify = [\n  \"terminal-notifier\",\n  # aviso\n  \"-title\", 'Codex',\n]\n\n[tui]\nx = 1\n"
        try TempHome.write(original, to: installer.configurationURL)
        XCTAssertThrowsError(try installer.install(forwarderData: forwarderData)) {
            XCTAssertEqual($0 as? CodexIntegrationError, .notifyConflict(program: "terminal-notifier"))
        }
        XCTAssertEqual(try read(installer), original)
    }

    func testNotifyInsideATableIsNotATopLevelConflict() throws {
        let (installer, _) = try makeInstaller()
        try TempHome.write("[profiles.x]\nnotify = [\"other\"]\n", to: installer.configurationURL)
        try installer.install(forwarderData: forwarderData)
        let text = try read(installer)
        XCTAssertTrue(text.hasPrefix("# starkbar:notify\nnotify = ["))
        XCTAssertTrue(text.hasSuffix("[profiles.x]\nnotify = [\"other\"]\n"))
        try installer.uninstall()
        XCTAssertEqual(try read(installer), "[profiles.x]\nnotify = [\"other\"]\n")
    }

    func testBracketLinesInsideMultilineStringsAreNotTreatedAsTables() throws {
        let (installer, _) = try makeInstaller()
        let original = "instructions = \"\"\"\n[not a table]\nline\n\"\"\"\n[tui]\nx = 1\n"
        try TempHome.write(original, to: installer.configurationURL)
        try installer.install(forwarderData: forwarderData)
        let text = try read(installer)
        XCTAssertLessThan(try XCTUnwrap(text.range(of: "notify = [")).lowerBound, try XCTUnwrap(text.range(of: "[tui]")).lowerBound)
        XCTAssertGreaterThan(try XCTUnwrap(text.range(of: "notify = [")).lowerBound, try XCTUnwrap(text.range(of: "line\n\"\"\"")).upperBound)
        try installer.uninstall()
        XCTAssertEqual(try read(installer), original)
    }

    func testMalformedConfigurationIsNotTouched() throws {
        for original in ["model = \"abc\nnotify = [\"x\"]\n", "notify = [\"a\"\nmodel = 1\n", "just words\n", "notify = [\"a\"]\nnotify = [\"b\"]\n"] {
            let (installer, _) = try makeInstaller()
            try TempHome.write(original, to: installer.configurationURL)
            XCTAssertThrowsError(try installer.install(forwarderData: forwarderData), original) {
                XCTAssertEqual($0 as? CodexIntegrationError, .configurationUnreadable(installer.configurationURL.resolvingSymlinksInPath().path))
            }
            XCTAssertEqual(try read(installer), original)
        }
    }

    func testPortChangeIsOutdatedAndReinstallReplacesOurOwnBlockOnly() throws {
        let (_, home) = try makeInstaller()
        let first = CodexNotifyInstaller(homeDirectory: home, port: 53_777)
        try TempHome.write("model = \"x\"\n", to: first.configurationURL)
        try first.install(forwarderData: forwarderData)
        let moved = CodexNotifyInstaller(homeDirectory: home, port: 54_222)
        XCTAssertEqual(moved.state(bundledForwarder: forwarderData), .outdated)
        try moved.install(forwarderData: forwarderData)
        XCTAssertEqual(moved.state(bundledForwarder: forwarderData), .installed)
        let text = try read(moved)
        XCTAssertEqual(text.components(separatedBy: "notify = [").count, 2)
        XCTAssertEqual(text.components(separatedBy: "# starkbar:notify").count, 2)
        XCTAssertTrue(text.contains("model = \"x\""))
    }

    func testStaleOrMissingScriptIsOutdated() throws {
        let (installer, home) = try makeInstaller()
        try installer.install(forwarderData: forwarderData)
        let script = CodexAdapter.forwarderScriptURL(in: home)
        try Data("#!/bin/zsh\n".utf8).write(to: script)
        XCTAssertEqual(installer.state(bundledForwarder: forwarderData), .outdated)
        try FileManager.default.removeItem(at: script)
        XCTAssertEqual(installer.state(bundledForwarder: nil), .outdated)
    }

    func testSymlinkedConfigIsEditedThroughTheLink() throws {
        let (installer, home) = try makeInstaller()
        let target = home.appendingPathComponent("dotfiles/config.toml")
        try TempHome.write("model = \"x\"\n", to: target)
        try FileManager.default.createDirectory(at: installer.configurationURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: installer.configurationURL, withDestinationURL: target)
        try installer.install(forwarderData: forwarderData)
        XCTAssertNotNil(try? FileManager.default.destinationOfSymbolicLink(atPath: installer.configurationURL.path))
        XCTAssertTrue(try String(contentsOf: target, encoding: .utf8).contains("# starkbar:notify"))
        try installer.uninstall()
        XCTAssertEqual(try String(contentsOf: target, encoding: .utf8), "model = \"x\"\n")
    }

    func testUninstallOfAFreshInstallLeavesAnEmptyFileAndNoScript() throws {
        let (installer, home) = try makeInstaller()
        try installer.install(forwarderData: forwarderData)
        try installer.uninstall()
        XCTAssertEqual(try read(installer), "")
        XCTAssertFalse(FileManager.default.fileExists(atPath: CodexAdapter.forwarderScriptURL(in: home).path))
        XCTAssertEqual(installer.state(bundledForwarder: nil), .notInstalled)
    }

    func testExistingFilePermissionsAreKept() throws {
        let (installer, _) = try makeInstaller()
        try TempHome.write("model = \"x\"\n", to: installer.configurationURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o640], ofItemAtPath: installer.configurationURL.path)
        try installer.install(forwarderData: forwarderData)
        let attributes = try FileManager.default.attributesOfItem(atPath: installer.configurationURL.path)
        XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o640)
    }

    func testValueWithSpecialCharactersRoundTrips() throws {
        let document = try CodexNotifyDocument(text: "notify = [\"a\\\"b\", 'c\\d', \"é\"]\n")
        XCTAssertEqual(document.notifyAssignment?.command, ["a\"b", "c\\d", "é"])
        XCTAssertEqual(CodexNotifyDocument.render(["a\"b", "x\\y"]), "[\"a\\\"b\", \"x\\\\y\"]")
    }
}
