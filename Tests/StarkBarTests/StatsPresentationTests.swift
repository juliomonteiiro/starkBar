import AppKit
import XCTest
@testable import StarkBarCore

@MainActor
final class StatsTouchBarItemTests: XCTestCase {
    private func controller() -> TouchBarController {
        TouchBarController(
            accessibilityNotificationCenter: NotificationCenter(),
            environment: PresentationTestEnvironment.hologram(reducesMotion: true)
        )
    }

    private var statusOnly: [NSTouchBarItem.Identifier] {
        [TouchBarController.statusItemIdentifier]
    }

    private var statusAndStats: [NSTouchBarItem.Identifier] {
        [TouchBarController.statusItemIdentifier, TouchBarController.statsItemIdentifier]
    }

    func testIdentifiersAreStableAndTheAgentItemStaysFirst() {
        XCTAssertEqual(TouchBarController.statsItemIdentifier.rawValue, "com.starkbar.app.stats")
        XCTAssertEqual(TouchBarController.statusItemIdentifier.rawValue, "com.starkbar.app.status")
        XCTAssertEqual(TouchBarController.itemIdentifiers(includingStats: true), statusAndStats)
        XCTAssertEqual(TouchBarController.itemIdentifiers(includingStats: false), statusOnly)
    }

    func testTheStatsItemIsAbsentUntilThereIsSomethingToDraw() {
        let controller = controller()
        XCTAssertEqual(controller.touchBar.defaultItemIdentifiers, statusOnly)
        XCTAssertEqual(controller.globalTouchBar.defaultItemIdentifiers, statusOnly)
        XCTAssertFalse(controller.hasStatsItem)

        controller.apply(preferences: StatsFixtures.preferences(StatsFixtures.stats()))
        XCTAssertEqual(controller.touchBar.defaultItemIdentifiers, statusOnly)

        controller.update(metrics: StatsFixtures.calm)
        XCTAssertEqual(controller.touchBar.defaultItemIdentifiers, statusAndStats)
        XCTAssertEqual(controller.globalTouchBar.defaultItemIdentifiers, statusAndStats)
        XCTAssertTrue(controller.hasStatsItem)
    }

    func testTheItemDisappearsWhenStatsAreOffOrNothingIsAvailable() {
        let controller = controller()
        controller.apply(preferences: StatsFixtures.preferences(StatsFixtures.stats()))
        controller.update(metrics: StatsFixtures.calm)
        XCTAssertEqual(controller.touchBar.defaultItemIdentifiers, statusAndStats)

        var off = StatsFixtures.stats()
        off.isEnabled = false
        controller.apply(preferences: StatsFixtures.preferences(off))
        XCTAssertEqual(controller.touchBar.defaultItemIdentifiers, statusOnly)
        XCTAssertEqual(controller.globalTouchBar.defaultItemIdentifiers, statusOnly)

        controller.apply(preferences: StatsFixtures.preferences(StatsFixtures.stats()))
        XCTAssertEqual(controller.touchBar.defaultItemIdentifiers, statusAndStats)

        controller.update(metrics: StatsFixtures.snapshot([.unavailable(.cpu, .sensorMissing), .unavailable(.memory, .sensorMissing)]))
        XCTAssertEqual(controller.touchBar.defaultItemIdentifiers, statusOnly)

        var none = StatsFixtures.stats()
        SystemMetric.allCases.forEach { none.setOn($0, false) }
        controller.update(metrics: StatsFixtures.calm)
        controller.apply(preferences: StatsFixtures.preferences(none))
        XCTAssertEqual(controller.touchBar.defaultItemIdentifiers, statusOnly)
    }

    func testTheAgentItemIsUntouchedByTheStatsItem() throws {
        let controller = controller()
        controller.apply(preferences: StatsFixtures.preferences(StatsFixtures.stats()))
        controller.update(metrics: StatsFixtures.calm)
        let status = try XCTUnwrap(controller.touchBar(controller.touchBar, makeItemForIdentifier: TouchBarController.statusItemIdentifier) as? NSCustomTouchBarItem)
        XCTAssertTrue(status.view is TouchBarStatusView)
        XCTAssertEqual(status.customizationLabel, TouchBarController.customizationLabel)
        XCTAssertNil(controller.touchBar(controller.touchBar, makeItemForIdentifier: NSTouchBarItem.Identifier("com.starkbar.app.other")))
    }

    func testTheStatsItemHostsAStripConfiguredWithTheLatestState() throws {
        let controller = controller()
        var preferences = StatsFixtures.preferences(StatsFixtures.stats(style: .barras))
        preferences.bar.effectsIntensityPercent = 40
        controller.apply(preferences: preferences)
        controller.update(metrics: StatsFixtures.mixed)

        let item = try XCTUnwrap(controller.touchBar(controller.touchBar, makeItemForIdentifier: TouchBarController.statsItemIdentifier) as? NSCustomTouchBarItem)
        let strip = try XCTUnwrap(item.view as? SystemStatsStripView)
        XCTAssertEqual(item.customizationLabel, Strings.Stats.Strip.customizationLabel)
        XCTAssertEqual(strip.currentStats.style, .barras)
        XCTAssertEqual(strip.effectsIntensity, 0.4, accuracy: 0.0001)
        XCTAssertEqual(strip.displayedMetrics, [.cpu, .memory, .gpu, .storage, .temperature])
        XCTAssertEqual(strip.maximumWidth, StatsStripLayout.Budget.touchBarMaximumWidth)
        XCTAssertNotNil(strip.barLayer(for: .cpu))
        XCTAssertTrue(controller.statsViews.contains { $0 === strip })

        let global = try XCTUnwrap(controller.touchBar(controller.globalTouchBar, makeItemForIdentifier: TouchBarController.statsItemIdentifier) as? NSCustomTouchBarItem)
        XCTAssertFalse(global.view === item.view)
        XCTAssertEqual(controller.statsViews.count, 2)
    }

    func testExistingStripsFollowPreferencesSnapshotsAndMotion() throws {
        let center = NotificationCenter()
        let motion = FakeMotionPreference(reducesMotion: false)
        let environment = HologramEnvironment(
            motion: motion, windowNotifications: NotificationCenter(), workspaceNotifications: NotificationCenter(), isWindowVisible: { _ in true }
        )
        let controller = TouchBarController(accessibilityNotificationCenter: center, environment: environment)
        let item = try XCTUnwrap(controller.touchBar(controller.touchBar, makeItemForIdentifier: TouchBarController.statsItemIdentifier) as? NSCustomTouchBarItem)
        let strip = try XCTUnwrap(item.view as? SystemStatsStripView)
        XCTAssertTrue(strip.isEmpty)

        controller.apply(preferences: StatsFixtures.preferences(StatsFixtures.stats()))
        controller.update(metrics: StatsFixtures.calm)
        XCTAssertEqual(strip.displayedMetrics.count, 5)

        var changed = StatsFixtures.preferences(StatsFixtures.stats(style: .barras))
        changed.bar.effectsIntensityPercent = 0
        controller.apply(preferences: changed)
        XCTAssertEqual(strip.currentStats.style, .barras)
        XCTAssertEqual(strip.effectsIntensity, 0)
        controller.refreshMotion()
    }

    func testStripsAreHeldWeaklyByTheController() throws {
        let controller = controller()
        autoreleasepool {
            _ = controller.touchBar(controller.touchBar, makeItemForIdentifier: TouchBarController.statsItemIdentifier)
        }
        XCTAssertTrue(controller.statsViews.isEmpty)
    }

    func testTheCustomizationLabelOfTheAgentItemStillFollowsTheNames() throws {
        let controller = controller()
        var preferences = StarkBarPreferences()
        preferences[agent: .jarvis].displayName = "Claude"
        controller.apply(preferences: preferences)
        let status = try XCTUnwrap(controller.touchBar(controller.touchBar, makeItemForIdentifier: TouchBarController.statusItemIdentifier) as? NSCustomTouchBarItem)
        XCTAssertTrue(status.customizationLabel.hasPrefix("Claude"))
    }

    func testFiveAgentsPlusTheStripFitTheUsefulBarOnBothStyles() throws {
        let controller = controller()
        for style in StatsStyle.allCases {
            controller.apply(preferences: StatsFixtures.preferences(StatsFixtures.stats(style: style, everything: true)))
            controller.update(metrics: StatsFixtures.everything)
            let item = try XCTUnwrap(controller.touchBar(controller.touchBar, makeItemForIdentifier: TouchBarController.statsItemIdentifier) as? NSCustomTouchBarItem)
            let strip = try XCTUnwrap(item.view as? SystemStatsStripView)
            let agents = TouchBarStatusView.preferredSize.width
            XCTAssertLessThanOrEqual(agents + StatsStripLayout.Budget.touchBarItemSpacing + strip.intrinsicContentSize.width, StatsStripLayout.Budget.touchBarUsableWidth)
        }
    }
}

@MainActor
final class StatsHUDTests: XCTestCase {
    private var displays = FakeDisplays([FakeDisplays.laptop])
    private let working = [AgentLane(mascot: .jarvis, state: .working), AgentLane(mascot: .ultron, state: .thinking)]

    private func makeHUD() -> FloatingHUDController {
        FloatingHUDController(
            environment: PresentationTestEnvironment.hologram(),
            displays: displays,
            notificationCenter: NotificationCenter()
        )
    }

    private func preferences(size: HUDSize = .medium, stats: StatsPreferences = StatsFixtures.stats()) -> StarkBarPreferences {
        var value = presentationPreferences(surface: .hudFlutuante, size: size)
        value.stats = stats
        return value
    }

    func testTheHUDHostsTheStripBelowTheHolograms() {
        let hud = makeHUD()
        XCTAssertTrue(hud.panel.contentView?.allDescendants.contains(hud.statsView) == true)
        XCTAssertTrue(hud.statsView.superview === hud.statusView.superview)
        XCTAssertEqual(hud.statsView.maximumWidth, StatsStripLayout.Budget.hudMaximumWidth)

        hud.apply(preferences: preferences())
        hud.update(lanes: working)
        hud.update(metrics: StatsFixtures.calm)
        XCTAssertFalse(hud.statsView.isHidden)
        XCTAssertEqual(hud.statsView.displayedMetrics.count, 5)
        XCTAssertLessThanOrEqual(hud.statsView.frame.maxY, hud.statusView.frame.minY)
        XCTAssertEqual(hud.statsView.frame.minY, 0)
    }

    func testThePanelGrowsOnlyWhileThereAreMetricsToShow() {
        let hud = makeHUD()
        hud.apply(preferences: preferences())
        hud.update(lanes: working)
        let without = hud.panelFrame.size
        XCTAssertTrue(hud.statsView.isHidden)
        XCTAssertEqual(without, HUDLayout.panelSize(content: hud.statusView.intrinsicContentSize, zoom: hud.zoom))

        hud.update(metrics: StatsFixtures.calm)
        let with = hud.panelFrame.size
        XCTAssertGreaterThan(with.height, without.height)
        XCTAssertGreaterThanOrEqual(with.width, without.width)
        let content = NSSize(
            width: max(hud.statusView.intrinsicContentSize.width, hud.statsView.intrinsicContentSize.width),
            height: hud.statusView.intrinsicContentSize.height + 4 + hud.statsView.intrinsicContentSize.height
        )
        XCTAssertEqual(with, HUDLayout.panelSize(content: content, zoom: hud.zoom))
        XCTAssertLessThanOrEqual(hud.statsView.intrinsicContentSize.width, StatsStripLayout.Budget.hudMaximumWidth)

        var off = StatsFixtures.stats()
        off.isEnabled = false
        hud.apply(preferences: preferences(stats: off))
        XCTAssertEqual(hud.panelFrame.size, without)
        XCTAssertTrue(hud.statsView.isHidden)
    }

    func testTheSizePreferenceScalesTheStripAndKeepsTheZoomHostCoordinates() {
        let hud = makeHUD()
        hud.update(lanes: working)
        hud.update(metrics: StatsFixtures.calm)
        var heights: [HUDSize: CGFloat] = [:]
        for size in HUDSize.allCases {
            hud.apply(preferences: preferences(size: size))
            XCTAssertEqual(hud.statsView.contentsZoom, hud.zoom, accuracy: 0.0001)
            let host = hud.statsView.superview as? HUDZoomHostView
            XCTAssertEqual(host?.frame.width, (host?.contentSize.width ?? 0) * hud.zoom)
            heights[size] = hud.panelFrame.height
            XCTAssertTrue(FakeDisplays.laptop.visibleFrame.contains(hud.panelFrame))
        }
        XCTAssertLessThan(heights[.small] ?? 0, heights[.medium] ?? 0)
        XCTAssertLessThan(heights[.medium] ?? 0, heights[.large] ?? 0)
    }

    func testPlacementStillFollowsThePositionPreference() {
        let hud = makeHUD()
        hud.update(lanes: working)
        hud.update(metrics: StatsFixtures.calm)
        for position in HUDPosition.allCases {
            var value = preferences()
            value.presentation.hudPosition = position
            hud.apply(preferences: value)
            XCTAssertEqual(hud.panelFrame.origin, HUDLayout.origin(for: position, panelSize: hud.panelFrame.size, in: FakeDisplays.laptop.visibleFrame), "\(position)")
        }
    }

    func testTapsOnTheHologramsStillWorkWithTheStripPresent() {
        let hud = makeHUD()
        hud.apply(preferences: preferences())
        hud.update(lanes: working)
        hud.update(metrics: StatsFixtures.calm)
        var taps: [MascotKind] = []
        hud.onTap = { taps.append($0) }
        let slot = hud.statusView.currentSlotLayout
        let point = NSPoint(x: slot.originX(at: 0) + slot.side / 2, y: 15)
        XCTAssertEqual(hud.statusView.handleTap(at: point), .jarvis)
        XCTAssertEqual(taps, [.jarvis])
        XCTAssertTrue(hud.statusView.acceptsMouseTaps)
        XCTAssertTrue(hud.panel.isMovableByWindowBackground)
    }

    func testVisibilityIsReportedWhenThePanelIsShownHiddenOrDismissedByTheUser() {
        let hud = makeHUD()
        var changes: [Bool] = []
        hud.onStatsVisibilityChange = { changes.append($0) }
        XCTAssertEqual(hud.statsSurfaceID, "hud")
        hud.show()
        hud.show()
        hud.isHiddenByUser = true
        hud.isHiddenByUser = false
        hud.hide()
        XCTAssertEqual(changes, [true, false, true, false])
    }

    func testReducedMotionAndIntensityReachTheStrip() {
        let hud = makeHUD()
        var value = preferences()
        value.bar.effectsIntensityPercent = 25
        hud.apply(preferences: value)
        XCTAssertEqual(hud.statsView.effectsIntensity, 0.25, accuracy: 0.0001)
        hud.refreshMotion()
    }
}

@MainActor
final class StatsMenuBarTests: XCTestCase {
    private func makePresenter(stats: StatsPreferences = StatsFixtures.stats()) -> MenuBarPresenter {
        let presenter = MenuBarPresenter()
        presenter.apply(preferences: StatsFixtures.preferences(stats))
        return presenter
    }

    func testTheStatsSubmenuHasOneRowPerAvailableMetric() throws {
        let presenter = makePresenter()
        presenter.update(metrics: StatsFixtures.calm)
        let menu = presenter.makeMenu(for: presenter.model)
        let item = try XCTUnwrap(menu.items.first { $0.title == Strings.Stats.Strip.menuTitle })
        XCTAssertFalse(item.isHidden)
        let submenu = try XCTUnwrap(item.submenu)
        XCTAssertEqual(submenu.items.map(\.title), [
            "CPU: 23%", "Memória RAM: 61%", "GPU: 18%", "Armazenamento: 54%", "Temperatura: 52°C"
        ])
        XCTAssertTrue(submenu.items.allSatisfy { !$0.isEnabled })
        XCTAssertEqual(menu.items.last?.title, Strings.Presentation.MenuBar.openDiagnostics)
    }

    func testUnavailableOrDisabledMetricsGetNoRowAndNothingAvailableHidesTheItem() throws {
        var stats = StatsFixtures.stats()
        stats.setOn(.gpu, false)
        let presenter = makePresenter(stats: stats)
        presenter.update(metrics: StatsFixtures.snapshot([.percent(.cpu, fraction: 0.5), .unavailable(.memory, .sensorMissing), .percent(.gpu, fraction: 0.4)]))
        let menu = presenter.makeMenu(for: presenter.model)
        let item = try XCTUnwrap(menu.items.first { $0.title == Strings.Stats.Strip.menuTitle })
        XCTAssertEqual(item.submenu?.items.map(\.title), ["CPU: 50%"])

        presenter.update(metrics: .empty(at: Date()))
        XCTAssertTrue(item.isHidden)
        XCTAssertTrue(presenter.statsMenuTitles.isEmpty)
    }

    func testTicksUpdateRowsInPlaceWithoutRecreatingMenuItems() throws {
        let presenter = makePresenter()
        presenter.update(metrics: StatsFixtures.calm)
        let menu = presenter.makeMenu(for: presenter.model)
        let parent = try XCTUnwrap(presenter.statsMenuItem)
        let submenu = try XCTUnwrap(parent.submenu)
        let rows = submenu.items
        let count = menu.items.count
        XCTAssertEqual(rows.count, 5)

        for step in 0..<25 {
            presenter.update(metrics: StatsFixtures.calm.replacing(.percent(.cpu, fraction: Double(step) / 100)))
            XCTAssertTrue(presenter.statsMenuItem === parent)
            XCTAssertTrue(parent.submenu === submenu)
            XCTAssertEqual(menu.items.count, count)
        }
        XCTAssertTrue(submenu.items.elementsEqual(rows, by: ===))
        XCTAssertEqual(submenu.items.first?.title, "CPU: 24%")
        XCTAssertEqual(submenu.items.dropFirst().first?.title, "Memória RAM: 61%")
    }

    func testRowsFollowTheTemperatureUnitAndTheMetricOrder() throws {
        var stats = StatsFixtures.stats()
        stats.temperatureUnit = .fahrenheit
        stats.moveMetric(at: 4, by: -4)
        let presenter = makePresenter(stats: stats)
        presenter.update(metrics: StatsFixtures.calm)
        XCTAssertEqual(presenter.statsMenuTitles.first, "Temperatura: 126°F")
        XCTAssertEqual(presenter.statsMenuTitles.count, 5)
    }

    func testNetworkAndFanRowsUseTheirOwnFormats() throws {
        let presenter = makePresenter(stats: StatsFixtures.stats(everything: true))
        presenter.update(metrics: StatsFixtures.everything)
        XCTAssertTrue(presenter.statsMenuTitles.contains("Rede: ↓ 1,2 MB/s  ↑ 312 KB/s"))
        XCTAssertTrue(presenter.statsMenuTitles.contains("Ventoinha: 2450 RPM"))
        XCTAssertEqual(presenter.statsMenuTitles.count, 8)
    }

    func testOpeningAndClosingTheMenuReportsVisibility() throws {
        let presenter = makePresenter()
        var changes: [Bool] = []
        presenter.onStatsVisibilityChange = { changes.append($0) }
        let menu = presenter.makeMenu(for: presenter.model)
        XCTAssertTrue(menu.delegate === presenter)
        XCTAssertEqual(presenter.statsSurfaceID, "menuBar")

        presenter.update(metrics: StatsFixtures.calm)
        menu.delegate?.menuWillOpen?(menu)
        XCTAssertTrue(presenter.isMenuOpen)
        menu.delegate?.menuDidClose?(menu)
        XCTAssertFalse(presenter.isMenuOpen)
        XCTAssertEqual(changes, [true, false])
    }

    func testRebuildingTheMenuKeepsASingleSubmenuOwner() throws {
        let presenter = makePresenter()
        presenter.update(metrics: StatsFixtures.calm)
        _ = presenter.makeMenu(for: presenter.model)
        let second = presenter.makeMenu(for: presenter.model)
        let item = try XCTUnwrap(second.items.first { $0.title == Strings.Stats.Strip.menuTitle })
        XCTAssertEqual(item.submenu?.items.count, 5)
        XCTAssertTrue(presenter.statsMenuItem === item)
    }
}

@MainActor
final class StatsCoordinatorWiringTests: XCTestCase {
    private func makeRig(
        preferences: StarkBarPreferences = StatsFixtures.preferences(StatsFixtures.stats()),
        provider: FakeSystemMetricsProvider = FakeSystemMetricsProvider()
    ) throws -> (coordinator: AssistantCoordinator, provider: FakeSystemMetricsProvider, bridge: FakeGlobalBridge, clock: TestClock) {
        let clock = TestClock()
        let bridge = FakeGlobalBridge(clock: clock)
        let fixture = try CoordinatorFixture.make(for: self, preferences: preferences, ephemeralPort: true, clock: clock, bridge: bridge, metrics: provider)
        return (fixture.coordinator, provider, bridge, clock)
    }

    private func work(_ rig: (coordinator: AssistantCoordinator, provider: FakeSystemMetricsProvider, bridge: FakeGlobalBridge, clock: TestClock)) {
        rig.coordinator.apply(EventFactory.make(.toolStarted, at: rig.clock.now, source: .claudeCode, tool: "Bash"))
    }

    func testTheCoordinatorPushesPreferencesToTheProviderOnCreationAndOnChange() throws {
        let rig = try makeRig()
        XCTAssertEqual(rig.provider.appliedStats.last, StatsFixtures.stats())
        let count = rig.provider.appliedStats.count

        var updated = rig.coordinator.preferences
        updated.touchBar.recoverySeconds = updated.touchBar.recoverySeconds
        rig.coordinator.apply(preferences: updated)
        XCTAssertEqual(rig.provider.appliedStats.count, count)

        updated.stats.refreshSeconds = .fiveSeconds
        updated.stats.style = .barras
        rig.coordinator.apply(preferences: updated)
        XCTAssertEqual(rig.provider.appliedStats.count, count + 1)
        XCTAssertEqual(rig.provider.appliedStats.last?.style, .barras)
    }

    func testTheTouchBarSurfaceReportsVisibilityToTheProvider() throws {
        let rig = try makeRig()
        XCTAssertTrue(rig.provider.visibleSurfaces.isEmpty)
        work(rig)
        XCTAssertEqual(rig.provider.visibleSurfaces, ["touchBar"])
        rig.coordinator.presentation.dismiss()
        XCTAssertTrue(rig.provider.visibleSurfaces.isEmpty)
        XCTAssertEqual(rig.provider.visibilityChanges.map(\.surface), ["touchBar", "touchBar"])
    }

    func testSnapshotsReachTheTouchBarItemAndTheObserver() throws {
        let rig = try makeRig()
        var observed: [MetricsSnapshot] = []
        rig.coordinator.onMetricsSnapshot = { observed.append($0) }
        XCTAssertFalse(rig.coordinator.touchBarController.hasStatsItem)

        rig.provider.emit(StatsFixtures.calm)
        XCTAssertEqual(observed, [StatsFixtures.calm])
        XCTAssertTrue(rig.coordinator.touchBarController.hasStatsItem)
        XCTAssertEqual(rig.coordinator.publicTouchBar.defaultItemIdentifiers, [TouchBarController.statusItemIdentifier, TouchBarController.statsItemIdentifier])
        XCTAssertEqual(rig.coordinator.metricsSnapshot, StatsFixtures.calm)
        XCTAssertEqual(rig.coordinator.presentation.metrics, StatsFixtures.calm)
    }

    func testTheLatestSnapshotIsDeliveredToItemsCreatedLater() throws {
        let rig = try makeRig(provider: FakeSystemMetricsProvider(snapshot: StatsFixtures.calm))
        let controller = rig.coordinator.touchBarController
        let item = try XCTUnwrap(controller.touchBar(controller.touchBar, makeItemForIdentifier: TouchBarController.statsItemIdentifier) as? NSCustomTouchBarItem)
        XCTAssertEqual((item.view as? SystemStatsStripView)?.displayedMetrics.count, 5)
        XCTAssertTrue(controller.hasStatsItem)
    }

    func testPreviewSurfaceVisibilityIsForwardedWithAStableIdentifier() throws {
        let rig = try makeRig()
        rig.coordinator.setMetricsVisible(true, forSurface: StatsSurfaceID.preferencesPreview)
        XCTAssertEqual(rig.provider.visibleSurfaces, ["preferencesPreview"])
        XCTAssertEqual(StatsSurfaceID.all, ["touchBar", "hud", "menuBar", "preferencesPreview"])
    }

    func testStopClearsVisibilityAndDetachesTheCallback() throws {
        let rig = try makeRig()
        work(rig)
        rig.coordinator.setMetricsVisible(true, forSurface: StatsSurfaceID.preferencesPreview)
        XCTAssertFalse(rig.provider.visibleSurfaces.isEmpty)
        rig.coordinator.stop()
        XCTAssertTrue(rig.provider.visibleSurfaces.isEmpty)
        XCTAssertNil(rig.provider.onSnapshot)
    }

    func testTheProviderDoesNotRetainTheCoordinator() throws {
        let provider = FakeSystemMetricsProvider()
        weak var weakCoordinator: AssistantCoordinator?
        try autoreleasepool {
            let home = try TempHome.make(for: self)
            var preferences = StatsFixtures.preferences(StatsFixtures.stats())
            preferences.serverPort = 0
            var coordinator: AssistantCoordinator? = AssistantCoordinator(
                preferences: preferences,
                globalBridge: FakeGlobalBridge(),
                hookManagerFactory: { TempHome.makeManager(home: home, port: $0) },
                metrics: provider
            )
            weakCoordinator = coordinator
            coordinator?.stop()
            coordinator = nil
        }
        XCTAssertNil(weakCoordinator)
        provider.emit(StatsFixtures.calm)
    }

    func testTheDefaultProviderIsInertSoTestsNeverTouchRealSensors() throws {
        let fixture = try CoordinatorFixture.make(for: self, ephemeralPort: true)
        XCTAssertTrue(fixture.coordinator.metrics is IdleMetricsProvider)
        fixture.coordinator.apply(EventFactory.make(.toolStarted, at: fixture.clock.now, source: .claudeCode, tool: "Bash"))
        XCTAssertTrue(fixture.coordinator.metricsSnapshot.availableReadings.isEmpty)
    }

    func testTheHUDSurfaceReportsItsOwnIdentifierAndReceivesSnapshots() throws {
        let clock = TestClock()
        let home = try TempHome.make(for: self)
        let provider = FakeSystemMetricsProvider()
        let hud = FloatingHUDController(
            environment: PresentationTestEnvironment.hologram(),
            displays: FakeDisplays([FakeDisplays.laptop]),
            notificationCenter: NotificationCenter()
        )
        var preferences = presentationPreferences(surface: .hudFlutuante)
        preferences.stats = StatsFixtures.stats()
        preferences.serverPort = 0
        let coordinator = AssistantCoordinator(
            preferences: preferences,
            globalBridge: FakeGlobalBridge(clock: clock),
            hookManagerFactory: { TempHome.makeManager(home: home, port: $0) },
            time: clock.timeSource,
            surfaceFactories: PresentationSurfaceFactories(makeHUD: { hud }, makeMenuBar: nil),
            touchBarProbe: { false },
            metrics: provider
        )
        addTeardownBlock {
            await MainActor.run { coordinator.stop() }
        }
        coordinator.apply(EventFactory.make(.toolStarted, at: clock.now, source: .claudeCode, tool: "Bash"))
        XCTAssertEqual(provider.visibleSurfaces, ["hud"])
        provider.emit(StatsFixtures.calm)
        XCTAssertEqual(hud.statsView.displayedMetrics.count, 5)

        coordinator.presentation.dismiss()
        XCTAssertTrue(provider.visibleSurfaces.isEmpty)
    }
}
