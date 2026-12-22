import Foundation

@MainActor
protocol SystemMetricsProviding: AnyObject {
    var latestSnapshot: MetricsSnapshot { get }
    var runtimeStatus: MetricsRuntimeStatus { get }
    var onSnapshot: (@MainActor (MetricsSnapshot) -> Void)? { get set }
    func apply(stats: StatsPreferences)
    func setVisible(_ visible: Bool, forSurface surface: String)
}

extension SystemMetricsProviding {
    var runtimeStatus: MetricsRuntimeStatus {
        MetricsRuntimeStatus()
    }
}

extension SystemMetricsSampler {
    var runtimeStatus: MetricsRuntimeStatus {
        MetricsRuntimeStatus(
            isRunning: isRunning,
            sampleCount: sampleCount,
            averageSampleCost: averageSampleCost,
            visibleSurfaces: currentVisibleSurfaces,
            unavailable: unavailableSummary
        )
    }
}
