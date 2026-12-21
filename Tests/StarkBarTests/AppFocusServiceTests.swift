import XCTest
@testable import StarkBarCore

@MainActor
final class AppFocusServiceTests: XCTestCase {
    private let bundleID = "com.microsoft.VSCode"
    private let appURL = URL(fileURLWithPath: "/Applications/Fake.app")

    private func make(
        running: RunningApplicationActivation = .notRunning,
        installed: Bool = true
    ) -> (AppFocusService, FakeWorkspace) {
        let workspace = FakeWorkspace()
        workspace.runningResult = running
        if installed {
            workspace.installedURLs[bundleID] = appURL
        }
        return (AppFocusService(workspace: workspace), workspace)
    }

    private func focus(_ service: AppFocusService, launchIfClosed: Bool = true, bundleIdentifier: String? = nil) -> AppFocusService.Outcome {
        service.focus(bundleIdentifier: bundleIdentifier ?? bundleID, launchIfClosed: launchIfClosed)
    }

    func testMissingAppDoesNotTouchTheWorkspace() {
        let (service, workspace) = make(running: .activated)
        XCTAssertEqual(service.focus(bundleIdentifier: nil, launchIfClosed: true), .noAppConfigured)
        XCTAssertEqual(workspace.totalCalls, 0)
    }

    func testRunningAppIsActivatedWithoutLookingUpOrOpeningAnything() {
        let (service, workspace) = make(running: .activated)
        XCTAssertEqual(focus(service), .activated)
        XCTAssertEqual(workspace.activateCalls, [bundleID])
        XCTAssertTrue(workspace.urlLookups.isEmpty)
        XCTAssertTrue(workspace.openedURLs.isEmpty)
    }

    func testClosedAppIsOpenedByItsBundleURLWhenLaunchIsAllowed() {
        let (service, workspace) = make(running: .notRunning)
        XCTAssertEqual(focus(service, launchIfClosed: true), .launching)
        XCTAssertEqual(workspace.urlLookups, [bundleID])
        XCTAssertEqual(workspace.openedURLs, [appURL])
    }

    func testClosedAppIsLeftAloneWhenLaunchIsNotAllowed() {
        let (service, workspace) = make(running: .notRunning)
        XCTAssertEqual(focus(service, launchIfClosed: false), .notRunning)
        XCTAssertTrue(workspace.urlLookups.isEmpty)
        XCTAssertTrue(workspace.openedURLs.isEmpty)
    }

    func testClosedAndMissingAppReportsNotInstalled() {
        let (service, workspace) = make(running: .notRunning, installed: false)
        XCTAssertEqual(focus(service), .notInstalled)
        XCTAssertTrue(workspace.openedURLs.isEmpty)
    }

    func testFailedActivationFallsBackToOpeningTheApp() {
        let (service, workspace) = make(running: .failed)
        XCTAssertEqual(focus(service), .activated)
        XCTAssertEqual(workspace.openedURLs, [appURL])
    }

    func testFailedActivationWithoutURLReportsActivationFailure() {
        let (service, workspace) = make(running: .failed, installed: false)
        XCTAssertEqual(focus(service), .activationFailed)
        XCTAssertTrue(workspace.openedURLs.isEmpty)
    }

    func testInvalidBundleIdentifierNeverReachesTheWorkspace() {
        let (service, workspace) = make(running: .activated)
        XCTAssertEqual(focus(service, bundleIdentifier: "não é um id"), .invalidBundleIdentifier)
        XCTAssertEqual(service.focus(bundleIdentifier: "", launchIfClosed: true), .noAppConfigured)
        XCTAssertEqual(workspace.totalCalls, 0)
    }

    func testOpenFailureDoesNotChangeTheOutcomeOrCrash() {
        let (service, workspace) = make(running: .notRunning)
        workspace.openError = NSError(domain: "teste", code: 1)
        XCTAssertEqual(focus(service), .launching)
        XCTAssertEqual(workspace.openedURLs.count, 1)
    }
}
