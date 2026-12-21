import XCTest
@testable import StarkBarCore

final class CompatibilityReportTests: XCTestCase {
    func testPublicTouchBarReadyWhenHardwareAndAPIArePresent() {
        let report = CompatibilityEvaluator.evaluate(
            architecture: "x86_64",
            modelIdentifier: "MacBookPro16,1",
            touchBarHardwarePresent: true,
            touchBarServerRunning: true,
            publicAPIAvailable: true,
            dfrFoundationLoadable: true,
            privateSelectorsPresent: true,
            globalIntegrationEstablished: false
        )

        XCTAssertTrue(report.publicTouchBarReady)
        XCTAssertFalse(report.globalIntegrationEstablished)
        XCTAssertFalse(report.structuralLimitationFound)
    }

    func testMissingHardwareIsStructuralLimitation() {
        let report = CompatibilityEvaluator.evaluate(
            architecture: "x86_64",
            modelIdentifier: "MacBookPro16,1",
            touchBarHardwarePresent: false,
            touchBarServerRunning: false,
            publicAPIAvailable: true,
            dfrFoundationLoadable: false,
            privateSelectorsPresent: false,
            globalIntegrationEstablished: false
        )

        XCTAssertFalse(report.publicTouchBarReady)
        XCTAssertTrue(report.structuralLimitationFound)
        XCTAssertEqual(report.checks.first(where: { $0.name == "Hardware Touch Bar" })?.status, .failed)
    }

    func testUnverifiedInformationIsNotMarkedAvailable() {
        let report = CompatibilityEvaluator.evaluate(
            architecture: "x86_64",
            modelIdentifier: "MacBookPro16,1",
            touchBarHardwarePresent: true,
            touchBarServerRunning: true,
            publicAPIAvailable: true,
            dfrFoundationLoadable: true,
            privateSelectorsPresent: true,
            globalIntegrationEstablished: false
        )

        let globalCheck = report.checks.first(where: { $0.name == "Integração global" })
        XCTAssertEqual(globalCheck?.status, .unverified)
        XCTAssertTrue(report.renderText().contains("Integração global estabelecida: não"))
    }
}
