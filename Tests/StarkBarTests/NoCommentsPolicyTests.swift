import XCTest

final class NoCommentsPolicyTests: XCTestCase {
    private struct CheckResult {
        var output: String
        var status: Int32
    }

    private var checkScriptURL: URL {
        TestPaths.repositoryRoot.appendingPathComponent("Scripts/dev.sh")
    }

    private func runCheck(on root: URL) throws -> CheckResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = [checkScriptURL.path, "check", root.path]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return CheckResult(output: String(decoding: data, as: UTF8.self), status: process.terminationStatus)
    }

    private func makeFixture(_ files: [String: String]) throws -> URL {
        let root = try TempHome.make(for: self)
        for (path, text) in files {
            try TempHome.write(text, to: root.appendingPathComponent(path))
        }
        return root
    }

    func testRepositoryHasNoForbiddenComments() throws {
        let result = try runCheck(on: TestPaths.repositoryRoot)
        XCTAssertEqual(result.status, 0, result.output)
        XCTAssertEqual(result.output, "")
    }

    func testFlagsEveryKindOfSwiftCommentWithFileAndLine() throws {
        let root = try makeFixture([
            "Sources/Bad.swift": "let a = 1 // trailing\n/// doc\n/* block */\nlet b = 2\n// MARK: - Section\n"
        ])
        let result = try runCheck(on: root)
        XCTAssertEqual(result.status, 1)
        for line in [1, 2, 3, 5] {
            XCTAssertTrue(result.output.contains("Sources/Bad.swift:\(line):"), result.output)
        }
        XCTAssertFalse(result.output.contains("Sources/Bad.swift:4:"), result.output)
    }

    func testFlagsShellComments() throws {
        let root = try makeFixture([
            "Scripts/bad.sh": "#!/usr/bin/env zsh\n# explanation\necho hi # trailing\n"
        ])
        let result = try runCheck(on: root)
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.output.contains("Scripts/bad.sh:2:"), result.output)
        XCTAssertTrue(result.output.contains("Scripts/bad.sh:3:"), result.output)
        XCTAssertFalse(result.output.contains("Scripts/bad.sh:1:"), result.output)
    }

    func testDoesNotFlagSlashesInsideStringLiterals() throws {
        let source = """
        let url = "http://localhost:8080//path"
        let raw = #"raw // text with "quotes" inside"#
        let multiline = \"\"\"
        line // still text
        \"\"\"
        let interpolated = "\\(describe("//")) after"
        let escaped = "\\\\"
        let regexText = "https://example.com/*not a block*/"
        """
        let root = try makeFixture(["Sources/Ok.swift": source + "\n"])
        let result = try runCheck(on: root)
        XCTAssertEqual(result.status, 0, result.output)
    }

    func testDoesNotFlagShellHashesThatAreNotComments() throws {
        let script = """
        #!/usr/bin/env zsh
        echo "a # b" '# c' ${#items} $# "${1#--dest=}"
        cat <<'USAGE'
        # inside a heredoc it's plain text
        USAGE
        """
        let root = try makeFixture(["Scripts/ok.sh": script + "\n"])
        let result = try runCheck(on: root)
        XCTAssertEqual(result.status, 0, result.output)
    }

    func testOnlyTheExplicitExceptionsAreAllowed() throws {
        let allowed = try makeFixture([
            "Package.swift": "// swift-tools-version: 6.0\nimport PackageDescription\n",
            "Resources/starkbar-forward-event.sh": "#!/bin/zsh\n# starkbar-forwarder-version: 1\n"
        ])
        XCTAssertEqual(try runCheck(on: allowed).status, 0)

        let misplaced = try makeFixture([
            "Package.swift": "import PackageDescription\n// swift-tools-version: 6.0\n",
            "Resources/other.sh": "#!/bin/zsh\n# starkbar-forwarder-version: 1\n"
        ])
        let result = try runCheck(on: misplaced)
        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.output.contains("Package.swift:2:"), result.output)
        XCTAssertTrue(result.output.contains("Resources/other.sh:2:"), result.output)
    }
}
