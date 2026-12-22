import XCTest
@testable import StarkBarCore

@MainActor
final class DelayedTaskTests: XCTestCase {
    private let clock = TestClock()

    func testFiresOnceWhenTheClockReachesTheDeadline() async {
        let task = DelayedTask(time: clock.timeSource)
        let fired = expectation(description: "fired")
        fired.assertForOverFulfill = true
        task.schedule(after: 5) { fired.fulfill() }
        XCTAssertTrue(task.isPending)

        let sleeping = await clock.waitForPendingSleeps()
        XCTAssertTrue(sleeping)
        clock.advance(by: 4.9)
        XCTAssertTrue(task.isPending)
        clock.advance(by: 0.1)
        await fulfillment(of: [fired], timeout: 5)
        XCTAssertFalse(task.isPending)
    }

    func testCancelPreventsTheAction() async {
        let task = DelayedTask(time: clock.timeSource)
        var fired = false
        task.schedule(after: 5) { fired = true }
        let sleeping = await clock.waitForPendingSleeps()
        XCTAssertTrue(sleeping)

        task.cancel()
        XCTAssertFalse(task.isPending)
        XCTAssertEqual(clock.pendingSleeps, 0)
        clock.advance(by: 60)
        for _ in 0..<20 {
            await Task.yield()
        }
        XCTAssertFalse(fired)
    }

    func testRescheduleKeepsOnlyTheLastAction() async {
        let task = DelayedTask(time: clock.timeSource)
        var order: [String] = []
        let second = expectation(description: "second")
        task.schedule(after: 5) { order.append("first") }
        let firstSleeping = await clock.waitForPendingSleeps()
        XCTAssertTrue(firstSleeping)
        task.schedule(after: 10) {
            order.append("second")
            second.fulfill()
        }
        let secondSleeping = await clock.waitForPendingSleeps()
        XCTAssertTrue(secondSleeping)

        clock.advance(by: 5)
        XCTAssertEqual(clock.pendingSleeps, 1)
        clock.advance(by: 5)
        await fulfillment(of: [second], timeout: 5)
        XCTAssertEqual(order, ["second"])
    }

    func testNegativeDelayFiresWithoutWaitingForTheClock() async {
        let task = DelayedTask(time: clock.timeSource)
        let fired = expectation(description: "fired")
        task.schedule(after: -3) { fired.fulfill() }
        await fulfillment(of: [fired], timeout: 5)
    }
}

@MainActor
final class UrgencyClockTests: XCTestCase {
    private let clock = TestClock()

    func testSchedulesAfterTheBoundaryPlusASmallMargin() async {
        let urgency = UrgencyClock(time: clock.timeSource)
        let fired = expectation(description: "fired")
        urgency.schedule(after: 10) { fired.fulfill() }
        let sleeping = await clock.waitForPendingSleeps()
        XCTAssertTrue(sleeping)

        clock.advance(by: 10)
        XCTAssertEqual(clock.pendingSleeps, 1, "a margem garante que o disparo cai depois do degrau, não antes")
        clock.advance(by: 0.05)
        await fulfillment(of: [fired], timeout: 5)
    }

    func testVeryShortDelaysAreRaisedToTheMinimum() async {
        let urgency = UrgencyClock(time: clock.timeSource)
        let fired = expectation(description: "fired")
        urgency.schedule(after: 0.001) { fired.fulfill() }
        let sleeping = await clock.waitForPendingSleeps()
        XCTAssertTrue(sleeping)
        clock.advance(by: 0.09)
        XCTAssertEqual(clock.pendingSleeps, 1)
        clock.advance(by: 0.01)
        await fulfillment(of: [fired], timeout: 5)
    }

    func testNilDelayCancelsThePendingAction() async {
        let urgency = UrgencyClock(time: clock.timeSource)
        var fired = false
        urgency.schedule(after: 10) { fired = true }
        let sleeping = await clock.waitForPendingSleeps()
        XCTAssertTrue(sleeping)

        urgency.schedule(after: nil) { fired = true }
        XCTAssertEqual(clock.pendingSleeps, 0)
        clock.advance(by: 60)
        for _ in 0..<20 {
            await Task.yield()
        }
        XCTAssertFalse(fired)
    }

    func testCoordinatorReevaluatesUrgencyWhenTheWaitCrossesAThreshold() async throws {
        let fixture = try CoordinatorFixture.make(for: self)
        let coordinator = fixture.coordinator
        coordinator.simulate(.waiting, mascot: .jarvis)
        let sleeping = await fixture.clock.waitForPendingSleeps()
        XCTAssertTrue(sleeping)
        XCTAssertEqual(coordinator.snapshot().lanes.first { $0.mascot == .jarvis }?.urgency, .calm)

        let updated = expectation(description: "refreshed")
        updated.assertForOverFulfill = false
        coordinator.onChange = { updated.fulfill() }
        fixture.clock.advance(by: coordinator.preferences.urgencyThresholds.attentionAfter + 0.1)
        await fulfillment(of: [updated], timeout: 5)
        XCTAssertEqual(coordinator.snapshot().lanes.first { $0.mascot == .jarvis }?.urgency, .attention)
    }
}

@MainActor
final class FeedbackSchedulerTests: XCTestCase {
    private let clock = TestClock()

    func testSchedulingTheSameSessionReplacesThePreviousAction() async {
        let scheduler = FeedbackScheduler(time: clock.timeSource)
        var order: [String] = []
        let kept = expectation(description: "kept")
        scheduler.schedule(sessionKey: "a", after: 5) { order.append("replaced") }
        let first = await clock.waitForPendingSleeps()
        XCTAssertTrue(first)
        scheduler.schedule(sessionKey: "a", after: 10) {
            order.append("kept")
            kept.fulfill()
        }
        XCTAssertEqual(scheduler.pendingKeys, ["a"])
        let second = await clock.waitForPendingSleeps()
        XCTAssertTrue(second)

        clock.advance(by: 10)
        await fulfillment(of: [kept], timeout: 5)
        XCTAssertEqual(order, ["kept"])
        XCTAssertTrue(scheduler.pendingKeys.isEmpty)
    }

    func testCancelAllDropsEverything() async {
        let scheduler = FeedbackScheduler(time: clock.timeSource)
        var fired = 0
        scheduler.schedule(sessionKey: "a", after: 5) { fired += 1 }
        scheduler.schedule(sessionKey: "b", after: 5) { fired += 1 }
        let sleeping = await clock.waitForPendingSleeps(2)
        XCTAssertTrue(sleeping)

        scheduler.cancelAll()
        XCTAssertTrue(scheduler.pendingKeys.isEmpty)
        XCTAssertEqual(clock.pendingSleeps, 0)
        clock.advance(by: 60)
        for _ in 0..<20 {
            await Task.yield()
        }
        XCTAssertEqual(fired, 0)
    }
}

@MainActor
final class DemoRunnerTests: XCTestCase {
    private let clock = TestClock()

    func testRunsStepsInOrderAtTheirOffsetsAndFinishes() async {
        let runner = DemoRunner(time: clock.timeSource)
        let steps = [
            DemoStep(delay: 0, mascot: .jarvis, action: .state(.thinking)),
            DemoStep(delay: 5, mascot: .ultron, action: .state(.working))
        ]
        var received: [AgentSource] = []
        let first = expectation(description: "first")
        let second = expectation(description: "second")
        runner.run(steps: steps) { event in
            received.append(event.source)
            (received.count == 1 ? first : second).fulfill()
        }
        XCTAssertTrue(runner.isRunning)
        await fulfillment(of: [first], timeout: 5)
        let sleeping = await clock.waitForPendingSleeps()
        XCTAssertTrue(sleeping)
        XCTAssertEqual(received, [.claudeCode])

        clock.advance(by: 5)
        await fulfillment(of: [second], timeout: 5)
        XCTAssertEqual(received, [.claudeCode, .cursor])
        XCTAssertFalse(runner.isRunning)
    }

    func testCancelStopsPendingSteps() async {
        let runner = DemoRunner(time: clock.timeSource)
        var fired = false
        runner.run(steps: [DemoStep(delay: 5, mascot: .jarvis, action: .state(.working))]) { _ in fired = true }
        let sleeping = await clock.waitForPendingSleeps()
        XCTAssertTrue(sleeping)

        runner.cancel()
        XCTAssertFalse(runner.isRunning)
        XCTAssertEqual(clock.pendingSleeps, 0)
        clock.advance(by: 60)
        for _ in 0..<20 {
            await Task.yield()
        }
        XCTAssertFalse(fired)
    }
}

@MainActor
final class RecoveryWatcherTests: XCTestCase {
    func testRecoversOnlyWhenTheBarWentStaleWithVisibleLanes() {
        let clock = TestClock()
        let bridge = FakeGlobalBridge(clock: clock)
        bridge.isPresenting = true
        bridge.lastPresentAt = clock.now
        let visible = VisibilityFlag()
        let watcher = RecoveryWatcher(bridge: bridge, interval: 10, time: clock.timeSource) { visible.value }

        XCTAssertFalse(watcher.recoverIfNeeded())
        clock.advance(by: 9.9)
        XCTAssertFalse(watcher.recoverIfNeeded())
        clock.advance(by: 0.1)
        XCTAssertTrue(watcher.recoverIfNeeded())
        XCTAssertEqual(bridge.reassertCount, 1)

        visible.value = false
        clock.advance(by: 100)
        XCTAssertFalse(watcher.recoverIfNeeded())
        XCTAssertEqual(bridge.reassertCount, 1)
    }

    func testNeverReassertsWhileTheBarIsStillOnScreen() {
        let clock = TestClock()
        let bridge = FakeGlobalBridge(clock: clock)
        bridge.isPresenting = true
        bridge.isOnScreen = true
        bridge.lastPresentAt = clock.now
        let watcher = RecoveryWatcher(bridge: bridge, interval: 3, time: clock.timeSource) { true }

        for _ in 0..<120 {
            clock.advance(by: 1)
            XCTAssertFalse(watcher.recoverIfNeeded())
        }
        XCTAssertEqual(bridge.reassertCount, 0)
    }

    func testWaitsFullIntervalAfterTheSystemTakesTheBarAwayBeforeReassert() {
        let clock = TestClock()
        let bridge = FakeGlobalBridge(clock: clock)
        bridge.isPresenting = true
        bridge.isOnScreen = true
        bridge.lastPresentAt = clock.now
        let watcher = RecoveryWatcher(bridge: bridge, interval: 3, time: clock.timeSource) { true }

        clock.advance(by: 600)
        XCTAssertFalse(watcher.recoverIfNeeded())

        bridge.isOnScreen = false
        XCTAssertFalse(watcher.recoverIfNeeded())
        clock.advance(by: 2.9)
        XCTAssertFalse(watcher.recoverIfNeeded())
        XCTAssertEqual(bridge.reassertCount, 0)
        clock.advance(by: 0.1)
        XCTAssertTrue(watcher.recoverIfNeeded())
        XCTAssertEqual(bridge.reassertCount, 1)
    }

    func testBarComingBackOnItsOwnCancelsThePendingReassert() {
        let clock = TestClock()
        let bridge = FakeGlobalBridge(clock: clock)
        bridge.isPresenting = true
        bridge.isOnScreen = false
        bridge.lastPresentAt = clock.now
        let watcher = RecoveryWatcher(bridge: bridge, interval: 3, time: clock.timeSource) { true }

        XCTAssertFalse(watcher.recoverIfNeeded())
        clock.advance(by: 2)
        bridge.isOnScreen = true
        XCTAssertFalse(watcher.recoverIfNeeded())
        clock.advance(by: 10)
        XCTAssertFalse(watcher.recoverIfNeeded())

        bridge.isOnScreen = false
        XCTAssertFalse(watcher.recoverIfNeeded())
        clock.advance(by: 2.9)
        XCTAssertFalse(watcher.recoverIfNeeded())
        XCTAssertEqual(bridge.reassertCount, 0)
    }

    func testStartIsIdempotentAndStopClearsTheTimer() {
        let watcher = RecoveryWatcher(bridge: FakeGlobalBridge()) { false }
        XCTAssertFalse(watcher.isRunning)
        watcher.start()
        let timer = watcher.timer
        watcher.start()
        XCTAssertTrue(watcher.timer === timer)
        XCTAssertTrue(watcher.isRunning)
        watcher.stop()
        XCTAssertNil(watcher.timer)
    }
}

@MainActor
final class CoordinatorStopTests: XCTestCase {
    func testStopCancelsTheDemoAndStaleWatch() async throws {
        let fixture = try CoordinatorFixture.make(for: self)
        let coordinator = fixture.coordinator
        coordinator.startStaleWatch()
        coordinator.runDemo()
        coordinator.stop()

        XCTAssertNil(coordinator.staleTimer)
        for _ in 0..<20 {
            await Task.yield()
        }
        fixture.clock.advance(by: 300)
        for _ in 0..<20 {
            await Task.yield()
        }
        XCTAssertEqual(fixture.clock.pendingSleeps, 0)
        XCTAssertTrue(coordinator.snapshot().sessions.isEmpty)
    }

    func testEventsAreIgnoredWhileTheCoordinatorIsNotStarted() throws {
        let coordinator = try CoordinatorFixture.make(for: self).coordinator
        var changes = 0
        coordinator.onChange = { changes += 1 }
        coordinator.stop()
        XCTAssertEqual(changes, 0)
    }
}

@MainActor
private final class VisibilityFlag {
    var value = true
}
