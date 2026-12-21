import XCTest
@testable import StarkBarCore

final class AppConfigurationTests: XCTestCase {
    func testDefaultLaunchDoesNotEnableGlobalProbe() {
        let configuration = AppConfiguration.parse(arguments: ["StarkBar"])
        XCTAssertFalse(configuration.printDiagnosticsAndExit)
        XCTAssertFalse(configuration.runGlobalPresentationProbe)
    }

    func testDiagnosticFlagsAreParsed() {
        let configuration = AppConfiguration.parse(arguments: ["StarkBar", "--diagnose", "--probe-global-touchbar"])
        XCTAssertTrue(configuration.printDiagnosticsAndExit)
        XCTAssertTrue(configuration.runGlobalPresentationProbe)
    }

    func testHookFlagsAreParsed() {
        let configuration = AppConfiguration.parse(arguments: ["StarkBar", "--preview-hooks", "--install-hooks"])
        XCTAssertTrue(configuration.previewHooks)
        XCTAssertTrue(configuration.installHooks)
        XCTAssertFalse(configuration.uninstallHooks)
    }

    func testPreferencesLaunchFlagsAreParsed() {
        let configuration = AppConfiguration.parse(arguments: [
            "StarkBar", "--show-preferences", "--preferences-pane=hooks", "--appearance=dark"
        ])
        XCTAssertTrue(configuration.showPreferences)
        XCTAssertEqual(configuration.preferencesPaneName, "hooks")
        XCTAssertEqual(configuration.forcedAppearanceName, "dark")
        XCTAssertNotNil(PreferencesPane(rawValue: "hooks"))

        let plain = AppConfiguration.parse(arguments: ["StarkBar"])
        XCTAssertFalse(plain.showPreferences)
        XCTAssertFalse(plain.showOnboarding)
        XCTAssertTrue(AppConfiguration.parse(arguments: ["StarkBar", "--show-onboarding"]).showOnboarding)
        XCTAssertNil(plain.preferencesPaneName)
    }
}
