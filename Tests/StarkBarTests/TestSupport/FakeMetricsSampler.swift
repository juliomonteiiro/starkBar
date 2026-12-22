import Foundation
@testable import StarkBarCore

final class FakeMetricsSampler: MetricsSampling, @unchecked Sendable {
    private let lock = NSLock()
    private var readings: [SystemMetric: MetricReading]
    private var requested: [SystemMetric] = []

    init(readings: [MetricReading] = []) {
        self.readings = Dictionary(readings.map { ($0.metric, $0) }, uniquingKeysWith: { _, last in last })
    }

    func set(_ reading: MetricReading) {
        lock.lock()
        defer { lock.unlock() }
        readings[reading.metric] = reading
    }

    var requestedMetrics: [SystemMetric] {
        lock.lock()
        defer { lock.unlock() }
        return requested
    }

    func sample(_ metric: SystemMetric) -> MetricReading {
        lock.lock()
        defer { lock.unlock() }
        requested.append(metric)
        return readings[metric] ?? .unavailable(metric, .sensorMissing)
    }
}
