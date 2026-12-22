import Foundation

struct MetricsHistory: Equatable, Sendable {
    struct Point: Equatable, Sendable {
        var timestamp: Date
        var raw: Double
        var normalized: Double?
    }

    static let capacityRange: ClosedRange<Int> = 1...3_600
    static let defaultCapacity = 60

    private struct Ring: Equatable, Sendable {
        var storage: [Point?]
        var head = 0
        var count = 0

        init(capacity: Int) {
            storage = Array(repeating: nil, count: capacity)
        }

        mutating func append(_ point: Point) {
            storage[head] = point
            head = (head + 1) % storage.count
            count = min(count + 1, storage.count)
        }

        func points(last limit: Int) -> [Point] {
            let take = min(max(limit, 0), count)
            guard take > 0 else {
                return []
            }
            let start = (head - take + storage.count) % storage.count
            return (0..<take).compactMap { storage[(start + $0) % storage.count] }
        }
    }

    let capacity: Int
    private var rings: [SystemMetric: Ring] = [:]

    init(capacity: Int = MetricsHistory.defaultCapacity) {
        self.capacity = PreferencesValidation.clamp(capacity, to: Self.capacityRange)
    }

    mutating func record(_ snapshot: MetricsSnapshot) {
        for metric in SystemMetric.defaultOrder {
            record(snapshot.reading(for: metric), at: snapshot.timestamp)
        }
    }

    mutating func record(_ reading: MetricReading, at timestamp: Date) {
        guard let value = reading.value else {
            return
        }
        var ring = rings[reading.metric] ?? Ring(capacity: capacity)
        ring.append(Point(timestamp: timestamp, raw: value.raw, normalized: value.normalized))
        rings[reading.metric] = ring
    }

    mutating func clear(_ metric: SystemMetric? = nil) {
        if let metric {
            rings[metric] = nil
        } else {
            rings = [:]
        }
    }

    func count(for metric: SystemMetric) -> Int {
        rings[metric]?.count ?? 0
    }

    func points(for metric: SystemMetric, last limit: Int? = nil) -> [Point] {
        rings[metric]?.points(last: limit ?? capacity) ?? []
    }

    func latest(for metric: SystemMetric) -> Point? {
        points(for: metric, last: 1).first
    }

    func recentNormalized(for metric: SystemMetric, count limit: Int) -> [Double] {
        points(for: metric, last: limit).compactMap(\.normalized)
    }

    func movingAverageNormalized(for metric: SystemMetric, window: Int) -> Double? {
        average(points(for: metric, last: window).compactMap(\.normalized))
    }

    func movingAverageRaw(for metric: SystemMetric, window: Int) -> Double? {
        average(points(for: metric, last: window).map(\.raw))
    }

    private func average(_ values: [Double]) -> Double? {
        guard !values.isEmpty else {
            return nil
        }
        return values.reduce(0, +) / Double(values.count)
    }
}
