import Foundation

struct MetricsSnapshot: Equatable, Sendable {
    var timestamp: Date
    private(set) var readings: [SystemMetric: MetricReading]

    init(timestamp: Date, readings: [MetricReading] = []) {
        self.timestamp = timestamp
        var stored: [SystemMetric: MetricReading] = [:]
        for reading in readings where stored[reading.metric] == nil {
            stored[reading.metric] = reading
        }
        self.readings = stored
    }

    static func empty(at timestamp: Date) -> MetricsSnapshot {
        MetricsSnapshot(timestamp: timestamp)
    }

    func reading(for metric: SystemMetric) -> MetricReading {
        readings[metric] ?? .unavailable(metric, .notYetSampled)
    }

    func contains(_ metric: SystemMetric) -> Bool {
        readings[metric] != nil
    }

    var availableReadings: [MetricReading] {
        SystemMetric.defaultOrder.compactMap { readings[$0] }.filter(\.isAvailable)
    }

    var unavailableReadings: [MetricReading] {
        SystemMetric.defaultOrder.compactMap { readings[$0] }.filter { !$0.isAvailable }
    }

    func replacing(_ reading: MetricReading) -> MetricsSnapshot {
        var copy = self
        copy.readings[reading.metric] = reading
        return copy
    }
}
