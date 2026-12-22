import XCTest
@testable import StarkBarCore

final class StatsCoreTests: XCTestCase {
    private let epoch = Date(timeIntervalSince1970: 1_800_000_000)

    func testMetricRawValuesAndOrderAreStable() {
        XCTAssertEqual(
            SystemMetric.allCases.map(\.rawValue),
            ["cpu", "memory", "gpu", "storage", "temperature", "network", "battery", "fan"]
        )
        XCTAssertEqual(SystemMetric.defaultOrder, SystemMetric.allCases)
        XCTAssertEqual(Set(SystemMetric.defaultOrder).count, SystemMetric.allCases.count)
        for metric in SystemMetric.allCases {
            XCTAssertEqual(SystemMetric(rawValue: metric.rawValue), metric)
            XCTAssertFalse(metric.displayName.isEmpty)
            XCTAssertFalse(metric.shortLabel.isEmpty)
        }
        let data = try? JSONEncoder().encode([SystemMetric.cpu, .temperature])
        XCTAssertEqual(data.map { String(decoding: $0, as: UTF8.self) }, #"["cpu","temperature"]"#)
    }

    func testDefaultEnabledMetrics() {
        XCTAssertEqual(SystemMetric.enabledByDefault, [.cpu, .memory, .gpu, .storage, .temperature])
        XCTAssertEqual(SystemMetric.allCases.filter(\.isEnabledByDefault), [.cpu, .memory, .gpu, .storage, .temperature])
        XCTAssertFalse(SystemMetric.network.isEnabledByDefault)
        XCTAssertFalse(SystemMetric.battery.isEnabledByDefault)
        XCTAssertFalse(SystemMetric.fan.isEnabledByDefault)
    }

    func testUnavailableReasonsHaveMessagesAndStableRawValues() {
        XCTAssertEqual(
            MetricUnavailableReason.allCases.map(\.rawValue),
            ["sensorMissing", "notSupportedOnThisMac", "permissionDenied", "notYetSampled", "disabled"]
        )
        let messages = MetricUnavailableReason.allCases.map(\.message)
        XCTAssertEqual(Set(messages).count, messages.count)
        XCTAssertTrue(messages.allSatisfy { !$0.isEmpty })
    }

    func testReadingsNormalizeAndClamp() throws {
        let cpu = MetricReading.percent(.cpu, fraction: 1.4)
        XCTAssertEqual(cpu.value?.raw, 100)
        XCTAssertEqual(cpu.normalized, 1)
        XCTAssertEqual(MetricReading.percent(.cpu, fraction: -2).normalized, 0)
        XCTAssertEqual(MetricReading.percent(.cpu, fraction: .nan).unavailableReason, .sensorMissing)

        let temperature = MetricReading.temperature(celsius: 65)
        XCTAssertEqual(temperature.value?.unit, .celsius)
        XCTAssertEqual(try XCTUnwrap(temperature.normalized), 0.5, accuracy: 0.0001)
        XCTAssertEqual(MetricReading.temperature(celsius: 300).normalized, 1)
        XCTAssertEqual(MetricReading.temperature(celsius: -50).normalized, 0)

        let network = MetricReading.network(downloadBytesPerSecond: 2_000, uploadBytesPerSecond: 500)
        XCTAssertNil(network.normalized)
        XCTAssertEqual(network.value?.raw, 2_000)
        XCTAssertEqual(network.value?.secondaryRaw, 500)

        let battery = MetricReading.battery(fraction: 0.8, isCharging: true)
        XCTAssertEqual(battery.value?.isCharging, true)
        XCTAssertEqual(try XCTUnwrap(battery.value?.raw), 80, accuracy: 0.0001)

        XCTAssertNil(MetricReading.fan(rpm: 1_800).normalized)
        XCTAssertEqual(try XCTUnwrap(MetricReading.fan(rpm: 1_500, maximumRPM: 6_000).normalized), 0.25, accuracy: 0.0001)
        XCTAssertNil(MetricReading.fan(rpm: 1_500, maximumRPM: 0).normalized)
    }

    func testUnavailableReadingsCarryTheReason() {
        let reading = MetricReading.unavailable(.fan, .notSupportedOnThisMac)
        XCTAssertFalse(reading.isAvailable)
        XCTAssertNil(reading.value)
        XCTAssertNil(reading.normalized)
        XCTAssertEqual(reading.unavailableReason, .notSupportedOnThisMac)
        XCTAssertNil(MetricReading.percent(.cpu, fraction: 0.2).unavailableReason)
    }

    func testSnapshotFallsBackToNotYetSampledAndKeepsFirstDuplicate() {
        let snapshot = MetricsSnapshot(timestamp: epoch, readings: [
            .percent(.cpu, fraction: 0.3),
            .percent(.cpu, fraction: 0.9),
            .unavailable(.gpu, .sensorMissing)
        ])
        XCTAssertEqual(snapshot.reading(for: .cpu).value?.raw ?? 0, 30, accuracy: 0.0001)
        XCTAssertEqual(snapshot.reading(for: .memory).unavailableReason, .notYetSampled)
        XCTAssertEqual(snapshot.availableReadings.map(\.metric), [.cpu])
        XCTAssertEqual(snapshot.unavailableReadings.map(\.metric), [.gpu])
        XCTAssertTrue(snapshot.contains(.gpu))
        XCTAssertFalse(snapshot.contains(.fan))
        XCTAssertEqual(MetricsSnapshot.empty(at: epoch).availableReadings, [])
        XCTAssertEqual(snapshot.replacing(.percent(.memory, fraction: 0.5)).reading(for: .memory).normalized, 0.5)
    }

    func testSampleAllMarksUnrequestedMetricsAsDisabledAndSamplesEachOnce() {
        let sampler = FakeMetricsSampler(readings: [.percent(.cpu, fraction: 0.5), .temperature(celsius: 70)])
        let snapshot = sampler.sampleAll([.cpu, .temperature, .cpu, .fan], at: epoch)
        XCTAssertEqual(snapshot.timestamp, epoch)
        XCTAssertEqual(sampler.requestedMetrics, [.cpu, .temperature, .fan])
        XCTAssertEqual(snapshot.reading(for: .cpu).normalized, 0.5)
        XCTAssertEqual(snapshot.reading(for: .temperature).value?.raw, 70)
        XCTAssertEqual(snapshot.reading(for: .fan).unavailableReason, .sensorMissing)
        XCTAssertEqual(snapshot.reading(for: .gpu).unavailableReason, .disabled)
        XCTAssertEqual(snapshot.reading(for: .battery).unavailableReason, .disabled)
    }

    func testHistoryKeepsOnlyTheLatestPointsAndWrapsAround() {
        var history = MetricsHistory(capacity: 3)
        for step in 1...5 {
            history.record(.percent(.cpu, fraction: Double(step) / 10), at: epoch.addingTimeInterval(Double(step)))
        }
        XCTAssertEqual(history.capacity, 3)
        XCTAssertEqual(history.count(for: .cpu), 3)
        XCTAssertEqual(history.points(for: .cpu).map(\.raw), [30, 40, 50])
        XCTAssertEqual(history.points(for: .cpu).map(\.timestamp), [3, 4, 5].map { epoch.addingTimeInterval($0) })
        XCTAssertEqual(history.latest(for: .cpu)?.raw, 50)
        XCTAssertEqual(history.points(for: .cpu, last: 2).map(\.raw), [40, 50])
        XCTAssertEqual(history.points(for: .cpu, last: 99).count, 3)
        XCTAssertEqual(history.points(for: .cpu, last: 0), [])
        XCTAssertEqual(history.points(for: .memory), [])
    }

    func testHistoryBeforeFillingAndAfterExactlyFilling() {
        var history = MetricsHistory(capacity: 4)
        history.record(.percent(.gpu, fraction: 0.1), at: epoch)
        history.record(.percent(.gpu, fraction: 0.2), at: epoch)
        XCTAssertEqual(history.points(for: .gpu).map(\.raw), [10, 20])
        history.record(.percent(.gpu, fraction: 0.3), at: epoch)
        history.record(.percent(.gpu, fraction: 0.4), at: epoch)
        XCTAssertEqual(history.points(for: .gpu).map(\.raw), [10, 20, 30, 40])
        history.record(.percent(.gpu, fraction: 0.5), at: epoch)
        XCTAssertEqual(history.points(for: .gpu).map(\.raw), [20, 30, 40, 50])
    }

    func testHistoryMovingAverageAndRecentValues() throws {
        var history = MetricsHistory(capacity: 5)
        XCTAssertNil(history.movingAverageNormalized(for: .cpu, window: 3))
        for fraction in [0.2, 0.4, 0.6, 0.8] {
            history.record(.percent(.cpu, fraction: fraction), at: epoch)
        }
        XCTAssertEqual(try XCTUnwrap(history.movingAverageNormalized(for: .cpu, window: 2)), 0.7, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(history.movingAverageNormalized(for: .cpu, window: 10)), 0.5, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(history.movingAverageRaw(for: .cpu, window: 2)), 70, accuracy: 0.0001)
        XCTAssertEqual(history.recentNormalized(for: .cpu, count: 3), [0.4, 0.6, 0.8])
        XCTAssertNil(history.movingAverageNormalized(for: .cpu, window: 0))
    }

    func testHistorySkipsUnavailableReadingsAndRecordsSnapshots() {
        var history = MetricsHistory(capacity: 4)
        history.record(.unavailable(.cpu, .sensorMissing), at: epoch)
        XCTAssertEqual(history.count(for: .cpu), 0)
        let snapshot = MetricsSnapshot(timestamp: epoch, readings: [
            .percent(.cpu, fraction: 0.5),
            .network(downloadBytesPerSecond: 10, uploadBytesPerSecond: 1),
            .unavailable(.gpu, .disabled)
        ])
        history.record(snapshot)
        XCTAssertEqual(history.count(for: .cpu), 1)
        XCTAssertEqual(history.count(for: .network), 1)
        XCTAssertEqual(history.count(for: .gpu), 0)
        XCTAssertEqual(history.recentNormalized(for: .network, count: 5), [])
        history.clear(.cpu)
        XCTAssertEqual(history.count(for: .cpu), 0)
        XCTAssertEqual(history.count(for: .network), 1)
        history.clear()
        XCTAssertEqual(history.count(for: .network), 0)
    }

    func testHistoryCapacityIsClamped() {
        XCTAssertEqual(MetricsHistory(capacity: 0).capacity, 1)
        XCTAssertEqual(MetricsHistory(capacity: -5).capacity, 1)
        XCTAssertEqual(MetricsHistory(capacity: 1_000_000).capacity, 3_600)
        var single = MetricsHistory(capacity: 1)
        single.record(.percent(.cpu, fraction: 0.1), at: epoch)
        single.record(.percent(.cpu, fraction: 0.9), at: epoch)
        XCTAssertEqual(single.points(for: .cpu).map(\.raw), [90])
    }

    func testDefaultThresholds() {
        let policy = ThresholdPolicy.standard
        let expected: [(SystemMetric, Double, Double)] = [
            (.cpu, 70, 90), (.memory, 75, 90), (.gpu, 70, 90), (.storage, 85, 95), (.temperature, 75, 90)
        ]
        for (metric, attention, critical) in expected {
            XCTAssertEqual(policy.thresholds(for: metric), MetricThresholds(attention: attention, critical: critical), "\(metric)")
        }
        for metric in [SystemMetric.network, .battery, .fan] {
            XCTAssertNil(policy.thresholds(for: metric))
        }
    }

    func testLevelsFollowTheBoundaries() {
        let policy = ThresholdPolicy.standard
        XCTAssertEqual(policy.level(for: .percent(.cpu, fraction: 0.69)), .calm)
        XCTAssertEqual(policy.level(for: .percent(.cpu, fraction: 0.70)), .attention)
        XCTAssertEqual(policy.level(for: .percent(.cpu, fraction: 0.89)), .attention)
        XCTAssertEqual(policy.level(for: .percent(.cpu, fraction: 0.90)), .critical)
        XCTAssertEqual(policy.level(for: .percent(.storage, fraction: 0.86)), .attention)
        XCTAssertEqual(policy.level(for: .percent(.storage, fraction: 0.96)), .critical)
        XCTAssertEqual(policy.level(for: .temperature(celsius: 74.9)), .calm)
        XCTAssertEqual(policy.level(for: .temperature(celsius: 75)), .attention)
        XCTAssertEqual(policy.level(for: .temperature(celsius: 95)), .critical)
        XCTAssertEqual(policy.level(for: .unavailable(.cpu, .disabled)), .calm)
        XCTAssertEqual(policy.level(for: .network(downloadBytesPerSecond: 9e9, uploadBytesPerSecond: 9e9)), .calm)
        XCTAssertEqual(policy.level(for: .battery(fraction: 0.01, isCharging: false)), .calm)
        XCTAssertLessThan(ThresholdLevel.calm, ThresholdLevel.attention)
        XCTAssertLessThan(ThresholdLevel.attention, ThresholdLevel.critical)
    }

    func testCustomThresholdsAreUsed() {
        let policy = ThresholdPolicy.standard.setting(MetricThresholds(attention: 30, critical: 50), for: .cpu)
        XCTAssertEqual(policy.level(for: .percent(.cpu, fraction: 0.35)), .attention)
        XCTAssertEqual(policy.level(for: .percent(.cpu, fraction: 0.5)), .critical)
        XCTAssertEqual(policy.level(for: .percent(.memory, fraction: 0.5)), .calm)
    }

    func testInvertedAndOutOfRangeThresholdsAreFixed() {
        XCTAssertEqual(MetricThresholds(attention: 90, critical: 70).sanitized(for: .cpu), MetricThresholds(attention: 70, critical: 90))
        XCTAssertEqual(MetricThresholds(attention: 80, critical: 80).sanitized(for: .cpu), MetricThresholds(attention: 80, critical: 81))
        XCTAssertEqual(MetricThresholds(attention: 100, critical: 100).sanitized(for: .cpu), MetricThresholds(attention: 99, critical: 100))
        XCTAssertEqual(MetricThresholds(attention: -5, critical: 500).sanitized(for: .memory), MetricThresholds(attention: 1, critical: 100))
        XCTAssertEqual(MetricThresholds(attention: 10, critical: 500).sanitized(for: .temperature), MetricThresholds(attention: 30, critical: 120))
        XCTAssertEqual(MetricThresholds(attention: .nan, critical: .infinity).sanitized(for: .storage), MetricThresholds(attention: 85, critical: 95))
        let policy = ThresholdPolicy(thresholds: [.gpu: MetricThresholds(attention: 95, critical: 60)])
        let gpu = policy.thresholds(for: .gpu)
        XCTAssertEqual(gpu, MetricThresholds(attention: 60, critical: 95))
        XCTAssertTrue((gpu?.attention ?? 1) < (gpu?.critical ?? 0))
    }

    func testPercentFormatting() {
        XCTAssertEqual(StatsFormatting.percent(fraction: 0.42), "42%")
        XCTAssertEqual(StatsFormatting.percent(fraction: 0.426), "43%")
        XCTAssertEqual(StatsFormatting.percent(fraction: 0), "0%")
        XCTAssertEqual(StatsFormatting.percent(fraction: 1.7), "100%")
        XCTAssertEqual(StatsFormatting.percent(fraction: -1), "0%")
        XCTAssertEqual(StatsFormatting.percent(fraction: .nan), "—")
        XCTAssertEqual(StatsFormatting.percent(points: 7.4), "7%")
        XCTAssertEqual(StatsFormatting.percent(points: 250), "100%")
    }

    func testTemperatureFormatting() {
        XCTAssertEqual(StatsFormatting.temperature(celsius: 63.4, unit: .celsius), "63°C")
        XCTAssertEqual(StatsFormatting.temperature(celsius: 63.5, unit: .celsius), "64°C")
        XCTAssertEqual(StatsFormatting.temperature(celsius: 63, unit: .fahrenheit), "145°F")
        XCTAssertEqual(StatsFormatting.temperature(celsius: 0, unit: .fahrenheit), "32°F")
        XCTAssertEqual(StatsFormatting.temperature(celsius: 100, unit: .fahrenheit), "212°F")
        XCTAssertEqual(StatsFormatting.temperature(celsius: -10, unit: .celsius), "-10°C")
        XCTAssertEqual(StatsFormatting.temperature(celsius: .infinity, unit: .celsius), "—")
        XCTAssertEqual(TemperatureUnit.allCases.map(\.rawValue), ["celsius", "fahrenheit"])
    }

    func testNetworkRateFormatting() {
        XCTAssertEqual(StatsFormatting.networkRate(bytesPerSecond: 0), "0 KB/s")
        XCTAssertEqual(StatsFormatting.networkRate(bytesPerSecond: 30), "0 KB/s")
        XCTAssertEqual(StatsFormatting.networkRate(bytesPerSecond: -5), "0 KB/s")
        XCTAssertEqual(StatsFormatting.networkRate(bytesPerSecond: 1_500), "1,5 KB/s")
        XCTAssertEqual(StatsFormatting.networkRate(bytesPerSecond: 512_000), "512 KB/s")
        XCTAssertEqual(StatsFormatting.networkRate(bytesPerSecond: 999_700), "1,0 MB/s")
        XCTAssertEqual(StatsFormatting.networkRate(bytesPerSecond: 2_400_000), "2,4 MB/s")
        XCTAssertEqual(StatsFormatting.networkRate(bytesPerSecond: 45_000_000), "45 MB/s")
        XCTAssertEqual(StatsFormatting.networkRate(bytesPerSecond: 1_250_000_000), "1,3 GB/s")
        XCTAssertEqual(StatsFormatting.networkRate(bytesPerSecond: .nan), "—")
    }

    func testRPMAndBatteryFormatting() {
        XCTAssertEqual(StatsFormatting.rpm(1_849.6), "1850 RPM")
        XCTAssertEqual(StatsFormatting.rpm(0), "0 RPM")
        XCTAssertEqual(StatsFormatting.rpm(-3), "0 RPM")
        XCTAssertEqual(StatsFormatting.battery(fraction: 0.8, isCharging: false), "80%")
        XCTAssertEqual(StatsFormatting.battery(fraction: 0.8, isCharging: true), "80% ⚡")
        XCTAssertEqual(StatsFormatting.battery(fraction: .nan, isCharging: true), "—")
    }

    func testReadingTextUsesTheMetricUnit() {
        XCTAssertEqual(StatsFormatting.text(for: .percent(.memory, fraction: 0.61)), "61%")
        XCTAssertEqual(StatsFormatting.text(for: .temperature(celsius: 70)), "70°C")
        XCTAssertEqual(StatsFormatting.text(for: .temperature(celsius: 70), temperatureUnit: .fahrenheit), "158°F")
        XCTAssertEqual(StatsFormatting.text(for: .network(downloadBytesPerSecond: 2_400_000, uploadBytesPerSecond: 0)), "2,4 MB/s")
        XCTAssertEqual(StatsFormatting.text(for: .fan(rpm: 2_000)), "2000 RPM")
        XCTAssertEqual(StatsFormatting.text(for: .battery(fraction: 0.5, isCharging: true)), "50% ⚡")
        XCTAssertEqual(StatsFormatting.text(for: .unavailable(.gpu, .sensorMissing)), "—")
    }

    func testFormattingUsesFixedSeparators() {
        let readings: [MetricReading] = [
            .network(downloadBytesPerSecond: 2_400_000, uploadBytesPerSecond: 0),
            .temperature(celsius: 63.5),
            .percent(.cpu, fraction: 0.4)
        ]
        let expected = readings.map { StatsFormatting.text(for: $0) }
        XCTAssertEqual(expected, ["2,4 MB/s", "64°C", "40%"])
    }
}
