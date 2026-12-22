import Foundation

protocol MetricsSampling: Sendable {
    func sample(_ metric: SystemMetric) -> MetricReading
}

extension MetricsSampling {
    func sampleAll(_ enabled: [SystemMetric], at date: Date = Date()) -> MetricsSnapshot {
        var seen = Set<SystemMetric>()
        let readings = enabled.filter { seen.insert($0).inserted }.map { metric -> MetricReading in
            let reading = sample(metric)
            return reading.metric == metric ? reading : .unavailable(metric, .sensorMissing)
        }
        let disabled = SystemMetric.allCases.filter { !seen.contains($0) }.map { MetricReading.unavailable($0, .disabled) }
        return MetricsSnapshot(timestamp: date, readings: readings + disabled)
    }
}
