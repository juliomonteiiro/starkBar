import Foundation

struct UnavailableMetricSummary: Equatable, Sendable {
    var metric: SystemMetric
    var reason: MetricUnavailableReason
}

private struct CollectionOutcome: Sendable {
    var snapshot: MetricsSnapshot
    var cost: TimeInterval
}

@MainActor
final class SystemMetricsSampler: SystemMetricsProviding {
    static let warmupDelay: TimeInterval = 0.5
    static let smoothingWindow = 3
    static let smoothedMetrics: Set<SystemMetric> = [.cpu, .gpu]

    private let sampler: MetricsSampling
    private let time: TimeSource
    private let clock: @Sendable () -> TimeInterval
    private let timer: DelayedTask
    private var stats: StatsPreferences
    private var visibleSurfaces: Set<String> = []
    private var history = MetricsHistory()
    private var generation = 0
    private var inFlight: Int?
    private var warmupPending = false
    private var totalCost: TimeInterval = 0

    private(set) var latestSnapshot: MetricsSnapshot
    private(set) var isRunning = false
    private(set) var sampleCount = 0
    var onSnapshot: (@MainActor (MetricsSnapshot) -> Void)?

    init(
        sampler: MetricsSampling = MacMetricsSampler(),
        time: TimeSource = .system,
        clock: @escaping @Sendable () -> TimeInterval = MonotonicTime.now
    ) {
        self.sampler = sampler
        self.time = time
        self.clock = clock
        self.timer = DelayedTask(time: time)
        self.stats = StatsPreferences()
        self.latestSnapshot = .empty(at: time.now())
    }

    convenience init() {
        self.init(sampler: MacMetricsSampler())
    }

    var averageSampleCost: TimeInterval {
        sampleCount > 0 ? totalCost / Double(sampleCount) : 0
    }

    var isTimerPending: Bool {
        timer.isPending
    }

    var currentVisibleSurfaces: Set<String> {
        visibleSurfaces
    }

    var unavailableSummary: [UnavailableMetricSummary] {
        latestSnapshot.unavailableReadings.compactMap { reading in
            guard let reason = reading.unavailableReason, reason != .disabled, reason != .notYetSampled else {
                return nil
            }
            return UnavailableMetricSummary(metric: reading.metric, reason: reason)
        }
    }

    var recordedHistory: MetricsHistory {
        history
    }

    func apply(stats newStats: StatsPreferences) {
        let previous = stats
        stats = newStats
        if shouldRun {
            if !isRunning {
                start()
            } else if Set(previous.enabledMetrics) != Set(newStats.enabledMetrics) {
                restart()
            } else if previous.refreshSeconds != newStats.refreshSeconds {
                scheduleNext()
            }
        } else {
            if isRunning {
                pause()
            }
            if !newStats.isEnabled || newStats.enabledMetrics.isEmpty {
                publishDisabledIfNeeded()
            }
        }
    }

    func setVisible(_ visible: Bool, forSurface surface: String) {
        let changed = visible ? visibleSurfaces.insert(surface).inserted : visibleSurfaces.remove(surface) != nil
        guard changed else {
            return
        }
        if shouldRun, !isRunning {
            start()
        } else if !shouldRun, isRunning {
            pause()
        }
    }

    func stop() {
        visibleSurfaces.removeAll()
        if isRunning {
            pause()
        }
    }

    private var shouldRun: Bool {
        stats.isEnabled && !stats.enabledMetrics.isEmpty && !visibleSurfaces.isEmpty
    }

    private func start() {
        isRunning = true
        history.clear()
        warmupPending = true
        beginCollection()
        scheduleNext()
    }

    private func restart() {
        beginCollection()
        scheduleNext()
    }

    private func pause() {
        isRunning = false
        timer.cancel()
        generation += 1
        inFlight = nil
    }

    private func scheduleNext(after delay: TimeInterval? = nil) {
        timer.schedule(after: delay ?? stats.refreshInterval) { [weak self] in
            self?.tick()
        }
    }

    private func tick() {
        guard isRunning else {
            return
        }
        scheduleNext()
        guard inFlight == nil else {
            return
        }
        beginCollection(keepingGeneration: true)
    }

    private func beginCollection(keepingGeneration: Bool = false) {
        if !keepingGeneration {
            generation += 1
        }
        let token = generation
        inFlight = token
        let metrics = stats.enabledMetrics
        let date = time.now()
        let sampler = sampler
        let clock = clock
        Task { [weak self] in
            let outcome = await Task.detached(priority: .utility) {
                let started = clock()
                let snapshot = sampler.sampleAll(metrics, at: date)
                return CollectionOutcome(snapshot: snapshot, cost: max(clock() - started, 0))
            }.value
            self?.finish(outcome, token: token)
        }
    }

    private func finish(_ outcome: CollectionOutcome, token: Int) {
        guard isRunning, token == generation else {
            return
        }
        inFlight = nil
        sampleCount += 1
        totalCost += outcome.cost
        for metric in SystemMetric.allCases where !stats.isOn(metric) {
            history.clear(metric)
        }
        history.record(outcome.snapshot)
        let published = smoothed(outcome.snapshot)
        latestSnapshot = published
        onSnapshot?(published)
        if warmupPending {
            warmupPending = false
            let waiting = stats.enabledMetrics.contains { published.reading(for: $0).unavailableReason == .notYetSampled }
            if waiting {
                scheduleNext(after: min(Self.warmupDelay, stats.refreshInterval))
            }
        }
    }

    private func smoothed(_ snapshot: MetricsSnapshot) -> MetricsSnapshot {
        var result = snapshot
        for metric in Self.smoothedMetrics {
            let reading = snapshot.reading(for: metric)
            guard let value = reading.value, value.normalized != nil,
                  let average = history.movingAverageNormalized(for: metric, window: Self.smoothingWindow) else {
                continue
            }
            let adjusted = MetricValue(
                raw: value.raw,
                unit: value.unit,
                normalized: average,
                secondaryRaw: value.secondaryRaw,
                isCharging: value.isCharging
            )
            result = result.replacing(.available(metric, adjusted))
        }
        return result
    }

    private func publishDisabledIfNeeded() {
        let alreadyDisabled = SystemMetric.allCases.allSatisfy { latestSnapshot.reading(for: $0).unavailableReason == .disabled }
        guard !alreadyDisabled else {
            return
        }
        let snapshot = MetricsSnapshot(
            timestamp: time.now(),
            readings: SystemMetric.allCases.map { .unavailable($0, .disabled) }
        )
        latestSnapshot = snapshot
        onSnapshot?(snapshot)
    }
}
