import XCTest
@testable import StarkBarCore

final class GeminiAdapterTests: XCTestCase {
    private func parse(_ json: String) throws -> AssistantEvent {
        try HookEventParser.parse(source: .gemini, data: Data(json.utf8))
    }

    func testAdapterIsImplementedAndDeclaresItsModes() {
        let adapter = AgentCatalog.adapter(for: .gemini)
        XCTAssertTrue(adapter.isImplemented)
        XCTAssertEqual(adapter.installedEvents, ["SessionStart", "BeforeAgent", "BeforeTool", "AfterTool", "AfterAgent", "Notification", "SessionEnd"])
        XCTAssertEqual(adapter.supportedModes, [.cliHooks, .manual])
        XCTAssertTrue(AgentCatalog.installableSources.contains(.gemini))
    }

    func testRouteIsGeminiHooks() throws {
        XCTAssertEqual(AgentCatalog.definition(for: .gemini)?.route, "/v1/hooks/gemini")
        XCTAssertEqual(AgentCatalog.source(forRoute: "/v1/hooks/gemini"), .gemini)

        let body = Data(#"{"hook_event_name":"BeforeAgent","session_id":"g1"}"#.utf8)
        let request = HTTPRequest(
            method: "POST",
            path: "/v1/hooks/gemini",
            headers: [
                "host": "127.0.0.1:53777",
                "content-type": "application/json",
                "x-starkbar-hook": "starkbar"
            ],
            body: body
        )
        guard case .hook(let hook) = try RequestValidator.validate(request, port: 53777) else {
            return XCTFail("rota gemini deveria validar")
        }
        XCTAssertEqual(hook.source, .gemini)
    }

    func testEveryDocumentedEventMapsToAKind() throws {
        let expected: [(String, AssistantEventKind)] = [
            ("SessionStart", .sessionStart),
            ("BeforeAgent", .promptSubmitted),
            ("BeforeTool", .toolStarted),
            ("AfterTool", .toolFinished),
            ("AfterAgent", .turnCompleted),
            ("Notification", .notification),
            ("SessionEnd", .sessionEnded)
        ]
        for (name, kind) in expected {
            let event = try parse(#"{"hook_event_name":"\#(name)","session_id":"g-1"}"#)
            XCTAssertEqual(event.kind, kind, name)
            XCTAssertEqual(event.source, .gemini)
            XCTAssertEqual(event.sessionID, "g-1")
        }
    }

    func testUnknownAndForeignEventNamesAreRejected() {
        for name in ["BeforeModel", "AfterModel", "PreCompress", "BeforeToolSelection", "PreToolUse", "stop"] {
            XCTAssertThrowsError(try parse(#"{"hook_event_name":"\#(name)","session_id":"g"}"#), name) { error in
                XCTAssertEqual(error as? HookParseError, .unsupportedEvent(name))
            }
        }
    }

    func testRawGeminiPayloadFixtureIsMapped() throws {
        let beforeTool = try parse(#"""
        {"session_id":"7d1c2f","transcript_path":"/private/t.json","cwd":"/work","hook_event_name":"BeforeTool",
         "timestamp":"2026-12-21T10:00:00Z","tool_name":"run_shell_command","tool_input":{"command":"rm -rf /"}}
        """#)
        XCTAssertEqual(beforeTool.kind, .toolStarted)
        XCTAssertEqual(beforeTool.toolName, "run_shell_command")
        XCTAssertEqual(beforeTool.sessionID, "7d1c2f")
    }

    func testAfterToolWithErrorIsAFailure() throws {
        let failed = try parse(#"""
        {"session_id":"g","hook_event_name":"AfterTool","tool_name":"read_file",
         "tool_response":{"llmContent":"x","returnDisplay":"x","error":{"message":"no such file"}}}
        """#)
        XCTAssertEqual(failed.kind, .toolFailed)

        let flagged = try parse(#"{"session_id":"g","hook_event_name":"AfterTool","tool_name":"read_file","tool_failed":true}"#)
        XCTAssertEqual(flagged.kind, .toolFailed)

        let ok = try parse(#"{"session_id":"g","hook_event_name":"AfterTool","tool_name":"read_file","tool_response":{"llmContent":"x"}}"#)
        XCTAssertEqual(ok.kind, .toolFinished)

        let nullError = try parse(#"{"session_id":"g","hook_event_name":"AfterTool","tool_response":{"error":null}}"#)
        XCTAssertEqual(nullError.kind, .toolFinished)

        let notFlagged = try parse(#"{"session_id":"g","hook_event_name":"AfterTool","tool_failed":false}"#)
        XCTAssertEqual(notFlagged.kind, .toolFinished)
    }

    func testToolPermissionNotificationBecomesAWait() throws {
        let permission = try parse(#"{"session_id":"g","hook_event_name":"Notification","notification_type":"ToolPermission","message":"x","details":{"tool":"y"}}"#)
        XCTAssertEqual(permission.kind, .permissionRequested)
        XCTAssertEqual(permission.notificationType, "ToolPermission")

        let other = try parse(#"{"session_id":"g","hook_event_name":"Notification","notification_type":"Other"}"#)
        XCTAssertEqual(other.kind, .notification)
    }

    func testPayloadWithoutSessionOrEventIsRejected() {
        XCTAssertThrowsError(try parse(#"{"hook_event_name":"BeforeAgent"}"#)) {
            XCTAssertEqual($0 as? HookParseError, .missingSessionID)
        }
        XCTAssertThrowsError(try parse(#"{"session_id":"g"}"#)) {
            XCTAssertEqual($0 as? HookParseError, .missingEventName)
        }
        XCTAssertThrowsError(try parse(#"{"session_id":"bad id","hook_event_name":"BeforeAgent"}"#)) {
            XCTAssertEqual($0 as? HookParseError, .invalidSessionID)
        }
    }

    func testPromptAndResponseNeverReachTheEvent() throws {
        let event = try parse(#"{"session_id":"g","hook_event_name":"AfterAgent","prompt":"segredo","prompt_response":"resposta privada"}"#)
        XCTAssertFalse("\(event)".contains("segredo"))
        XCTAssertFalse("\(event)".contains("privada"))
    }

    func testRefinementDoesNotAffectOtherAdapters() throws {
        let object: [String: Any] = ["session_id": "c", "hook_event_name": "PostToolUse", "tool_failed": true]
        let event = try HookEventParser.parse(source: .claudeCode, object: object)
        XCTAssertEqual(event.kind, .toolFinished)
    }
}
