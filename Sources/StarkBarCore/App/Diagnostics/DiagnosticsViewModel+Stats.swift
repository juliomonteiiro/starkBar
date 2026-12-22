import Foundation

extension DiagnosticsViewModel {
    enum StatsRowID {
        static let enabled = "stats.enabled"
        static let activeMetrics = "stats.active"
        static let availableSensors = "stats.available"
        static let interval = "stats.interval"
        static let hub = "stats.hub"
        static let surfaces = "stats.surfaces"
        static let samples = "stats.samples"
        static let cost = "stats.cost"
        static let unavailablePrefix = "stats.unavailable."
    }

    private typealias StatsText = Strings.Stats.Diagnostics

    static func statsCard(_ input: DiagnosticsInput) -> Card {
        let stats = input.stats
        let preferences = stats.preferences
        let enabled = preferences.enabledMetrics
        let available = enabled.filter { stats.snapshot.reading(for: $0).isAvailable }
        var rows = [
            Row(id: StatsRowID.enabled, label: StatsText.enabledLabel, value: preferences.isEnabled ? StatsText.on : StatsText.off),
            Row(id: StatsRowID.activeMetrics, label: StatsText.activeMetrics, value: metricList(enabled, empty: StatsText.none)),
            Row(id: StatsRowID.availableSensors, label: StatsText.availableSensors, value: metricList(available, empty: StatsText.noReadings))
        ]
        rows += stats.status.unavailable.filter { enabled.contains($0.metric) }.map { summary in
            Row(
                id: StatsRowID.unavailablePrefix + summary.metric.rawValue,
                label: StatsText.unavailableLabel(metric: summary.metric.displayName),
                value: summary.reason.message,
                status: .unknown,
                badge: StatsText.unavailableBadge
            )
        }
        rows += [
            Row(
                id: StatsRowID.interval,
                label: StatsText.interval,
                value: Strings.Stats.intervalValue(seconds: preferences.refreshSeconds.rawValue)
            ),
            Row(id: StatsRowID.hub, label: StatsText.hub, value: hubText(stats)),
            Row(id: StatsRowID.surfaces, label: StatsText.visibleSurfaces, value: surfaceText(stats.status)),
            Row(id: StatsRowID.samples, label: StatsText.samples, value: String(stats.status.sampleCount)),
            Row(id: StatsRowID.cost, label: StatsText.averageCost, value: costText(stats.status))
        ]
        return Card(
            id: .stats,
            title: StatsText.card,
            symbols: ["chart.bar.xaxis", "gauge.with.dots.needle.67percent"],
            rows: rows
        )
    }

    private static func metricList(_ metrics: [SystemMetric], empty: String) -> String {
        metrics.isEmpty ? empty : metrics.map(\.displayName).joined(separator: ", ")
    }

    private static func hubText(_ stats: StatsDiagnostics) -> String {
        if stats.status.isRunning {
            return StatsText.hubRunning
        }
        if !stats.preferences.isEnabled {
            return StatsText.hubPausedDisabled
        }
        if stats.preferences.enabledMetrics.isEmpty {
            return StatsText.hubPausedNoMetrics
        }
        return stats.status.visibleSurfaces.isEmpty ? StatsText.hubPausedNoSurface : StatsText.hubPaused
    }

    private static func surfaceText(_ status: MetricsRuntimeStatus) -> String {
        let surfaces = status.orderedSurfaces
        return surfaces.isEmpty ? StatsText.none : Strings.Stats.surfaceList(surfaces)
    }

    private static func costText(_ status: MetricsRuntimeStatus) -> String {
        status.sampleCount > 0 ? StatsText.cost(milliseconds: status.averageSampleCost * 1_000) : StatsText.noSamples
    }
}
