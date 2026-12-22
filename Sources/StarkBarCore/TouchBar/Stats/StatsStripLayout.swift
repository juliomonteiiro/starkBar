import CoreGraphics
import Foundation

struct StatsStripLayout: Equatable, Sendable {
    enum CellKind: Equatable, Sendable {
        case gauge
        case text
    }

    struct Item: Equatable, Sendable {
        var metric: SystemMetric
        var kind: CellKind
        var label: String
    }

    struct Entry: Equatable, Sendable {
        var metric: SystemMetric
        var kind: CellKind
        var originX: CGFloat
        var width: CGFloat
        var showsLabel: Bool
    }

    struct Step: Equatable, Sendable {
        var gauge: CGFloat
        var spacing: CGFloat
        var textWidth: CGFloat
        var allowsLabels: Bool
    }

    enum Budget {
        static let touchBarUsableWidth: CGFloat = 1_000
        static let touchBarItemSpacing: CGFloat = 16
        static let touchBarSafetyMargin: CGFloat = 35
        static let touchBarMaximumWidth: CGFloat = 800
        static let hudMaximumWidth: CGFloat = 260
        static let unlimitedWidth: CGFloat = .greatestFiniteMagnitude
    }

    static let height: CGFloat = BarSlotLayout.naturalSide
    static let edgeInset: CGFloat = 2
    static let labelGap: CGFloat = 4
    static let labelAdvance: CGFloat = 5.2
    static let segmentCount = 10

    static let ringSteps: [Step] = [
        Step(gauge: 28, spacing: 10, textWidth: 62, allowsLabels: true),
        Step(gauge: 28, spacing: 8, textWidth: 58, allowsLabels: false),
        Step(gauge: 26, spacing: 6, textWidth: 54, allowsLabels: false),
        Step(gauge: 24, spacing: 5, textWidth: 52, allowsLabels: false),
        Step(gauge: 22, spacing: 4, textWidth: 50, allowsLabels: false),
        Step(gauge: 20, spacing: 4, textWidth: 48, allowsLabels: false)
    ]

    static let barSteps: [Step] = [
        Step(gauge: 56, spacing: 12, textWidth: 62, allowsLabels: true),
        Step(gauge: 46, spacing: 10, textWidth: 58, allowsLabels: false),
        Step(gauge: 40, spacing: 8, textWidth: 54, allowsLabels: false),
        Step(gauge: 34, spacing: 7, textWidth: 52, allowsLabels: false),
        Step(gauge: 28, spacing: 6, textWidth: 50, allowsLabels: false),
        Step(gauge: 24, spacing: 6, textWidth: 48, allowsLabels: false)
    ]

    let style: StatsStyle
    let stepIndex: Int
    let showsLabels: Bool
    let entries: [Entry]
    let hidden: [SystemMetric]
    let maximumWidth: CGFloat

    var step: Step {
        Self.steps(for: style)[stepIndex]
    }

    var gaugeSize: CGFloat {
        step.gauge
    }

    var spacing: CGFloat {
        step.spacing
    }

    var isEmpty: Bool {
        entries.isEmpty
    }

    var width: CGFloat {
        guard let last = entries.last else {
            return 0
        }
        return last.originX + last.width + Self.edgeInset
    }

    var size: CGSize {
        CGSize(width: width, height: isEmpty ? 0 : Self.height)
    }

    var fits: Bool {
        width <= maximumWidth
    }

    var isCompact: Bool {
        stepIndex > 0
    }

    var visibleMetrics: [SystemMetric] {
        entries.map(\.metric)
    }

    func entry(for metric: SystemMetric) -> Entry? {
        entries.first { $0.metric == metric }
    }

    static func steps(for style: StatsStyle) -> [Step] {
        style == .aneis ? ringSteps : barSteps
    }

    static func labelWidth(_ label: String) -> CGFloat {
        CGFloat(label.count) * labelAdvance
    }

    static func make(
        items: [Item],
        style: StatsStyle,
        showsLabels: Bool,
        compactAutomatically: Bool,
        maximumWidth: CGFloat = Budget.touchBarMaximumWidth
    ) -> StatsStripLayout {
        guard !items.isEmpty else {
            return StatsStripLayout(
                style: style, stepIndex: 0, showsLabels: false, entries: [], hidden: [], maximumWidth: maximumWidth
            )
        }
        let steps = steps(for: style)
        let lastIndex = compactAutomatically ? steps.count - 1 : 0
        for index in 0...lastIndex {
            let candidate = place(items, style: style, stepIndex: index, wantsLabels: showsLabels, maximumWidth: maximumWidth)
            if candidate.fits || index == lastIndex {
                return fitting(candidate, items: items, style: style, wantsLabels: showsLabels, compact: compactAutomatically)
            }
        }
        return place(items, style: style, stepIndex: 0, wantsLabels: showsLabels, maximumWidth: maximumWidth)
    }

    private static func fitting(
        _ candidate: StatsStripLayout,
        items: [Item],
        style: StatsStyle,
        wantsLabels: Bool,
        compact: Bool
    ) -> StatsStripLayout {
        guard compact, !candidate.fits else {
            return candidate
        }
        var kept = items
        var result = candidate
        while kept.count > 1 && !result.fits {
            kept.removeLast()
            result = place(kept, style: style, stepIndex: candidate.stepIndex, wantsLabels: wantsLabels, maximumWidth: candidate.maximumWidth)
        }
        let hidden = Array(items.dropFirst(kept.count)).map(\.metric)
        return StatsStripLayout(
            style: style,
            stepIndex: result.stepIndex,
            showsLabels: result.showsLabels,
            entries: result.entries,
            hidden: hidden,
            maximumWidth: candidate.maximumWidth
        )
    }

    private static func place(
        _ items: [Item],
        style: StatsStyle,
        stepIndex: Int,
        wantsLabels: Bool,
        maximumWidth: CGFloat
    ) -> StatsStripLayout {
        let step = steps(for: style)[stepIndex]
        let labels = wantsLabels && step.allowsLabels
        var entries: [Entry] = []
        var cursor = edgeInset
        for item in items {
            let width = cellWidth(for: item, style: style, step: step, showsLabel: labels)
            entries.append(Entry(metric: item.metric, kind: item.kind, originX: cursor, width: width, showsLabel: labels))
            cursor += width + step.spacing
        }
        return StatsStripLayout(
            style: style, stepIndex: stepIndex, showsLabels: labels, entries: entries, hidden: [], maximumWidth: maximumWidth
        )
    }

    private static func cellWidth(for item: Item, style: StatsStyle, step: Step, showsLabel: Bool) -> CGFloat {
        switch item.kind {
        case .text:
            return step.textWidth
        case .gauge:
            guard style == .aneis else {
                return step.gauge
            }
            return step.gauge + (showsLabel ? labelGap + labelWidth(item.label) : 0)
        }
    }
}
