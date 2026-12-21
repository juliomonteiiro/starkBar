import XCTest
@testable import StarkBarCore

final class WaitThresholdPreferencesTests: XCTestCase {
    private let gap = StarkBarPreferences.Limits.minimumUrgencyGapSeconds

    func testRaisingAttentionPastUrgentPushesUrgentAhead() {
        var preferences = StarkBarPreferences()
        preferences.setAttentionAfter(100)
        XCTAssertEqual(preferences.attentionAfterSeconds, 100)
        XCTAssertEqual(preferences.urgentAfterSeconds, 100 + gap)
    }

    func testRaisingAttentionBelowUrgentKeepsUrgent() {
        var preferences = StarkBarPreferences()
        preferences.setAttentionAfter(30)
        XCTAssertEqual(preferences.attentionAfterSeconds, 30)
        XCTAssertEqual(preferences.urgentAfterSeconds, 45)
    }

    func testUrgentCannotDropBelowAttentionPlusGap() {
        var preferences = StarkBarPreferences()
        preferences.setUrgentAfter(10)
        XCTAssertEqual(preferences.urgentAfterSeconds, preferences.attentionAfterSeconds + gap)
        preferences.setUrgentAfter(preferences.attentionAfterSeconds)
        XCTAssertGreaterThan(preferences.urgentAfterSeconds, preferences.attentionAfterSeconds)
    }

    func testThresholdsRespectAbsoluteLimits() {
        var preferences = StarkBarPreferences()
        preferences.setAttentionAfter(0)
        XCTAssertEqual(preferences.attentionAfterSeconds, StarkBarPreferences.Limits.attentionAfterSeconds.lowerBound)
        preferences.setAttentionAfter(10_000)
        XCTAssertEqual(preferences.attentionAfterSeconds, StarkBarPreferences.Limits.attentionAfterSeconds.upperBound)
        preferences.setUrgentAfter(100_000)
        XCTAssertEqual(preferences.urgentAfterSeconds, StarkBarPreferences.Limits.urgentAfterSeconds.upperBound)
        XCTAssertGreaterThan(preferences.urgentAfterSeconds, preferences.attentionAfterSeconds)
    }

    func testUrgentRangeFollowsAttention() {
        let low = StarkBarPreferences.urgentRange(forAttention: 15)
        XCTAssertEqual(low.lowerBound, 15 + gap)
        XCTAssertEqual(low.upperBound, StarkBarPreferences.Limits.urgentAfterSeconds.upperBound)

        let high = StarkBarPreferences.urgentRange(forAttention: 300)
        XCTAssertEqual(high.lowerBound, 300 + gap)
        XCTAssertGreaterThanOrEqual(high.upperBound, high.lowerBound)

        let tiny = StarkBarPreferences.urgentRange(forAttention: 1)
        XCTAssertEqual(tiny.lowerBound, StarkBarPreferences.Limits.urgentAfterSeconds.lowerBound)
    }

    func testEveryReachableCombinationStaysValid() {
        var preferences = StarkBarPreferences()
        for attention in stride(from: 5.0, through: 300, by: 17) {
            preferences.setAttentionAfter(attention)
            for urgent in stride(from: 10.0, through: 900, by: 53) {
                preferences.setUrgentAfter(urgent)
                XCTAssertGreaterThanOrEqual(
                    preferences.urgentAfterSeconds - preferences.attentionAfterSeconds,
                    gap,
                    "atenção \(attention) urgente \(urgent)"
                )
                XCTAssertEqual(preferences.sanitized(), preferences)
            }
        }
    }

    func testSanitizedRepairsInvertedStoredThresholds() {
        var preferences = StarkBarPreferences()
        preferences.attentionAfterSeconds = 100
        preferences.urgentAfterSeconds = 50
        let clean = preferences.sanitized()
        XCTAssertEqual(clean.attentionAfterSeconds, 100)
        XCTAssertEqual(clean.urgentAfterSeconds, 100 + gap)
    }

    func testThresholdsRoundTripThroughTheStore() {
        let store = PreferencesStore(defaults: TestDefaults.make(for: self))
        var preferences = StarkBarPreferences()
        preferences.setAttentionAfter(25)
        preferences.setUrgentAfter(90)
        store.save(preferences)
        XCTAssertEqual(store.load().urgencyThresholds, WaitUrgencyThresholds(attentionAfter: 25, urgentAfter: 90))
    }

    func testSessionManagerUsesConfiguredThresholds() {
        var preferences = StarkBarPreferences()
        preferences.setAttentionAfter(5)
        preferences.setUrgentAfter(10)
        let manager = SessionManager(preferences: preferences)
        let start = EventFactory.epoch
        _ = manager.applying(EventFactory.make(.permissionRequested, at: start, session: "thresholds"))

        let calm = manager.snapshot(now: start.addingTimeInterval(2)).lanes.first { $0.mascot == .jarvis }
        let attention = manager.snapshot(now: start.addingTimeInterval(7)).lanes.first { $0.mascot == .jarvis }
        let urgent = manager.snapshot(now: start.addingTimeInterval(12)).lanes.first { $0.mascot == .jarvis }
        XCTAssertEqual(calm?.urgency, .calm)
        XCTAssertEqual(attention?.urgency, .attention)
        XCTAssertEqual(urgent?.urgency, .urgent)
    }

    func testSessionManagerAppliesThresholdChangesLive() {
        let manager = SessionManager(preferences: .standard)
        let start = EventFactory.epoch
        _ = manager.applying(EventFactory.make(.permissionRequested, at: start, session: "thresholds"))
        let probe = start.addingTimeInterval(20)
        XCTAssertEqual(manager.snapshot(now: probe).lanes.first { $0.mascot == .jarvis }?.urgency, .attention)

        var later = StarkBarPreferences()
        later.setAttentionAfter(60)
        manager.update(preferences: later)
        XCTAssertEqual(manager.snapshot(now: probe).lanes.first { $0.mascot == .jarvis }?.urgency, .calm)
    }

    func testRestoreDefaultsResetsThresholdsButKeepsPort() {
        var preferences = StarkBarPreferences()
        preferences.setAttentionAfter(100)
        preferences.serverPort = 54_321
        let port = preferences.serverPort
        preferences = StarkBarPreferences()
        preferences.serverPort = port
        XCTAssertEqual(preferences.attentionAfterSeconds, 15)
        XCTAssertEqual(preferences.urgentAfterSeconds, 45)
        XCTAssertEqual(preferences.serverPort, 54_321)
    }
}

@MainActor
final class PreferenceDurationFieldTests: XCTestCase {
    private let gap = StarkBarPreferences.Limits.minimumUrgencyGapSeconds
    private let brazil = Locale(identifier: "pt_BR")

    func testDurationFieldsReadAndWriteThresholds() {
        var preferences = StarkBarPreferences()
        XCTAssertEqual(PreferenceDurationField.attentionAfter.displayValue(in: preferences), 15)
        XCTAssertEqual(PreferenceDurationField.urgentAfter.displayValue(in: preferences), 45)

        PreferenceDurationField.attentionAfter.apply(20, to: &preferences)
        PreferenceDurationField.urgentAfter.apply(60, to: &preferences)
        XCTAssertEqual(preferences.urgencyThresholds, WaitUrgencyThresholds(attentionAfter: 20, urgentAfter: 60))
    }

    func testRaisingAttentionThroughTheFieldPushesUrgentAhead() {
        var preferences = StarkBarPreferences()
        PreferenceDurationField.attentionAfter.apply(100, to: &preferences)
        XCTAssertEqual(preferences.urgentAfterSeconds, 100 + gap)
        PreferenceDurationField.urgentAfter.apply(10, to: &preferences)
        XCTAssertEqual(preferences.urgentAfterSeconds, 100 + gap)
    }

    func testUrgentFieldRangeDependsOnAttention() {
        var preferences = StarkBarPreferences()
        PreferenceDurationField.attentionAfter.apply(50, to: &preferences)
        let range = PreferenceDurationField.urgentAfter.range(in: preferences)
        XCTAssertEqual(range.lowerBound, 50 + gap)
        XCTAssertEqual(PreferenceDurationField.attentionAfter.range(in: preferences).upperBound, 300)
    }

    func testRangesAreShownInTheFieldUnit() {
        let preferences = StarkBarPreferences()
        let limits = StarkBarPreferences.Limits.inactivityTimeoutSeconds
        let range = PreferenceDurationField.inactivityTimeout.range(in: preferences)
        XCTAssertEqual(range.lowerBound, limits.lowerBound / 60)
        XCTAssertEqual(range.upperBound, limits.upperBound / 60)
    }

    func testDurationFieldsFormatWithTheGivenLocale() {
        XCTAssertEqual(PreferenceDurationField.attentionAfter.format(15, locale: brazil), "15 s")
        XCTAssertEqual(PreferenceDurationField.completedFeedback.format(4.2, locale: brazil), "4,2 s")
        XCTAssertEqual(PreferenceDurationField.staleWorkTimeout.format(10, locale: brazil), "10 min")
        XCTAssertEqual(PreferenceDurationField.completedFeedback.format(4.2, locale: Locale(identifier: "en_US")), "4.2 s")
    }

    func testEveryDurationFieldHasTitleDetailAndAUniqueIdentifier() {
        for field in PreferenceDurationField.all {
            XCTAssertFalse(field.title.isEmpty)
            XCTAssertNotNil(field.detail)
        }
        XCTAssertEqual(Set(PreferenceDurationField.all.map(\.id)).count, PreferenceDurationField.all.count)
        XCTAssertEqual(PreferenceDurationField.all.count, 7)
    }

    func testEveryFieldRoundTripsThroughItsKeyPath() {
        for field in PreferenceDurationField.all {
            var preferences = StarkBarPreferences()
            let value = field.range(in: preferences).lowerBound
            field.apply(value, to: &preferences)
            XCTAssertEqual(field.displayValue(in: preferences), value, accuracy: 0.0001, field.id)
        }
    }

    func testRepeatedStepsDoNotAccumulateFloatingPointError() {
        var preferences = StarkBarPreferences()
        let field = PreferenceDurationField.completedFeedback
        var stepper = field.displayValue(in: preferences)
        for _ in 0..<30 {
            stepper += field.increment
            field.apply(stepper, to: &preferences)
        }
        XCTAssertEqual(preferences.completedFeedbackSeconds, 7.2, accuracy: 1e-9)
        XCTAssertEqual(field.roundedToIncrement(4.300000000000001), 4.3)
        XCTAssertEqual(field.roundedToIncrement(0.30000000000000004), 0.3)
    }

    func testValuesOutsideTheRangeAreClamped() {
        var preferences = StarkBarPreferences()
        PreferenceDurationField.completedFeedback.apply(500, to: &preferences)
        XCTAssertEqual(preferences.completedFeedbackSeconds, StarkBarPreferences.Limits.feedbackSeconds.upperBound)
    }

    func testDerivedFooterTextsFollowTheLimits() {
        let limits = StarkBarPreferences.Limits.serverPort
        XCTAssertTrue(Strings.Advanced.portInvalid.contains("\(limits.lowerBound)"))
        XCTAssertTrue(Strings.Advanced.portInvalid.contains("\(limits.upperBound)"))
        XCTAssertTrue(Strings.Behavior.waitFooter.contains(Strings.seconds(StarkBarPreferences.Limits.minimumUrgencyGapSeconds)))
    }
}
