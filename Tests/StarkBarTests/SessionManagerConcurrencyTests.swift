import XCTest
@testable import StarkBarCore

final class SessionManagerConcurrencyTests: XCTestCase {
    private let t0 = EventFactory.epoch

    func testManyThreadsApplyingAndReadingKeepTheStateConsistent() {
        let manager = SessionManager(duplicateWindow: 0)
        let sessions = 40
        let perSession = 25
        let start = t0
        let readers = expectation(description: "leitores terminaram")
        readers.expectedFulfillmentCount = 4

        for reader in 0..<4 {
            DispatchQueue.global().async {
                for index in 0..<200 {
                    let snapshot = manager.snapshot(now: start.addingTimeInterval(Double(index)))
                    XCTAssertLessThanOrEqual(snapshot.sessions.count, sessions, "leitor \(reader)")
                    XCTAssertEqual(snapshot.lanes.count, MascotKind.allCases.count)
                }
                readers.fulfill()
            }
        }

        DispatchQueue.concurrentPerform(iterations: sessions) { index in
            let id = "s\(index)"
            let source: AgentSource = index.isMultiple(of: 2) ? .claudeCode : .cursor
            _ = manager.applying(EventFactory.make(.promptSubmitted, at: start, session: id, source: source))
            for step in 0..<perSession {
                let at = start.addingTimeInterval(Double(step))
                _ = manager.apply(EventFactory.make(.subagentStarted, at: at, session: id, source: source, subagentID: "\(id)-\(step)"), now: at)
            }
        }
        wait(for: [readers], timeout: 30)

        let snapshot = manager.snapshot(now: start.addingTimeInterval(Double(perSession)))
        XCTAssertEqual(snapshot.sessions.count, sessions)
        XCTAssertTrue(snapshot.sessions.allSatisfy { $0.state == .thinking })
        let expected = min(perSession, SubagentTracker.maximumTracked)
        XCTAssertTrue(snapshot.sessions.allSatisfy { $0.subagents.count == expected })
        XCTAssertEqual(snapshot.lanes.first { $0.mascot == .jarvis }?.subagentCount, (sessions / 2) * expected)
        XCTAssertEqual(snapshot.lanes.first { $0.mascot == .ultron }?.subagentCount, (sessions / 2) * expected)
    }

    func testConcurrentDuplicatesCountOnce() {
        let manager = SessionManager(duplicateWindow: 5)
        let start = t0
        _ = manager.applying(EventFactory.make(.promptSubmitted, at: start))
        DispatchQueue.concurrentPerform(iterations: 200) { _ in
            _ = manager.apply(EventFactory.make(.subagentStarted, at: start, subagentID: "same"), now: start)
            _ = manager.apply(EventFactory.make(.promptSubmitted, at: start), now: start)
        }
        let snapshot = manager.snapshot(now: start)
        XCTAssertEqual(snapshot.sessions.count, 1)
        XCTAssertEqual(snapshot.sessions.first?.state, .thinking)
        XCTAssertEqual(snapshot.sessions.first?.subagents.count, 1)
    }

    func testSessionLimitIsEnforcedUnderConcurrentLoad() {
        let manager = SessionManager(duplicateWindow: 0)
        let start = t0
        let total = SessionTimeouts.maximumSessions + 36
        DispatchQueue.concurrentPerform(iterations: total) { index in
            let at = start.addingTimeInterval(Double(index) * 0.001)
            _ = manager.apply(EventFactory.make(.promptSubmitted, at: at, session: "load-\(index)"), now: at)
        }
        XCTAssertLessThanOrEqual(manager.snapshot(now: start.addingTimeInterval(1)).sessions.count, SessionTimeouts.maximumSessions)
    }

    func testDefaultDuplicateWindowIgnoresRepeatsInsideItAndAcceptsThemAfter() {
        XCTAssertEqual(SessionTimeouts.duplicateWindow, 0.35)
        let manager = SessionManager()
        let completed = EventFactory.make(.turnCompleted, at: t0)
        _ = manager.apply(completed, now: t0)
        _ = manager.markFeedbackAsIdle(sessionKey: "claude:s1", now: t0)

        let early = t0.addingTimeInterval(SessionTimeouts.duplicateWindow - 0.01)
        XCTAssertEqual(manager.apply(EventFactory.make(.turnCompleted, at: early), now: early).visibleState, .idle, "repetição dentro da janela é ignorada")

        let late = t0.addingTimeInterval(SessionTimeouts.duplicateWindow + 0.01)
        XCTAssertEqual(manager.apply(EventFactory.make(.turnCompleted, at: late), now: late).visibleState, .completed, "depois da janela vale")
    }

    func testDifferentSessionsOrKindsAreNotDeduplicated() {
        let manager = SessionManager()
        _ = manager.apply(EventFactory.make(.toolStarted, session: "a"), now: t0)
        _ = manager.apply(EventFactory.make(.toolStarted, session: "b"), now: t0)
        _ = manager.apply(EventFactory.make(.toolStarted, session: "a", source: .cursor), now: t0)
        XCTAssertEqual(manager.snapshot(now: t0).sessions.count, 3)
    }
}
