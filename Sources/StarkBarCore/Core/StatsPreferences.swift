import Foundation

enum StatsStyle: String, Codable, CaseIterable, Sendable {
    case aneis
    case barras
}

enum StatsRefreshInterval: Int, Codable, CaseIterable, Sendable {
    case oneSecond = 1
    case twoSeconds = 2
    case fiveSeconds = 5

    var seconds: TimeInterval {
        TimeInterval(rawValue)
    }

    static func nearest(to seconds: Int) -> StatsRefreshInterval {
        allCases.min { abs($0.rawValue - seconds) < abs($1.rawValue - seconds) } ?? .twoSeconds
    }
}

struct MetricSelection: Codable, Equatable, Sendable {
    var metric: SystemMetric
    var isOn: Bool

    init(metric: SystemMetric, isOn: Bool? = nil) {
        self.metric = metric
        self.isOn = isOn ?? metric.isEnabledByDefault
    }

    private enum CodingKeys: String, CodingKey {
        case metric
        case isOn
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let name = try container.decode(String.self, forKey: .metric)
        guard let metric = SystemMetric(rawValue: name) else {
            throw DecodingError.dataCorruptedError(forKey: .metric, in: container, debugDescription: "unknown metric")
        }
        self.init(metric: metric, isOn: container.decodeTolerantly(Bool.self, forKey: .isOn))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(metric.rawValue, forKey: .metric)
        try container.encode(isOn, forKey: .isOn)
    }
}

private struct LossyElement<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: Decoder) throws {
        value = try? Value(from: decoder)
    }
}

struct StatsPreferences: Codable, Equatable, Sendable {
    enum Defaults {
        static let isEnabled = true
        static let metrics: [MetricSelection] = SystemMetric.defaultOrder.map { MetricSelection(metric: $0) }
        static let style = StatsStyle.aneis
        static let refreshSeconds = StatsRefreshInterval.twoSeconds
        static let temperatureUnit = TemperatureUnit.celsius
        static let showsLabels = true
        static let compactAutomatically = true
    }

    var isEnabled: Bool
    var metrics: [MetricSelection]
    var style: StatsStyle
    var refreshSeconds: StatsRefreshInterval
    var temperatureUnit: TemperatureUnit
    var showsLabels: Bool
    var compactAutomatically: Bool
    var thresholds: [SystemMetric: MetricThresholds]

    init(
        isEnabled: Bool = Defaults.isEnabled,
        metrics: [MetricSelection] = Defaults.metrics,
        style: StatsStyle = Defaults.style,
        refreshSeconds: StatsRefreshInterval = Defaults.refreshSeconds,
        temperatureUnit: TemperatureUnit = Defaults.temperatureUnit,
        showsLabels: Bool = Defaults.showsLabels,
        compactAutomatically: Bool = Defaults.compactAutomatically,
        thresholds: [SystemMetric: MetricThresholds] = [:]
    ) {
        self.isEnabled = isEnabled
        self.metrics = Self.validSelections(metrics)
        self.style = style
        self.refreshSeconds = refreshSeconds
        self.temperatureUnit = temperatureUnit
        self.showsLabels = showsLabels
        self.compactAutomatically = compactAutomatically
        self.thresholds = ThresholdPolicy(thresholds: thresholds).thresholds
    }

    private enum CodingKeys: String, CodingKey {
        case isEnabled
        case metrics
        case style
        case refreshSeconds
        case temperatureUnit
        case showsLabels
        case compactAutomatically
        case thresholds
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let storedMetrics = container.decodeTolerantly([LossyElement<MetricSelection>].self, forKey: .metrics)?.compactMap(\.value) ?? []
        let storedThresholds = container.decodeTolerantly([String: LossyElement<MetricThresholds>].self, forKey: .thresholds) ?? [:]
        let refresh: StatsRefreshInterval = container.decodeTolerantly(Int.self, forKey: .refreshSeconds).map(StatsRefreshInterval.nearest(to:)) ?? Defaults.refreshSeconds
        self.init(
            isEnabled: container.decodeTolerantly(Bool.self, forKey: .isEnabled) ?? Defaults.isEnabled,
            metrics: storedMetrics,
            style: container.decodeTolerantly(String.self, forKey: .style).flatMap(StatsStyle.init(rawValue:)) ?? Defaults.style,
            refreshSeconds: refresh,
            temperatureUnit: container.decodeTolerantly(String.self, forKey: .temperatureUnit).flatMap(TemperatureUnit.init(rawValue:)) ?? Defaults.temperatureUnit,
            showsLabels: container.decodeTolerantly(Bool.self, forKey: .showsLabels) ?? Defaults.showsLabels,
            compactAutomatically: container.decodeTolerantly(Bool.self, forKey: .compactAutomatically) ?? Defaults.compactAutomatically,
            thresholds: Dictionary(
                storedThresholds.compactMap { name, element in
                    guard let metric = SystemMetric(rawValue: name), let value = element.value else {
                        return nil
                    }
                    return (metric, value)
                },
                uniquingKeysWith: { first, _ in first }
            )
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(isEnabled, forKey: .isEnabled)
        try container.encode(metrics, forKey: .metrics)
        try container.encode(style, forKey: .style)
        try container.encode(refreshSeconds.rawValue, forKey: .refreshSeconds)
        try container.encode(temperatureUnit, forKey: .temperatureUnit)
        try container.encode(showsLabels, forKey: .showsLabels)
        try container.encode(compactAutomatically, forKey: .compactAutomatically)
        try container.encode(Dictionary(uniqueKeysWithValues: thresholds.map { ($0.key.rawValue, $0.value) }), forKey: .thresholds)
    }

    static func validSelections(_ selections: [MetricSelection]) -> [MetricSelection] {
        var seen = Set<SystemMetric>()
        let unique = selections.filter { seen.insert($0.metric).inserted }
        return unique + SystemMetric.defaultOrder.filter { !seen.contains($0) }.map { MetricSelection(metric: $0) }
    }

    var refreshInterval: TimeInterval {
        refreshSeconds.seconds
    }

    var enabledMetrics: [SystemMetric] {
        metrics.filter(\.isOn).map(\.metric)
    }

    var thresholdPolicy: ThresholdPolicy {
        ThresholdPolicy(thresholds: thresholds)
    }

    func isOn(_ metric: SystemMetric) -> Bool {
        metrics.first { $0.metric == metric }?.isOn ?? false
    }

    mutating func setOn(_ metric: SystemMetric, _ isOn: Bool) {
        guard let index = metrics.firstIndex(where: { $0.metric == metric }) else {
            return
        }
        metrics[index].isOn = isOn
    }

    mutating func moveMetric(at index: Int, by offset: Int) {
        let target = index + offset
        guard metrics.indices.contains(index), metrics.indices.contains(target), offset != 0 else {
            return
        }
        metrics.swapAt(index, target)
    }

    func thresholds(for metric: SystemMetric) -> MetricThresholds? {
        thresholds[metric]
    }

    mutating func setThresholds(_ value: MetricThresholds, for metric: SystemMetric) {
        guard metric.hasThresholds else {
            return
        }
        thresholds[metric] = value.sanitized(for: metric)
    }

    func sanitized() -> StatsPreferences {
        StatsPreferences(
            isEnabled: isEnabled,
            metrics: metrics,
            style: style,
            refreshSeconds: refreshSeconds,
            temperatureUnit: temperatureUnit,
            showsLabels: showsLabels,
            compactAutomatically: compactAutomatically,
            thresholds: thresholds
        )
    }
}
