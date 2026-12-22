import Foundation

struct MemoryUsageSampler: Sendable {
    private let reader: HostStatisticsReading

    init(reader: HostStatisticsReading = SystemHostStatisticsReader()) {
        self.reader = reader
    }

    func sample() -> MetricReading {
        guard let total = reader.physicalMemoryBytes(), total > 0, let statistics = reader.memoryStatistics() else {
            return .unavailable(.memory, .sensorMissing)
        }
        let fraction = min(max(Double(statistics.usedBytes) / Double(total), 0), 1)
        let pressure = reader.memoryPressureLevel().map(Double.init)
        let value = MetricValue(raw: fraction * 100, unit: .percent, normalized: fraction, secondaryRaw: pressure)
        return .available(.memory, value)
    }
}
