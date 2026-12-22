import Foundation

enum StatsReadout {
    static func displayed(stats: StatsPreferences, snapshot: MetricsSnapshot) -> [MetricReading] {
        guard stats.isEnabled else {
            return []
        }
        return stats.enabledMetrics.map { snapshot.reading(for: $0) }.filter(\.isAvailable)
    }

    static func hasGauge(_ reading: MetricReading) -> Bool {
        reading.normalized != nil
    }

    static func kind(for reading: MetricReading) -> StatsStripLayout.CellKind {
        hasGauge(reading) ? .gauge : .text
    }

    static func label(for reading: MetricReading, style: StatsStyle = .aneis) -> String {
        let base = reading.metric.shortLabel
        if style == .aneis, reading.metric == .battery, reading.value?.isCharging == true {
            return base + Strings.Stats.Strip.chargingMark
        }
        return base
    }

    static func item(for reading: MetricReading, style: StatsStyle = .aneis) -> StatsStripLayout.Item {
        StatsStripLayout.Item(metric: reading.metric, kind: kind(for: reading), label: label(for: reading, style: style))
    }

    static func valueText(for reading: MetricReading, temperatureUnit: TemperatureUnit) -> String {
        guard reading.metric == .network, let value = reading.value else {
            return StatsFormatting.text(for: reading, temperatureUnit: temperatureUnit)
        }
        return Strings.Stats.Strip.networkRates(
            download: StatsFormatting.networkRate(bytesPerSecond: value.raw),
            upload: StatsFormatting.networkRate(bytesPerSecond: value.secondaryRaw ?? 0)
        )
    }

    static func centerText(for reading: MetricReading, temperatureUnit: TemperatureUnit) -> String {
        guard let value = reading.value else {
            return StatsFormatting.placeholder
        }
        switch reading.metric {
        case .temperature:
            return String(StatsFormatting.temperature(celsius: value.raw, unit: temperatureUnit).dropLast())
        case .cpu, .memory, .gpu, .storage, .battery:
            return String(StatsFormatting.percent(points: value.raw).dropLast())
        case .network, .fan:
            return StatsFormatting.text(for: reading, temperatureUnit: temperatureUnit)
        }
    }

    static func rateLines(for reading: MetricReading) -> (download: String, upload: String)? {
        guard reading.metric == .network, let value = reading.value else {
            return nil
        }
        return (
            "\(Strings.Stats.Strip.downloadArrow) \(StatsFormatting.networkRate(bytesPerSecond: value.raw))",
            "\(Strings.Stats.Strip.uploadArrow) \(StatsFormatting.networkRate(bytesPerSecond: value.secondaryRaw ?? 0))"
        )
    }

    static func menuTitle(for reading: MetricReading, temperatureUnit: TemperatureUnit) -> String {
        Strings.Stats.Strip.menuRow(
            name: reading.metric.displayName,
            value: valueText(for: reading, temperatureUnit: temperatureUnit)
        )
    }

    static func accessibilityParts(for readings: [MetricReading], temperatureUnit: TemperatureUnit) -> [String] {
        readings.map {
            Strings.Stats.Strip.accessibilityValue(
                name: $0.metric.displayName,
                value: valueText(for: $0, temperatureUnit: temperatureUnit)
            )
        }
    }

    static func level(for reading: MetricReading, policy: ThresholdPolicy) -> ThresholdLevel {
        policy.level(for: reading)
    }
}
