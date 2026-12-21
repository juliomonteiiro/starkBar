import XCTest
@testable import StarkBarCore

final class SessionSignalsTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    func testToolFailureDoesNotChangePersistentState() {
        for kind in [AssistantEventKind.promptSubmitted, .toolStarted] {
            let manager = SessionManager(duplicateWindow: 0)
            let before = manager.applying(EventFactory.make(kind, at: start)).visibleState
            let after = manager.applying(EventFactory.make(.toolFailed, at: start.addingTimeInterval(1))).visibleState
            XCTAssertEqual(before, after)
        }
    }

    func testToolFailureNeverEndsTheTurnOrResurrectsFinishedSessions() {
        let manager = SessionManager(duplicateWindow: 0)
        _ = manager.applying(EventFactory.make(.turnCompleted, at: start))
        XCTAssertEqual(manager.applying(EventFactory.make(.toolFailed, at: start.addingTimeInterval(1))).visibleState, .completed)

        let other = SessionManager(duplicateWindow: 0)
        _ = other.applying(EventFactory.make(.permissionRequested, at: start))
        XCTAssertEqual(other.applying(EventFactory.make(.toolFailed, at: start.addingTimeInterval(1))).visibleState, .thinking)
        XCTAssertEqual(StateMachine.nextState(from: .idle, event: EventFactory.make(.toolFailed, at: start)), .idle)
    }

    func testSubagentCountIsPerLaneAndNeverNegative() {
        let manager = SessionManager(duplicateWindow: 0)
        _ = manager.applying(EventFactory.make(.promptSubmitted, at: start))
        _ = manager.applying(EventFactory.make(.subagentStopped, at: start.addingTimeInterval(1)))
        _ = manager.applying(EventFactory.make(.subagentStopped, at: start.addingTimeInterval(1), subagentID: "ghost"))
        XCTAssertEqual(lane(manager.snapshot(now: start.addingTimeInterval(2)), .jarvis).subagentCount, 0)

        _ = manager.applying(EventFactory.make(.subagentStarted, at: start.addingTimeInterval(2), subagentID: "a"))
        _ = manager.applying(EventFactory.make(.subagentStarted, at: start.addingTimeInterval(2), subagentID: "b"))
        let snapshot = manager.snapshot(now: start.addingTimeInterval(3))
        XCTAssertEqual(lane(snapshot, .jarvis).subagentCount, 2)
        XCTAssertEqual(lane(snapshot, .ultron).subagentCount, 0)

        for index in 0..<5 {
            _ = manager.applying(EventFactory.make(.subagentStopped, at: start.addingTimeInterval(4 + Double(index)), subagentID: "a"))
        }
        XCTAssertEqual(lane(manager.snapshot(now: start.addingTimeInterval(10)), .jarvis).subagentCount, 1)
    }

    func testDuplicateSubagentStartIsIdempotentWhenIdentified() {
        let manager = SessionManager(duplicateWindow: 0)
        _ = manager.applying(EventFactory.make(.toolStarted, at: start))
        for _ in 0..<3 {
            _ = manager.applying(EventFactory.make(.subagentStarted, at: start.addingTimeInterval(1), subagentID: "same"))
        }
        XCTAssertEqual(lane(manager.snapshot(now: start.addingTimeInterval(2)), .jarvis).subagentCount, 1)
    }

    func testSimultaneousAnonymousStopsAreAllCounted() {
        let manager = SessionManager(duplicateWindow: 0)
        _ = manager.applying(EventFactory.make(.toolStarted, at: start))
        for _ in 0..<3 {
            _ = manager.applying(EventFactory.make(.subagentStarted, at: start.addingTimeInterval(1)))
        }
        for _ in 0..<3 {
            _ = manager.applying(EventFactory.make(.subagentStopped, at: start.addingTimeInterval(2)))
        }
        XCTAssertEqual(lane(manager.snapshot(now: start.addingTimeInterval(3)), .jarvis).subagentCount, 0)
    }

    func testAnonymousStopOnlyCountsInTheEventSession() {
        let manager = SessionManager(duplicateWindow: 0)
        let now = start.addingTimeInterval(3)
        _ = manager.apply(EventFactory.make(.toolStarted, at: start, session: "parent"), now: start)
        _ = manager.apply(EventFactory.make(.subagentStarted, at: start.addingTimeInterval(1), session: "parent", subagentID: "x"), now: start)
        _ = manager.apply(EventFactory.make(.subagentStopped, at: start.addingTimeInterval(2), session: "child"), now: start)
        XCTAssertEqual(lane(manager.snapshot(now: now), .jarvis).subagentCount, 1)
        XCTAssertEqual(manager.snapshot(now: now).sessions.count, 1)
        _ = manager.apply(EventFactory.make(.subagentStopped, at: start.addingTimeInterval(2), session: "parent"), now: start)
        XCTAssertEqual(lane(manager.snapshot(now: now), .jarvis).subagentCount, 0)
    }

    func testCountersAreSummedAcrossSessionsOfALane() {
        let manager = SessionManager(duplicateWindow: 0)
        _ = manager.applying(EventFactory.make(.toolStarted, at: start, session: "a"))
        _ = manager.applying(EventFactory.make(.toolStarted, at: start, session: "b"))
        _ = manager.applying(EventFactory.make(.subagentStarted, at: start.addingTimeInterval(1), session: "a", subagentID: "1"))
        _ = manager.applying(EventFactory.make(.subagentStarted, at: start.addingTimeInterval(1), session: "b", subagentID: "2"))
        XCTAssertEqual(lane(manager.snapshot(now: start.addingTimeInterval(2)), .jarvis).subagentCount, 2)
    }

    func testSubagentsResetWhenTheTurnEnds() {
        for ending in [AssistantEventKind.turnCompleted, .turnFailed, .turnAborted, .sessionEnded] {
            let manager = SessionManager(duplicateWindow: 0)
            _ = manager.applying(EventFactory.make(.toolStarted, at: start))
            _ = manager.applying(EventFactory.make(.subagentStarted, at: start.addingTimeInterval(1), subagentID: "a"))
            _ = manager.applying(EventFactory.make(ending, at: start.addingTimeInterval(2)))
            let snapshot = manager.snapshot(now: start.addingTimeInterval(3))
            XCTAssertEqual(snapshot.sessions.first?.subagents.count, 0, "\(ending)")
            XCTAssertEqual(lane(snapshot, .jarvis).subagentCount, 0)
        }
    }

    func testSubagentsExpireWithStaleWork() {
        let manager = SessionManager(duplicateWindow: 0, staleWorkTimeout: 60)
        _ = manager.apply(EventFactory.make(.promptSubmitted, at: start), now: start)
        _ = manager.apply(EventFactory.make(.subagentStarted, at: start.addingTimeInterval(1), subagentID: "a"), now: start)
        XCTAssertEqual(lane(manager.snapshot(now: start.addingTimeInterval(30)), .jarvis).subagentCount, 1)
        let expired = manager.snapshot(now: start.addingTimeInterval(120))
        XCTAssertEqual(lane(expired, .jarvis).subagentCount, 0)
        XCTAssertEqual(lane(expired, .jarvis).state, .idle)
    }

    func testSubagentTrackerIsBounded() {
        var tracker = SubagentTracker()
        for index in 0..<(SubagentTracker.maximumTracked + 20) {
            tracker.start(id: "id-\(index)")
        }
        XCTAssertEqual(tracker.count, SubagentTracker.maximumTracked)
        tracker.reset()
        XCTAssertEqual(tracker.count, 0)
    }

    func testUrgencyStepsFollowInjectedTime() {
        let manager = SessionManager(duplicateWindow: 0, urgencyThresholds: WaitUrgencyThresholds(attentionAfter: 15, urgentAfter: 45))
        _ = manager.applying(EventFactory.make(.permissionRequested, at: start))
        func urgency(_ seconds: TimeInterval) -> WaitUrgency {
            lane(manager.snapshot(now: start.addingTimeInterval(seconds)), .jarvis).urgency
        }
        XCTAssertEqual(urgency(0), .calm)
        XCTAssertEqual(urgency(14.9), .calm)
        XCTAssertEqual(urgency(15), .attention)
        XCTAssertEqual(urgency(44), .attention)
        XCTAssertEqual(urgency(45), .urgent)
        XCTAssertEqual(urgency(250), .urgent)
    }

    func testUrgencyIsCalmWhenNotWaitingAndResetsAfterAnswer() {
        let manager = SessionManager(duplicateWindow: 0)
        _ = manager.applying(EventFactory.make(.permissionRequested, at: start))
        _ = manager.applying(EventFactory.make(.toolFinished, at: start.addingTimeInterval(50)))
        let snapshot = manager.snapshot(now: start.addingTimeInterval(60))
        XCTAssertEqual(lane(snapshot, .jarvis).state, .thinking)
        XCTAssertEqual(lane(snapshot, .jarvis).urgency, .calm)

        _ = manager.applying(EventFactory.make(.permissionRequested, at: start.addingTimeInterval(61)))
        XCTAssertEqual(lane(manager.snapshot(now: start.addingTimeInterval(62)), .jarvis).urgency, .calm)
    }

    func testRepeatedWaitingSignalsKeepTheOriginalWaitStart() {
        let manager = SessionManager(duplicateWindow: 0)
        _ = manager.applying(EventFactory.make(.permissionRequested, at: start))
        _ = manager.applying(EventFactory.make(.notification, at: start.addingTimeInterval(20), notification: "permission_prompt"))
        XCTAssertEqual(lane(manager.snapshot(now: start.addingTimeInterval(21)), .jarvis).urgency, .attention)
    }

    func testBackdatedWaitingEventEscalatesTheLane() {
        let manager = SessionManager(duplicateWindow: 0)
        _ = manager.applying(EventFactory.make(.permissionRequested, at: start))
        _ = manager.apply(EventFactory.make(.permissionRequested, at: start.addingTimeInterval(-50)), now: start)
        XCTAssertEqual(lane(manager.snapshot(now: start), .jarvis).urgency, .urgent)
    }

    func testOldestWaitInTheLaneDrivesUrgency() {
        let manager = SessionManager(duplicateWindow: 0)
        _ = manager.applying(EventFactory.make(.permissionRequested, at: start, session: "old"))
        _ = manager.applying(EventFactory.make(.permissionRequested, at: start.addingTimeInterval(40), session: "new"))
        XCTAssertEqual(lane(manager.snapshot(now: start.addingTimeInterval(50)), .jarvis).urgency, .urgent)
    }

    func testSecondsUntilNextUrgencyChange() {
        let manager = SessionManager(duplicateWindow: 0, urgencyThresholds: WaitUrgencyThresholds(attentionAfter: 15, urgentAfter: 45))
        XCTAssertNil(manager.secondsUntilNextUrgencyChange(now: start))
        _ = manager.applying(EventFactory.make(.permissionRequested, at: start))
        XCTAssertEqual(try XCTUnwrap(manager.secondsUntilNextUrgencyChange(now: start.addingTimeInterval(5))), 10, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(manager.secondsUntilNextUrgencyChange(now: start.addingTimeInterval(20))), 25, accuracy: 0.001)
        XCTAssertNil(manager.secondsUntilNextUrgencyChange(now: start.addingTimeInterval(50)))
    }

    func testPreferencesFeedTheUrgencyThresholds() {
        var preferences = StarkBarPreferences()
        preferences.attentionAfterSeconds = 5
        preferences.urgentAfterSeconds = 10
        let manager = SessionManager(duplicateWindow: 0, preferences: preferences)
        _ = manager.applying(EventFactory.make(.permissionRequested, at: start))
        XCTAssertEqual(lane(manager.snapshot(now: start.addingTimeInterval(6)), .jarvis).urgency, .attention)
        XCTAssertEqual(lane(manager.snapshot(now: start.addingTimeInterval(11)), .jarvis).urgency, .urgent)

        manager.update(preferences: .standard)
        XCTAssertEqual(lane(manager.snapshot(now: start.addingTimeInterval(11)), .jarvis).urgency, .calm)
    }

    private func lane(_ snapshot: SessionSnapshot, _ mascot: MascotKind) -> AgentLane {
        snapshot.lanes.first { $0.mascot == mascot } ?? AgentLane(mascot: mascot, state: .inactive)
    }
}
