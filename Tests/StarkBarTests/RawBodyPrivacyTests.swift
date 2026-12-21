import XCTest
@testable import StarkBarCore

@MainActor
final class RawBodyPrivacyTests: XCTestCase {
    private let secret = "SEGREDO-\(UUID().uuidString)"

    private func sensitiveBody(event: String = "UserPromptSubmit", session: String = "privacy") -> String {
        """
        {"hook_event_name":"\(event)","session_id":"\(session)","tool_name":"Bash",
         "prompt":"\(secret)","tool_input":{"command":"\(secret)","file_path":"/\(secret)"},
         "last_assistant_message":"\(secret)","transcript_path":"/tmp/x/\(secret).jsonl",
         "error":"\(secret)","compact_summary":"\(secret)"}
        """
    }

    func testParsedEventHasOnlyTheClosedFields() throws {
        let event = try HookEventParser.parse(source: .claudeCode, data: Data(sensitiveBody().utf8))

        XCTAssertEqual(
            Mirror(reflecting: event).children.compactMap(\.label),
            ["source", "sessionID", "kind", "toolName", "notificationType", "isTestEvent", "receivedAt", "subagentID", "workingDirectory"],
            "um campo novo em AssistantEvent precisa ser revisado quanto a dados sensíveis"
        )
        XCTAssertFalse(String(reflecting: event).contains(secret))
        XCTAssertEqual(event.toolName, "Bash")
    }

    func testSessionRecordKeepsOnlyClosedFields() {
        let session = AgentSession(source: .claudeCode, sessionID: "s", state: .idle, lastActivityAt: EventFactory.epoch)
        XCTAssertEqual(
            Mirror(reflecting: session).children.compactMap(\.label),
            ["source", "sessionID", "state", "lastActivityAt", "waitingSince", "inactiveSince", "toolInFlight", "subagents", "workingDirectory"]
        )
    }

    func testEndToEndPostNeverReachesLogsStateOrDescription() async throws {
        let logs = LogCapture.install(for: self)
        let fixture = try CoordinatorFixture.make(for: self, ephemeralPort: true)
        let coordinator = fixture.coordinator
        coordinator.start()
        let running = await waitUntilOnMain { coordinator.serverRunning }
        XCTAssertTrue(running)
        let port = coordinator.serverPort

        let valid = RawHTTP.post(port: port, path: "/v1/hooks/claude", body: sensitiveBody())
        let brokenJSON = RawHTTP.post(port: port, path: "/v1/hooks/claude", body: #"{"prompt":"\#(secret)""#)
        let badSession = RawHTTP.post(port: port, path: "/v1/hooks/claude", body: sensitiveBody(session: "id inválido \(secret)"))
        let unknownEvent = RawHTTP.post(port: port, path: "/v1/hooks/cursor", body: sensitiveBody(event: "Desconhecido"))
        let rejectedHeader = RawHTTP.post(port: port, path: "/v1/hooks/claude", body: sensitiveBody(), includeHook: false)
        let sent = await Task.detached {
            [valid, brokenJSON, badSession, unknownEvent, rejectedHeader].map { RawHTTP.status(RawHTTP.exchange(port: port, request: $0)) }
        }.value
        XCTAssertEqual(sent, [200, 400, 200, 200, 403])

        let handled = await waitUntilOnMain { coordinator.snapshot().sessions.contains { $0.sessionID == "privacy" } }
        XCTAssertTrue(handled)
        let flushed = await waitUntilOnMain { logs.text.contains("Evento ignorado") && logs.text.contains("Evento malformado descartado") }
        XCTAssertTrue(flushed)

        XCTAssertFalse(logs.text.isEmpty, "a captura precisa estar funcionando")
        XCTAssertFalse(logs.text.contains(secret), "o corpo apareceu no log:\n\(logs.text)")
        XCTAssertFalse(String(reflecting: coordinator.snapshot()).contains(secret))
        XCTAssertFalse(coordinator.lastEventDescription.contains(secret))
        XCTAssertFalse(String(reflecting: coordinator.hookManager.preview()).contains(secret))
    }
}
