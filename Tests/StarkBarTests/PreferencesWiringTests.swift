import AppKit
import XCTest
@testable import StarkBarCore

@MainActor
final class PreferencesWiringTests: XCTestCase {
    private let clock = TestClock()

    private func event(_ kind: AssistantEventKind, source: AgentSource = .claudeCode, age: TimeInterval = 0, subagent: String? = nil) -> AssistantEvent {
        EventFactory.make(kind, at: clock.now.addingTimeInterval(-age), source: source, tool: kind == .toolStarted ? "Bash" : nil, subagentID: subagent)
    }

    private func makeRig(_ configure: (inout StarkBarPreferences) -> Void = { _ in }) throws -> (CoordinatorFixture, TouchBarStatusView, NSWindow) {
        try GraphicalSession.require()
        var preferences = StarkBarPreferences.hidingIdleAgents
        configure(&preferences)
        let fixture = try CoordinatorFixture.make(for: self, preferences: preferences, clock: clock)
        let controller = fixture.coordinator.touchBarController
        let item = try XCTUnwrap(controller.touchBar(controller.touchBar, makeItemForIdentifier: TouchBarController.statusItemIdentifier) as? NSCustomTouchBarItem)
        let status = try XCTUnwrap(item.view as? TouchBarStatusView)
        let size = TouchBarStatusView.preferredSize
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: true)
        window.contentView = status
        status.frame = NSRect(origin: .zero, size: size)
        addTeardownBlock { _ = item }
        return (fixture, status, window)
    }

    func testPresentedLanesApplyPerAgentWarningsAndIdleVisibility() {
        let lanes = [
            AgentLane(mascot: .jarvis, state: .waiting, subagentCount: 3, urgency: .urgent),
            AgentLane(mascot: .ultron, state: .waiting, subagentCount: 2, urgency: .attention)
        ]
        XCTAssertEqual(StarkBarPreferences().presentedLanes(from: lanes), lanes, "padrão: nada muda")

        var preferences = StarkBarPreferences()
        preferences[agent: .jarvis].urgencyEscalation = false
        preferences[agent: .ultron].subagentSatellites = false
        let presented = preferences.presentedLanes(from: lanes)
        XCTAssertEqual(presented[0].state, .waiting)
        XCTAssertEqual(presented[0].urgency, .calm)
        XCTAssertEqual(presented[0].subagentCount, 3)
        XCTAssertEqual(presented[1].urgency, .attention)
        XCTAssertEqual(presented[1].subagentCount, 0)
        XCTAssertEqual(presented[1].state, .waiting)
    }

    func testShowsIdleAgentsKeepsOnlyEnabledAgentsOnTheBar() {
        var preferences = StarkBarPreferences()
        let lanes = [AgentLane(mascot: .jarvis, state: .idle), AgentLane(mascot: .ultron, state: .inactive)]
        XCTAssertTrue(preferences.presentedLanes(from: lanes).allSatisfy { !$0.isVisible }, "padrão: oculta")

        preferences.touchBar.showsIdleAgents = true
        XCTAssertTrue(preferences.presentedLanes(from: lanes).allSatisfy(\.isVisible))
        preferences.setEnabled(.ultron, false)
        XCTAssertEqual(preferences.presentedLanes(from: lanes).filter(\.isVisible).map(\.mascot), [.jarvis])
        XCTAssertFalse(preferences.presentedLanes(from: [AgentLane(mascot: .jarvis, state: .completed)]).first?.presentsWhenIdle ?? true)
    }

    func testGlitchOnFailureIsOnByDefault() throws {
        let (fixture, status, window) = try makeRig()
        fixture.coordinator.apply(event(.promptSubmitted))
        fixture.coordinator.apply(event(.toolFailed))
        XCTAssertEqual(status.hologram(for: .jarvis)?.isGlitching, true)
        _ = window
    }

    func testGlitchOnFailureOffAppliedLiveSuppressesTheGlitch() throws {
        let (fixture, status, window) = try makeRig()
        let coordinator = fixture.coordinator
        coordinator.apply(event(.promptSubmitted))
        var preferences = coordinator.preferences
        preferences[agent: .jarvis].glitchOnFailure = false
        coordinator.apply(preferences: preferences)
        coordinator.apply(event(.toolFailed))
        XCTAssertEqual(status.hologram(for: .jarvis)?.isGlitching, false)
        _ = window
    }

    func testGlitchPreferenceIsPerAgent() throws {
        let (fixture, status, window) = try makeRig { $0[agent: .ultron].glitchOnFailure = false }
        let coordinator = fixture.coordinator
        coordinator.apply(event(.promptSubmitted, source: .claudeCode))
        coordinator.apply(event(.promptSubmitted, source: .cursor))
        coordinator.apply(event(.toolFailed, source: .claudeCode))
        coordinator.apply(event(.toolFailed, source: .cursor))
        XCTAssertEqual(status.hologram(for: .jarvis)?.isGlitching, true)
        XCTAssertEqual(status.hologram(for: .ultron)?.isGlitching, false)
        _ = window
    }

    func testUrgencyEscalationOffKeepsWaitingButAlwaysCalm() throws {
        let (fixture, status, window) = try makeRig()
        let coordinator = fixture.coordinator
        coordinator.apply(event(.permissionRequested, age: 120))
        XCTAssertEqual(status.hologram(for: .jarvis)?.urgency, .urgent)

        var preferences = coordinator.preferences
        preferences[agent: .jarvis].urgencyEscalation = false
        coordinator.apply(preferences: preferences)
        XCTAssertEqual(coordinator.presentedLanes.first { $0.mascot == .jarvis }?.state, .waiting)
        XCTAssertEqual(status.hologram(for: .jarvis)?.urgency, .calm)
        XCTAssertEqual(status.presentedMascots, [.jarvis])

        preferences[agent: .jarvis].urgencyEscalation = true
        coordinator.apply(preferences: preferences)
        XCTAssertEqual(status.hologram(for: .jarvis)?.urgency, .urgent)
        _ = window
    }

    func testUrgencyClockIsNotScheduledWhenNoAgentEscalates() async throws {
        let fixture = try CoordinatorFixture.make(for: self, clock: clock)
        let coordinator = fixture.coordinator
        coordinator.apply(event(.permissionRequested, age: 0))
        let scheduled = await clock.waitForPendingSleeps()
        XCTAssertTrue(scheduled, "o relógio de urgência espera o próximo degrau")

        var preferences = coordinator.preferences
        for mascot in MascotKind.allCases {
            preferences[agent: mascot].urgencyEscalation = false
        }
        coordinator.apply(preferences: preferences)
        let cancelled = await waitUntilOnMain { clock.pendingSleeps == 0 }
        XCTAssertTrue(cancelled, "sem urgência habilitada não há espera agendada")
        XCTAssertTrue(coordinator.presentedLanes.contains { $0.state == .waiting })
    }

    func testSubagentSatellitesFollowThePreferenceLive() throws {
        let (fixture, status, window) = try makeRig()
        let coordinator = fixture.coordinator
        coordinator.apply(event(.promptSubmitted))
        coordinator.apply(event(.subagentStarted, subagent: "a"))
        coordinator.apply(event(.subagentStarted, subagent: "b"))
        XCTAssertEqual(status.hologram(for: .jarvis)?.satelliteCount, 2)

        var preferences = coordinator.preferences
        preferences[agent: .jarvis].subagentSatellites = false
        coordinator.apply(preferences: preferences)
        XCTAssertEqual(status.hologram(for: .jarvis)?.satelliteCount, 0)
        XCTAssertEqual(coordinator.snapshot().lanes.first { $0.mascot == .jarvis }?.subagentCount, 2, "a contagem real continua nas sessões")

        preferences[agent: .jarvis].subagentSatellites = true
        coordinator.apply(preferences: preferences)
        XCTAssertEqual(status.hologram(for: .jarvis)?.satelliteCount, 2)
        _ = window
    }

    func testAppearanceReachesTheBarWhenPreferencesChange() throws {
        let (fixture, status, window) = try makeRig()
        let coordinator = fixture.coordinator
        coordinator.apply(event(.promptSubmitted, source: .claudeCode))
        coordinator.apply(event(.promptSubmitted, source: .cursor))
        XCTAssertEqual(status.hologram(for: .jarvis)?.frame, NSRect(x: 2, y: 0, width: 30, height: 30))

        var preferences = coordinator.preferences
        preferences.appearance.hologramScale = 0.8
        preferences.appearance.glowIntensity = 1.5
        preferences.appearance.agentOrder = [.ultron, .jarvis]
        preferences[agent: .ultron].accentColor = AccentColor(red: 255, green: 64, blue: 129)
        coordinator.apply(preferences: preferences)

        XCTAssertEqual(status.presentedMascots, [.ultron, .jarvis])
        XCTAssertEqual(status.hologram(for: .ultron)?.frame.size, NSSize(width: 24, height: 24))
        XCTAssertEqual(status.hologram(for: .jarvis)?.style.glowIntensity, 1.5)
        XCTAssertEqual(status.hologram(for: .ultron)?.style.accent, AccentColor(red: 255, green: 64, blue: 129))
        XCTAssertNil(status.hologram(for: .jarvis)?.style.accent)

        coordinator.apply(preferences: .hidingIdleAgents)
        XCTAssertEqual(status.presentedMascots, [.jarvis, .ultron])
        XCTAssertEqual(status.hologram(for: .jarvis)?.frame, NSRect(x: 2, y: 0, width: 30, height: 30))
        XCTAssertEqual(status.hologram(for: .ultron)?.style, .standard)
        _ = window
    }

    func testIdleAgentsAreShownAndKeptPresentedByTheGlobalBar() async throws {
        let fixture = try CoordinatorFixture.make(for: self, ephemeralPort: true, clock: clock)
        let coordinator = fixture.coordinator
        let bridge = fixture.bridge
        coordinator.start()
        XCTAssertEqual(bridge.presentCount, 0, "padrão: ocioso mantém a Touch Bar nativa")
        XCTAssertEqual(coordinator.forcePresent(), .noVisibleAgents)

        var preferences = coordinator.preferences
        preferences.touchBar.showsIdleAgents = true
        coordinator.apply(preferences: preferences)
        XCTAssertGreaterThan(bridge.presentCount, 0)
        XCTAssertTrue(bridge.isPresenting)
        XCTAssertTrue(coordinator.presentedLanes.allSatisfy(\.isVisible))
        XCTAssertTrue(coordinator.recoveryWatcher.isRunning)

        coordinator.reassertPresentation()
        XCTAssertGreaterThan(bridge.reassertCount, 0)
        XCTAssertEqual(coordinator.forcePresent(), .presented)
        XCTAssertEqual(bridge.forceCount, 1)

        bridge.lastPresentAt = clock.now
        XCTAssertFalse(coordinator.recoverPresentationIfNeeded())
        clock.advance(by: TouchBarPreferences.Defaults.recoverySeconds)
        let reasserts = bridge.reassertCount
        XCTAssertTrue(coordinator.recoverPresentationIfNeeded())
        XCTAssertEqual(bridge.reassertCount, reasserts + 1)

        preferences.touchBar.showsIdleAgents = false
        coordinator.apply(preferences: preferences)
        let scheduled = await clock.waitForPendingSleeps()
        XCTAssertTrue(scheduled)
        clock.advance(by: 1)
        let gone = await waitUntilOnMain { bridge.dismissCount > 0 }
        XCTAssertTrue(gone, "desligar a opção devolve a Touch Bar nativa")
        XCTAssertFalse(bridge.isPresenting)
    }

    func testIdleBarFollowsAgentsThatAreSwitchedOff() throws {
        var preferences = StarkBarPreferences()
        preferences.touchBar.showsIdleAgents = true
        MascotKind.allCases.forEach { preferences.setEnabled($0, false) }
        let fixture = try CoordinatorFixture.make(for: self, preferences: preferences, ephemeralPort: true, clock: clock)
        fixture.coordinator.start()
        XCTAssertEqual(fixture.bridge.presentCount, 0, "sem agente ligado a barra nativa continua")
        XCTAssertEqual(fixture.coordinator.forcePresent(), .noVisibleAgents)
    }

    func testRecoveryIntervalAndSwitchReactInRealTime() throws {
        let fixture = try CoordinatorFixture.make(for: self, clock: clock)
        let coordinator = fixture.coordinator
        let bridge = fixture.bridge
        coordinator.apply(event(.toolStarted))
        XCTAssertTrue(bridge.isPresenting)
        XCTAssertTrue(coordinator.recoveryWatcher.isRunning)
        XCTAssertEqual(coordinator.recoveryWatcher.interval, 3)

        var preferences = coordinator.preferences
        preferences.touchBar.recoverySeconds = 10
        coordinator.apply(preferences: preferences)
        XCTAssertEqual(coordinator.recoveryWatcher.interval, 10)
        bridge.lastPresentAt = clock.now
        XCTAssertFalse(coordinator.recoverPresentationIfNeeded())
        clock.advance(by: 9.9)
        XCTAssertFalse(coordinator.recoverPresentationIfNeeded())
        clock.advance(by: 0.1)
        XCTAssertTrue(coordinator.recoverPresentationIfNeeded())

        preferences.touchBar.recoveryEnabled = false
        coordinator.apply(preferences: preferences)
        XCTAssertNil(coordinator.recoveryWatcher.interval)
        XCTAssertFalse(coordinator.recoveryWatcher.isRunning, "desligado: nenhum timer periódico")
        bridge.lastPresentAt = clock.now
        clock.advance(by: 600)
        let reasserts = bridge.reassertCount
        XCTAssertFalse(coordinator.recoverPresentationIfNeeded())
        XCTAssertEqual(bridge.reassertCount, reasserts)

        coordinator.reassertPresentation()
        XCTAssertEqual(bridge.reassertCount, reasserts + 1, "a ativação de app continua reapresentando")
        coordinator.apply(event(.toolStarted, age: 0))
        XCTAssertFalse(coordinator.recoveryWatcher.isRunning)

        preferences.touchBar.recoveryEnabled = true
        coordinator.apply(preferences: preferences)
        XCTAssertTrue(coordinator.recoveryWatcher.isRunning, "religar retoma o timer")
        XCTAssertEqual(coordinator.recoveryWatcher.interval, 10)
    }

    func testTapOnAHologramFocusesTheConfiguredApp() throws {
        let (fixture, status, window) = try makeRig()
        let coordinator = fixture.coordinator
        let workspace = fixture.workspace
        workspace.runningResult = .activated
        coordinator.apply(event(.promptSubmitted))
        XCTAssertEqual(status.handleTap(at: NSPoint(x: 17, y: 15)), .jarvis)
        XCTAssertEqual(workspace.totalCalls, 0, "padrão: o toque não faz nada")

        var preferences = coordinator.preferences
        preferences.tap = TapPreferences(launchIfClosed: false)
        for mascot in MascotKind.allCases {
            preferences[agent: mascot].tapAction = .focusApp
            preferences[agent: mascot].focusBundleIdentifier = "com.apple.dt.Xcode"
        }
        coordinator.apply(preferences: preferences)
        XCTAssertEqual(status.handleTap(at: NSPoint(x: 17, y: 15)), .jarvis)
        XCTAssertEqual(workspace.activateCalls, ["com.apple.dt.Xcode"])
        XCTAssertEqual(coordinator.handleTouchBarTap(on: .ultron), .focus(.activated))
        XCTAssertEqual(workspace.activateCalls.count, 2)

        XCTAssertNil(status.handleTap(at: NSPoint(x: 51, y: 15)))
        XCTAssertEqual(workspace.activateCalls.count, 2)
        _ = window
    }

    func testTapLaunchesAClosedAppOnlyWhenAllowed() throws {
        let fixture = try CoordinatorFixture.make(for: self, clock: clock)
        let coordinator = fixture.coordinator
        let workspace = fixture.workspace
        let url = URL(fileURLWithPath: "/Applications/Code.app")
        workspace.installedURLs["com.microsoft.VSCode"] = url
        var preferences = coordinator.preferences
        preferences[agent: .jarvis].tapAction = .focusApp
        preferences[agent: .jarvis].focusBundleIdentifier = "com.microsoft.VSCode"
        preferences.tap.launchIfClosed = false
        coordinator.apply(preferences: preferences)
        XCTAssertEqual(coordinator.handleTouchBarTap(on: .jarvis), .focus(.notRunning))
        XCTAssertTrue(workspace.openedURLs.isEmpty)

        preferences.tap.launchIfClosed = true
        coordinator.apply(preferences: preferences)
        XCTAssertEqual(coordinator.handleTouchBarTap(on: .jarvis), .focus(.launching))
        XCTAssertEqual(workspace.openedURLs, [url])
    }

    func testDisabledAgentDoesNotRespondToTaps() throws {
        let (fixture, status, window) = try makeRig { $0.setEnabled(.ultron, false) }
        fixture.coordinator.apply(event(.promptSubmitted, source: .cursor))
        XCTAssertTrue(status.presentedMascots.isEmpty)
        XCTAssertNil(status.handleTap(at: NSPoint(x: 17, y: 15)))
        _ = window
    }
}
