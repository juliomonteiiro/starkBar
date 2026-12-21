import AppKit
import XCTest
@testable import StarkBarCore

final class SessionLifecycleTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func testSessionTimeoutsAreCentralizedWithSaneValues() {
        XCTAssertEqual(SessionTimeouts.orphanWaiting, 300)
        XCTAssertEqual(SessionTimeouts.inactiveRetention, 300)
        XCTAssertEqual(SessionTimeouts.maximumSessions, 64)
        XCTAssertGreaterThan(SessionTimeouts.toolInFlightWindow, StarkBarPreferences.Defaults.staleWorkTimeoutSeconds)
    }

    func testInterruptEventsAbortTheTurnInsteadOfFailingIt() throws {
        let interrupt = try HookEventParser.parse(
            source: .claudeCode,
            data: Data(#"{"hook_event_name":"Interrupt","session_id":"s1","source":"user","reason":"stop","via":"terminal"}"#.utf8)
        )
        XCTAssertEqual(interrupt.kind, .turnAborted)
        let failure = try HookEventParser.parse(
            source: .claudeCode,
            data: Data(#"{"hook_event_name":"PostToolUseFailure","session_id":"s1","tool_name":"Bash","is_interrupt":true}"#.utf8)
        )
        XCTAssertEqual(failure.kind, .turnAborted)
        let stopFailure = try HookEventParser.parse(source: .claudeCode, data: Data(#"{"hook_event_name":"StopFailure","session_id":"s1"}"#.utf8))
        XCTAssertEqual(stopFailure.kind, .turnFailed)
    }

    func testInterruptReturnsWorkingAndWaitingSessionsToIdleAndClearsSubagents() {
        for state in [AssistantEventKind.toolStarted, .permissionRequested, .promptSubmitted] {
            let manager = SessionManager(duplicateWindow: 0)
            _ = manager.apply(EventFactory.make(state, at: t0), now: t0)
            _ = manager.apply(EventFactory.make(.subagentStarted, at: t0.addingTimeInterval(1), subagentID: "a"), now: t0)
            let snapshot = manager.apply(EventFactory.make(.turnAborted, at: t0.addingTimeInterval(2)), now: t0.addingTimeInterval(2))
            XCTAssertEqual(snapshot.sessions.first?.state, .idle, "\(state)")
            XCTAssertEqual(snapshot.sessions.first?.subagents.count, 0)
            XCTAssertTrue(snapshot.visibleLanes.isEmpty)
        }
    }

    func testPermissionDeniedFailureStillProducesNoGlitchOrAbort() throws {
        let json = Data(#"{"hook_event_name":"postToolUseFailure","conversation_id":"c","tool_name":"Shell","failure_type":"permission_denied","is_interrupt":false}"#.utf8)
        XCTAssertEqual(try HookEventParser.parse(source: .cursor, data: json).kind, .toolFinished)
    }

    func testCursorThoughtIsAThinkingTickNotAPrompt() throws {
        let json = Data(#"{"hook_event_name":"afterAgentThought","conversation_id":"c"}"#.utf8)
        XCTAssertEqual(try HookEventParser.parse(source: .cursor, data: json).kind, .thinkingTick)
    }

    func testThinkingTickOnlyMovesIdleThinkingAndWorking() {
        let tick = EventFactory.make(.thinkingTick, at: t0)
        for state in [AssistantState.idle, .thinking, .working] {
            XCTAssertEqual(StateMachine.nextState(from: state, event: tick), .thinking, "\(state)")
        }
        for state in [AssistantState.waiting, .completed, .error, .inactive] {
            XCTAssertEqual(StateMachine.nextState(from: state, event: tick), state, "\(state)")
        }
    }

    func testThinkingTickKeepsWaitingSubagentsAndWaitStart() {
        let manager = SessionManager(duplicateWindow: 0)
        _ = manager.apply(EventFactory.make(.toolStarted, at: t0), now: t0)
        _ = manager.apply(EventFactory.make(.subagentStarted, at: t0.addingTimeInterval(1), subagentID: "a"), now: t0)
        _ = manager.apply(EventFactory.make(.permissionRequested, at: t0.addingTimeInterval(2)), now: t0)
        let snapshot = manager.apply(EventFactory.make(.thinkingTick, at: t0.addingTimeInterval(10)), now: t0.addingTimeInterval(10))
        XCTAssertEqual(snapshot.sessions.first?.state, .waiting)
        XCTAssertEqual(snapshot.sessions.first?.subagents.count, 1)
        XCTAssertEqual(snapshot.sessions.first?.waitingSince, t0.addingTimeInterval(2))
    }

    func testThinkingTickKeepsSubagentsWhileThinking() {
        let manager = SessionManager(duplicateWindow: 0)
        _ = manager.apply(EventFactory.make(.promptSubmitted, at: t0), now: t0)
        _ = manager.apply(EventFactory.make(.subagentStarted, at: t0.addingTimeInterval(1), subagentID: "a"), now: t0)
        let snapshot = manager.apply(EventFactory.make(.thinkingTick, at: t0.addingTimeInterval(2)), now: t0)
        XCTAssertEqual(snapshot.sessions.first?.state, .thinking)
        XCTAssertEqual(snapshot.sessions.first?.subagents.count, 1)
    }

    func testThinkingTickDoesNotOpenUnknownOrFinishedSessions() {
        let manager = SessionManager(duplicateWindow: 0)
        XCTAssertTrue(manager.apply(EventFactory.make(.thinkingTick, at: t0), now: t0).sessions.isEmpty)
        _ = manager.apply(EventFactory.make(.turnCompleted, at: t0.addingTimeInterval(1)), now: t0)
        XCTAssertEqual(manager.apply(EventFactory.make(.thinkingTick, at: t0.addingTimeInterval(2)), now: t0).visibleState, .completed)
    }

    func testLateEventsDoNotResurrectFinishedSessions() {
        let late: [AssistantEventKind] = [.toolFinished, .toolFailed, .notification, .subagentStarted, .thinkingTick]
        let endings: [(AssistantEventKind, AssistantState)] = [
            (.sessionEnded, .inactive), (.turnCompleted, .completed), (.turnFailed, .error), (.turnAborted, .idle)
        ]
        for (ending, expected) in endings {
            for kind in late where !(expected == .idle && kind == .thinkingTick) {
                let manager = SessionManager(duplicateWindow: 0)
                _ = manager.apply(EventFactory.make(.toolStarted, at: t0), now: t0)
                _ = manager.apply(EventFactory.make(ending, at: t0.addingTimeInterval(1)), now: t0)
                let snapshot = manager.apply(
                    EventFactory.make(kind, at: t0.addingTimeInterval(2), notification: "permission_prompt"),
                    now: t0.addingTimeInterval(2)
                )
                XCTAssertEqual(snapshot.sessions.first?.state, expected, "\(ending) + \(kind)")
                XCTAssertEqual(snapshot.sessions.first?.lastActivityAt, t0.addingTimeInterval(1), "\(ending) + \(kind)")
                XCTAssertEqual(snapshot.sessions.first?.subagents.count, 0)
            }
        }
    }

    func testLateEventsNeverCreateSessions() {
        for kind in [AssistantEventKind.toolFinished, .toolFailed, .notification, .subagentStarted, .subagentStopped, .turnAborted, .sessionEnded] {
            let manager = SessionManager(duplicateWindow: 0)
            let snapshot = manager.apply(EventFactory.make(kind, at: t0, notification: "permission_prompt"), now: t0)
            XCTAssertTrue(snapshot.sessions.isEmpty, "\(kind)")
        }
    }

    func testPromptAndToolStartReopenInactiveSessions() {
        for kind in [AssistantEventKind.promptSubmitted, .toolStarted] {
            let manager = SessionManager(duplicateWindow: 0)
            _ = manager.apply(EventFactory.make(.toolStarted, at: t0), now: t0)
            _ = manager.apply(EventFactory.make(.sessionEnded, at: t0.addingTimeInterval(1)), now: t0)
            let snapshot = manager.apply(EventFactory.make(kind, at: t0.addingTimeInterval(2)), now: t0.addingTimeInterval(2))
            XCTAssertEqual(snapshot.visibleState, kind == .toolStarted ? .working : .thinking)
            XCTAssertNil(snapshot.sessions.first?.inactiveSince)
        }
    }

    func testToolFinishedStillResolvesWaitingAndKeepsTurnAlive() {
        let manager = SessionManager(duplicateWindow: 0)
        _ = manager.apply(EventFactory.make(.permissionRequested, at: t0), now: t0)
        XCTAssertEqual(manager.apply(EventFactory.make(.toolFinished, at: t0.addingTimeInterval(1)), now: t0).visibleState, .thinking)
    }

    func testNotificationWaitingTypesOnlyApplyInsideATurn() {
        let notification = EventFactory.make(.notification, at: t0, notification: "permission_prompt")
        XCTAssertEqual(StateMachine.nextState(from: .thinking, event: notification), .waiting)
        XCTAssertEqual(StateMachine.nextState(from: .working, event: notification), .waiting)
        for state in [AssistantState.idle, .completed, .error, .inactive] {
            XCTAssertEqual(StateMachine.nextState(from: state, event: notification), state)
        }
    }

    func testInactiveSessionsArePrunedAfterRetention() {
        let manager = SessionManager(duplicateWindow: 0)
        _ = manager.apply(EventFactory.make(.toolStarted, at: t0), now: t0)
        _ = manager.apply(EventFactory.make(.sessionEnded, at: t0.addingTimeInterval(1)), now: t0.addingTimeInterval(1))
        let retained = t0.addingTimeInterval(1 + SessionTimeouts.inactiveRetention - 1)
        XCTAssertEqual(manager.snapshot(now: retained).sessions.count, 1)
        let pruned = t0.addingTimeInterval(1 + SessionTimeouts.inactiveRetention + 1)
        XCTAssertTrue(manager.snapshot(now: pruned).sessions.isEmpty)
    }

    func testExpiredSessionsAreAlsoPrunedAfterRetention() {
        let manager = SessionManager(inactivityTimeout: 300, staleWorkTimeout: 60)
        _ = manager.apply(EventFactory.make(.promptSubmitted, at: t0), now: t0)
        let expiredAt = t0.addingTimeInterval(400)
        XCTAssertEqual(manager.snapshot(now: expiredAt).sessions.first?.state, .inactive)
        XCTAssertTrue(manager.snapshot(now: expiredAt.addingTimeInterval(SessionTimeouts.inactiveRetention + 1)).sessions.isEmpty)
    }

    func testSessionCountIsCappedEvictingInactiveAndOldestFirst() {
        let manager = SessionManager(duplicateWindow: 0)
        _ = manager.apply(EventFactory.make(.permissionRequested, at: t0, session: "keep-waiting"), now: t0)
        for index in 0..<(SessionTimeouts.maximumSessions + 10) {
            let at = t0.addingTimeInterval(Double(index + 1))
            _ = manager.apply(EventFactory.make(.toolStarted, at: at, session: "s\(index)"), now: at)
        }
        let now = t0.addingTimeInterval(Double(SessionTimeouts.maximumSessions + 11))
        let snapshot = manager.snapshot(now: now)
        XCTAssertEqual(snapshot.sessions.count, SessionTimeouts.maximumSessions)
        XCTAssertTrue(snapshot.sessions.contains { $0.sessionID == "keep-waiting" })
        XCTAssertFalse(snapshot.sessions.contains { $0.sessionID == "s0" })
        XCTAssertTrue(snapshot.sessions.contains { $0.sessionID == "s\(SessionTimeouts.maximumSessions + 9)" })
    }

    func testSessionEndedOfUnknownSessionDoesNotCreateOne() {
        let manager = SessionManager(duplicateWindow: 0)
        XCTAssertTrue(manager.apply(EventFactory.make(.sessionEnded, at: t0, session: "ghost"), now: t0).sessions.isEmpty)
    }

    func testExpirationReportsChangeOnlyOnce() {
        let manager = SessionManager(inactivityTimeout: 1_800, staleWorkTimeout: 60)
        _ = manager.apply(EventFactory.make(.promptSubmitted, at: t0), now: t0)
        XCTAssertNil(manager.reconcileExpirations(now: t0.addingTimeInterval(30)))
        let snapshot = manager.reconcileExpirations(now: t0.addingTimeInterval(61))
        XCTAssertEqual(snapshot?.visibleState, .idle)
        XCTAssertNil(manager.reconcileExpirations(now: t0.addingTimeInterval(62)))
    }

    func testExpirationIsStillReportedAfterASilentSnapshotRead() {
        let manager = SessionManager(inactivityTimeout: 1_800, staleWorkTimeout: 60)
        _ = manager.apply(EventFactory.make(.toolStarted, at: t0), now: t0)
        _ = manager.apply(EventFactory.make(.toolFinished, at: t0.addingTimeInterval(1)), now: t0)
        _ = manager.snapshot(now: t0.addingTimeInterval(100))
        XCTAssertNotNil(manager.reconcileExpirations(now: t0.addingTimeInterval(101)))
        XCTAssertNil(manager.reconcileExpirations(now: t0.addingTimeInterval(102)))
    }

    func testOrphanWaitingReturnsToIdleAfterItsOwnTimeout() {
        let manager = SessionManager(duplicateWindow: 0)
        _ = manager.apply(EventFactory.make(.permissionRequested, at: t0), now: t0)
        XCTAssertEqual(manager.snapshot(now: t0.addingTimeInterval(SessionTimeouts.orphanWaiting - 1)).visibleState, .waiting)
        let snapshot = manager.reconcileExpirations(now: t0.addingTimeInterval(SessionTimeouts.orphanWaiting + 1))
        XCTAssertEqual(snapshot?.sessions.first?.state, .idle)
        XCTAssertNil(snapshot?.sessions.first?.waitingSince)
        XCTAssertTrue(snapshot?.visibleLanes.isEmpty ?? false)
    }

    func testAnyEventRenewsTheWaitingTimeout() {
        let manager = SessionManager(duplicateWindow: 0)
        _ = manager.apply(EventFactory.make(.permissionRequested, at: t0), now: t0)
        let renewal = t0.addingTimeInterval(SessionTimeouts.orphanWaiting - 10)
        _ = manager.apply(EventFactory.make(.notification, at: renewal, notification: "permission_prompt"), now: renewal)
        XCTAssertEqual(manager.snapshot(now: renewal.addingTimeInterval(SessionTimeouts.orphanWaiting - 1)).visibleState, .waiting)
    }

    func testRunningToolExtendsTheWorkTimeout() {
        let manager = SessionManager(duplicateWindow: 0, inactivityTimeout: 300, staleWorkTimeout: 60)
        _ = manager.apply(EventFactory.make(.toolStarted, at: t0), now: t0)
        XCTAssertEqual(manager.snapshot(now: t0.addingTimeInterval(61)).visibleState, .working)
        XCTAssertEqual(manager.snapshot(now: t0.addingTimeInterval(SessionTimeouts.toolInFlightWindow - 1)).visibleState, .working)
        XCTAssertEqual(manager.snapshot(now: t0.addingTimeInterval(SessionTimeouts.toolInFlightWindow + 1)).sessions.first?.state, .inactive)
    }

    func testFinishedToolRestoresTheNormalWorkTimeout() {
        let manager = SessionManager(duplicateWindow: 0, staleWorkTimeout: 60)
        _ = manager.apply(EventFactory.make(.toolStarted, at: t0), now: t0)
        _ = manager.apply(EventFactory.make(.toolFinished, at: t0.addingTimeInterval(5)), now: t0)
        XCTAssertEqual(manager.snapshot(now: t0.addingTimeInterval(66)).visibleState, .idle)
    }

    func testWithoutAToolInFlightWorkExpiresAtTheNormalWindow() {
        let manager = SessionManager(duplicateWindow: 0, staleWorkTimeout: 60)
        _ = manager.apply(EventFactory.make(.promptSubmitted, at: t0), now: t0)
        XCTAssertEqual(manager.snapshot(now: t0.addingTimeInterval(61)).visibleState, .idle)
    }

    func testAnonymousStopIsDeterministicRemovingTheOldestIdentifier() {
        var tracker = SubagentTracker()
        for id in ["zeta", "alpha", "mid"] {
            tracker.start(id: id)
        }
        tracker.stop(id: nil)
        XCTAssertEqual(tracker.activeIDs, ["alpha", "mid"])
        tracker.stop(id: nil)
        XCTAssertEqual(tracker.activeIDs, ["mid"])
        tracker.start(id: nil)
        tracker.stop(id: nil)
        XCTAssertEqual(tracker.activeIDs, ["mid"])
        tracker.stop(id: nil)
        tracker.stop(id: nil)
        XCTAssertEqual(tracker.count, 0)
    }

    func testIdentifiedSubagentEventsAreDeduplicatedPerSessionKindAndIdentifier() {
        let manager = SessionManager(duplicateWindow: 1)
        _ = manager.apply(EventFactory.make(.toolStarted, at: t0), now: t0)
        _ = manager.apply(EventFactory.make(.subagentStarted, at: t0, subagentID: "a"), now: t0)
        _ = manager.apply(EventFactory.make(.subagentStarted, at: t0, subagentID: "b"), now: t0)
        _ = manager.apply(EventFactory.make(.subagentStopped, at: t0, subagentID: "a"), now: t0)
        _ = manager.apply(EventFactory.make(.subagentStopped, at: t0.addingTimeInterval(0.2), subagentID: "a"), now: t0.addingTimeInterval(0.2))
        let snapshot = manager.snapshot(now: t0.addingTimeInterval(0.3))
        XCTAssertEqual(snapshot.sessions.first?.subagents.activeIDs, ["b"])
        XCTAssertEqual(snapshot.sessions.first?.lastActivityAt, t0)
    }

    func testSubagentDedupeDoesNotMixSessionsOrSources() {
        let manager = SessionManager(duplicateWindow: 1)
        for (source, session) in [(AgentSource.claudeCode, "s1"), (.claudeCode, "s2"), (.cursor, "s1")] {
            _ = manager.apply(EventFactory.make(.toolStarted, at: t0, session: session, source: source), now: t0)
            _ = manager.apply(EventFactory.make(.subagentStarted, at: t0, session: session, source: source, subagentID: "same"), now: t0)
        }
        XCTAssertEqual(manager.snapshot(now: t0).sessions.map(\.subagents.count), [1, 1, 1])
    }

    func testAnonymousStopOfAnotherSessionIsIgnored() {
        let manager = SessionManager(duplicateWindow: 0)
        _ = manager.apply(EventFactory.make(.toolStarted, at: t0, session: "a"), now: t0)
        _ = manager.apply(EventFactory.make(.toolStarted, at: t0, session: "b"), now: t0)
        _ = manager.apply(EventFactory.make(.subagentStarted, at: t0, session: "a", subagentID: "x"), now: t0)
        _ = manager.apply(EventFactory.make(.subagentStopped, at: t0, session: "b"), now: t0)
        XCTAssertEqual(manager.snapshot(now: t0).lanes.first?.subagentCount, 1)
    }

    func testSnapshotOrderingBreaksTiesByKey() {
        let manager = SessionManager(duplicateWindow: 0)
        for session in ["delta", "alpha", "charlie", "bravo"] {
            _ = manager.apply(EventFactory.make(.toolStarted, at: t0, session: session), now: t0)
        }
        let keys = manager.snapshot(now: t0).sessions.map(\.sessionID)
        XCTAssertEqual(keys, ["alpha", "bravo", "charlie", "delta"])

        let mixed = SessionManager(duplicateWindow: 0)
        _ = mixed.apply(EventFactory.make(.toolStarted, at: t0, session: "x", source: .cursor), now: t0)
        _ = mixed.apply(EventFactory.make(.toolStarted, at: t0, session: "x", source: .claudeCode), now: t0)
        XCTAssertEqual(mixed.snapshot(now: t0).sessions.map(\.key), ["claude:x", "cursor:x"])
    }

    func testIdentifiersWithControlCharactersOrExcessLengthAreRejected() throws {
        func parse(_ object: [String: Any]) throws -> AssistantEvent {
            try HookEventParser.parse(source: .claudeCode, object: object)
        }
        XCTAssertThrowsError(try parse(["hook_event_name": "Stop", "session_id": "a\nb"])) {
            XCTAssertEqual($0 as? HookParseError, .invalidSessionID)
        }
        XCTAssertThrowsError(try parse(["hook_event_name": "Stop", "session_id": "forged\r[ERROR] x"]))
        XCTAssertThrowsError(try parse(["hook_event_name": "Stop", "session_id": String(repeating: "a", count: 81)]))
        XCTAssertEqual(try parse(["hook_event_name": "Stop", "session_id": " ok-1 \n"]).sessionID, "ok-1")

        let event = try parse([
            "hook_event_name": "Notification",
            "session_id": "s",
            "tool_name": "Bash\nforged",
            "notification_type": "permission prompt"
        ])
        XCTAssertNil(event.toolName)
        XCTAssertNil(event.notificationType)
        XCTAssertEqual(try parse(["hook_event_name": "PreToolUse", "session_id": "s", "tool_name": "mcp__srv__do-it"]).toolName, "mcp__srv__do-it")
    }

    func testUnsupportedEventNameIsSafeToLog() {
        let object: [String: Any] = ["hook_event_name": "Evil\nEvent", "session_id": "s"]
        XCTAssertThrowsError(try HookEventParser.parse(source: .claudeCode, object: object)) {
            XCTAssertEqual($0 as? HookParseError, .unsupportedEvent("invalid"))
        }
        let known: [String: Any] = ["hook_event_name": "Teleport", "session_id": "s"]
        XCTAssertThrowsError(try HookEventParser.parse(source: .claudeCode, object: known)) {
            XCTAssertEqual($0 as? HookParseError, .unsupportedEvent("Teleport"))
        }
    }

    @MainActor
    func testCoordinatorRefreshesAndNotifiesWhenAnExpirationHappens() throws {
        let bridge = FakeGlobalBridge()
        bridge.isAvailable = false
        let coordinator = try CoordinatorFixture.make(for: self, clock: TestClock(t0), bridge: bridge).coordinator
        var changes = 0
        coordinator.onChange = { changes += 1 }
        _ = coordinator.sessionManager.apply(EventFactory.make(.permissionRequested, at: t0), now: t0)

        coordinator.reconcileExpirations(now: t0.addingTimeInterval(10))
        XCTAssertEqual(changes, 0)

        _ = coordinator.sessionManager.snapshot(now: t0.addingTimeInterval(SessionTimeouts.orphanWaiting + 5))
        coordinator.reconcileExpirations(now: t0.addingTimeInterval(SessionTimeouts.orphanWaiting + 6))
        XCTAssertEqual(changes, 1)
        XCTAssertEqual(coordinator.sessionManager.snapshot(now: t0.addingTimeInterval(SessionTimeouts.orphanWaiting + 6)).visibleState, .idle)

        coordinator.reconcileExpirations(now: t0.addingTimeInterval(SessionTimeouts.orphanWaiting + 30))
        XCTAssertEqual(changes, 1)
    }
}
