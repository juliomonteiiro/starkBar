import Foundation

enum MetricUnit: String, Codable, CaseIterable, Sendable {
    case percent
    case celsius
    case bytesPerSecond
    case rpm
}

struct MetricValue: Equatable, Sendable {
    static let temperatureRange: ClosedRange<Double> = 20...110

    var raw: Double
    var unit: MetricUnit
    var normalized: Double?
    var secondaryRaw: Double?
    var isCharging: Bool

    init(raw: Double, unit: MetricUnit, normalized: Double? = nil, secondaryRaw: Double? = nil, isCharging: Bool = false) {
        self.raw = raw
        self.unit = unit
        self.normalized = normalized.flatMap { $0.isFinite ? min(max($0, 0), 1) : nil }
        self.secondaryRaw = secondaryRaw
        self.isCharging = isCharging
    }
}

enum MetricState: Equatable, Sendable {
    case available(MetricValue)
    case unavailable(MetricUnavailableReason)
}

struct MetricReading: Equatable, Sendable {
    var metric: SystemMetric
    var state: MetricState

    init(metric: SystemMetric, state: MetricState) {
        self.metric = metric
        self.state = state
    }

    static func available(_ metric: SystemMetric, _ value: MetricValue) -> MetricReading {
        guard value.raw.isFinite else {
            return MetricReading(metric: metric, state: .unavailable(.sensorMissing))
        }
        return MetricReading(metric: metric, state: .available(value))
    }

    static func unavailable(_ metric: SystemMetric, _ reason: MetricUnavailableReason) -> MetricReading {
        MetricReading(metric: metric, state: .unavailable(reason))
    }

    static func percent(_ metric: SystemMetric, fraction: Double) -> MetricReading {
        guard fraction.isFinite else {
            return unavailable(metric, .sensorMissing)
        }
        let clamped = min(max(fraction, 0), 1)
        return available(metric, MetricValue(raw: clamped * 100, unit: .percent, normalized: clamped))
    }

    static func temperature(celsius: Double) -> MetricReading {
        guard celsius.isFinite else {
            return unavailable(.temperature, .sensorMissing)
        }
        let range = MetricValue.temperatureRange
        let normalized = (celsius - range.lowerBound) / (range.upperBound - range.lowerBound)
        return available(.temperature, MetricValue(raw: celsius, unit: .celsius, normalized: normalized))
    }

    static func network(downloadBytesPerSecond: Double, uploadBytesPerSecond: Double) -> MetricReading {
        guard downloadBytesPerSecond.isFinite, uploadBytesPerSecond.isFinite else {
            return unavailable(.network, .sensorMissing)
        }
        let value = MetricValue(
            raw: max(downloadBytesPerSecond, 0),
            unit: .bytesPerSecond,
            normalized: nil,
            secondaryRaw: max(uploadBytesPerSecond, 0)
        )
        return available(.network, value)
    }

    static func battery(fraction: Double, isCharging: Bool) -> MetricReading {
        guard fraction.isFinite else {
            return unavailable(.battery, .sensorMissing)
        }
        let clamped = min(max(fraction, 0), 1)
        return available(.battery, MetricValue(raw: clamped * 100, unit: .percent, normalized: clamped, isCharging: isCharging))
    }

    static func fan(rpm: Double, maximumRPM: Double? = nil) -> MetricReading {
        guard rpm.isFinite else {
            return unavailable(.fan, .sensorMissing)
        }
        let normalized = maximumRPM.flatMap { $0.isFinite && $0 > 0 ? max(rpm, 0) / $0 : nil }
        return available(.fan, MetricValue(raw: max(rpm, 0), unit: .rpm, normalized: normalized))
    }

    var value: MetricValue? {
        if case let .available(value) = state {
            return value
        }
        return nil
    }

    var isAvailable: Bool {
        value != nil
    }

    var normalized: Double? {
        value?.normalized
    }

    var unavailableReason: MetricUnavailableReason? {
        if case let .unavailable(reason) = state {
            return reason
        }
        return nil
    }
}
