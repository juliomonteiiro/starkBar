import XCTest
@testable import StarkBarCore

@MainActor
final class OnboardingViewModelTests: XCTestCase {
    private func make(
        configure: (FakeOnboardingEnvironment) -> Void = { _ in },
        login: FakeLoginItem = FakeLoginItem()
    ) throws -> (model: OnboardingViewModel, environment: FakeOnboardingEnvironment, login: FakeLoginItem) {
        let environment = try FakeOnboardingEnvironment.make(for: self)
        configure(environment)
        return (OnboardingViewModel(environment: environment, loginItem: login), environment, login)
    }

    func testStartsCheckingWithNothingDoneAndTheHooksReadFromDisk() throws {
        let (model, _, _) = try make()
        XCTAssertEqual(model.touchBar, .checking)
        XCTAssertEqual(model.touchBarStep.level, .neutral)
        XCTAssertEqual(model.hooksHealth, .notInstalled)
        XCTAssertEqual(model.hookRows.map(\.target), AgentCatalog.hookSources)
        XCTAssertTrue(model.hookRows.allSatisfy { $0.level == .neutral && $0.installTitle == Strings.Onboarding.install })
        XCTAssertFalse(model.hasRunDemo)
        XCTAssertEqual(model.completedSteps, 0)
        XCTAssertEqual(model.progressText, Strings.Onboarding.progress(done: 0, total: 3))
    }

    func testTouchBarStepFollowsHardwareAndGlobalIntegration() async throws {
        let cases: [(hardware: Bool, integration: Bool, expected: TouchBarReadiness, level: StatusLevel)] = [
            (true, true, .ready, .ok),
            (true, false, .integrationUnavailable, .attention),
            (false, true, .noHardware, .attention),
            (false, false, .noHardware, .attention)
        ]
        for entry in cases {
            let (model, _, _) = try make { environment in
                environment.hardwarePresent = entry.hardware
                environment.globalIntegrationAvailable = entry.integration
            }
            await model.refresh()
            XCTAssertEqual(model.touchBar, entry.expected)
            XCTAssertEqual(model.touchBarStep.level, entry.level)
            XCTAssertFalse(model.touchBarStep.detail.isEmpty)
        }
    }

    func testTouchBarIsProbedOnlyOncePerGuide() async throws {
        let (model, environment, _) = try make()
        await model.refresh()
        XCTAssertEqual(model.touchBar, .ready)
        environment.hardwarePresent = false
        await model.refresh()
        XCTAssertEqual(model.touchBar, .ready)
    }

    func testInstallingAskForConfirmationAndNothingChangesWhenCancelled() throws {
        let (model, environment, _) = try make()
        environment.setConfirmation(false)
        model.installHooks(for: .claudeCode)
        XCTAssertEqual(environment.confirmationTitles.count, 1)
        XCTAssertNil(model.hookOutcome)
        XCTAssertEqual(model.hooksHealth, .notInstalled)
        XCTAssertFalse(FileManager.default.fileExists(atPath: environment.manager.claudeSettingsURL.path))
    }

    func testConfirmedInstallWritesOnlyThatAgentInTheTemporaryHome() throws {
        let (model, environment, _) = try make()
        var changes = 0
        model.onChange = { changes += 1 }
        model.installHooks(for: .claudeCode)

        XCTAssertEqual(environment.confirmationTitles, [Strings.Hooks.installTitle(for: [.claudeCode])])
        XCTAssertEqual(model.hookOutcome?.isError, false)
        XCTAssertGreaterThan(changes, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: environment.manager.claudeSettingsURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: environment.manager.cursorHooksURL.path))
        XCTAssertEqual(model.hooksHealth, .ready)
        let claude = try XCTUnwrap(model.hookRows.first { $0.target == .claudeCode })
        let cursor = try XCTUnwrap(model.hookRows.first { $0.target == .cursor })
        XCTAssertEqual(claude.level, .ok)
        XCTAssertEqual(claude.installTitle, Strings.Onboarding.reinstall)
        XCTAssertEqual(cursor.level, .neutral)
        XCTAssertEqual(model.hooksStep.level, .ok)
    }

    func testFailedInstallKeepsTheErrorAndTheStatus() throws {
        let (model, environment, _) = try make()
        try TempHome.write("{ não é json", to: environment.manager.claudeSettingsURL)
        model.installHooks(for: .claudeCode)
        XCTAssertEqual(model.hookOutcome?.isError, true)
        XCTAssertEqual(model.hooksHealth, .notInstalled)
    }

    func testOutdatedHooksAreFlaggedAndOfferReinstall() throws {
        let (model, environment, _) = try make()
        try TempHome.makeManager(home: environment.home, port: 54_999).install(targets: [.claudeCode])
        model.refreshHooks()
        XCTAssertEqual(model.hooksHealth, .outdated)
        XCTAssertEqual(model.hooksStep.level, .attention)
        let claude = try XCTUnwrap(model.hookRows.first { $0.target == .claudeCode })
        XCTAssertEqual(claude.level, .attention)
        XCTAssertEqual(claude.badge, Strings.Onboarding.outdatedBadge)
        XCTAssertEqual(claude.installTitle, Strings.Onboarding.install)
    }

    func testDemoRunsTheEnvironmentDemoAndMarksTheStepDone() throws {
        let (model, environment, _) = try make()
        XCTAssertEqual(model.demoStep.level, .neutral)
        XCTAssertEqual(model.demoButtonTitle, Strings.Onboarding.demoButton)
        model.runDemo()
        XCTAssertEqual(environment.demoRuns, 1)
        XCTAssertTrue(model.hasRunDemo)
        XCTAssertEqual(model.demoStep.level, .ok)
        XCTAssertEqual(model.demoButtonTitle, Strings.Onboarding.demoAgainButton)
        XCTAssertEqual(model.completedSteps, 1)
    }

    func testDemoDetailWarnsWhenThereIsNoTouchBar() async throws {
        let (model, _, _) = try make { $0.hardwarePresent = false }
        XCTAssertEqual(model.demoStep.detail, Strings.Onboarding.demoDetail)
        await model.refresh()
        XCTAssertEqual(model.demoStep.detail, Strings.Onboarding.demoDetailWithoutTouchBar)
    }

    func testAllStepsDoneReportsThreeOfThree() async throws {
        let (model, _, _) = try make()
        await model.refresh()
        model.installHooks(for: .cursor)
        model.runDemo()
        XCTAssertEqual(model.completedSteps, 3)
        XCTAssertEqual(model.progressText, Strings.Onboarding.progress(done: 3, total: 3))
    }

    func testServerFailureIsExplainedWithThePortAndAFriendlyCause() throws {
        let (model, environment, _) = try make()
        XCTAssertNil(model.serverIssue)
        environment.serverPort = 54_000
        environment.serverState = .failed("POSIXErrorCode(rawValue: 48): Address already in use")
        let issue = try XCTUnwrap(model.serverIssue)
        XCTAssertTrue(issue.contains("54000"))
        XCTAssertTrue(issue.contains("já está em uso"))
        XCTAssertFalse(issue.contains("POSIX"))
    }

    func testLoginItemIsOptionalAndOnlyChangesWhenAsked() throws {
        let login = FakeLoginItem()
        let (model, _, _) = try make(login: login)
        XCTAssertFalse(model.loginIsOn)
        XCTAssertEqual(login.status, .disabled)
        XCTAssertEqual(model.loginDetail, Strings.Onboarding.loginOptional)

        model.setLoginEnabled(true)
        XCTAssertTrue(model.loginIsOn)
        XCTAssertEqual(login.status, .enabled)
        model.setLoginEnabled(false)
        XCTAssertFalse(model.loginIsOn)

        login.status = .requiresApproval
        XCTAssertTrue(model.loginIsOn)
        XCTAssertEqual(model.loginDetail, Strings.Onboarding.loginApproval)
        model.openLoginSettings()
        XCTAssertEqual(login.settingsOpened, 1)
        login.status = .unavailable
        XCTAssertEqual(model.loginDetail, Strings.Onboarding.loginUnavailable)
    }

    func testFinishReportsToTheEnvironment() throws {
        let (model, environment, _) = try make()
        model.finish()
        XCTAssertEqual(environment.completions, 1)
    }
}

final class HooksHealthTests: XCTestCase {
    private func status(_ target: AgentSource, installed: Bool, outdated: Bool = false) -> HookTargetStatus {
        HookTargetStatus(
            target: target, isInstalled: installed, isOutdated: outdated, configurationPath: "", forwarderPath: nil,
            installedForwarderVersion: nil, bundledForwarderVersion: nil
        )
    }

    func testHealthSummariesTheStatuses() {
        XCTAssertEqual(HooksHealth(statuses: []), .notInstalled)
        XCTAssertEqual(HooksHealth(statuses: [status(.claudeCode, installed: false), status(.cursor, installed: false)]), .notInstalled)
        XCTAssertEqual(HooksHealth(statuses: [status(.claudeCode, installed: true), status(.cursor, installed: false)]), .ready)
        XCTAssertEqual(HooksHealth(statuses: [status(.claudeCode, installed: true), status(.cursor, installed: true)]), .ready)
        XCTAssertEqual(HooksHealth(statuses: [status(.claudeCode, installed: true, outdated: true), status(.cursor, installed: true)]), .outdated)
        XCTAssertEqual(HooksHealth(statuses: [status(.claudeCode, installed: false, outdated: true)]), .outdated)
        XCTAssertFalse(HooksHealth.ready.needsAttention)
        XCTAssertTrue(HooksHealth.notInstalled.needsAttention)
        XCTAssertTrue(HooksHealth.outdated.needsAttention)
    }

    func testManagerHealthReadsTheTemporaryHomeOnly() throws {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        XCTAssertEqual(manager.health(), .notInstalled)
        try manager.install(targets: [.cursor])
        XCTAssertEqual(manager.health(), .ready)
        try TempHome.makeManager(home: home, port: 54_998).install(targets: [.cursor])
        XCTAssertEqual(manager.health(), .outdated)
    }
}
