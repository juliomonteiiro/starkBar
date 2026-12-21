import XCTest
@testable import StarkBarCore

final class WaitUrgencyTests: XCTestCase {
    func testDefaultStepsAreFifteenAndFortyFiveSeconds() {
        let thresholds = StarkBarPreferences.standard.urgencyThresholds
        XCTAssertEqual(thresholds.attentionAfter, 15)
        XCTAssertEqual(thresholds.urgentAfter, 45)
        XCTAssertEqual(thresholds.level(forWaited: 0), .calm)
        XCTAssertEqual(thresholds.level(forWaited: 20), .attention)
        XCTAssertEqual(thresholds.level(forWaited: 60), .urgent)
        XCTAssertLessThan(WaitUrgency.calm, WaitUrgency.urgent)
    }

    func testSanitizedKeepsUrgentAfterAttention() {
        var preferences = StarkBarPreferences()
        preferences.attentionAfterSeconds = 120
        preferences.urgentAfterSeconds = 30
        let clean = preferences.sanitized()
        XCTAssertGreaterThan(clean.urgentAfterSeconds, clean.attentionAfterSeconds)

        preferences.attentionAfterSeconds = .nan
        XCTAssertTrue(preferences.sanitized().attentionAfterSeconds.isFinite)
    }

    func testOlderStoredPreferencesDecodeWithDefaults() throws {
        let data = #"{"completedFeedbackSeconds":3}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(StarkBarPreferences.self, from: data)
        XCTAssertEqual(decoded.attentionAfterSeconds, 15)
        XCTAssertEqual(decoded.urgentAfterSeconds, 45)
    }

    func testProfilesGrowMoreUrgentStepByStep() throws {
        let calm = MascotAnimationProfile.profile(for: .waiting, urgency: .calm, reduceMotion: false)
        let attention = MascotAnimationProfile.profile(for: .waiting, urgency: .attention, reduceMotion: false)
        let urgent = MascotAnimationProfile.profile(for: .waiting, urgency: .urgent, reduceMotion: false)

        XCTAssertGreaterThan(try XCTUnwrap(calm.rippleDuration), try XCTUnwrap(attention.rippleDuration))
        XCTAssertGreaterThan(try XCTUnwrap(attention.rippleDuration), try XCTUnwrap(urgent.rippleDuration))
        XCTAssertGreaterThan(try XCTUnwrap(calm.pulseDuration), try XCTUnwrap(urgent.pulseDuration))
        XCTAssertLessThan(calm.haloBoost, attention.haloBoost)
        XCTAssertLessThan(attention.haloBoost, urgent.haloBoost)
        XCTAssertGreaterThan(calm.pulseDepth, urgent.pulseDepth)
    }

    func testUrgencyOnlyAffectsWaiting() {
        let working = MascotAnimationProfile.profile(for: .working, reduceMotion: false)
        let urgentWorking = MascotAnimationProfile.profile(for: .working, urgency: .urgent, reduceMotion: false)
        XCTAssertEqual(working, urgentWorking)
    }

    func testReducedMotionKeepsUrgencyAsBrightnessOnly() {
        let urgent = MascotAnimationProfile.profile(for: .waiting, urgency: .urgent, reduceMotion: true)
        XCTAssertNil(urgent.rippleDuration)
        XCTAssertNil(urgent.pulseDuration)
        XCTAssertGreaterThan(urgent.haloBoost, 1)
    }

    func testDemoScriptCoversNewSignals() {
        let actions = DemoScript.steps.map(\.action)
        XCTAssertTrue(actions.contains(.toolFailure))
        XCTAssertTrue(actions.contains(.subagents(4)))
        XCTAssertTrue(actions.contains(.subagents(5)))
        XCTAssertTrue(actions.contains(.waiting(after: 20)))
        XCTAssertTrue(actions.contains(.waiting(after: 50)))
        XCTAssertEqual(DemoScript.steps.map(\.delay), DemoScript.steps.map(\.delay).sorted())
    }

    func testDemoSubagentStepsAreIdempotentOverTheManager() {
        let manager = SessionManager(duplicateWindow: 0)
        let now = EventFactory.epoch
        let step = DemoStep(delay: 0, mascot: .jarvis, action: .subagents(3))
        _ = manager.apply(DemoScript.event(kind: .toolStarted, mascot: .jarvis, now: now))
        for _ in 0..<2 {
            DemoScript.events(for: step, now: now).forEach { _ = manager.apply($0, now: now) }
        }
        XCTAssertEqual(manager.snapshot(now: now).lanes.first { $0.mascot == .jarvis }?.subagentCount, 3)

        let clear = DemoStep(delay: 0, mascot: .jarvis, action: .subagents(0))
        DemoScript.events(for: clear, now: now).forEach { _ = manager.apply($0, now: now) }
        XCTAssertEqual(manager.snapshot(now: now).lanes.first { $0.mascot == .jarvis }?.subagentCount, 0)
    }

    @MainActor
    func testUrgencyClockCancelPreventsTheAction() async throws {
        let clock = UrgencyClock()
        let fired = expectation(description: "fired")
        fired.isInverted = true
        clock.schedule(after: 0) { fired.fulfill() }
        clock.cancel()
        await fulfillment(of: [fired], timeout: 0.4)
    }

    @MainActor
    func testUrgencyClockNilCancelsTheScheduledAction() async throws {
        let clock = UrgencyClock()
        let fired = expectation(description: "fired")
        fired.isInverted = true
        clock.schedule(after: 0) { fired.fulfill() }
        clock.schedule(after: nil) { fired.fulfill() }
        await fulfillment(of: [fired], timeout: 0.4)
    }

    @MainActor
    func testUrgencyClockRescheduleDropsTheOlderAction() async throws {
        let clock = UrgencyClock()
        let older = expectation(description: "older")
        older.isInverted = true
        let newer = expectation(description: "newer")
        clock.schedule(after: 0) { older.fulfill() }
        clock.schedule(after: 0.2) { newer.fulfill() }
        await fulfillment(of: [older, newer], timeout: 1.5)
    }

    @MainActor
    func testUrgencyClockFires() async {
        let clock = UrgencyClock()
        let fired = expectation(description: "fired")
        clock.schedule(after: 0) { fired.fulfill() }
        await fulfillment(of: [fired], timeout: 2)
    }
}
