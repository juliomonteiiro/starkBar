import XCTest
@testable import StarkBarCore

final class CodexAdapterTests: XCTestCase {
    private func parse(_ json: String) throws -> AssistantEvent {
        try HookEventParser.parse(source: .codex, data: Data(json.utf8))
    }

    private let sensitiveFields = #""prompt":"segredo","tool_input":{"command":"rm -rf /"},"tool_response":"saida","last_assistant_message":"resposta","transcript_path":"/private/t.jsonl""#

    func testAdapterIsImplementedWithTheClosedEventList() {
        let adapter = AgentCatalog.adapter(for: .codex)
        XCTAssertTrue(adapter.isImplemented)
        XCTAssertEqual(adapter.installedEvents, [
            "SessionStart", "UserPromptSubmit", "PreToolUse", "PermissionRequest", "PostToolUse",
            "Stop", "Interrupt", "SubagentStart", "SubagentStop", "SessionEnd"
        ])
        XCTAssertTrue(AgentCatalog.installableSources.contains(.codex))
        XCTAssertEqual(AgentCatalog.source(forRoute: "/v1/hooks/codex"), .codex)
    }

    func testEveryDocumentedEventMapsToAnInternalKind() throws {
        let expected: [(String, AssistantEventKind)] = [
            ("SessionStart", .sessionStart),
            ("UserPromptSubmit", .promptSubmitted),
            ("PreToolUse", .toolStarted),
            ("PermissionRequest", .permissionRequested),
            ("PostToolUse", .toolFinished),
            ("Stop", .turnCompleted),
            ("Interrupt", .turnAborted),
            ("SubagentStart", .subagentStarted),
            ("SubagentStop", .subagentStopped),
            ("SessionEnd", .sessionEnded)
        ]
        for (name, kind) in expected {
            let event = try parse(#"{"hook_event_name":"\#(name)","session_id":"thr_1","cwd":"/work","agent_id":"ag-1","turn_id":"t1"}"#)
            XCTAssertEqual(event.kind, kind, name)
            XCTAssertEqual(event.source, .codex)
        }
    }

    func testUndocumentedAndForeignEventsAreRejected() {
        for name in ["PreCompact", "PostCompact", "PreModelRequest", "PostModelRequest", "beforeSubmitPrompt", "StopFailure", "Notification", "afterAgentThought"] {
            XCTAssertThrowsError(try parse(#"{"hook_event_name":"\#(name)","session_id":"a"}"#), name) {
                XCTAssertEqual($0 as? HookParseError, .unsupportedEvent(name))
            }
        }
    }

    func testToolPayloadKeepsOnlySessionAndToolName() throws {
        let event = try parse(#"""
        {"session_id":"019e-abc","transcript_path":"/private/t.jsonl","cwd":"/Users/x/proj","hook_event_name":"PreToolUse",
         "model":"gpt-5","turn_id":"turn-1","permission_mode":"default","tool_name":"Bash","tool_use_id":"call_1",
         "tool_input":{"command":"cat ~/.ssh/id_rsa"}}
        """#)
        XCTAssertEqual(event.sessionID, "019e-abc")
        XCTAssertEqual(event.toolName, "Bash")
        XCTAssertEqual(event.kind, .toolStarted)
        XCTAssertNil(event.subagentID)
        XCTAssertFalse(event.isTestEvent)
    }

    func testMcpToolNamesAreKept() throws {
        let event = try parse(#"{"hook_event_name":"PostToolUse","session_id":"s","tool_name":"mcp__filesystem__read_file"}"#)
        XCTAssertEqual(event.toolName, "mcp__filesystem__read_file")
        XCTAssertEqual(event.kind, .toolFinished)
    }

    func testSubagentEventsUseTheParentSessionAndCarryTheAgentID() throws {
        let start = try parse(#"{"hook_event_name":"SubagentStart","session_id":"parent-1","agent_id":"sub-9","agent_type":"explorer","turn_id":"t"}"#)
        XCTAssertEqual(start.kind, .subagentStarted)
        XCTAssertEqual(start.sessionID, "parent-1")
        XCTAssertEqual(start.subagentID, "sub-9")
        let stop = try parse(#"{"hook_event_name":"SubagentStop","session_id":"parent-1","agent_id":"sub-9","stop_hook_active":false,\#(sensitiveFields)}"#)
        XCTAssertEqual(stop.kind, .subagentStopped)
        XCTAssertEqual(stop.subagentID, "sub-9")
    }

    func testStopWithoutStatusCompletesTheTurn() throws {
        let event = try parse(#"{"hook_event_name":"Stop","session_id":"s","stop_hook_active":false,\#(sensitiveFields)}"#)
        XCTAssertEqual(event.kind, .turnCompleted)
    }

    func testInvalidSessionIdentifiersAreRejected() {
        XCTAssertThrowsError(try parse(#"{"hook_event_name":"Stop","session_id":"bad id/../x"}"#)) {
            XCTAssertEqual($0 as? HookParseError, .invalidSessionID)
        }
        XCTAssertThrowsError(try parse(#"{"hook_event_name":"Stop"}"#)) {
            XCTAssertEqual($0 as? HookParseError, .missingSessionID)
        }
    }

    func testRouteIsAcceptedByTheValidator() throws {
        let body = Data(#"{"hook_event_name":"Stop","session_id":"s"}"#.utf8)
        let request = HTTPRequest(
            method: "POST",
            path: "/v1/hooks/codex",
            headers: ["host": "127.0.0.1:53777", "x-starkbar-hook": "starkbar", "content-type": "application/json"],
            body: body
        )
        guard case .hook(let validated) = try RequestValidator.validate(request, port: 53_777) else {
            return XCTFail("rota inesperada")
        }
        XCTAssertEqual(validated.source, .codex)
    }

    func testModesAreDeclaredAndOnlyHooksAndNotifyHaveInstallers() {
        let adapter = CodexAdapter()
        let context = AgentInstallContext(homeDirectory: TempHome.unusedURL(), port: 53_777)
        XCTAssertEqual(adapter.supportedModes, [.cliHooks, .alternativeCommand, .manual])
        XCTAssertNotNil(adapter.installation(for: .cliHooks, in: context))
        XCTAssertNil(adapter.installation(for: .alternativeCommand, in: context))
        XCTAssertNil(adapter.installation(for: .manual, in: context))
        XCTAssertNil(adapter.installation(for: .ideExtension, in: context))
        XCTAssertNotNil(adapter.customModeInstaller(for: .alternativeCommand, in: context))
        XCTAssertNil(adapter.customModeInstaller(for: .cliHooks, in: context))
        XCTAssertEqual(adapter.installation(in: context)?.configurationURL, adapter.installation(for: .cliHooks, in: context)?.configurationURL)
    }

    func testTrustNoticeMentionsTheHooksCommandAndNeverRecommendsBypass() {
        XCTAssertTrue(Strings.Codex.trustHooksNotice.contains("/hooks"))
        XCTAssertTrue(Strings.Codex.trustHooksNotice.contains("nunca usa --dangerously-bypass-hook-trust"))
        let preview = CodexAdapter().installation(in: AgentInstallContext(homeDirectory: TempHome.unusedURL(), port: 53_777))?.previewBlock(false)
        XCTAssertTrue(preview?.contains("/hooks") == true)
    }
}
