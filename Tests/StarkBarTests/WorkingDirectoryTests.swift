import XCTest
@testable import StarkBarCore

@MainActor
private final class RecordingTapSystem: TapActionSystem {
    var openedFolders: [(URL, String)] = []
    var directories: Set<String> = []

    func open(url: URL) -> Bool { true }
    func isDirectory(_ url: URL) -> Bool { directories.contains(url.path) }
    func open(folder: URL, withApplicationBundleIdentifier bundleIdentifier: String) -> Bool {
        openedFolders.append((folder, bundleIdentifier))
        return true
    }
    func copyToPasteboard(_ text: String) {}
    func launch(executable: URL, arguments: [String]) -> Bool { true }
}

final class WorkingDirectoryParserTests: XCTestCase {
    private func parse(_ source: AgentSource, _ json: String) throws -> AssistantEvent {
        try HookEventParser.parse(source: source, data: Data(json.utf8))
    }

    func testAbsoluteDirectoryIsKeptForEveryAgent() throws {
        let cases: [(AgentSource, String)] = [
            (.claudeCode, #"{"hook_event_name":"Stop","session_id":"s","cwd":"/Users/x/proj"}"#),
            (.cursor, #"{"hook_event_name":"stop","conversation_id":"s","cwd":"/Users/x/proj"}"#),
            (.codex, #"{"hook_event_name":"Stop","session_id":"s","cwd":"/Users/x/proj"}"#),
            (.gemini, #"{"hook_event_name":"AfterAgent","session_id":"s","cwd":"/Users/x/proj"}"#),
            (.copilot, #"{"hook_event_name":"agentStop","sessionId":"s","cwd":"/Users/x/proj"}"#)
        ]
        for (source, json) in cases {
            XCTAssertEqual(try parse(source, json).workingDirectory, "/Users/x/proj", source.rawValue)
        }
    }

    func testUnsafeOrMalformedDirectoriesAreDropped() throws {
        let tooLong = "/" + String(repeating: "a", count: HookEventParser.maximumWorkingDirectoryLength)
        let values: [Any] = ["relativo", "~/x", "", "/a/../b", "/a/\u{07}b", "/a\nb", tooLong, 42, ["/x"], NSNull()]
        for value in values {
            let object: [String: Any] = ["hook_event_name": "Stop", "session_id": "s", "cwd": value]
            let event = try HookEventParser.parse(source: .codex, object: object)
            XCTAssertNil(event.workingDirectory, "\(value)")
        }
        let missing = try parse(.codex, #"{"hook_event_name":"Stop","session_id":"s"}"#)
        XCTAssertNil(missing.workingDirectory)
    }

    func testOnlyTheDirectoryIsCarriedNothingElseFromThePayload() throws {
        let secret = "SEGREDO-\(UUID().uuidString)"
        let event = try parse(.claudeCode, """
        {"hook_event_name":"UserPromptSubmit","session_id":"s","cwd":"/Users/x/proj","prompt":"\(secret)",
         "tool_input":{"command":"\(secret)"},"transcript_path":"/tmp/\(secret)","last_assistant_message":"\(secret)"}
        """)
        XCTAssertEqual(event.workingDirectory, "/Users/x/proj")
        XCTAssertFalse(String(reflecting: event).replacingOccurrences(of: "/Users/x/proj", with: "").contains(secret))
    }
}

@MainActor
final class WorkingDirectorySessionTests: XCTestCase {
    private func event(
        _ kind: AssistantEventKind,
        session: String,
        source: AgentSource,
        at offset: TimeInterval,
        cwd: String?
    ) -> AssistantEvent {
        var event = EventFactory.make(kind, at: EventFactory.epoch.addingTimeInterval(offset), session: session, source: source)
        event.workingDirectory = cwd
        return event
    }

    func testSessionKeepsTheLatestDirectoryAndEventsWithoutOneKeepTheOldValue() {
        let manager = SessionManager()
        manager.apply(event(.sessionStart, session: "a", source: .codex, at: 0, cwd: "/work/um"), now: EventFactory.epoch)
        manager.apply(event(.promptSubmitted, session: "a", source: .codex, at: 1, cwd: nil), now: EventFactory.epoch.addingTimeInterval(1))
        XCTAssertEqual(manager.snapshot(now: EventFactory.epoch.addingTimeInterval(1)).sessions.first?.workingDirectory, "/work/um")
        manager.apply(event(.toolStarted, session: "a", source: .codex, at: 2, cwd: "/work/dois"), now: EventFactory.epoch.addingTimeInterval(2))
        XCTAssertEqual(manager.snapshot(now: EventFactory.epoch.addingTimeInterval(2)).sessions.first?.workingDirectory, "/work/dois")
    }

    private func makeCoordinator(system: RecordingTapSystem, home: URL, clock: TestClock, preferences: StarkBarPreferences) -> AssistantCoordinator {
        AssistantCoordinator(
            preferences: preferences,
            globalBridge: FakeGlobalBridge(clock: clock),
            hookManagerFactory: { TempHome.makeManager(home: home, port: $0) },
            serverFactory: { LocalHTTPServer(port: $0) },
            time: clock.timeSource,
            appFocus: AppFocusService(workspace: FakeWorkspace()),
            tapSystem: system
        )
    }

    func testOpenSessionFolderUsesTheLatestDirectoryOfThatAgentOnly() throws {
        let home = try TempHome.make(for: self)
        let clock = TestClock()
        let system = RecordingTapSystem()
        system.directories = ["/work/codex-novo", "/work/codex-velho", "/work/claude"]
        var preferences = StarkBarPreferences.standard
        preferences[agent: .friday].tapAction = .openProject
        preferences[agent: .jarvis].tapAction = .openProject
        let coordinator = makeCoordinator(system: system, home: home, clock: clock, preferences: preferences)

        coordinator.apply(event(.sessionStart, session: "old", source: .codex, at: 0, cwd: "/work/codex-velho"))
        coordinator.apply(event(.sessionStart, session: "new", source: .codex, at: 5, cwd: "/work/codex-novo"))
        coordinator.apply(event(.sessionStart, session: "c", source: .claudeCode, at: 9, cwd: "/work/claude"))

        XCTAssertEqual(coordinator.latestWorkingDirectory(for: .friday), "/work/codex-novo")
        XCTAssertEqual(coordinator.latestWorkingDirectory(for: .jarvis), "/work/claude")
        XCTAssertNil(coordinator.latestWorkingDirectory(for: .edith))

        XCTAssertEqual(coordinator.handleTouchBarTap(on: .friday), .projectOpened)
        XCTAssertEqual(system.openedFolders.last?.0.path, "/work/codex-novo")
        XCTAssertEqual(system.openedFolders.last?.1, AgentPreferences.DefaultApps.terminal)
    }

    func testOpenSessionFolderFallsBackWhenNoDirectoryOrItDisappeared() throws {
        let home = try TempHome.make(for: self)
        let clock = TestClock()
        let system = RecordingTapSystem()
        var preferences = StarkBarPreferences.standard
        preferences[agent: .friday].tapAction = .openProject
        let coordinator = makeCoordinator(system: system, home: home, clock: clock, preferences: preferences)

        guard case .projectUnknown = coordinator.handleTouchBarTap(on: .friday) else {
            return XCTFail("sem diretório conhecido deveria cair para focar o app")
        }
        coordinator.apply(event(.sessionStart, session: "s", source: .codex, at: 0, cwd: "/work/sumiu"))
        guard case .projectUnknown = coordinator.handleTouchBarTap(on: .friday) else {
            return XCTFail("pasta inexistente não pode ser aberta")
        }
        XCTAssertTrue(system.openedFolders.isEmpty)
    }
}

@MainActor
final class WorkingDirectoryPrivacyTests: XCTestCase {
    func testDirectoryNeverReachesLogsRecentEventsOrTheDiagnosticsReport() async throws {
        let secretDirectory = "/Users/privado/SEGREDO-\(UUID().uuidString)"
        let logs = LogCapture.install(for: self)
        let fixture = try CoordinatorFixture.make(for: self, ephemeralPort: true)
        let coordinator = fixture.coordinator
        coordinator.start()
        let running = await waitUntilOnMain { coordinator.serverRunning }
        XCTAssertTrue(running)
        let port = coordinator.serverPort

        let body = #"{"hook_event_name":"UserPromptSubmit","session_id":"cwd-1","cwd":"\#(secretDirectory)","prompt":"x"}"#
        let request = RawHTTP.post(port: port, path: "/v1/hooks/claude", body: body)
        let status = await Task.detached { RawHTTP.status(RawHTTP.exchange(port: port, request: request)) }.value
        XCTAssertEqual(status, 200)

        let stored = await waitUntilOnMain { coordinator.latestWorkingDirectory(for: .jarvis) == secretDirectory }
        XCTAssertTrue(stored, "o diretório fica só na sessão em memória, para abrir a pasta")
        let recorded = await waitUntilOnMain { logs.text.contains("Evento recebido") }
        XCTAssertTrue(recorded)

        XCTAssertFalse(logs.text.contains("SEGREDO-"), logs.text)
        XCTAssertFalse(coordinator.lastEventDescription.contains("SEGREDO-"))
        XCTAssertFalse(String(reflecting: coordinator.recentEvents).contains("SEGREDO-"))

        let session = try XCTUnwrap(coordinator.snapshot().sessions.first)
        XCTAssertEqual(session.workingDirectory, secretDirectory)
        let input = DiagnosticsFactory.input {
            $0.sessions = [session]
            $0.events = coordinator.recentEvents.newestFirst
        }
        let report = DiagnosticsReportBuilder.build(input)
        XCTAssertFalse(report.contains("SEGREDO-"), report)
        XCTAssertFalse(report.contains("/Users/privado"))
        let model = DiagnosticsViewModel(input: input)
        XCTAssertFalse(String(reflecting: model.cards).contains("SEGREDO-"))
    }
}
