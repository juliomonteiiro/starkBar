import XCTest
@testable import StarkBarCore

final class PreferencesStoreMigrationTests: XCTestCase {
    private let legacy = Data(#"{"serverPort":54010,"enabledMascots":["jarvis"],"completedFeedbackSeconds":8,"forcesReducedMotion":true}"#.utf8)

    func testLegacyJSONLoadsWithoutLosingAnything() throws {
        let defaults = TestDefaults.make(for: self)
        defaults.set(legacy, forKey: PreferencesStore.storageKey)
        let loaded = PreferencesStore(defaults: defaults).load()
        XCTAssertEqual(loaded.serverPort, 54_010)
        XCTAssertEqual(loaded.enabledMascots, Set([MascotKind.jarvis] + MascotKind.introducedInSchemaVersion4))
        XCTAssertEqual(loaded.completedFeedbackSeconds, 8)
        XCTAssertTrue(loaded.forcesReducedMotion)
        XCTAssertEqual(loaded.schemaVersion, StarkBarPreferences.currentSchemaVersion)
        XCTAssertEqual(loaded.touchBar, TouchBarPreferences())
        XCTAssertNil(defaults.object(forKey: PreferencesStore.corruptedStorageKey))
    }

    func testSaveWritesTheNewFormat() throws {
        let defaults = TestDefaults.make(for: self)
        defaults.set(legacy, forKey: PreferencesStore.storageKey)
        let store = PreferencesStore(defaults: defaults)
        store.save(store.load())

        let data = try XCTUnwrap(defaults.data(forKey: PreferencesStore.storageKey))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["schemaVersion"] as? Int, StarkBarPreferences.currentSchemaVersion)
        for key in ["appearance", "agents", "tap", "touchBar"] {
            XCTAssertNotNil(object[key], key)
        }
        XCTAssertEqual(object["serverPort"] as? Int, 54_010)
        XCTAssertEqual(store.load().serverPort, 54_010)
    }

    func testNewFieldsSurviveSaveAndLoad() {
        let store = PreferencesStore(defaults: TestDefaults.make(for: self))
        var preferences = StarkBarPreferences()
        preferences.appearance.glowIntensity = 1.2
        preferences.appearance.agentOrder = [.ultron, .jarvis]
        preferences[agent: .ultron].displayName = "Ultra"
        preferences[agent: .ultron].tapAction = .focusApp
        preferences.touchBar.showsIdleAgents = true
        store.save(preferences)
        XCTAssertEqual(store.load(), preferences)
    }

    func testSaveSanitizesNewLimits() {
        let store = PreferencesStore(defaults: TestDefaults.make(for: self))
        var preferences = StarkBarPreferences()
        preferences.appearance.hologramScale = 5
        preferences.touchBar.recoverySeconds = 1_000
        preferences[agent: .ultron].focusBundleIdentifier = "../../etc"
        store.save(preferences)
        let loaded = store.load()
        XCTAssertEqual(loaded.appearance.hologramScale, 1.0)
        XCTAssertEqual(loaded.touchBar.recoverySeconds, 30)
        XCTAssertNil(loaded[agent: .ultron].focusBundleIdentifier)
        XCTAssertEqual(loaded.focusBundleIdentifier(for: .ultron), AgentPreferences.DefaultApps.cursor)
    }

    func testCorruptedCopyIsStillKept() {
        let defaults = TestDefaults.make(for: self)
        let garbage = Data(#"{"touchBar":{"recoverySeconds":"três"}}"#.utf8)
        defaults.set(garbage, forKey: PreferencesStore.storageKey)
        XCTAssertEqual(PreferencesStore(defaults: defaults).load(), StarkBarPreferences.standard)
        XCTAssertEqual(defaults.data(forKey: PreferencesStore.corruptedStorageKey), garbage)
    }

    func testNewerSchemaOnDiskKeepsABackupCopy() {
        let defaults = TestDefaults.make(for: self)
        let newer = Data(#"{"schemaVersion":7,"serverPort":54020,"campoNovo":true}"#.utf8)
        defaults.set(newer, forKey: PreferencesStore.storageKey)
        let loaded = PreferencesStore(defaults: defaults).load()
        XCTAssertEqual(loaded.serverPort, 54_020)
        XCTAssertEqual(loaded.schemaVersion, StarkBarPreferences.currentSchemaVersion)
        XCTAssertEqual(defaults.data(forKey: PreferencesStore.corruptedStorageKey), newer)
    }

    func testStoreUsesOnlyTheInjectedSuite() {
        let realSuite = UserDefaults(suiteName: PreferencesStore.suiteName)
        let realBefore = realSuite?.data(forKey: PreferencesStore.storageKey)
        let standardBefore = UserDefaults.standard.object(forKey: PreferencesStore.storageKey) as? Data

        let defaults = TestDefaults.make(for: self)
        let store = PreferencesStore(defaults: defaults)
        var preferences = StarkBarPreferences()
        preferences.serverPort = 54_999
        store.save(preferences)
        XCTAssertNotNil(defaults.data(forKey: PreferencesStore.storageKey))

        XCTAssertEqual(realSuite?.data(forKey: PreferencesStore.storageKey), realBefore)
        XCTAssertEqual(UserDefaults.standard.object(forKey: PreferencesStore.storageKey) as? Data, standardBefore)
        XCTAssertNotEqual(realSuite?.data(forKey: PreferencesStore.storageKey), try? JSONEncoder().encode(preferences))
    }
}
