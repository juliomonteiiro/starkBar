import Foundation

final class CPUUsageSampler: @unchecked Sendable {
    static let staleBaselineSeconds: TimeInterval = 30

    private let reader: HostStatisticsReading
    private let clock: @Sendable () -> TimeInterval
    private let lock = NSLock()
    private var previous: [CPUCoreTicks]?
    private var previousTime: TimeInterval?

    init(reader: HostStatisticsReading = SystemHostStatisticsReader(), clock: @escaping @Sendable () -> TimeInterval = MonotonicTime.now) {
        self.reader = reader
        self.clock = clock
    }

    func sample() -> MetricReading {
        guard let ticks = reader.cpuTicks(), !ticks.isEmpty else {
            return .unavailable(.cpu, .sensorMissing)
        }
        let now = clock()
        return lock.withLock {
            defer {
                previous = ticks
                previousTime = now
            }
            guard let base = previous, let baseTime = previousTime, base.count == ticks.count,
                  now > baseTime, now - baseTime <= Self.staleBaselineSeconds else {
                return .unavailable(.cpu, .notYetSampled)
            }
            var busy: UInt64 = 0
            var total: UInt64 = 0
            for (old, new) in zip(base, ticks) {
                let user = UInt64(new.user &- old.user)
                let system = UInt64(new.system &- old.system)
                let nice = UInt64(new.nice &- old.nice)
                let idle = UInt64(new.idle &- old.idle)
                busy += user + system + nice
                total += user + system + nice + idle
            }
            guard total > 0 else {
                return .unavailable(.cpu, .notYetSampled)
            }
            return .percent(.cpu, fraction: Double(busy) / Double(total))
        }
    }
}
