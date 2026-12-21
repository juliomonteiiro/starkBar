import XCTest
@testable import StarkBarCore

@MainActor
final class IntegrationModeFlowTests: XCTestCase {
    private final class ModeBox {
        var values: [AgentSource: IntegrationMode] = [:]
    }

    private struct Rig {
        let manager: HookConfigurationManager
        let presenter: HookActionsPresenter
        let home: URL
        let modes: ModeBox
        let confirmations: ConfirmationBox
    }

    private func makeRig(confirm: Bool = true) throws -> Rig {
        let home = try TempHome.make(for: self)
        let manager = TempHome.makeManager(home: home)
        let modes = ModeBox()
        let confirmations = ConfirmationBox()
        confirmations.answer = confirm
        let presenter = HookActionsPresenter(
            manager: { manager },
            modeProvider: { modes.values[$0] ?? .cliHooks },
            confirm: { title, _, _ in
                confirmations.titles.append(title)
                return confirmations.answer
            }
        )
        return Rig(manager: manager, presenter: presenter, home: home, modes: modes, confirmations: confirmations)
    }

    func testSwitchingCodexToNotifyAppliesConfirmsAndExplainsTheLimitation() throws {
        let rig = try makeRig()
        try rig.manager.activate(.cliHooks, for: .codex)

        let change = try XCTUnwrap(rig.presenter.changeMode(to: .alternativeCommand, for: .codex))

        XCTAssertTrue(change.applied)
        XCTAssertFalse(change.outcome.isError)
        XCTAssertEqual(change.outcome.title, Strings.IntegrationModes.changedTitle)
        XCTAssertTrue(change.outcome.message.contains(Strings.Codex.notifyLimitation))
        XCTAssertEqual(rig.confirmations.titles, [Strings.IntegrationModes.confirmTitle(product: "Codex CLI", mode: .alternativeCommand)])
        XCTAssertEqual(rig.manager.integrationState(for: .codex, mode: .alternativeCommand), .installed)
        XCTAssertEqual(rig.manager.integrationState(for: .codex, mode: .cliHooks), .notInstalled)
        XCTAssertEqual(rig.manager.installedMode(for: .codex), .alternativeCommand)
    }

    func testSwitchingCodexToHooksWarnsToTrustThemAndRemovesNotify() throws {
        let rig = try makeRig()
        try rig.manager.activate(.alternativeCommand, for: .codex)

        let change = try XCTUnwrap(rig.presenter.changeMode(to: .cliHooks, for: .codex))

        XCTAssertTrue(change.applied)
        XCTAssertTrue(change.outcome.message.contains(Strings.Codex.trustHooksNotice))
        XCTAssertTrue(change.outcome.message.contains("/hooks"))
        XCTAssertEqual(rig.manager.integrationState(for: .codex, mode: .cliHooks), .installed)
        XCTAssertEqual(rig.manager.integrationState(for: .codex, mode: .alternativeCommand), .notInstalled)
        let summary = rig.manager.integrationSummary(for: .codex, mode: .cliHooks)
        XCTAssertTrue(summary.showsTrustNotice)
        XCTAssertEqual(summary.trustNotice, Strings.Codex.trustHooksNotice)
    }

    func testThirdPartyNotifyIsReportedAsAConflictAndTheCurrentModeSurvives() throws {
        let rig = try makeRig()
        try rig.manager.activate(.cliHooks, for: .codex)
        try TempHome.write("notify = [\"alerta\"]\n", to: CodexAdapter.configTomlURL(in: rig.home))

        let change = try XCTUnwrap(rig.presenter.changeMode(to: .alternativeCommand, for: .codex))

        XCTAssertFalse(change.applied)
        XCTAssertTrue(change.outcome.isError)
        XCTAssertEqual(change.outcome.title, Strings.IntegrationModes.notifyConflictTitle)
        XCTAssertTrue(change.outcome.message.contains("alerta"))
        XCTAssertTrue(change.outcome.message.contains(Strings.IntegrationModes.rolledBack))
        XCTAssertEqual(rig.manager.integrationState(for: .codex, mode: .cliHooks), .installed)
        let summary = rig.manager.integrationSummary(for: .codex, mode: .alternativeCommand)
        XCTAssertEqual(summary.level, .error)
        XCTAssertEqual(summary.badge, Strings.Integration.conflictBadge)
    }

    func testFailureAfterNotifyWasInstalledRestoresTheOtherMode() throws {
        let rig = try makeRig()
        try rig.manager.activate(.alternativeCommand, for: .codex)
        try TempHome.write("{ nao e json", to: CodexAdapter.configurationURL(in: rig.home))

        XCTAssertThrowsError(try rig.manager.activate(.cliHooks, for: .codex))

        XCTAssertEqual(rig.manager.integrationState(for: .codex, mode: .alternativeCommand), .installed)
        let change = try XCTUnwrap(rig.presenter.changeMode(to: .cliHooks, for: .codex))
        XCTAssertTrue(change.outcome.isError)
        XCTAssertFalse(change.applied)
        XCTAssertEqual(rig.manager.integrationState(for: .codex, mode: .alternativeCommand), .installed)
    }

    func testMissingForwarderIsDetectedBeforeAnythingIsRemoved() throws {
        let rig = try makeRig()
        try rig.manager.activate(.cliHooks, for: .codex)
        let broken = HookConfigurationManager(homeDirectory: rig.home, port: 53_777, bundledForwarder: nil)

        XCTAssertThrowsError(try broken.activate(.alternativeCommand, for: .codex))

        XCTAssertEqual(rig.manager.integrationState(for: .codex, mode: .cliHooks), .installed)
    }

    func testIdeExtensionIsExplainedAsComingSoonWithoutTouchingFiles() throws {
        let rig = try makeRig()
        for source in AgentCatalog.hookSources {
            let change = try XCTUnwrap(rig.presenter.changeMode(to: .ideExtension, for: source))
            XCTAssertFalse(change.applied, source.rawValue)
            XCTAssertFalse(change.outcome.isError)
            XCTAssertEqual(change.outcome.title, Strings.IntegrationModes.comingSoonTitle)
            XCTAssertTrue(change.outcome.message.contains("em breve"), change.outcome.message)
        }
        XCTAssertTrue(rig.confirmations.titles.isEmpty)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: rig.home.path), [])
    }

    func testGeminiAndCopilotOfferNoAlternativeCommand() throws {
        let rig = try makeRig()
        for source in [AgentSource.gemini, .copilot, .claudeCode, .cursor] {
            XCTAssertFalse(AgentCatalog.adapter(for: source).supportedModes.contains(.alternativeCommand), source.rawValue)
            let change = try XCTUnwrap(rig.presenter.changeMode(to: .alternativeCommand, for: source))
            XCTAssertFalse(change.applied)
            XCTAssertTrue(change.outcome.message.contains("não oferece"), change.outcome.message)
        }
        XCTAssertTrue(rig.confirmations.titles.isEmpty)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: rig.home.path), [])
    }

    func testDecliningTheConfirmationChangesNothing() throws {
        let rig = try makeRig(confirm: false)
        XCTAssertNil(rig.presenter.changeMode(to: .alternativeCommand, for: .codex))
        XCTAssertEqual(rig.manager.installedMode(for: .codex), nil)
        XCTAssertFalse(FileManager.default.fileExists(atPath: CodexAdapter.codexDirectory(in: rig.home).path))
    }

    func testManualRemovesEverythingAndIsANoOpWhenNothingIsInstalled() throws {
        let rig = try makeRig()
        try rig.manager.install(targets: [.claudeCode])

        let first = try XCTUnwrap(rig.presenter.changeMode(to: .manual, for: .claudeCode))
        XCTAssertTrue(first.applied)
        XCTAssertEqual(first.outcome.message, Strings.IntegrationModes.changedManual(product: "Claude Code"))
        XCTAssertFalse(rig.manager.claudeHooksInstalled())

        let second = try XCTUnwrap(rig.presenter.changeMode(to: .manual, for: .claudeCode))
        XCTAssertTrue(second.applied)
        XCTAssertEqual(second.outcome.title, Strings.IntegrationModes.manualAlreadyTitle)
        XCTAssertEqual(rig.confirmations.titles.count, 1)
    }

    func testEveryAgentModeSwitchesBetweenHooksAndManual() throws {
        let rig = try makeRig()
        for source in AgentCatalog.hookSources {
            try rig.manager.activate(.cliHooks, for: source)
            XCTAssertEqual(rig.manager.integrationState(for: source, mode: .cliHooks), .installed, source.rawValue)
            try rig.manager.activate(.manual, for: source)
            XCTAssertEqual(rig.manager.integrationState(for: source, mode: .cliHooks), .notInstalled, source.rawValue)
            XCTAssertNil(rig.manager.installedMode(for: source))
        }
    }

    func testInstallFollowsEachAgentsMode() throws {
        let rig = try makeRig()
        rig.modes.values = [
            .claudeCode: .cliHooks, .codex: .alternativeCommand, .gemini: .manual, .cursor: .ideExtension, .copilot: .manual
        ]

        let outcome = try XCTUnwrap(rig.presenter.install())

        XCTAssertFalse(outcome.isError)
        XCTAssertEqual(rig.confirmations.titles.count, 1)
        XCTAssertTrue(rig.manager.claudeHooksInstalled())
        XCTAssertEqual(rig.manager.integrationState(for: .codex, mode: .alternativeCommand), .installed)
        XCTAssertEqual(rig.manager.integrationState(for: .codex, mode: .cliHooks), .notInstalled)
        XCTAssertNil(rig.manager.installedMode(for: .gemini))
        XCTAssertNil(rig.manager.installedMode(for: .cursor))
        XCTAssertNil(rig.manager.installedMode(for: .copilot))
        XCTAssertTrue(outcome.message.contains(Strings.Codex.notifyLimitation))

        let skipped = try XCTUnwrap(rig.presenter.install(targets: [.gemini, .copilot]))
        XCTAssertEqual(skipped.title, Strings.IntegrationModes.nothingToInstallTitle)
        XCTAssertEqual(rig.confirmations.titles.count, 1)
    }

    func testDefaultInstallCoversAllFiveAgentsInHooksMode() throws {
        let rig = try makeRig()
        let outcome = try XCTUnwrap(rig.presenter.install())
        XCTAssertFalse(outcome.isError)
        XCTAssertEqual(rig.confirmations.titles, [Strings.Hooks.installConfirmTitle])
        for source in AgentCatalog.hookSources {
            XCTAssertEqual(rig.manager.integrationState(for: source, mode: .cliHooks), .installed, source.rawValue)
        }
        XCTAssertTrue(outcome.message.contains(Strings.Codex.trustHooksNotice))
        XCTAssertFalse(rig.manager.needsReinstall)
    }

    func testUninstallRemovesHooksAndNotifyOfTheChosenAgents() throws {
        let rig = try makeRig()
        try rig.manager.activate(.alternativeCommand, for: .codex)
        try rig.manager.activate(.cliHooks, for: .claudeCode)
        try rig.manager.activate(.cliHooks, for: .gemini)

        let outcome = try XCTUnwrap(rig.presenter.uninstall(targets: [.codex, .claudeCode]))

        XCTAssertFalse(outcome.isError)
        XCTAssertNil(rig.manager.installedMode(for: .codex))
        XCTAssertNil(rig.manager.installedMode(for: .claudeCode))
        XCTAssertEqual(rig.manager.installedMode(for: .gemini), .cliHooks)
        XCTAssertFalse(FileManager.default.fileExists(atPath: CodexAdapter.forwarderScriptURL(in: rig.home).path))
    }

    func testOutdatedNotifyCountsAsNeedingReinstallAndTurnsHealthOutdated() throws {
        let rig = try makeRig()
        try rig.manager.activate(.alternativeCommand, for: .codex)
        let moved = TempHome.makeManager(home: rig.home, port: 54_100)

        XCTAssertEqual(moved.integrationState(for: .codex, mode: .alternativeCommand), .outdated)
        XCTAssertTrue(moved.needsReinstall)
        XCTAssertTrue(moved.preview().needsReinstall)
        var preferences = StarkBarPreferences.standard
        preferences[agent: .friday].integrationMode = .alternativeCommand
        XCTAssertEqual(moved.health(preferences: preferences), .outdated)
        XCTAssertFalse(rig.manager.needsReinstall)
    }

    func testHealthOnlyExpectsEnabledAgentsInInstallableModes() throws {
        let rig = try makeRig()
        var preferences = StarkBarPreferences.standard
        XCTAssertEqual(rig.manager.health(preferences: preferences), .notInstalled)

        for mascot in MascotKind.allCases {
            preferences[agent: mascot].integrationMode = .manual
        }
        XCTAssertEqual(rig.manager.health(preferences: preferences), .ready)

        for mascot in MascotKind.allCases {
            preferences[agent: mascot].integrationMode = .cliHooks
            preferences.setEnabled(mascot, false)
        }
        XCTAssertEqual(rig.manager.health(preferences: preferences), .ready)

        preferences.setEnabled(.friday, true)
        XCTAssertEqual(rig.manager.health(preferences: preferences), .notInstalled)
        try rig.manager.activate(.alternativeCommand, for: .codex)
        preferences[agent: .friday].integrationMode = .alternativeCommand
        XCTAssertEqual(rig.manager.health(preferences: preferences), .ready)
    }

    func testSummariesDescribeAllFiveAgents() throws {
        let rig = try makeRig()
        rig.modes.values[.codex] = .alternativeCommand
        let summaries = rig.presenter.summaries()

        XCTAssertEqual(summaries.map(\.source), AgentCatalog.hookSources)
        XCTAssertEqual(summaries.count, 5)
        for summary in summaries {
            let definition = try XCTUnwrap(AgentCatalog.definition(for: summary.source))
            XCTAssertEqual(summary.name, definition.productName)
            XCTAssertEqual(summary.route, definition.route)
            XCTAssertEqual(summary.testedVersion, definition.testedVersion)
            XCTAssertFalse(summary.testedVersion.isEmpty)
            XCTAssertTrue(summary.isAvailable)
            XCTAssertEqual(summary.badge, Strings.Integration.notInstalledBadge)
        }
        XCTAssertEqual(summaries.first { $0.source == .codex }?.mode, .alternativeCommand)
        XCTAssertEqual(summaries.filter(\.showsTrustNotice).map(\.source), [])
        XCTAssertEqual(rig.presenter.summary(for: .codex).limitationNotice, Strings.Codex.notifyLimitation)
        rig.modes.values[.codex] = .cliHooks
        XCTAssertEqual(rig.presenter.summaries().filter(\.showsTrustNotice).map(\.source), [.codex])
    }

    func testPreviewMentionsEveryAgentInItsOwnMode() throws {
        let rig = try makeRig()
        rig.modes.values = [.codex: .alternativeCommand, .gemini: .manual]
        let preview = rig.presenter.previewSummary(targets: [.claudeCode, .codex, .gemini])
        XCTAssertTrue(preview.contains("Claude Code"))
        XCTAssertTrue(preview.contains(Strings.Codex.notifyLimitation))
        XCTAssertTrue(preview.contains(Strings.IntegrationModes.previewManual(product: "Gemini CLI")))
    }
}
