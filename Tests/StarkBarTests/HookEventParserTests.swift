import XCTest
@testable import StarkBarCore

final class HookEventParserTests: XCTestCase {
    func testClaudePromptDoesNotRequirePromptText() throws {
        let json = """
        {"hook_event_name":"UserPromptSubmit","session_id":"abc","prompt":"secret text"}
        """.data(using: .utf8)!
        let event = try HookEventParser.parse(source: .claudeCode, data: json)
        XCTAssertEqual(event.kind, .promptSubmitted)
        XCTAssertEqual(event.sessionID, "abc")
        XCTAssertNil(event.toolName)
    }

    func testCursorUsesConversationID() throws {
        let json = """
        {"hook_event_name":"preToolUse","conversation_id":"conv-1","tool_name":"Shell","command":"rm -rf /"}
        """.data(using: .utf8)!
        let event = try HookEventParser.parse(source: .cursor, data: json)
        XCTAssertEqual(event.kind, .toolStarted)
        XCTAssertEqual(event.sessionID, "conv-1")
        XCTAssertEqual(event.toolName, "Shell")
    }

    func testCursorStopStatusDistinguishesCompletionErrorAndAbort() throws {
        func kind(_ status: String?) throws -> AssistantEventKind {
            let statusField = status.map { ",\"status\":\"\($0)\"" } ?? ""
            let json = "{\"hook_event_name\":\"stop\",\"conversation_id\":\"c\"\(statusField)}".data(using: .utf8)!
            return try HookEventParser.parse(source: .cursor, data: json).kind
        }
        XCTAssertEqual(try kind("completed"), .turnCompleted)
        XCTAssertEqual(try kind(nil), .turnCompleted)
        XCTAssertEqual(try kind("error"), .turnFailed)
        XCTAssertEqual(try kind("aborted"), .turnAborted)
    }

    func testMissingSessionIsRejected() {
        let json = #"{"hook_event_name":"Stop"}"#.data(using: .utf8)!
        XCTAssertThrowsError(try HookEventParser.parse(source: .claudeCode, data: json))
    }
}
