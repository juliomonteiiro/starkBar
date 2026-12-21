import XCTest
@testable import StarkBarCore

final class SessionManagerTests: XCTestCase {
    func testWaitingSessionHasPriorityOverNewerIdleSession() {
        let manager = SessionManager()
        let start = EventFactory.epoch
        _ = manager.applying(EventFactory.make(.sessionStart, at: start, session: "a", source: .cursor))
        _ = manager.applying(EventFactory.make(.permissionRequested, at: start.addingTimeInterval(1), session: "b", source: .claudeCode))
        _ = manager.applying(EventFactory.make(.sessionStart, at: start.addingTimeInterval(2), session: "a", source: .cursor))

        let snapshot = manager.snapshot(now: start.addingTimeInterval(2))
        XCTAssertEqual(snapshot.visibleSession?.sessionID, "b")
        XCTAssertEqual(snapshot.visibleState, .waiting)
    }

    func testEndedSessionDoesNotHideAnotherActiveSession() {
        let manager = SessionManager()
        let start = EventFactory.epoch
        _ = manager.applying(EventFactory.make(.promptSubmitted, at: start, session: "a", source: .cursor))
        _ = manager.applying(EventFactory.make(.toolStarted, at: start.addingTimeInterval(1), session: "b", source: .claudeCode))
        let snapshot = manager.applying(EventFactory.make(.sessionEnded, at: start.addingTimeInterval(2), session: "a", source: .cursor))
        XCTAssertEqual(snapshot.visibleSession?.sessionID, "b")
        XCTAssertEqual(snapshot.visibleState, .working)
    }

    func testClaudeDrivesJarvisAndCursorDrivesUltron() {
        let manager = SessionManager()
        let start = EventFactory.epoch
        _ = manager.applying(EventFactory.make(.toolStarted, at: start, session: "a", source: .claudeCode))
        let snapshot = manager.applying(EventFactory.make(.promptSubmitted, at: start.addingTimeInterval(1), session: "b", source: .cursor))

        XCTAssertEqual(snapshot.lanes, [
            AgentLane(mascot: .jarvis, state: .working, sessionCount: 1, lastActivityAt: start),
            AgentLane(mascot: .ultron, state: .thinking, sessionCount: 1, lastActivityAt: start.addingTimeInterval(1))
        ] + MascotKind.introducedInSchemaVersion4.map { AgentLane(mascot: $0, state: .inactive) })
        XCTAssertEqual(snapshot.visibleLanes.count, 2)
    }

    func testLaneWithoutActivityIsNotVisible() {
        let manager = SessionManager()
        let snapshot = manager.applying(EventFactory.make(.toolStarted, session: "b", source: .cursor))

        XCTAssertEqual(snapshot.visibleLanes.map(\.mascot), [.ultron])
        XCTAssertEqual(snapshot.lanes.first(where: { $0.mascot == .jarvis })?.state, .inactive)
    }

    func testFinishedSessionGoingIdleDoesNotHideAnotherWorkingSession() {
        let manager = SessionManager()
        let start = EventFactory.epoch
        _ = manager.applying(EventFactory.make(.toolStarted, at: start, session: "b", source: .claudeCode))
        _ = manager.applying(EventFactory.make(.turnCompleted, at: start.addingTimeInterval(1), session: "a", source: .cursor))
        XCTAssertEqual(manager.snapshot(now: start.addingTimeInterval(1)).visibleState, .completed)

        let snapshot = manager.markFeedbackAsIdle(sessionKey: "cursor:a", now: start.addingTimeInterval(5))
        XCTAssertEqual(snapshot.visibleSession?.sessionID, "b")
        XCTAssertEqual(snapshot.visibleState, .working)
    }

    func testErrorFeedbackReturnsToIdle() {
        let manager = SessionManager()
        let start = EventFactory.epoch
        _ = manager.applying(EventFactory.make(.turnFailed, at: start, session: "a", source: .cursor))
        let snapshot = manager.markFeedbackAsIdle(sessionKey: "cursor:a", now: start.addingTimeInterval(4))
        XCTAssertEqual(snapshot.visibleState, .idle)
    }

    func testStaleWorkReturnsToIdleWhenNoHookArrives() {
        let manager = SessionManager(staleWorkTimeout: 60)
        let start = EventFactory.epoch
        _ = manager.applying(EventFactory.make(.promptSubmitted, at: start, session: "a", source: .claudeCode))
        XCTAssertEqual(manager.snapshot(now: start.addingTimeInterval(30)).visibleState, .thinking)
        XCTAssertEqual(manager.snapshot(now: start.addingTimeInterval(61)).visibleState, .idle)
    }

    func testDuplicateEventsAreIgnored() {
        let manager = SessionManager(duplicateWindow: 1)
        let start = EventFactory.epoch
        _ = manager.applying(EventFactory.make(.toolStarted, at: start, session: "a", source: .cursor))
        let snapshot = manager.applying(EventFactory.make(.toolStarted, at: start.addingTimeInterval(0.1), session: "a", source: .cursor))
        XCTAssertEqual(snapshot.sessions.count, 1)
        XCTAssertEqual(snapshot.visibleState, .working)
    }
}
