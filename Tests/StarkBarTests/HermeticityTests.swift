import XCTest
@testable import StarkBarCore

final class ZHermeticityVerificationTests: XCTestCase {
    func testTheRealUserStateIsUntouchedByTheSuite() {
        XCTAssertEqual(RealStateFingerprint.capture(), RealStateFingerprint.baseline)
    }
}

final class HermeticityTests: XCTestCase {
    @MainActor
    func testFixtureCoordinatorOnlyKnowsTheTemporaryHome() throws {
        let fixture = try CoordinatorFixture.make(for: self)
        let real = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        let manager = fixture.coordinator.hookManager

        for url in [manager.claudeSettingsURL, manager.cursorHooksURL, manager.cursorScriptURL, manager.backupDirectory] {
            XCTAssertTrue(url.path.hasPrefix(fixture.home.path), "\(url.path) fora do HOME temporário")
            XCTAssertFalse(url.standardizedFileURL.path.hasPrefix(real + "/.claude"), url.path)
            XCTAssertFalse(url.standardizedFileURL.path.hasPrefix(real + "/.cursor"), url.path)
        }
    }

    @MainActor
    func testPortChangeRebuildsTheHookManagerFromTheInjectedFactory() throws {
        let fixture = try CoordinatorFixture.make(for: self)
        var preferences = fixture.coordinator.preferences
        preferences.serverPort = 54_200
        fixture.coordinator.apply(preferences: preferences)

        XCTAssertTrue(fixture.coordinator.hookManager.claudeSettingsURL.path.hasPrefix(fixture.home.path))
        XCTAssertTrue(fixture.coordinator.hookManager.preview().summary.contains("54200"))
    }

    @MainActor
    func testInjectedHookManagerAndServerAreUsedAsIs() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home, port: 54_300)
        let server = LocalHTTPServer(port: 0)
        let coordinator = AssistantCoordinator(
            globalBridge: FakeGlobalBridge(),
            hookManager: manager,
            server: server,
            time: TestClock().timeSource
        )
        XCTAssertTrue(coordinator.hookManager === manager)
        XCTAssertEqual(coordinator.serverPort, 0)
        coordinator.stop()
    }

    @MainActor
    func testFakeBridgeNeverReportsRealPresentation() throws {
        let fixture = try CoordinatorFixture.make(for: self)
        XCTAssertTrue(fixture.coordinator.globalBridge is FakeGlobalBridge)
    }

    func testTestDefaultsUseAnIsolatedSuite() {
        let defaults = TestDefaults.make(for: self)
        defaults.set("x", forKey: "probe")
        XCTAssertNil(UserDefaults.standard.string(forKey: "probe"))
        XCTAssertNil(UserDefaults(suiteName: PreferencesStore.suiteName)?.string(forKey: "probe"))
    }

    func testDisposingATestSuiteRemovesItsPreferencesFile() {
        let suite = TestDefaults.makeSuiteName()
        let defaults = UserDefaults(suiteName: suite)
        defaults?.set("x", forKey: "probe")
        TestDefaults.dispose(suite: suite)
        XCTAssertFalse(FileManager.default.fileExists(atPath: TestDefaults.plistURL(suite: suite).path))
    }

    func testDisposeIgnoresSuitesThatAreNotFromTests() {
        let url = TestDefaults.plistURL(suite: PreferencesStore.suiteName)
        let existed = FileManager.default.fileExists(atPath: url.path)
        TestDefaults.dispose(suite: PreferencesStore.suiteName)
        XCTAssertEqual(FileManager.default.fileExists(atPath: url.path), existed)
    }
}
