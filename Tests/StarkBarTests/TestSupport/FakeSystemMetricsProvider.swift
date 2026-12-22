import Foundation
@testable import StarkBarCore

@MainActor
final class FakeSystemMetricsProvider: SystemMetricsProviding {
    struct VisibilityChange: Equatable {
        var surface: String
        var visible: Bool
    }

    private(set) var latestSnapshot: MetricsSnapshot
    private(set) var appliedStats: [StatsPreferences] = []
    private(set) var visibilityChanges: [VisibilityChange] = []
    private(set) var visibleSurfaces: Set<String> = []
    var onSnapshot: (@MainActor (MetricsSnapshot) -> Void)?
    var runtimeStatusOverride: MetricsRuntimeStatus?

    var runtimeStatus: MetricsRuntimeStatus {
        runtimeStatusOverride ?? MetricsRuntimeStatus(visibleSurfaces: visibleSurfaces)
    }

    init(snapshot: MetricsSnapshot = .empty(at: Date(timeIntervalSince1970: 0))) {
        latestSnapshot = snapshot
    }

    func apply(stats: StatsPreferences) {
        appliedStats.append(stats)
    }

    func setVisible(_ visible: Bool, forSurface surface: String) {
        visibilityChanges.append(VisibilityChange(surface: surface, visible: visible))
        if visible {
            visibleSurfaces.insert(surface)
        } else {
            visibleSurfaces.remove(surface)
        }
    }

    func emit(_ snapshot: MetricsSnapshot) {
        latestSnapshot = snapshot
        onSnapshot?(snapshot)
    }
}

enum StatsFixtures {
    static func snapshot(_ readings: [MetricReading]) -> MetricsSnapshot {
        MetricsSnapshot(timestamp: Date(timeIntervalSince1970: 1_000), readings: readings)
    }

    static let calm = snapshot([
        .percent(.cpu, fraction: 0.23), .percent(.memory, fraction: 0.61), .percent(.gpu, fraction: 0.18),
        .percent(.storage, fraction: 0.54), .temperature(celsius: 52)
    ])

    static let mixed = snapshot([
        .percent(.cpu, fraction: 0.74), .percent(.memory, fraction: 0.93), .percent(.gpu, fraction: 0.09),
        .percent(.storage, fraction: 0.88), .temperature(celsius: 93)
    ])

    static let everything = snapshot([
        .percent(.cpu, fraction: 0.37), .percent(.memory, fraction: 0.66), .percent(.gpu, fraction: 1.0),
        .percent(.storage, fraction: 0.54), .temperature(celsius: 61),
        .network(downloadBytesPerSecond: 1_240_000, uploadBytesPerSecond: 312_000),
        .battery(fraction: 0.82, isCharging: true), .fan(rpm: 2_450)
    ])

    static func stats(
        style: StatsStyle = .aneis,
        labels: Bool = true,
        everything: Bool = false,
        compact: Bool = true
    ) -> StatsPreferences {
        var value = StatsPreferences(style: style, showsLabels: labels, compactAutomatically: compact)
        if everything {
            SystemMetric.allCases.forEach { value.setOn($0, true) }
        }
        return value
    }

    static func preferences(_ stats: StatsPreferences) -> StarkBarPreferences {
        var preferences = StarkBarPreferences()
        preferences.stats = stats
        return preferences
    }
}
