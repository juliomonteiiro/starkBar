import XCTest
@testable import StarkBarCore

final class CompatibilityTests: XCTestCase {
    @MainActor
    func testPrivateAPIProbeReportsTheFrameworkPath() {
        let result = PrivateAPIAvailability.probe()
        XCTAssertEqual(result.frameworkPath, PrivateAPIAvailability.frameworkPath)
        XCTAssertFalse(result.appKitSelectors.isEmpty)
    }

    @MainActor
    func testPrivateSelectorProbeIsDeterministicAndCoversTheBridgeSelectors() {
        let first = PrivateAPIAvailability.probeAppKitSelectors()
        let second = PrivateAPIAvailability.probeAppKitSelectors()
        XCTAssertEqual(first.map(\.name), second.map(\.name))
        XCTAssertEqual(first.map(\.present), second.map(\.present))
        XCTAssertEqual(Set(first.map(\.name)), Set(PrivateTouchBarSelectors.probed))
        XCTAssertTrue(first.contains { $0.name == "presentSystemModalTouchBar:systemTrayItemIdentifier:" })
        XCTAssertTrue(first.contains { $0.name == PrivateTouchBarSelectors.presentWithPlacement })
    }

    @MainActor
    func testCloseBoxControlInspectionDoesNotCrash() {
        let control = SystemCloseBoxControl()
        if control.isResolved {
            _ = control.isNoOp
        }
        XCTAssertFalse(SystemCloseBoxControl(frameworkPath: "/nonexistent/framework").isResolved)
    }

    func testArchitectureCanBeRead() {
        let architecture = EnvironmentDiagnostic.machineArchitecture()
        XCTAssertFalse(architecture.isEmpty)
        XCTAssertNotEqual(architecture, "unknown")
    }

    func testCaptureReturnsModelAndMemory() {
        let snapshot = EnvironmentDiagnostic.capture()
        XCTAssertFalse(snapshot.modelIdentifier.isEmpty)
        XCTAssertGreaterThan(snapshot.memoryBytes, 0)
        XCTAssertFalse(snapshot.macOSVersion.isEmpty)
    }

    func testSystemProbeAnswersWithoutHardwareAssumptions() {
        let probe = TouchBarAvailability.probeSystem()
        XCTAssertTrue(probe.publicAPIAvailable, "NSTouchBar existe no AppKit do macOS 10.12.2 em diante")
        if !probe.hardwarePresent {
            XCTAssertNotNil(PresentationMode(systemValue: nil), "sem hardware o modo pode ficar não verificado")
        }
    }

    func testRealPresentationModeIsReadWithoutCrashing() {
        let mode = TouchBarAvailability.currentPresentationMode()
        XCTAssertFalse(mode.displayText.isEmpty)
    }
}
