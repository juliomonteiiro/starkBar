import Foundation

enum StatsSurfaceID {
    static let touchBar = "touchBar"
    static let hud = "hud"
    static let menuBar = "menuBar"
    static let preferencesPreview = "preferencesPreview"

    static let all = [touchBar, hud, menuBar, preferencesPreview]
}

@MainActor
protocol StatsPresentingSurface: AnyObject {
    var statsSurfaceID: String { get }
    var onStatsVisibilityChange: (@MainActor (Bool) -> Void)? { get set }
    func update(metrics: MetricsSnapshot)
}

@MainActor
final class IdleMetricsProvider: SystemMetricsProviding {
    private(set) var latestSnapshot = MetricsSnapshot.empty(at: Date(timeIntervalSince1970: 0))
    var onSnapshot: (@MainActor (MetricsSnapshot) -> Void)?

    func apply(stats: StatsPreferences) {}

    func setVisible(_ visible: Bool, forSurface surface: String) {}
}
