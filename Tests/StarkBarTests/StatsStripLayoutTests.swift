import CoreGraphics
import XCTest
@testable import StarkBarCore

final class StatsStripLayoutTests: XCTestCase {
    private func items(_ metrics: [SystemMetric]) -> [StatsStripLayout.Item] {
        metrics.map { metric in
            let kind: StatsStripLayout.CellKind = metric == .network || metric == .fan ? .text : .gauge
            return StatsStripLayout.Item(metric: metric, kind: kind, label: metric.shortLabel)
        }
    }

    private let five: [SystemMetric] = [.cpu, .memory, .gpu, .storage, .temperature]

    private func make(
        _ metrics: [SystemMetric],
        style: StatsStyle = .aneis,
        labels: Bool = true,
        compact: Bool = true,
        maximum: CGFloat = StatsStripLayout.Budget.touchBarMaximumWidth
    ) -> StatsStripLayout {
        StatsStripLayout.make(
            items: items(metrics), style: style, showsLabels: labels, compactAutomatically: compact, maximumWidth: maximum
        )
    }

    func testFiveAgentsAndFiveMetricsFitTheUsefulTouchBar() {
        let agents = BarSlotLayout.make(forCount: 5).width
        for style in StatsStyle.allCases {
            for metrics in [five, SystemMetric.defaultOrder] {
                let layout = make(metrics, style: style)
                let total = agents + StatsStripLayout.Budget.touchBarItemSpacing + layout.width
                XCTAssertLessThanOrEqual(total, StatsStripLayout.Budget.touchBarUsableWidth, "\(style) \(metrics.count)")
                XCTAssertTrue(layout.fits)
                XCTAssertEqual(layout.stepIndex, 0, "cabe sem compactar")
                XCTAssertTrue(layout.hidden.isEmpty)
            }
        }
    }

    func testTheSafeBudgetIsDerivedFromTheUsableBarAndTheAgentItem() {
        let budget = StatsStripLayout.Budget.self
        let derived = budget.touchBarUsableWidth - BarSlotLayout.make(forCount: 5).width - budget.touchBarItemSpacing
        XCTAssertLessThanOrEqual(budget.touchBarMaximumWidth, derived - budget.touchBarSafetyMargin + 1)
        XCTAssertEqual(budget.touchBarMaximumWidth, 800)
    }

    func testNaturalWidthsAreExactAndPredictable() {
        let layout = make(five)
        let cells: [CGFloat] = five.map { metric in
            let label = StatsStripLayout.labelWidth(metric.shortLabel)
            return 32 + label
        }
        let total: CGFloat = cells.reduce(0, +)
        let expected: CGFloat = 4 + total + 40
        XCTAssertEqual(layout.width, expected, accuracy: 0.001)
        XCTAssertEqual(layout.size, CGSize(width: expected, height: 30))
        for (index, entry) in layout.entries.enumerated() {
            let before: CGFloat = cells.prefix(index).reduce(0, +)
            let gaps: CGFloat = 10 * CGFloat(index)
            XCTAssertEqual(entry.originX, 2 + before + gaps, accuracy: 0.001)
        }
        XCTAssertEqual(make(five), make(five))

        let bars = make(five, style: .barras)
        let barsExpected: CGFloat = 4 + 280 + 48
        XCTAssertEqual(bars.width, barsExpected, accuracy: 0.001)
    }

    func testWithoutLabelsRingsAreJustTheGaugeAndNeverCarryALabel() {
        let layout = make(five, labels: false)
        XCTAssertFalse(layout.showsLabels)
        XCTAssertTrue(layout.entries.allSatisfy { !$0.showsLabel && $0.width == 28 })
    }

    func testCompactModeDropsLabelsBeforeAnythingElse() {
        for style in StatsStyle.allCases {
            let natural = make(five, style: style)
            let layout = make(five, style: style, maximum: natural.width - 1)
            XCTAssertFalse(layout.showsLabels, "\(style)")
            XCTAssertEqual(layout.stepIndex, 1)
            XCTAssertTrue(layout.hidden.isEmpty)
            XCTAssertEqual(layout.visibleMetrics, five)
            XCTAssertTrue(layout.fits)
            XCTAssertLessThan(layout.width, natural.width)
            XCTAssertTrue(layout.isCompact)
        }
    }

    func testCompactModeShrinksTheGaugeBeforeHidingAnyMetric() {
        for style in StatsStyle.allCases {
            let steps = StatsStripLayout.steps(for: style)
            let limit = width(at: steps.count - 1, style: style)
            let layout = make(five, style: style, maximum: limit)
            XCTAssertTrue(layout.hidden.isEmpty, "\(style)")
            XCTAssertEqual(layout.visibleMetrics, five)
            XCTAssertEqual(layout.gaugeSize, steps[steps.count - 1].gauge)
            XCTAssertTrue(layout.fits)

            let middle = make(five, style: style, maximum: width(at: 2, style: style))
            XCTAssertEqual(middle.stepIndex, 2)
            XCTAssertEqual(middle.gaugeSize, steps[2].gauge)
            XCTAssertTrue(middle.hidden.isEmpty)
        }
    }

    private func width(at stepIndex: Int, style: StatsStyle) -> CGFloat {
        let steps = StatsStripLayout.steps(for: style)
        let step = steps[stepIndex]
        let cells = CGFloat(five.count) * step.gauge
        return 4 + cells + step.spacing * CGFloat(five.count - 1)
    }

    func testWidthsNeverGrowWhileCompacting() {
        for style in StatsStyle.allCases {
            var previous = CGFloat.greatestFiniteMagnitude
            for maximum in stride(from: CGFloat(900), through: 40, by: -20) {
                let layout = make(SystemMetric.defaultOrder, style: style, maximum: maximum)
                XCTAssertLessThanOrEqual(layout.width, previous + 0.001, "\(style) \(maximum)")
                previous = layout.width
                if layout.hidden.isEmpty {
                    XCTAssertTrue(layout.fits || layout.stepIndex == StatsStripLayout.steps(for: style).count - 1)
                }
            }
        }
    }

    func testOnlyTheTrailingMetricsAreHiddenAsALastResort() {
        let layout = make(five, maximum: 70)
        XCTAssertFalse(layout.hidden.isEmpty)
        XCTAssertEqual(layout.visibleMetrics + layout.hidden, five)
        XCTAssertFalse(layout.isEmpty)
        XCTAssertTrue(layout.fits)
        XCTAssertEqual(layout.visibleMetrics.first, .cpu)

        let hopeless = make(five, maximum: 1)
        XCTAssertEqual(hopeless.visibleMetrics, [.cpu])
        XCTAssertEqual(hopeless.hidden, [.memory, .gpu, .storage, .temperature])
    }

    func testTurningCompactOffKeepsTheNaturalLayoutAndNeverHides() {
        let layout = make(five, compact: false, maximum: 50)
        XCTAssertEqual(layout.stepIndex, 0)
        XCTAssertTrue(layout.hidden.isEmpty)
        XCTAssertEqual(layout.visibleMetrics, five)
        XCTAssertFalse(layout.fits)
        XCTAssertEqual(layout.width, make(five).width)
    }

    func testEntriesAreOrderedAndNeverOverlap() {
        for style in StatsStyle.allCases {
            let layout = make(SystemMetric.defaultOrder, style: style)
            var cursor: CGFloat = 0
            for entry in layout.entries {
                XCTAssertGreaterThanOrEqual(entry.originX, cursor)
                cursor = entry.originX + entry.width
            }
            XCTAssertEqual(layout.visibleMetrics, SystemMetric.defaultOrder)
        }
    }

    func testTextCellsKeepAFixedWidthAndGaugesFollowTheStyle() {
        let layout = make([.cpu, .network, .fan, .battery])
        XCTAssertEqual(layout.entry(for: .network)?.kind, .text)
        XCTAssertEqual(layout.entry(for: .network)?.width, StatsStripLayout.ringSteps[0].textWidth)
        XCTAssertEqual(layout.entry(for: .fan)?.width, StatsStripLayout.ringSteps[0].textWidth)
        XCTAssertEqual(layout.entry(for: .battery)?.kind, .gauge)
        let bars = make([.cpu, .network], style: .barras)
        XCTAssertEqual(bars.entry(for: .cpu)?.width, 56)
    }

    func testAnEmptyListProducesAnEmptyLayoutWithNoWidth() {
        let layout = make([])
        XCTAssertTrue(layout.isEmpty)
        XCTAssertEqual(layout.width, 0)
        XCTAssertEqual(layout.size, .zero)
        XCTAssertTrue(layout.fits)
    }

    func testTheHUDBudgetCompactsFiveMetricsWithoutHidingAny() {
        for style in StatsStyle.allCases {
            let layout = make(five, style: style, maximum: StatsStripLayout.Budget.hudMaximumWidth)
            XCTAssertTrue(layout.fits, "\(style)")
            XCTAssertTrue(layout.hidden.isEmpty)
        }
    }
}
