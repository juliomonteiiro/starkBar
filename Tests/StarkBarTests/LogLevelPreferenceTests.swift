import XCTest
@testable import StarkBarCore

final class LogLevelPreferenceTests: XCTestCase {
    func testDefaultIsInfoAndItRoundTrips() throws {
        XCTAssertEqual(StarkBarPreferences.standard.logLevel, .info)
        var preferences = StarkBarPreferences()
        preferences.logLevel = .error
        let data = try JSONEncoder().encode(preferences)
        XCTAssertEqual(try JSONDecoder().decode(StarkBarPreferences.self, from: data).logLevel, .error)
    }

    func testUnknownOrMissingLevelFallsBackToInfo() throws {
        let unknown = try JSONDecoder().decode(StarkBarPreferences.self, from: Data(#"{"logLevel":"verbose"}"#.utf8))
        let wrongType = try JSONDecoder().decode(StarkBarPreferences.self, from: Data(#"{"logLevel":3}"#.utf8))
        let missing = try JSONDecoder().decode(StarkBarPreferences.self, from: Data("{}".utf8))
        XCTAssertEqual([unknown.logLevel, wrongType.logLevel, missing.logLevel], [.info, .info, .info])
    }

    func testAdvancedSectionResetRestoresTheLevelAndKeepsThePortByDefault() {
        var preferences = StarkBarPreferences()
        preferences.logLevel = .warning
        preferences.serverPort = 54_000
        preferences.reset(.advanced)
        XCTAssertEqual(preferences.logLevel, .info)
        XCTAssertEqual(preferences.serverPort, 54_000)
        preferences.reset(.advanced, includingServerPort: true)
        XCTAssertEqual(preferences.serverPort, StarkBarPreferences.Defaults.serverPort)
    }

    func testTheLevelTravelsThroughTheExportArchive() throws {
        var preferences = StarkBarPreferences()
        preferences.logLevel = .error
        let data = try PreferencesArchive.encode(preferences, exportedAt: Date(timeIntervalSince1970: 0))
        XCTAssertEqual(try PreferencesArchive.decode(data).logLevel, .error)
    }

    @MainActor
    func testApplyingPreferencesChangesTheLoggerLevelAndRestoresIt() throws {
        let original = Logger.minimumLevel
        addTeardownBlock { Logger.minimumLevel = original }
        let coordinator = try CoordinatorFixture.make(for: self).coordinator

        var preferences = coordinator.preferences
        preferences.logLevel = .error
        coordinator.apply(preferences: preferences)
        XCTAssertEqual(Logger.minimumLevel, .error)

        preferences.logLevel = .warning
        coordinator.apply(preferences: preferences)
        XCTAssertEqual(Logger.minimumLevel, .warning)
    }
}
