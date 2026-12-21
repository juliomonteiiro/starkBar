import XCTest
@testable import StarkBarCore

@MainActor
final class OnboardingAgentsTests: XCTestCase {
    private func make(
        configure: (FakeOnboardingEnvironment) -> Void = { _ in }
    ) throws -> (model: OnboardingViewModel, environment: FakeOnboardingEnvironment) {
        let environment = try FakeOnboardingEnvironment.make(for: self)
        configure(environment)
        return (OnboardingViewModel(environment: environment, loginItem: FakeLoginItem()), environment)
    }

    func testFiveAgentsAreListedWithEnabledStateModesAndNames() throws {
        let (model, _) = try make()
        XCTAssertEqual(model.agentRows.map(\.source), AgentCatalog.hookSources)
        XCTAssertEqual(
            model.agentRows.map(\.name),
            ["Claude Code", "Cursor", "Codex CLI", "Gemini CLI", "Copilot CLI"]
        )
        XCTAssertTrue(model.agentRows.allSatisfy { $0.isEnabled && $0.mode == .cliHooks })
        let codex = try XCTUnwrap(model.agentRows.first { $0.source == .codex })
        XCTAssertEqual(codex.modes, [.cliHooks, .alternativeCommand, .ideExtension, .manual])
        let gemini = try XCTUnwrap(model.agentRows.first { $0.source == .gemini })
        XCTAssertEqual(gemini.modes, [.cliHooks, .ideExtension, .manual])
        XCTAssertEqual(model.hookRows.map(\.modeName), Array(repeating: Strings.IntegrationModes.name(.cliHooks), count: 5))
        XCTAssertEqual(model.hookRows.filter(\.showsTrustNotice).map(\.target), [.codex])
        XCTAssertNil(model.agentsNote)
    }

    func testChoosingAModeAppliesItAndStoresThePreference() throws {
        let (model, environment) = try make()
        model.setMode(.alternativeCommand, for: .codex)

        XCTAssertEqual(environment.preferences[agent: .friday].integrationMode, .alternativeCommand)
        XCTAssertEqual(environment.manager.integrationState(for: .codex, mode: .alternativeCommand), .installed)
        XCTAssertEqual(model.agentFeedback?.isError, false)
        XCTAssertTrue(model.agentFeedback?.text.contains(Strings.Codex.notifyLimitation) == true)
        let row = try XCTUnwrap(model.hookRows.first { $0.target == .codex })
        XCTAssertEqual(row.badge, Strings.Integration.installedBadge)
        XCTAssertFalse(row.showsTrustNotice)
        XCTAssertEqual(row.modeName, Strings.IntegrationModes.name(.alternativeCommand))
    }

    func testRejectedOrFailedModeChangeKeepsThePreference() throws {
        let (model, environment) = try make()
        try TempHome.write("notify = [\"alerta\"]\n", to: CodexAdapter.configTomlURL(in: environment.home))
        model.setMode(.alternativeCommand, for: .codex)
        XCTAssertEqual(environment.preferences[agent: .friday].integrationMode, .cliHooks)
        XCTAssertEqual(model.agentFeedback?.isError, true)

        model.setMode(.ideExtension, for: .claudeCode)
        XCTAssertEqual(environment.preferences[agent: .jarvis].integrationMode, .cliHooks)
        XCTAssertEqual(model.agentFeedback?.isError, true)
        XCTAssertTrue(model.agentFeedback?.text.contains("em breve") == true)

        environment.setConfirmation(false)
        let before = model.agentFeedback?.text
        try FileManager.default.removeItem(at: CodexAdapter.configTomlURL(in: environment.home))
        model.setMode(.alternativeCommand, for: .codex)
        XCTAssertEqual(environment.preferences[agent: .friday].integrationMode, .cliHooks)
        XCTAssertNil(environment.manager.installedMode(for: .codex))
        XCTAssertEqual(model.agentFeedback?.text, before)
    }

    func testDisablingAgentsLeavesOnlyTheEnabledOnesExpectingHooks() throws {
        let (model, environment) = try make()
        XCTAssertEqual(model.hooksHealth, .notInstalled)
        for mascot in MascotKind.allCases {
            model.setAgent(mascot.source, enabled: false)
        }
        XCTAssertEqual(model.hooksHealth, .ready)
        XCTAssertEqual(model.agentsNote, Strings.Onboarding.agentsNone)
        model.setAgent(.codex, enabled: true)
        XCTAssertEqual(model.hooksHealth, .notInstalled)
        model.installHooks(for: .codex)
        XCTAssertEqual(model.hooksHealth, .ready)
        XCTAssertTrue(model.hookFeedback?.text.contains(Strings.Codex.trustHooksNotice) == true)
        XCTAssertEqual(environment.manager.integrationState(for: .codex, mode: .cliHooks), .installed)
    }

    func testSurfaceExplainsTheMissingTouchBarAndStoresTheChoice() async throws {
        let (model, environment) = try make { $0.hardwarePresent = false }
        await model.refresh()
        XCTAssertEqual(model.touchBar, .noHardware)
        XCTAssertEqual(model.selectedSurface, .automatico)
        XCTAssertEqual(model.surfaceDetail, Strings.Onboarding.surfaceAutomaticWithoutTouchBar)
        XCTAssertTrue(model.touchBarStep.detail.contains("HUD"))

        model.setSurface(.touchBar)
        XCTAssertEqual(environment.preferences.presentation.surface, .touchBar)
        XCTAssertEqual(model.surfaceDetail, Strings.Onboarding.surfaceTouchBarMissing)
        model.setSurface(.hudFlutuante)
        XCTAssertEqual(model.surfaceDetail, Strings.Onboarding.surfaceHUD)
        model.setSurface(.barraDeMenus)
        XCTAssertEqual(model.surfaceDetail, Strings.Onboarding.surfaceMenuBar)
        XCTAssertEqual(model.surfaceOptions, PresentationSurface.allCases)
    }

    func testSurfaceWithTouchBarAvailable() async throws {
        let (model, _) = try make()
        await model.refresh()
        XCTAssertEqual(model.surfaceDetail, Strings.Onboarding.surfaceAutomaticWithTouchBar)
    }
}
