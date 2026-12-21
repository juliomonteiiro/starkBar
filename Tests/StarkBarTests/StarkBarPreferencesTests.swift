import XCTest
@testable import StarkBarCore

final class StarkBarPreferencesTests: XCTestCase {
    func testDefaultsMatchCurrentBehavior() {
        let preferences = StarkBarPreferences()
        XCTAssertEqual(preferences.completedFeedbackSeconds, 4.2)
        XCTAssertEqual(preferences.errorFeedbackSeconds, 5)
        XCTAssertEqual(preferences.inactivityTimeoutSeconds, 30 * 60)
        XCTAssertEqual(preferences.staleWorkTimeoutSeconds, 10 * 60)
        XCTAssertEqual(preferences.enabledMascots, Set(MascotKind.allCases))
        XCTAssertEqual(preferences.serverPort, 53_777)
        XCTAssertFalse(preferences.forcesReducedMotion)
        XCTAssertEqual(AppConfiguration.defaultServerPort, 53_777)
    }

    func testDefaultsAreSanitizedUnchanged() {
        XCTAssertEqual(StarkBarPreferences.standard.sanitized(), StarkBarPreferences.standard)
    }

    func testPortValidation() {
        XCTAssertEqual(StarkBarPreferences.validatedPort(from: "53777"), 53_777)
        XCTAssertEqual(StarkBarPreferences.validatedPort(from: " 8080 "), 8_080)
        XCTAssertEqual(StarkBarPreferences.validatedPort(from: "1024"), 1_024)
        XCTAssertEqual(StarkBarPreferences.validatedPort(from: "65535"), 65_535)
        XCTAssertNil(StarkBarPreferences.validatedPort(from: "1023"))
        XCTAssertNil(StarkBarPreferences.validatedPort(from: "65536"))
        XCTAssertNil(StarkBarPreferences.validatedPort(from: "0"))
        XCTAssertNil(StarkBarPreferences.validatedPort(from: "-1"))
        XCTAssertNil(StarkBarPreferences.validatedPort(from: "abc"))
        XCTAssertNil(StarkBarPreferences.validatedPort(from: ""))
    }

    func testSanitizedClampsOutOfRangeValues() {
        var preferences = StarkBarPreferences()
        preferences.completedFeedbackSeconds = 0
        preferences.errorFeedbackSeconds = 9_999
        preferences.inactivityTimeoutSeconds = 1
        preferences.staleWorkTimeoutSeconds = .infinity
        preferences.serverPort = 80

        let result = preferences.sanitized()
        XCTAssertEqual(result.completedFeedbackSeconds, StarkBarPreferences.Limits.feedbackSeconds.lowerBound)
        XCTAssertEqual(result.errorFeedbackSeconds, StarkBarPreferences.Limits.feedbackSeconds.upperBound)
        XCTAssertEqual(result.inactivityTimeoutSeconds, StarkBarPreferences.Limits.inactivityTimeoutSeconds.lowerBound)
        XCTAssertEqual(result.staleWorkTimeoutSeconds, StarkBarPreferences.Limits.staleWorkTimeoutSeconds.lowerBound)
        XCTAssertEqual(result.serverPort, StarkBarPreferences.Defaults.serverPort)
    }

    func testStoreReturnsDefaultsWhenEmpty() {
        let store = makeStore()
        XCTAssertEqual(store.load(), StarkBarPreferences.standard)
    }

    func testStoreRoundTrip() {
        let store = makeStore()
        var preferences = StarkBarPreferences()
        preferences.completedFeedbackSeconds = 6.5
        preferences.errorFeedbackSeconds = 8
        preferences.inactivityTimeoutSeconds = 45 * 60
        preferences.staleWorkTimeoutSeconds = 15 * 60
        preferences.serverPort = 54_000
        preferences.forcesReducedMotion = true
        preferences.setEnabled(.ultron, false)

        store.save(preferences)
        XCTAssertEqual(store.load(), preferences)
        XCTAssertFalse(store.load().isEnabled(.ultron))
        XCTAssertTrue(store.load().isEnabled(.jarvis))
    }

    func testSavingTheStandardPreferencesRestoresDefaults() {
        let store = makeStore()
        var preferences = StarkBarPreferences()
        preferences.serverPort = 54_001
        store.save(preferences)
        store.save(.standard)
        XCTAssertEqual(store.load(), StarkBarPreferences.standard)
    }

    func testCorruptedDataFallsBackToDefaults() {
        let defaults = TestDefaults.make(for: self)
        defaults.set(Data("não é json".utf8), forKey: PreferencesStore.storageKey)
        XCTAssertEqual(PreferencesStore(defaults: defaults).load(), StarkBarPreferences.standard)
    }

    func testPartialStoredDataKeepsDefaultsForMissingKeys() throws {
        let decoded = try JSONDecoder().decode(StarkBarPreferences.self, from: Data(#"{"serverPort":54002}"#.utf8))
        XCTAssertEqual(decoded.serverPort, 54_002)
        XCTAssertEqual(decoded.completedFeedbackSeconds, 4.2)
        XCTAssertEqual(decoded.enabledMascots, Set(MascotKind.allCases))
    }

    func testDisabledMascotIsHiddenFromPresentedLanes() {
        var preferences = StarkBarPreferences()
        preferences.setEnabled(.ultron, false)
        let lanes = [
            AgentLane(mascot: .jarvis, state: .working),
            AgentLane(mascot: .ultron, state: .working)
        ]
        let presented = preferences.presentedLanes(from: lanes)
        XCTAssertEqual(presented.filter(\.isVisible).map(\.mascot), [.jarvis])
    }

    private func makeStore() -> PreferencesStore {
        PreferencesStore(defaults: TestDefaults.make(for: self))
    }
}
