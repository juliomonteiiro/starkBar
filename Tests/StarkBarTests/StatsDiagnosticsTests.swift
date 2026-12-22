import XCTest
@testable import StarkBarCore

@MainActor
final class StatsDiagnosticsTests: XCTestCase {
    private typealias Text = Strings.Stats.Diagnostics
    private typealias StatsRow = DiagnosticsViewModel.StatsRowID

    private func card(_ change: (inout StatsDiagnostics) -> Void = { _ in }) throws -> DiagnosticsViewModel.Card {
        let model = DiagnosticsFactory.model { change(&$0.stats) }
        return try XCTUnwrap(model.card(.stats))
    }

    private func value(_ card: DiagnosticsViewModel.Card, _ id: String) -> String? {
        card.rows.first { $0.id == id }?.value
    }

    private func running(
        sampleCount: Int = 10,
        cost: TimeInterval = 0.0042,
        surfaces: Set<String> = ["touchBar", "hud"],
        unavailable: [UnavailableMetricSummary] = []
    ) -> MetricsRuntimeStatus {
        MetricsRuntimeStatus(
            isRunning: true,
            sampleCount: sampleCount,
            averageSampleCost: cost,
            visibleSurfaces: surfaces,
            unavailable: unavailable
        )
    }

    func testCardSitsBetweenEnvironmentAndSessionsAndHasTheExpectedTitle() throws {
        let model = DiagnosticsFactory.model()
        XCTAssertEqual(model.cards.map(\.id), [.touchBar, .server, .hooks, .environment, .stats, .sessions])
        let card = try XCTUnwrap(model.card(.stats))
        XCTAssertEqual(card.title, Strings.Stats.Diagnostics.card)
        XCTAssertEqual(card.title, "Estatísticas do sistema")
        XCTAssertFalse(card.symbols.isEmpty)
    }

    func testIdleCardWithoutAnySensorsStaysHonest() throws {
        let card = try card()
        XCTAssertEqual(value(card, StatsRow.enabled), Text.on)
        XCTAssertEqual(value(card, StatsRow.activeMetrics), "CPU, Memória RAM, GPU, Armazenamento, Temperatura")
        XCTAssertEqual(value(card, StatsRow.availableSensors), Text.noReadings)
        XCTAssertEqual(value(card, StatsRow.interval), "2 s")
        XCTAssertEqual(value(card, StatsRow.hub), Text.hubPausedNoSurface)
        XCTAssertEqual(value(card, StatsRow.surfaces), Text.none)
        XCTAssertEqual(value(card, StatsRow.samples), "0")
        XCTAssertEqual(value(card, StatsRow.cost), Text.noSamples)
        XCTAssertFalse(card.rows.contains { $0.id.hasPrefix(StatsRow.unavailablePrefix) })
        XCTAssertFalse(card.rows.contains { $0.status?.isProblem == true })
    }

    func testInjectedValuesAppearInTheCard() throws {
        let card = try card {
            $0.preferences.refreshSeconds = .fiveSeconds
            $0.snapshot = StatsFixtures.calm
            $0.status = running()
        }
        XCTAssertEqual(value(card, StatsRow.availableSensors), "CPU, Memória RAM, GPU, Armazenamento, Temperatura")
        XCTAssertEqual(value(card, StatsRow.interval), "5 s")
        XCTAssertEqual(value(card, StatsRow.hub), Text.hubRunning)
        XCTAssertEqual(value(card, StatsRow.surfaces), "Touch Bar, HUD flutuante")
        XCTAssertEqual(value(card, StatsRow.samples), "10")
        XCTAssertEqual(value(card, StatsRow.cost), "4,2 ms")
    }

    func testUnavailableSensorsListTheReasonAndAreNotListedAsAvailable() throws {
        let card = try card {
            $0.preferences.setOn(.fan, true)
            $0.snapshot = StatsFixtures.snapshot([
                .percent(.cpu, fraction: 0.2), .percent(.memory, fraction: 0.5),
                .unavailable(.temperature, .sensorMissing), .unavailable(.fan, .notSupportedOnThisMac)
            ])
            $0.status = running(unavailable: [
                UnavailableMetricSummary(metric: .temperature, reason: .sensorMissing),
                UnavailableMetricSummary(metric: .fan, reason: .notSupportedOnThisMac),
                UnavailableMetricSummary(metric: .network, reason: .permissionDenied)
            ])
        }
        XCTAssertEqual(value(card, StatsRow.availableSensors), "CPU, Memória RAM")
        let temperature = try XCTUnwrap(card.rows.first { $0.id == StatsRow.unavailablePrefix + "temperature" })
        XCTAssertEqual(temperature.value, MetricUnavailableReason.sensorMissing.message)
        XCTAssertEqual(temperature.status, .unknown)
        XCTAssertEqual(temperature.badgeText, Text.unavailableBadge)
        XCTAssertEqual(value(card, StatsRow.unavailablePrefix + "fan"), MetricUnavailableReason.notSupportedOnThisMac.message)
        XCTAssertNil(value(card, StatsRow.unavailablePrefix + "network"))
    }

    func testHubExplainsWhyItIsPaused() throws {
        XCTAssertEqual(value(try card { $0.preferences.isEnabled = false }, StatsRow.hub), Text.hubPausedDisabled)
        XCTAssertEqual(value(try card { $0.preferences.isEnabled = false }, StatsRow.enabled), Text.off)
        XCTAssertEqual(
            value(try card { stats in SystemMetric.allCases.forEach { stats.preferences.setOn($0, false) } }, StatsRow.hub),
            Text.hubPausedNoMetrics
        )
        XCTAssertEqual(
            value(try card { stats in SystemMetric.allCases.forEach { stats.preferences.setOn($0, false) } }, StatsRow.activeMetrics),
            Text.none
        )
        XCTAssertEqual(value(try card { $0.status = MetricsRuntimeStatus(visibleSurfaces: ["touchBar"]) }, StatsRow.hub), Text.hubPaused)
        XCTAssertEqual(value(try card(), StatsRow.hub), Text.hubPausedNoSurface)
    }

    func testCostFormatting() {
        XCTAssertEqual(Text.cost(milliseconds: 0.02), "menos de 0,1 ms")
        XCTAssertEqual(Text.cost(milliseconds: 1.26), "1,3 ms")
        XCTAssertEqual(Text.cost(milliseconds: 12), "12,0 ms")
    }

    func testPreviewSurfaceIsListedAmongVisibleSurfaces() throws {
        let card = try card { $0.status = running(surfaces: ["preferencesPreview", "menuBar"]) }
        XCTAssertEqual(value(card, StatsRow.surfaces), "Barra de menus, Prévia das Preferências")
    }

    func testReportContainsTheStatsSectionWithEveryRow() {
        let input = DiagnosticsFactory.input {
            $0.stats.snapshot = StatsFixtures.snapshot([
                .percent(.cpu, fraction: 0.3), .unavailable(.temperature, .sensorMissing)
            ])
            $0.stats.status = running(unavailable: [UnavailableMetricSummary(metric: .temperature, reason: .sensorMissing)])
        }
        let text = DiagnosticsReportBuilder.build(input, memoryFormatter: { "\($0) B" })
        let model = DiagnosticsViewModel(input: input, memoryFormatter: { "\($0) B" })
        XCTAssertTrue(text.contains("\n\(Text.card)\n"))
        for row in model.card(.stats)?.rows ?? [] {
            XCTAssertTrue(text.contains(Strings.Diagnostics.line(row.label, row.value)), row.id)
        }
        XCTAssertTrue(text.contains(Strings.Diagnostics.line(Text.averageCost, "4,2 ms")))
        XCTAssertTrue(text.contains(Strings.Diagnostics.line(Text.visibleSurfaces, "Touch Bar, HUD flutuante")))
        XCTAssertTrue(text.contains(MetricUnavailableReason.sensorMissing.message))
        XCTAssertFalse(text.contains("/Users/"))
    }

    func testReportOrdersTheStatsSectionAfterTheEnvironment() throws {
        let text = DiagnosticsReportBuilder.build(DiagnosticsFactory.input(), memoryFormatter: { "\($0) B" })
        let environment = try XCTUnwrap(text.range(of: Strings.Diagnostics.environmentSection))
        let stats = try XCTUnwrap(text.range(of: "\n\(Text.card)\n"))
        let touchBar = try XCTUnwrap(text.range(of: "\n\(Strings.Diagnostics.touchBarSection)\n"))
        XCTAssertLessThan(environment.lowerBound, stats.lowerBound)
        XCTAssertLessThan(stats.lowerBound, touchBar.lowerBound)
    }

    func testStatsRowsNeverRaiseTheBannerOrProblems() {
        let broken = DiagnosticsFactory.model {
            $0.stats.status = running(unavailable: SystemMetric.allCases.map { UnavailableMetricSummary(metric: $0, reason: .sensorMissing) })
        }
        XCTAssertEqual(broken.banner.status, .ok)
        XCTAssertEqual(broken.banner.problemCount, 0)
        XCTAssertTrue(broken.problemRows.isEmpty)
    }

    func testModelIsDeterministicForTheSameInjectedInput() {
        let change: (inout DiagnosticsFactory.Setup) -> Void = {
            $0.stats.snapshot = StatsFixtures.calm
            $0.stats.status = self.running()
        }
        XCTAssertEqual(DiagnosticsFactory.model(change), DiagnosticsFactory.model(change))
        XCTAssertNotEqual(DiagnosticsFactory.model(change), DiagnosticsFactory.model())
    }

    func testRealSamplerStatusIsMappedIntoTheDiagnosticsInput() async {
        let fake = FakeMetricsSampler(readings: [
            .percent(.cpu, fraction: 0.4), .percent(.memory, fraction: 0.5), .percent(.gpu, fraction: 0.1),
            .percent(.storage, fraction: 0.7), .unavailable(.temperature, .sensorMissing)
        ])
        let clock = TestClock()
        let hub = SystemMetricsSampler(sampler: fake, time: clock.timeSource, clock: { 0 })
        XCTAssertEqual(hub.runtimeStatus, MetricsRuntimeStatus())

        hub.apply(stats: StatsPreferences())
        hub.setVisible(true, forSurface: StatsSurfaceID.hud)
        let sampled = await waitUntilOnMain { hub.sampleCount >= 1 }
        XCTAssertTrue(sampled)

        let status = hub.runtimeStatus
        XCTAssertTrue(status.isRunning)
        XCTAssertEqual(status.sampleCount, hub.sampleCount)
        XCTAssertEqual(status.visibleSurfaces, [StatsSurfaceID.hud])
        XCTAssertEqual(status.unavailable, [UnavailableMetricSummary(metric: .temperature, reason: .sensorMissing)])

        let built = try? card {
            $0.snapshot = hub.latestSnapshot
            $0.status = status
        }
        XCTAssertEqual(built.flatMap { value($0, StatsRow.availableSensors) }, "CPU, Memória RAM, GPU, Armazenamento")
        XCTAssertEqual(built.flatMap { value($0, StatsRow.unavailablePrefix + "temperature") }, MetricUnavailableReason.sensorMissing.message)
        hub.stop()
    }
}
