import XCTest
@testable import StarkBarCore

final class LaneBuilderTests: XCTestCase {
    private let now = EventFactory.epoch
    private let thresholds = WaitUrgencyThresholds(attentionAfter: 15, urgentAfter: 45)

    private func session(
        _ source: AgentSource,
        _ id: String,
        _ state: AssistantState,
        waitingSince: Date? = nil,
        subagents: Int = 0
    ) -> AgentSession {
        var value = AgentSession(source: source, sessionID: id, state: state, lastActivityAt: now, waitingSince: waitingSince)
        for index in 0..<subagents {
            value.subagents.start(id: "sub-\(id)-\(index)")
        }
        return value
    }

    private func lanes(_ sessions: [AgentSession]) -> [AgentLane] {
        LaneBuilder.lanes(from: sessions, thresholds: thresholds, now: now)
    }

    func testWithoutSessionsEveryMascotHasAnInactiveLane() {
        XCTAssertEqual(lanes([]), AgentLane.allInactive)
        XCTAssertEqual(lanes([]).map(\.mascot), MascotKind.allCases)
    }

    func testSessionsAreRoutedToTheLaneOfTheirAgent() {
        let result = lanes([session(.claudeCode, "a", .working), session(.cursor, "b", .thinking)])
        XCTAssertEqual(result.first { $0.mascot == .jarvis }?.state, .working)
        XCTAssertEqual(result.first { $0.mascot == .ultron }?.state, .thinking)
    }

    func testTheSimulatorFeedsTheJarvisLane() {
        let result = lanes([session(.simulator, "sim", .completed)])
        XCTAssertEqual(result.first { $0.mascot == .jarvis }?.state, .completed)
    }

    func testTheFirstOrderedSessionDefinesTheLaneState() {
        let result = lanes([session(.claudeCode, "wait", .waiting), session(.claudeCode, "work", .working)])
        XCTAssertEqual(result.first { $0.mascot == .jarvis }?.state, .waiting)
    }

    func testInactiveSessionsAreIgnored() {
        let result = lanes([session(.claudeCode, "gone", .inactive, subagents: 3), session(.claudeCode, "live", .idle)])
        let jarvis = result.first { $0.mascot == .jarvis }
        XCTAssertEqual(jarvis?.state, .idle)
        XCTAssertEqual(jarvis?.subagentCount, 0)
    }

    func testSubagentCountsAreSummedPerLane() {
        let result = lanes([
            session(.claudeCode, "a", .working, subagents: 2),
            session(.claudeCode, "b", .thinking, subagents: 1),
            session(.cursor, "c", .working, subagents: 4)
        ])
        XCTAssertEqual(result.first { $0.mascot == .jarvis }?.subagentCount, 3)
        XCTAssertEqual(result.first { $0.mascot == .ultron }?.subagentCount, 4)
    }

    func testUrgencyOnlyAppliesToWaitingLanesAndUsesTheLongestWait() {
        let result = lanes([
            session(.claudeCode, "new", .waiting, waitingSince: now.addingTimeInterval(-5)),
            session(.claudeCode, "old", .waiting, waitingSince: now.addingTimeInterval(-50)),
            session(.cursor, "busy", .working, waitingSince: now.addingTimeInterval(-500))
        ])
        XCTAssertEqual(result.first { $0.mascot == .jarvis }?.urgency, .urgent)
        XCTAssertEqual(result.first { $0.mascot == .ultron }?.urgency, .calm)
    }

    func testUrgencyThresholdsAreInclusiveAndFutureWaitsAreCalm() {
        func urgency(afterWaiting seconds: TimeInterval) -> WaitUrgency? {
            lanes([session(.claudeCode, "a", .waiting, waitingSince: now.addingTimeInterval(-seconds))]).first { $0.mascot == .jarvis }?.urgency
        }
        XCTAssertEqual(urgency(afterWaiting: 14.9), .calm)
        XCTAssertEqual(urgency(afterWaiting: 15), .attention)
        XCTAssertEqual(urgency(afterWaiting: 44.9), .attention)
        XCTAssertEqual(urgency(afterWaiting: 45), .urgent)
        XCTAssertEqual(urgency(afterWaiting: -30), .calm)
    }

    func testWaitingWithoutATimestampStaysCalm() {
        XCTAssertEqual(lanes([session(.claudeCode, "a", .waiting)]).first { $0.mascot == .jarvis }?.urgency, .calm)
    }

    func testSecondsUntilTheNextChangeUsesTheNearestBoundary() {
        func next(_ sessions: [AgentSession]) -> TimeInterval? {
            LaneBuilder.secondsUntilNextUrgencyChange(in: sessions, thresholds: thresholds, now: now)
        }
        XCTAssertNil(next([]))
        XCTAssertNil(next([session(.claudeCode, "a", .working, waitingSince: now)]))
        XCTAssertNil(next([session(.claudeCode, "a", .waiting)]))
        XCTAssertEqual(try XCTUnwrap(next([session(.claudeCode, "a", .waiting, waitingSince: now.addingTimeInterval(-5))])), 10, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(next([session(.claudeCode, "a", .waiting, waitingSince: now.addingTimeInterval(-20))])), 25, accuracy: 0.001)
        XCTAssertNil(next([session(.claudeCode, "a", .waiting, waitingSince: now.addingTimeInterval(-60))]))
        XCTAssertEqual(try XCTUnwrap(next([
            session(.claudeCode, "a", .waiting, waitingSince: now.addingTimeInterval(-20)),
            session(.cursor, "b", .waiting, waitingSince: now.addingTimeInterval(-10))
        ])), 5, accuracy: 0.001)
        XCTAssertNil(next([session(.claudeCode, "gone", .inactive, waitingSince: now)]))
    }
}
