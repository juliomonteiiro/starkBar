import AppKit
import XCTest
@testable import StarkBarCore

@MainActor
final class SystemStatsStripViewTests: XCTestCase {
    private var windows: [NSWindow] = []

    private func makeStrip(
        _ stats: StatsPreferences = StatsFixtures.stats(),
        _ snapshot: MetricsSnapshot = StatsFixtures.calm,
        intensity: Double = 1,
        reducesMotion: Bool = false,
        inWindow: Bool = false,
        environment: HologramEnvironment? = nil
    ) throws -> SystemStatsStripView {
        if inWindow {
            try GraphicalSession.require()
        }
        let view = SystemStatsStripView(
            environment: environment ?? PresentationTestEnvironment.hologram(reducesMotion: reducesMotion)
        )
        view.apply(effectsIntensity: intensity)
        view.apply(stats: stats)
        view.apply(snapshot: snapshot)
        if inWindow {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 30), styleMask: [.borderless], backing: .buffered, defer: true)
            window.contentView = view
            windows.append(window)
        }
        return view
    }

    private func same(_ color: CGColor?, _ palette: PaletteColor) -> Bool {
        guard let color else {
            return false
        }
        return CFEqual(color, palette.cgColor())
    }

    func testUnavailableMetricsAreNotDrawn() throws {
        let snapshot = StatsFixtures.snapshot([
            .percent(.cpu, fraction: 0.2),
            .unavailable(.memory, .sensorMissing),
            .percent(.storage, fraction: 0.5),
            .unavailable(.temperature, .notSupportedOnThisMac)
        ])
        let strip = try makeStrip(StatsFixtures.stats(), snapshot)
        XCTAssertEqual(strip.displayedMetrics, [.cpu, .storage])
        XCTAssertEqual(Set(strip.gaugeLayers.keys), [.cpu, .storage])
        XCTAssertEqual(strip.activeGaugeCount, 2)

        strip.apply(snapshot: snapshot.replacing(.percent(.memory, fraction: 0.4)))
        XCTAssertEqual(strip.displayedMetrics, [.cpu, .memory, .storage])
        XCTAssertEqual(strip.activeGaugeCount, 3)

        strip.apply(snapshot: snapshot)
        XCTAssertEqual(strip.displayedMetrics, [.cpu, .storage])
        XCTAssertEqual(strip.gaugeLayers[.memory]?.root.isHidden, true)
        XCTAssertEqual(strip.activeGaugeCount, 2)
    }

    func testDisabledMetricsAndTheMasterSwitchHideEverything() throws {
        var stats = StatsFixtures.stats()
        stats.setOn(.cpu, false)
        let strip = try makeStrip(stats, StatsFixtures.calm)
        XCTAssertEqual(strip.displayedMetrics, [.memory, .gpu, .storage, .temperature])

        stats.isEnabled = false
        strip.apply(stats: stats)
        XCTAssertTrue(strip.isEmpty)
        XCTAssertEqual(strip.activeGaugeCount, 0)
        XCTAssertEqual(strip.intrinsicContentSize.width, 0)
        XCTAssertEqual(strip.frame.width, 0)
    }

    func testMetricOrderFollowsThePreferences() throws {
        var stats = StatsFixtures.stats()
        stats.moveMetric(at: 0, by: 2)
        let strip = try makeStrip(stats, StatsFixtures.calm)
        XCTAssertEqual(strip.displayedMetrics, [.gpu, .memory, .cpu, .storage, .temperature])
        let frames = strip.displayedMetrics.compactMap { strip.gaugeLayers[$0]?.root.frame.minX }
        XCTAssertEqual(frames, frames.sorted())
    }

    func testColorsFollowTheThresholdLevelAndStayCoherent() throws {
        let strip = try makeStrip(StatsFixtures.stats(), StatsFixtures.mixed)
        XCTAssertTrue(same(strip.ringLayer(for: .cpu)?.arcColor, StatsPalette.attention.core))
        XCTAssertTrue(same(strip.ringLayer(for: .memory)?.arcColor, StatsPalette.critical.core))
        XCTAssertTrue(same(strip.ringLayer(for: .gpu)?.arcColor, StatsPalette.calm.core))
        XCTAssertTrue(same(strip.ringLayer(for: .storage)?.arcColor, StatsPalette.attention.core))
        XCTAssertTrue(same(strip.ringLayer(for: .temperature)?.arcColor, StatsPalette.critical.core))

        strip.apply(snapshot: StatsFixtures.calm)
        XCTAssertTrue(strip.displayedMetrics.allSatisfy { same(strip.ringLayer(for: $0)?.arcColor, StatsPalette.calm.core) })

        let calm = StatsPalette.calm.core
        XCTAssertGreaterThan(calm.blue, calm.red)
        let attention = StatsPalette.attention.core
        XCTAssertGreaterThan(attention.red, attention.blue)
        XCTAssertGreaterThan(attention.green, attention.blue)
        let critical = StatsPalette.critical.core
        XCTAssertGreaterThan(critical.red, critical.green)
        XCTAssertGreaterThan(critical.red, critical.blue)
        for level in ThresholdLevel.allCases {
            let expected: [StatsColors] = [StatsPalette.calm, StatsPalette.attention, StatsPalette.critical]
            XCTAssertEqual(StatsPalette.colors(for: level), expected[level.rawValue])
        }
    }

    func testCustomThresholdsChangeTheColor() throws {
        var stats = StatsFixtures.stats()
        stats.setThresholds(MetricThresholds(attention: 20, critical: 30), for: .cpu)
        let strip = try makeStrip(stats, StatsFixtures.calm)
        XCTAssertTrue(same(strip.ringLayer(for: .cpu)?.arcColor, StatsPalette.attention.core))
        XCTAssertTrue(same(strip.ringLayer(for: .memory)?.arcColor, StatsPalette.calm.core))
    }

    func testBarsUseTheLevelColorOnEverySegment() throws {
        let strip = try makeStrip(StatsFixtures.stats(style: .barras), StatsFixtures.mixed)
        let segments = try XCTUnwrap(strip.barLayer(for: .memory)?.segmentLayers)
        XCTAssertTrue(segments.allSatisfy { same($0.backgroundColor, StatsPalette.critical.core) })
        let calm = try XCTUnwrap(strip.barLayer(for: .gpu)?.segmentLayers)
        XCTAssertTrue(calm.allSatisfy { same($0.backgroundColor, StatsPalette.calm.core) })
    }

    func testRingTextShowsTheFormattedValueAndShortLabel() throws {
        let strip = try makeStrip(StatsFixtures.stats(everything: true), StatsFixtures.everything)
        XCTAssertEqual(strip.ringLayer(for: .cpu)?.centerString, "37")
        XCTAssertEqual(strip.ringLayer(for: .gpu)?.centerString, "100")
        XCTAssertEqual(strip.ringLayer(for: .temperature)?.centerString, "61°")
        XCTAssertEqual(strip.ringLayer(for: .storage)?.labelString, Strings.Stats.metricShortLabel(.storage))
        XCTAssertEqual(strip.ringLayer(for: .battery)?.centerString, "82")
        XCTAssertEqual(strip.ringLayer(for: .battery)?.labelString, "BAT\(Strings.Stats.Strip.chargingMark)")
        XCTAssertEqual(strip.ringLayer(for: .cpu)?.isLabelVisible, true)

        var fahrenheit = StatsFixtures.stats(everything: true)
        fahrenheit.temperatureUnit = .fahrenheit
        strip.apply(stats: fahrenheit)
        XCTAssertEqual(strip.ringLayer(for: .temperature)?.centerString, "142°")
    }

    func testLabelsFollowThePreferenceAndTheCompactMode() throws {
        let strip = try makeStrip(StatsFixtures.stats(labels: false), StatsFixtures.calm)
        XCTAssertTrue(strip.displayedMetrics.allSatisfy { strip.ringLayer(for: $0)?.isLabelVisible == false })

        strip.apply(stats: StatsFixtures.stats(labels: true))
        XCTAssertTrue(strip.displayedMetrics.allSatisfy { strip.ringLayer(for: $0)?.isLabelVisible == true })

        strip.maximumWidth = strip.intrinsicContentSize.width - 1
        XCTAssertTrue(strip.displayedMetrics.allSatisfy { strip.ringLayer(for: $0)?.isLabelVisible == false })
        XCTAssertEqual(strip.displayedMetrics.count, 5)
        XCTAssertLessThanOrEqual(strip.intrinsicContentSize.width, strip.maximumWidth)
    }

    func testTextCellsShowNetworkRatesAndTheFan() throws {
        let strip = try makeStrip(StatsFixtures.stats(everything: true), StatsFixtures.everything)
        let network = try XCTUnwrap(strip.textLayer(for: .network))
        XCTAssertEqual(network.topString, "\(Strings.Stats.Strip.downloadArrow) 1,2 MB/s")
        XCTAssertEqual(network.bottomString, "\(Strings.Stats.Strip.uploadArrow) 312 KB/s")
        let fan = try XCTUnwrap(strip.textLayer(for: .fan))
        XCTAssertEqual(fan.topString, "FAN")
        XCTAssertEqual(fan.bottomString, "2450 RPM")
        XCTAssertTrue(fan.isTopVisible)

        strip.apply(stats: StatsFixtures.stats(labels: false, everything: true))
        XCTAssertFalse(try XCTUnwrap(strip.textLayer(for: .fan)).isTopVisible)
    }

    func testBarsLightSegmentsInProportionToTheReading() throws {
        let snapshot = StatsFixtures.snapshot([.percent(.cpu, fraction: 0.35), .percent(.memory, fraction: 1), .percent(.gpu, fraction: 0)])
        let strip = try makeStrip(StatsFixtures.stats(style: .barras), snapshot)
        let cpu = try XCTUnwrap(strip.barLayer(for: .cpu))
        XCTAssertEqual(cpu.litAmounts.map { ($0 * 100).rounded() / 100 }, [1, 1, 1, 0.5, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(cpu.valueString, "35%")
        XCTAssertEqual(strip.barLayer(for: .memory)?.litAmounts, Array(repeating: 1, count: 10))
        XCTAssertEqual(strip.barLayer(for: .gpu)?.litAmounts, Array(repeating: 0, count: 10))
        XCTAssertEqual(cpu.segmentLayers.count, StatsStripLayout.segmentCount)
        XCTAssertEqual(cpu.segmentLayers[0].opacity, 1, accuracy: 0.0001)
        XCTAssertEqual(cpu.segmentLayers[9].opacity, SegmentBarLayer.segmentOffOpacity, accuracy: 0.0001)
        XCTAssertEqual(strip.barLayer(for: .battery)?.litAmounts, nil)
    }

    func testStyleSwitchReplacesThePoolWithoutLeavingOldLayers() throws {
        let strip = try makeStrip(StatsFixtures.stats(style: .aneis), StatsFixtures.calm)
        let ringCount = strip.totalLayerCount
        strip.apply(stats: StatsFixtures.stats(style: .barras))
        XCTAssertNil(strip.ringLayer(for: .cpu))
        XCTAssertNotNil(strip.barLayer(for: .cpu))
        let reference = try makeStrip(StatsFixtures.stats(style: .barras), StatsFixtures.calm)
        XCTAssertEqual(strip.totalLayerCount, reference.totalLayerCount)
        strip.apply(stats: StatsFixtures.stats(style: .aneis))
        XCTAssertEqual(strip.totalLayerCount, ringCount)
    }

    func testLayerCountStaysFixedAfterManyUpdates() throws {
        for style in StatsStyle.allCases {
            let stats = StatsFixtures.stats(style: style, everything: true)
            let strip = try makeStrip(stats, StatsFixtures.everything, inWindow: true)
            let baseline = strip.totalLayerCount
            XCTAssertEqual(strip.gaugeLayers.count, SystemMetric.allCases.count)
            for step in 0..<80 {
                let fraction = Double((step * 37) % 101) / 100
                var readings: [MetricReading] = [
                    .percent(.cpu, fraction: fraction), .percent(.memory, fraction: 1 - fraction),
                    .percent(.gpu, fraction: fraction / 2), .percent(.storage, fraction: 0.5),
                    .temperature(celsius: 40 + fraction * 60),
                    .network(downloadBytesPerSecond: fraction * 5_000_000, uploadBytesPerSecond: 1_000),
                    .battery(fraction: fraction, isCharging: step.isMultiple(of: 2)), .fan(rpm: 2_000 + fraction * 2_000)
                ]
                if step.isMultiple(of: 7) {
                    readings.removeFirst(2)
                }
                strip.apply(snapshot: StatsFixtures.snapshot(readings))
                XCTAssertEqual(strip.totalLayerCount, baseline, "\(style) passo \(step)")
            }
            strip.apply(snapshot: StatsFixtures.everything)
            XCTAssertEqual(strip.totalLayerCount, baseline)
            XCTAssertEqual(strip.gaugeLayers.count, SystemMetric.allCases.count)
        }
    }

    func testLayoutNotificationsOnlyFireWhenTheSetOfCellsChanges() throws {
        let strip = try makeStrip(StatsFixtures.stats(), StatsFixtures.calm)
        var notifications = 0
        strip.onLayoutChange = { _ in notifications += 1 }
        strip.apply(snapshot: StatsFixtures.mixed)
        XCTAssertEqual(notifications, 0)
        strip.apply(snapshot: StatsFixtures.mixed.replacing(.unavailable(.gpu, .sensorMissing)))
        XCTAssertEqual(notifications, 1)
        XCTAssertEqual(strip.frame.width, strip.intrinsicContentSize.width)
        strip.apply(stats: StatsFixtures.stats(labels: false))
        XCTAssertEqual(notifications, 2)
    }

    func testIntensityZeroRemovesGlowSweepPulseAndValueAnimation() throws {
        let off = try makeStrip(StatsFixtures.stats(), StatsFixtures.calm, intensity: 0, inWindow: true)
        off.apply(snapshot: StatsFixtures.mixed)
        off.apply(snapshot: StatsFixtures.calm)
        XCTAssertEqual(off.animationCount, 0)
        for metric in off.displayedMetrics {
            let ring = try XCTUnwrap(off.ringLayer(for: metric))
            XCTAssertTrue(ring.haloLayer.isHidden, "\(metric)")
            XCTAssertTrue(ring.sweepLayer.isHidden)
        }

        let bars = try makeStrip(StatsFixtures.stats(style: .barras), StatsFixtures.mixed, intensity: 0, inWindow: true)
        bars.apply(snapshot: StatsFixtures.calm)
        XCTAssertEqual(bars.animationCount, 0)
        XCTAssertTrue(bars.displayedMetrics.allSatisfy { bars.barLayer(for: $0)?.glowLayer.isHidden == true })
        XCTAssertTrue(bars.displayedMetrics.allSatisfy { bars.barLayer(for: $0)?.sweepLayer.isHidden == true })

        let on = try makeStrip(StatsFixtures.stats(), StatsFixtures.mixed, intensity: 1, inWindow: true)
        XCTAssertGreaterThan(on.animationCount, 0)
        XCTAssertTrue(on.displayedMetrics.allSatisfy { on.ringLayer(for: $0)?.haloLayer.isHidden == false })
        XCTAssertTrue(on.displayedMetrics.allSatisfy { on.ringLayer(for: $0)?.sweepLayer.animation(forKey: StatsAnimationKey.sweep) != nil })
    }

    func testIntensityScalesTheGlowAlpha() throws {
        let strong = try makeStrip(StatsFixtures.stats(), StatsFixtures.calm, intensity: 1)
        let faint = try makeStrip(StatsFixtures.stats(), StatsFixtures.calm, intensity: 0.4)
        let strongAlpha = try XCTUnwrap(strong.ringLayer(for: .cpu)?.haloLayer.strokeColor?.alpha)
        let faintAlpha = try XCTUnwrap(faint.ringLayer(for: .cpu)?.haloLayer.strokeColor?.alpha)
        XCTAssertEqual(faintAlpha / strongAlpha, 0.4, accuracy: 0.001)
        XCTAssertFalse(try XCTUnwrap(faint.ringLayer(for: .cpu)).haloLayer.isHidden)
    }

    func testCriticalReadingsPulseOnlyWhileMotionIsAllowed() throws {
        let strip = try makeStrip(StatsFixtures.stats(), StatsFixtures.mixed, inWindow: true)
        let memory = try XCTUnwrap(strip.ringLayer(for: .memory))
        XCTAssertNotNil(memory.arcLayer.superlayer?.animation(forKey: StatsAnimationKey.pulse))
        let calm = try XCTUnwrap(strip.ringLayer(for: .gpu))
        XCTAssertNil(calm.arcLayer.superlayer?.animation(forKey: StatsAnimationKey.pulse))

        strip.apply(snapshot: StatsFixtures.calm)
        XCTAssertNil(memory.arcLayer.superlayer?.animation(forKey: StatsAnimationKey.pulse))

        strip.apply(snapshot: StatsFixtures.mixed)
        XCTAssertNotNil(memory.arcLayer.superlayer?.animation(forKey: StatsAnimationKey.pulse))
        strip.refreshMotion(reducesMotion: true)
        XCTAssertNil(memory.arcLayer.superlayer?.animation(forKey: StatsAnimationKey.pulse))
        XCTAssertEqual(strip.animationCount, 0)
    }

    func testReducedMotionHasNoSweepPulseOrValueAnimation() throws {
        let strip = try makeStrip(StatsFixtures.stats(), StatsFixtures.calm, reducesMotion: true, inWindow: true)
        strip.apply(snapshot: StatsFixtures.mixed)
        strip.apply(snapshot: StatsFixtures.calm)
        XCTAssertEqual(strip.animationCount, 0)
        XCTAssertTrue(strip.displayedMetrics.allSatisfy { strip.ringLayer(for: $0)?.sweepLayer.isHidden == true })
        XCTAssertTrue(strip.displayedMetrics.allSatisfy { strip.ringLayer(for: $0)?.haloLayer.isHidden == false })

        let bars = try makeStrip(StatsFixtures.stats(style: .barras), StatsFixtures.calm, reducesMotion: true, inWindow: true)
        bars.apply(snapshot: StatsFixtures.mixed)
        XCTAssertEqual(bars.animationCount, 0)
    }

    func testValueChangesAnimateOnlyTheReadingsThatChanged() throws {
        let strip = try makeStrip(StatsFixtures.stats(), StatsFixtures.calm, inWindow: true)
        XCTAssertTrue(strip.displayedMetrics.allSatisfy { strip.ringLayer(for: $0)?.arcLayer.animation(forKey: StatsAnimationKey.value) == nil })

        strip.apply(snapshot: StatsFixtures.calm.replacing(.percent(.cpu, fraction: 0.6)))
        let animation = try XCTUnwrap(strip.ringLayer(for: .cpu)?.arcLayer.animation(forKey: StatsAnimationKey.value) as? CABasicAnimation)
        XCTAssertEqual(animation.keyPath, "strokeEnd")
        XCTAssertEqual(animation.toValue as? Double, 0.6)
        XCTAssertLessThanOrEqual(animation.duration, 0.5)
        XCTAssertEqual(strip.ringLayer(for: .cpu)?.strokeEnd, 0.6)
        for metric in [SystemMetric.memory, .gpu, .storage, .temperature] {
            XCTAssertNil(strip.ringLayer(for: metric)?.arcLayer.animation(forKey: StatsAnimationKey.value), "\(metric)")
        }
    }

    func testLevelChangesAnimateTheArcColor() throws {
        let strip = try makeStrip(StatsFixtures.stats(), StatsFixtures.calm, inWindow: true)
        strip.apply(snapshot: StatsFixtures.calm.replacing(.percent(.cpu, fraction: 0.95)))
        XCTAssertNotNil(strip.ringLayer(for: .cpu)?.arcLayer.animation(forKey: StatsAnimationKey.color))
        XCTAssertNil(strip.ringLayer(for: .memory)?.arcLayer.animation(forKey: StatsAnimationKey.color))
    }

    func testBarSegmentsAnimateOnlyWhereTheirAmountChanged() throws {
        let strip = try makeStrip(StatsFixtures.stats(style: .barras), StatsFixtures.snapshot([.percent(.cpu, fraction: 0.3), .percent(.memory, fraction: 0.3)]), inWindow: true)
        strip.apply(snapshot: StatsFixtures.snapshot([.percent(.cpu, fraction: 0.5), .percent(.memory, fraction: 0.3)]))
        let cpu = try XCTUnwrap(strip.barLayer(for: .cpu)).segmentLayers
        let animated = cpu.enumerated().filter { $0.element.animation(forKey: StatsAnimationKey.value) != nil }.map(\.offset)
        XCTAssertEqual(animated, [3, 4])
        XCTAssertTrue(try XCTUnwrap(strip.barLayer(for: .memory)).segmentLayers.allSatisfy { $0.animation(forKey: StatsAnimationKey.value) == nil })
    }

    func testSuspendingTheVisibilityStopsAndResumesTheLoops() throws {
        try GraphicalSession.require()
        let workspace = NotificationCenter()
        let environment = HologramEnvironment(
            motion: FakeMotionPreference(reducesMotion: false),
            windowNotifications: NotificationCenter(),
            workspaceNotifications: workspace,
            isWindowVisible: { _ in true }
        )
        let strip = try makeStrip(StatsFixtures.stats(), StatsFixtures.mixed, inWindow: true, environment: environment)
        XCTAssertGreaterThan(strip.animationCount, 0)
        workspace.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
        XCTAssertEqual(strip.animationCount, 0)
        workspace.post(name: NSWorkspace.screensDidWakeNotification, object: nil)
        XCTAssertGreaterThan(strip.animationCount, 0)
    }

    func testViewsOutsideAWindowNeverAnimate() throws {
        let strip = try makeStrip(StatsFixtures.stats(), StatsFixtures.mixed)
        strip.apply(snapshot: StatsFixtures.calm)
        XCTAssertEqual(strip.animationCount, 0)
    }

    func testZoomRaisesTheTextRasterScale() throws {
        let strip = try makeStrip(StatsFixtures.stats(), StatsFixtures.calm)
        let base = try XCTUnwrap(strip.ringLayer(for: .cpu)?.textContentsScale)
        strip.contentsZoom = 3
        XCTAssertEqual(try XCTUnwrap(strip.ringLayer(for: .cpu)?.textContentsScale), base * 3, accuracy: 0.001)
    }

    func testAccessibilityDescribesOnlyWhatIsDrawn() throws {
        let strip = try makeStrip(StatsFixtures.stats(), StatsFixtures.snapshot([.percent(.cpu, fraction: 0.23), .unavailable(.memory, .sensorMissing)]))
        let label = try XCTUnwrap(strip.accessibilityLabel())
        XCTAssertTrue(label.contains("CPU 23%"))
        XCTAssertFalse(label.contains(Strings.Stats.metricName(.memory)))
        XCTAssertTrue(label.hasPrefix(Strings.Stats.Strip.accessibilityLabel))
        XCTAssertEqual(strip.toolTip, label)
    }

    func testIntrinsicSizeMatchesTheLayoutAndTheTouchBarHeight() throws {
        let strip = try makeStrip(StatsFixtures.stats(), StatsFixtures.calm)
        XCTAssertEqual(strip.intrinsicContentSize, NSSize(width: strip.currentLayout.width, height: 30))
        XCTAssertEqual(strip.frame.size, strip.intrinsicContentSize)
        XCTAssertLessThanOrEqual(strip.intrinsicContentSize.width, StatsStripLayout.Budget.touchBarMaximumWidth)
    }
}

final class StatsReadoutTests: XCTestCase {
    func testMenuTitlesUseTheFormattedText() {
        let readings = StatsFixtures.everything
        func title(_ metric: SystemMetric, unit: TemperatureUnit = .celsius) -> String {
            StatsReadout.menuTitle(for: readings.reading(for: metric), temperatureUnit: unit)
        }
        XCTAssertEqual(title(.cpu), "CPU: 37%")
        XCTAssertEqual(title(.memory), "Memória RAM: 66%")
        XCTAssertEqual(title(.temperature), "Temperatura: 61°C")
        XCTAssertEqual(title(.temperature, unit: .fahrenheit), "Temperatura: 142°F")
        XCTAssertEqual(title(.network), "Rede: ↓ 1,2 MB/s  ↑ 312 KB/s")
        XCTAssertEqual(title(.fan), "Ventoinha: 2450 RPM")
        XCTAssertEqual(title(.battery), "Bateria: 82% ⚡")
    }

    func testDisplayedFollowsOrderEnabledAndAvailability() {
        var stats = StatsFixtures.stats(everything: true)
        stats.setOn(.network, false)
        let snapshot = StatsFixtures.everything.replacing(.unavailable(.fan, .sensorMissing))
        XCTAssertEqual(
            StatsReadout.displayed(stats: stats, snapshot: snapshot).map(\.metric),
            [.cpu, .memory, .gpu, .storage, .temperature, .battery]
        )
        stats.isEnabled = false
        XCTAssertTrue(StatsReadout.displayed(stats: stats, snapshot: snapshot).isEmpty)
        XCTAssertTrue(StatsReadout.displayed(stats: StatsFixtures.stats(), snapshot: .empty(at: Date())).isEmpty)
    }

    func testCenterTextDropsUnitSuffixes() {
        let snapshot = StatsFixtures.everything
        XCTAssertEqual(StatsReadout.centerText(for: snapshot.reading(for: .cpu), temperatureUnit: .celsius), "37")
        XCTAssertEqual(StatsReadout.centerText(for: snapshot.reading(for: .temperature), temperatureUnit: .celsius), "61°")
        XCTAssertEqual(StatsReadout.centerText(for: snapshot.reading(for: .temperature), temperatureUnit: .fahrenheit), "142°")
        XCTAssertEqual(StatsReadout.centerText(for: snapshot.reading(for: .battery), temperatureUnit: .celsius), "82")
        XCTAssertEqual(StatsReadout.centerText(for: snapshot.reading(for: .fan), temperatureUnit: .celsius), "2450 RPM")
        XCTAssertEqual(StatsReadout.centerText(for: .unavailable(.cpu, .sensorMissing), temperatureUnit: .celsius), StatsFormatting.placeholder)
    }

    func testGaugeVersusTextKindDependsOnANormalizedValue() {
        let snapshot = StatsFixtures.everything
        XCTAssertEqual(StatsReadout.kind(for: snapshot.reading(for: .cpu)), .gauge)
        XCTAssertEqual(StatsReadout.kind(for: snapshot.reading(for: .network)), .text)
        XCTAssertEqual(StatsReadout.kind(for: snapshot.reading(for: .fan)), .text)
        XCTAssertEqual(StatsReadout.kind(for: .fan(rpm: 2_000, maximumRPM: 6_000)), .gauge)
    }
}
