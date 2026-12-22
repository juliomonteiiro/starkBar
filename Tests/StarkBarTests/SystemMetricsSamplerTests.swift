import XCTest
@testable import StarkBarCore

@MainActor
final class SystemMetricsSamplerTests: XCTestCase {
    private struct Rig {
        let hub: SystemMetricsSampler
        let fake: FakeMetricsSampler
        let clock: TestClock
        let cost: StepClock
    }

    private func steadyReadings() -> [MetricReading] {
        [
            .percent(.cpu, fraction: 0.4),
            .percent(.memory, fraction: 0.5),
            .percent(.gpu, fraction: 0.1),
            .percent(.storage, fraction: 0.7),
            .temperature(celsius: 60)
        ]
    }

    private func makeRig(readings: [MetricReading]? = nil, costStep: TimeInterval = 0) -> Rig {
        let fake = FakeMetricsSampler(readings: readings ?? steadyReadings())
        let clock = TestClock()
        let cost = StepClock(start: 0, step: costStep)
        let hub = SystemMetricsSampler(sampler: fake, time: clock.timeSource, clock: { cost.now() })
        return Rig(hub: hub, fake: fake, clock: clock, cost: cost)
    }

    private func waitForSamples(_ hub: SystemMetricsSampler, _ count: Int) async -> Bool {
        await waitUntilOnMain { hub.sampleCount >= count }
    }

    func testDoesNothingWithoutVisibleSurface() async {
        let rig = makeRig()
        rig.hub.apply(stats: StatsPreferences())
        XCTAssertFalse(rig.hub.isRunning)
        XCTAssertFalse(rig.hub.isTimerPending)
        XCTAssertEqual(rig.hub.sampleCount, 0)
        XCTAssertEqual(rig.fake.requestedMetrics, [])
        XCTAssertEqual(rig.hub.latestSnapshot.reading(for: .cpu).unavailableReason, .notYetSampled)
    }

    func testBecomingVisibleSamplesImmediatelyAndDeliversOnMain() async {
        let rig = makeRig()
        var delivered: [MetricsSnapshot] = []
        rig.hub.onSnapshot = { delivered.append($0) }
        rig.hub.apply(stats: StatsPreferences())
        rig.hub.setVisible(true, forSurface: "touchBar")

        let sampled = await waitForSamples(rig.hub, 1)
        XCTAssertTrue(sampled)
        XCTAssertTrue(rig.hub.isRunning)
        XCTAssertEqual(delivered.count, 1)
        XCTAssertEqual(rig.hub.latestSnapshot, delivered.first)
        XCTAssertEqual(rig.hub.latestSnapshot.reading(for: .memory).value?.raw ?? -1, 50, accuracy: 0.001)
        XCTAssertEqual(Set(rig.fake.requestedMetrics), Set(StatsPreferences().enabledMetrics))
        XCTAssertEqual(rig.hub.latestSnapshot.reading(for: .network).unavailableReason, .disabled)
    }

    func testTicksFollowTheRefreshIntervalOnTheFakeClock() async {
        let rig = makeRig()
        rig.hub.apply(stats: StatsPreferences())
        rig.hub.setVisible(true, forSurface: "touchBar")
        let first = await waitForSamples(rig.hub, 1)
        XCTAssertTrue(first)
        let armed = await rig.clock.waitForPendingSleeps()
        XCTAssertTrue(armed)

        rig.clock.advance(by: 1.9)
        try? await Task.sleep(nanoseconds: 30_000_000)
        XCTAssertEqual(rig.hub.sampleCount, 1)

        rig.clock.advance(by: 0.2)
        let second = await waitForSamples(rig.hub, 2)
        XCTAssertTrue(second)
        let rearmed = await rig.clock.waitForPendingSleeps()
        XCTAssertTrue(rearmed)
    }

    func testPausesWhenAllSurfacesHideAndResumesWithImmediateSample() async {
        let rig = makeRig()
        rig.hub.apply(stats: StatsPreferences())
        rig.hub.setVisible(true, forSurface: "touchBar")
        rig.hub.setVisible(true, forSurface: "hud")
        let first = await waitForSamples(rig.hub, 1)
        XCTAssertTrue(first)

        rig.hub.setVisible(false, forSurface: "touchBar")
        XCTAssertTrue(rig.hub.isRunning)
        XCTAssertTrue(rig.hub.isTimerPending)

        rig.hub.setVisible(false, forSurface: "hud")
        XCTAssertFalse(rig.hub.isRunning)
        XCTAssertFalse(rig.hub.isTimerPending)
        rig.clock.advance(by: 60)
        try? await Task.sleep(nanoseconds: 30_000_000)
        XCTAssertEqual(rig.hub.sampleCount, 1)

        rig.hub.setVisible(true, forSurface: "menuBar")
        let resumed = await waitForSamples(rig.hub, 2)
        XCTAssertTrue(resumed)
        XCTAssertTrue(rig.hub.isRunning)
    }

    func testRedundantVisibilityChangesAreIgnored() async {
        let rig = makeRig()
        rig.hub.apply(stats: StatsPreferences())
        rig.hub.setVisible(false, forSurface: "nobody")
        XCTAssertFalse(rig.hub.isRunning)
        rig.hub.setVisible(true, forSurface: "touchBar")
        rig.hub.setVisible(true, forSurface: "touchBar")
        let sampled = await waitForSamples(rig.hub, 1)
        XCTAssertTrue(sampled)
        try? await Task.sleep(nanoseconds: 30_000_000)
        XCTAssertEqual(rig.hub.sampleCount, 1)
        XCTAssertEqual(rig.hub.currentVisibleSurfaces, ["touchBar"])
    }

    func testChangingTheIntervalRestartsTheTimer() async {
        let rig = makeRig()
        rig.hub.apply(stats: StatsPreferences(refreshSeconds: .twoSeconds))
        rig.hub.setVisible(true, forSurface: "touchBar")
        let first = await waitForSamples(rig.hub, 1)
        XCTAssertTrue(first)
        let armed = await rig.clock.waitForPendingSleeps()
        XCTAssertTrue(armed)

        rig.hub.apply(stats: StatsPreferences(refreshSeconds: .fiveSeconds))
        let rearmed = await rig.clock.waitForPendingSleeps()
        XCTAssertTrue(rearmed)
        XCTAssertEqual(rig.clock.pendingSleeps, 1)

        rig.clock.advance(by: 4.5)
        try? await Task.sleep(nanoseconds: 30_000_000)
        XCTAssertEqual(rig.hub.sampleCount, 1)

        rig.clock.advance(by: 0.6)
        let second = await waitForSamples(rig.hub, 2)
        XCTAssertTrue(second)
    }

    func testUnrelatedPreferenceChangesDoNotRestartAnything() async {
        let rig = makeRig()
        rig.hub.apply(stats: StatsPreferences())
        rig.hub.setVisible(true, forSurface: "touchBar")
        let first = await waitForSamples(rig.hub, 1)
        XCTAssertTrue(first)
        var changed = StatsPreferences()
        changed.style = .barras
        changed.showsLabels = false
        rig.hub.apply(stats: changed)
        try? await Task.sleep(nanoseconds: 30_000_000)
        XCTAssertEqual(rig.hub.sampleCount, 1)
    }

    func testDisablingStopsAndPublishesDisabledSnapshot() async {
        let rig = makeRig()
        var delivered: [MetricsSnapshot] = []
        rig.hub.onSnapshot = { delivered.append($0) }
        rig.hub.apply(stats: StatsPreferences())
        rig.hub.setVisible(true, forSurface: "touchBar")
        let first = await waitForSamples(rig.hub, 1)
        XCTAssertTrue(first)

        rig.hub.apply(stats: StatsPreferences(isEnabled: false))
        XCTAssertFalse(rig.hub.isRunning)
        XCTAssertFalse(rig.hub.isTimerPending)
        XCTAssertEqual(delivered.count, 2)
        for metric in SystemMetric.allCases {
            XCTAssertEqual(rig.hub.latestSnapshot.reading(for: metric).unavailableReason, .disabled)
        }
        rig.hub.apply(stats: StatsPreferences(isEnabled: false))
        XCTAssertEqual(delivered.count, 2)

        rig.hub.apply(stats: StatsPreferences())
        let resumed = await waitForSamples(rig.hub, 2)
        XCTAssertTrue(resumed)
        XCTAssertTrue(rig.hub.isRunning)
    }

    func testNoEnabledMetricPausesTheHub() async {
        let rig = makeRig()
        rig.hub.apply(stats: StatsPreferences())
        rig.hub.setVisible(true, forSurface: "touchBar")
        let first = await waitForSamples(rig.hub, 1)
        XCTAssertTrue(first)

        let none = StatsPreferences(metrics: SystemMetric.defaultOrder.map { MetricSelection(metric: $0, isOn: false) })
        rig.hub.apply(stats: none)
        XCTAssertFalse(rig.hub.isRunning)
        XCTAssertFalse(rig.hub.isTimerPending)
    }

    func testTogglingAMetricResamplesOnlyEnabledOnes() async {
        let rig = makeRig(readings: steadyReadings() + [.battery(fraction: 0.8, isCharging: false)])
        rig.hub.apply(stats: StatsPreferences())
        rig.hub.setVisible(true, forSurface: "touchBar")
        let first = await waitForSamples(rig.hub, 1)
        XCTAssertTrue(first)
        XCTAssertFalse(rig.fake.requestedMetrics.contains(.battery))

        var preferences = StatsPreferences()
        preferences.setOn(.battery, true)
        preferences.setOn(.gpu, false)
        rig.hub.apply(stats: preferences)
        let second = await waitForSamples(rig.hub, 2)
        XCTAssertTrue(second)
        XCTAssertEqual(rig.hub.latestSnapshot.reading(for: .battery).value?.raw ?? -1, 80, accuracy: 0.001)
        XCTAssertEqual(rig.hub.latestSnapshot.reading(for: .gpu).unavailableReason, .disabled)
        XCTAssertEqual(rig.hub.recordedHistory.count(for: .gpu), 0)
    }

    func testAverageSampleCostIsMeasuredFromTheInjectedClock() async {
        let rig = makeRig(costStep: 0.02)
        rig.hub.apply(stats: StatsPreferences())
        XCTAssertEqual(rig.hub.averageSampleCost, 0)
        rig.hub.setVisible(true, forSurface: "touchBar")
        let first = await waitForSamples(rig.hub, 1)
        XCTAssertTrue(first)
        XCTAssertEqual(rig.hub.averageSampleCost, 0.02, accuracy: 0.0001)
        let armed = await rig.clock.waitForPendingSleeps()
        XCTAssertTrue(armed)
        rig.clock.advance(by: 2)
        let second = await waitForSamples(rig.hub, 2)
        XCTAssertTrue(second)
        XCTAssertEqual(rig.hub.averageSampleCost, 0.02, accuracy: 0.0001)
    }

    func testSmoothingAveragesNormalizedButKeepsRawValue() async {
        let rig = makeRig(readings: [.percent(.cpu, fraction: 0.2)])
        var preferences = StatsPreferences()
        for metric in SystemMetric.allCases {
            preferences.setOn(metric, metric == .cpu)
        }
        rig.hub.apply(stats: preferences)
        rig.hub.setVisible(true, forSurface: "touchBar")
        let first = await waitForSamples(rig.hub, 1)
        XCTAssertTrue(first)
        XCTAssertEqual(rig.hub.latestSnapshot.reading(for: .cpu).normalized ?? -1, 0.2, accuracy: 0.0001)

        rig.fake.set(.percent(.cpu, fraction: 0.8))
        let armed = await rig.clock.waitForPendingSleeps()
        XCTAssertTrue(armed)
        rig.clock.advance(by: 2)
        let second = await waitForSamples(rig.hub, 2)
        XCTAssertTrue(second)
        let reading = rig.hub.latestSnapshot.reading(for: .cpu)
        XCTAssertEqual(reading.value?.raw ?? -1, 80, accuracy: 0.0001)
        XCTAssertEqual(reading.normalized ?? -1, 0.5, accuracy: 0.0001)
    }

    func testMetricsThatAreNotSmoothedPassThroughUntouched() async {
        let rig = makeRig()
        rig.hub.apply(stats: StatsPreferences())
        rig.hub.setVisible(true, forSurface: "touchBar")
        let first = await waitForSamples(rig.hub, 1)
        XCTAssertTrue(first)
        XCTAssertEqual(rig.hub.latestSnapshot.reading(for: .memory), .percent(.memory, fraction: 0.5))
        XCTAssertEqual(rig.hub.latestSnapshot.reading(for: .temperature), .temperature(celsius: 60))
    }

    func testWarmupSchedulesAQuickSecondSampleWhenRatesNeedABaseline() async {
        let rig = makeRig(readings: [.unavailable(.cpu, .notYetSampled)])
        var preferences = StatsPreferences()
        for metric in SystemMetric.allCases {
            preferences.setOn(metric, metric == .cpu)
        }
        rig.hub.apply(stats: preferences)
        rig.hub.setVisible(true, forSurface: "touchBar")
        let first = await waitForSamples(rig.hub, 1)
        XCTAssertTrue(first)
        let armed = await rig.clock.waitForPendingSleeps()
        XCTAssertTrue(armed)

        rig.fake.set(.percent(.cpu, fraction: 0.3))
        rig.clock.advance(by: SystemMetricsSampler.warmupDelay + 0.01)
        let second = await waitForSamples(rig.hub, 2)
        XCTAssertTrue(second)
        XCTAssertEqual(rig.hub.latestSnapshot.reading(for: .cpu).value?.raw ?? -1, 30, accuracy: 0.001)
    }

    func testUnavailableSummaryListsOnlyRealFailures() async {
        let rig = makeRig(readings: [
            .percent(.cpu, fraction: 0.1),
            .unavailable(.memory, .notYetSampled),
            .unavailable(.gpu, .sensorMissing),
            .unavailable(.storage, .permissionDenied),
            .unavailable(.temperature, .notSupportedOnThisMac)
        ])
        rig.hub.apply(stats: StatsPreferences())
        rig.hub.setVisible(true, forSurface: "touchBar")
        let first = await waitForSamples(rig.hub, 1)
        XCTAssertTrue(first)
        XCTAssertEqual(
            rig.hub.unavailableSummary,
            [
                UnavailableMetricSummary(metric: .gpu, reason: .sensorMissing),
                UnavailableMetricSummary(metric: .storage, reason: .permissionDenied),
                UnavailableMetricSummary(metric: .temperature, reason: .notSupportedOnThisMac)
            ]
        )
    }

    func testStopCancelsTheTimerAndForgetsSurfaces() async {
        let rig = makeRig()
        rig.hub.apply(stats: StatsPreferences())
        rig.hub.setVisible(true, forSurface: "touchBar")
        let first = await waitForSamples(rig.hub, 1)
        XCTAssertTrue(first)
        rig.hub.stop()
        XCTAssertFalse(rig.hub.isRunning)
        XCTAssertFalse(rig.hub.isTimerPending)
        XCTAssertEqual(rig.clock.pendingSleeps, 0)
        XCTAssertTrue(rig.hub.currentVisibleSurfaces.isEmpty)
    }

    func testReleasingTheHubDoesNotLeakTimers() async {
        let fake = FakeMetricsSampler(readings: steadyReadings())
        let clock = TestClock()
        var hub: SystemMetricsSampler? = SystemMetricsSampler(sampler: fake, time: clock.timeSource, clock: { 0 })
        hub?.apply(stats: StatsPreferences())
        hub?.setVisible(true, forSurface: "touchBar")
        let sampled = await waitUntilOnMain { (hub?.sampleCount ?? 0) >= 1 }
        XCTAssertTrue(sampled)
        let armed = await clock.waitForPendingSleeps()
        XCTAssertTrue(armed)

        hub = nil
        let released = await waitUntilOnMain { clock.pendingSleeps == 0 }
        XCTAssertTrue(released)
    }

    func testConvenienceInitDoesNotSampleOrScheduleAnything() {
        let hub = SystemMetricsSampler()
        XCTAssertFalse(hub.isRunning)
        XCTAssertFalse(hub.isTimerPending)
        XCTAssertEqual(hub.sampleCount, 0)
    }
}
