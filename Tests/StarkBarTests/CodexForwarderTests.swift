import XCTest
@testable import StarkBarCore

final class CodexForwarderTests: XCTestCase {
    private struct Run {
        var output: String
        var status: Int32
    }

    private func run(arguments: [String], port: Int, stdin: String = "") throws -> Run {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = [TestPaths.forwarderURL.path] + arguments
        var environment = ProcessInfo.processInfo.environment
        environment["STARKBAR_PORT"] = String(port)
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
        return Run(output: String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines), status: process.terminationStatus)
    }

    private func capture(arguments: [String], stdin: String = "", expectEvent: Bool = true) throws -> (Run, AgentSource?, [String: Any]?) {
        let box = CaptureBox()
        let received = expectation(description: "event")
        received.isInverted = !expectEvent
        let (server, port) = try ServerHarness.start(for: self) { source, data in
            box.set(source: source, data: data)
            received.fulfill()
        }
        defer { server.stop() }
        let result = try run(arguments: arguments, port: Int(port), stdin: stdin)
        wait(for: [received], timeout: expectEvent ? 3 : 0.6)
        let object = box.data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        return (result, box.source, object)
    }

    private let sensitive = #""prompt":"segredo","cwd":"/Users/x/proj","transcript_path":"/private/t.jsonl","model":"gpt-5","tool_input":{"command":"cat ~/.ssh/id_rsa"},"tool_response":"saida","last_assistant_message":"resposta","turn_id":"t1","permission_mode":"default""#

    func testCodexEventsAreForwardedToTheCodexRouteWithOnlyClosedFields() throws {
        let input = #"{"session_id":"019e-abc","hook_event_name":"PostToolUse","tool_name":"Bash","tool_use_id":"call_1",\#(sensitive)}"#
        let (result, source, object) = try capture(arguments: ["codex"], stdin: input)
        XCTAssertEqual(result.output, "{}")
        XCTAssertEqual(result.status, 0)
        XCTAssertEqual(source, .codex)
        let payload = try XCTUnwrap(object)
        XCTAssertEqual(payload["hook_event_name"] as? String, "PostToolUse")
        XCTAssertEqual(payload["session_id"] as? String, "019e-abc")
        XCTAssertEqual(payload["tool_name"] as? String, "Bash")
        XCTAssertEqual(payload["source"] as? String, "codex")
        let allowed: Set<String> = [
            "source", "hook_event_name", "session_id", "tool_name", "failure_type", "is_interrupt",
            "subagent_id", "parent_conversation_id", "status", "notification_type", "cwd"
        ]
        XCTAssertEqual(payload["cwd"] as? String, "/Users/x/proj")
        XCTAssertTrue(Set(payload.keys).isSubset(of: allowed), "\(payload.keys)")
    }

    func testEveryCodexEventAnswersNeutralJSONSoCodexNeverReadsCursorSchemaFields() throws {
        for event in HookEntryCatalog.codexEvents {
            let result = try run(arguments: ["codex"], port: 1, stdin: #"{"hook_event_name":"\#(event)","session_id":"s"}"#)
            XCTAssertEqual(result.output, "{}", event)
            XCTAssertEqual(result.status, 0)
        }
        let garbage = try run(arguments: ["codex"], port: 1, stdin: "nao e json")
        XCTAssertEqual(garbage.output, "{}")
        XCTAssertEqual(garbage.status, 0)
    }

    func testSubagentIdentifierIsMappedFromAgentID() throws {
        let (_, _, object) = try capture(
            arguments: ["codex"],
            stdin: #"{"hook_event_name":"SubagentStart","session_id":"parent","agent_id":"sub-1","agent_type":"explorer",\#(sensitive)}"#
        )
        XCTAssertEqual(object?["subagent_id"] as? String, "sub-1")
        XCTAssertNil(object?["agent_type"])
        XCTAssertNil(object?["agent_id"])
    }

    func testNotifyModeReadsTheLastArgumentAndReportsTheTurnEnd() throws {
        let payload = #"{"type":"agent-turn-complete","thread-id":"thr-77","turn-id":"t","cwd":"/Users/x","client":"codex-tui","input-messages":["segredo"],"last-assistant-message":"resposta"}"#
        let (result, source, object) = try capture(arguments: ["codex", "--notify", payload])
        XCTAssertEqual(result.output, "{}")
        XCTAssertEqual(result.status, 0)
        XCTAssertEqual(source, .codex)
        XCTAssertEqual(object?["hook_event_name"] as? String, "Stop")
        XCTAssertEqual(object?["session_id"] as? String, "thr-77")
        XCTAssertEqual(Set(object?.keys.map { $0 } ?? []), ["hook_event_name", "session_id", "source", "cwd"])
        XCTAssertEqual(object?["cwd"] as? String, "/Users/x")
        let parsed = try HookEventParser.parse(source: .codex, object: try XCTUnwrap(object))
        XCTAssertEqual(parsed.kind, .turnCompleted)
        XCTAssertEqual(parsed.sessionID, "thr-77")
    }

    func testNotifyModeIgnoresOtherTypesAndBrokenArguments() throws {
        for argument in [#"{"type":"approval-requested","thread-id":"t"}"#, "not json", "", #"{"type":"agent-turn-complete"}"#] {
            let (result, _, _) = try capture(arguments: ["codex", "--notify", argument], expectEvent: false)
            XCTAssertEqual(result.output, "{}", argument)
            XCTAssertEqual(result.status, 0)
        }
    }

    func testNotifyFlagWithoutPayloadFallsBackToStdinAndNeverHangs() throws {
        let result = try run(arguments: ["codex", "--notify"], port: 1, stdin: #"{"hook_event_name":"Stop","session_id":"s"}"#)
        XCTAssertEqual(result.output, "{}")
        XCTAssertEqual(result.status, 0)
    }

    func testOtherKnownAgentsGetTheirOwnRouteAndNeutralOutput() throws {
        for agent in ["gemini", "copilot"] {
            let (result, source, object) = try capture(
                arguments: [agent],
                stdin: #"{"hookEventName":"preToolUse","sessionId":"sess-1","toolName":"shell",\#(sensitive)}"#
            )
            XCTAssertEqual(result.output, "{}", agent)
            XCTAssertEqual(source?.rawValue, agent)
            XCTAssertEqual(object?["hook_event_name"] as? String, "preToolUse")
            XCTAssertEqual(object?["session_id"] as? String, "sess-1")
            XCTAssertEqual(object?["tool_name"] as? String, "shell")
            XCTAssertEqual(object?["source"] as? String, agent)
        }
    }

    func testUnknownAgentIsNeverForwardedAndStaysNeutral() throws {
        for agent in ["simulator", "windsurf", "codex/../x"] {
            let (result, _, _) = try capture(arguments: [agent], stdin: #"{"hook_event_name":"Stop","session_id":"s"}"#, expectEvent: false)
            XCTAssertEqual(result.status, 0, agent)
            XCTAssertTrue(["{}", #"{"continue":true,"permission":"allow"}"#].contains(result.output), agent)
        }
    }

    func testClaudeAndCursorOutputsAreUnchanged() throws {
        let allow = try run(arguments: ["cursor"], port: 1, stdin: #"{"hook_event_name":"preToolUse"}"#)
        XCTAssertEqual(allow.output, #"{"permission":"allow"}"#)
        let prompt = try run(arguments: ["cursor"], port: 1, stdin: #"{"hook_event_name":"beforeSubmitPrompt"}"#)
        XCTAssertEqual(prompt.output, #"{"continue":true}"#)
        let garbage = try run(arguments: ["claude"], port: 1, stdin: "x")
        XCTAssertEqual(garbage.output, #"{"continue":true,"permission":"allow"}"#)
    }

    func testScriptContainsNoCommentsBesidesTheShebangAndVersionMarker() throws {
        let text = try String(contentsOf: TestPaths.forwarderURL, encoding: .utf8)
        let comments = text.split(separator: "\n").filter { $0.trimmingCharacters(in: .whitespaces).hasPrefix("#") }
        XCTAssertEqual(comments.count, 2)
    }
}

private final class CaptureBox: @unchecked Sendable {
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
