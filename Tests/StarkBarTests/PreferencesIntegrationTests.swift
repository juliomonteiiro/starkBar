import XCTest
@testable import StarkBarCore

final class PreferencesIntegrationTests: XCTestCase {
    func testSessionManagerUsesInjectedTimeouts() {
        var preferences = StarkBarPreferences()
        preferences.staleWorkTimeoutSeconds = 60
        preferences.inactivityTimeoutSeconds = 300
        let manager = SessionManager(preferences: preferences)
        let start = EventFactory.epoch
        _ = manager.applying(EventFactory.make(.promptSubmitted, at: start))

        XCTAssertEqual(manager.snapshot(now: start.addingTimeInterval(30)).visibleState, .thinking)
        XCTAssertEqual(manager.snapshot(now: start.addingTimeInterval(61)).visibleState, .idle)
        XCTAssertEqual(manager.snapshot(now: start.addingTimeInterval(301)).visibleState, .inactive)
    }

    func testSessionManagerDefaultsKeepCurrentTimeouts() {
        let manager = SessionManager(preferences: .standard)
        let start = EventFactory.epoch
        _ = manager.applying(EventFactory.make(.promptSubmitted, at: start))

        XCTAssertEqual(manager.snapshot(now: start.addingTimeInterval(9 * 60)).visibleState, .thinking)
        XCTAssertEqual(manager.snapshot(now: start.addingTimeInterval(10 * 60 + 1)).visibleState, .idle)
        XCTAssertEqual(manager.snapshot(now: start.addingTimeInterval(30 * 60 + 1)).visibleState, .inactive)
    }

    func testSessionManagerAppliesPreferencesLive() {
        let manager = SessionManager(preferences: .standard)
        let start = EventFactory.epoch
        _ = manager.applying(EventFactory.make(.promptSubmitted, at: start))

        var shorter = StarkBarPreferences()
        shorter.staleWorkTimeoutSeconds = 60
        manager.update(preferences: shorter)
        XCTAssertEqual(manager.snapshot(now: start.addingTimeInterval(61)).visibleState, .idle)
    }

    @MainActor
    func testCoordinatorKeepsInjectedPreferences() throws {
        var preferences = StarkBarPreferences()
        preferences.completedFeedbackSeconds = 2
        preferences.serverPort = 54_100
        let coordinator = try CoordinatorFixture.make(for: self, preferences: preferences).coordinator

        XCTAssertEqual(coordinator.preferences, preferences)
        XCTAssertEqual(coordinator.serverPort, 54_100)
        XCTAssertEqual(coordinator.preferences.completedFeedbackSeconds, 2)
    }

    @MainActor
    func testCoordinatorUsesDefaultsWhenNothingIsInjected() throws {
        let coordinator = try CoordinatorFixture.make(for: self).coordinator
        XCTAssertEqual(coordinator.preferences, StarkBarPreferences.standard)
        XCTAssertEqual(coordinator.serverPort, AppConfiguration.defaultServerPort)
    }

    @MainActor
    func testCoordinatorHidesDisabledAgentLive() throws {
        let coordinator = try CoordinatorFixture.make(for: self).coordinator
        let snapshot = coordinator.sessionManager.applying(EventFactory.make(.toolStarted, source: .cursor))
        XCTAssertEqual(coordinator.preferences.presentedLanes(from: snapshot.lanes).filter(\.isVisible).map(\.mascot), [.ultron])

        var updated = coordinator.preferences
        updated.setEnabled(.ultron, false)
        coordinator.apply(preferences: updated)
        XCTAssertTrue(coordinator.preferences.presentedLanes(from: snapshot.lanes).filter(\.isVisible).isEmpty)
    }

    @MainActor
    func testCoordinatorPropagatesTimeoutsAndPortToDependencies() throws {
        let fixture = try CoordinatorFixture.make(for: self)
        let coordinator = fixture.coordinator
        var updated = coordinator.preferences
        updated.staleWorkTimeoutSeconds = 60
        updated.serverPort = 54_101
        coordinator.apply(preferences: updated)

        let start = EventFactory.epoch
        _ = coordinator.sessionManager.applying(EventFactory.make(.promptSubmitted, at: start))
        XCTAssertEqual(coordinator.sessionManager.snapshot(now: start.addingTimeInterval(61)).visibleState, .idle)
        XCTAssertEqual(coordinator.serverPort, 54_101)
        XCTAssertTrue(coordinator.hookManager.preview().summary.contains("127.0.0.1:54101"))
        XCTAssertTrue(coordinator.hookManager.claudeSettingsURL.path.hasPrefix(fixture.home.path))
        XCTAssertFalse(coordinator.serverRunning)
    }

    @MainActor
    func testForcedReducedMotionFollowsPreferences() throws {
        defer { MotionPolicy.forcesReducedMotion = false }
        let coordinator = try CoordinatorFixture.make(for: self).coordinator
        XCTAssertFalse(MotionPolicy.forcesReducedMotion)

        var updated = coordinator.preferences
        updated.forcesReducedMotion = true
        coordinator.apply(preferences: updated)
        XCTAssertTrue(MotionPolicy.reducesMotion)
    }
}
