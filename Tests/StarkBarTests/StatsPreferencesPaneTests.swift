import AppKit
import XCTest
@testable import StarkBarCore

@MainActor
final class StatsPreferencesPaneTests: XCTestCase {
    private var retainedWindows: [PreferencesWindowController] = []

    override func setUpWithError() throws {
        try GraphicalSession.require()
    }

    override func tearDown() async throws {
        await MainActor.run { retainedWindows.removeAll() }
    }

    private func makeWindow(
        _ delegate: PreferencesTestDelegate,
        initialPane: PreferencesPane = .assistants
    ) -> PreferencesWindowController {
        let controller = PreferencesWindowController(host: delegate, loginItem: FakeLoginItem(), initialPane: initialPane)
        PreferencesPane.allCases.forEach { _ = controller.controller(for: $0)?.view }
        retainedWindows.append(controller)
        return controller
    }

    private func statsPane(_ window: PreferencesWindowController) throws -> StatsPreferencesViewController {
        try XCTUnwrap(window.controller(for: .stats) as? StatsPreferencesViewController)
    }

    private func send(_ control: NSControl) {
        control.sendAction(control.action, to: control.target)
    }

    private func toggle(_ control: NSSwitch, to state: NSControl.StateValue) {
        control.state = state
        send(control)
    }

    private func edit(_ field: NSTextField, _ text: String) {
        field.stringValue = text
        send(field)
    }

    private func pick(_ popUp: NSPopUpButton, _ index: Int) {
        popUp.selectItem(at: index)
        send(popUp)
    }

    private func customizedStats() -> StatsPreferences {
        var stats = StatsPreferences()
        stats.style = .barras
        stats.refreshSeconds = .fiveSeconds
        stats.temperatureUnit = .fahrenheit
        stats.showsLabels = false
        stats.setOn(.network, true)
        stats.moveMetric(at: 0, by: 1)
        stats.setThresholds(MetricThresholds(attention: 50, critical: 80), for: .cpu)
        return stats
    }

    func testPaneIsPartOfTheCatalogWithTitleSubtitleAndSymbol() {
        XCTAssertTrue(PreferencesPane.allCases.contains(.stats))
        XCTAssertEqual(PreferencesPane.stats.title, Strings.Panes.stats)
        XCTAssertEqual(PreferencesPane.stats.subtitle, Strings.Panes.statsSubtitle)
        XCTAssertTrue(PreferencesPane.stats.canRestore)
        XCTAssertTrue(PreferencesPane.stats.symbolNames.contains { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil })
        XCTAssertEqual(Strings.Panes.restoreConfirmMessage(for: .stats), Strings.Panes.statsRestoreMessage)
    }

    func testRestoreResetsOnlyTheStatsSection() {
        var preferences = StarkBarPreferences()
        preferences.stats = customizedStats()
        preferences.bar.limit = 2
        preferences.appearance.hologramScale = 0.7
        PreferencesPane.stats.restore(&preferences)
        XCTAssertEqual(preferences.stats, StatsPreferences())
        XCTAssertEqual(preferences.bar.limit, 2)
        XCTAssertEqual(preferences.appearance.hologramScale, 0.7)
        XCTAssertTrue(PreferencesPane.stats.isAtDefaults(preferences))
    }

    func testOtherPanesRestoreLeavesStatsAlone() {
        var preferences = StarkBarPreferences()
        preferences.stats = customizedStats()
        for pane in PreferencesPane.allCases where pane != .stats && pane.canRestore {
            pane.restore(&preferences)
            XCTAssertEqual(preferences.stats, customizedStats(), "\(pane)")
        }
    }

    func testRestoreButtonFollowsTheDefaultsAndRestoresThroughTheConfirmation() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate)
        let pane = try statsPane(window)
        XCTAssertEqual(pane.restoreButton?.isEnabled, false)

        delegate.currentPreferences.stats = customizedStats()
        pane.reloadContent()
        XCTAssertEqual(pane.restoreButton?.isEnabled, true)

        delegate.confirmationAnswer = false
        try XCTUnwrap(pane.restoreButton).performClick(nil)
        XCTAssertEqual(delegate.currentPreferences.stats, customizedStats())

        delegate.confirmationAnswer = true
        try XCTUnwrap(pane.restoreButton).performClick(nil)
        XCTAssertEqual(delegate.currentPreferences.stats, StatsPreferences())
        XCTAssertEqual(delegate.confirmationTitles.last, Strings.Panes.restoreConfirmTitle)
        XCTAssertEqual(pane.restoreButton?.isEnabled, false)
    }

    func testControlsReflectTheStoredPreferences() throws {
        let delegate = PreferencesTestDelegate()
        delegate.currentPreferences.stats = customizedStats()
        let pane = try statsPane(makeWindow(delegate))
        pane.reloadContent()
        XCTAssertEqual(pane.switchForTesting("master")?.state, .on)
        XCTAssertEqual(pane.popUpForTesting("style")?.indexOfSelectedItem, StatsStyle.allCases.firstIndex(of: .barras))
        XCTAssertEqual(pane.popUpForTesting("interval")?.indexOfSelectedItem, StatsRefreshInterval.allCases.firstIndex(of: .fiveSeconds))
        XCTAssertEqual(pane.popUpForTesting("temperature")?.indexOfSelectedItem, TemperatureUnit.allCases.firstIndex(of: .fahrenheit))
        XCTAssertEqual(pane.switchForTesting("labels")?.state, .off)
        XCTAssertEqual(pane.switchForTesting("compact")?.state, .on)
        XCTAssertEqual(pane.metricToggleForTesting(at: 0)?.state, .on)
        XCTAssertEqual(pane.metricRowForTesting(at: 0)?.title, SystemMetric.memory.displayName)
        XCTAssertEqual(pane.thresholdFieldForTesting(.cpu, .attention)?.stringValue, Strings.number(50))
        XCTAssertEqual(pane.thresholdFieldForTesting(.cpu, .critical)?.stringValue, Strings.number(80))
    }

    func testMasterSwitchCommitsAndShowsAHelpfulWarningWhileOff() throws {
        let delegate = PreferencesTestDelegate()
        let pane = try statsPane(makeWindow(delegate))
        let surfaces = try XCTUnwrap(pane.surfacesRowForTesting)
        XCTAssertNotEqual(surfaces.detailText, Strings.Stats.Pane.warningDisabled)

        toggle(try XCTUnwrap(pane.switchForTesting("master")), to: .off)
        XCTAssertFalse(delegate.currentPreferences.stats.isEnabled)
        XCTAssertEqual(surfaces.detailText, Strings.Stats.Pane.warningDisabled)
        XCTAssertEqual(pane.previewForTesting.state, .disabled)
        XCTAssertEqual(pane.previewForTesting.message, Strings.Stats.Pane.previewDisabled)
        XCTAssertEqual(pane.metricToggleForTesting(at: 0)?.isEnabled, false)

        toggle(try XCTUnwrap(pane.switchForTesting("master")), to: .on)
        XCTAssertTrue(delegate.currentPreferences.stats.isEnabled)
        XCTAssertNotEqual(surfaces.detailText, Strings.Stats.Pane.warningDisabled)
        XCTAssertEqual(pane.metricToggleForTesting(at: 0)?.isEnabled, true)
    }

    func testWarnsWhenNoMetricIsOn() throws {
        let delegate = PreferencesTestDelegate()
        for metric in SystemMetric.allCases {
            delegate.currentPreferences.stats.setOn(metric, false)
        }
        let pane = try statsPane(makeWindow(delegate))
        pane.reloadContent()
        XCTAssertEqual(pane.surfacesRowForTesting?.detailText, Strings.Stats.Pane.warningNoMetrics)
        XCTAssertEqual(pane.previewForTesting.state, .noMetrics)
    }

    func testMetricCheckboxesCommitAndOrderButtonsReorder() throws {
        let delegate = PreferencesTestDelegate()
        let pane = try statsPane(makeWindow(delegate))
        let networkIndex = try XCTUnwrap(delegate.currentPreferences.stats.metrics.firstIndex { $0.metric == .network })
        let checkbox = try XCTUnwrap(pane.metricToggleForTesting(at: networkIndex))
        XCTAssertEqual(checkbox.state, .off)
        checkbox.state = .on
        send(checkbox)
        XCTAssertTrue(delegate.currentPreferences.stats.isOn(.network))

        XCTAssertEqual(pane.orderButtons(at: 0)?.up.isEnabled, false)
        XCTAssertEqual(pane.orderButtons(at: SystemMetric.allCases.count - 1)?.down.isEnabled, false)
        send(try XCTUnwrap(pane.orderButtons(at: 0)?.down))
        XCTAssertEqual(delegate.currentPreferences.stats.metrics.prefix(2).map(\.metric), [.memory, .cpu])
        XCTAssertEqual(pane.metricRowForTesting(at: 0)?.title, SystemMetric.memory.displayName)
        XCTAssertEqual(pane.orderButtons(at: 0)?.up.isEnabled, false)
        XCTAssertEqual(pane.orderButtons(at: 1)?.up.isEnabled, true)

        send(try XCTUnwrap(pane.orderButtons(at: 1)?.up))
        XCTAssertEqual(delegate.currentPreferences.stats.metrics.prefix(2).map(\.metric), [.cpu, .memory])

        pane.moveMetric(at: 0, by: -1)
        XCTAssertEqual(delegate.currentPreferences.stats.metrics.first?.metric, .cpu)
        XCTAssertEqual(Set(delegate.currentPreferences.stats.metrics.map(\.metric)), Set(SystemMetric.allCases))
    }

    func testStyleIntervalUnitLabelsAndCompactControlsCommit() throws {
        let delegate = PreferencesTestDelegate()
        let pane = try statsPane(makeWindow(delegate))
        pick(try XCTUnwrap(pane.popUpForTesting("style")), 1)
        XCTAssertEqual(delegate.currentPreferences.stats.style, .barras)
        pick(try XCTUnwrap(pane.popUpForTesting("interval")), StatsRefreshInterval.allCases.firstIndex(of: .oneSecond) ?? 0)
        XCTAssertEqual(delegate.currentPreferences.stats.refreshSeconds, .oneSecond)
        pick(try XCTUnwrap(pane.popUpForTesting("interval")), StatsRefreshInterval.allCases.firstIndex(of: .fiveSeconds) ?? 0)
        XCTAssertEqual(delegate.currentPreferences.stats.refreshSeconds, .fiveSeconds)
        pick(try XCTUnwrap(pane.popUpForTesting("temperature")), 1)
        XCTAssertEqual(delegate.currentPreferences.stats.temperatureUnit, .fahrenheit)
        toggle(try XCTUnwrap(pane.switchForTesting("labels")), to: .off)
        XCTAssertFalse(delegate.currentPreferences.stats.showsLabels)
        toggle(try XCTUnwrap(pane.switchForTesting("compact")), to: .off)
        XCTAssertFalse(delegate.currentPreferences.stats.compactAutomatically)
        XCTAssertEqual(pane.popUpForTesting("interval")?.itemTitles, ["1 s", "2 s", "5 s"])
        XCTAssertEqual(delegate.saved.count, 6)
    }

    func testThresholdFieldsAreSavedAndSanitized() throws {
        let delegate = PreferencesTestDelegate()
        let pane = try statsPane(makeWindow(delegate))
        let attention = try XCTUnwrap(pane.thresholdFieldForTesting(.cpu, .attention))
        let critical = try XCTUnwrap(pane.thresholdFieldForTesting(.cpu, .critical))

        edit(attention, "55")
        XCTAssertEqual(delegate.currentPreferences.stats.thresholds(for: .cpu), MetricThresholds(attention: 55, critical: 90))
        edit(critical, "62,5")
        XCTAssertEqual(delegate.currentPreferences.stats.thresholds(for: .cpu), MetricThresholds(attention: 55, critical: 62.5))

        edit(attention, "80")
        let swapped = MetricThresholds(attention: 80, critical: 62.5).sanitized(for: .cpu)
        XCTAssertEqual(delegate.currentPreferences.stats.thresholds(for: .cpu), swapped)
        XCTAssertLessThan(swapped.attention, swapped.critical)
        XCTAssertEqual(attention.stringValue, Strings.number(swapped.attention))
        XCTAssertEqual(critical.stringValue, Strings.number(swapped.critical))

        edit(critical, "5000")
        let clamped = delegate.currentPreferences.stats.thresholds(for: .cpu)
        XCTAssertEqual(clamped?.critical, MetricThresholds.percentRange.upperBound)
        XCTAssertEqual(delegate.currentPreferences.stats, delegate.currentPreferences.stats.sanitized())
    }

    func testInvalidThresholdTextIsRejectedAndTheFieldIsRestored() throws {
        let delegate = PreferencesTestDelegate()
        let pane = try statsPane(makeWindow(delegate))
        let field = try XCTUnwrap(pane.thresholdFieldForTesting(.memory, .attention))
        let before = delegate.currentPreferences
        let savedBefore = delegate.saved.count
        for text in ["abc", "", "nan", "inf"] {
            edit(field, text)
            XCTAssertEqual(delegate.currentPreferences, before, text)
            XCTAssertEqual(field.stringValue, Strings.number(75), text)
        }
        XCTAssertEqual(delegate.saved.count, savedBefore)
    }

    func testTemperatureThresholdsStayInCelsiusAndOnlyMetricsWithLimitsGetRows() throws {
        let delegate = PreferencesTestDelegate()
        delegate.currentPreferences.stats.temperatureUnit = .fahrenheit
        let pane = try statsPane(makeWindow(delegate))
        pane.reloadContent()
        let field = try XCTUnwrap(pane.thresholdFieldForTesting(.temperature, .critical))
        XCTAssertEqual(field.stringValue, Strings.number(90))
        edit(field, "100")
        XCTAssertEqual(delegate.currentPreferences.stats.thresholds(for: .temperature)?.critical, 100)
        for metric in SystemMetric.allCases {
            XCTAssertEqual(pane.thresholdRowForTesting(metric) != nil, metric.hasThresholds, "\(metric)")
        }
    }

    func testUnavailableMetricsShowTheReasonAndNeverAFakeValue() throws {
        let delegate = PreferencesTestDelegate()
        delegate.currentPreferences.stats.setOn(.fan, true)
        delegate.metricsProvider.emit(StatsFixtures.snapshot([
            .percent(.cpu, fraction: 0.42),
            .unavailable(.temperature, .sensorMissing),
            .unavailable(.fan, .notSupportedOnThisMac),
            .unavailable(.gpu, .permissionDenied),
            .unavailable(.network, .disabled)
        ]))
        let pane = try statsPane(makeWindow(delegate))
        pane.reloadContent()
        let rows = Dictionary(uniqueKeysWithValues: delegate.currentPreferences.stats.metrics.enumerated().compactMap { index, selection in
            pane.metricRowForTesting(at: index).map { (selection.metric, $0) }
        })

        XCTAssertEqual(rows[.cpu]?.detailText, Strings.Stats.Pane.reading("42%"))
        XCTAssertEqual(rows[.temperature]?.detailText, Strings.Stats.Pane.unavailable(MetricUnavailableReason.sensorMissing.message))
        XCTAssertEqual(rows[.fan]?.detailText, Strings.Stats.Pane.unavailable(MetricUnavailableReason.notSupportedOnThisMac.message))
        XCTAssertEqual(rows[.gpu]?.detailText, Strings.Stats.Pane.unavailable(MetricUnavailableReason.permissionDenied.message))
        XCTAssertEqual(rows[.memory]?.detailText, Strings.Stats.Pane.metricWaiting)
        XCTAssertEqual(rows[.network]?.detailText, Strings.Stats.Pane.metricOff)
        for metric in [SystemMetric.temperature, .fan, .gpu] {
            XCTAssertFalse(rows[metric]?.detailText.contains("%") ?? true, "\(metric)")
            XCTAssertFalse(rows[metric]?.detailText.contains(StatsFormatting.placeholder) ?? true, "\(metric)")
        }
    }

    func testTemperatureReadingFollowsTheChosenUnit() {
        var stats = StatsPreferences()
        let snapshot = StatsFixtures.snapshot([.temperature(celsius: 50)])
        let selection = MetricSelection(metric: .temperature, isOn: true)
        XCTAssertEqual(
            StatsPreferencesViewController.detail(for: selection, stats: stats, snapshot: snapshot).text,
            Strings.Stats.Pane.reading("50°C")
        )
        stats.temperatureUnit = .fahrenheit
        XCTAssertEqual(
            StatsPreferencesViewController.detail(for: selection, stats: stats, snapshot: snapshot).text,
            Strings.Stats.Pane.reading("122°F")
        )
    }

    func testPreviewStateResolutionNeverInventsData() {
        let stats = StatsPreferences()
        XCTAssertEqual(StatsPreviewState.resolve(stats: stats, snapshot: StatsFixtures.calm), .live)
        XCTAssertEqual(StatsPreviewState.resolve(stats: stats, snapshot: .empty(at: Date(timeIntervalSince1970: 0))), .waiting)

        var disabled = stats
        disabled.isEnabled = false
        XCTAssertEqual(StatsPreviewState.resolve(stats: disabled, snapshot: StatsFixtures.calm), .disabled)

        var none = stats
        SystemMetric.allCases.forEach { none.setOn($0, false) }
        XCTAssertEqual(StatsPreviewState.resolve(stats: none, snapshot: StatsFixtures.calm), .noMetrics)

        let broken = StatsFixtures.snapshot(stats.enabledMetrics.map { .unavailable($0, .sensorMissing) })
        XCTAssertEqual(StatsPreviewState.resolve(stats: stats, snapshot: broken), .unavailable)

        let stale = StatsFixtures.snapshot(SystemMetric.allCases.map { .unavailable($0, .disabled) })
        XCTAssertEqual(StatsPreviewState.resolve(stats: stats, snapshot: stale), .waiting)

        XCTAssertNil(StatsPreviewState.live.message)
        XCTAssertNotNil(StatsPreviewState.unavailable.message)
    }

    func testLivePreviewShowsTheRealStripOrAnExplanation() throws {
        let delegate = PreferencesTestDelegate()
        let pane = try statsPane(makeWindow(delegate))
        let preview = pane.previewForTesting
        XCTAssertEqual(preview.state, .waiting)
        XCTAssertTrue(preview.isMessageVisible)
        XCTAssertTrue(preview.strip.isHidden)

        pane.receive(snapshot: StatsFixtures.calm)
        XCTAssertEqual(preview.state, .live)
        XCTAssertFalse(preview.isMessageVisible)
        XCTAssertFalse(preview.strip.isHidden)
        XCTAssertEqual(preview.strip.displayedMetrics, SystemMetric.defaultOrder.filter { StatsPreferences().isOn($0) })
        XCTAssertEqual(preview.strip.currentSnapshot, StatsFixtures.calm)

        pane.receive(snapshot: StatsFixtures.snapshot(StatsPreferences().enabledMetrics.map { .unavailable($0, .sensorMissing) }))
        XCTAssertEqual(preview.message, Strings.Stats.Pane.previewUnavailable)
        XCTAssertTrue(preview.strip.isEmpty)
    }

    func testPreviewFollowsStyleAndOrderChanges() throws {
        let delegate = PreferencesTestDelegate()
        delegate.metricsProvider.emit(StatsFixtures.calm)
        let pane = try statsPane(makeWindow(delegate))
        pane.reloadContent()
        pick(try XCTUnwrap(pane.popUpForTesting("style")), 1)
        XCTAssertEqual(pane.previewForTesting.strip.currentStats.style, .barras)
        pane.moveMetric(at: 0, by: 1)
        XCTAssertEqual(pane.previewForTesting.strip.displayedMetrics.first, .memory)
    }

    func testPreviewSurfaceIsVisibleOnlyWhileThePaneIsShownInAPresentedWindow() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate)
        let pane = try statsPane(window)
        let preview = StatsSurfaceID.preferencesPreview
        XCTAssertTrue(delegate.metricsProvider.visibleSurfaces.isEmpty)

        window.select(pane: .stats)
        XCTAssertTrue(delegate.metricsProvider.visibleSurfaces.isEmpty)
        XCTAssertFalse(pane.isPreviewActive)

        window.updateActivity(windowShown: true)
        XCTAssertEqual(delegate.metricsProvider.visibleSurfaces, [preview])
        XCTAssertTrue(pane.isPreviewActive)
        XCTAssertTrue(pane.isObservingMetrics)
        XCTAssertEqual(delegate.metricObserverCount, 1)
        XCTAssertEqual(window.currentlyActivePane, .stats)

        window.select(pane: .behavior)
        XCTAssertTrue(delegate.metricsProvider.visibleSurfaces.isEmpty)
        XCTAssertEqual(delegate.metricObserverCount, 0)
        XCTAssertFalse(pane.isObservingMetrics)
        XCTAssertEqual(window.currentlyActivePane, .behavior)

        window.select(pane: .stats)
        XCTAssertEqual(delegate.metricsProvider.visibleSurfaces, [preview])
        XCTAssertEqual(delegate.metricObserverCount, 1)

        window.updateActivity(windowShown: false)
        XCTAssertTrue(delegate.metricsProvider.visibleSurfaces.isEmpty)
        XCTAssertEqual(delegate.metricObserverCount, 0)
        XCTAssertNil(window.currentlyActivePane)

        let changes = delegate.metricsProvider.visibilityChanges
        XCTAssertEqual(changes.map(\.visible), [true, false, true, false])
        XCTAssertTrue(changes.allSatisfy { $0.surface == preview })
    }

    func testClosingTheWindowReleasesThePreviewSurface() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate, initialPane: .stats)
        window.updateActivity(windowShown: true)
        XCTAssertEqual(delegate.metricsProvider.visibleSurfaces, [StatsSurfaceID.preferencesPreview])
        XCTAssertTrue(window.isWindowShown)

        window.window?.close()
        XCTAssertFalse(window.isWindowShown)
        XCTAssertTrue(delegate.metricsProvider.visibleSurfaces.isEmpty)
        XCTAssertEqual(delegate.metricObserverCount, 0)

        window.updateActivity(windowShown: true)
        XCTAssertEqual(delegate.metricsProvider.visibleSurfaces, [StatsSurfaceID.preferencesPreview])
        NotificationCenter.default.post(name: NSWindow.didMiniaturizeNotification, object: window.window)
        XCTAssertTrue(delegate.metricsProvider.visibleSurfaces.isEmpty)
        NotificationCenter.default.post(name: NSWindow.didDeminiaturizeNotification, object: window.window)
        XCTAssertEqual(delegate.metricsProvider.visibleSurfaces, [StatsSurfaceID.preferencesPreview])
        NotificationCenter.default.post(name: NSWindow.willCloseNotification, object: window.window)
        XCTAssertTrue(delegate.metricsProvider.visibleSurfaces.isEmpty)
        XCTAssertEqual(delegate.metricObserverCount, 0)
    }

    func testRepeatedActivityNotificationsDoNotDuplicateObservers() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate, initialPane: .stats)
        window.updateActivity(windowShown: true)
        window.updateActivity(windowShown: true)
        window.select(pane: .stats)
        XCTAssertEqual(delegate.metricObserverCount, 1)
        XCTAssertEqual(delegate.metricsProvider.visibilityChanges.count, 1)
        window.updateActivity(windowShown: false)
        window.updateActivity(windowShown: false)
        XCTAssertEqual(delegate.metricsProvider.visibilityChanges.count, 2)
    }

    func testSnapshotsReachThePaneOnlyWhileActive() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate, initialPane: .stats)
        let pane = try statsPane(window)
        delegate.emitMetrics(StatsFixtures.calm)
        XCTAssertEqual(pane.previewForTesting.strip.currentSnapshot, .empty(at: Date(timeIntervalSince1970: 0)))

        window.updateActivity(windowShown: true)
        delegate.emitMetrics(StatsFixtures.mixed)
        XCTAssertEqual(pane.previewForTesting.strip.currentSnapshot, StatsFixtures.mixed)
        XCTAssertEqual(pane.metricRowForTesting(at: 0)?.detailText, Strings.Stats.Pane.reading("74%"))

        window.updateActivity(windowShown: false)
        delegate.emitMetrics(StatsFixtures.calm)
        XCTAssertEqual(pane.previewForTesting.strip.currentSnapshot, StatsFixtures.mixed)
    }

    func testActivatingShowsTheLatestSnapshotImmediately() throws {
        let delegate = PreferencesTestDelegate()
        delegate.metricsProvider.emit(StatsFixtures.calm)
        let window = makeWindow(delegate, initialPane: .stats)
        let pane = try statsPane(window)
        window.updateActivity(windowShown: true)
        XCTAssertEqual(pane.previewForTesting.state, .live)
        XCTAssertEqual(pane.previewForTesting.strip.currentSnapshot, StatsFixtures.calm)
    }

    func testActiveSurfacesAreListedWithoutThePreviewItself() throws {
        let delegate = PreferencesTestDelegate()
        let window = makeWindow(delegate, initialPane: .stats)
        let pane = try statsPane(window)
        let row = try XCTUnwrap(pane.surfacesRowForTesting)

        window.updateActivity(windowShown: true)
        XCTAssertEqual(row.detailText, Strings.Stats.Pane.surfacesNone)

        delegate.metricsProvider.setVisible(true, forSurface: StatsSurfaceID.hud)
        delegate.metricsProvider.setVisible(true, forSurface: StatsSurfaceID.touchBar)
        delegate.emitMetrics(StatsFixtures.calm)
        XCTAssertEqual(row.detailText, "\(Strings.Stats.surfaceName(StatsSurfaceID.touchBar)), \(Strings.Stats.surfaceName(StatsSurfaceID.hud))")
        XCTAssertFalse(row.detailText.contains(Strings.Stats.surfaceName(StatsSurfaceID.preferencesPreview)))
    }

    func testWindowRendersTheStatsPaneInBothAppearances() throws {
        let delegate = PreferencesTestDelegate()
        delegate.metricsProvider.emit(StatsFixtures.everything)
        delegate.currentPreferences.stats = StatsFixtures.stats(everything: true)
        let controller = PreferencesWindowController(host: delegate, loginItem: FakeLoginItem(), initialPane: .stats)
        let window = try XCTUnwrap(controller.window)
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            window.appearance = NSAppearance(named: appearance)
            controller.select(pane: .stats)
            controller.reload()
            window.layoutIfNeeded()
            window.displayIfNeeded()
            let frameView = try XCTUnwrap(window.contentView?.superview)
            let rep = try RenderHelpers.bitmap(of: frameView)
            XCTAssertTrue(RenderHelpers.hasVisibleContrast(rep), appearance.rawValue)
        }
        let view = try XCTUnwrap(controller.controller(for: .stats)?.view)
        view.frame.size.width = PreferencesStyle.Metrics.windowSize.width - PreferencesStyle.Metrics.sidebarWidth
        view.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(view.fittingSize.height, 600)
    }
}
