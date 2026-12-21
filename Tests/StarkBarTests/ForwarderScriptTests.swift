import Darwin
import XCTest
@testable import StarkBarCore

final class ForwarderScriptTests: XCTestCase {
    private struct ScriptResult {
        var output: String
        var status: Int32
        var duration: TimeInterval
    }

    private func runScript(arguments: [String] = ["cursor"], port: String?, stdin: String) throws -> ScriptResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = [TestPaths.forwarderURL.path] + arguments
        var environment = ProcessInfo.processInfo.environment
        environment["STARKBAR_PORT"] = port
        process.environment = environment

        let input = Pipe()
        let output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = Pipe()

        let started = Date()
        try process.run()
        input.fileHandleForWriting.write(Data(stdin.utf8))
        try input.fileHandleForWriting.close()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return ScriptResult(
            output: String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines),
            status: process.terminationStatus,
            duration: Date().timeIntervalSince(started)
        )
    }

    func testForwardsOnlyClosedMetadataThroughStdinWithHookHeader() throws {
        let received = expectation(description: "event")
        let box = PayloadBox()
        let (server, port) = try ServerHarness.start(for: self) { source, data in
            box.set(source: source, data: data)
            received.fulfill()
        }
        defer { server.stop() }

        let input = #"{"hook_event_name":"stop","conversation_id":"conv-1","prompt":"segredo","command":"rm -rf","status":"completed","tool_input":{"a":1}}"#
        let result = try runScript(port: String(port), stdin: input)

        wait(for: [received], timeout: 3)
        XCTAssertEqual(result.status, 0)
        XCTAssertEqual(result.output, "{}")
        XCTAssertEqual(box.source, .cursor)
        let object = try JSONSerialization.jsonObject(with: box.data!) as! [String: Any]
        XCTAssertEqual(object["hook_event_name"] as? String, "stop")
        XCTAssertEqual(object["session_id"] as? String, "conv-1")
        XCTAssertEqual(object["status"] as? String, "completed")
        XCTAssertNil(object["prompt"])
        XCTAssertNil(object["command"])
        XCTAssertNil(object["tool_input"])
    }

    private func forwarded(_ input: String) throws -> [String: Any] {
        let received = expectation(description: "event")
        let box = PayloadBox()
        let (server, port) = try ServerHarness.start(for: self) { source, data in
            box.set(source: source, data: data)
            received.fulfill()
        }
        defer { server.stop() }
        _ = try runScript(port: String(port), stdin: input)
        wait(for: [received], timeout: 3)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(box.data)) as? [String: Any])
    }

    func testForwardsOnlyClosedMetadataForNewEvents() throws {
        let object = try forwarded(#"""
        {"hook_event_name":"postToolUseFailure","conversation_id":"c1","tool_name":"Shell",
         "failure_type":"timeout","is_interrupt":false,"error_message":"private message",
         "tool_input":{"command":"secret"},"subagent_id":"abc-1","parent_conversation_id":"p1",
         "task":"private task","summary":"private summary","description":"private description",
         "modified_files":["a.swift"],"agent_transcript_path":"/private/transcript"}
        """#)
        XCTAssertEqual(object["failure_type"] as? String, "timeout")
        XCTAssertEqual(object["is_interrupt"] as? Bool, false)
        XCTAssertEqual(object["subagent_id"] as? String, "abc-1")
        XCTAssertEqual(object["parent_conversation_id"] as? String, "p1")
        let allowed: Set<String> = [
            "source", "hook_event_name", "session_id", "tool_name", "failure_type",
            "is_interrupt", "subagent_id", "parent_conversation_id", "status", "notification_type",
            "tool_failed", "recoverable", "cwd"
        ]
        XCTAssertTrue(Set(object.keys).isSubset(of: allowed), "\(object.keys)")
    }

    func testWorkingDirectoryIsForwardedOnlyWhenAbsoluteAndSane() throws {
        let kept = try forwarded(#"{"session_id":"c","hook_event_name":"Stop","cwd":"/Users/x/meu projeto","prompt":"segredo"}"#)
        XCTAssertEqual(kept["cwd"] as? String, "/Users/x/meu projeto")
        XCTAssertNil(kept["prompt"])
        let tooLong = "/" + String(repeating: "a", count: 600)
        let rejected = [
            "relativo/pasta", "~/pasta", "", "/Users/x/../../etc", "/Users/x/\u{07}bell", "/Users/x/linha\nnova", tooLong
        ]
        for value in rejected {
            let encoded = String(decoding: try JSONSerialization.data(withJSONObject: ["session_id": "c", "hook_event_name": "Stop", "cwd": value]), as: UTF8.self)
            let object = try forwarded(encoded)
            XCTAssertNil(object["cwd"], value)
        }
        let notString = try forwarded(#"{"session_id":"c","hook_event_name":"Stop","cwd":{"path":"/x"}}"#)
        XCTAssertNil(notString["cwd"])
    }

    func testToolFailureIsNormalizedToAClosedBooleanWithoutLeakingTheError() throws {
        let failed = try forwarded(#"""
        {"session_id":"g","hook_event_name":"AfterTool","tool_name":"read_file",
         "tool_response":{"llmContent":"segredo","error":{"message":"caminho privado"}},"tool_input":{"path":"/x"}}
        """#)
        XCTAssertEqual(failed["tool_failed"] as? Bool, true)
        XCTAssertNil(failed["tool_response"])
        XCTAssertNil(failed["error"])
        XCTAssertFalse(String(decoding: try JSONSerialization.data(withJSONObject: failed), as: UTF8.self).contains("privado"))

        let flagged = try forwarded(#"{"session_id":"g","hook_event_name":"AfterTool","tool_failed":true}"#)
        XCTAssertEqual(flagged["tool_failed"] as? Bool, true)

        let flaggedByIsError = try forwarded(#"{"session_id":"g","hook_event_name":"PostToolUse","tool_response":{"isError":true}}"#)
        XCTAssertEqual(flaggedByIsError["tool_failed"] as? Bool, true)
    }

    func testSuccessfulToolResponseDoesNotCarryTheFailureFlag() throws {
        for response in [#"{"llmContent":"ok"}"#, #"{"error":null}"#, #"{"error":false}"#, #"{"error":""}"#, #""texto""#] {
            let object = try forwarded(#"{"session_id":"g","hook_event_name":"AfterTool","tool_response":\#(response),"tool_failed":false}"#)
            XCTAssertNil(object["tool_failed"], response)
        }
    }

    func testRecoverableErrorFlagIsForwardedOnlyWhenTrue() throws {
        let recoverable = try forwarded(#"{"session_id":"c","hook_event_name":"ErrorOccurred","recoverable":true,"error":{"message":"x"}}"#)
        XCTAssertEqual(recoverable["recoverable"] as? Bool, true)
        let fatal = try forwarded(#"{"session_id":"c","hook_event_name":"ErrorOccurred","recoverable":false}"#)
        XCTAssertNil(fatal["recoverable"])
    }

    func testUnknownFailureTypeAndMalformedIdentifiersAreNotForwarded() throws {
        let object = try forwarded(#"""
        {"hook_event_name":"postToolUseFailure","conversation_id":"c","failure_type":"free text",
         "subagent_id":"bad id with spaces & symbols"}
        """#)
        XCTAssertNil(object["failure_type"])
        XCTAssertNil(object["subagent_id"])
    }

    func testCursorPermissionAndPromptEventsKeepRequiredSchemaFields() throws {
        let allow = try runScript(port: "1", stdin: #"{"hook_event_name":"preToolUse","tool_name":"Shell"}"#)
        XCTAssertEqual(allow.output, #"{"permission":"allow"}"#)
        XCTAssertEqual(allow.status, 0)

        let prompt = try runScript(port: "1", stdin: #"{"hook_event_name":"beforeSubmitPrompt","prompt":"x"}"#)
        XCTAssertEqual(prompt.output, #"{"continue":true}"#)

        let observer = try runScript(port: "1", stdin: #"{"hook_event_name":"postToolUse"}"#)
        XCTAssertEqual(observer.output, "{}")
    }

    func testInvalidPortNeverBreaksTheHook() throws {
        for port in ["abc", "80", "99999", "-1", "53777; echo hacked"] {
            let result = try runScript(port: port, stdin: #"{"hook_event_name":"stop"}"#)
            XCTAssertEqual(result.output, "{}", "porta \(port)")
            XCTAssertEqual(result.status, 0)
            XCTAssertLessThan(result.duration, 3)
        }
    }

    func testUnreachableServerStillAnswersNeutralAndFast() throws {
        let occupied = try RawHTTP.occupyPort()
        let port = occupied.port
        close(occupied.descriptor)

        let result = try runScript(port: String(port), stdin: #"{"hook_event_name":"stop","conversation_id":"c"}"#)
        XCTAssertEqual(result.output, "{}")
        XCTAssertEqual(result.status, 0)
        XCTAssertLessThan(result.duration, 3)
    }

    func testInvalidSourceIsNotForwarded() throws {
        let counter = EventCounter()
        let (server, port) = try ServerHarness.start(for: self) { _, _ in counter.increment() }
        defer { server.stop() }

        let result = try runScript(arguments: ["evil/../x"], port: String(port), stdin: #"{"hook_event_name":"stop"}"#)
        XCTAssertEqual(result.output, "{}")
        XCTAssertEqual(result.status, 0)
        XCTAssertEqual(counter.value, 0)
    }

    func testGarbageInputProducesSafeFallbackAndSendsNothing() throws {
        let counter = EventCounter()
        let (server, port) = try ServerHarness.start(for: self) { _, _ in counter.increment() }
        defer { server.stop() }

        for input in ["", "not json", "[1,2]", "42", #""text""#] {
            let result = try runScript(port: String(port), stdin: input)
            XCTAssertEqual(result.status, 0, "entrada \(input)")
            XCTAssertEqual(result.output, #"{"continue":true,"permission":"allow"}"#, "entrada \(input)")
        }
        XCTAssertEqual(counter.value, 0)
    }

    func testScriptHasNoErrexitAndIsNotWorldWritable() throws {
        let text = try String(contentsOf: TestPaths.forwarderURL, encoding: .utf8)
        XCTAssertFalse(text.contains("set -e"))
        XCTAssertTrue(text.contains("--data-binary @-"))
        XCTAssertTrue(text.contains("X-StarkBar-Hook: starkbar"))
        let attributes = try FileManager.default.attributesOfItem(atPath: TestPaths.forwarderURL.path)
        XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)!.intValue & 0o002, 0)
    }
}

private final class PayloadBox: @unchecked Sendable {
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
