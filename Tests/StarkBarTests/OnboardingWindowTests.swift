import AppKit
import XCTest
@testable import StarkBarCore

@MainActor
final class OnboardingWindowTests: XCTestCase {
    override func setUpWithError() throws {
        try GraphicalSession.require()
    }

    private func makeController(
        configure: (FakeOnboardingEnvironment) -> Void = { _ in },
        login: FakeLoginItem = FakeLoginItem()
    ) throws -> (controller: OnboardingViewController, environment: FakeOnboardingEnvironment) {
        let environment = try FakeOnboardingEnvironment.make(for: self)
        configure(environment)
        let controller = OnboardingViewController(viewModel: OnboardingViewModel(environment: environment, loginItem: login))
        _ = controller.view
        return (controller, environment)
    }

    func testChecklistShowsThreeStepsWithLiveStateFromTheModel() async throws {
        let (controller, _) = try makeController()
        XCTAssertEqual(controller.touchBarStatusBadge.text, Strings.Onboarding.touchBarChecking)
        XCTAssertEqual(controller.hookBadge(for: .claudeCode)?.text, Strings.Onboarding.notInstalledBadge)
        XCTAssertEqual(controller.hookBadge(for: .cursor)?.level, .neutral)
        XCTAssertEqual(controller.demoStatusBadge.text, Strings.Onboarding.demoPendingBadge)
        XCTAssertEqual(controller.progressText, Strings.Onboarding.progress(done: 0, total: 3))

        await controller.viewModel.refresh()
        XCTAssertEqual(controller.touchBarStatusBadge.text, Strings.Onboarding.touchBarReadyBadge)
        XCTAssertEqual(controller.touchBarStatusBadge.level, .ok)
        XCTAssertEqual(controller.progressText, Strings.Onboarding.progress(done: 1, total: 3))
    }

    func testInstallButtonAsksFirstAndThenFlipsTheBadge() throws {
        let (controller, environment) = try makeController()
        let button = try XCTUnwrap(controller.hookInstallButton(for: .cursor))
        XCTAssertEqual(button.title, Strings.Onboarding.install)

        environment.setConfirmation(false)
        button.performClick(nil)
        XCTAssertEqual(controller.hookBadge(for: .cursor)?.level, .neutral)
        XCTAssertFalse(FileManager.default.fileExists(atPath: environment.manager.cursorHooksURL.path))

        environment.setConfirmation(true)
        button.performClick(nil)
        XCTAssertEqual(controller.hookBadge(for: .cursor)?.text, Strings.Onboarding.installedBadge)
        XCTAssertEqual(controller.hookBadge(for: .cursor)?.level, .ok)
        XCTAssertEqual(button.title, Strings.Onboarding.reinstall)
        XCTAssertEqual(controller.hookBadge(for: .claudeCode)?.level, .neutral)
    }

    func testDemoButtonRunsTheDemo() throws {
        let (controller, environment) = try makeController()
        controller.demoActionButton.performClick(nil)
        XCTAssertEqual(environment.demoRuns, 1)
        XCTAssertEqual(controller.demoStatusBadge.level, .ok)
        XCTAssertEqual(controller.demoActionButton.title, Strings.Onboarding.demoAgainButton)
    }

    func testLoginSwitchIsOffByDefaultAndTogglesTheLoginItem() throws {
        let login = FakeLoginItem()
        let (controller, _) = try makeController(login: login)
        XCTAssertEqual(controller.loginToggle.state, .off)
        controller.loginToggle.state = .on
        _ = controller.loginToggle.target?.perform(controller.loginToggle.action, with: controller.loginToggle)
        XCTAssertEqual(login.status, .enabled)
        XCTAssertEqual(controller.loginToggle.state, .on)
    }

    func testClosingTheWindowMarksTheGuideAsSeenExactlyOnceEvenWithoutConcluding() throws {
        let environment = try FakeOnboardingEnvironment.make(for: self)
        let controller = OnboardingWindowController(viewModel: OnboardingViewModel(environment: environment, loginItem: FakeLoginItem()))
        let window = try XCTUnwrap(controller.window)
        XCTAssertEqual(window.title, Strings.Onboarding.windowTitle)
        XCTAssertEqual(environment.completions, 0)
        window.close()
        XCTAssertEqual(environment.completions, 1)
    }

    func testConcludeButtonClosesTheWindowAndCompletes() throws {
        let environment = try FakeOnboardingEnvironment.make(for: self)
        let controller = OnboardingWindowController(viewModel: OnboardingViewModel(environment: environment, loginItem: FakeLoginItem()))
        _ = controller.window
        controller.contentController.concludeButton.performClick(nil)
        XCTAssertEqual(environment.completions, 1)
        XCTAssertEqual(controller.contentController.concludeButton.title, Strings.Onboarding.finish)
    }

    func testWindowRendersOffscreenInBothAppearancesWithoutWritingAnyFile() throws {
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let (controller, _) = try makeController()
            let view = controller.view
            view.appearance = NSAppearance(named: appearance)
            view.frame.size = NSSize(width: OnboardingViewController.Layout.width, height: controller.preferredContentHeight)
            view.layoutSubtreeIfNeeded()
            XCTAssertGreaterThan(view.frame.height, 380)
            XCTAssertLessThan(view.frame.height, 960)
            XCTAssertTrue(try RenderHelpers.hasVisibleContrast(RenderHelpers.bitmap(of: view)))
            XCTAssertEqual(view.descendants(of: StatusBadgeView.self).count, 1 + AgentCatalog.installableSources.count + 1)
        }
    }

    func testInstallMessageIsShortAndTheWindowGrowsToFitItKeepingItsTop() throws {
        let environment = try FakeOnboardingEnvironment.make(for: self)
        let controller = OnboardingWindowController(viewModel: OnboardingViewModel(environment: environment, loginItem: FakeLoginItem()))
        let window = try XCTUnwrap(controller.window)
        let before = window.frame
        controller.viewModel.installHooks(for: .claudeCode)

        let message = Strings.Onboarding.hooksInstalled(agent: Strings.Hooks.claudeCode)
        let texts = controller.contentController.view.descendants(of: NSTextField.self).filter { !$0.isHidden }.map(\.stringValue)
        XCTAssertTrue(texts.contains(message))
        XCTAssertFalse(texts.contains { $0.contains(environment.home.path) })
        XCTAssertGreaterThan(window.frame.height, before.height)
        XCTAssertEqual(window.frame.maxY, before.maxY, accuracy: 0.5)
    }

    func testServerFailureAppearsInTheHooksStepAndIsHiddenOtherwise() throws {
        let (controller, environment) = try makeController()
        controller.viewModel.refreshLive()
        let notes = controller.view.descendants(of: NSTextField.self).map(\.stringValue)
        XCTAssertFalse(notes.contains { $0.contains("não subiu") })

        environment.serverState = .failed("Address already in use")
        controller.viewModel.refreshLive()
        let after = controller.view.descendants(of: NSTextField.self).filter { !$0.isHidden }.map(\.stringValue)
        XCTAssertTrue(after.contains { $0.contains("não subiu na porta 53777") })
    }

    func testWindowIsLimitedToTheVisibleScreenHeightAndTheContentScrolls() throws {
        let environment = try FakeOnboardingEnvironment.make(for: self)
        let controller = OnboardingWindowController(
            viewModel: OnboardingViewModel(environment: environment, loginItem: FakeLoginItem()),
            visibleHeightProvider: { _ in 700 }
        )
        let window = try XCTUnwrap(controller.window)
        XCTAssertGreaterThan(controller.contentController.preferredContentHeight, 700)
        XCTAssertLessThanOrEqual(window.frame.height, 700 - OnboardingWindowController.screenMargin + 0.5)
        XCTAssertTrue(controller.contentController.isScrollable)
        XCTAssertEqual(window.contentView?.frame.width, OnboardingViewController.Layout.width)
    }

    func testWindowKeepsTheNaturalHeightWhenTheScreenIsTallEnough() throws {
        let environment = try FakeOnboardingEnvironment.make(for: self)
        let controller = OnboardingWindowController(
            viewModel: OnboardingViewModel(environment: environment, loginItem: FakeLoginItem()),
            visibleHeightProvider: { _ in 5_000 }
        )
        let window = try XCTUnwrap(controller.window)
        XCTAssertEqual(
            window.contentRect(forFrameRect: window.frame).height,
            controller.contentController.preferredContentHeight,
            accuracy: 1
        )
        XCTAssertFalse(controller.contentController.isScrollable)
    }

    func testFiveAgentsFitAnEightHundredPointScreenThroughScrolling() throws {
        let environment = try FakeOnboardingEnvironment.make(for: self)
        let controller = OnboardingWindowController(
            viewModel: OnboardingViewModel(environment: environment, loginItem: FakeLoginItem()),
            visibleHeightProvider: { _ in 800 }
        )
        let window = try XCTUnwrap(controller.window)
        XCTAssertEqual(AgentCatalog.installableSources.count, 5)
        XCTAssertLessThanOrEqual(window.frame.height, 800)
    }
}
