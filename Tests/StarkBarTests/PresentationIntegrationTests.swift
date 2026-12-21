import AppKit
import XCTest
@testable import StarkBarCore

@MainActor
final class PresentationIntegrationTests: XCTestCase {
    private struct Rig {
        let coordinator: AssistantCoordinator
        let bridge: FakeGlobalBridge
        let workspace: FakeWorkspace
        let clock: TestClock
        let hud: FloatingHUDController
        let menuBar: FakePresentationSurface
    }

    private func makeRig(
        surface: PresentationSurface = .automatico,
        touchBarUsable: Bool,
        configure: (inout StarkBarPreferences) -> Void = { _ in }
    ) throws -> Rig {
        let home = try TempHome.make(for: self)
        let clock = TestClock()
        let bridge = FakeGlobalBridge(clock: clock)
        let workspace = FakeWorkspace()
        let hud = FloatingHUDController(
            environment: PresentationTestEnvironment.hologram(),
            displays: FakeDisplays([FakeDisplays.laptop]),
            notificationCenter: NotificationCenter()
        )
        let menuBar = FakePresentationSurface(.barraDeMenus, staysPresentWhenIdle: true)
        var preferences = presentationPreferences(surface: surface)
        configure(&preferences)
        let coordinator = AssistantCoordinator(
            preferences: preferences,
            globalBridge: bridge,
            hookManagerFactory: { TempHome.makeManager(home: home, port: $0) },
            time: clock.timeSource,
            appFocus: AppFocusService(workspace: workspace),
            surfaceFactories: PresentationSurfaceFactories(makeHUD: { hud }, makeMenuBar: { menuBar }),
            touchBarProbe: { touchBarUsable }
        )
        addTeardownBlock {
            await MainActor.run { coordinator.stop() }
        }
        return Rig(coordinator: coordinator, bridge: bridge, workspace: workspace, clock: clock, hud: hud, menuBar: menuBar)
    }

    private func working(_ rig: Rig, source: AgentSource = .claudeCode) {
        rig.coordinator.apply(EventFactory.make(.toolStarted, at: rig.clock.now, source: source, tool: "Bash"))
    }

    func testAutomaticWithoutATouchBarPresentsOnTheHUDAndLeavesTheGlobalBarAlone() throws {
        try GraphicalSession.require()
        let rig = try makeRig(touchBarUsable: false)
        XCTAssertEqual(rig.coordinator.presentationResolution.active, .hudFlutuante)
        working(rig)
        XCTAssertTrue(rig.hud.isPresented)
        XCTAssertTrue(rig.hud.statusView.visibleMascots.contains(.jarvis))
        XCTAssertEqual(rig.bridge.presentCount, 0)
        XCTAssertFalse(rig.coordinator.recoveryWatcher.isRunning)
    }

    func testAutomaticWithATouchBarKeepsTheExistingGlobalPresentation() throws {
        let rig = try makeRig(touchBarUsable: true)
        XCTAssertEqual(rig.coordinator.presentationResolution.active, .touchBar)
        working(rig)
        XCTAssertEqual(rig.bridge.presentCount, 1)
        XCTAssertTrue(rig.coordinator.recoveryWatcher.isRunning)
        XCTAssertFalse(rig.hud.panel.isVisible)
    }

    func testTouchBarChosenButUnavailableFallsBackToTheHUDAndIsExplainedInTheDiagnostics() throws {
        let rig = try makeRig(surface: .touchBar, touchBarUsable: false)
        let resolution = rig.coordinator.presentationResolution
        XCTAssertEqual(resolution.active, .hudFlutuante)
        XCTAssertEqual(resolution.reason, .touchBarUnavailable)
        let model = DiagnosticsFactory.model { $0.presentation = resolution }
        let row = try XCTUnwrap(model.row(DiagnosticsViewModel.RowID.activeSurface))
        XCTAssertTrue(row.value.contains(Strings.Presentation.Reason.touchBarUnavailable))
        XCTAssertEqual(row.badgeText, Strings.Presentation.Diagnostics.fallbackBadge)
    }

    func testChangingTheSurfacePreferenceMovesThePresentationLive() throws {
        try GraphicalSession.require()
        let rig = try makeRig(surface: .touchBar, touchBarUsable: true)
        working(rig)
        XCTAssertTrue(rig.bridge.isPresenting)

        rig.coordinator.apply(preferences: presentationPreferences(surface: .hudFlutuante))
        XCTAssertFalse(rig.bridge.isPresenting)
        XCTAssertEqual(rig.bridge.dismissCount, 1)
        XCTAssertTrue(rig.hud.isPresented)
        XCTAssertFalse(rig.coordinator.recoveryWatcher.isRunning)

        rig.coordinator.apply(preferences: presentationPreferences(surface: .barraDeMenus))
        XCTAssertFalse(rig.hud.panel.isVisible)
        XCTAssertTrue(rig.menuBar.isPresented)
        XCTAssertEqual(rig.menuBar.receivedLanes.last?.first { $0.mascot == .jarvis }?.state, .working)

        rig.coordinator.apply(preferences: presentationPreferences(surface: .touchBar))
        XCTAssertTrue(rig.bridge.isPresenting)
        XCTAssertFalse(rig.menuBar.isPresented)
    }

    func testLaneUpdatesReachTheMenuBarWhileItIsActive() throws {
        let rig = try makeRig(surface: .barraDeMenus, touchBarUsable: true) { $0.serverPort = 0 }
        rig.coordinator.start()
        XCTAssertTrue(rig.menuBar.isPresented, "a barra de menus aparece mesmo sem agentes ativos")
        working(rig, source: .cursor)
        XCTAssertEqual(rig.menuBar.receivedLanes.last?.first { $0.mascot == .ultron }?.state, .working)
        XCTAssertEqual(rig.bridge.presentCount, 0)
    }

    func testTapOnTheHUDRunsTheSameRunnerAsTheTouchBar() throws {
        try GraphicalSession.require()
        let rig = try makeRig(touchBarUsable: false) { preferences in
            preferences.tap = TapPreferences(launchIfClosed: false)
            preferences[agent: .jarvis].tapAction = .focusApp
            preferences[agent: .jarvis].focusBundleIdentifier = "com.apple.dt.Xcode"
        }
        rig.workspace.runningResult = .activated
        working(rig)
        XCTAssertEqual(rig.hud.statusView.handleTap(at: NSPoint(x: 17, y: 15)), .jarvis)
        XCTAssertEqual(rig.workspace.activateCalls, ["com.apple.dt.Xcode"])
    }

    func testForcePresentOnTheHUDRevealsItAgainAfterTheUserHidIt() throws {
        try GraphicalSession.require()
        let rig = try makeRig(touchBarUsable: false)
        XCTAssertEqual(rig.coordinator.forcePresent(), .noVisibleAgents)
        working(rig)
        rig.coordinator.presentation.toggleUserVisibility()
        XCTAssertFalse(rig.hud.panel.isVisible)
        XCTAssertEqual(rig.coordinator.presentation.isActiveHUDHiddenByUser, true)

        XCTAssertEqual(rig.coordinator.forcePresent(), .presented)
        XCTAssertTrue(rig.hud.panel.isVisible)
        XCTAssertEqual(rig.coordinator.presentation.isActiveHUDHiddenByUser, false)
        XCTAssertEqual(rig.bridge.forceCount, 0)
    }

    func testTouchBarOnlyActionsAreNoOpsWhileAnotherSurfaceIsActive() throws {
        let rig = try makeRig(touchBarUsable: false)
        working(rig)
        XCTAssertFalse(rig.coordinator.recoverPresentationIfNeeded())
        rig.coordinator.reassertPresentation()
        XCTAssertEqual(rig.bridge.reassertCount, 0)
        XCTAssertEqual(rig.bridge.presentCount, 0)
    }

    func testStoppingHidesTheHUD() throws {
        try GraphicalSession.require()
        let rig = try makeRig(touchBarUsable: false)
        working(rig)
        XCTAssertTrue(rig.hud.panel.isVisible)
        rig.coordinator.stop()
        XCTAssertFalse(rig.hud.panel.isVisible)
    }

    func testSurfaceActionsRunThroughTheTapRunnerWithoutChangingTheConfiguredTap() throws {
        let rig = try makeRig(touchBarUsable: false)
        XCTAssertFalse(rig.coordinator.preferences.isMuted(.jarvis))
        XCTAssertEqual(rig.coordinator.handleSurfaceAction(on: .jarvis, action: .toggleMute), .muteToggled(isMuted: true))
        XCTAssertTrue(rig.coordinator.preferences.isMuted(.jarvis))
        XCTAssertEqual(rig.coordinator.preferences[agent: .jarvis].tapAction, TapAction.none)
        XCTAssertEqual(rig.coordinator.handleSurfaceAction(on: .jarvis, action: .togglePause), .pauseToggled(isPaused: true))
        XCTAssertTrue(rig.coordinator.preferences.isPaused(.jarvis))
    }

    func testLegacyCoordinatorWithoutFactoriesStaysOnTheTouchBar() throws {
        let fixture = try CoordinatorFixture.make(for: self, preferences: presentationPreferences(surface: .hudFlutuante))
        XCTAssertEqual(fixture.coordinator.presentationResolution.active, .touchBar)
        fixture.coordinator.apply(EventFactory.make(.toolStarted, at: fixture.clock.now, tool: "Bash"))
        XCTAssertEqual(fixture.bridge.presentCount, 1)
    }
}

@MainActor
final class PresentationDiagnosticsTests: XCTestCase {
    func testActiveSurfaceRowIsOmittedWithoutPresentationInput() {
        XCTAssertNil(DiagnosticsFactory.model().row(DiagnosticsViewModel.RowID.activeSurface))
    }

    func testActiveSurfaceRowShowsSurfaceAndReasonInTheTouchBarCard() throws {
        let resolution = PresentationResolution.resolve(requested: .automatico, touchBarUsable: false)
        let model = DiagnosticsFactory.model { $0.presentation = resolution }
        let row = try XCTUnwrap(model.card(.touchBar)?.rows.last)
        XCTAssertEqual(row.id, DiagnosticsViewModel.RowID.activeSurface)
        XCTAssertEqual(row.label, Strings.Presentation.Diagnostics.activeSurfaceLabel)
        XCTAssertEqual(row.value, "\(Strings.Presentation.floatingHUD) — \(Strings.Presentation.Reason.automaticWithoutTouchBar)")
        XCTAssertEqual(row.status, .ok)
        XCTAssertEqual(model.banner.problemCount, 0)
    }

    func testReportListsRequestedAndActiveSurface() {
        let resolution = PresentationResolution.resolve(requested: .touchBar, touchBarUsable: false)
        let content = DiagnosticsFactory.content { $0.presentation = resolution }
        XCTAssertTrue(content.report.contains("\(Strings.Presentation.Diagnostics.requestedSurfaceLabel): \(Strings.Presentation.touchBar)"))
        XCTAssertTrue(content.report.contains(Strings.Presentation.Diagnostics.activeSurfaceValue(resolution)))
    }

    func testReportOmitsThePresentationSectionWhenUnknown() {
        XCTAssertFalse(DiagnosticsFactory.content().report.contains(Strings.Presentation.Diagnostics.activeSurfaceLabel))
    }
}

@MainActor
final class StatusItemHUDToggleTests: XCTestCase {
    func testHUDToggleIsHiddenUntilTheHUDIsTheActiveSurface() throws {
        var toggles = 0
        let controller = StatusItemController(actions: .init(
            showPreferences: {}, showOnTouchBar: {}, showDiagnostics: {}, runDemo: {}, quit: {},
            toggleHUD: { toggles += 1 }
        ))
        let menu = controller.makeMenu()
        let item = try XCTUnwrap(menu.items.first { $0.title == Strings.Presentation.HUD.hide })
        XCTAssertTrue(item.isHidden)

        controller.update(hudHiddenByUser: false)
        XCTAssertFalse(item.isHidden)
        XCTAssertEqual(item.title, Strings.Presentation.HUD.hide)

        controller.update(hudHiddenByUser: true)
        XCTAssertEqual(item.title, Strings.Presentation.HUD.show)

        let action = try XCTUnwrap(item.action)
        _ = try XCTUnwrap(item.target).perform(action)
        XCTAssertEqual(toggles, 1)

        controller.update(hudHiddenByUser: nil)
        XCTAssertTrue(item.isHidden)
    }
}

@MainActor
final class PlatformServicesTests: XCTestCase {
    func testMacOSImplementationsConformToThePlatformProtocols() {
        let server: LocalEventServing = LocalHTTPServer(port: 0)
        XCTAssertEqual(server.state, .stopped)
        XCTAssertFalse(server.isRunning)
        let opener: ExternalOpening = SystemTapActionSystem()
        let focus: ApplicationFocusing = AppFocusService(workspace: FakeWorkspace())
        _ = (opener, focus)
    }

    func testPreferencesPersistThroughTheStorageProtocolUsingAnEphemeralSuite() {
        let store: PreferencesPersisting = PreferencesStore(defaults: TestDefaults.make(for: self))
        var preferences = StarkBarPreferences()
        preferences.presentation.surface = .barraDeMenus
        preferences.presentation.hudSize = .large
        store.save(preferences)
        XCTAssertEqual(store.load().presentation.surface, .barraDeMenus)
        XCTAssertEqual(store.load().presentation.hudSize, .large)
    }

    func testPlatformServicesBundleCarriesEveryReplaceableService() {
        let services = PlatformServices(
            makeServer: { LocalHTTPServer(port: $0) },
            opener: SystemTapActionSystem(),
            focus: AppFocusService(workspace: FakeWorkspace()),
            preferences: PreferencesStore(defaults: TestDefaults.make(for: self)),
            surfaceFactories: .touchBarOnly,
            probeTouchBar: { false }
        )
        XCTAssertEqual(services.makeServer(0).state, .stopped)
        XCTAssertFalse(services.probeTouchBar())
    }

    func testLiveProbeCachesTheSystemChecksForAShortWindow() {
        final class Counter: @unchecked Sendable {
            var calls = 0
        }
        let counter = Counter()
        var clock = Date(timeIntervalSince1970: 1_000)
        let probe = TouchBarCapability.liveProbe(
            bridge: FakeGlobalBridge(),
            now: { clock },
            hardwarePresent: {
                counter.calls += 1
                return true
            },
            serverRunning: { true }
        )
        XCTAssertTrue(probe())
        XCTAssertTrue(probe())
        XCTAssertEqual(counter.calls, 1)
        clock = clock.addingTimeInterval(TouchBarCapability.cacheLifetime + 1)
        XCTAssertTrue(probe())
        XCTAssertEqual(counter.calls, 2)
    }
}
