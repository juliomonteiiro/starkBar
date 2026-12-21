import XCTest
@testable import StarkBarCore

final class OnboardingPreferencesTests: XCTestCase {
    private let schemaTwo = Data(#"{"schemaVersion":2,"serverPort":54010,"enabledMascots":["jarvis","ultron"]}"#.utf8)

    func testFreshInstallHasNotCompletedOnboarding() {
        let store = PreferencesStore(defaults: TestDefaults.make(for: self))
        XCTAssertFalse(store.load().hasCompletedOnboarding)
    }

    func testPreferencesSavedBeforeTheGuideExistedCountAsAlreadyGuided() {
        let legacy = Data(#"{"serverPort":54010}"#.utf8)
        for data in [legacy, schemaTwo] {
            let defaults = TestDefaults.make(for: self)
            defaults.set(data, forKey: PreferencesStore.storageKey)
            let loaded = PreferencesStore(defaults: defaults).load()
            XCTAssertTrue(loaded.hasCompletedOnboarding)
            XCTAssertEqual(loaded.serverPort, 54_010)
            XCTAssertEqual(loaded.schemaVersion, StarkBarPreferences.currentSchemaVersion)
        }
    }

    func testSchemaThreeKeepsWhatWasStored() {
        let defaults = TestDefaults.make(for: self)
        let store = PreferencesStore(defaults: defaults)
        var preferences = StarkBarPreferences()
        store.save(preferences)
        XCTAssertFalse(store.load().hasCompletedOnboarding)

        preferences.hasCompletedOnboarding = true
        store.save(preferences)
        XCTAssertTrue(store.load().hasCompletedOnboarding)
    }

    func testMigratedFlagIsPersistedOnTheNextSave() throws {
        let defaults = TestDefaults.make(for: self)
        defaults.set(schemaTwo, forKey: PreferencesStore.storageKey)
        let store = PreferencesStore(defaults: defaults)
        store.save(store.load())
        let data = try XCTUnwrap(defaults.data(forKey: PreferencesStore.storageKey))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["hasCompletedOnboarding"] as? Bool, true)
        XCTAssertEqual(object["schemaVersion"] as? Int, StarkBarPreferences.currentSchemaVersion)
    }

    func testRestoringDefaultsDoesNotReopenTheGuide() {
        var preferences = StarkBarPreferences()
        preferences.hasCompletedOnboarding = true
        preferences.serverPort = 54_000
        preferences.resetAll()
        XCTAssertTrue(preferences.hasCompletedOnboarding)
        preferences.resetAll(includingServerPort: true)
        XCTAssertTrue(preferences.hasCompletedOnboarding)
        for section in PreferencesSection.allCases {
            preferences.reset(section, includingServerPort: true)
        }
        XCTAssertTrue(preferences.hasCompletedOnboarding)
    }

    func testImportingKeepsTheCurrentGuideState() throws {
        var current = StarkBarPreferences()
        current.hasCompletedOnboarding = true
        let imported = StarkBarPreferences()
        XCTAssertFalse(imported.hasCompletedOnboarding)
        XCTAssertTrue(imported.keepingOnboarding(of: current).hasCompletedOnboarding)

        let archive = try PreferencesArchive.encode(imported)
        XCTAssertFalse(try PreferencesArchive.decode(archive).hasCompletedOnboarding)
    }

    func testRoundTripThroughJSONKeepsTheFlag() throws {
        var preferences = StarkBarPreferences()
        preferences.hasCompletedOnboarding = true
        let data = try JSONEncoder().encode(preferences)
        XCTAssertTrue(try JSONDecoder().decode(StarkBarPreferences.self, from: data).hasCompletedOnboarding)
        let missing = try JSONDecoder().decode(StarkBarPreferences.self, from: Data(#"{"schemaVersion":3}"#.utf8))
        XCTAssertFalse(missing.hasCompletedOnboarding)
    }
}
