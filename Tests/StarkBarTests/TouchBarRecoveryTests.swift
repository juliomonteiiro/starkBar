import AppKit
import XCTest
@testable import StarkBarCore

final class TouchBarRecoveryTests: XCTestCase {
    private let interval: TimeInterval = 3
    private let clock = TestClock()

    func testPolicyRefreshesOnlyAfterIntervalWhilePresentingWithVisibleLanes() {
        let now = clock.now
        let old = now.addingTimeInterval(-interval)
        let recent = now.addingTimeInterval(-interval + 0.5)
        XCTAssertTrue(shouldRefresh(now: now, last: old))
        XCTAssertFalse(shouldRefresh(now: now, last: recent))
        XCTAssertFalse(shouldRefresh(now: now, last: old, isPresenting: false))
        XCTAssertFalse(shouldRefresh(now: now, last: old, hasVisibleLanes: false))
    }

    func testPolicyNeverRefreshesWhileTheBarIsOnScreen() {
        let now = clock.now
        let old = now.addingTimeInterval(-3600)
        XCTAssertFalse(shouldRefresh(now: now, last: old, isOnScreen: true))
        XCTAssertTrue(shouldRefresh(now: now, last: old, isOnScreen: false))
    }

    func testPolicyWaitsForTheIntervalSinceTheBarDisappeared() {
        let now = clock.now
        let old = now.addingTimeInterval(-3600)
        XCTAssertFalse(shouldRefresh(now: now, last: old, hiddenSince: now.addingTimeInterval(-interval + 0.5)))
        XCTAssertTrue(shouldRefresh(now: now, last: old, hiddenSince: now.addingTimeInterval(-interval)))
    }

    func testRecoveryIntervalDefaultIsShortButNotAggressive() {
        let seconds = TouchBarPreferences.Defaults.recoverySeconds
        XCTAssertGreaterThanOrEqual(seconds, 2)
        XCTAssertLessThanOrEqual(seconds, 10)
    }

    @MainActor
    func testForcePresentReportsUnavailableBridge() throws {
        let bridge = FakeGlobalBridge(clock: clock)
        bridge.isAvailable = false
        let fixture = try CoordinatorFixture.make(for: self, clock: clock, bridge: bridge)
        XCTAssertEqual(fixture.coordinator.forcePresent(), .unavailable)
        XCTAssertEqual(bridge.forceCount, 0)
    }

    @MainActor
    func testForcePresentKeepsNativeBarWhenNoAgentIsVisible() throws {
        let fixture = try CoordinatorFixture.make(for: self, clock: clock)
        XCTAssertEqual(fixture.coordinator.forcePresent(), .noVisibleAgents)
        XCTAssertEqual(fixture.bridge.forceCount, 0)
        XCTAssertEqual(fixture.bridge.presentCount, 0)
    }

    @MainActor
    func testForcePresentIgnoresStalePresentingFlag() throws {
        let bridge = FakeGlobalBridge(clock: clock)
        bridge.isPresenting = true
        let fixture = try CoordinatorFixture.make(for: self, clock: clock, bridge: bridge)
        _ = fixture.coordinator.sessionManager.apply(EventFactory.make(.toolStarted, at: clock.now, session: "recovery", tool: "Bash"), now: clock.now)

        XCTAssertEqual(fixture.coordinator.forcePresent(), .presented)
        XCTAssertEqual(bridge.forceCount, 1)
        XCTAssertEqual(bridge.reassertCount, 0)
    }

    @MainActor
    func testForcePresentReportsFailure() throws {
        let bridge = FakeGlobalBridge(clock: clock)
        bridge.forceResult = false
        let fixture = try CoordinatorFixture.make(for: self, clock: clock, bridge: bridge)
        _ = fixture.coordinator.sessionManager.apply(EventFactory.make(.toolStarted, at: clock.now), now: clock.now)
        XCTAssertEqual(fixture.coordinator.forcePresent(), .failed)
    }

    @MainActor
    func testForcePresentSkipsDisabledAgents() throws {
        var preferences = StarkBarPreferences()
        preferences.setEnabled(.jarvis, false)
        let fixture = try CoordinatorFixture.make(for: self, preferences: preferences, clock: clock)
        _ = fixture.coordinator.sessionManager.apply(EventFactory.make(.toolStarted, at: clock.now), now: clock.now)
        XCTAssertEqual(fixture.coordinator.forcePresent(), .noVisibleAgents)
    }

    @MainActor
    func testRecoveryReassertsOnlyWhenStale() throws {
        let fixture = try CoordinatorFixture.make(for: self, clock: clock)
        let bridge = fixture.bridge
        _ = fixture.coordinator.sessionManager.apply(EventFactory.make(.toolStarted, at: clock.now), now: clock.now)
        bridge.isPresenting = true
        bridge.lastPresentAt = clock.now

        XCTAssertFalse(fixture.coordinator.recoverPresentationIfNeeded())
        XCTAssertEqual(bridge.reassertCount, 0)

        let interval = TouchBarPreferences.Defaults.recoverySeconds
        clock.advance(by: interval - 0.1)
        XCTAssertFalse(fixture.coordinator.recoverPresentationIfNeeded())
        clock.advance(by: 0.1)
        XCTAssertTrue(fixture.coordinator.recoverPresentationIfNeeded())
        XCTAssertEqual(bridge.reassertCount, 1)
    }

    @MainActor
    func testRecoveryDoesNothingWithoutVisibleAgents() throws {
        let fixture = try CoordinatorFixture.make(for: self, clock: clock)
        fixture.bridge.isPresenting = true
        clock.advance(by: 60)
        XCTAssertFalse(fixture.coordinator.recoverPresentationIfNeeded())
        XCTAssertEqual(fixture.bridge.reassertCount, 0)
    }

    private func shouldRefresh(
        now: Date,
        last: Date,
        isPresenting: Bool = true,
        hasVisibleLanes: Bool = true,
        isOnScreen: Bool = false,
        hiddenSince: Date? = nil
    ) -> Bool {
        TouchBarRecoveryPolicy.shouldRefresh(
            now: now,
            lastPresentAt: last,
            interval: interval,
            isPresenting: isPresenting,
            hasVisibleLanes: hasVisibleLanes,
            isOnScreen: isOnScreen,
            hiddenSince: hiddenSince
        )
    }
}
