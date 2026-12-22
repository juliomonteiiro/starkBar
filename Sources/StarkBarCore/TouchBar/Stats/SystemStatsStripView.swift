import AppKit
import QuartzCore

final class SystemStatsStripView: NSView {
    private let environment: HologramEnvironment
    private let visibility: HologramVisibilityMonitor
    private var stats = StatsPreferences()
    private var snapshot = MetricsSnapshot.empty(at: Date(timeIntervalSince1970: 0))
    private var intensity = Double(BarPreferences.Defaults.effectsIntensityPercent) / 100
    private var motionOverride: Bool?
    private var pool: [SystemMetric: any StatsGaugeLayer] = [:]
    private var poolKinds: [SystemMetric: StatsStripLayout.CellKind] = [:]
    private var poolStyle: StatsStyle?
    private var displayed: [MetricReading] = []
    private(set) var currentLayout = StatsStripLayout.make(
        items: [], style: .aneis, showsLabels: true, compactAutomatically: true
    )

    var onLayoutChange: (@MainActor (SystemStatsStripView) -> Void)?

    var maximumWidth = StatsStripLayout.Budget.touchBarMaximumWidth {
        didSet {
            guard maximumWidth != oldValue else {
                return
            }
            refresh()
        }
    }

    var contentsZoom: CGFloat = 1 {
        didSet {
            guard contentsZoom != oldValue else {
                return
            }
            refresh()
        }
    }

    init(frame frameRect: NSRect, environment: HologramEnvironment = .system) {
        self.environment = environment
        visibility = HologramVisibilityMonitor(environment: environment)
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.masksToBounds = false
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(Strings.Stats.Strip.accessibilityLabel)
        visibility.onChange = { [weak self] _ in
            self?.refresh()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    convenience init(environment: HologramEnvironment = .system) {
        self.init(frame: NSRect(x: 0, y: 0, width: 0, height: StatsStripLayout.height), environment: environment)
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: currentLayout.width, height: StatsStripLayout.height)
    }

    var isEmpty: Bool {
        currentLayout.isEmpty
    }

    var displayedMetrics: [SystemMetric] {
        currentLayout.visibleMetrics
    }

    var currentStats: StatsPreferences {
        stats
    }

    var currentSnapshot: MetricsSnapshot {
        snapshot
    }

    var effectsIntensity: Double {
        intensity
    }

    var gaugeLayers: [SystemMetric: any StatsGaugeLayer] {
        pool
    }

    var activeGaugeCount: Int {
        pool.values.filter { $0.root.isHidden == false }.count
    }

    var totalLayerCount: Int {
        1 + (layer?.sublayers ?? []).reduce(0) { $0 + Self.count($1) }
    }

    var animationCount: Int {
        pool.values.reduce(0) { $0 + $1.animationCount }
    }

    func ringLayer(for metric: SystemMetric) -> RingGaugeLayer? {
        pool[metric] as? RingGaugeLayer
    }

    func barLayer(for metric: SystemMetric) -> SegmentBarLayer? {
        pool[metric] as? SegmentBarLayer
    }

    func textLayer(for metric: SystemMetric) -> StatsTextCellLayer? {
        pool[metric] as? StatsTextCellLayer
    }

    func apply(stats newStats: StatsPreferences) {
        guard newStats != stats else {
            return
        }
        stats = newStats
        refresh()
    }

    func apply(snapshot newSnapshot: MetricsSnapshot) {
        guard newSnapshot != snapshot else {
            return
        }
        snapshot = newSnapshot
        refresh()
    }

    func apply(effectsIntensity value: Double) {
        guard value != intensity else {
            return
        }
        intensity = value
        refresh()
    }

    func apply(reducesMotion: Bool?) {
        motionOverride = reducesMotion
        refresh()
    }

    func refreshMotion(reducesMotion: Bool? = nil) {
        if let reducesMotion {
            motionOverride = reducesMotion
        }
        refresh()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        visibility.attach(to: window)
        refresh()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        refresh()
    }

    private static func count(_ layer: CALayer) -> Int {
        1 + (layer.sublayers ?? []).reduce(0) { $0 + count($1) }
    }

    private var effects: StatsEffects {
        StatsEffects(
            intensity: intensity,
            reducesMotion: motionOverride ?? environment.motion.reducesMotion,
            isRunning: window != nil && !visibility.isSuspended,
            contentsScale: (window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2) * max(contentsZoom, 1)
        )
    }

    private func refresh() {
        let readings = StatsReadout.displayed(stats: stats, snapshot: snapshot)
        let layout = StatsStripLayout.make(
            items: readings.map { StatsReadout.item(for: $0, style: stats.style) },
            style: stats.style,
            showsLabels: stats.showsLabels,
            compactAutomatically: stats.compactAutomatically,
            maximumWidth: maximumWidth
        )
        rebuildPoolIfNeeded()
        let previous = currentLayout
        currentLayout = layout
        displayed = readings.filter { layout.visibleMetrics.contains($0.metric) }
        present(layout: layout)
        refreshAccessibility()
        guard layout != previous else {
            return
        }
        invalidateIntrinsicContentSize()
        let size = intrinsicContentSize
        if frame.size != size {
            setFrameSize(size)
        }
        if layout.entries != previous.entries {
            onLayoutChange?(self)
        }
    }

    private func rebuildPoolIfNeeded() {
        guard poolStyle != stats.style else {
            return
        }
        pool.values.forEach { $0.root.removeFromSuperlayer() }
        pool = [:]
        poolKinds = [:]
        poolStyle = stats.style
    }

    private func present(layout: StatsStripLayout) {
        let context = effects
        let policy = stats.thresholdPolicy
        let visible = Set(layout.visibleMetrics)
        withoutImplicitAnimations {
            for (index, entry) in layout.entries.enumerated() {
                guard let reading = displayed.first(where: { $0.metric == entry.metric }) else {
                    continue
                }
                let gauge = gaugeLayer(for: entry.metric, kind: entry.kind)
                gauge.root.frame = CGRect(x: entry.originX, y: 0, width: entry.width, height: StatsStripLayout.height)
                gauge.update(
                    content: content(for: reading, policy: policy),
                    geometry: StatsGaugeGeometry(
                        width: entry.width, gauge: layout.gaugeSize, showsLabel: entry.showsLabel, phase: Double(index) * 0.21
                    ),
                    effects: context
                )
            }
            for (metric, gauge) in pool where !visible.contains(metric) {
                gauge.deactivate()
            }
        }
    }

    private func content(for reading: MetricReading, policy: ThresholdPolicy) -> StatsGaugeContent {
        let rates = StatsReadout.rateLines(for: reading)
        return StatsGaugeContent(
            progress: reading.normalized,
            centerText: StatsReadout.centerText(for: reading, temperatureUnit: stats.temperatureUnit),
            valueText: StatsReadout.valueText(for: reading, temperatureUnit: stats.temperatureUnit),
            label: StatsReadout.label(for: reading, style: stats.style),
            lines: rates.map { [$0.download, $0.upload] } ?? [],
            level: StatsReadout.level(for: reading, policy: policy)
        )
    }

    private func gaugeLayer(for metric: SystemMetric, kind: StatsStripLayout.CellKind) -> any StatsGaugeLayer {
        if let existing = pool[metric], poolKinds[metric] == kind {
            return existing
        }
        pool[metric]?.root.removeFromSuperlayer()
        let made: any StatsGaugeLayer
        switch (kind, stats.style) {
        case (.text, _):
            made = StatsTextCellLayer(metric: metric)
        case (.gauge, .aneis):
            made = RingGaugeLayer(metric: metric)
        case (.gauge, .barras):
            made = SegmentBarLayer(metric: metric)
        }
        pool[metric] = made
        poolKinds[metric] = kind
        layer?.addSublayer(made.root)
        return made
    }

    private func refreshAccessibility() {
        let summary = displayed.isEmpty
            ? Strings.Stats.Strip.accessibilityLabel
            : Strings.Stats.Strip.accessibilitySummary(
                StatsReadout.accessibilityParts(for: displayed, temperatureUnit: stats.temperatureUnit)
            )
        guard accessibilityLabel() != summary else {
            return
        }
        setAccessibilityLabel(summary)
        toolTip = summary
    }
}
