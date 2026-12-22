import Foundation

enum ThresholdLevel: Int, Codable, Comparable, CaseIterable, Sendable {
    case calm
    case attention
    case critical

    static func < (lhs: ThresholdLevel, rhs: ThresholdLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

struct MetricThresholds: Codable, Equatable, Sendable {
    static let minimumGap = 1.0
    static let percentRange: ClosedRange<Double> = 1...100
    static let temperatureRange: ClosedRange<Double> = 30...120

    var attention: Double
    var critical: Double

    init(attention: Double, critical: Double) {
        self.attention = attention
        self.critical = critical
    }

    static func range(for metric: SystemMetric) -> ClosedRange<Double> {
        metric == .temperature ? temperatureRange : percentRange
    }

    static func defaults(for metric: SystemMetric) -> MetricThresholds? {
        switch metric {
        case .cpu, .gpu:
            return MetricThresholds(attention: 70, critical: 90)
        case .memory:
            return MetricThresholds(attention: 75, critical: 90)
        case .storage:
            return MetricThresholds(attention: 85, critical: 95)
        case .temperature:
            return MetricThresholds(attention: 75, critical: 90)
        case .network, .battery, .fan:
            return nil
        }
    }

    func sanitized(for metric: SystemMetric) -> MetricThresholds {
        guard let fallback = Self.defaults(for: metric) else {
            return self
        }
        let range = Self.range(for: metric)
        var low = attention.isFinite ? attention : fallback.attention
        var high = critical.isFinite ? critical : fallback.critical
        if low > high {
            swap(&low, &high)
        }
        low = PreferencesValidation.clamp(low, to: range.lowerBound...(range.upperBound - Self.minimumGap))
        high = PreferencesValidation.clamp(high, to: (low + Self.minimumGap)...range.upperBound)
        return MetricThresholds(attention: low, critical: high)
    }

    func level(for value: Double) -> ThresholdLevel {
        guard value.isFinite else {
            return .calm
        }
        if value >= critical {
            return .critical
        }
        return value >= attention ? .attention : .calm
    }
}

struct ThresholdPolicy: Equatable, Sendable {
    private(set) var thresholds: [SystemMetric: MetricThresholds]

    static let standard = ThresholdPolicy()

    init(thresholds: [SystemMetric: MetricThresholds] = [:]) {
        var result: [SystemMetric: MetricThresholds] = [:]
        for metric in SystemMetric.defaultOrder where metric.hasThresholds {
            let candidate = thresholds[metric] ?? MetricThresholds.defaults(for: metric)
            result[metric] = candidate?.sanitized(for: metric)
        }
        self.thresholds = result
    }

    func thresholds(for metric: SystemMetric) -> MetricThresholds? {
        thresholds[metric]
    }

    func setting(_ value: MetricThresholds, for metric: SystemMetric) -> ThresholdPolicy {
        var updated = thresholds
        updated[metric] = value
        return ThresholdPolicy(thresholds: updated)
    }

    func level(for reading: MetricReading) -> ThresholdLevel {
        guard let value = reading.value else {
            return .calm
        }
        return level(for: reading.metric, value: value.raw)
    }

    func level(for metric: SystemMetric, value: Double) -> ThresholdLevel {
        thresholds[metric]?.level(for: value) ?? .calm
    }
}
