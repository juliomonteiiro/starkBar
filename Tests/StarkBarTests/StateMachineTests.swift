import XCTest
@testable import StarkBarCore

final class StateMachineTests: XCTestCase {
    func testPromptMovesIdleToThinking() {
        let event = EventFactory.make(.promptSubmitted, source: .cursor, tool: "Read")
        XCTAssertEqual(StateMachine.nextState(from: .idle, event: event), .thinking)
    }

    func testToolStartMovesToWorking() {
        let event = EventFactory.make(.toolStarted, source: .cursor, tool: "Read")
        XCTAssertEqual(StateMachine.nextState(from: .thinking, event: event), .working)
    }

    func testPermissionMovesToWaiting() {
        let event = EventFactory.make(.permissionRequested, source: .cursor, tool: "Read")
        XCTAssertEqual(StateMachine.nextState(from: .working, event: event), .waiting)
    }

    func testNotificationWithoutPermissionDoesNotForceWaiting() {
        let event = EventFactory.make(.notification, notification: "auth_success")
        XCTAssertEqual(StateMachine.nextState(from: .thinking, event: event), .thinking)
    }

    func testToolFinishedResolvesWaitingAndReturnsToThinking() {
        let event = EventFactory.make(.toolFinished, source: .cursor, tool: "Read")
        XCTAssertEqual(StateMachine.nextState(from: .waiting, event: event), .thinking)
        XCTAssertEqual(StateMachine.nextState(from: .working, event: event), .thinking)
    }

    func testStopCompletesTurnWithoutEndingSession() {
        let event = EventFactory.make(.turnCompleted, source: .cursor, tool: "Read")
        XCTAssertEqual(StateMachine.nextState(from: .working, event: event), .completed)
    }
}
