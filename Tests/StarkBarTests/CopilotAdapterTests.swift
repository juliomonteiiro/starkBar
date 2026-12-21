import XCTest
@testable import StarkBarCore

final class CopilotAdapterTests: XCTestCase {
    private func parse(_ json: String) throws -> AssistantEvent {
        try HookEventParser.parse(source: .copilot, data: Data(json.utf8))
    }

    private func request(path: String) -> HTTPRequest {
        HTTPRequest(
            method: "POST",
            path: path,
            headers: [
                "host": "127.0.0.1:53777",
                "content-type": "application/json",
                "x-starkbar-hook": "starkbar"
            ],
            body: Data(#"{"hook_event_name":"Stop","session_id":"s"}"#.utf8)
        )
    }

    func testAdapterIsImplementedAndDeclaresTheDocumentedEvents() {
        let adapter = AgentCatalog.adapter(for: .copilot)
        XCTAssertTrue(adapter.isImplemented)
        XCTAssertEqual(adapter.installedEvents, HookEntryCatalog.copilotEvents)
        XCTAssertEqual(adapter.installedEvents.count, 11)
        XCTAssertEqual(AgentCatalog.definition(for: .vision).testedVersion, CopilotAdapter.testedVersion)
        XCTAssertTrue(AgentCatalog.installableSources.contains(.copilot))
        XCTAssertEqual(adapter.supportedModes, [.cliHooks, .manual])
    }

    func testEveryInstalledEventTranslatesToAKind() {
        let adapter = CopilotAdapter()
        for event in HookEntryCatalog.copilotEvents {
            XCTAssertNotNil(adapter.eventKind(from: event), event)
        }
    }

    func testPascalCaseAndCamelCaseNamesMapToTheSameKinds() {
        let adapter = CopilotAdapter()
        let pairs: [(String, String, AssistantEventKind)] = [
            ("SessionStart", "sessionStart", .sessionStart),
            ("UserPromptSubmit", "userPromptSubmitted", .promptSubmitted),
            ("PreToolUse", "preToolUse", .toolStarted),
            ("PostToolUse", "postToolUse", .toolFinished),
            ("PostToolUseFailure", "postToolUseFailure", .toolFailed),
            ("Stop", "agentStop", .turnCompleted),
            ("SubagentStart", "subagentStart", .subagentStarted),
            ("SubagentStop", "subagentStop", .subagentStopped),
            ("ErrorOccurred", "errorOccurred", .turnFailed),
            ("Notification", "notification", .notification),
            ("SessionEnd", "sessionEnd", .sessionEnded),
            ("PermissionRequest", "permissionRequest", .permissionRequested)
        ]
        for (pascal, camel, kind) in pairs {
            XCTAssertEqual(adapter.eventKind(from: pascal), kind, pascal)
            XCTAssertEqual(adapter.eventKind(from: camel), kind, camel)
        }
        XCTAssertNil(adapter.eventKind(from: "afterAgentThought"))
        XCTAssertNil(adapter.eventKind(from: "preCompact"))
    }

    func testVSCodeCompatibleFixturesParse() throws {
        let sessionStart = try parse(#"{"hook_event_name":"SessionStart","session_id":"cp-1","timestamp":"2026-12-21T10:00:00Z","cwd":"/tmp/p","source":"new"}"#)
        XCTAssertEqual(sessionStart.kind, .sessionStart)
        XCTAssertEqual(sessionStart.sessionID, "cp-1")
        XCTAssertEqual(sessionStart.source, .copilot)

        let prompt = try parse(#"{"hook_event_name":"UserPromptSubmit","session_id":"cp-1","prompt":"segredo"}"#)
        XCTAssertEqual(prompt.kind, .promptSubmitted)

        let tool = try parse(#"{"hook_event_name":"PreToolUse","session_id":"cp-1","tool_name":"Bash","tool_input":{"command":"ls"}}"#)
        XCTAssertEqual(tool.kind, .toolStarted)
        XCTAssertEqual(tool.toolName, "Bash")

        let done = try parse(#"{"hook_event_name":"PostToolUse","session_id":"cp-1","tool_name":"Edit","tool_result":{"result_type":"success","text_result_for_llm":"ok"}}"#)
        XCTAssertEqual(done.kind, .toolFinished)

        let failure = try parse(#"{"hook_event_name":"PostToolUseFailure","session_id":"cp-1","tool_name":"Bash","error":"boom"}"#)
        XCTAssertEqual(failure.kind, .toolFailed)

        let stop = try parse(#"{"hook_event_name":"Stop","session_id":"cp-1","stop_reason":"end_turn","stop_hook_active":false}"#)
        XCTAssertEqual(stop.kind, .turnCompleted)

        let end = try parse(#"{"hook_event_name":"SessionEnd","session_id":"cp-1","reason":"user_exit"}"#)
        XCTAssertEqual(end.kind, .sessionEnded)
    }

    func testCamelCaseFixtureWithSessionIdParses() throws {
        let event = try parse(#"{"hook_event_name":"agentStop","sessionId":"cp-2","timestamp":1766311200000,"cwd":"/tmp","stopReason":"end_turn"}"#)
        XCTAssertEqual(event.kind, .turnCompleted)
        XCTAssertEqual(event.sessionID, "cp-2")
    }

    func testSubagentEventsCarryTheAgentIdentifier() throws {
        let start = try parse(#"{"hook_event_name":"SubagentStart","session_id":"cp-1","agent_id":"agent-7","agent_name":"explore"}"#)
        XCTAssertEqual(start.kind, .subagentStarted)
        XCTAssertEqual(start.subagentID, "agent-7")
        let stop = try parse(#"{"hook_event_name":"SubagentStop","session_id":"cp-1","agent_id":"agent-7","agent_type":"explore","last_assistant_message":"segredo"}"#)
        XCTAssertEqual(stop.kind, .subagentStopped)
        XCTAssertEqual(stop.subagentID, "agent-7")
    }

    func testNotificationTypesDriveTheWaitingState() throws {
        let permission = try parse(#"{"hook_event_name":"Notification","session_id":"cp-1","notification_type":"permission_prompt","message":"Permission needed"}"#)
        XCTAssertEqual(permission.kind, .notification)
        XCTAssertEqual(permission.notificationType, "permission_prompt")
        XCTAssertEqual(StateMachine.nextState(from: .working, event: permission), .waiting)

        let elicitation = try parse(#"{"hook_event_name":"Notification","session_id":"cp-1","notification_type":"elicitation_dialog"}"#)
        XCTAssertEqual(StateMachine.nextState(from: .thinking, event: elicitation), .waiting)
    }

    func testErrorOccurredIsAFailureUnlessRecoverable() throws {
        let fatal = try parse(#"{"hook_event_name":"ErrorOccurred","session_id":"cp-1","error":{"message":"x","name":"Error"},"error_context":"model_call","recoverable":false}"#)
        XCTAssertEqual(fatal.kind, .turnFailed)
        let unknown = try parse(#"{"hook_event_name":"ErrorOccurred","session_id":"cp-1"}"#)
        XCTAssertEqual(unknown.kind, .turnFailed)
        let recoverable = try parse(#"{"hook_event_name":"ErrorOccurred","session_id":"cp-1","recoverable":true}"#)
        XCTAssertEqual(recoverable.kind, .toolFailed)
    }

    func testMissingOrUnknownFieldsAreRejectedWithTypedErrors() {
        XCTAssertThrowsError(try parse(#"{"session_id":"a"}"#)) {
            XCTAssertEqual($0 as? HookParseError, .missingEventName)
        }
        XCTAssertThrowsError(try parse(#"{"hook_event_name":"Stop"}"#)) {
            XCTAssertEqual($0 as? HookParseError, .missingSessionID)
        }
        XCTAssertThrowsError(try parse(#"{"hook_event_name":"PreCompact","session_id":"a"}"#)) {
            XCTAssertEqual($0 as? HookParseError, .unsupportedEvent("PreCompact"))
        }
        XCTAssertThrowsError(try parse(#"{"hook_event_name":"Stop","session_id":"a b"}"#)) {
            XCTAssertEqual($0 as? HookParseError, .invalidSessionID)
        }
    }

    func testRouteResolvesToCopilot() throws {
        XCTAssertEqual(AgentCatalog.definition(for: .copilot)?.route, "/v1/hooks/copilot")
        XCTAssertEqual(AgentCatalog.source(forRoute: "/v1/hooks/copilot"), .copilot)
        let route = try RequestValidator.validate(request(path: "/v1/hooks/copilot"), port: 53777)
        guard case .hook(let hook) = route else {
            return XCTFail("esperava hook")
        }
        XCTAssertEqual(hook.source, .copilot)
    }
}
