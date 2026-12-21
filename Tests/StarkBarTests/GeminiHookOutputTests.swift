import XCTest
@testable import StarkBarCore

final class GeminiHookOutputTests: XCTestCase {
    private struct CommandResult {
        var output: String
        var status: Int32
    }

    private func installedCommand(home: URL, port: Int) throws -> String {
        let manager = TempHome.makeManager(home: home, port: port)
        try manager.install(targets: [.gemini])
        let root = try TempHome.readObject(GeminiAdapter.configurationURL(in: home))
        let hooks = try XCTUnwrap(root["hooks"] as? [String: [[String: Any]]])
        let handlers = try XCTUnwrap(hooks["BeforeTool"]?.first?["hooks"] as? [[String: Any]])
        return try XCTUnwrap(handlers.first?["command"] as? String)
    }

    private func run(_ command: String, stdin: String, workingDirectory: URL) throws -> CommandResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-c", command]
        process.currentDirectoryURL = workingDirectory
        var environment = ProcessInfo.processInfo.environment
        environment["STARKBAR_PORT"] = nil
        process.environment = environment
        let input = Pipe()
        let output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = Pipe()
        try process.run()
        input.fileHandleForWriting.write(Data(stdin.utf8))
        try input.fileHandleForWriting.close()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return CommandResult(output: String(decoding: data, as: UTF8.self), status: process.terminationStatus)
    }

    private func assertOnlyJSON(_ result: CommandResult, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(result.status, 0, file: file, line: line)
        let trimmed = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertFalse(trimmed.contains("\n"), "stdout com mais de uma linha: \(result.output)", file: file, line: line)
        let object = try? JSONSerialization.jsonObject(with: Data(trimmed.utf8))
        XCTAssertTrue(object is [String: Any], "stdout não é só JSON: \(result.output)", file: file, line: line)
    }

    private func unusedPort() throws -> Int {
        let occupied = try RawHTTP.occupyPort()
        let port = Int(occupied.port)
        close(occupied.descriptor)
        return port
    }

    func testEveryGeminiEventPrintsOnlyJSON() throws {
        let home = try TempHome.make(for: self)
        let command = try installedCommand(home: home, port: try unusedPort())
        let payloads = [
            #"{"session_id":"g","hook_event_name":"SessionStart","source":"startup"}"#,
            #"{"session_id":"g","hook_event_name":"BeforeAgent","prompt":"segredo"}"#,
            #"{"session_id":"g","hook_event_name":"BeforeTool","tool_name":"run_shell_command","tool_input":{"command":"ls"}}"#,
            #"{"session_id":"g","hook_event_name":"AfterTool","tool_name":"read_file","tool_response":{"error":{"message":"x"}}}"#,
            #"{"session_id":"g","hook_event_name":"AfterAgent","prompt_response":"resposta"}"#,
            #"{"session_id":"g","hook_event_name":"Notification","notification_type":"ToolPermission","message":"m"}"#,
            #"{"session_id":"g","hook_event_name":"SessionEnd","reason":"exit"}"#
        ]
        for payload in payloads {
            assertOnlyJSON(try run(command, stdin: payload, workingDirectory: home))
        }
    }

    func testMalformedOrEmptyInputStillPrintsOnlyJSON() throws {
        let home = try TempHome.make(for: self)
        let command = try installedCommand(home: home, port: try unusedPort())
        for input in ["", "isto não é json", "[1,2,3]", "null", "{\"hook_event_name\":42}", String(repeating: "x", count: 200_000)] {
            assertOnlyJSON(try run(command, stdin: input, workingDirectory: home))
        }
    }

    func testMissingScriptStillPrintsOnlyJSON() throws {
        let home = try TempHome.make(for: self)
        let command = try installedCommand(home: home, port: try unusedPort())
        try FileManager.default.removeItem(at: GeminiAdapter.forwarderScriptURL(in: home))

        let result = try run(command, stdin: #"{"session_id":"g","hook_event_name":"BeforeAgent"}"#, workingDirectory: home)
        assertOnlyJSON(result)
        XCTAssertEqual(result.output.trimmingCharacters(in: .whitespacesAndNewlines), "{}")
    }

    func testNonExecutableScriptStillPrintsOnlyJSON() throws {
        let home = try TempHome.make(for: self)
        let command = try installedCommand(home: home, port: try unusedPort())
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: GeminiAdapter.forwarderScriptURL(in: home).path)

        assertOnlyJSON(try run(command, stdin: #"{"session_id":"g","hook_event_name":"BeforeAgent"}"#, workingDirectory: home))
    }

    func testHomeWithSpacesAndQuotesIsQuotedCorrectly() throws {
        let base = try TempHome.make(for: self)
        let home = base.appendingPathComponent("o'brien com espaço", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        let command = try installedCommand(home: home, port: try unusedPort())

        let result = try run(command, stdin: #"{"session_id":"g","hook_event_name":"BeforeAgent"}"#, workingDirectory: base)
        assertOnlyJSON(result)
        XCTAssertTrue(TempHome.makeManager(home: home, port: 53_901).status(for: .gemini).isInstalled)
    }

    func testCommandRunsFromAnyWorkingDirectory() throws {
        let home = try TempHome.make(for: self)
        let elsewhere = try TempHome.make(for: self)
        let command = try installedCommand(home: home, port: try unusedPort())
        assertOnlyJSON(try run(command, stdin: #"{"session_id":"g","hook_event_name":"SessionEnd"}"#, workingDirectory: elsewhere))
    }

    func testInstalledCommandDeliversOnlyClosedMetadataToTheGeminiRoute() throws {
        let received = expectation(description: "evento")
        let box = GeminiPayloadBox()
        let (server, port) = try ServerHarness.start(for: self) { source, data in
            box.set(source: source, data: data)
            received.fulfill()
        }
        defer { server.stop() }

        let home = try TempHome.make(for: self)
        let command = try installedCommand(home: home, port: Int(port))
        let result = try run(command, stdin: #"""
        {"session_id":"g-9","hook_event_name":"BeforeTool","tool_name":"run_shell_command",
         "prompt":"segredo","tool_input":{"command":"rm -rf /"},"transcript_path":"/privado","cwd":"/projeto/atual"}
        """#, workingDirectory: home)
        assertOnlyJSON(result)

        wait(for: [received], timeout: 3)
        XCTAssertEqual(box.source, .gemini)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(box.data)) as? [String: Any])
        XCTAssertEqual(object["hook_event_name"] as? String, "BeforeTool")
        XCTAssertEqual(object["session_id"] as? String, "g-9")
        XCTAssertEqual(object["tool_name"] as? String, "run_shell_command")
        XCTAssertEqual(object["cwd"] as? String, "/projeto/atual")
        let serialized = String(decoding: try XCTUnwrap(box.data), as: UTF8.self)
        for secret in ["segredo", "rm -rf", "/privado"] {
            XCTAssertFalse(serialized.contains(secret), secret)
        }
    }
}

private final class GeminiPayloadBox: @unchecked Sendable {
    private let lock = NSLock()
    private var storedSource: AgentSource?
    private var storedData: Data?

    var source: AgentSource? { lock.withLock { storedSource } }
    var data: Data? { lock.withLock { storedData } }

    func set(source: AgentSource, data: Data) {
        lock.withLock {
            storedSource = source
            storedData = data
        }
    }
}
