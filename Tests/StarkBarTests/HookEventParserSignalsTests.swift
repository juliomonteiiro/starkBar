import XCTest
@testable import StarkBarCore

final class HookEventParserSignalsTests: XCTestCase {
    func testClaudePostToolUseFailureBecomesToolFailedWithoutErrorText() throws {
        let json = """
        {"hook_event_name":"PostToolUseFailure","session_id":"s1","tool_name":"Bash","error":"Exit code 1\\nsecret output","tool_input":{"command":"rm -rf /"},"is_interrupt":false}
        """.data(using: .utf8)!
        let event = try HookEventParser.parse(source: .claudeCode, data: json)
        XCTAssertEqual(event.kind, .toolFailed)
        XCTAssertEqual(event.sessionID, "s1")
        XCTAssertEqual(event.toolName, "Bash")
        XCTAssertNil(event.subagentID)
    }

    func testCursorPostToolUseFailureDistinguishesFailureTypes() throws {
        func kind(_ failureType: String, interrupt: Bool = false) throws -> AssistantEventKind {
            let json = """
            {"hook_event_name":"postToolUseFailure","conversation_id":"c1","tool_name":"Shell","failure_type":"\(failureType)","is_interrupt":\(interrupt),"error_message":"private"}
            """.data(using: .utf8)!
            return try HookEventParser.parse(source: .cursor, data: json).kind
        }
        XCTAssertEqual(try kind("error"), .toolFailed)
        XCTAssertEqual(try kind("timeout"), .toolFailed)
        XCTAssertEqual(try kind("permission_denied"), .toolFinished)
        XCTAssertEqual(try kind("error", interrupt: true), .turnAborted)
        XCTAssertEqual(try kind("permission_denied", interrupt: true), .turnAborted)
    }

    func testClaudeSubagentEventsCarryOnlyTheOpaqueIdentifier() throws {
        let start = #"{"hook_event_name":"SubagentStart","session_id":"s1","agent_id":"agent-abc123","agent_type":"Explore"}"#.data(using: .utf8)!
        let stop = #"{"hook_event_name":"SubagentStop","session_id":"s1","agent_id":"agent-abc123","last_assistant_message":"private text","agent_transcript_path":"/private"}"#.data(using: .utf8)!
        let started = try HookEventParser.parse(source: .claudeCode, data: start)
        let stopped = try HookEventParser.parse(source: .claudeCode, data: stop)
        XCTAssertEqual(started.kind, .subagentStarted)
        XCTAssertEqual(stopped.kind, .subagentStopped)
        XCTAssertEqual(started.subagentID, "agent-abc123")
        XCTAssertEqual(stopped.subagentID, "agent-abc123")
        XCTAssertEqual(started.sessionID, "s1")
    }

    func testCursorSubagentUsesParentConversationAndIdentifier() throws {
        let start = """
        {"hook_event_name":"subagentStart","conversation_id":"child","parent_conversation_id":"parent","subagent_id":"abc-123","task":"private task"}
        """.data(using: .utf8)!
        let stop = #"{"hook_event_name":"subagentStop","conversation_id":"parent","status":"completed","summary":"private"}"#.data(using: .utf8)!
        let started = try HookEventParser.parse(source: .cursor, data: start)
        let stopped = try HookEventParser.parse(source: .cursor, data: stop)
        XCTAssertEqual(started.sessionID, "parent")
        XCTAssertEqual(started.subagentID, "abc-123")
        XCTAssertEqual(stopped.kind, .subagentStopped)
        XCTAssertEqual(stopped.sessionID, "parent")
        XCTAssertNil(stopped.subagentID)
    }

    func testMalformedSubagentIdentifierIsDropped() throws {
        let json = #"{"hook_event_name":"subagentStart","conversation_id":"c","subagent_id":"bad id with spaces & symbols"}"#.data(using: .utf8)!
        XCTAssertNil(try HookEventParser.parse(source: .cursor, data: json).subagentID)

        let long = String(repeating: "a", count: 200)
        let object: [String: Any] = ["hook_event_name": "subagentStart", "conversation_id": "c", "subagent_id": long]
        XCTAssertNil(try HookEventParser.parse(source: .cursor, object: object).subagentID)
    }
}
