import XCTest
@testable import StarkBarCore

final class CopilotHookCommandTests: XCTestCase {
    private final class Capture: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: [(AgentSource, Data)] = []

        var events: [(AgentSource, Data)] { lock.withLock { stored } }

        func add(_ source: AgentSource, _ data: Data) {
            lock.withLock { stored.append((source, data)) }
        }
    }

    private struct CommandResult {
        var output: String
        var status: Int32
    }

    private func run(command: String, stdin: String) throws -> CommandResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = ["-c", command]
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
        return CommandResult(
            output: String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines),
            status: process.terminationStatus
        )
    }

    private func installedCommand(home: URL, port: Int) throws -> String {
        let manager = TempHome.makeManager(home: home, port: port)
        try manager.install(targets: [.copilot])
        let root = try TempHome.readObject(CopilotAdapter.configurationURL(in: home))
        let hooks = try XCTUnwrap(root["hooks"] as? [String: [[String: Any]]])
        return try XCTUnwrap(hooks["Notification"]?.first?["bash"] as? String)
    }

    func testInstalledCommandForwardsAVSCodeFormatPayloadToTheCopilotRoute() throws {
        let received = expectation(description: "evento")
        let capture = Capture()
        let (_, port) = try ServerHarness.start(for: self) { source, data in
            capture.add(source, data)
            received.fulfill()
        }
        let home = try TempHome.make(for: self)
        let command = try installedCommand(home: home, port: Int(port))

        let result = try run(command: command, stdin: #"""
        {"hook_event_name":"PostToolUseFailure","session_id":"cp-9","timestamp":"2026-12-21T10:00:00Z","cwd":"/tmp/p",
         "tool_name":"Bash","tool_input":{"command":"segredo"},"error":"mensagem privada"}
        """#)

        wait(for: [received], timeout: 5)
        XCTAssertEqual(result.status, 0)
        XCTAssertEqual(result.output, "{}")
        let (source, data) = try XCTUnwrap(capture.events.first)
        XCTAssertEqual(source, .copilot)
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertFalse(text.contains("segredo"))
        XCTAssertFalse(text.contains("privada"))
        let event = try HookEventParser.parse(source: source, data: data)
        XCTAssertEqual(event.kind, .toolFailed)
        XCTAssertEqual(event.sessionID, "cp-9")
        XCTAssertEqual(event.toolName, "Bash")
    }

    func testInstalledCommandForwardsTheNotificationPayloadWithCamelCaseSessionId() throws {
        let received = expectation(description: "evento")
        let capture = Capture()
        let (_, port) = try ServerHarness.start(for: self) { source, data in
            capture.add(source, data)
            received.fulfill()
        }
        let home = try TempHome.make(for: self)
        let command = try installedCommand(home: home, port: Int(port))

        _ = try run(command: command, stdin: #"""
        {"sessionId":"cp-10","timestamp":1766311200000,"cwd":"/tmp","hook_event_name":"Notification",
         "message":"texto privado","title":"Permission needed","notification_type":"permission_prompt"}
        """#)

        wait(for: [received], timeout: 5)
        let (source, data) = try XCTUnwrap(capture.events.first)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("privado"))
        let event = try HookEventParser.parse(source: source, data: data)
        XCTAssertEqual(event.sessionID, "cp-10")
        XCTAssertEqual(event.notificationType, "permission_prompt")
    }

    func testCommandFailsOpenWhenTheForwarderScriptIsMissing() throws {
        let home = try TempHome.make(for: self)
        let command = try installedCommand(home: home, port: 53_905)
        try FileManager.default.removeItem(at: CopilotAdapter.forwarderScriptURL(in: home))

        let result = try run(command: command, stdin: #"{"hook_event_name":"PreToolUse","session_id":"a"}"#)

        XCTAssertEqual(result.status, 0)
        XCTAssertEqual(result.output, "{}")
    }

    func testCommandAnswersNeutralJSONWhenTheServerIsDown() throws {
        let occupied = try RawHTTP.occupyPort()
        let port = Int(occupied.port)
        close(occupied.descriptor)
        let home = try TempHome.make(for: self)
        let command = try installedCommand(home: home, port: port)

        let result = try run(command: command, stdin: #"{"hook_event_name":"PreToolUse","session_id":"a","tool_name":"bash"}"#)

        XCTAssertEqual(result.status, 0)
        XCTAssertEqual(result.output, "{}")
    }
}
